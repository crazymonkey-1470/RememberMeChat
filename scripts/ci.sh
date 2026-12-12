#!/usr/bin/env bash
# Builds and tests What AI Knows on a Mac and takes screenshots.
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
    for f in "$OUT/privacy.log" "$OUT/preflight-tests.log" "$OUT/site.log" "$OUT/sources-tests.log" "$OUT/core-tests.log" "$OUT/xcodegen.log" "$OUT/xcodebuild.log" "$OUT/screenshots.log" "$OUT/release.log" "$OUT/release-test.log" "$OUT/check-binary.log" "$OUT/metadata.log" "$OUT/appstore.log"; do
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
    if [ -f "$OUT/xcodebuild.log" ] && grep -qE "^AUDIT-RETRY |^AUDIT-TIME .*: ([2-9][0-9]|[0-9]{3,})\.[0-9] s" "$OUT/xcodebuild.log"; then
      echo "## Slow or retried accessibility audits"
      echo '```'
      grep -E "^AUDIT-RETRY |^AUDIT-TIME .*: ([2-9][0-9]|[0-9]{3,})\.[0-9] s" "$OUT/xcodebuild.log" | head -40
      echo '```'
      echo
    fi
    if [ -d "$OUT/failures" ] && ls "$OUT/failures" | grep -q "\.png$"; then
      echo "## Pictures of the failures"
      echo "The screen as each failed check saw it, in failures/."
      ls "$OUT/failures" | grep "\.png$" | sed 's/^/- /'
      echo
    fi
    echo "## Screenshots"
    ls "$OUT/screenshots" 2>/dev/null | sed 's/^/- /'
    if [ -d "$OUT/screenshots-6.9" ]; then
      echo
      echo "## App Store screenshots, 6.9 inch (${APPSTORE_NAME:-none})"
      ls "$OUT/screenshots-6.9" 2>/dev/null | sed 's/^/- /'
    fi
  } > "$OUT/report.md"
}
trap write_report EXIT

# 1. Privacy check
if bash scripts/check-privacy.sh > "$OUT/privacy.log" 2>&1; then record "privacy check" pass; else record "privacy check" FAIL; fi

# 1b. TestFlight preflight tests (no secrets needed)
if bash scripts/tests/test-preflight.sh > "$OUT/preflight-tests.log" 2>&1; then record "testflight preflight tests" pass; else record "testflight preflight tests" FAIL; fi

# 1c. Public site: builds, internal links resolve, nothing loads from elsewhere, every page has its meta tags
if { python3 scripts/build-site.py --check && python3 scripts/tests/test-site-check.py && python3 scripts/tests/test-site-up.py; } > "$OUT/site.log" 2>&1; then record "site check" pass; else record "site check" FAIL; fi

# 1d. Source check script, against a local server (no internet)
if python3 scripts/tests/test-check-sources.py > "$OUT/sources-tests.log" 2>&1; then record "source check script tests" pass; else record "source check script tests" FAIL; fi
if python3 scripts/tests/test-asc-build.py > "$OUT/asc-tests.log" 2>&1; then record "App Store build pick tests" pass; else record "App Store build pick tests" FAIL; fi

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
# The pictures that go with failed checks (an audit's screen, the screen when a check gave up), for the ci-results
# branch: the result bundle itself can't be downloaded from here. Named after their tests.
if [ "$XB" -ne 0 ] && [ -d build/Tests.xcresult ]; then
  if xcrun xcresulttool export attachments --path build/Tests.xcresult --output-path "$OUT/failures" --only-failures > "$OUT/failures.log" 2>&1; then
    python3 - "$OUT/failures" >> "$OUT/failures.log" 2>&1 <<'PY' || true
import json, os, re, sys
folder = sys.argv[1]
for test in json.load(open(os.path.join(folder, "manifest.json"))):
    name = re.sub(r"[^A-Za-z0-9]+", "-", test["testIdentifier"]).strip("-")
    for i, item in enumerate(test["attachments"], 1):
        ext = os.path.splitext(item["exportedFileName"])[1]
        os.rename(os.path.join(folder, item["exportedFileName"]), os.path.join(folder, f"{name}-{i}{ext}"))
PY
  fi
fi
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

# 8. App Store metadata limits
if python3 scripts/check-metadata.py > "$OUT/metadata.log" 2>&1; then record "app store metadata check" pass; else record "app store metadata check" FAIL; fi

