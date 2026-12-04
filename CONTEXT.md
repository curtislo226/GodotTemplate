# 名詞表

- **Domain**：純邏輯，放 `scripts/domain/`。類別不加 N，不可以引用 Node 或 N 類別；可以不開場景、直接用 GUT 測。
- **Presentation**：Godot 節點腳本，放 `scripts/presentation/`，場景放 `scenes/` 對應的位置。類別一律 N 開頭（例：`NCard` 是 `Card` 的節點）；依賴只有 Presentation → Domain。
- **Asset**：`assets/{audio,images,fonts}/` 裡的素材。

新名詞加在這裡。
