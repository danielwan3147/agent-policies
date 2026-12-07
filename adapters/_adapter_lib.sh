#!/usr/bin/env bash
# Shared installer helpers for platform adapters (router rendering, marker-safe MD upsert, idempotent JSON hook merge).

set -uo pipefail

if [ -z "${AGENT_POLICIES_DIR:-}" ]; then
  _ADAPTER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AGENT_POLICIES_DIR="$(cd "$_ADAPTER_DIR/.." && pwd)"
fi

# shellcheck source=../core/hooks/_lib.sh
source "$AGENT_POLICIES_DIR/core/hooks/_lib.sh"

if [ -z "${PYTHON_BIN:-}" ]; then
  echo "ERROR: python3 (or python >= 3) is required by agent-policies adapters." >&2
  exit 1
fi

render_router_md() {
  local runtime_dir="$1" packs_csv="${2:-}"
  "$PYTHON_BIN" -c '
import os, sys

repo_dir, runtime_dir, packs_csv = sys.argv[1:4]
router_path = os.path.join(repo_dir, "core", "router.md")
text = open(router_path, encoding="utf-8").read()

pack_lines = []
for raw in packs_csv.split(","):
    p = raw.strip()
    if not p:
        continue
    rf = os.path.join(repo_dir, "packs", p, "routes.md")
    if os.path.isfile(rf):
        for line in open(rf, encoding="utf-8"):
            s = line.rstrip("\r\n")
            if s:
                pack_lines.append(s)

start_tag = "<!-- PACK-ROUTES:START -->"
end_tag = "<!-- PACK-ROUTES:END -->"
s_idx = text.find(start_tag)
e_idx = text.find(end_tag)
if s_idx != -1 and e_idx != -1:
    before = text[:s_idx].rstrip("\n")
    after = text[e_idx + len(end_tag):].lstrip("\n")
    parts = [before]
    if pack_lines:
        parts.append("\n".join(pack_lines))
    if after:
        parts.append(after)
    rendered = "\n".join(parts) + "\n"
else:
    rendered = text

rendered = rendered.replace("${AGENT_POLICIES_DIR}", runtime_dir)
line_count = len(rendered.splitlines()) + 2  # Account for AGENT-POLICIES START/END markers
if line_count > 30:
    sys.stderr.write(f"ERROR: Rendered router exceeds strict 30-line limit ({line_count} lines).\n")
    sys.exit(1)
sys.stdout.write(rendered)
' "$AGENT_POLICIES_DIR" "$runtime_dir" "$packs_csv" | tr -d '\r'
}

upsert_marked_md() {
  local target_file="$1" content="$2"
  mkdir -p "$(dirname "$target_file")"
  "$PYTHON_BIN" -c '
import os, sys

target, block_body = sys.argv[1], sys.argv[2]
start = "<!-- AGENT-POLICIES:START -->"
end = "<!-- AGENT-POLICIES:END -->"
wrapped = f"{start}\n{block_body.rstrip()}\n{end}\n"

if not os.path.exists(target):
    out = wrapped
else:
    existing = open(target, encoding="utf-8").read()
    s_idx = existing.find(start)
    e_idx = existing.find(end)
    if s_idx != -1 and e_idx != -1 and e_idx > s_idx:
        out = existing[:s_idx] + wrapped + existing[e_idx + len(end):].lstrip("\n")
    else:
        sep = "\n\n" if existing.strip() else ""
        out = existing.rstrip() + sep + wrapped

with open(target, "w", encoding="utf-8", newline="\n") as f:
    f.write(out)
' "$target_file" "$content"
}

merge_hooks_json() {
  local json_file="$1" runtime_dir="$2" packs_csv="${3:-}" pre_matcher="$4"
  mkdir -p "$(dirname "$json_file")"
  "$PYTHON_BIN" -c '
import json, os, shlex, sys

json_file, runtime_dir, packs_csv, pre_matcher = sys.argv[1:5]

if os.path.isfile(json_file):
    try:
        data = json.load(open(json_file, encoding="utf-8"))
        if not isinstance(data, dict):
            data = {}
    except Exception as e:
        sys.stderr.write(f"ERROR: Existing JSON file is invalid ({json_file}): {e}\n")
        sys.exit(1)
else:
    data = {}

hooks = data.setdefault("hooks", {})
if not isinstance(hooks, dict):
    hooks = {}
    data["hooks"] = hooks

def make_cmd(script_name):
    env_parts = [f"AGENT_POLICIES_DIR={shlex.quote(runtime_dir)}"]
    if packs_csv.strip():
        env_parts.append(f"POLICY_PACKS={shlex.quote(packs_csv.strip())}")
    env_str = " ".join(env_parts)
    script_path = shlex.quote(f"{runtime_dir}/core/hooks/{script_name}")
    return f"env {env_str} bash {script_path}"

managed_markers = (
    "/core/hooks/on-session-start.sh",
    "/core/hooks/on-pre-tool.sh",
    "/core/hooks/on-task-stop.sh",
)

def is_managed_entry(entry):
    if not isinstance(entry, dict):
        return False
    for h in entry.get("hooks", []):
        cmd = str(h.get("command", "")) if isinstance(h, dict) else ""
        if any(m in cmd for m in managed_markers):
            return True
    return False

desired = {
    "SessionStart": {
        "matcher": "",
        "hooks": [{"type": "command", "command": make_cmd("on-session-start.sh")}],
    },
    "PreToolUse": {
        "matcher": pre_matcher,
        "hooks": [{"type": "command", "command": make_cmd("on-pre-tool.sh")}],
    },
    "Stop": {
        "hooks": [{"type": "command", "command": make_cmd("on-task-stop.sh")}],
    },
}

for event, new_entry in desired.items():
    existing_list = hooks.get(event)
    if not isinstance(existing_list, list):
        existing_list = []
    preserved = [e for e in existing_list if not is_managed_entry(e)]
    preserved.append(new_entry)
    hooks[event] = preserved

with open(json_file, "w", encoding="utf-8", newline="\n") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
' "$json_file" "$runtime_dir" "$packs_csv" "$pre_matcher"
}
