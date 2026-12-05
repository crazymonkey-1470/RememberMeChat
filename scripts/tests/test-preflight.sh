#!/usr/bin/env bash
# Tests scripts/testflight-preflight.sh: it fails with nothing set, fails on a key that isn't a .p8,
# passes with fake values, and never prints a value. Runs anywhere bash runs (ci.sh runs it).
set -uo pipefail
cd "$(dirname "$0")/../.."
fails=0
expect() { # description, expected exit code, then env assignments
  local what="$1" want="$2"; shift 2
  local out code
  out="$(env -i PATH="$PATH" "$@" bash scripts/testflight-preflight.sh 2>&1)"; code=$?
  if [ "$code" -ne "$want" ]; then echo "FAIL: $what (exit $code, wanted $want)"; echo "$out"; fails=1; return; fi
  for secret in FAKEKEYID123 FAKE-ISSUER-0000 FAKEKEYBODY FAKETEAM99; do
    if printf '%s' "$out" | grep -q "$secret"; then echo "FAIL: $what printed a value"; fails=1; return; fi
  done
  echo "ok: $what"
}
KEY=$'-----BEGIN PRIVATE KEY-----\nFAKEKEYBODY\n-----END PRIVATE KEY-----'
expect "nothing set fails" 1
expect "one secret missing fails" 1 ASC_KEY_ID=FAKEKEYID123 ASC_ISSUER_ID=FAKE-ISSUER-0000 ASC_KEY_P8="$KEY"
expect "a key that isn't a .p8 fails" 1 ASC_KEY_ID=FAKEKEYID123 ASC_ISSUER_ID=FAKE-ISSUER-0000 ASC_KEY_P8=FAKEKEYBODY APPLE_TEAM_ID=FAKETEAM99
expect "fake values pass" 0 ASC_KEY_ID=FAKEKEYID123 ASC_ISSUER_ID=FAKE-ISSUER-0000 ASC_KEY_P8="$KEY" APPLE_TEAM_ID=FAKETEAM99
exit "$fails"
