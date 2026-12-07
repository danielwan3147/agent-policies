#!/usr/bin/env bash
# Platform Adapter: Generic CLI Wrapper
# Enforces on-session-start.sh before launching any CLI agent and on-task-stop.sh after it exits.
# Usage:
#   generic-wrapper.sh [--packs=multica-workspace] [--] <agent-command> [args...]
# Or install shim mode (called by install.sh):
#   generic-wrapper.sh --install --path=<dir> --runtime-policies-dir=<dir> [--packs=<csv>]

set -uo pipefail

ADAPTER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AGENT_POLICIES_DIR="${AGENT_POLICIES_DIR:-$(cd "$ADAPTER_DIR/.." && pwd)}"
export AGENT_POLICIES_DIR

INSTALL_MODE=0
TARGET_PATH="$PWD"
RUNTIME_POLICIES_DIR="$AGENT_POLICIES_DIR"
PACKS="${POLICY_PACKS:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --install) INSTALL_MODE=1; shift ;;
    --path=*) TARGET_PATH="${1#*=}"; shift ;;
    --path) TARGET_PATH="${2:-}"; shift 2 ;;
    --runtime-policies-dir=*) RUNTIME_POLICIES_DIR="${1#*=}"; shift ;;
    --runtime-policies-dir) RUNTIME_POLICIES_DIR="${2:-}"; shift 2 ;;
    --packs=*) PACKS="${1#*=}"; shift ;;
    --packs) PACKS="${2:-}"; shift 2 ;;
    --) shift; break ;;
    *) break ;;
  esac
done

if [ "$INSTALL_MODE" -eq 1 ]; then
  SHIM_DIR="${TARGET_PATH}/.agent-policies"
  SHIM_FILE="${SHIM_DIR}/policy-run"
  mkdir -p "$SHIM_DIR"
  cat > "$SHIM_FILE" <<EOF
#!/usr/bin/env bash
export AGENT_POLICIES_DIR="${RUNTIME_POLICIES_DIR}"
export POLICY_PACKS="\${POLICY_PACKS:-${PACKS}}"
exec bash "${RUNTIME_POLICIES_DIR}/adapters/generic-wrapper.sh" "\$@"
EOF
  chmod +x "$SHIM_FILE" 2>/dev/null || true
  echo "[generic-wrapper] Installed wrapper shim at $SHIM_FILE (packs=${PACKS:-base-only})"
  exit 0
fi

if [ $# -eq 0 ]; then
  echo "Usage: generic-wrapper.sh [--packs=<csv>] [--] <agent-command> [args...]" >&2
  exit 1
fi

export POLICY_PACKS="$PACKS"

# 1. Pre-flight SessionStart hook (abort immediately on Exit Code 2).
POLICY_NO_STDIN=1 bash "$AGENT_POLICIES_DIR/core/hooks/on-session-start.sh" </dev/null
START_RC=$?
if [ "$START_RC" -ne 0 ]; then
  exit "$START_RC"
fi

# 2. Run wrapped CLI agent.
"$@"
AGENT_RC=$?

# 3. Post-run TaskStop verification hook (Exit Code 2 overrides clean agent exit).
POLICY_NO_STDIN=1 bash "$AGENT_POLICIES_DIR/core/hooks/on-task-stop.sh" </dev/null
STOP_RC=$?
if [ "$STOP_RC" -eq 2 ]; then
  exit 2
fi

exit "$AGENT_RC"
