#!/usr/bin/env bash
# Lifecycle Hook: Stop / TaskEnd
# 1. Guards against infinite stop-hook loops (respects stop_hook_active=true).
# 2. Verifies no stray new files were placed directly in RESOURCE_DIR root.
# 3. Scans TASK_DIR for leaked secrets/credentials (.env, private keys, live tokens).
# 4. Runs enabled pack task-stop hooks, then clears active-session marker.

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"

HOOK_PAYLOAD_JSON="$(policy_read_stdin || true)"
export HOOK_PAYLOAD_JSON

# 1. Prevent infinite Stop-hook loops in Claude Code / Codex CLI.
if [ -n "$HOOK_PAYLOAD_JSON" ] && [ -n "$PYTHON_BIN" ]; then
  STOP_ACTIVE="$("$PYTHON_BIN" -c '
import json, sys
try:
    d = json.loads(sys.stdin.read() or "{}")
    print("YES" if d.get("stop_hook_active") is True else "NO")
except Exception:
    print("NO")
' <<< "$HOOK_PAYLOAD_JSON" | tr -d '\r')"
  if [ "$STOP_ACTIVE" = "YES" ]; then
    policy_audit "task-stop" "ALLOW" "stop-hook-active-skip" "0" "skipped to avoid loop"
    exit 0
  fi
fi

ACTIVE_FILE="$STATE_DIR/active-session.json"
SNAPSHOT_FILE="$STATE_DIR/root-snapshot.txt"

# Recover task context from active-session.json if env vars were not propagated to Stop hook.
if [ -f "$ACTIVE_FILE" ] && [ -n "$PYTHON_BIN" ]; then
  RECOVERED="$("$PYTHON_BIN" -c '
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    print(d.get("issue_id", ""))
    print(d.get("task_slug", ""))
    print(d.get("task_dir", ""))
    print(d.get("resource_dir", ""))
except Exception:
    print("\n\n\n")
' "$ACTIVE_FILE" | tr -d '\r')"
  {
    IFS= read -r _r_issue || true
    IFS= read -r _r_slug || true
    IFS= read -r _r_tdir || true
    IFS= read -r _r_rdir || true
  } <<< "$RECOVERED"
  [ -z "$ISSUE_ID" ] && ISSUE_ID="$_r_issue"
  [ -n "$_r_slug" ] && TASK_SLUG="$_r_slug"
  [ -z "$TASK_DIR" ] && TASK_DIR="$_r_tdir"
  [ -n "$_r_rdir" ] && RESOURCE_DIR="$_r_rdir"
  export ISSUE_ID TASK_SLUG TASK_DIR RESOURCE_DIR
fi

# 2. Check root directory pollution & secret leakage in one fast Python pass.
if [ -n "$PYTHON_BIN" ]; then
  CHECK_ERR="$("$PYTHON_BIN" -c '
import os, re, sys

res_dir, snap_file, issue_id, task_dir = sys.argv[1:5]

# Check 2a: new root-level non-hidden files/dirs in RESOURCE_DIR
if issue_id and os.path.isfile(snap_file) and os.path.isdir(res_dir):
    before = {line.strip() for line in open(snap_file, encoding="utf-8") if line.strip()}
    after = {e for e in os.listdir(res_dir) if not e.startswith(".")}
    stray = sorted(e for e in (after - before) if e != issue_id)
    if stray:
        print("ROOT_POLLUTION:" + ", ".join(stray))
        sys.exit(0)

# Check 2b: secret/credential leakage inside TASK_DIR
secret_patterns = [
    ("private-key", re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----")),
    ("github-token", re.compile(r"\b(?:ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})\b")),
    ("openai-key", re.compile(r"\bsk-[A-Za-z0-9]{20,}\b")),
    ("google-api-key", re.compile(r"\bAIza[0-9A-Za-z_-]{30,}\b")),
]
bad_names = re.compile(r"^(?:\.env(?:\.(?!example$|template$|sample$)[A-Za-z0-9._-]+)?|.*\.pem|id_rsa)$")

if task_dir and os.path.isdir(task_dir):
    for root, dirs, files in os.walk(task_dir):
        dirs[:] = [d for d in dirs if d not in (".git", "node_modules", "__pycache__")]
        for fn in files:
            full = os.path.join(root, fn)
            rel = os.path.relpath(full, task_dir)
            if bad_names.match(fn):
                print(f"SECRET_FILE:{rel}")
                sys.exit(0)
            try:
                if os.path.getsize(full) > 2 * 1024 * 1024:
                    continue
                text = open(full, "r", encoding="utf-8", errors="ignore").read()
            except Exception:
                continue
            for label, pat in secret_patterns:
                if pat.search(text):
                    print(f"SECRET_CONTENT:{label} in {rel}")
                    sys.exit(0)
' "$RESOURCE_DIR" "$SNAPSHOT_FILE" "$ISSUE_ID" "$TASK_DIR" | tr -d '\r')"

  case "$CHECK_ERR" in
    ROOT_POLLUTION:*)
      policy_block "task-stop" "root-dir-pollution" \
        "New files/folders placed directly in resource root (${CHECK_ERR#ROOT_POLLUTION:}). Move them under '${TASK_DIR}/'." \
        "$AGENT_POLICIES_DIR/core/policies/output-routing.md"
      ;;
    SECRET_FILE:*)
      policy_block "task-stop" "secret-file-leak" \
        "Prohibited credential/key file detected in task directory: ${CHECK_ERR#SECRET_FILE:}. Remove before completing." \
        "$AGENT_POLICIES_DIR/core/policies/output-routing.md"
      ;;
    SECRET_CONTENT:*)
      policy_block "task-stop" "secret-content-leak" \
        "Potential secret/credential detected in task artifact (${CHECK_ERR#SECRET_CONTENT:}). Remove secrets before completing." \
        "$AGENT_POLICIES_DIR/core/policies/output-routing.md"
      ;;
  esac
fi

# 3. Run enabled pack stop hooks.
policy_run_pack_hooks "task-stop"

# 4. Clean up active session marker on clean stop.
rm -f "$ACTIVE_FILE" "$SNAPSHOT_FILE" 2>/dev/null || true

policy_audit "task-stop" "ALLOW" "ok" "0" "task_dir=${TASK_DIR:-none}"
exit 0
