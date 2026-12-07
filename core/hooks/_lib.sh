#!/usr/bin/env bash
# Shared helper library for core and pack lifecycle hooks.
# Contract: silent stdout + exit 0 on ALLOW; concise stderr + exit 2 on BLOCK.

set -uo pipefail

if [ -z "${AGENT_POLICIES_DIR:-}" ]; then
  _LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AGENT_POLICIES_DIR="$(cd "$_LIB_DIR/../.." && pwd)"
fi
export AGENT_POLICIES_DIR

# Resolve workspace, resource, and task identifiers with multi-platform fallbacks.
WORKSPACE_DIR="${WORKSPACE_DIR:-${CLAUDE_PROJECT_DIR:-${CODEX_PROJECT_DIR:-$PWD}}}"
RESOURCE_DIR="${RESOURCE_DIR:-${MULTICA_RESOURCE_DIR:-$WORKSPACE_DIR}}"
ISSUE_ID="${ISSUE_ID:-${MULTICA_ISSUE_ID:-${TASK_ID:-}}}"
TASK_SLUG="${TASK_SLUG:-${MULTICA_TASK_SLUG:-default}}"
POLICY_PACKS="${POLICY_PACKS:-}"
POLICY_AUDIT_LOG="${POLICY_AUDIT_LOG:-${HOME:-/tmp}/.agent-policy-audit.log}"
STATE_DIR="${POLICY_STATE_DIR:-$WORKSPACE_DIR/.agent-policy-state}"

TASK_DIR="${TASK_DIR:-}"
if [ -z "$TASK_DIR" ] && [ -n "$ISSUE_ID" ]; then
  TASK_DIR="$RESOURCE_DIR/$ISSUE_ID/$TASK_SLUG"
fi

export WORKSPACE_DIR RESOURCE_DIR ISSUE_ID TASK_SLUG TASK_DIR POLICY_PACKS POLICY_AUDIT_LOG STATE_DIR

# Pick a real Python 3 interpreter (avoids Windows Store python3 stub).
policy_detect_python() {
  if [ -n "${PYTHON_BIN:-}" ]; then
    echo "$PYTHON_BIN"
    return 0
  fi
  local cand
  for cand in python3 python; do
    if command -v "$cand" >/dev/null 2>&1 && "$cand" -c "import sys; assert sys.version_info[0] >= 3" >/dev/null 2>&1; then
      echo "$cand"
      return 0
    fi
  done
  return 1
}

PYTHON_BIN="$(policy_detect_python || true)"
export PYTHON_BIN

policy_audit() {
  local hook="$1" decision="$2" rule_id="$3" code="$4" detail="${5:-}"
  local ts
  ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "unknown-ts")"
  mkdir -p "$(dirname "$POLICY_AUDIT_LOG")" 2>/dev/null || true
  printf '%s | %s | %s | rule=%s | exit=%s | issue=%s | %s\n' \
    "$ts" "$hook" "$decision" "$rule_id" "$code" "${ISSUE_ID:-none}" "$detail" \
    >> "$POLICY_AUDIT_LOG" 2>/dev/null || true
}

policy_block() {
  local hook="$1" rule_id="$2" msg="$3" policy_ref="${4:-}"
  policy_audit "$hook" "BLOCK" "$rule_id" "2" "$msg"
  printf '[AGENT-POLICY-HOOK:%s:%s] BLOCKED: %s\n' "$hook" "$rule_id" "$msg" >&2
  if [ -n "$policy_ref" ]; then
    printf 'Read policy: %s\n' "$policy_ref" >&2
  fi
  exit 2
}

policy_validate_segment() {
  local hook="$1" label="$2" val="$3"
  if [ -z "$val" ] || [ "$val" = "." ] || [ "$val" = ".." ] || [[ "$val" == *"/"* ]] || [[ "$val" == *"\\"* ]] || [[ "$val" == *".."* ]]; then
    policy_block "$hook" "invalid-path-segment" "Unsafe ${label} value '${val}' (path traversal or separators disallowed)." "$AGENT_POLICIES_DIR/core/policies/output-routing.md"
  fi
}

policy_read_stdin() {
  [ "${POLICY_NO_STDIN:-0}" = "1" ] && return 0
  [ -t 0 ] && return 0
  local first_char=""
  # Timeout prevents hanging when invoked under headless daemons with an open non-TTY pipe.
  if IFS= read -r -t 0.1 -N 1 first_char 2>/dev/null; then
    printf '%s' "$first_char"
    cat
  fi
}

policy_write_receipt() {
  local name="$1" note="${2:-ok}"
  mkdir -p "$STATE_DIR/receipts"
  printf '%s | %s\n' "$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo ok)" "$note" > "$STATE_DIR/receipts/${name}.ok"
}

policy_require_receipt() {
  local hook="$1" name="$2" hint="$3" policy_ref="${4:-$AGENT_POLICIES_DIR/core/policies/skill-gate.md}"
  if [ ! -f "$STATE_DIR/receipts/${name}.ok" ]; then
    policy_block "$hook" "missing-skill-receipt:${name}" "$hint" "$policy_ref"
  fi
}

policy_run_pack_hooks() {
  local event="$1"
  [ -z "${POLICY_PACKS:-}" ] && return 0
  local IFS=','
  local raw pack script rc
  for raw in $POLICY_PACKS; do
    pack="$(printf '%s' "$raw" | tr -d '[:space:]')"
    [ -z "$pack" ] && continue
    script="$AGENT_POLICIES_DIR/packs/$pack/hooks/${event}.sh"
    if [ -f "$script" ]; then
      bash "$script"
      rc=$?
      if [ "$rc" -eq 2 ]; then
        exit 2
      elif [ "$rc" -ne 0 ]; then
        # Non-blocking script error: log but do not halt agent flow.
        policy_audit "$event" "ERROR" "pack:${pack}" "$rc" "pack hook exited $rc"
      fi
    fi
  done
}
