# CLAUDE.md（暫時版本）

這是從 godot-template 開的專案：先跑 `/godot-bootstrap`，它會依建置目標與專案類型勾選 GodotToolBox 套件，並產生正式版 CLAUDE.md。

- 和使用者溝通、文件用繁體中文；識別字英文。名詞見 `CONTEXT.md`，新概念先寫進去再命名。
- 測試：`./build.ps1 -TestsOnly`（看輸出的通過數，結束代碼 0 不代表通過）。
- 成品（CI 的 build）等使用者明說才建（GodotToolBox ADR-0007）。
- GDScript 命名、註解、畫面驗收、建置目標的規則在 `.claude/rules/`，碰到相關檔案時自動載入；git 的寫入動作與改 `addons/` 由 `.claude/settings.json` 的權限擋。
