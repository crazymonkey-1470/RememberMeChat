#!/usr/bin/env bash
# Usage: scripts/wait-ci.sh [sha] [minutes]. Prints the CI report for the commit once it's on ci-results.
set -uo pipefail
SHA="${1:-$(git rev-parse HEAD)}"
MINUTES="${2:-9}"
end=$((SECONDS + MINUTES * 60))
while [ "$SECONDS" -lt "$end" ]; do
  if git fetch -q origin +refs/heads/ci-results:refs/remotes/origin/ci-results 2>/dev/null; then
    got="$(git show origin/ci-results:latest/sha.txt 2>/dev/null | tr -d '[:space:]')"
    if [ "$got" = "$SHA" ]; then
      git show origin/ci-results:latest/report.md
      exit 0
    fi
  fi
  sleep 30
done
echo "No CI result for $SHA yet. Run scripts/ci-status.sh $SHA to see whether the run started."
exit 2
