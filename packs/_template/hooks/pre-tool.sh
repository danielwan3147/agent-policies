#!/usr/bin/env bash
# Template Pack Hook: PreToolUse
# Copy packs/_template to packs/<your-app> and add deterministic checks here.
# Available vars: HOOK_TOOL_NAME, HOOK_COMMAND, HOOK_FILE_PATH, WORKSPACE_DIR, TASK_DIR.

set -uo pipefail
# shellcheck source=../../../core/hooks/_lib.sh
source "$AGENT_POLICIES_DIR/core/hooks/_lib.sh"

# Example: block production DB drop
# if printf '%s' "${HOOK_COMMAND:-}" | grep -Eiq 'DROP[[:space:]]+TABLE'; then
#   policy_block "pre-tool" "no-drop-table" "DROP TABLE is blocked." "$AGENT_POLICIES_DIR/packs/<your-app>/policies/example.md"
# fi

exit 0
