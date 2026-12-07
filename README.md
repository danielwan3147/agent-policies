# agent-policies — 通用型 Agent Workspace Policy 架構 / Tool-Agnostic Agent Policy Engine

一套**低注意力稀釋（Anti-Context-Dilution）、確定性優先（Deterministic First）、跨平台通用（Tool-Agnostic）**嘅 Agent 規則與 Lifecycle Hook 管理底座。
A **tool-agnostic, anti-context-dilution, event-driven** lifecycle hook and policy engine for CLI coding/automation agents (Claude Code, OpenAI Codex CLI, and any generic CLI).

---

## 1. 核心設計原則 / Core Design Principles

1. **極簡路由，拒絕 Context Dilution / Minimal Router (`<= 30` lines)**
   - 全局指令檔（`CLAUDE.md`、`AGENTS.md`）嚴格限制 **30 行以內**，只放不可違背鐵律 + 按需讀取路由表。
   - Global instruction files strictly stay **`<= 30` lines**—only hard invariants plus an on-demand trigger router.
2. **確定性優先 / Deterministic First (Silent Pass, Loud Block)**
   - 可程式驗證嘅規矩全部下沉至 `SessionStart`、`PreToolUse`、`Stop` Hook。正常通過時**完全靜音（零 stdout、`exit 0`）**；違規先將簡短錯誤同 Policy 路徑印至 `stderr` 並以 **Exit Code `2`** 阻斷，同時靜悄悄記錄到 `~/.agent-policy-audit.log`。
   - Programmatic rules run as lifecycle hooks. Clean runs emit **zero stdout (`exit 0`)**; violations print a tagged reason + policy pointer to `stderr`, abort with **Exit Code `2`**, and log to `~/.agent-policy-audit.log`.
3. **底座、場景包、平台三層分離 / Decoupled 3-Layer Architecture**
   - `core/`：100% 跨 App 通用底座（Clean-Slate、任務目錄歸檔、秘鑰防外洩、防 `git push --force`、Skill Receipt Gate）。
   - `packs/<pack-name>/`：可插拔嘅單一 Workspace／App 專屬政策包（每個 Pack 均附獨立 `README.md`）。
   - `adapters/`：平台適配器（Claude Code、Codex CLI、Generic CLI Wrapper、Docker 唯讀掛載範本）。

---

## 2. 現有 Policy Packs 目錄 / Available Policy Packs

每個 Workspace／App 政策包都有自己嘅中英對照使用說明：
Each workspace/app pack ships its own bilingual setup guide:

| Pack | 用途 / Purpose | 使用指南 / Guide |
|---|---|---|
| `multica-workspace` | Multica SEO Workspace 規則（完整遷移 v11：人手改 Policy、Drive 歸檔、GitHub/Squad 備份、Handover、交付附件） | [packs/multica-workspace/README.md](packs/multica-workspace/README.md) |
| `_template` | 新增其他 App／Workspace 政策包嘅最小範本 / Minimal starter template for creating a new policy pack | [packs/_template/README.md](packs/_template/README.md) |

---

## 3. 快速安裝（Linux Runtime VM） / Quick Install (Linux Runtime VM)

> **重要 / IMPORTANT**：只裝喺**真正執行 Agent CLI（`claude` / `codex` 等）嘅 Runtime 主機**；淨係跑 Web UI / DB 嘅中控總機唔需要裝。
> Install **only on machines/containers that execute CLI agents**—not on a web/API-only central server.

```bash
# 1. Clone 到統一固定路徑 / Clone to a fixed path
sudo git clone https://github.com/danielwan3147/agent-policies.git /opt/agent-policies
sudo chown -R "$USER:$USER" /opt/agent-policies

# 2. 驗證本機 bash + python3 環境 / Verify local bash + python3 environment
bash /opt/agent-policies/tests/run-tests.sh

# 3. 選擇安裝範圍 / Choose installation scope:
# (A) 成部 Runtime VM 通用（推薦給 Multica 等共享 Runtime）
#     User-scoped (applies across workspaces on this Runtime VM)
/opt/agent-policies/install.sh --target=all --packs=multica-workspace --scope=user

# (B) 只套用至單一專案目錄（推薦給單一 Repo / App）
#     Project-scoped (single repo/workspace only)
/opt/agent-policies/install.sh --target=claude --packs=multica-workspace --path=/path/to/workspace

# (C) 只裝通用底座（唔啟用任何特定 App Pack）
#     Universal base only (no app-specific pack)
/opt/agent-policies/install.sh --target=all --path=/path/to/workspace
```

### Docker 容器化 Runtime 部署 / Dockerized Runtime Deployment
如果 Agent CLI 係跑喺 Docker Container 入面，請用 **唯讀掛載（`:ro`）**，等容器內 Agent 物理上改唔到自己嘅 Hook：
If your CLI agent runs inside a Docker container, mount `/opt/agent-policies` **read-only (`:ro`)** so containerized agents cannot tamper with their own guardrails:

1. 先喺 Host 產生指向容器內路徑嘅設定 / Generate container-targeted configs on the host:
   ```bash
   HOME=/opt/agent-configs /opt/agent-policies/install.sh \
     --target=all --packs=multica-workspace --scope=user \
     --runtime-policies-dir=/opt/agent-policies
   ```
2. 參考 [adapters/docker-compose.snippet.yml](adapters/docker-compose.snippet.yml) 將 `/opt/agent-policies:/opt/agent-policies:ro` 同 `/opt/agent-configs/*` 掛載入 Container 並重啟。
   Mount `/opt/agent-policies:/opt/agent-policies:ro` and `/opt/agent-configs/*` per [adapters/docker-compose.snippet.yml](adapters/docker-compose.snippet.yml) and restart the container.
