#!/usr/bin/env bash
# Usage: scripts/ci-status.sh [sha]. Lists GitHub Actions runs for a commit through the REST API.
set -uo pipefail
SHA="${1:-$(git rev-parse HEAD)}"
REPO="$(git remote get-url origin | sed -E 's#(\.git)?$##' | awk -F/ '{print $(NF-1)"/"$NF}')"
gh api "repos/$REPO/actions/runs?head_sha=$SHA&per_page=5" \
  --jq '.workflow_runs[] | "\(.name)  \(.status)  \(.conclusion // "-")  \(.html_url)"'
