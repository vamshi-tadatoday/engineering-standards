#!/usr/bin/env bash
# beforeShellExecution: gate `git commit` (fast) and `git push` (full PR checks).
# Respects .quality.yml: soft_launch, commit_gate, push_gate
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

if ! echo "$COMMAND" | grep -qE 'git\s+(commit|push)'; then
  echo '{"permission": "allow"}'
  exit 0
fi

if echo "$COMMAND" | grep -qE -- '--no-verify'; then
  jq -n '{
    permission: "ask",
    user_message: "Agent is attempting to bypass pre-commit hooks (--no-verify). Approve?",
    agent_message: "Use --no-verify only when explicitly authorized by the user."
  }'
  exit 0
fi

if echo "$COMMAND" | grep -qE 'git\s+commit'; then
  COMMIT_GATE=$(quality_config commit_gate pre-commit)
  case "$COMMIT_GATE" in
    none)
      echo '{"permission": "allow"}'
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
      run_pre_commit_gate || exit 0
      run_diff_cover_gate || exit 0
      ;;
  esac
elif echo "$COMMAND" | grep -qE 'git\s+push'; then
  PUSH_GATE=$(quality_config push_gate full)
  case "$PUSH_GATE" in
    none)
      echo '{"permission": "allow"}'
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
fi

echo '{"permission": "allow"}'
exit 0
