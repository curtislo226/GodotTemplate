# 名詞表

文件、程式、issue、commit 都用這裡的詞，不用「別說」欄的詞。遇到表裡沒有的新概念，先加一列再用來命名。

| 名詞（English） | 意思 | 別說 |
|---|---|---|
| 領域邏輯（Domain） | 純邏輯，放 `scripts/domain/`。類別不加 N，不可以引用 Node 或 N 類別；可以不開場景、直接用 GUT 測。 | model、logic 層 |
| 呈現（Presentation） | Godot 節點腳本，放 `scripts/presentation/`，場景放 `scenes/` 對應的位置。類別 N 開頭（`NCard` 是 `Card` 的節點）；完整命名規則見 `.claude/rules/gdscript.md`。 | view、UI 層 |
| 素材（Asset） | `assets/{audio,images,fonts}/` 裡的素材。 | resource（那是 Godot 的 Resource） |
