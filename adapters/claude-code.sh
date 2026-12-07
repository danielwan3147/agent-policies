#!/usr/bin/env bash
# Platform Adapter: Claude Code
# Generates/merges .claude/settings.json (SessionStart, PreToolUse, Stop) and CLAUDE.md (<=30 lines router).

set -euo pipefail
ADAPTER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_adapter_lib.sh
source "$ADAPTER_DIR/_adapter_lib.sh"

TARGET_PATH="$PWD"
SCOPE="project"
RUNTIME_POLICIES_DIR="$AGENT_POLICIES_DIR"
PACKS=""

while [ $# -gt 0 ]; do
  case "$1" in
    --path=*) TARGET_PATH="${1#*=}"; shift ;;
    --path) TARGET_PATH="${2:-}"; shift 2 ;;
    --scope=*) SCOPE="${1#*=}"; shift ;;
    --scope) SCOPE="${2:-}"; shift 2 ;;
    --runtime-policies-dir=*) RUNTIME_POLICIES_DIR="${1#*=}"; shift ;;
    --runtime-policies-dir) RUNTIME_POLICIES_DIR="${2:-}"; shift 2 ;;
    --packs=*) PACKS="${1#*=}"; shift ;;
    --packs) PACKS="${2:-}"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

if [ "$SCOPE" = "user" ]; then
  SETTINGS_JSON="${HOME}/.claude/settings.json"
  CLAUDE_MD="${HOME}/.claude/CLAUDE.md"
else
  SETTINGS_JSON="${TARGET_PATH}/.claude/settings.json"
  CLAUDE_MD="${TARGET_PATH}/CLAUDE.md"
fi

RENDERED="$(render_router_md "$RUNTIME_POLICIES_DIR" "$PACKS")"
merge_hooks_json "$SETTINGS_JSON" "$RUNTIME_POLICIES_DIR" "$PACKS" "Bash|Write|Edit|MultiEdit"
upsert_marked_md "$CLAUDE_MD" "$RENDERED"

echo "[claude-code] Updated $SETTINGS_JSON and $CLAUDE_MD (packs=${PACKS:-base-only})"
