#!/usr/bin/env bash
# Fails if app, share extension or core code contains networking, analytics, web views or third-party packages.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0
PATTERN='URLSession|URLRequest|NWConnection|NWPathMonitor|WKWebView|SFSafariViewController|CKContainer|Data\(contentsOf: *URL\(string|^[[:space:]]*import[[:space:]]+(Network|WebKit|SafariServices|CloudKit|Firebase[A-Za-z]*|Sentry|Mixpanel|Amplitude|Segment)\b'
if grep -RInE "$PATTERN" App ShareExtension Packages/RMCCore/Sources --include='*.swift'; then
  echo "Forbidden networking, web view or analytics code found."; fail=1
fi
if grep -nE '\.package\(' Packages/RMCCore/Package.swift; then
  echo "RMCCore must not declare package dependencies."; fail=1
fi
if grep -nE '^[[:space:]]*(url|github):' project.yml; then
  echo "project.yml must not reference remote packages."; fail=1
fi
[ "$fail" -eq 0 ] && echo "Privacy check passed."
exit $fail
