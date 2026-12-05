#!/usr/bin/env bash
# Checks that a TestFlight upload has what it needs. Prints names only, never secret values.
set -uo pipefail
cd "$(dirname "$0")/.."
missing=0
for name in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8 APPLE_TEAM_ID; do
  if [ -n "${!name:-}" ]; then echo "- $name: set"; else echo "- $name: MISSING"; missing=1; fi
done
if [ -n "${ASC_KEY_P8:-}" ] && [[ "$ASC_KEY_P8" != *"BEGIN PRIVATE KEY"* ]]; then
  echo "- ASC_KEY_P8 doesn't look like a .p8 key. Paste the whole file, including the BEGIN and END lines."
  missing=1
fi
bundle="$(grep -E '^[[:space:]]*BUNDLE_ID:' project.yml | head -1 | awk '{print $2}' | tr -d "\"'")"
echo "- BUNDLE_ID: ${bundle:-not found}"
case "$bundle" in
  ""|com.example.*) echo "- BUNDLE_ID is missing or still the com.example placeholder."; missing=1 ;;
esac
if [ "$missing" -eq 0 ]; then echo "Preflight passed."; else echo "Preflight failed. See the lines above."; fi
exit "$missing"
