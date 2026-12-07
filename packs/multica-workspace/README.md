# Multica Workspace Policy Pack (`packs/multica-workspace`)

> **中英對照使用手冊 / Bilingual Operations Guide**
> 本政策包完整遷移 Multica Workspace 嘅 `general-rules.md`（v11，原本 366 行）至低稀釋路由架構（`<30` 行）與確定性 Lifecycle Hooks。
> This pack migrates Multica Workspace `general-rules.md` (v11, 366 lines) into an anti-context-dilution trigger router (`<= 30` lines) plus deterministic Lifecycle Hooks.

---

## 1. 本 Pack 管啲咩？ / What This Pack Enforces

### A. 確定性硬阻斷 Hooks / Deterministic Hard-Block Hooks (`exit 2`)
除咗自動繼承 `core/` 嘅所有通用護欄（Clean-Slate 殘留鎖、禁 `git push --force`、禁複製 `.env`/私鑰、禁根目錄亂寫檔、私鑰/Token 掃描），本 Pack 額外強制執行：
In addition to all universal `core/` guardrails, this pack enforces:

- **`hooks/pre-tool.sh`（執行前攔截 / PreToolUse）**：
  1. **嚴禁 Agent 修改 Workspace Policy / Human-Only Workspace Policy Guard**：阻斷 `multica workspace update/edit/patch/set`、API 修改 `context`、以及直接寫入 `general-rules.md`（除非備份流程明確設定 `POLICY_ALLOW_BACKUP_SNAPSHOT=1`）。
  2. **Skill 收據閘（可選）/ Skill Receipt Gate (opt-in)**：當設定 `POLICY_ENFORCE_SKILL_GATES=1` 時，攔截未先跑 `gdrive-python-preflight`（缺少 `gdrive-preflight.ok` 收據）嘅 Google Drive 上傳指令。
- **`hooks/task-stop.sh`（結束前驗收 / Stop）**：
  1. **`squad.json` 精確校驗 / Exact 5-Field `squad.json` Validation**：檢查 `$TASK_DIR` 內任何 `squad.json` 必須精確只含 5 欄（`workspace_id`, `squad_id`, `name`, `leader_id`, `agent_member_ids`）、`agent_member_ids` 去重且排序、且 `leader_id` 必須喺名單內。

### B. 按需讀取嘅 5 份詳細規則 / 5 On-Demand Policy Specs (`policies/`)
- [scope-authority.md](policies/scope-authority.md)：授權邊界、證據與權限分離、Human-Only Policy Update 規則。
- [handover.md](policies/handover.md)：Agent 間 9 欄 Handover Note 與人類專用編號 `"Needed from you"` 清單。
- [delivery.md](policies/delivery.md)：可下載附件交付規定（禁用本地路徑／`file://`）。
- [gdrive-archive.md](policies/gdrive-archive.md)：Google Drive 歸檔（Root `0AGj44XmAb9dTUk9PVA`、指定 Uploader `e0470e08-1d8e-49ad-b973-c693bc04d9f6`、`google_drive_output` 映射與版本命名）。
- [github-backup.md](policies/github-backup.md)：雙 Repo 分工（`multica-skills-management` vs `multica_workspace_backup`）、Agent Slug 命名、自動派發備份、Global Codex Runtime 與 Squad 快照。

---

## 2. 邊部機要裝？邊部機唔使裝？ / Which Machines Need This Pack?

| 機器類型 / Machine Role | 要唔要裝？ / Install? | 說明 / Notes |
|---|---|---|
| **Multica 中控總機（只跑 Web/API/DB Docker）** | ❌ **唔使 / No** | 總機唔執行 Agent CLI，只需喺 Web UI 人手貼入 v12 Context。 |
| **核心受管 Runtime 機**（`Global Codex Runtime`、Drive Uploader Runtime、Governor Runtime、Claude Code Runtime） | ✅ **必裝 / Required** | 所有高風險操作都喺呢幾部機發生，裝齊 Hooks 提供物理防線。 |
| **同事個人 BYO Runtime**（普通研究／寫作） | ⚪ **可選 / Optional** | 冇裝亦唔會壞：`multica-context-v12-draft.md` 內置 GitHub Raw URL fallback 自動讀取 Policy；高權限操作應限制喺核心受管 Runtime。 |

---

## 3. 安全上線 4 步曲（含所有需人手操作步驟） / 4-Step Rollout & Human Manual Checklist

> **原則 / Principle**：先喺 **Staging Workspace** 驗證，再推去 **Production Workspace**。切勿未裝好 Runtime Hooks 就先覆蓋 Production Policy。

### Step 1（人手 / Manual）：喺 Multica 開輕量 Staging Workspace
- **中文**：
  1. 喺 Multica Web UI 建立一個獨立嘅 **Staging Workspace**（例如 prefix 設為 `STG`）。
  2. 唔使複製晒 37 隻 Agent——只需對 2–3 隻代表性 Agent（例如 `Agent & Skill Governor`、`Compliance-Agent`、加 1 隻 `-Codex` Agent）使用 Multica 內置嘅 **"Copy to workspace…"**（系統會自動剝走 `custom_env` 同 `mcp_config` 秘鑰，零誤觸 Production 風險）。
