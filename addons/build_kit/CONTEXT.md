# build_kit

建置、版本號與 CI。這份是名詞表：只定義名詞，不寫實作。手機目標、iOS 建置機的定義見 GodotToolBox 根目錄 `CONTEXT.md`。

## 建置

**目標（Target）**：
`build.cfg` 的 `targets` 裡的一個平台名稱：`web`、`windows`、`macos`、`android`、`ios`（前三個是桌面平台，哪台機器都能建）。每個目標對應 `export_presets.cfg` 裡的一個 preset。
_Avoid_: 平台設定、export target

**專案（Project）**：
`build.cfg` 所在的資料夾；`export_presets.cfg`、git、測試、`build/` 都以它為準。
_Avoid_: 工作目錄、repo

**工具鏈（Toolchain）**：
一台機器建某個手機目標需要的東西（匯出模板、SDK、JDK、keystore、Xcode）。工具鏈檢查只說「這台機器能不能建」，不檢查專案設定。
_Avoid_: 環境、SDK

**產物（Artifact）**：
一次建置交出去的檔案：桌面與 Web 是 `<name>-<版本>-<目標>.zip`，Android 是 APK 本身，iOS 是 Xcode 專案的 zip。
_Avoid_: 成品、輸出檔

**類別快取（Class Cache）**：
`.godot/global_script_class_cache.cfg`，上次匯入時登記的 `class_name` 清單。用 `-s` 跑的腳本（`build.gd`、測試）只認得這裡有的類別，所以建置前要先匯入。
_Avoid_: class cache、全域類別表

**出貨內容（Shipped Content）**：
從主場景、autoload、翻譯、圖示與 `shipped_dirs` 出發，沿資源相依與程式碼裡的 `"res://…"` 字串找得到的檔案。`prune_dirs` 裡不屬於出貨內容的檔案在匯出時排除。
_Avoid_: 用到的素材、引用

**正式版（Release）**：
就在 `v*` tag 上、工作區乾淨時建出來的版本（`0.4.2`）。其他都是開發版（`0.4.2-dev.7+a1b2c3d`，有沒提交的修改再加 `.dirty`）。
_Avoid_: 穩定版、prod

**子程序（Subprocess）**：
建置過程叫起來的另一個程式：建置前的測試、adb、匯出。都有逾時；逾時被砍掉的不算通過。`git`、`xcodebuild -version`、`chmod` 這類短指令不算，直接用 `OS.execute`。
_Avoid_: 外部指令、shell

**缺 uid（Missing UID）**：
`.tscn`／`.tres` 的標頭沒有 `uid="…"`，或 `ext_resource` 只有 `path` 沒有 `uid`。缺 uid 的檔案搬家時引用會斷；補齊只改那幾行文字（`tools/uids.gd`），`-Check` 與建置前擋下。
_Avoid_: invalid UID、uid 遺失

**斷掉的引用（Broken Reference）**：
`ext_resource` 的 `path` 指向不存在的檔案。補齊工具不動那一行、結束代碼非 0；`-Check` 與建置前擋下。
_Avoid_: 壞掉的路徑、missing reference

**缺 unique_id（Missing Node ID）**：
`.tscn` 的 `[node]` 沒有 `unique_id=…`：這個場景不是 Godot 4.6 以後存的（手寫，或舊版存的），編輯器一存就整個重寫。工具只列出、不補；轉換要在編輯器存（GodotToolBox 的 docs/adr/0011）。`-Check` 與建置前擋下。
_Avoid_: 缺 node id、unique id 遺失

**由 Godot 存（Serialized by Godot）**：
`.tscn`／`.tres` 的內容由 `PackedScene.pack` 加 `ResourceSaver.save` 寫出（編輯器、godot MCP、`BuildSceneFiles`），之後只有 `tools/uids.gd` 改 uid 那幾行。和「手寫」相對。
_Avoid_: 序列化過、正規化

**查不到 uid（Not Imported）**：
`ext_resource` 指向的檔案存在，但同一輪的標頭、`<path>.uid`、匯入登記都查不到它的 uid，通常是專案還沒匯入。補齊工具這時一個檔案都不改、結束代碼非 0。
_Avoid_: 未知 uid、unknown uid

套件清單、部分複本、內容雜湊是跨套件的名詞，定義在根目錄 `CONTEXT.md`；build_kit 的 `BuildPackages` 負責讀寫清單與驗證。

## 測試判定

**判定（Verdict）**：
一次測試行程有沒有真的通過：結束代碼 0、找得到測試數量且全過、沒有腳本錯誤。只看結束代碼不算判定。
_Avoid_: 測試結果、exit code

**測試數量行（Count Line）**：
測試輸出裡說明「幾項通過、共幾項」的那一行，例如 `12 / 12 通過`；判定看最後出現的那一行。
_Avoid_: 結尾行、summary

## 裝置測試

**裝置測試（Device Test）**：
建好 APK 後裝到開著的模擬器或手機，照步驟操作 App，再讀 logcat 判定。只支援 Android。
_Avoid_: 實機測試、e2e

**步驟（Step）**：
`[device_test] steps` 裡的一項操作（`launch`、`wait:<秒>`、`tap:<x>,<y>`…）。要做哪些步驟由專案決定，build_kit 只執行。
_Avoid_: 指令、action

**啟動參數（Launch Args）**：
裝置測試每次 `launch` 前寫給 App 的參數；App 用 `BuildDevice.received_launch_args()` 讀，不是 `OS.get_cmdline_args()`。
_Avoid_: 命令列參數、intent 參數
