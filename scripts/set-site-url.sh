#!/bin/sh
# Points the App Store listing and the app's privacy link at the site's address.
# Usage: scripts/set-site-url.sh https://whataiknows.com
# The site's own links are relative, so the site itself needs no change.
set -eu
cd "$(dirname "$0")/.."
new="${1:-}"
case "$new" in
  https://*) ;;
  *) echo "Give the full address, starting with https://"; exit 1 ;;
esac
new="${new%/}"
old="$(sed 's#/privacy/$##' docs/app-store/privacy_url.txt)"
[ "$old" = "$new" ] && { echo "Already $new"; exit 0; }
printf '%s/privacy/\n' "$new" > docs/app-store/privacy_url.txt
printf '%s/support/\n' "$new" > docs/app-store/support_url.txt
printf '%s/\n' "$new" > docs/app-store/marketing_url.txt
for f in App/Features/Data/YourDataSheet.swift AppTests/AppSmokeTests.swift; do
  sed -i.bak "s#$old/#$new/#g" "$f" && rm -f "$f.bak"
done
grep -q "$new/privacy/" App/Features/Data/YourDataSheet.swift || { echo "The app's privacy link wasn't updated"; exit 1; }
echo "Site address is now $new"
grep -rn "$old" docs/app-store App AppTests || true
