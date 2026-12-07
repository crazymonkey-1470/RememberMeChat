#!/usr/bin/env bash
# Usage: scripts/check-binary.sh [path/to/RememberMeChat.app]
# Checks the Release build for device before it goes to TestFlight (phase 2, P3): no networking or web
# code (in the app and its share extension), the Info.plist App Review expects, the privacy manifest, required-reason API declarations, and
# an app icon without transparency. Prints one "PASS|name" or "FAIL|name: why" line per check and exits
# non-zero if any check failed. Needs a Mac (xcrun, PlistBuddy, plutil, sips).
set -uo pipefail
cd "$(dirname "$0")/.."
APP="${1:-build/DerivedDataRelease/Build/Products/Release-iphoneos/RememberMeChat.app}"
BIN="$APP/RememberMeChat"
PLIST="$APP/Info.plist"
MANIFEST="$APP/PrivacyInfo.xcprivacy"
ICON="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
BUNDLE_ID="$(awk '/BUNDLE_ID:/ {print $2; exit}' project.yml)"
fail=0
pass() { echo "PASS|$1"; }
failed() { echo "FAIL|$1"; fail=1; }
check() { # name, then a command that succeeds when the check passes
  local name="$1"; shift
  if "$@"; then pass "$name"; else failed "$name"; fi
}

if [ ! -f "$BIN" ]; then
  failed "release binary exists ($BIN)"
  exit 1
fi
UNDEF="$(xcrun nm -u "$BIN" 2>/dev/null)"
LINKS="$(xcrun otool -L "$BIN" 2>/dev/null)"
pb() { /usr/libexec/PlistBuddy -c "Print :$1" "$PLIST" 2>/dev/null; }
has_key() { /usr/libexec/PlistBuddy -c "Print :$1" "$2" >/dev/null 2>&1; }

# No networking or web code
for symbol in NSURLSession NWConnection nw_connection WKWebView SFSafariViewController; do
  hits="$(printf '%s\n' "$UNDEF" | grep -c "$symbol" || true)"
  if [ "$hits" -eq 0 ]; then pass "no $symbol symbols"; else failed "no $symbol symbols: $hits found"; fi
done
for framework in Network WebKit SafariServices CloudKit; do
  if printf '%s\n' "$LINKS" | grep -q "/$framework.framework/"; then failed "doesn't link $framework.framework"; else pass "doesn't link $framework.framework"; fi
done

# Info.plist
[ "$(pb CFBundleIdentifier)" = "$BUNDLE_ID" ] && pass "bundle ID is $BUNDLE_ID" || failed "bundle ID is $BUNDLE_ID (got $(pb CFBundleIdentifier))"
[ "$(pb CFBundleDisplayName)" = "What AI Knows" ] && pass "display name is What AI Knows" || failed "display name is What AI Knows (got $(pb CFBundleDisplayName))"
[ "$(pb CFBundleShortVersionString)" = "1.0" ] && pass "version is 1.0" || failed "version is 1.0 (got $(pb CFBundleShortVersionString))"
[ "$(pb ITSAppUsesNonExemptEncryption)" = "false" ] && pass "ITSAppUsesNonExemptEncryption is false" || failed "ITSAppUsesNonExemptEncryption is false"
[ -n "$(pb NSFaceIDUsageDescription)" ] && pass "NSFaceIDUsageDescription is set" || failed "NSFaceIDUsageDescription is set"
family="$(plutil -extract UIDeviceFamily json -o - "$PLIST" 2>/dev/null | tr -d ' \n')"
[ "$family" = "[1]" ] && pass "iPhone only (UIDeviceFamily [1])" || failed "iPhone only (UIDeviceFamily is $family)"
has_key NSAppTransportSecurity "$PLIST" && failed "no NSAppTransportSecurity" || pass "no NSAppTransportSecurity"
has_key UIBackgroundModes "$PLIST" && failed "no UIBackgroundModes" || pass "no UIBackgroundModes"
missing=""
i=0
while font="$(pb "UIAppFonts:$i")" && [ -n "$font" ]; do
  [ -f "$APP/$font" ] || missing="$missing $font"
  i=$((i + 1))
done
if [ "$i" -gt 0 ] && [ -z "$missing" ]; then pass "all $i UIAppFonts are in the bundle"; else failed "UIAppFonts in the bundle (missing:${missing:- none listed})"; fi

