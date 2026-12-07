#!/usr/bin/env bash
# Multica Workspace Pack Hook: TaskStop
# Deterministically validates any squad.json produced in TASK_DIR against v11 exact 5-field rules.

set -uo pipefail
# shellcheck source=../../../core/hooks/_lib.sh
source "$AGENT_POLICIES_DIR/core/hooks/_lib.sh"

[ -z "${TASK_DIR:-}" ] && exit 0
[ ! -d "$TASK_DIR" ] && exit 0
[ -z "${PYTHON_BIN:-}" ] && exit 0

SQUAD_ERR="$("$PYTHON_BIN" -c '
import json, os, sys

task_dir = sys.argv[1]
required = {"workspace_id", "squad_id", "name", "leader_id", "agent_member_ids"}

for root, dirs, files in os.walk(task_dir):
    dirs[:] = [d for d in dirs if d not in (".git", "node_modules")]
    for fn in files:
        if fn != "squad.json":
            continue
        full = os.path.join(root, fn)
        rel = os.path.relpath(full, task_dir)
        try:
            data = json.load(open(full, encoding="utf-8"))
        except Exception as e:
            print(f"{rel}: invalid JSON ({e})")
            sys.exit(0)
        if not isinstance(data, dict):
            print(f"{rel}: top-level value must be a JSON object")
            sys.exit(0)
        keys = set(data.keys())
        if keys != required:
            missing = sorted(required - keys)
            extra = sorted(keys - required)
            print(f"{rel}: must contain exact 5 keys (missing={missing}, extra={extra})")
            sys.exit(0)
        for k in ("workspace_id", "squad_id", "name", "leader_id"):
            if not isinstance(data[k], str) or not data[k].strip():
                print(f"{rel}: field {k!r} must be a non-empty string")
                sys.exit(0)
        members = data["agent_member_ids"]
        if not isinstance(members, list) or not all(isinstance(x, str) and x.strip() for x in members):
            print(f"{rel}: agent_member_ids must be a list of non-empty strings")
            sys.exit(0)
        if len(members) != len(set(members)):
            print(f"{rel}: agent_member_ids contains duplicate IDs")
            sys.exit(0)
        if members != sorted(members):
            print(f"{rel}: agent_member_ids must be sorted")
            sys.exit(0)
        if data["leader_id"] not in members:
            print(f"{rel}: leader_id must be included in agent_member_ids")
            sys.exit(0)
' "$TASK_DIR" | tr -d '\r')"

if [ -n "$SQUAD_ERR" ]; then
  policy_block "task-stop" "multica-invalid-squad-json" \
    "Invalid squad.json snapshot (${SQUAD_ERR})." \
    "$AGENT_POLICIES_DIR/packs/multica-workspace/policies/github-backup.md"
fi

exit 0
