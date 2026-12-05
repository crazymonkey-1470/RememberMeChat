#!/usr/bin/env bash
# Builds and tests RememberMeChat on a Mac and takes screenshots.
# Writes build/ci-output/report.md even when a step fails, and exits non-zero if any step failed.
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="build/ci-output"
rm -rf "$OUT"; mkdir -p "$OUT/screenshots"
STEPS=()
FAILED=0
DEVICE=""

record() { # name status
  STEPS+=("- $1: $2")
  [ "$2" = "pass" ] || FAILED=1
}

write_report() {
  {
    echo "# CI report"
    echo
    echo "- commit: $(git rev-parse HEAD 2>/dev/null)"
    echo "- branch: ${GITHUB_REF_NAME:-$(git rev-parse --abbrev-ref HEAD 2>/dev/null)}"
    echo "- xcode: $(xcodebuild -version 2>/dev/null | tr '\n' ' ')"
    echo "- simulator: ${DEVICE_NAME:-none}"
    echo "- time (UTC): $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo
    echo "## Steps"
    printf "%s\n" ${STEPS[@]+"${STEPS[@]}"}
    echo
    echo "## Result: $([ "$FAILED" -eq 0 ] && echo PASS || echo FAIL)"
    echo
    echo "## First error lines"
    echo '```'
    for f in "$OUT/privacy.log" "$OUT/preflight-tests.log" "$OUT/core-tests.log" "$OUT/xcodegen.log" "$OUT/xcodebuild.log" "$OUT/screenshots.log" "$OUT/release.log" "$OUT/release-test.log" "$OUT/check-binary.log" "$OUT/appstore.log"; do
      [ -f "$f" ] || continue
      grep -E "error:|error -|Forbidden|failed|FAILED|fatal" "$f" | grep -vE "^Test Suite .* passed|with 0 failures" | head -20 | sed "s#^#$(basename "$f"): #"
    done | head -60
    echo '```'
    echo
    echo "## Failing tests"
    echo '```'
    for f in "$OUT/core-tests.log" "$OUT/xcodebuild.log" "$OUT/release-test.log"; do
      [ -f "$f" ] || continue
      grep -E "Test Case .*(failed|error)|✘|XCTAssert.*failed|: error: -\[" "$f" | head -30
    done
    echo '```'
    echo
    if [ -f "$OUT/xcodebuild.log" ] && grep -q "^AUDIT " "$OUT/xcodebuild.log"; then
      echo "## Accessibility audit issues"
      echo '```'
      grep "^AUDIT " "$OUT/xcodebuild.log" | sort -u | head -60
      echo '```'
      echo
    fi
    echo "## Screenshots"
    ls "$OUT/screenshots" 2>/dev/null | sed 's/^/- /'
    if [ -d "$OUT/appstore" ]; then
      echo
      echo "## App Store screenshots (${APPSTORE_NAME:-none})"
      ls "$OUT/appstore" 2>/dev/null | sed 's/^/- /'
    fi
  } > "$OUT/report.md"
}
trap write_report EXIT

# 1. Privacy check
if bash scripts/check-privacy.sh > "$OUT/privacy.log" 2>&1; then record "privacy check" pass; else record "privacy check" FAIL; fi

# 1b. TestFlight preflight tests (no secrets needed)
if bash scripts/tests/test-preflight.sh > "$OUT/preflight-tests.log" 2>&1; then record "testflight preflight tests" pass; else record "testflight preflight tests" FAIL; fi

# 2. Core tests
if swift test --package-path Packages/RMCCore > "$OUT/core-tests.log" 2>&1; then record "core tests (swift test)" pass; else record "core tests (swift test)" FAIL; fi
grep -E "Executed [0-9]+ tests" "$OUT/core-tests.log" | tail -1 | sed 's/^/core: /' >> "$OUT/summary.txt" || true

# 3. Project generation
command -v xcodegen >/dev/null 2>&1 || brew install xcodegen > "$OUT/brew.log" 2>&1
if xcodegen generate > "$OUT/xcodegen.log" 2>&1; then record "xcodegen" pass; else record "xcodegen" FAIL; exit 1; fi

# 4. Simulator
DEVICE="$(xcrun simctl list devices available -j | python3 scripts/pick-simulator.py)"
DEVICE_NAME="$(xcrun simctl list devices available -j | python3 scripts/pick-simulator.py --name)"
if [ -n "$DEVICE" ]; then record "pick simulator ($DEVICE_NAME)" pass; else record "pick simulator" FAIL; exit 1; fi

