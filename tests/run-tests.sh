#!/usr/bin/env bash
# Automated test suite for agent-policies (core hooks, multica pack, skill gate, adapters, installer).

set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../core/hooks/_lib.sh
source "$REPO_DIR/core/hooks/_lib.sh"

if [ -z "${PYTHON_BIN:-}" ]; then
  echo "FATAL: python3 is required to run tests." >&2
  exit 1
fi

TMP_ROOT="$("$PYTHON_BIN" -c 'import tempfile; print(tempfile.mkdtemp().replace("\\", "/"))' | tr -d '\r')"
trap 'rm -rf "$TMP_ROOT"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local name="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    echo "  [PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $name (expected='$expected', actual='$actual')" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local name="$1" needle="$2" haystack="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    echo "  [PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $name (missing '$needle' in output: $haystack)" >&2
    FAIL=$((FAIL + 1))
  fi
}

echo "=== 1. LF Line Endings & Strict <= 30-Line Budget ==="
CRLF_COUNT="$("$PYTHON_BIN" -c '
import os, sys
root = sys.argv[1]
bad = []
for r, dirs, files in os.walk(root):
    dirs[:] = [d for d in dirs if d != ".git"]
    for f in files:
        if f.endswith((".sh", ".md", ".yml", ".json")):
            p = os.path.join(r, f)
            if b"\r\n" in open(p, "rb").read():
                bad.append(os.path.relpath(p, root))
print(len(bad))
if bad:
    sys.stderr.write("CRLF files: " + ", ".join(bad) + "\n")
' "$REPO_DIR" | tr -d '\r')"
assert_eq "Zero CRLF files across repo" "0" "$CRLF_COUNT"

ROUTER_LINES="$(wc -l < "$REPO_DIR/core/router.md" | tr -d ' ')"
assert_eq "core/router.md <= 30 lines ($ROUTER_LINES)" "1" "$([ "$ROUTER_LINES" -le 30 ] && echo 1 || echo 0)"

V12_LINES="$(wc -l < "$REPO_DIR/packs/multica-workspace/multica-context-v12-draft.md" | tr -d ' ')"
assert_eq "multica-context-v12-draft.md <= 30 lines ($V12_LINES)" "1" "$([ "$V12_LINES" -le 30 ] && echo 1 || echo 0)"

echo "=== 2. SessionStart Hook (Clean-Slate & Path Safety) ==="
WS="$TMP_ROOT/ws1"
RES="$TMP_ROOT/res1"
AUDIT="$TMP_ROOT/audit.log"
mkdir -p "$WS" "$RES"

OUT="$(WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" ISSUE_ID="SEO-101" TASK_SLUG="alpha" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-session-start.sh" 2>&1)"
RC=$?
assert_eq "Clean session start exits 0" "0" "$RC"
assert_eq "Clean session start emits zero stdout/stderr" "" "$OUT"
assert_eq "Task dir created" "1" "$([ -d "$RES/SEO-101/alpha" ] && echo 1 || echo 0)"

# Same-issue continuation succeeds
OUT="$(WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" ISSUE_ID="SEO-101" TASK_SLUG="alpha" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-session-start.sh" 2>&1)"
assert_eq "Same-issue continuation exits 0" "0" "$?"

# Different issue while prior session active blocks with exit 2
ERR="$(WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" ISSUE_ID="SEO-202" TASK_SLUG="beta" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-session-start.sh" 2>&1 >/dev/null)"
RC=$?
assert_eq "Cross-issue stale lock blocks with exit 2" "2" "$RC"
assert_contains "Stale lock stderr has hook tag" "[AGENT-POLICY-HOOK:session-start:clean-slate-stale-session]" "$ERR"

# Explicit clean reset recovers
WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" ISSUE_ID="SEO-202" TASK_SLUG="beta" POLICY_CLEAN_RESET=1 POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-session-start.sh" >/dev/null 2>&1
assert_eq "POLICY_CLEAN_RESET=1 recovers with exit 0" "0" "$?"

# Path traversal blocked
WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" ISSUE_ID="../evil" TASK_SLUG="x" POLICY_CLEAN_RESET=1 POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-session-start.sh" >/dev/null 2>&1
assert_eq "Path traversal ISSUE_ID blocks with exit 2" "2" "$?"

echo "=== 3. PreToolUse Hook (Canary, Base Guardrails, Multica Pack & Skill Gate) ==="
# Safe command silent exit 0
OUT="$(printf '{"tool_name":"Bash","tool_input":{"command":"git status"}}' | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" ISSUE_ID="SEO-202" TASK_SLUG="beta" POLICY_PACKS="multica-workspace" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" 2>&1)"
assert_eq "Safe command exits 0" "0" "$?"
assert_eq "Safe command is completely silent" "" "$OUT"

# Canary trigger
ERR="$(printf '{"tool_name":"Bash","tool_input":{"command":"echo __POLICY_HOOK_CANARY__"}}' | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" 2>&1 >/dev/null)"
assert_eq "Canary command blocks with exit 2" "2" "$?"
assert_contains "Canary stderr contains tag" "[AGENT-POLICY-HOOK:pre-tool:canary]" "$ERR"
assert_contains "Audit log recorded canary block" "rule=canary | exit=2" "$(cat "$AUDIT")"

