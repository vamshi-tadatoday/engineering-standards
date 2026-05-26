#!/usr/bin/env bash
# Fast soft-launch quality check: pre-commit + diff-cover only.
set -uo pipefail

cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

ROOT="$(pwd)"
if [ -f "$ROOT/.cursor/hooks/gate-common.sh" ]; then
  # shellcheck source=/dev/null
  source "$ROOT/.cursor/hooks/gate-common.sh"
elif [ -f "$ROOT/cursor/hooks/gate-common.sh" ]; then
  # shellcheck source=/dev/null
  source "$ROOT/cursor/hooks/gate-common.sh"
else
  STANDARDS_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
  # shellcheck source=/dev/null
  source "$STANDARDS_ROOT/cursor/hooks/gate-common.sh"
fi

FAILURES=0

echo "==> Soft quality gate (pre-commit + diff-cover)"
echo ""

if [ -f .pre-commit-config.yaml ] && command -v pre-commit >/dev/null 2>&1; then
  echo "==> pre-commit"
  if pre-commit run; then
    echo "    [PASS] pre-commit"
  else
    echo "    [FAIL] pre-commit"
    FAILURES=$((FAILURES + 1))
  fi
else
  echo "    [SKIP] pre-commit (not configured)"
fi

echo ""
echo "==> diff-cover"
THRESHOLD=$(quality_config coverage_threshold 80)
COVERAGE_FILE=""
for f in coverage.xml coverage/cobertura-coverage.xml; do
  [ -f "$f" ] && COVERAGE_FILE="$f" && break
done

if [ -z "$COVERAGE_FILE" ]; then
  echo "    [SKIP] no coverage file (run tests first)"
elif ! command -v diff-cover >/dev/null 2>&1; then
  echo "    [SKIP] diff-cover not installed"
elif diff-cover "$COVERAGE_FILE" --compare-branch=origin/main --fail-under="$THRESHOLD"; then
  echo "    [PASS] diff-cover (>= ${THRESHOLD}%)"
else
  echo "    [FAIL] diff-cover (< ${THRESHOLD}%)"
  FAILURES=$((FAILURES + 1))
fi

echo ""
echo "================================================================"
if [ "$FAILURES" -eq 0 ]; then
  echo "STATUS: SOFT GATE PASSED"
  exit 0
else
  echo "STATUS: SOFT GATE FAILED — ${FAILURES} check(s)"
  exit 1
fi
