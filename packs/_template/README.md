# Policy Pack Template (`packs/_template`) — 新增 Workspace / App 政策包指南

> **中英對照開發手冊 / Bilingual Authoring Guide**
> 呢個資料夾係為新 App、新 Repo 或新 Workspace 建立獨立 Policy Pack 嘅標準起點。唔使改動 `core/` 或 `adapters/` 任何一行程式碼。
> Use this directory as the starting template to create a policy pack for any new app, repo, or workspace—no edits to `core/` or `adapters/` required.

---

## 1. 建立新 Pack 嘅 5 個步驟 / 5 Steps to Create a New Pack

### Step 1：複製範本 / Copy the Template
```bash
cp -r packs/_template packs/<your-app-name>
```
*(例子 / Examples：`packs/webapp-prod`、`packs/cms-publishing`、`packs/client-seo-workspace`)*

### Step 2：編輯按需路由 / Edit On-Demand Routes (`routes.md`)
打開 `packs/<your-app-name>/routes.md`，只加入 **1–5 行** Markdown 表格行，指出「邊個場景先要讀邊份 Policy」：
Add **1–5 concise table rows** mapping trigger scenarios to your pack's policy files:
```markdown
| Modifying DB migrations or production env | `${AGENT_POLICIES_DIR}/packs/webapp-prod/policies/db-safety.md` |
| Preparing a production deployment | `${AGENT_POLICIES_DIR}/packs/webapp-prod/policies/release.md` |
```
> **行數紅線 / Line Budget**：`core/router.md` + 所有同時啟用 Pack 嘅 `routes.md` 合併後必須 **`<= 30` 行**，`install.sh` 會自動檢查，超標會即刻報錯。

### Step 3：撰寫詳細規則 / Write On-Demand Policy Specs (`policies/*.md`)
將主觀標準、流程清單、審核要求寫喺 `packs/<your-app-name>/policies/*.md`。平時唔會灌入 Agent Context，只在觸發路由或 Hook 報錯指向時先讀取。
Put nuanced guidelines and checklists in `policies/*.md`. They stay out of default agent context until triggered by the router or a hook block message.

### Step 4：撰寫確定性 Hooks / Add Deterministic Hooks (`hooks/*.sh`)
只建立你需要嘅事件腳本（全部可選，唔需要嘅可以直接刪除）：
Create only the lifecycle scripts you need (all optional—delete unused ones):
- `hooks/session-start.sh`：啟動前檢查（例如檢查必要環境變數、前置服務狀態）。
- `hooks/pre-tool.sh`：執行前硬攔截（可用變數：`$HOOK_TOOL_NAME`、`$HOOK_COMMAND`、`$HOOK_FILE_PATH`、`$WORKSPACE_DIR`、`$TASK_DIR`）。
- `hooks/task-stop.sh`：結束前驗收（例如自動跑 `npm test`、檢查輸出檔案格式或 JSON Schema）。

**阻斷寫法 / How to Block (`exit 2`)**：
```bash
#!/usr/bin/env bash
set -uo pipefail
source "$AGENT_POLICIES_DIR/core/hooks/_lib.sh"

# 1. 靜音放行 / Silent allow: exit 0 with NO stdout!
# 2. 確定性阻斷 / Deterministic block: stderr + exit 2 + auto audit log
if printf '%s' "${HOOK_COMMAND:-}" | grep -Eiq 'DROP[[:space:]]+TABLE'; then
  policy_block "pre-tool" "no-drop-table" \
    "Direct DROP TABLE is prohibited. Use a reviewed migration." \
    "$AGENT_POLICIES_DIR/packs/<your-app-name>/policies/db-safety.md"
fi

# 3. 可選：強制先跑某個 Skill（Skill Receipt Gate）
# policy_require_receipt "pre-tool" "my-preflight" "Run my-preflight skill first."

exit 0
```

### Step 5：寫好本 Pack 嘅 `README.md` 並安裝驗證 / Document, Install & Test
1. 更新 `packs/<your-app-name>/README.md`：寫清楚呢個 Pack 擋啲咩、邊啲步驟要人手做（建議中英對照）。
2. 安裝到目標專案或 Runtime VM：
   ```bash
   ./install.sh --target=all --packs=<your-app-name> --path=/path/to/target-workspace
   # 亦可同時組合多個 Pack / Combine multiple packs:
   ./install.sh --target=all --packs=multica-workspace,<your-app-name> --scope=user
   ```
3. 執行自動化測試確認冇 CRLF、冇超過 30 行、Hook 正常攔截：
   ```bash
   bash tests/run-tests.sh
   ```

---

## 2. 常見設計守則 / Quick Best Practices
- **正常時零 stdout / Silent on success**：放行（`exit 0`）時絕對唔好 `echo` 任何文字，否則會污染 Agent Context。
- **零外部依賴 / Avoid `jq`**：用 `$PYTHON_BIN`（`_lib.sh` 已自動偵測 Python 3）處理 JSON，確保任何精簡 Linux VM 都跑得。
- **使用 LF 行尾 / Use LF line endings**：所有 `.sh` 必須為 LF（本 Repo `.gitattributes` 已自動強制）。
