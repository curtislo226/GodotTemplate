# 補 uid 只改文字，不載入也不重存資源

手寫或用 MCP 建的 `.tscn`／`.tres` 常缺 uid（標頭沒有 `uid="…"`、`ext_resource` 只有 `path`），檔案搬家時引用會斷（GodotToolBox#154）。現成的兩種做法都不能用：編輯器的 Upgrade Project Files 沒有命令列版本，照它的流程在 headless 編輯器裡開場景再存，會把 `@tool` 腳本生成的節點與資源一起存進場景，結束時還當掉；`--script` 模式的 `ResourceSaver.save` 不給 uid，碰到用 autoload 的腳本會編譯失敗、存出殘缺的場景。
決定：`BuildUids` 只改那幾行文字。標頭的 uid 用 `ResourceUID.create_id_for_path(path)`：由專案名稱與路徑決定、會避開已登記的 uid，和編輯器存檔給的相同（prototype 拿編輯器存出來的檔案比對過），所以之後編輯器再存，uid 不會變。`ext_resource` 的 uid 依序查同一輪才補的標頭、`<path>.uid`、匯入時登記的 uid，動到的那行照編輯器的順序 `type uid path id` 重寫。先在記憶體算好全部，再一次寫；有查不到 uid 的引用（還沒匯入）就一個檔案都不寫。

## Consequences

- 只算得出正在跑的專案的 uid：工具與 `-Check` 都要在那個專案裡跑（`BuildPipeline.uid_root` 在 `build.cfg` 不屬於正在跑的專案時是空的、不查）。測試要在 user:// 建 fixture 專案，用另一個 Godot 行程匯入、跑工具。
- 工具要能在還沒匯入過的專案跑（才說得出「先匯入」）：`tools/uids.gd` 用 preload，`build_uids.gd` 也不能寫自己的 `class_name`（沒登記時連自己都不認得），所以掃描放在 `new()`，不做 static 工廠。
- 開頭有 UTF-8 BOM 的檔案寫回時拿掉 BOM（Godot 本來就讀不懂有 BOM 的 `.tscn`）；CRLF、沒有結尾換行照舊。
- 已經有 uid、但和路徑算出來的值不同的檔案不動（舊檔照舊）。
