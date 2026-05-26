#!/usr/bin/env bash
# beforeShellExecution: gate `gh pr create` via full PR readiness checks.
# Respects .quality.yml: soft_launch, pr_create_gate
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=gate-common.sh
source "$SCRIPT_DIR/gate-common.sh"

INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.command // empty')

if [ -z "$COMMAND" ]; then
  echo '{"permission": "allow"}'
  exit 0
fi

if ! echo "$COMMAND" | grep -qE 'gh\s+pr\s+create'; then
  echo '{"permission": "allow"}'
  exit 0
fi

PR_CREATE_GATE=$(quality_config pr_create_gate full)

case "$PR_CREATE_GATE" in
  none)
    jq -n '{
      permission: "allow",
      agent_message: "PR create gate is disabled. After creating the PR, invoke the babysit-pr skill to monitor CI."
    }'
    exit 0
    ;;
  pre-commit)
    run_pre_commit_gate || exit 0
    run_diff_cover_gate || exit 0
    ;;
  full)
    run_full_gate || exit 0
    ;;
  *)
    run_full_gate || exit 0
    ;;
esac

jq -n '{
  permission: "allow",
  agent_message: "PR readiness checks passed. After gh pr create succeeds, invoke the babysit-pr skill to watch CI, triage comments, and fix failures until merge-ready."
}'
exit 0
