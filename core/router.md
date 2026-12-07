# Agent Workspace Policy Router

## Hard Invariants (Always Enforced)
1. Stay strictly within assigned task scope and verified human authorization.
2. Never overwrite/delete unrelated files or copy secrets/credentials into task outputs.
3. Keep all task inputs, working files, and outputs under `{RESOURCE_DIR}/{TASK-ID}/{task-name-slug}/`.

## On-Demand Trigger Router (Read ONLY When Triggered)
Base dir: `${AGENT_POLICIES_DIR}` (local). Do not preload unused policies.

| Trigger / Situation | Read Policy |
|---|---|
| Resuming after crash / stale lock / dirty workspace | `${AGENT_POLICIES_DIR}/core/policies/clean-slate.md` |
| Creating task folders, artifacts, or cross-runtime files | `${AGENT_POLICIES_DIR}/core/policies/output-routing.md` |
| Running gated Skills or preflight receipt checks | `${AGENT_POLICIES_DIR}/core/policies/skill-gate.md` |
<!-- PACK-ROUTES:START -->
<!-- PACK-ROUTES:END -->
