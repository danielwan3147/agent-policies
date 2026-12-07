#!/usr/bin/env bash
# Lifecycle Hook: PreToolUse
# Deterministic safety guardrails before tool execution.
# Accepts Claude Code / Codex CLI stdin JSON, or CLI flags: --tool <t> --command <c> --file <p>.

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_lib.sh
source "$SCRIPT_DIR/_lib.sh"

CLI_TOOL=""
CLI_CMD=""
CLI_FILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tool) CLI_TOOL="${2:-}"; shift 2 ;;
    --command) CLI_CMD="${2:-}"; shift 2 ;;
    --file) CLI_FILE="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done

HOOK_PAYLOAD_JSON="$(policy_read_stdin || true)"
export HOOK_PAYLOAD_JSON

# Extract tool_name, command, and target file_path from JSON payload (or CLI args).
HOOK_TOOL_NAME="$CLI_TOOL"
HOOK_COMMAND="$CLI_CMD"
HOOK_FILE_PATH="$CLI_FILE"

if [ -n "$HOOK_PAYLOAD_JSON" ] && [ -n "$PYTHON_BIN" ]; then
  PARSED="$("$PYTHON_BIN" -c '
import json, re, sys
raw = sys.stdin.read().strip()
tool = cmd = fpath = ""
try:
    d = json.loads(raw) if raw else {}
except Exception:
    d = {}
tool = str(d.get("tool_name") or d.get("tool") or "")
ti = d.get("tool_input") if isinstance(d.get("tool_input"), dict) else {}
cmd = str(ti.get("command") or ti.get("cmd") or "")
fpath = str(ti.get("file_path") or ti.get("path") or ti.get("target_file") or "")
# Codex apply_patch support: extract first target file if present.
if not fpath and isinstance(ti.get("patch"), str):
    m = re.search(r"\*\*\* (?:Add|Update|Delete) File:\s*(.+)", ti["patch"])
    if m:
        fpath = m.group(1).strip()
print(tool.replace("\n", " "))
print(cmd.replace("\n", " "))
print(fpath.replace("\n", " "))
' <<< "$HOOK_PAYLOAD_JSON" | tr -d '\r')"
  {
    IFS= read -r _t || true
    IFS= read -r _c || true
    IFS= read -r _f || true
  } <<< "$PARSED"
  [ -z "$HOOK_TOOL_NAME" ] && HOOK_TOOL_NAME="$_t"
  [ -z "$HOOK_COMMAND" ] && HOOK_COMMAND="$_c"
  [ -z "$HOOK_FILE_PATH" ] && HOOK_FILE_PATH="$_f"
fi

export HOOK_TOOL_NAME HOOK_COMMAND HOOK_FILE_PATH

# 1. Built-in harmless Canary test (proves hook interception independently of prompt rules).
if [[ "$HOOK_COMMAND" == *"__POLICY_HOOK_CANARY__"* ]]; then
  policy_block "pre-tool" "canary" \
    "Canary test verified — policy hooks are active on this runtime."
fi

# 2. Block destructive git operations (force-push, history rewrite, repo deletion).
if [ "${POLICY_ALLOW_FORCE_PUSH:-0}" != "1" ] && [ -n "$HOOK_COMMAND" ]; then
  if printf '%s' "$HOOK_COMMAND" | grep -Eq '(^|[;&|[:space:]])git[[:space:]]+push([[:space:]].*)?[[:space:]](--force|-f|--force-with-lease)([[:space:]]|$)'; then
    policy_block "pre-tool" "no-git-force-push" \
      "Force-pushing is prohibited. Resolve conflicts safely without rewriting shared history." \
      "$AGENT_POLICIES_DIR/packs/multica-workspace/policies/github-backup.md"
  fi
  if printf '%s' "$HOOK_COMMAND" | grep -Eq '(^|[;&|[:space:]])(git[[:space:]]+filter-branch|gh[[:space:]]+repo[[:space:]]+delete)([[:space:]]|$)'; then
    policy_block "pre-tool" "no-destructive-git" \
      "History rewrite or repository deletion is prohibited." \
      "$AGENT_POLICIES_DIR/packs/multica-workspace/policies/github-backup.md"
  fi
fi

# 3. Block copying credentials/secrets into task or resource directories.
if [ -n "$HOOK_COMMAND" ]; then
  if printf '%s' "$HOOK_COMMAND" | grep -Eq '(^|[;&|[:space:]])(cp|mv|install)[[:space:]]+[^;&|]*(^|[[:space:]/])(\.env(\.[A-Za-z0-9._-]+)?|[^[:space:]/]+\.pem|id_rsa|credentials[^[:space:]/]*\.json|service-account[^[:space:]/]*\.json)([[:space:]]|$)'; then
    # Allow copying .env.example / .env.template
    if ! printf '%s' "$HOOK_COMMAND" | grep -Eq '\.env\.(example|template|sample)'; then
      policy_block "pre-tool" "no-secret-copy" \
        "Copying credentials, private keys, or .env files into workspace/task artifacts is prohibited." \
        "$AGENT_POLICIES_DIR/core/policies/output-routing.md"
    fi
  fi
fi

# 4. Block writing files directly into RESOURCE_DIR root when ISSUE_ID is active.
if [ -n "$ISSUE_ID" ] && [ -n "$HOOK_FILE_PATH" ] && [ -n "$PYTHON_BIN" ]; then
  IS_ROOT_WRITE="$("$PYTHON_BIN" -c '
import os, sys
res, fp = os.path.abspath(sys.argv[1]), sys.argv[2]
if not os.path.isabs(fp):
    fp = os.path.join(os.environ.get("WORKSPACE_DIR", "."), fp)
fp = os.path.abspath(fp)
parent = os.path.dirname(fp)
base = os.path.basename(fp)
print("YES" if parent == res and not base.startswith(".") else "NO")
' "$RESOURCE_DIR" "$HOOK_FILE_PATH" | tr -d '\r')"
  if [ "$IS_ROOT_WRITE" = "YES" ]; then
    policy_block "pre-tool" "no-root-dir-write" \
      "Direct write to resource root ('${HOOK_FILE_PATH}') is prohibited. Write inside '${TASK_DIR}/' instead." \
      "$AGENT_POLICIES_DIR/core/policies/output-routing.md"
  fi
fi

# 5. Run enabled pack pre-tool hooks.
policy_run_pack_hooks "pre-tool"

policy_audit "pre-tool" "ALLOW" "ok" "0" "tool=${HOOK_TOOL_NAME:-cli}"
exit 0
