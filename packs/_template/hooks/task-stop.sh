#!/usr/bin/env bash
# Template Pack Hook: TaskStop
# Copy packs/_template to packs/<your-app> and add deterministic completion checks here.

set -uo pipefail
# shellcheck source=../../../core/hooks/_lib.sh
source "$AGENT_POLICIES_DIR/core/hooks/_lib.sh"

# Example: verify required artifact or run linter/tests
# if [ -f "$WORKSPACE_DIR/package.json" ] && ! npm test --silent; then
#   policy_block "task-stop" "tests-failed" "Unit tests failed; fix before completing."
# fi

exit 0
