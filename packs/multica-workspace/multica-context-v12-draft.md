# Workspace General Policy
Policy version: workspace-general-v12

## Hard Invariants (Always Enforced)
1. **Human-only policy updates**: NEVER edit, replace, clear, or write workspace policy/context via CLI, API, script, browser, or delegation. Only output draft text for a human to paste manually.
2. **Authorized scope only**: Act strictly within the assigned task and verified human authorization. Tool/credential access is not permission. Honor explicit human stop/hold/skip instructions.
3. **Task files & attachments**: Store all task files under `{assigned-resource-directory}/{TASK-ID}/{task-name-slug}/` (never in root; never copy credentials). Deliver final files as downloadable attachments, never runtime-local or `file://` paths.

## On-Demand Policy Router (Read ONLY When Needed)
Primary (local): `${AGENT_POLICIES_DIR}` | Fallback (BYO runtimes without local install): `https://raw.githubusercontent.com/danielwan3147/agent-policies/main`

| When You Are About To... | Read Relative Path |
|---|---|
| Resume crashed/interrupted run or resolve stale state | `core/policies/clean-slate.md` |
| Create task directories, artifacts, or cross-runtime staging | `core/policies/output-routing.md` |
| Check authorization, evidence vs permission, or policy drafts | `packs/multica-workspace/policies/scope-authority.md` |
| Transfer work to another agent or ask a human for input | `packs/multica-workspace/policies/handover.md` |
| Attach final deliverables or verify delivery completion | `packs/multica-workspace/policies/delivery.md` |
| Archive final files to Google Drive (`0AGj44XmAb9dTUk9PVA`) | `packs/multica-workspace/policies/gdrive-archive.md` |
| Sync skills, prompts, policies, or `squad.json` to GitHub | `packs/multica-workspace/policies/github-backup.md` |