# Privacy manifest
if [ -f "$MANIFEST" ] && plutil -lint "$MANIFEST" >/dev/null; then pass "PrivacyInfo.xcprivacy is in the bundle and valid"; else failed "PrivacyInfo.xcprivacy is in the bundle and valid"; fi
[ "$(/usr/libexec/PlistBuddy -c 'Print :NSPrivacyTracking' "$MANIFEST" 2>/dev/null)" = "false" ] && pass "NSPrivacyTracking is false" || failed "NSPrivacyTracking is false"
collected="$(plutil -extract NSPrivacyCollectedDataTypes json -o - "$MANIFEST" 2>/dev/null | tr -d ' \n')"
[ "$collected" = "[]" ] && pass "NSPrivacyCollectedDataTypes is empty" || failed "NSPrivacyCollectedDataTypes is empty (got $collected)"
declared="$(plutil -extract NSPrivacyAccessedAPITypes json -o - "$MANIFEST" 2>/dev/null)"
reason_api() { # category, then symbol patterns (extended regex, matched against undefined symbols)
  local category="$1" pattern="$2" used
  used="$(printf '%s\n' "$UNDEF" | grep -E "$pattern" | tr -d ' ' | sort -u | tr '\n' ' ')"
  if [ -z "$used" ]; then
    pass "required-reason API $category: not used"
  elif printf '%s' "$declared" | grep -q "$category"; then
    pass "required-reason API $category: used ($used) and declared"
  else
    failed "required-reason API $category: used ($used) but not declared"
  fi
}
reason_api NSPrivacyAccessedAPICategoryUserDefaults '(NSUserDefaults)'
reason_api NSPrivacyAccessedAPICategoryFileTimestamp '(_NSFileModificationDate|_NSFileCreationDate|_NSURLContentModificationDateKey|_NSURLCreationDateKey|^ *_stat$|^ *_fstat$|^ *_lstat$|^ *_getattrlist$)'
reason_api NSPrivacyAccessedAPICategoryDiskSpace '(_NSURLVolumeAvailableCapacity|_NSFileSystemFreeSize|^ *_statfs$|^ *_statvfs$)'
reason_api NSPrivacyAccessedAPICategorySystemBootTime '(^ *_mach_absolute_time$)'

# Share extension (S1): embedded, no networking, text only, same version, its own privacy manifest
APPEX="$APP/PlugIns/RememberMeShare.appex"
if [ -d "$APPEX" ]; then
  pass "share extension is embedded"
  EXBIN="$APPEX/RememberMeShare"
  EXPLIST="$APPEX/Info.plist"
  ex_undef="$(xcrun nm -u "$EXBIN" 2>/dev/null)"
  ex_links="$(xcrun otool -L "$EXBIN" 2>/dev/null)"
  for symbol in NSURLSession NWConnection nw_connection WKWebView SFSafariViewController; do
    hits="$(printf '%s\n' "$ex_undef" | grep -c "$symbol" || true)"
    if [ "$hits" -eq 0 ]; then pass "share extension: no $symbol symbols"; else failed "share extension: no $symbol symbols: $hits found"; fi
  done
  for framework in Network WebKit SafariServices CloudKit; do
    if printf '%s\n' "$ex_links" | grep -q "/$framework.framework/"; then failed "share extension doesn't link $framework.framework"; else pass "share extension doesn't link $framework.framework"; fi
  done
  expb() { /usr/libexec/PlistBuddy -c "Print :$1" "$EXPLIST" 2>/dev/null; }
  [ "$(expb CFBundleIdentifier)" = "$BUNDLE_ID.share" ] && pass "share extension bundle ID is $BUNDLE_ID.share" || failed "share extension bundle ID is $BUNDLE_ID.share (got $(expb CFBundleIdentifier))"
  if [ "$(expb CFBundleShortVersionString)" = "$(pb CFBundleShortVersionString)" ] && [ "$(expb CFBundleVersion)" = "$(pb CFBundleVersion)" ]; then
    pass "share extension version matches the app"
  else
    failed "share extension version matches the app"
  fi
  rule="$(plutil -extract NSExtension.NSExtensionAttributes.NSExtensionActivationRule json -o - "$EXPLIST" 2>/dev/null | python3 -c 'import json,sys; print(json.dumps(json.load(sys.stdin), sort_keys=True, separators=(",", ":")))' 2>/dev/null)"
  # Keys are compared sorted: plutil's key order isn't fixed.
  [ "$rule" = '{"NSExtensionActivationSupportsText":true,"NSExtensionActivationSupportsWebURLWithMaxCount":1}' ] && pass "share extension accepts text and one link" || failed "share extension accepts text and one link (rule: $rule)"
  [ "$(expb RMCAppGroup)" = "group.$BUNDLE_ID" ] && [ "$(pb RMCAppGroup)" = "group.$BUNDLE_ID" ] && pass "app and share extension name the App Group group.$BUNDLE_ID" || failed "app and share extension name the App Group group.$BUNDLE_ID"
  if [ -f "$APPEX/PrivacyInfo.xcprivacy" ] && [ "$(/usr/libexec/PlistBuddy -c 'Print :NSPrivacyTracking' "$APPEX/PrivacyInfo.xcprivacy" 2>/dev/null)" = "false" ]; then
    pass "share extension has a privacy manifest with no tracking"
  else
    failed "share extension has a privacy manifest with no tracking"
  fi
else
  failed "share extension is embedded ($APPEX)"
fi

# App icon
alpha="$(sips -g hasAlpha "$ICON" 2>/dev/null | awk '/hasAlpha/ {print $2}')"
[ "$alpha" = "no" ] && pass "app icon has no alpha channel" || failed "app icon has no alpha channel (hasAlpha: ${alpha:-unknown})"

exit "$fail"
