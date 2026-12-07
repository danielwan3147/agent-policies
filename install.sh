#!/usr/bin/env bash
# One-line idempotent installer/upgrader for agent-policies.
#
# Examples:
#   ./install.sh --target=claude --packs=multica-workspace --path=/srv/workspace
#   ./install.sh --target=codex  --packs=multica-workspace --scope=user
#   ./install.sh --target=all    --packs=multica-workspace --path=/srv/workspace --runtime-policies-dir=/opt/agent-policies

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="all"
TARGET_PATH="$PWD"
SCOPE="project"
PACKS=""
POLICIES_DIR="$REPO_DIR"
RUNTIME_POLICIES_DIR=""

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --target=claude|codex|generic|all   Target CLI adapter (default: all)
  --path=<dir>                        Workspace directory for project-scope installs (default: $PWD)
  --scope=project|user                Install into project dir or user home ~/.claude & ~/.codex (default: project)
  --packs=<csv>                       Comma-separated policy packs (e.g. multica-workspace). Empty = base only.
  --policies-dir=<dir>                Copy/sync agent-policies into this directory before wiring adapters
  --runtime-policies-dir=<dir>        Path written into hook configs (useful for Docker bind mounts like /opt/agent-policies)
  -h, --help                          Show this help
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --target=*) TARGET="${1#*=}"; shift ;;
    --target) TARGET="${2:-}"; shift 2 ;;
    --path=*) TARGET_PATH="${1#*=}"; shift ;;
    --path) TARGET_PATH="${2:-}"; shift 2 ;;
    --scope=*) SCOPE="${1#*=}"; shift ;;
    --scope) SCOPE="${2:-}"; shift 2 ;;
    --packs=*) PACKS="${1#*=}"; shift ;;
    --packs) PACKS="${2:-}"; shift 2 ;;
    --policies-dir=*) POLICIES_DIR="${1#*=}"; shift ;;
    --policies-dir) POLICIES_DIR="${2:-}"; shift 2 ;;
    --runtime-policies-dir=*) RUNTIME_POLICIES_DIR="${1#*=}"; shift ;;
    --runtime-policies-dir) RUNTIME_POLICIES_DIR="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ERROR: Unknown option '$1'" >&2; usage >&2; exit 1 ;;
  esac
done

case "$TARGET" in
  claude|codex|generic|all) ;;
  *) echo "ERROR: --target must be one of claude|codex|generic|all (got '$TARGET')" >&2; exit 1 ;;
esac

case "$SCOPE" in
  project|user) ;;
  *) echo "ERROR: --scope must be project or user (got '$SCOPE')" >&2; exit 1 ;;
esac

# Optional sync into --policies-dir if different from current repo dir.
if [ "$POLICIES_DIR" != "$REPO_DIR" ]; then
  mkdir -p "$POLICIES_DIR"
  cp -R "$REPO_DIR/core" "$REPO_DIR/packs" "$REPO_DIR/adapters" "$REPO_DIR/install.sh" "$POLICIES_DIR/"
fi

# Validate requested packs exist.
if [ -n "$PACKS" ]; then
  IFS=',' read -r -a _pack_arr <<< "$PACKS"
  for _raw in "${_pack_arr[@]}"; do
    _p="$(printf '%s' "$_raw" | tr -d '[:space:]')"
    [ -z "$_p" ] && continue
    if [ ! -d "$POLICIES_DIR/packs/$_p" ]; then
      echo "ERROR: Policy pack '$_p' not found under $POLICIES_DIR/packs/" >&2
      exit 1
    fi
  done
fi

# Ensure executable bits on Linux/macOS.
chmod +x "$POLICIES_DIR"/install.sh "$POLICIES_DIR"/core/hooks/*.sh "$POLICIES_DIR"/adapters/*.sh 2>/dev/null || true
find "$POLICIES_DIR/packs" -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true

export AGENT_POLICIES_DIR="$POLICIES_DIR"
RUNTIME_POLICIES_DIR="${RUNTIME_POLICIES_DIR:-$POLICIES_DIR}"

if [ "$SCOPE" = "project" ]; then
  mkdir -p "$TARGET_PATH"
fi

if [ "$TARGET" = "claude" ] || [ "$TARGET" = "all" ]; then
  bash "$POLICIES_DIR/adapters/claude-code.sh" \
    --path="$TARGET_PATH" --scope="$SCOPE" \
    --runtime-policies-dir="$RUNTIME_POLICIES_DIR" --packs="$PACKS"
fi

if [ "$TARGET" = "codex" ] || [ "$TARGET" = "all" ]; then
  bash "$POLICIES_DIR/adapters/codex-cli.sh" \
    --path="$TARGET_PATH" --scope="$SCOPE" \
    --runtime-policies-dir="$RUNTIME_POLICIES_DIR" --packs="$PACKS"
fi

if [ "$TARGET" = "generic" ] || [ "$TARGET" = "all" ]; then
  bash "$POLICIES_DIR/adapters/generic-wrapper.sh" --install \
    --path="$TARGET_PATH" \
    --runtime-policies-dir="$RUNTIME_POLICIES_DIR" --packs="$PACKS"
fi

echo "[install] Done (target=$TARGET, scope=$SCOPE, packs=${PACKS:-base-only}, runtime_dir=$RUNTIME_POLICIES_DIR)."