# 9. App Store screenshots on a 6.9 inch iPhone, only for commits with [appstore] in the message
if git log -1 --pretty=%B | grep -q "\[appstore\]" || [ "${RMC_APPSTORE:-}" = "1" ]; then
  if [ -d "$APP" ]; then
    MAXDEV="$(xcrun simctl list devices available -j | python3 scripts/pick-simulator.py --max)"
    if [ -z "$MAXDEV" ]; then
      # None installed: create one from the newest Pro Max device type and the newest iOS runtime.
      TYPE="$(xcrun simctl list devicetypes -j | python3 -c 'import json,re,sys; t=[d for d in json.load(sys.stdin)["devicetypes"] if re.fullmatch(r"iPhone \d+ Pro Max", d["name"])]; t.sort(key=lambda d: int(re.search(r"\d+", d["name"]).group())); print(t[-1]["identifier"] if t else "")')"
      RUNTIME="$(xcrun simctl list runtimes available -j | python3 -c 'import json,sys; r=[x for x in json.load(sys.stdin)["runtimes"] if x.get("platform")=="iOS" or "iOS" in x["name"]]; r.sort(key=lambda x: [int(p) for p in x["version"].split(".")]); print(r[-1]["identifier"] if r else "")')"
      [ -n "$TYPE" ] && [ -n "$RUNTIME" ] && MAXDEV="$(xcrun simctl create "RMC Pro Max" "$TYPE" "$RUNTIME" 2>/dev/null)"
    fi
    APPSTORE_NAME="$(xcrun simctl list devices available -j | python3 scripts/pick-simulator.py --max --name)"
    if [ -n "$MAXDEV" ]; then
      xcrun simctl shutdown "$DEVICE" >/dev/null 2>&1 || true
      if RMC_SET=marketing bash scripts/screenshots.sh "$MAXDEV" "$OUT/screenshots-6.9" > "$OUT/appstore.log" 2>&1; then
        record "app store screenshots ($APPSTORE_NAME)" pass
      else
        record "app store screenshots ($APPSTORE_NAME)" FAIL
      fi
      # Each must be an accepted 6.9 inch size with no alpha channel.
      count=0
      for png in "$OUT"/screenshots-6.9/*.png; do
        [ -f "$png" ] || continue
        count=$((count + 1))
        info="$(sips -g pixelWidth -g pixelHeight -g hasAlpha "$png" 2>/dev/null)"
        w="$(echo "$info" | awk '/pixelWidth/ {print $2}')"; h="$(echo "$info" | awk '/pixelHeight/ {print $2}')"
        alpha="$(echo "$info" | awk '/hasAlpha/ {print $2}')"
        if [ "$alpha" = "yes" ]; then
          # Flatten onto an opaque image (simulator PNGs can carry an alpha channel).
          sips -s format jpeg -s formatOptions 100 "$png" --out "$png.jpg" >/dev/null 2>&1 &&
            sips -s format png "$png.jpg" --out "$png" >/dev/null 2>&1 && rm -f "$png.jpg"
          alpha="$(sips -g hasAlpha "$png" 2>/dev/null | awk '/hasAlpha/ {print $2}')"
        fi
        case "${w}x${h}" in 1320x2868|1290x2796|1260x2736) size_ok=1 ;; *) size_ok=0 ;; esac
        if [ "$size_ok" -eq 1 ] && [ "$alpha" = "no" ]; then
          record "6.9 inch $(basename "$png"): ${w}x${h}, no alpha" pass
        else
          record "6.9 inch $(basename "$png"): ${w}x${h}, alpha ${alpha}" FAIL
        fi
      done
      [ "$count" -eq 8 ] && record "6.9 inch set has all 8 screens" pass || record "6.9 inch set has all 8 screens (got $count)" FAIL
      # Captioned set for docs/app-store-screenshots/, made with Pillow in a throwaway venv on the runner.
      # Copy ci-results latest/appstore-captioned/ into docs/app-store-screenshots/ after checking it.
      VENV="${RUNNER_TEMP:-/tmp}/rmc-shots-venv"
      if python3 -m venv "$VENV" > "$OUT/captions.log" 2>&1 && "$VENV/bin/pip" install --quiet pillow >> "$OUT/captions.log" 2>&1; then
        if "$VENV/bin/python" scripts/make-appstore-shots.py "$OUT/screenshots-6.9" "$OUT/appstore-captioned" >> "$OUT/captions.log" 2>&1; then
          record "captioned App Store set (appstore-captioned/)" pass
        else
          record "captioned App Store set (appstore-captioned/)" FAIL
        fi
      else
        STEPS+=("- captioned App Store set: skipped (Pillow couldn't be installed; see captions.log)")
      fi
    else
      record "app store screenshots (no Pro Max simulator, and creating one failed)" FAIL
    fi
  fi
fi

[ "$FAILED" -eq 0 ]
