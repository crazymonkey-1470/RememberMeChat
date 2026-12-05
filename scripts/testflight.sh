#!/usr/bin/env bash
# Archives the app and uploads it to TestFlight. Runs only from a manual workflow run with
# "testflight" ticked. Needs the secrets ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 and APPLE_TEAM_ID.
set -euo pipefail
cd "$(dirname "$0")/.."
missing=()
for v in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8 APPLE_TEAM_ID; do
  [ -n "${!v:-}" ] || missing+=("$v")
done
if [ "${#missing[@]}" -gt 0 ]; then
  echo "TestFlight upload needs these repository secrets: ${missing[*]}. Add them in Settings › Secrets and variables › Actions."
  exit 1
fi
KEY_PATH="${RUNNER_TEMP:-/tmp}/AuthKey_${ASC_KEY_ID}.p8"
printf '%s\n' "$ASC_KEY_P8" > "$KEY_PATH"
chmod 600 "$KEY_PATH"
trap 'rm -f "$KEY_PATH"' EXIT
command -v xcodegen >/dev/null 2>&1 || brew install xcodegen
xcodegen generate
AUTH=(-authenticationKeyPath "$KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
xcodebuild archive -project RememberMeChat.xcodeproj -scheme RememberMeChat \
  -destination 'generic/platform=iOS' -archivePath build/RMC.xcarchive \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" CODE_SIGN_STYLE=Automatic \
  CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}" -allowProvisioningUpdates "${AUTH[@]}"
mkdir -p build
cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>${APPLE_TEAM_ID}</string>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath build/RMC.xcarchive -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/export -allowProvisioningUpdates "${AUTH[@]}"
echo "Uploaded build ${GITHUB_RUN_NUMBER:-1} to App Store Connect. It shows in TestFlight after processing."
