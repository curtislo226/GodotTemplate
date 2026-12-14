#!/bin/sh
# Claude Code 的 PreToolUse hook：寫檔、改檔工具（Write、Edit、MultiEdit、NotebookEdit）的目標是 .tscn／.tres 就擋下（結束代碼 2，stderr 給 Agent），其他放行。
# 設定與理由見 addons/build_kit/README.md「場景檔由 Godot 存」、GodotToolBox 的 docs/adr/0011。
input=$(cat)
printf '%s' "$input" | grep -qE '"tool_name"[[:space:]]*:[[:space:]]*"(Write|Edit|MultiEdit|NotebookEdit)"' || exit 0
printf '%s' "$input" | grep -qiE '"(file_path|notebook_path)"[[:space:]]*:[[:space:]]*"[^"]*\.(tscn|tres)"' || exit 0
echo "不要用寫檔、改檔工具產生或修改 .tscn／.tres：要由 Godot 序列化。照 .claude/rules/scene-files.md 做（確認編輯器關著 → 新場景用 godot MCP，其餘用一次性 headless 腳本＋BuildSceneFiles → 跑 tools/uids.gd）。讀檔不受影響。" >&2
exit 2
