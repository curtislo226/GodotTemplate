# build_kit 更新紀錄

格式依 [Keep a Changelog 1.1.0](https://keepachangelog.com/zh-TW/1.1.0/)，版本號依 [SemVer 2.0](https://semver.org/lang/zh-TW/)；每個版本在 GodotToolBox 打 tag `build_kit-v<版本>`。
需要下游配合的版本有「下游要做的事」（GodotToolBox 的 docs/adr/0006）；0.x 版什麼都可能變，升級前先讀它。

## [Unreleased]

## [0.13.0] - 2026-12-14

### Added

- 場景檔由 Godot 存（GodotToolBox#179、GodotToolBox 的 docs/adr/0011）：Agent 不再用寫檔工具手寫 `.tscn`／`.tres`。以前手寫的檔案在編輯器存一次就整個重排、補上 `unique_id`，git 冒出一大段沒意義的 diff。
  - 新模組 `BuildSceneFiles`：給一次性 headless 腳本用的 `edit_scene()`、`save_scene()`、`save_resource()`。以編輯狀態打開場景（instanced 子場景只存覆寫），存檔時保留原本的標頭 uid（命令列的 `ResourceSaver.save` 會拿掉它，重補會換成另一個 uid）。
  - `hooks/scene_files_guard.sh`：Claude Code 的 PreToolUse hook，擋 Write、Edit、MultiEdit、NotebookEdit 寫 `.tscn`／`.tres`，訊息指向 `.claude/rules/scene-files.md`。讀檔、`.tscn.uid`、其他副檔名照常。
- `-Check`、建置前檢查與 `tools/uids.gd` 列出沒有 `unique_id` 的節點（`檔案：節點路徑`），並說怎麼轉換；有就失敗。抓繞過 hook 的手寫場景與舊版存的場景。`tools/uids.gd` 只列不補，這時結束代碼 1。`BuildUids.missing_node_ids`。測試 295 → 325 項（新測試檔 `build_scene_files_tests.gd`）。

### 下游要做的事

- 升級後 `./build.ps1 -Check` 會列出所有不是 Godot 存的場景（缺 unique_id）。轉換一次：
  1. 關掉 Claude Code 等會寫場景的工具，在編輯器逐一打開 `-Check` 列出的場景、存檔。
     - 也可以跑 Project → Tools → Upgrade Project Files。但它會重寫**整個專案**的場景與資源：已經是新格式的檔案也會被重排；有 `@tool` 腳本的場景會被存進工具產生的東西（GodotToolBox 轉換時，fx_util 的範例被填進 shader 參數、多了材質）。用它的話，只留缺 unique_id 的那些檔案，其他用 `git restore` 還原。
  2. 關掉編輯器，逐一看 diff（編輯器可能多寫或拿掉等於預設值的屬性），`./build.ps1 -Check` 通過後，把轉換單獨 commit。
- 從 godot-template 複製兩個檔案（範本已經有，`/godot-bootstrap` 開的新專案不用做）：
  - `.claude/rules/scene-files.md`（建、改場景的流程）。
  - `.claude/settings.json` 的 `hooks.PreToolUse`（擋寫檔工具寫 `.tscn`／`.tres`）：合併進專案自己的 `settings.json`，不要覆蓋 `permissions`。內容也在 build_kit README「場景檔由 Godot 存」。
- Windows 要有 Git Bash 才跑得了 hook（Claude Code 預設用它）。
- `CLAUDE.md` 或 skill 裡教 Agent 手寫場景、或叫它用 MCP 改既有場景的段落刪掉，改指向 `.claude/rules/scene-files.md`。

## [0.12.1] - 2026-12-14

### Changed

- 範本、註解、測試的 Godot 版本例子從 4.8-dev6 換成 4.8-stable（GodotToolBox#176）。行為沒變：`godot_version` 照樣接受 stable／dev／beta／rc，Android SDK 套件的預設值（build-tools 36.1.0、platforms android-36）4.8-stable 和 dev6 一樣。測試 294 → 295 項（多驗 dev 版的格式）。

### Fixed

- Windows 上開背景常駐程序（`adb start-server`、測試裡的 `cmd.exe`）不再跳出終端機視窗：`BuildProcess.start_daemon` 用 WMI 建程序時指定隱藏視窗。以前每跑一次測試或建一次 Android 就跳一個 Windows Terminal。

### 下游要做的事

- 換到 Godot 4.8 stable（各遊戲自己挑時間；沒換之前照舊用 dev6 建，版本不一致時 build_kit 會擋下，不會混用）：
  1. 下載 4.8 stable 的編輯器，放在 `Desktop\Godots\Godot_v4.8-stable_win64.exe\`；在編輯器「管理匯出模板」裝 4.8 stable 的模板（有 Android／iOS 目標要含手機模板）。
  2. `build.cfg` 的 `godot_version` 改成 `"4.8-stable"`；`[android] sdk_packages` 不用改。
  3. 刪掉 `.godot/`，用 4.8 stable `--headless --path . --import` 重新匯入，跑測試與 `./build.ps1`。
  4. 把自己寫死 dev6 執行檔路徑的地方換掉（`CLAUDE.md`、playtest 腳本、預告片的 `capture.yaml`、`.claude/settings.local.json` 等）。
- 用 GodotSteam 的遊戲：先確認 GodotSteam 的 GDExtension 支援 4.8 stable 再換。
- 有 iOS 目標的遊戲：dev6 記下的 iOS 已知問題用 stable 重新驗一次。

## [0.12.0] - 2026-12-10

### Added

- 桌面平台的匯出模板檢查（GodotToolBox#167）：這台機器缺 web、windows、macos 的匯出模板時，沒指定平台的建置略過那個平台並說缺哪個檔，其他照建；明確 `-Target` 那個平台時 `-Check`／建置一開始就失敗、提示用 `-Target` 建別的。以前要匯出到一半才失敗（「匯出模板裝了嗎？」）。`BuildPipeline.templates_dir`（空 = 不查）。下游 `CLAUDE.md` 裡「這台沒有 macOS 模板，建置要加 `-Target`」之類的警告升級後可以刪。CI（`GITHUB_ACTIONS`）上不略過，缺模板就失敗，不會默默少建一個平台（`BuildPipeline.skip_missing_templates`）。測試 288 → 294 項。

## [0.11.0] - 2026-12-07

### Added

- 補齊 `.tscn`／`.tres` 缺的 uid（GodotToolBox#154，從 ElementPath 的 `tools/add_missing_uids.gd` 改寫）：`godot --headless --path . -s res://addons/build_kit/tools/uids.gd`，`-- --check` 只列出不改。只改那幾行文字、不載入也不重存資源；標頭的 uid 和編輯器存檔給的相同。被引用的檔案不存在時列成「斷掉的引用」、那行不動；專案還沒匯入時一個檔案都不改（ADR-0010）。新模組 `BuildUids`。
- `-Check` 與建置前檢查缺 uid 與斷掉的引用：有就失敗，列出每一處，並給補齊的指令。
- `build.cfg` 的 `[uids] skip`：要跳過的資料夾（沒寫 = `addons`：套件的 uid 在 GodotToolBox 補，下游改套件複本會和 `packages.cfg` 的雜湊對不上）；以 `.` 開頭、有 `.gdignore` 的資料夾一律跳過。格式錯時 `-Check` 擋。測試 252 → 288 項。

### Changed

- `BuildInfo.date()` 的說明拿掉範例日期，改寫格式 `YYYY-MM-DD`（語法閘門不讓註解寫日期，GodotToolBox 的 docs/adr/0009）。只改說明，行為不變。

### Fixed

- `tests/fixture` 的兩個 `.tres` 補上 uid。

### 下游要做的事

- 升級後先跑 `./build.ps1 -Check`：有缺 uid 的專案會失敗並列出每一處。跑一次 `godot --headless --path . -s res://addons/build_kit/tools/uids.gd` 補齊（每個檔案只動那一兩行），再 `-Check` 一次、commit。
- 斷掉的引用（檔案不存在）工具不會改，自己修正那幾個場景。
- ElementPath：換用套件版後刪掉自己的 `tools/add_missing_uids.gd`；要跳過的輸出資料夾寫進 `build.cfg` 的 `[uids] skip`（例 `PackedStringArray("addons", "dev_log")`；`build/` 有 `.gdignore`，本來就跳過）。

## [0.10.1] - 2026-12-04

### Fixed

- `-Check`（沒指定平台）在 `build.cfg` 的平台全部被略過時照樣通過，印「這台機器都略過了，只檢查了設定」：只有手機目標的專案（MobileTest：android、ios）在沒有 release keystore 的 Windows 上，0.10.0 仍因「沒有可以在這台機器上建的平台」失敗，和 0.10.0「MobileTest 升級後 `-Check` 就會通過」的說法不符。真的建置（`./build.ps1`）沒有平台可建時照舊失敗。

### 下游要做的事

- MobileTest：升級到 0.10.1 後，沒有 release keystore 的 `./build.ps1 -Check` 就會通過。其他專案整包換掉即可。

## [0.10.0] - 2026-12-04

### Changed

- `tap_node` 找不到快照時的訊息與 README「用節點名稱點」改成 capture_kit 0.3 的時機（啟動後畫面穩定就印一份、點擊後等畫面穩定才印）。
- 沒指定平台（建 `build.cfg` 全部 targets）的 release 建置與 `-Check`，沒設 release keystore 環境變數（`GODOT_ANDROID_KEYSTORE_RELEASE_PATH`／`_USER`／`_PASSWORD`）時略過 android、印一行說明缺哪幾個變數與 SOP `sop/mobile_export`「簽章（keystore）」，其他平台照建、結果通過（和 CI 沒有 keystore secrets 時一樣）。明確指定 `-Target android` 的 release 建置照舊失敗；有設 keystore 或 `-DebugBuild` 時不變。工具鏈多了 `BuildToolchain.skip_reason(debug)`。

### 下游要做的事

- KingsBall、MobileTest：升級 build_kit 後 `./build.ps1 -Check` 就會通過，不用改 `build.cfg`（targets 保留 android）。

## [0.9.0] - 2026-12-04

### Added

- `build.cfg` 的 `[ci] run_on_main_push`（GodotToolBox#140）：設 `false` 時推上 main 不啟動任何 job，只在推 `v*` tag 與手動執行時跑（私人 repo 省 Actions 分鐘數）；沒寫時照舊推上 main 跑測試。`build_kit.yml` 改由 `install.gd` 照 `build.cfg` 產生，新增 `install.gd -- --workflow`（只重新產生 workflow）；`-Check` 與每次建置前比對 `build_kit.yml` 和開關，不一致時失敗並給重新產生的指令（ADR-0009）。`install.gd` 遇到不認得的參數（或 `--workflow` 配 `--force`）結束代碼 2、什麼都不寫。測試 232 → 243 項。

### Changed

- 本機同一個 commit 重建時取代舊的那份建置（GodotToolBox#141）：版本號相同、只差 `.dirty` 或打了 tag 的同一個 commit，`build/` 只留剛建的一份，`keep_builds` 份裡每一份都是不同的 commit；debug 建置和一般建置分開算。沒有 `build_info.json` 的資料夾照舊不動。測試 229 → 232 項。

### 下游要做的事

- 照套件 README「遷移」的 **0.8.2 → 0.9.0** 做：複製整個 `addons/build_kit/` 後，用 `godot --headless --path . -s res://addons/build_kit/tools/install.gd -- --workflow` 重新產生 `.github/workflows/build_kit.yml`；之後**不要再直接複製 `templates/ci.yml`**（沒有 `[ci]` 的專案產生出來和樣板一樣，行為不變）。
- 要推上 main 不跑 CI 的專案（ElementPath，curtislo226/element-path#2）：`build.cfg` 加

  ```ini
  [ci]
  run_on_main_push=false
  ```

  再跑一次 `install.gd -- --workflow`，`build.cfg` 與 `build_kit.yml` 一起 commit；`./build.ps1 -Check` 通過就是一致。之後 push 的 commit 訊息不用再加 `[skip ci]`。
- 同一個 commit 重建時取代舊建置（curtislo226/element-path#3）不用設定；「HEAD 跟最新那份同一個 commit 就不重建」的手動規則可以拿掉。

## [0.8.2] - 2026-12-04

### Fixed

- 測試步驟（`BuildPipeline.test()`、`build()` 內的測試、`./build.ps1 -TestsOnly`、CI 的 test job）在 GUT 略過測試檔時算失敗：檔名符合測試規則但沒繼承 `GutTest` 的檔案原本照樣通過；失敗原因列出每一支被略過的 `res://` 路徑（語法錯誤原本只印第一個錯誤，看不出是哪支檔案）。判定靠 GUT 的 `Ignoring script … because` 警告，`log_level` 要 ≥ 1（GUT 預設）。
- 測試失敗原因裡的腳本錯誤在 Windows 換行（CRLF）的輸出下夾著 CR，原因後半段在終端機上看不到。

### 下游要做的事

- 驗收測試用 `./build.ps1 -TestsOnly`，不要直接跑 GUT：GUT 略過有語法錯誤或沒繼承 `GutTest` 的測試檔時照樣印「All tests passed」、結束代碼 0。
- WordTD：升級後可以評估拿掉自己的 `tests/test_suites_parse.gd`（`-TestsOnly` 已經擋住被略過的測試檔）。

## [0.8.1] - 2026-12-03

### Changed

- CI 的成品等使用者明說才建（GodotToolBox 的 docs/adr/0007）：`ci.yml` 只在推上 main（測試）、手動執行（測試＋所有桌面平台）、推 `v*` tag（正式發版）時跑；拿掉「每次 push 匯出 Web」與「推上 main 匯出所有平台」，其他分支與 PR 不跑。手動執行的成品保留 3 天（原本 1 天）。push 與手動執行分開排隊，push 不會取消正在建的成品。

### 下游要做的事

- 照套件 README「遷移」的 **0.8.0 → 0.8.1** 做（`templates/ci.yml` 覆蓋 `.github/workflows/build_kit.yml`）。

## [0.8.0] - 2026-12-02

### Added

- `-Check` 提醒套件比上游舊（GodotToolBox#117）：專案旁邊有 `../GodotToolBox` 時，`packages.cfg` 每個比上游 `CHANGELOG.md` 舊的套件印一行「上游有新版：<套件> <舊> → <新>」，落後的版本裡有「下游要做的事」就註明；旁邊沒有上游時印一行「略過版本比對」；不影響檢查結果。新增 `BuildChangelog`（CHANGELOG 的最新版本、「下游要做的事」、比版本號）。測試 210 → 224 項。
- 升級步驟：套件 README「遷移」的 **0.7.1 → 0.8.0**。

### Changed

- 版本紀錄從 README 搬到 `CHANGELOG.md`（Keep a Changelog 格式）；`packages.cfg` 的 `version` 是 CHANGELOG 最新已發布的版本。

## [0.7.1] - 2026-12-01

- `[device_test] steps` 的 `tap_node:<名稱>`（GodotToolBox#67）：從上一次 `launch` 之後 logcat 最後一份畫面快照（capture_kit 0.2.x 的格式，build_kit 自己解析：`BuildDevice.snapshot_nodes()`）找節點、點矩形中心；沒有快照、找不到、同名、disabled 時那一步失敗並說明；`-Check` 擋下沒有名稱、名稱有空白。測試 200 → 210 項。
- 升級步驟：套件 README「遷移」的 **0.7.0 → 0.7.1**。

## [0.7.0] - 2026-12-01

- 套件清單 `packages.cfg`（GodotToolBox#60）：`BuildPackages` 讀寫清單、算套件的內容雜湊（SHA-256，忽略 `.uid`、`.import`、CRLF／LF；部分複本只算列出的檔案）；`-Check`、`-TestsOnly`、建置前驗證 `addons/` 的套件沒在專案裡被改過，不同時失敗並指出套件。GodotToolBox 的複本檢查與 `--update` 共用同一份雜湊。新增 GodotToolBox 的 docs/adr/0005。測試 181 → 200 項。
- 升級步驟：套件 README「遷移」的 **0.6.2 → 0.7.0**。

## [0.6.2] - 2026-12-01

- CI 不自己解析 `build.cfg`（GodotToolBox#58）：要不要建 android、要裝的 SDK 套件由 `build.gd` 寫進 `$GITHUB_OUTPUT`（`android`、`android_sdk_packages`，`BuildConfig.ci_outputs()`），`targets` 分行寫、註解掉的都判斷正確，SDK 預設值只剩 `BuildConfig` 一份；itch 每個 channel 推什麼改成 `itch_pushes`（macOS 推 zip），取代 `itch_target`、`itch_<平台>`。`Result.github_output()` 支援多行的值。**各專案要同步 `.github/workflows/build_kit.yml`**（見「遷移」）。測試 176 → 181 項。

### 下游要做的事

- 照套件 README「遷移」的 **0.6.1 → 0.6.2** 做。

## [0.6.1] - 2026-12-01

- 匯出改走 `BuildProcess`（`BuildPipeline.runner`）（GodotToolBox#57）：每個平台最多 `[build] export_timeout` 秒（新欄位，預設 1800），超過就砍掉、說明是逾時（原本 `OS.execute` 會永遠等）；匯出失敗時印出的 Godot 輸出中文不再亂碼。測試用假的匯出跑完整條 `build()`：web、windows、macos、android、ios 的產物檔名、zip 內容、bundle、outputs 都有檢查。測試 164 → 176 項。
- 升級步驟：套件 README「遷移」的 **0.6.0 → 0.6.1**。

## [0.6.0] - 2026-11-30

- 桌面平台 `macos`（GodotToolBox#40）：匯出 universal、ad-hoc 簽章的 `.app`，產物 `<name>-<版本>-macos.zip`（複製 Godot 的 zip 再用 `BuildPackager.append_to_copy()` 補 bundle，保留執行權限）、itch channel 預設 `mac`、CI 和 Web／Windows 一起在 Linux 建。`BuildPresets` 檢查 macOS preset 是 universal、有開簽章、Bundle ID 不是預設值，並寫入 short_version／version。已在 Mac 上驗證：`lipo` 是 x86_64＋arm64、`codesign --verify --deep --strict` 通過（adhoc）、原生與 Rosetta 都能啟動。測試 155 → 163 項。

### 下游要做的事

- 照套件 README「遷移」的 **0.5.6 → 0.6.0** 做。

## [0.5.6] - 2026-11-30

- 執行子程序集中成 `BuildProcess`（原 `BuildDevice.Runner`：逾時、輪流讀兩條管線、UTF-8、`start_daemon`）（GodotToolBox#52）。建置前的遊戲測試改走它：超過 `[build] test_timeout`（新欄位，預設 600 秒）就砍掉、判逾時、建置失敗（原本用 `OS.execute` 會永遠等）；Windows 上測試輸出的中文不再是亂碼。`BuildPipeline.device_runner` 改成 `runner`，測試能換掉整個子程序執行（匯出不變，仍是 `OS.execute`）。GodotToolBox 的測試總管也改用它。新增 ADR-0008。
- 升級步驟：套件 README「遷移」的 **0.5.5 → 0.5.6**。

## [0.5.5] - 2026-11-30

- 裝置測試先用 `BuildDevice.Runner.start_daemon()` 帶起 adb server（Windows 用 WMI 啟動）——原本 server 沒在跑時由建置程序帶起來，Windows 的 console 版 Godot 會等它結束，裝置測試通過後建置程序永遠不結束（GodotToolBox#43）；新增 ADR-0007。

## [0.5.4] - 2026-11-30

- `build.ps1`、`build.sh` 每次建置前都先 `--import`（原本只在類別快取沒有 `BuildPipeline` 時才匯入，已建置過的專案 pull 到新的 `class_name` 後測試 Parse Error），匯入輸出不再印到畫面；新增 ADR-0006、CONTEXT「類別快取」。

### 下游要做的事

- 照套件 README「遷移」的 **0.5.3 → 0.5.4** 做。

## [0.5.3] - 2026-11-30

- 註解改成程式自己說明，理由搬進 `docs/adr/`，新增 `CONTEXT.md`；行為不變。

## [0.5.2] - 2026-11-29

- 測試依模組拆檔，行為不變（#37）。原本一支 `tests/build_kit_tests.gd` 拆成六支＋共用基底 `build_kit_test_base.gd`（見「測試與 Demo」），檢查數不變（148 項）。
- 升級步驟：套件 README「遷移」的 **0.5.1 → 0.5.2**。

## [0.5.1] - 2026-11-29

- 裝置測試的 adb 呼叫不會因為 stderr 塞滿而卡死：`BuildDevice.Runner.run` 改成邊等程序結束邊輪流讀 stdout 與 stderr（非阻塞，原本先讀 stdout 到結束再讀 stderr，adb 往 stderr 寫超過管線緩衝區就永遠不結束）；單次呼叫逾時 `Runner.timeout`（預設 `BuildDevice.CALL_TIMEOUT` = 120 秒），超時 `OS.kill`、結束代碼 -1、訊息指向 `sop/mobile_export`。測試用真的子程序（`tests/fixture/noisy.gd`、`runner_probe.gd`，測試自己有逾時保護）（GodotToolBox#30）。
- 升級步驟：套件 README「遷移」的 **0.5.0 → 0.5.1**。

## [0.5.0] - 2026-11-28

- 本機 Android 裝置測試（`-DeviceTest`／`--device-test`、`-Device`／`--device=`）：建置 → adb 安裝 → 專案在 `[device_test]` 宣告的步驟（launch、wait、wait_log、force_stop、home、clear_data、tap、swipe）→ 讀 logcat 用 `BuildTestVerdict` 判定，結束代碼 0／1；找不到 adb、沒有裝置、unauthorized 時明確失敗並指向 SOP；adb server 被別的工具重啟（offline、authorizing）時等最多 30 秒再重跑。啟動參數用 run-as 寫到 App 的 `user://build_kit_launch_args.txt`（Godot 4.8 的 Android 模板不收 intent 參數），App 用 `BuildDevice.received_launch_args()` 讀。`BuildDevice`（adb 透過可替換的 `Runner`）、`BuildAndroid.adb_path()`、`BuildPresets.option()`。MobileTest 用清單的自動模式驗收（GodotToolBox#16）。

### 下游要做的事

- 照套件 README「遷移」的 **0.4.1 → 0.5.0** 做。

## [0.4.1] - 2026-11-28

- CI 的 `upload-artifact` 步驟（build job 的 zip、Android 的 debug／release APK）上傳失敗只印 `::warning::`、不讓 job 失敗（GitHub 額度用完時；本機建置是主要驗收迴路，建不出成品照樣失敗）；`--no-mobile`／`--if-configured` 篩完沒有平台時的訊息改成逐一說明每個平台為什麼這次不建。

### 下游要做的事

- 照套件 README「遷移」的 **0.4.0 → 0.4.1** 做。

## [0.4.0] - 2026-11-28

- CI 建 Android（手動勾選或 tag 才跑；debug APK 一定建，release 要有使用者設定的 keystore secrets，沒有時略過並警告）；`[android] sdk_packages`（本機建置前檢查有沒有裝、CI 照它安裝）；debug keystore 可用 `GODOT_ANDROID_KEYSTORE_DEBUG_PATH`；`build.gd` 的 `--no-mobile`、`--if-configured`（沒有要建的平台時略過、結束代碼 0）。

### 下游要做的事

- 照套件 README「遷移」的 **0.3.0 → 0.4.0** 做。

## [0.3.0] - 2026-11-28

- 手機目標 `ios`（只在 macOS 上能建；其他系統沒指定平台時略過、指定時明確拒絕）、Mac 的 `build.sh`、Mac Agent 交接文件。Deep module 檢討後重構：手機目標共用 `BuildToolchain` 介面（`BuildPipeline.toolchains`），Android 的字串收回 `BuildAndroid`，平台名稱表集中在 `BuildConfig.PLATFORMS`，ETC2/ASTC 改在 `BuildPresets` 檢查（android、ios 共用）。

### 下游要做的事

- 照套件 README「遷移」的 **0.2.0 → 0.3.0** 做。

## [0.2.0] - 2026-11-28

- 手機目標 `android`（預建模板匯出 APK、`<name>-<版本>-android.apk`、debug／release keystore、建置前檢查工具鏈並指向 SOP）；`check()` 多一個 `debug` 參數（有 android 時決定檢查哪個 keystore）。在 MobileTest 實際建出 APK、裝到模擬器啟動。

### 下游要做的事

- 照套件 README「遷移」的 **0.1.3 → 0.2.0** 做。

## [0.1.3] - 2026-11-27

- `test()` 不再只看結束代碼，改用 `BuildTestVerdict`（要有測試數量且全過、沒有腳本錯誤）；原本測試行程沒跑完、但回傳 0 時也算通過。
- 升級步驟：套件 README「遷移」的 **0.1.2 → 0.1.3**。

## [0.1.2] - 2026-11-18

- install 不需要先匯入專案；`export_presets.cfg` 沒進 git 改成提醒（不擋本機建置）；清理舊建置只動 build_kit 自己的資料夾（ElementPath 遷移時發現）。

## [0.1.1] - 2026-11-18

- `prune_dirs`／`shipped_dirs` 寫相對路徑（`assets/`）也從專案根目錄算（KingsBall 安裝時發現）。

## [0.1.0] - 2026-11-18

- 從 ElementPath 抽出；GodotToolBox 自己第一個使用。經 deep module 檢討：Pipeline 改成 check／test／build 三個方法回傳 Result、中途中斷自動還原、`-Check` 比對 Godot 版本與 `export_presets.cfg` 是否進 git、`[test_env]`、itch 某平台可留空、CI 錯誤註記。
