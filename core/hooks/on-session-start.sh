#!/usr/bin/env bash
# Lifecycle Hook: SessionStart
# 1. Clean-Slate check for stale/aborted sessions from a different ISSUE_ID.
# 2. Validates ISSUE_ID / TASK_SLUG, initializes {RESOURCE_DIR}/{ISSUE_ID}/{TASK_SLUG}/, snapshots root dir.
# 3. Dispatches enabled pack session-start hooks.

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"

HOOK_PAYLOAD_JSON="$(policy_read_stdin || true)"
export HOOK_PAYLOAD_JSON

mkdir -p "$STATE_DIR"
ACTIVE_FILE="$STATE_DIR/active-session.json"
SNAPSHOT_FILE="$STATE_DIR/root-snapshot.txt"

# 1. Clean-Slate check: detect leftover active session from another ISSUE_ID.
if [ -f "$ACTIVE_FILE" ] && [ -n "$PYTHON_BIN" ]; then
  PREV_ISSUE="$("$PYTHON_BIN" -c '
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    print(d.get("issue_id", ""))
except Exception:
    print("")
' "$ACTIVE_FILE" | tr -d '\r')"
  if [ -n "$PREV_ISSUE" ] && [ "$PREV_ISSUE" != "$ISSUE_ID" ]; then
    if [ "${POLICY_CLEAN_RESET:-0}" = "1" ]; then
      rm -f "$ACTIVE_FILE" "$SNAPSHOT_FILE"
    else
      policy_block "session-start" "clean-slate-stale-session" \
        "Detected interrupted/active session for previous issue '${PREV_ISSUE}' while starting '${ISSUE_ID:-unspecified}'. Isolate/archive prior state or re-run with POLICY_CLEAN_RESET=1." \
        "$AGENT_POLICIES_DIR/core/policies/clean-slate.md"
    fi
  fi
fi

# 2. Enforce strict ISSUE_ID when POLICY_STRICT=1.
if [ "${POLICY_STRICT:-0}" = "1" ] && [ -z "$ISSUE_ID" ]; then
  policy_block "session-start" "missing-issue-id" \
    "POLICY_STRICT=1 requires ISSUE_ID (or MULTICA_ISSUE_ID / TASK_ID) before starting work." \
    "$AGENT_POLICIES_DIR/core/policies/output-routing.md"
fi

# 3. Validate and initialize task directory when ISSUE_ID is provided.
if [ -n "$ISSUE_ID" ]; then
  policy_validate_segment "session-start" "ISSUE_ID" "$ISSUE_ID"
  policy_validate_segment "session-start" "TASK_SLUG" "$TASK_SLUG"
  mkdir -p "$TASK_DIR"

  # Snapshot non-hidden root entries on fresh issue start (preserve snapshot across same-issue resumes).
  if [ ! -f "$ACTIVE_FILE" ] || [ ! -f "$SNAPSHOT_FILE" ]; then
    "$PYTHON_BIN" -c '
import os, sys
root, out = sys.argv[1], sys.argv[2]
entries = sorted(e for e in os.listdir(root) if not e.startswith(".")) if os.path.isdir(root) else []
with open(out, "w", encoding="utf-8", newline="\n") as f:
    for e in entries:
        f.write(e + "\n")
' "$RESOURCE_DIR" "$SNAPSHOT_FILE"
  fi

  "$PYTHON_BIN" -c '
import datetime, json, os, sys
out, issue, slug, task_dir, res_dir, pid = sys.argv[1:7]
data = {
    "issue_id": issue,
    "task_slug": slug,
    "task_dir": task_dir,
    "resource_dir": res_dir,
    "pid": int(pid),
    "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
}
with open(out, "w", encoding="utf-8", newline="\n") as f:
    json.dump(data, f, indent=2)
' "$ACTIVE_FILE" "$ISSUE_ID" "$TASK_SLUG" "$TASK_DIR" "$RESOURCE_DIR" "$$"
fi

# 4. Run enabled pack hooks.
policy_run_pack_hooks "session-start"

policy_audit "session-start" "ALLOW" "ok" "0" "task_dir=${TASK_DIR:-none}"
exit 0
