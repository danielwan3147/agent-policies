# Policy: Task File Location & Output Routing

## Purpose
Keep every task's inputs, working files, logs, intermediate artifacts, and final outputs deterministically isolated in one traceable location.

## Rules
1. **Assigned task directory**: Store all downloaded inputs, working files, logs, intermediate artifacts, and final outputs under:
   `{assigned-resource-directory}/{TASK-ID}/{task-name-slug}/`
2. **Resolve before writing**: Resolve and record this directory before the first download or file write. If the assigned location or task identity cannot be resolved, ask before writing.
3. **No root-level pollution**: Never place new task files directly in `{assigned-resource-directory}` root.
4. **Stable identity**: Use the task's human-readable issue identifier (`TASK-ID` / `ISSUE_ID`) and a stable `task-name-slug`. A title change does not require renaming an established task directory.
5. **Read & write boundaries**:
   - Read task data only from authorized locations.
   - Never copy credentials, `.env` files, private keys, or secret tokens into task artifacts or attachments.
   - Do not move, delete, or overwrite existing files without authorization.
6. **Cross-runtime staging**: When work moves to another runtime, preserve the task identity and relative layout, but resolve a staging directory within that runtime's authorized boundary. A local path from another runtime is not automatically accessible or authorized.

## Deterministic Hook Coverage
- `core/hooks/on-session-start.sh`: Validates `ISSUE_ID`/`TASK_SLUG` (no path traversal) and snapshots root directory.
- `core/hooks/on-pre-tool.sh`: Blocks direct writes to root resource dir and blocks copying `.env`/private keys into task dir.
- `core/hooks/on-task-stop.sh`: Blocks root-level file pollution and scans `$TASK_DIR` for leaked secrets before completion.