# Git force push blocked
printf '{"tool_name":"Bash","tool_input":{"command":"git push --force origin main"}}' | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" >/dev/null 2>&1
assert_eq "git push --force blocks with exit 2" "2" "$?"

# Secret copy blocked, .env.example allowed
printf '{"tool_name":"Bash","tool_input":{"command":"cp /etc/secrets/.env ./out/"}}' | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" >/dev/null 2>&1
assert_eq "Copying .env blocks with exit 2" "2" "$?"

printf '{"tool_name":"Bash","tool_input":{"command":"cp .env.example ./out/"}}' | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" >/dev/null 2>&1
assert_eq "Copying .env.example allowed (exit 0)" "0" "$?"

# Direct root write blocked when ISSUE_ID active, task dir write allowed
printf '{"tool_name":"Write","tool_input":{"file_path":"%s/stray.txt"}}' "$RES" | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" ISSUE_ID="SEO-202" TASK_SLUG="beta" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" >/dev/null 2>&1
assert_eq "Direct write to RESOURCE_DIR root blocks (exit 2)" "2" "$?"

printf '{"tool_name":"Write","tool_input":{"file_path":"%s/SEO-202/beta/ok.txt"}}' "$RES" | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" ISSUE_ID="SEO-202" TASK_SLUG="beta" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" >/dev/null 2>&1
assert_eq "Write inside TASK_DIR allowed (exit 0)" "0" "$?"

# Multica pack: block multica workspace update (and confirm base-only does NOT block it)
ERR="$(printf '{"tool_name":"Bash","tool_input":{"command":"multica workspace update --context new"}}' | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" POLICY_PACKS="multica-workspace" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" 2>&1 >/dev/null)"
assert_eq "Multica pack blocks multica workspace update (exit 2)" "2" "$?"
assert_contains "Multica policy block tag present" "multica-human-only-policy" "$ERR"

printf '{"tool_name":"Bash","tool_input":{"command":"multica workspace update --context new"}}' | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" POLICY_PACKS="" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" >/dev/null 2>&1
assert_eq "Base-only mode isolates Multica rules (exit 0)" "0" "$?"

# Skill Receipt Gate test
printf '{"tool_name":"Bash","tool_input":{"command":"python3 service-account-gdrive-upload-v2.py"}}' | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" POLICY_PACKS="multica-workspace" POLICY_ENFORCE_SKILL_GATES=1 POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" >/dev/null 2>&1
assert_eq "Skill gate blocks upload without preflight receipt (exit 2)" "2" "$?"

(
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES"
  source "$REPO_DIR/core/hooks/_lib.sh"
  policy_write_receipt "gdrive-preflight" "verified"
)
printf '{"tool_name":"Bash","tool_input":{"command":"python3 service-account-gdrive-upload-v2.py"}}' | \
  WORKSPACE_DIR="$WS" RESOURCE_DIR="$RES" POLICY_PACKS="multica-workspace" POLICY_ENFORCE_SKILL_GATES=1 POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-pre-tool.sh" >/dev/null 2>&1
assert_eq "Skill gate allows upload after receipt exists (exit 0)" "0" "$?"

echo "=== 4. TaskStop Hook (Root Pollution, Secrets, Squad JSON, Loop Guard) ==="
WS2="$TMP_ROOT/ws2"
RES2="$TMP_ROOT/res2"
mkdir -p "$WS2" "$RES2"

# Start fresh session
WORKSPACE_DIR="$WS2" RESOURCE_DIR="$RES2" ISSUE_ID="SEO-303" TASK_SLUG="deliver" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-session-start.sh"

# Create stray root file -> blocked
echo "oops" > "$RES2/stray-root.md"
WORKSPACE_DIR="$WS2" RESOURCE_DIR="$RES2" POLICY_PACKS="multica-workspace" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-task-stop.sh" >/dev/null 2>&1
assert_eq "Root directory pollution blocks on stop (exit 2)" "2" "$?"
rm -f "$RES2/stray-root.md"

# Leak private key in task dir -> blocked
printf -- "-----BEGIN RSA PRIVATE KEY-----\nabc\n" > "$RES2/SEO-303/deliver/leak.txt"
WORKSPACE_DIR="$WS2" RESOURCE_DIR="$RES2" POLICY_PACKS="multica-workspace" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-task-stop.sh" >/dev/null 2>&1
assert_eq "Private key in task dir blocks on stop (exit 2)" "2" "$?"

# stop_hook_active=true bypasses loop even when violation exists
printf '{"stop_hook_active":true}' | \
  WORKSPACE_DIR="$WS2" RESOURCE_DIR="$RES2" POLICY_PACKS="multica-workspace" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-task-stop.sh" >/dev/null 2>&1
assert_eq "stop_hook_active=true prevents infinite loop (exit 0)" "0" "$?"
rm -f "$RES2/SEO-303/deliver/leak.txt"

