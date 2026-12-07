# Policy: Deterministic Skill Gate (Receipt Pattern)

## Purpose
Ensure agents actually execute required prerequisite Skills and bundled scripts instead of skipping steps or improvising ad-hoc code when instructions are long.

## How the Receipt Gate Works
1. **Prerequisite Skill writes a receipt**: When a required preflight/setup/validation Skill succeeds, its script calls `policy_write_receipt <gate-name>` (creating `$STATE_DIR/receipts/<gate-name>.ok`).
2. **Downstream action checks the receipt**: Before executing the protected action (e.g., uploading to Drive, publishing to CMS, deploying to prod), a pack's `pre-tool.sh` calls `policy_require_receipt pre-tool <gate-name> "<hint>"`.
3. **Hard block on skip**: If the receipt is missing, the hook exits with code `2` and tells the agent the exact prerequisite Skill to run first.
4. **No ad-hoc bypass**: Use bundled Skill scripts rather than recreating gated workflows in ad-hoc `python3 -c` or raw `curl` calls.

## Enabling Skill Gates
- Set `POLICY_ENFORCE_SKILL_GATES=1` in the runtime environment once the corresponding Skills have been updated to emit receipts.
- Keep `POLICY_ENFORCE_SKILL_GATES=0` (default) during initial rollout so existing Skills continue working uninterrupted until upgraded.
