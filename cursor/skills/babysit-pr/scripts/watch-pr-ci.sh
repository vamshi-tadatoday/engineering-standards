#!/usr/bin/env bash
# Poll GitHub PR checks until complete or timeout.
# Usage: watch-pr-ci.sh [PR_NUMBER] [MAX_WAIT_SEC] [POLL_INTERVAL_SEC]
set -uo pipefail

PR_NUMBER="${1:-}"
MAX_WAIT="${2:-900}"
POLL_INTERVAL="${3:-30}"

if ! command -v gh >/dev/null 2>&1; then
  echo "ERROR: gh CLI not installed"
  exit 2
fi

if [ -z "$PR_NUMBER" ]; then
  PR_NUMBER=$(gh pr view --json number -q .number 2>/dev/null || true)
fi

if [ -z "$PR_NUMBER" ]; then
  echo "ERROR: No PR number. Pass as first arg or check out a branch with an open PR."
  exit 2
fi

echo "Watching PR #${PR_NUMBER} checks (max ${MAX_WAIT}s, poll every ${POLL_INTERVAL}s)"
echo ""

ELAPSED=0
while [ "$ELAPSED" -lt "$MAX_WAIT" ]; do
  CHECKS_JSON=$(gh pr checks "$PR_NUMBER" --json name,state,bucket,link,startedAt,completedAt 2>/dev/null || echo "[]")

  PENDING=$(echo "$CHECKS_JSON" | jq '[.[] | select(.state == "PENDING" or .state == "IN_PROGRESS" or .state == "QUEUED")] | length')
  FAILING=$(echo "$CHECKS_JSON" | jq '[.[] | select(.state == "FAILURE" or .state == "ERROR" or .state == "CANCELLED")] | length')
  PASSING=$(echo "$CHECKS_JSON" | jq '[.[] | select(.state == "SUCCESS" or .state == "SKIPPED" or .state == "NEUTRAL")] | length')
  TOTAL=$(echo "$CHECKS_JSON" | jq 'length')

  echo "[${ELAPSED}s] checks: ${PASSING}/${TOTAL} done, ${PENDING} pending, ${FAILING} failing"

  if [ "$PENDING" -eq 0 ] && [ "$TOTAL" -gt 0 ]; then
    echo ""
    echo "================================================================"
    if [ "$FAILING" -eq 0 ]; then
      echo "STATUS: CI GREEN"
      gh pr view "$PR_NUMBER" --json url,mergeable,state -q '"PR: \(.url)\nMergeable: \(.mergeable)\nState: \(.state)"'
      exit 0
    else
      echo "STATUS: CI FAILED — ${FAILING} check(s)"
      echo ""
      echo "Failing checks:"
      echo "$CHECKS_JSON" | jq -r '.[] | select(.state == "FAILURE" or .state == "ERROR" or .state == "CANCELLED") | "  - \(.name) [\(.state)]\n    \(.link // "no link")"'
      exit 1
    fi
  fi

  sleep "$POLL_INTERVAL"
  ELAPSED=$((ELAPSED + POLL_INTERVAL))
done

echo ""
echo "STATUS: TIMEOUT after ${MAX_WAIT}s — checks still pending"
gh pr checks "$PR_NUMBER" 2>/dev/null || true
exit 3
