#!/usr/bin/env bash
# Multica Workspace Pack Hook: PreToolUse
# 1. Hard-blocks agent-written workspace policy/context updates (human-applied only).
# 2. Optional Skill Receipt Gate for Google Drive uploads when POLICY_ENFORCE_SKILL_GATES=1.

set -uo pipefail
# shellcheck source=../../../core/hooks/_lib.sh
source "$AGENT_POLICIES_DIR/core/hooks/_lib.sh"

CMD="${HOOK_COMMAND:-}"
FPATH="${HOOK_FILE_PATH:-}"
SCOPE_POLICY="$AGENT_POLICIES_DIR/packs/multica-workspace/policies/scope-authority.md"

# 1. Human-only workspace policy update boundary (CLI / API / direct file write).
if [ -n "$CMD" ]; then
  if printf '%s' "$CMD" | grep -Eiq '(^|[;&|[:space:]])multica[[:space:]]+workspace[[:space:]]+(update|edit|patch|set|context|policy)([[:space:]]|$)'; then
    policy_block "pre-tool" "multica-human-only-policy" \
      "Workspace policy updates are human-applied only. Do not modify workspace policy/context via multica CLI; output draft text for a human instead." \
      "$SCOPE_POLICY"
  fi
  if printf '%s' "$CMD" | grep -Eiq '(curl|http|wget|python[0-9.]*)[^;&|]*/workspaces/[^;&|]*(PUT|PATCH|POST|--method[[:space:]]+(PUT|PATCH)|-X[[:space:]]*(PUT|PATCH))' \
     && printf '%s' "$CMD" | grep -Eiq '(context|general-rules|policy)'; then
    policy_block "pre-tool" "multica-human-only-policy-api" \
      "Workspace policy/context API mutation is prohibited. Provide draft text for manual human application." \
      "$SCOPE_POLICY"
  fi
fi

if [ -n "$FPATH" ]; then
  # Allow GitHub backup commits ONLY when explicitly authorized via POLICY_ALLOW_BACKUP_SNAPSHOT=1.
  if [ "${POLICY_ALLOW_BACKUP_SNAPSHOT:-0}" != "1" ] && printf '%s' "$FPATH" | grep -Eiq '(^|[/\\])(general-rules\.md|workspace[-_ ]general[-_ ]policy[^/\\]*)$'; then
    policy_block "pre-tool" "multica-human-only-policy-file" \
      "Direct modification of workspace general policy file ('${FPATH}') is blocked. Provide draft text for manual human update." \
      "$SCOPE_POLICY"
  fi
fi

# 2. Skill Receipt Gate (opt-in via POLICY_ENFORCE_SKILL_GATES=1 during Step 4 rollout).
if [ "${POLICY_ENFORCE_SKILL_GATES:-0}" = "1" ] && [ -n "$CMD" ]; then
  if printf '%s' "$CMD" | grep -Eiq '(service-account-gdrive-upload|googleapiclient.*drive)'; then
    policy_require_receipt "pre-tool" "gdrive-preflight" \
      "Run gdrive-python-preflight and gdrive-registry-setup skills first (missing receipt 'gdrive-preflight')." \
      "$AGENT_POLICIES_DIR/packs/multica-workspace/policies/gdrive-archive.md"
  fi
fi

exit 0
