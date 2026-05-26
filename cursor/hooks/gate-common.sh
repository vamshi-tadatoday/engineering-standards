#!/usr/bin/env bash
# Shared helpers for quality gate hooks. Source from gate-*.sh scripts.
set -uo pipefail

CHECK_PR_SCRIPT=""

find_check_pr_script() {
  for p in \
    ".cursor/skills/pre-pr-checklist/scripts/check-pr.sh" \
    "cursor/skills/pre-pr-checklist/scripts/check-pr.sh"; do
    if [ -f "$p" ]; then
      echo "$p"
      return 0
    fi
  done
  return 1
}

quality_config() {
  local key=$1
  local default=$2
  local val=""
  for f in .quality.yml .quality.yaml; do
    if [ -f "$f" ]; then
      val=$(grep -E "^${key}:" "$f" 2>/dev/null | awk '{print $2}' | head -1)
      [ -n "$val" ] && break
    fi
  done
  echo "${val:-$default}"
}

is_soft_launch() {
  for f in .quality.yml .quality.yaml; do
    if [ -f "$f" ] && grep -qE '^soft_launch:\s*true' "$f" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

deny_or_warn() {
  local msg=$1
  if is_soft_launch; then
    jq -n --arg msg "[SOFT LAUNCH] Quality checks reported issues (not blocking):

$msg

Fix before hard launch. Run: make quality-soft" \
      '{permission: "ask", agent_message: $msg, user_message: "Soft launch: quality issues found. You may proceed, but please fix soon."}'
  else
    jq -n --arg msg "$msg" \
      '{permission: "deny", agent_message: $msg, user_message: "Quality gate blocked this command."}'
  fi
}

run_pre_commit_gate() {
  if [ ! -f .pre-commit-config.yaml ] || ! command -v pre-commit >/dev/null 2>&1; then
    return 0
  fi

  local OUTPUT RC
  if is_soft_launch; then
    OUTPUT=$(pre-commit run 2>&1) || RC=$?
  else
    OUTPUT=$(pre-commit run --hook-stage pre-push 2>&1; pre-commit run 2>&1) || RC=$?
  fi
  RC=${RC:-0}

  if [ "$RC" -ne 0 ]; then
    local SUMMARY
    SUMMARY=$(echo "$OUTPUT" | tail -30)
    deny_or_warn "Pre-commit checks failed.

$SUMMARY

Fix the issues above, then re-run."
    return 1
  fi
  return 0
}

run_diff_cover_gate() {
  local threshold
  threshold=$(quality_config coverage_threshold 80)

  local COVERAGE_FILE=""
  for f in coverage.xml coverage/cobertura-coverage.xml; do
    [ -f "$f" ] && COVERAGE_FILE="$f" && break
  done

  if [ -z "$COVERAGE_FILE" ] || ! command -v diff-cover >/dev/null 2>&1; then
    return 0
  fi

  local DC_OUT DC_RC
  DC_OUT=$(diff-cover "$COVERAGE_FILE" --compare-branch=origin/main --fail-under="$threshold" 2>&1) || DC_RC=$?
  DC_RC=${DC_RC:-0}

  if [ "$DC_RC" -ne 0 ]; then
    local SUMMARY
    SUMMARY=$(echo "$DC_OUT" | tail -20)
    deny_or_warn "Coverage below threshold (${threshold}%).

$SUMMARY

Add tests for uncovered lines."
    return 1
  fi
  return 0
}

run_full_gate() {
  local script
  script=$(find_check_pr_script) || {
    deny_or_warn "Full PR gate script not found (check-pr.sh).

Run bootstrap.sh to install engineering-standards, or ensure pre-pr-checklist skill is present."
    return 1
  }

  local OUTPUT RC
  OUTPUT=$(bash "$script" 2>&1) || RC=$?
  RC=${RC:-0}

  if [ "$RC" -ne 0 ]; then
    local SUMMARY
    SUMMARY=$(echo "$OUTPUT" | tail -40)
    deny_or_warn "Full PR readiness checks failed.

$SUMMARY

Fix all failing checks, then re-run:
  bash $script"
    return 1
  fi
  return 0
}
