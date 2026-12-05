#!/usr/bin/env bash
# Force-pushes build/ci-output to the ci-results branch as latest/. Needs GH_TOKEN with contents: write.
set -euo pipefail
OUT="build/ci-output"
mkdir -p "$OUT"
[ -f "$OUT/report.md" ] || printf '# CI report\n\nNo report was written. Open run-url.txt for the log.\n' > "$OUT/report.md"
echo "${GITHUB_SHA}" > "$OUT/sha.txt"
echo "${GITHUB_REF_NAME}" > "$OUT/branch.txt"
echo "${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}" > "$OUT/run-url.txt"
TMP="$(mktemp -d)"
mkdir -p "$TMP/latest"
cp -R "$OUT"/. "$TMP/latest/"
cd "$TMP"
git init -q -b ci-results
git config user.name "rmc-ci"
git config user.email "rmc-ci@users.noreply.github.com"
git add -A
git commit -q -m "CI results for ${GITHUB_SHA}"
git push -q -f "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" HEAD:refs/heads/ci-results
echo "Published results for ${GITHUB_SHA}."