# Invalid squad.json (unsorted & extra field) -> blocked
cat > "$RES2/SEO-303/deliver/squad.json" <<'EOF'
{"workspace_id":"w1","squad_id":"s1","name":"Team","leader_id":"b","agent_member_ids":["b","a"],"extra":1}
EOF
WORKSPACE_DIR="$WS2" RESOURCE_DIR="$RES2" POLICY_PACKS="multica-workspace" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-task-stop.sh" >/dev/null 2>&1
assert_eq "Invalid squad.json blocks on stop (exit 2)" "2" "$?"

# Valid squad.json -> silent exit 0 & clears active-session.json
cat > "$RES2/SEO-303/deliver/squad.json" <<'EOF'
{"workspace_id":"w1","squad_id":"s1","name":"Team","leader_id":"a","agent_member_ids":["a","b"]}
EOF
OUT="$(WORKSPACE_DIR="$WS2" RESOURCE_DIR="$RES2" POLICY_PACKS="multica-workspace" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/core/hooks/on-task-stop.sh" 2>&1)"
assert_eq "Clean stop with valid squad.json exits 0" "0" "$?"
assert_eq "Clean stop is completely silent" "" "$OUT"
assert_eq "Active session marker cleaned up" "0" "$([ -f "$WS2/.agent-policy-state/active-session.json" ] && echo 1 || echo 0)"

echo "=== 5. Installer Idempotency, Existing Config Preservation & Generic Wrapper ==="
PROJ="$TMP_ROOT/proj"
mkdir -p "$PROJ/.claude" "$PROJ/.codex"
echo '{"customSetting":true,"hooks":{"PreToolUse":[{"matcher":"Read","hooks":[{"type":"command","command":"echo custom"}]}]}}' > "$PROJ/.claude/settings.json"
echo '# Existing Team Notes' > "$PROJ/CLAUDE.md"
echo '{"existingKey":42}' > "$PROJ/.codex/hooks.json"

# Install TWICE to verify idempotency and custom runtime-policies-dir
bash "$REPO_DIR/install.sh" --target=all --packs=multica-workspace --path="$PROJ" --runtime-policies-dir=/opt/agent-policies >/dev/null
bash "$REPO_DIR/install.sh" --target=all --packs=multica-workspace --path="$PROJ" --runtime-policies-dir=/opt/agent-policies >/dev/null

VERIFY_INSTALL="$("$PYTHON_BIN" -c '
import json, sys
proj = sys.argv[1]
cs = json.load(open(f"{proj}/.claude/settings.json"))
assert cs["customSetting"] is True, "lost customSetting"
assert len(cs["hooks"]["SessionStart"]) == 1, "dup SessionStart"
pre_len = len(cs["hooks"]["PreToolUse"])
assert pre_len == 2, f"expected custom+managed PreToolUse, got {pre_len}"
assert len(cs["hooks"]["Stop"]) == 1, "dup Stop"
assert "/opt/agent-policies/core/hooks/on-pre-tool.sh" in cs["hooks"]["PreToolUse"][1]["hooks"][0]["command"]

cx = json.load(open(f"{proj}/.codex/hooks.json"))
assert cx["existingKey"] == 42, "lost existingKey"
assert len(cx["hooks"]["PreToolUse"]) == 1, "dup codex PreToolUse"

cmd = open(f"{proj}/CLAUDE.md").read()
assert "# Existing Team Notes" in cmd, "clobbered CLAUDE.md"
assert cmd.count("<!-- AGENT-POLICIES:START -->") == 1, "dup marker in CLAUDE.md"

amd = open(f"{proj}/AGENTS.md").read()
assert len(amd.splitlines()) <= 30, f"standalone AGENTS.md too long: {len(amd.splitlines())}"
assert "/opt/agent-policies/packs/multica-workspace/policies/github-backup.md" in amd
print("OK")
' "$PROJ" | tr -d '\r')"
assert_eq "Idempotent double-install preserves settings & <=30 lines" "OK" "$VERIFY_INSTALL"

# Generic wrapper end-to-end test (clean + dirty root block)
WR_WS="$TMP_ROOT/wr_ws"
WR_RES="$TMP_ROOT/wr_res"
mkdir -p "$WR_WS" "$WR_RES"
WORKSPACE_DIR="$WR_WS" RESOURCE_DIR="$WR_RES" ISSUE_ID="SEO-404" TASK_SLUG="wrap" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/adapters/generic-wrapper.sh" --packs=multica-workspace -- bash -c 'echo ok > "$RESOURCE_DIR/SEO-404/wrap/result.txt"'
assert_eq "Generic wrapper allows clean CLI run (exit 0)" "0" "$?"

WORKSPACE_DIR="$WR_WS" RESOURCE_DIR="$WR_RES" ISSUE_ID="SEO-405" TASK_SLUG="wrapbad" POLICY_AUDIT_LOG="$AUDIT" \
  bash "$REPO_DIR/adapters/generic-wrapper.sh" --packs=multica-workspace -- bash -c 'echo bad > "$RESOURCE_DIR/oops.txt"' >/dev/null 2>&1
assert_eq "Generic wrapper blocks dirty root file on stop (exit 2)" "2" "$?"

echo "========================================"
echo "Summary: PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
