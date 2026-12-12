#!/usr/bin/env bash
# Usage: scripts/screenshots.sh <simulator-udid> <output-dir>
# Installs the Debug build and screenshots each screen with launch arguments.
# Set RMC_SHOTS to a space-separated list of names (e.g. "02-map 06-grade") to take only those, or
# RMC_SET=marketing for the App Store set.
set -uo pipefail
cd "$(dirname "$0")/.."
DEV="$1"; OUT="$2"
mkdir -p "$OUT"
APP="build/DerivedData/Build/Products/Debug-iphonesimulator/RememberMeChat.app"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
xcrun simctl boot "$DEV" 2>/dev/null || true
xcrun simctl bootstatus "$DEV" -b >/dev/null 2>&1 || true
xcrun simctl install "$DEV" "$APP"
xcrun simctl status_bar "$DEV" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true
fail=0
shot() { # name, then launch arguments
  local name="$1"; shift
  if [ -n "${RMC_SHOTS:-}" ] && [[ " $RMC_SHOTS " != *" $name "* ]]; then return; fi
  xcrun simctl terminate "$DEV" "$BUNDLE_ID" >/dev/null 2>&1 || true
  # Dark unless the shot asks for light: the simulator's own setting is usually light (light mode, Dec 11).
  if ! xcrun simctl launch "$DEV" "$BUNDLE_ID" -RMCResetState YES -RMCMotion NO -RMCAppearance dark "$@" >/dev/null; then
    echo "error: couldn't launch for $name"; fail=1; return
  fi
  sleep 4
  if xcrun simctl io "$DEV" screenshot --type=png "$OUT/$name.png" >/dev/null 2>&1; then echo "took $name"; else echo "error: screenshot $name failed"; fail=1; return; fi
  # A shot taken before the app drew is one flat color and about 80 KB; every real screen is over 200 KB (CI run
  # 48427635599 got a blank 01-map on a slow runner). Wait and take it once more.
  if [ "$(stat -f %z "$OUT/$name.png" 2>/dev/null || echo 0)" -lt 150000 ]; then
    sleep 6
    xcrun simctl io "$DEV" screenshot --type=png "$OUT/$name.png" >/dev/null 2>&1 && echo "retook $name (the first looked blank)"
  fi
}
if [ "${RMC_SET:-}" = "marketing" ]; then
  # The App Store set (phase 2, P5), in marketing order: sample person only.
  # This simulator was just booted: let its one-time banners (such as "Ready for Apple Intelligence") come and go
  # before the first shot, which once caught one over the map.
  xcrun simctl launch "$DEV" "$BUNDLE_ID" -RMCResetState YES -RMCMotion NO >/dev/null 2>&1 || true
  sleep 20
  shot 01-map              -RMCSample YES -RMCScreen map
  shot 02-map-claude       -RMCSample YES -RMCScreen map-claude
  shot 03-grade            -RMCSample YES -RMCScreen grade
  shot 04-results-card     -RMCSample YES -RMCGradeSample YES -RMCScreen card
  shot 05-facts-chatgpt    -RMCSample YES -RMCScreen facts-chatgpt
  shot 06-request-preview  -RMCSample YES -RMCJurisdiction us-nj -RMCScreen request-compose
  shot 07-rights           -RMCSample YES -RMCJurisdiction us-nj -RMCScreen rights
  shot 08-your-data        -RMCSample YES -RMCScreen data
  xcrun simctl terminate "$DEV" "$BUNDLE_ID" >/dev/null 2>&1 || true
  exit $fail
fi
shot 01-first-run       -RMCScreen map
shot 02-map             -RMCSample YES -RMCScreen map
shot 03-map-claude      -RMCSample YES -RMCScreen map-claude
shot 04-detail          -RMCSample YES -RMCScreen detail
shot 05-add             -RMCSample YES -RMCScreen add
shot 06-grade           -RMCSample YES -RMCScreen grade
shot 07-card            -RMCSample YES -RMCGradeSample YES -RMCScreen card
shot 08-profile         -RMCSample YES -RMCScreen profile
shot 09-data            -RMCSample YES -RMCScreen data
shot 10-forget          -RMCSample YES -RMCScreen forget
shot 11-privacy         -RMCSample YES -RMCScreen privacy
shot 12-facts-chatgpt   -RMCSample YES -RMCScreen facts-chatgpt
shot 13-request-compose -RMCSample YES -RMCJurisdiction us-nj -RMCScreen request-compose
shot 14-requests        -RMCSample YES -RMCJurisdiction us-nj -RMCScreen requests
shot 15-rights          -RMCSample YES -RMCJurisdiction us-nj -RMCScreen rights
shot 16-report-card     -RMCSample YES -RMCGradeSample YES -RMCJurisdiction us-nj -RMCScreen report-card
shot 17-map-large-text  -RMCSample YES -RMCScreen map -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL
shot 18-about-troubleshooting -RMCSample YES -RMCScreen about
shot 19-review           -RMCScreen review -RMCPasteFixture 01-clean-fenced
shot 20-review-plain-list -RMCScreen review -RMCPasteFixture 42-bulleted-list
shot 21-grade-large-text   -RMCSample YES -RMCScreen grade -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL
shot 22-privacy-large-text -RMCSample YES -RMCScreen privacy -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL
shot 23-request-large-text -RMCSample YES -RMCJurisdiction us-nj -RMCScreen request-compose -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL
# Dec 10: the Profile tab (first called You) and its pages, Round 2 of grading, and "What changed" after a made-up fresh ChatGPT reply.
shot 24-you               -RMCSample YES -RMCScreen you
shot 25-timeline          -RMCSample YES -RMCScreen timeline
shot 26-sensitive         -RMCSample YES -RMCScreen sensitive
shot 27-compare           -RMCSample YES -RMCScreen compare
shot 28-facts             -RMCSample YES -RMCScreen facts
shot 29-changes           -RMCSample YES -RMCScreen changes
shot 30-grade-caught-up   -RMCSample YES -RMCGradeSample YES -RMCScreen grade
shot 31-you-large-text    -RMCSample YES -RMCScreen you -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL
shot 32-request-facts     -RMCSample YES -RMCScreen request-details
# Dec 11: light mode.
shot 33-first-run-light   -RMCScreen map -RMCAppearance light
shot 34-map-light         -RMCSample YES -RMCScreen map -RMCAppearance light
shot 35-grade-light       -RMCSample YES -RMCScreen grade -RMCAppearance light
shot 36-you-light         -RMCSample YES -RMCScreen you -RMCAppearance light
shot 37-data-light        -RMCSample YES -RMCScreen data -RMCAppearance light
# Dec 12: a page pushed on the Profile tab, under its navigation bar, in light.
shot 38-privacy-light     -RMCSample YES -RMCScreen privacy -RMCAppearance light
xcrun simctl terminate "$DEV" "$BUNDLE_ID" >/dev/null 2>&1 || true
exit $fail
