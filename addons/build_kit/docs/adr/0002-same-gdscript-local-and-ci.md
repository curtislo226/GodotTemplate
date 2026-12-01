# 本機與 CI 跑同一段 GDScript

建置邏輯（檢查、測試、版本、排除清單、匯出、打包）全部寫在 GDScript（`BuildPipeline`，入口 `tools/build.gd`）；`build.ps1`、`build.sh` 與 GitHub Actions 的 workflow 只負責找到 Godot、匯入專案、把參數原樣傳進去，CI 再讀 `$GITHUB_OUTPUT`。
這樣本機建置過了，CI 就不會因為另一套 PowerShell／YAML 邏輯而結果不同，也能用 Godot 自己的測試測建置流程；代價是殼層腳本不能加自己的判斷，新功能要寫成 `build.gd` 的選項。每個專案不同的地方只放在 `build.cfg`。
CI 要的判斷（要不要建 android、SDK 套件、itch 每個 channel 推什麼）也由 `build.gd` 寫進 `$GITHUB_OUTPUT`，YAML 只讀（0.6.2，GodotToolBox#58）；唯一例外是 `setup-godot` 在還沒有 Godot 時讀 `godot_version`。
