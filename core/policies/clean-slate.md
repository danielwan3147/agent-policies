# Policy: Clean-Slate & Interrupted Run Isolation

## Purpose
Prevent residue from a crashed, interrupted, or unrelated previous run from polluting the current task, while safely supporting intentional continuations of the same task.

## Rules
1. **Isolate prior interrupted runs**: If `on-session-start.sh` blocks because an active session marker belongs to a different `ISSUE_ID`, stop and inspect the leftover workspace state before modifying or deleting anything.
2. **Reuse on same-task continuation**: When resuming the same `ISSUE_ID` on the same runtime, reuse the existing `{RESOURCE_DIR}/{TASK-ID}/{task-name-slug}/` directory. Do not duplicate completed verified work.
3. **Unrelated failures do not block new work**: Historical failures from unrelated tasks must not block a new delivery.
4. **Respect explicit human stops/holds**: Never automatically restart work that a human explicitly stopped, held, or skipped.
5. **Safe recovery from stale lock**: Once you confirm leftover state from another `ISSUE_ID` is safely archived or isolated, re-initialize cleanly with `POLICY_CLEAN_RESET=1` (or let an operator clear `.agent-policy-state/active-session.json`).

## Deterministic Hook Coverage
- Enforced automatically by `core/hooks/on-session-start.sh` (Exit Code `2` on cross-issue stale lock).