# 5. Build and test
xcodebuild test -project RememberMeChat.xcodeproj -scheme RememberMeChat \
  -destination "id=$DEVICE" -derivedDataPath build/DerivedData \
  -resultBundlePath build/Tests.xcresult -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO > "$OUT/xcodebuild.log" 2>&1
XB=$?
if [ "$XB" -eq 0 ]; then record "xcodebuild test" pass; else record "xcodebuild test" FAIL; fi
grep -E "Executed [0-9]+ tests|\*\* TEST (SUCCEEDED|FAILED) \*\*|\*\* BUILD FAILED \*\*" "$OUT/xcodebuild.log" | tail -4 >> "$OUT/summary.txt" || true

# 6. Screenshots (whenever the app was built, even if a test failed)
APP="build/DerivedData/Build/Products/Debug-iphonesimulator/RememberMeChat.app"
if [ -d "$APP" ]; then
  if bash scripts/screenshots.sh "$DEVICE" "$OUT/screenshots" > "$OUT/screenshots.log" 2>&1; then record "screenshots" pass; else record "screenshots" FAIL; fi
else
  record "screenshots (app not built)" FAIL
fi

# 7. Release build for device, unsigned: what TestFlight archives, so Release-only errors show up here
if xcodebuild build -project RememberMeChat.xcodeproj -scheme RememberMeChat -configuration Release \
  -destination "generic/platform=iOS" -derivedDataPath build/DerivedDataRelease \
  CODE_SIGNING_ALLOWED=NO > "$OUT/release.log" 2>&1; then
  record "release build (device, unsigned)" pass
  # 7b. Binary, Info.plist, privacy manifest and icon checks (one report line each)
  bash scripts/check-binary.sh > "$OUT/check-binary.log" 2>&1
  while IFS='|' read -r status name; do
    [ -n "$name" ] || continue
    if [ "$status" = "PASS" ]; then record "binary: $name" pass; else record "binary: $name" FAIL; fi
  done < "$OUT/check-binary.log"
else
  record "release build (device, unsigned)" FAIL
fi

# 7c. Release behavior: launch arguments do nothing in Release. Uninstall first so no earlier state remains.
BUNDLE_ID="$(awk '/BUNDLE_ID:/ {print $2; exit}' project.yml)"
xcrun simctl uninstall "$DEVICE" "$BUNDLE_ID" >/dev/null 2>&1 || true
if xcodebuild test -project RememberMeChat.xcodeproj -scheme RememberMeChat -configuration Release \
  -destination "id=$DEVICE" -derivedDataPath build/DerivedDataReleaseSim \
  -only-testing:RememberMeChatUITests/ReleaseBehaviorTests ENABLE_TESTABILITY=YES \
  CODE_SIGNING_ALLOWED=NO > "$OUT/release-test.log" 2>&1; then
  record "release behavior test (launch arguments ignored)" pass
else
  record "release behavior test (launch arguments ignored)" FAIL
fi
grep -E "Executed [0-9]+ tests?|\*\* TEST (SUCCEEDED|FAILED) \*\*" "$OUT/release-test.log" | tail -2 | sed 's/^/release: /' >> "$OUT/summary.txt" || true

# 8. App Store screenshots on a 6.9 inch iPhone (App Store Connect's required size)
if [ -d "$APP" ]; then
  MAXDEV="$(xcrun simctl list devices available -j | python3 scripts/pick-simulator.py --max)"
  APPSTORE_NAME="$(xcrun simctl list devices available -j | python3 scripts/pick-simulator.py --max --name)"
  if [ -n "$MAXDEV" ]; then
    xcrun simctl shutdown "$DEVICE" >/dev/null 2>&1 || true
    if RMC_SHOTS="02-map 06-grade 07-card 09-data 10-forget 12-facts-chatgpt 13-request-compose 16-report-card" \
      bash scripts/screenshots.sh "$MAXDEV" "$OUT/appstore" > "$OUT/appstore.log" 2>&1; then
      record "app store screenshots ($APPSTORE_NAME)" pass
    else
      record "app store screenshots ($APPSTORE_NAME)" FAIL
    fi
  else
    record "app store screenshots (no Pro Max simulator)" FAIL
  fi
fi

[ "$FAILED" -eq 0 ]