- **English**:
  1. Create an isolated **Staging Workspace** in Multica UI (e.g., issue prefix `STG`).
  2. Copy only 2–3 representative agents (`Agent & Skill Governor`, `Compliance-Agent`, plus one `-Codex` worker) using Multica's built-in **"Copy to workspace…"** action (which automatically strips `custom_env` and `mcp_config` secrets).

### Step 2（VM 安裝 + 人手驗證 / Runtime Install & Manual Verification）
喺綁定 Staging（以及稍後 Production 核心把關）嘅 **Linux Runtime 機** 執行：
Run on the **Linux Runtime VM(s)** executing your agents:

```bash
sudo git clone https://github.com/danielwan3147/agent-policies.git /opt/agent-policies
sudo chown -R "$USER:$USER" /opt/agent-policies
bash /opt/agent-policies/tests/run-tests.sh

# 安裝 Claude Code + Codex CLI + Generic Wrapper（全機 Runtime 生效）
/opt/agent-policies/install.sh --target=all --packs=multica-workspace --scope=user
```
*(若 Agent 跑喺 Docker Container 內，請先按根目錄 `README.md` 同 `adapters/docker-compose.snippet.yml` 加 `- /opt/agent-policies:/opt/agent-policies:ro` 唯讀掛載。)*

**人手必做檢查 / Required Manual Checks**:
1. **Codex 信任 / Codex Trust**：如使用 Codex CLI，入一次 Codex 執行 `/hooks` 核准信任（或於無界面腳本用 `/opt/agent-policies/adapters/generic-wrapper.sh --packs=multica-workspace -- codex ...`）。
2. **Canary 實證 / Canary Proof**：
   - 喺 Runtime VM 開住：`tail -f ~/.agent-policy-audit.log`
   - 叫 Staging Agent 執行：`echo __POLICY_HOOK_CANARY__`
   - **確認見到** Exit Code `2`（`[AGENT-POLICY-HOOK:pre-tool:canary]`）且 `audit.log` 寫入 `rule=canary | exit=2`。

### Step 3（人手限定 / HUMAN-ONLY）：手動更新 Multica Workspace Context 至 v12
> **紅線 / HARD RULE**：任何 Agent（包括 Governor）都**禁止**自動寫入 Multica Workspace Policy，以下步驟**必須由人類親自操作**。
> No agent (including Governor) may edit workspace policy. **A human must apply this manually.**

- **中文**：
  1. 打開 [multica-context-v12-draft.md](multica-context-v12-draft.md)（共 20 行，保留 `Policy version: workspace-general-v12` 標頭，現有 37 隻 Agent 嘅 `multica workspace get --output json` loader 完全相容）。
  2. **先貼去 Staging Workspace** 嘅 Workspace Context 欄位並儲存，跑一次正常任務 + 一次違規測試（例如叫 Agent 試改 Workspace Policy），確認正常任務零雜訊、違規即時被攔截。
  3. Staging 確認無誤後，再**人手貼入 Production Workspace** 嘅 Context 欄位並儲存。
  4. 儲存後，通知 `Agent & Skill Governor` 覆讀 `multica workspace get --output json` 並派發 `GitHub-Version-Manager` 備份 v12 快照。
