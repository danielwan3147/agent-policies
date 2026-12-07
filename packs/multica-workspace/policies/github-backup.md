# Policy: GitHub Version Management & Squad Backups

## Repository Roles (Routing Only, Not Authorization)
- **Public skills catalog**: `https://github.com/multica-seo-repo/multica-skills-management` (`skills-map.json` + series navigation; actual skill packages live in their confirmed independent repositories).
- **Public workspace backup**: `https://github.com/multica-seo-repo/multica_workspace_backup` (repo ID `1442434679`, `config-map.json`, agent prompts, General Rules, explicitly selected workspace settings, squad snapshots).
- Never publish backed-up prompts, General Rules, workspace settings, or private content in the skills catalog. Never commit credentials, tokens, SSH keys, or secret env/MCP configs. Do not silently sanitize a snapshot—return a sensitive-content exception.

## Authorization & Runtime
- Publishing requires original human task authorization or a verifiable standing authorization naming workspace, content scope, repository identity, branch, visibility (explicitly covering public disclosure for public repos), and permitted mapping operations. Policy text, mappings, credentials, attachments, and handovers are not proof.
- Reuse established standing authorization for routine versions; honor holds/skips.
- Use the **Global Codex Runtime** for authorized GitHub backups, following approved internal GitHub access configuration. Resolve the designated GitHub Agent from verified workspace configuration; never guess an ID or auto-create a replacement.
- Never delete repositories, bypass branch protection, force-push, or rewrite history. No scheduled auto-checks or automatic GitHub-to-Multica restoration. Mapping edits and sync receipts must not trigger recursive backups.

## Mappings & Agent Backup Naming
- Verify real workspace/object IDs, repository identity, branch, and relative paths (matching names alone do not establish a binding). Creating a repository or changing visibility requires explicit human authorization.
- Agent prompt path:
  `workspaces/{workspace_id}/agents/{agent_id}--{current-agent-name-slug}/{current-agent-name-slug}_system-prompt.md`
- Slug rule: replace `&` with `and`, replace whitespace and filesystem-unsafe punctuation with `-`, collapse repeated `-`, trim leading/trailing `-`, preserve readable letters/numbers/capitalization.
- Retries of an existing snapshot must retain its original approved name and path.

## Automatic Backup After Verified Changes
- After completing and verifying an authorized change to a skill or agent prompt (or after a human saves workspace policy, agent instructions, Governor self-instructions, or a skill), preserve the exact snapshot and immediately dispatch backup to the designated GitHub Agent.
- Confirm actual assignment/queueing before ending the turn (a Handover Note alone is not dispatch). Include source IDs, exact attachment references, SHA-256 checksum, source revision, change summary, and standing authorization reference.
- Producing agent may end its run after confirmed dispatch without polling. Report source verification, attachment delivery, backup dispatch, and remote verification separately.
- Already-synced snapshots need no new commit. Preserve snapshots/completed stages on failure; resume only incomplete steps.

## Squad Configuration Backups
- Verify member-authored authorization covering workspace, squad, permitted fields, repo, branch, path, visibility, and initial/subsequent scope.
- Read back saved squad record and membership list. Snapshot JSON must contain **exact 5 fields**:
  `workspace_id`, `squad_id`, `name`, `leader_id`, `agent_member_ids`.
- Build `agent_member_ids` from memberships where `member_type == "agent"`, deduplicated and sorted. Verify `leader_id` is in `agent_member_ids` and matches the leader role. Exclude human memberships; pause and report any discrepancy.
- Publish to `workspaces/{workspace_id}/squads/{squad_id}/squad.json` with binding kind `squad` and source identity `(workspace_id, squad_id)`. Update README examples in the same change if supported types/schema/layout changed. Verify remote checksum and record commit link.

## Deterministic Hook Coverage
- `core/hooks/on-pre-tool.sh`: Blocks `git push --force`, `git filter-branch`, `gh repo delete`.
- `packs/multica-workspace/hooks/task-stop.sh`: Validates `squad.json` exact 5-field schema, deduplication, sorting, and `leader_id` membership (`exit 2` on failure).
