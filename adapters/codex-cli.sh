#!/usr/bin/env bash
# Platform Adapter: OpenAI Codex CLI
# Generates/merges .codex/hooks.json (SessionStart, PreToolUse, Stop) and AGENTS.md (<=30 lines router).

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

CODEX_BASE="${CODEX_HOME:-${HOME}/.codex}"
if [ "$SCOPE" = "user" ]; then
  HOOKS_JSON="${CODEX_BASE}/hooks.json"
  AGENTS_MD="${CODEX_BASE}/AGENTS.md"
else
  HOOKS_JSON="${TARGET_PATH}/.codex/hooks.json"
  AGENTS_MD="${TARGET_PATH}/AGENTS.md"
fi

RENDERED="$(render_router_md "$RUNTIME_POLICIES_DIR" "$PACKS")"
merge_hooks_json "$HOOKS_JSON" "$RUNTIME_POLICIES_DIR" "$PACKS" "Bash|apply_patch|mcp__.*"
upsert_marked_md "$AGENTS_MD" "$RENDERED"

echo "[codex-cli] Updated $HOOKS_JSON and $AGENTS_MD (packs=${PACKS:-base-only})"
echo "[codex-cli] NOTE: Codex hashes untrusted hooks. Run '/hooks' once to trust this config, or wrap headless launches with adapters/generic-wrapper.sh."