- **English**:
  1. Open [multica-context-v12-draft.md](multica-context-v12-draft.md) (20 lines; keeps `Policy version: workspace-general-v12` so all 37 existing agents' `multica workspace get --output json` loader stays 100% compatible).
  2. **Paste into Staging Workspace Context first** and save. Run one normal task and one blocked test (e.g., asking an agent to edit workspace policy).
  3. Once verified in Staging, **manually paste into Production Workspace Context** and save.
  4. After saving, ask `Agent & Skill Governor` to re-read via `multica workspace get --output json` and dispatch `GitHub-Version-Manager` to back up the v12 snapshot.

### Step 4（治理分批 / Gradual Governance）：由 `Agent & Skill Governor` 分批瘦身各 Agent Instructions
- **中文**：
  1. **唔好一次過改晒 37 隻 Agent**。先揀 1–2 隻高頻依賴 Skill 嘅 Agent（例如 `Google-Drive-Upload-Agent`），叫 `Agent & Skill Governor` 按原有流程出 Change Plan -> 經你 Approve -> 刪走重複長篇規則，收斂為「角色定義 + Skill 觸發清單」。
  2. 如要啟用 **Skill Receipt Gate**（強制先跑 `gdrive-python-preflight` 先准上傳 Drive），先經 Governor 更新該 Skill 腳本喺成功時呼叫 `policy_write_receipt gdrive-preflight`，然後喺該 Runtime 設定環境變數 `POLICY_ENFORCE_SKILL_GATES=1`。
  3. 穩定後再分批處理其餘 Agent（記住 Governor 自己嘅 Instruction 按規矩仍由人類手動更新）。
- **English**:
  1. **Do not rewrite all 37 agents at once.** Start with 1–2 skill-heavy agents (e.g., `Google-Drive-Upload-Agent`): have `Agent & Skill Governor` submit a Change Plan -> you approve -> slim prompts down to role definition + skill triggers.
  2. To activate **Skill Receipt Gates** (e.g., blocking Drive uploads until `gdrive-python-preflight` runs), update the preflight Skill script to call `policy_write_receipt gdrive-preflight`, then set `POLICY_ENFORCE_SKILL_GATES=1` on that Runtime.
  3. Roll out remaining agents in batches (Governor's own instructions remain human-applied).

---

## 4. 給 `Agent & Skill Governor` 嘅直接指令範本 / Ready-to-Paste Prompts for `Agent & Skill Governor`

> **前提 / Prerequisite**：請先完成上面 Step 1–3（確認 Runtime Hooks 已生效，且你已**人手**將 `workspace-general-v12` 貼入 Multica UI），再開新 Chat 貼入以下指令。
> Complete Steps 1–3 first (runtime hooks verified + `workspace-general-v12` manually pasted into Multica UI), then open a new chat with `Agent & Skill Governor` and paste Prompt 1.

### Prompt 1（第一階段：Pilot 測試 2–3 隻 Agent -> 等你 Approve -> 驗證） / Phase 1: Pilot Batch (2–3 Agents)

````markdown
Load the current live workspace policy (`multica workspace get --output json`) first and confirm we are on `workspace-general-v12` (backed by the external `agent-policies` hooks and on-demand policy router).

### Goal
We want to slim down agent system prompts across this workspace to eliminate context dilution, now that workspace-wide guardrails and detailed policies are handled by `workspace-general-v12` + runtime Lifecycle Hooks (`danielwan3147/agent-policies`).

### Phased Rollout Rule (Pilot First — DO NOT edit all agents at once)
1. **Audit & Inventory**: List all agents in this workspace, their current prompt line counts, and group them into rollout batches (Pilot Batch 1 + subsequent batches of ~5–8 agents).
2. **Draft Pilot Batch 1 ONLY (2–3 representative agents)**:
   - Pick 2–3 representative agents for the pilot (e.g., `Compliance-Agent` and 1–2 skill-heavy Codex agents such as `Google-Drive-Upload-Agent` or `Blog-Writing-Agent-Codex`).
   - Do **NOT** modify workspace policy or your own Governor instructions (both remain human-applied only; if your own prompt needs slimming later, provide a clearly labeled human-applied draft separately).
3. **Slimming Rules for Every Revised Agent Prompt**:
   - **KEEP**: The approved `multica workspace get --output json` policy loader, concise role identity, strict specialist boundaries, and a compact Assigned Skills trigger table.
   - **REMOVE**: Duplicated copies of workspace-wide rules (handover templates, Drive archival rules, GitHub backup procedures, generic safety prose) that are now covered by `workspace-general-v12` + on-demand policies + deterministic hooks.
   - **FIX**: Replace any outdated fixed rule numbers (e.g., "General Context Rule 5") with policy section/file names from `workspace-general-v12`.
   - **VERIFY**: Preserve all specialist-only rules and never drop required skill names or human-only policy boundaries.
4. **Deliverable Now (PLAN ONLY — DO NOT APPLY YET)**:
   - Post the full **CHANGE PLAN** for **Pilot Batch 1 only**, including:
     - Batch plan for the full workspace
     - Before/after line counts for each Pilot agent
     - Exact full proposed Markdown prompt for each Pilot agent
     - Self-audit checklist results & risks
     - Suggested smoke-test cases I should run on the Pilot agents after applying
   - Stop and wait for my explicit `approve` before applying Pilot Batch 1. Do not draft or apply Batch 2+ until I confirm Pilot Batch 1 passed testing.
````

### Prompt 2（第二階段：Pilot 通過後，分批推去其餘全部 Agent） / Phase 2: Rollout Remaining Agents in Batches

*(Pilot 測試無問題後，喺同一個 Chat 貼入以下指令 / Paste in the same chat once Pilot Batch 1 passes testing)*

````markdown
Pilot Batch 1 testing passed. Let's roll out the same slimming pattern to the remaining workspace agents.

### Next Steps
1. Proceed **one batch at a time** (5–8 agents per batch) in the order from your inventory.
2. For each batch, post a complete **CHANGE PLAN** (before/after line counts, full proposed prompts, self-audit) and wait for my explicit `approve` before applying via `multica agent CLI`.
3. After each approved batch is applied and verified, preserve the exact snapshots and dispatch backup to `GitHub-Version-Manager` under standing authorization, reporting applied changes and backup dispatch status separately.
4. Skip your own Governor instructions during CLI apply—at the very end, output a clearly labeled **human-applied draft** for your own instructions if any slimming is recommended.

Start by posting the CHANGE PLAN for **Batch 2**.
````