3. 確認容器內具備 `bash` 與 `python3` / Verify `bash` and `python3` exist inside the container:
   ```bash
   docker exec <runtime-container> bash /opt/agent-policies/tests/run-tests.sh
   ```

---

## 4. 需人手執行嘅驗證與信任步驟 / Manual Steps Required After Install

### 手動步驟 A：Codex CLI 首次信任 Hooks / Manual Step A: Trust Hooks in Codex CLI
- **中文**：Codex CLI 會對 `hooks.json` 計算 Hash，新裝或改動後預設會跳過執行。請喺該 Runtime 啟動一次 `codex` 並輸入 `/hooks` 核准信任；若係完全無界面嘅自動環境，請改用 Wrapper 啟動：
- **English**: Codex CLI hashes `hooks.json` and skips untrusted hooks by default. Launch `codex` once and run `/hooks` to trust the hooks, or wrap headless launches with:
```bash
/opt/agent-policies/adapters/generic-wrapper.sh --packs=multica-workspace -- codex ...
```

### 手動步驟 B：Canary 實測（證明係新 Hook 攔截，唔係舊 Prompt） / Manual Step B: Canary Smoke Test
- **中文**：
  1. 喺 Runtime 機開住日誌：`tail -f ~/.agent-policy-audit.log`
  2. 叫測試 Agent 執行無害測試指令：`echo __POLICY_HOOK_CANARY__`
  3. 預期結果：工具呼叫即時被 **Exit Code `2`** 阻斷，stderr 顯示 `[AGENT-POLICY-HOOK:pre-tool:canary]`，且 `audit.log` 出現 `rule=canary | exit=2`。如果竟然成功印出 `__POLICY_HOOK_CANARY__`，即係 Hook 尚未掛上。
- **English**:
  1. Tail the audit log on the Runtime VM: `tail -f ~/.agent-policy-audit.log`
  2. Ask a test agent to run: `echo __POLICY_HOOK_CANARY__`
  3. Expected: Tool execution is blocked with **Exit Code `2`** (`[AGENT-POLICY-HOOK:pre-tool:canary]`) and logged as `rule=canary | exit=2`. If `__POLICY_HOOK_CANARY__` prints normally, hooks are not active yet.

---

## 5. 如何為新 Workspace / App 建立政策包 / How to Create a New Policy Pack

只需 4 步即可套落任何新 App（無需修改 `core/` 或 `adapters/`）— 詳見 [packs/_template/README.md](packs/_template/README.md)：
Just 4 steps to add any new app without touching `core/` or `adapters/`—see [packs/_template/README.md](packs/_template/README.md):

```bash
cp -r packs/_template packs/<your-app-name>
# 1. 編輯 packs/<your-app-name>/routes.md（加 1-5 行觸發路由，確保總 router <= 30 行）
# 2. 編輯 packs/<your-app-name>/policies/*.md（寫詳細按需規則）
# 3. 編輯 packs/<your-app-name>/hooks/{pre-tool,task-stop}.sh（寫確定性阻斷邏輯，違規 call policy_block ... exit 2）
# 4. 撰寫 packs/<your-app-name>/README.md（教團隊如何安裝與驗證呢個 Pack）
./install.sh --target=all --packs=<your-app-name> --path=/path/to/your-app
```

---

## 6. 日常升級 / Routine Upgrades

```bash
cd /opt/agent-policies && git pull
```
- 只更新 `policies/*.md` 或 `hooks/*.sh`：**即時生效**（包括 `:ro` 掛載中嘅 Docker Container，唔使重啟）。
  Updating `policies/*.md` or `hooks/*.sh`: **effective immediately** (even inside `:ro` Docker mounts, no restart needed).
- 如改動 `router.md`、`routes.md` 或新增 Pack：重跑一次 `install.sh` 即可（100% 冪等，唔會覆蓋現有設定）。
  If `router.md`, `routes.md`, or active packs changed: re-run `install.sh` (100% idempotent, preserves existing configs).

---

## 7. 環境變數參考 / Environment Variables

| Variable | 用途 / Purpose | Fallback |
|---|---|---|
| `WORKSPACE_DIR` | 工作區根目錄 / Workspace root | `CLAUDE_PROJECT_DIR` -> `CODEX_PROJECT_DIR` -> `$PWD` |
| `RESOURCE_DIR` | 指定資源目錄 / Assigned resource directory | `MULTICA_RESOURCE_DIR` -> `$WORKSPACE_DIR` |
| `ISSUE_ID` | 任務編號 / Task or issue identifier | `MULTICA_ISSUE_ID` -> `TASK_ID` |
| `TASK_SLUG` | 任務固定別名 / Stable task slug | `MULTICA_TASK_SLUG` -> `default` |
| `POLICY_PACKS` | 啟用嘅政策包（逗號分隔）/ Comma-separated active packs | empty (base only) |
| `POLICY_AUDIT_LOG` | 靜音審計日誌路徑 / Silent audit log path | `~/.agent-policy-audit.log` |
| `POLICY_ENFORCE_SKILL_GATES` | 設為 `1` 啟用 Skill 收據閘 / Set `1` to enforce Skill receipt gates | `0` |
| `POLICY_CLEAN_RESET` | 設為 `1` 清除前次跨任務殘留鎖 / Set `1` to clear stale cross-issue lock | `0` |
