#!/usr/bin/env bash
# Archives the app and uploads it to TestFlight. Runs only from a manual run of the iOS workflow with
# "testflight" ticked. Needs the repository secrets ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 and APPLE_TEAM_ID,
# and an App Store Connect app record with the bundle ID in project.yml.
# Everything it prints is also appended to build/ci-output/testflight.md, which is published with latest/.
# Secret values are never printed: the key goes to a temporary file that's deleted at the end.
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="build/ci-output"
mkdir -p "$OUT" build
LOG="$OUT/testflight.md"
BUILD="${GITHUB_RUN_NUMBER:-1}"
KEY_PATH="${RUNNER_TEMP:-/tmp}/AuthKey_${ASC_KEY_ID:-none}.p8"

{
  echo "# TestFlight"
  echo
  echo "- build number: $BUILD"
  echo "- commit: $(git rev-parse HEAD 2>/dev/null)"
  echo "- time (UTC): $(date -u '+%Y-%m-%d %H:%M:%S')"
  echo
  echo '```'
} >> "$LOG"

finish() {
  local status=$?
  rm -f "$KEY_PATH"
  local line
  if [ "$status" -eq 0 ]; then line="TestFlight: uploaded build $BUILD"; else line="TestFlight: FAILED, see testflight.md"; fi
  { echo '```'; echo; echo "$line"; } >> "$LOG"
  [ -f "$OUT/report.md" ] && printf '\n## TestFlight\n%s\n' "$line" >> "$OUT/report.md"
  echo "$line"
  exit "$status"
}
trap finish EXIT

run() { # runs a command, printing and logging its output; returns the command's exit code
  "$@" 2>&1 | tee -a "$LOG"
  return "${PIPESTATUS[0]}"
}

run bash scripts/testflight-preflight.sh || exit 1

printf '%s\n' "$ASC_KEY_P8" > "$KEY_PATH"
chmod 600 "$KEY_PATH"
command -v xcodegen >/dev/null 2>&1 || brew install xcodegen >/dev/null 2>&1
run xcodegen generate || exit 1

AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$KEY_PATH" -authenticationKeyID "$ASC_KEY_ID"
      -authenticationKeyIssuerID "$ASC_ISSUER_ID")
echo "Archiving build $BUILD..." | tee -a "$LOG"
run xcodebuild archive -quiet -project RememberMeChat.xcodeproj -scheme RememberMeChat -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/RMC.xcarchive \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" CODE_SIGN_STYLE=Automatic CURRENT_PROJECT_VERSION="$BUILD" "${AUTH[@]}" || exit 1

cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>${APPLE_TEAM_ID}</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST
echo "Exporting and uploading..." | tee -a "$LOG"
run xcodebuild -exportArchive -quiet -archivePath build/RMC.xcarchive -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/export "${AUTH[@]}" || exit 1
echo "Uploaded build $BUILD to App Store Connect. It shows in TestFlight after Apple finishes processing it." | tee -a "$LOG"
