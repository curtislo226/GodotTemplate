# Build Kit（建置與 CI）

Godot 4.8 的 Windows、Web、macOS 與手機目標（Android；iOS 在 Mac 上）建置、版本號、GitHub Actions CI、itch.io 上傳。**本機（`build.ps1`）與 CI 跑同一段 GDScript**，每個專案只有一份 `build.cfg` 不一樣。
名詞見 [CONTEXT.md](CONTEXT.md)，設計決策見 [docs/adr/](docs/adr/)。

| Module | 做什麼 |
|---|---|
| `BuildInfo` | **跟遊戲出貨**：`BuildInfo.label()` → `v0.4.2`、`0.4.2-dev.7+a1b2c3d`、編輯器裡是 `dev` |
| `BuildConfig` | 讀與檢查 `build.cfg`；`PLATFORMS`（平台 → Godot 匯出平台名稱，唯一一份；`macos` 是桌面平台）、`MOBILE_TARGETS` |
| `BuildVersion` | git tag → 版本（正式版、開發版、`.dirty`）、exe 的四段檔案版本、Android 的 versionCode |
| `BuildExclusions` | 匯出排除清單：固定樣式＋`prune_dirs` 裡沒被出貨內容引用的檔案 |
| `BuildPresets` | 檢查 `export_presets.cfg`（preset 存在、平台、Web 不開執行緒與 GDExtension、Android 不開 Gradle build、iOS 只匯出 Xcode 專案且有 Team ID、macOS 是 universal 且有簽章、App 識別碼不是預設值、手機目標的專案開了 ETC2/ASTC）；備份後寫入排除清單與版本、還原；`recover()` 處理上次沒還原的 |
| `BuildToolchain` | 手機目標的工具鏈介面：`available_here()`、`problems(debug)`、`export_file()`、`expected_outputs()`、`artifact_extension()`、`failure_hint()`。`BuildPipeline.toolchains`（平台 → 工具鏈）只透過它使用 |
| `BuildAndroid` | 這台機器能不能建 APK：android 匯出模板、Android SDK、JDK（17 以上）、debug keystore／release keystore 環境變數；缺什麼就說什麼與 SOP 段落；release 沒設 keystore 時，沒指定平台的建置略過 android（`skip_reason()`）。讀 Godot 的 editor settings（沒有那一項時用 `ANDROID_HOME`、`JAVA_HOME`，和 Godot 一樣） |
| `BuildIos` | 只在 macOS 上能建（其他系統明確拒絕、指向交接文件）：iOS 匯出模板、Xcode；`xcodebuild_args()` 組建到 iPhone 的參數 |
| `BuildDevice` | 本機 Android 裝置測試：選裝置（`adb devices`）、`adb install -r`、照 `build.cfg` 的 `[device_test] steps` 操作 App（`launch`、`wait`、`wait_log`、`force_stop`、`home`、`clear_data`、`tap`、`tap_node`、`swipe`）、讀 logcat（tag `godot`）用 `BuildTestVerdict` 判定。adb 呼叫都經過 `BuildProcess`（測試換成假的） |
| `BuildProcess` | 執行子程序：`run(程式, 參數, 逾時)` → `Outcome`（`code`、`text`、`timed_out`）；逾時就砍掉、stdout／stderr 輪流讀、UTF-8 解（Windows 中文不亂碼）。`start_daemon()` 帶起常駐程序（adb server）不讓 console 版 Godot 等它；`sleep()`、`now()` 是時鐘。建置前的測試、匯出、裝置測試的 adb、GodotToolBox 的測試總管都走它；`BuildPipeline.runner` 換成假的就能測整條建置（假匯出在暫存資料夾產生檔案）（ADR-0008） |
| `BuildPackager` | zip、`append_to_copy()`（複製 Godot 的 macOS zip 再補檔，保留執行權限）、清掉舊建置（同一個 commit 重建時取代舊的那份） |
| `BuildPipeline` | `check(targets, debug)`、`test()`、`build(targets, debug, run_tests)`、`device_test(apk, serial)`，各回傳 `Result`（`ok`、`lines`、`outputs`；`github_output()` 是 `$GITHUB_OUTPUT` 的格式）；`artifact_file()` 產物命名；`runner`（`BuildProcess`）跑測試、匯出與 adb；`templates_dir` 查桌面平台的匯出模板（空 = 不查）。CI 要的判斷（要不要建 android、SDK 套件、itch 推什麼）都在 `outputs`，YAML 只讀 |
| `BuildTestVerdict` | `judge(結束代碼, 輸出)` → 測試有沒有真的通過：結束代碼 0、找得到測試數量且全過（`N / M 通過`、`N passed, M failed`、`RUN-ALL-TESTS: PASS n/m`、GUT 的 `Tests`／`Failing Tests`）、沒有 `SCRIPT ERROR`、GUT 沒略過測試檔（`reason` 列出被略過的檔案）。`BuildPipeline.test()` 與 GodotToolBox 的測試總管共用 |
| `BuildPackages` | 專案根目錄的套件清單 `packages.cfg`（每個 GodotToolBox 套件的版本、來源 commit、部分複本的檔案、`sha256`）：讀寫、`content_hash()`（忽略 `.uid`、`.import`、CRLF／LF）、`problems()`（套件在專案裡被改過、資料夾或檔案不見）。`-Check`、`-TestsOnly`、建置前都驗證；GodotToolBox 的複本檢查與 `--update` 也用它算雜湊（GodotToolBox 的 docs/adr/0005） |
| `BuildChangelog` | 套件的 `CHANGELOG.md`：`latest_version()`（最新已發布的版本，`Unreleased` 不算）、`has_actions()`（一段版本裡有沒有「下游要做的事」）、`compare_versions()`；`upstream_reminders()` 是 `-Check` 的上游版本比對。GodotToolBox 的 `tools/` 也用它讀版本 |
| `BuildInstaller` | 把樣板裝進專案（不覆蓋已存在的檔案）、補 `.gitignore`；照 `build.cfg` 的 `[ci] run_on_main_push` 產生 `build_kit.yml`（`install_workflow()`）、`workflow_problems()` 比對兩者（[ADR-0009](docs/adr/0009-workflow-generated-from-build-cfg.md)） |
| `BuildUids` | 找出並補齊 `.tscn`／`.tres` 缺的 uid：`new(跳過的資料夾, 根目錄)` 掃描並算好要改的地方（`missing`、`broken`、`not_imported`），也列出沒有 `unique_id` 的節點（`missing_node_ids`，只列不補），`write()` 才寫，`problems()` 給 `-Check`；`skip_from()`／`skip_problem()` 讀 `build.cfg` 的 `[uids] skip`。只改那幾行文字（[ADR-0010](docs/adr/0010-fill-uids-by-editing-text.md)） |
| `BuildSceneFiles` | 給 Agent 的一次性 headless 腳本由 Godot 存場景與 Resource：`edit_scene(路徑, edit)`（以編輯狀態打開、改完存回）、`save_scene(根節點, 路徑)`、`save_resource(resource, 路徑)`；存檔時保留檔案原本的標頭 uid（見「場景檔由 Godot 存」） |
| `hooks/scene_files_guard.sh` | Claude Code 的 PreToolUse hook：擋寫檔、改檔工具寫 `.tscn`／`.tres`，訊息指向 `.claude/rules/scene-files.md` |
| `tools/build.gd`、`tools/install.gd`、`tools/uids.gd` | 命令列入口（`build.ps1`、`build.sh`（Mac）與 CI 呼叫 build.gd；build.gd 負責寫 `$GITHUB_OUTPUT`） |

**專案 = `build.cfg` 所在的資料夾**：`export_presets.cfg`、git、測試、`build/` 都以它為準。排除清單與 `BuildInfo` 一律針對正在執行的專案（實際使用時兩者相同）。

相依：無。需要 git（版本號）與該 Godot 版本的匯出模板。Android 另外需要 Android SDK 與 JDK（見下面「Android（手機目標）」）。

## 來源

從 element-path（ElementPath）的 `build.ps1`、`tools/export_exclusions.gd`、`.github/workflows/tests.yml` 抽出來重寫（0.1.0）；手機目標、裝置測試、CI 的 Android 是之後在 GodotToolBox 加的（見「版本紀錄」）。

## 安裝

```
godot --headless --path . -s res://addons/build_kit/tools/install.gd
```

剛複製進來、還沒匯入過的專案也能直接跑。會寫入（已存在的不覆蓋，`-- --force` 才覆蓋）：`build.ps1`、`build.sh`（macOS／Linux；iOS 建置機用）、`build.cfg`、`.github/workflows/build_kit.yml`（照 `build.cfg` 產生）、`.github/actions/setup-godot/action.yml`，並在 `.gitignore` 加 `/build/` 與 `build_info.gen.tres`。`-- --workflow` 只照現在的 `build.cfg` 重新產生 `build_kit.yml`，其他檔案不動（不能和 `--force` 一起用）。參數打錯時結束代碼 2、什麼都不寫。然後：

1. 編輯器「專案 → 匯出」新增 **Web** 與 **Windows Desktop** 兩個 preset（名稱照 `build.cfg` 的 `[presets]`）。`export_presets.cfg` **要進 git**（Godot 4 的密碼在 `.godot/export_credentials.cfg`，不在這個檔）。
   - Web：`variant/thread_support` 與 `variant/extensions_support` 關閉（`-Check` 會擋）
   - Windows：`binary_format/embed_pck=true`、`application/icon` 用 `.ico`、`modify_resources=true`
2. 填 `build.cfg`（說明在檔案裡）：`name`、`godot_version`、`test_args`、`[test_env]`、`bundle`、`[export]`、`[ci]`、`[itch]`。
3. `./build.ps1 -Check`（檢查 build.cfg、preset、Godot 版本；`export_presets.cfg` 還沒進 git 時只提醒，本機照樣能建），再 `./build.ps1`。
4. 遊戲裡顯示版本：`version_label.text = BuildInfo.label()`。

## 本機建置

```
./build.ps1                     測試 → 匯出所有平台 → build/<版本>/
./build.ps1 -Target web         只建 Web（也可以 windows、macos、android）
./build.ps1 -SkipTests          不跑測試
./build.ps1 -Check              只檢查設定（含 packages.cfg 的套件雜湊、缺的 uid）
./build.ps1 -TestsOnly          只跑測試
./build.ps1 -DebugBuild         debug 版（輸出資料夾加 -debug；Android 用 debug keystore）
./build.ps1 -Target android -DebugBuild -DeviceTest              建好 APK → 裝到開著的模擬器／手機 → 跑 → 判定（見「本機裝置測試」）
./build.ps1 -Target android -DebugBuild -DeviceTest -Device R58M 指定裝置（adb devices 的名稱；只開一台時不用）
```

找 Godot 的順序：`-Godot <路徑>` → `$env:GODOT_BIN` → `build.cfg` 的 `godot_version` 在 `$env:GODOT_HOME`（預設是專案的上一層，即 `Desktop\Godots`）找 `Godot_v<版本>_win64*` 裡的 `*_console.exe`；**找不到指定版本就停止**（不會偷用別的版本，匯出模板會對不上）。沒有 `godot_version` 時才用 PATH 上的 `godot`。
`-Check` 也會比對正在跑的 Godot 與 `godot_version`。
**桌面平台的匯出模板**：`-Check` 與建置前檢查這台機器有沒有 web（`web_nothreads_<release|debug>.zip` 或 `web_<…>.zip`）、windows（`windows_<…>_x86_64.exe`）、macos（`macos.zip`）的匯出模板（正在跑的 Godot 那一版的 `export_templates/`）。沒指定平台時**略過**缺模板的平台、印一行說缺哪個檔，其他照建（例：Windows 上沒有 macOS 模板，`./build.ps1` 只建 web、windows）；明確 `-Target macos` 時一開始就失敗。和手機目標的略過規則相同。CI 上（有 `GITHUB_ACTIONS`）不略過：缺模板就失敗，不會默默少建一個平台。
換 Godot 版本：把新版解壓到 `Desktop\Godots`，改 `build.cfg` 的 `godot_version`。

輸出：

```
build/0.4.2/                     開發版的資料夾把 + 換成 _：0.4.2-dev.7_a1b2c3d（build_info.json 裡仍是 +）
  web/            index.html、index.pck、index.wasm…（可以直接 butler push）
  windows/        <name>.exe（pck 嵌在裡面）
  <name>-0.4.2-web.zip
  <name>-0.4.2-windows.zip       含 bundle 的檔案（授權、CHANGELOG）
  macos/<name>.zip               Godot 匯出的 .app（zip）
  <name>-0.4.2-macos.zip         上面那個 zip 再補 bundle 的檔案（.app 的執行權限保留）
  android/<name>-0.4.2-android.apk   手機目標的產物就是安裝檔（不再壓縮）；旁邊的 .idsig 是簽章用的，不用管
  build_info.json                版本、commit、Godot 版本、日期、是否略過測試
```

每次（含 `-Check`、`-TestsOnly`）都先 `--import` 一次再建置（已匯入的專案約 3–5 秒），pull 到新的 `class_name` 或素材不用手動匯入；理由見 [ADR-0006](docs/adr/0006-import-before-every-build.md)。

本機 `build/` 只保留最近 `keep_builds` 次（預設 5）；只算 build_kit 建出來的資料夾（有 `build_info.json` 的），舊流程的輸出或自己放的東西不會被刪。
同一個 commit 再建一次（版本號相同，或只差 `.dirty`、打了 tag 變成正式版）時，取代這個 commit 的舊建置，所以保留的每一份都是不同的 commit；debug 建置（`-debug` 資料夾）和一般建置分開算，建 debug APK 不會刪掉同一個 commit 的一般建置。

## 補齊缺的 uid

由 Godot 在命令列存的 `.tscn`／`.tres`（godot MCP、`BuildSceneFiles`）沒有 uid：標頭沒有 `uid="…"`、`ext_resource` 只有 `path`。缺 uid 的檔案搬家時引用會斷。

```
godot --headless --path . -s res://addons/build_kit/tools/uids.gd              補齊
godot --headless --path . -s res://addons/build_kit/tools/uids.gd -- --check   只列出、不改（有缺就結束代碼 1）
```

- 每處一行（`缺 uid：`／`已補 uid：`、`斷掉的引用：`、`查不到 uid：`、`缺 unique_id（不是 Godot 存的）：`，都印在 stdout），最後一行 `BUILD-UIDS: 補了 N 處、斷掉的引用 M 處、缺 unique_id K 處`（`--check` 是「缺 N 處」）。
- 結束代碼：0 沒問題；1 有斷掉的引用、缺 unique_id、專案還沒匯入、寫檔失敗，或 `--check` 有缺；2 參數或 `build.cfg` 的 `[uids]` 錯。
- **只改那幾行文字**，不載入也不重存資源（沒有 `@tool` 腳本的副作用、不需要 autoload）。標頭的 uid 和編輯器存檔給的相同，之後編輯器再存也不會變；`ext_resource` 照編輯器的順序寫成 `type uid path id`（[ADR-0010](docs/adr/0010-fill-uids-by-editing-text.md)）。
- 引用的檔案不存在（斷掉的引用）：列出來、那行不動，自己修。
- 專案還沒匯入（查不到被引用素材的 uid）：一個檔案都不改，先 `--headless --path . --import`。`build.ps1` 每次都先匯入，所以 `-Check` 不會遇到。
- 跳過的資料夾：`build.cfg` 的 `[uids] skip`（沒寫 = `addons`），加上以 `.` 開頭、有 `.gdignore` 的資料夾。**下游不要拿掉 `addons`**：套件的 uid 在 GodotToolBox 補，改了套件複本 `packages.cfg` 的雜湊會對不上；GodotToolBox 自己是 `skip=PackedStringArray()`。
- `-Check` 與每次建置前都跑同一段檢查（`BuildUids.problems()`）：有缺 uid、斷掉的引用或缺 unique_id 就失敗，列出每一處，並給補齊的指令或轉換的方法。
- **缺 unique_id**：`.tscn` 的 `[node]` 沒有 `unique_id=…`，代表這個場景不是 Godot 4.6 以後存的（手寫，或舊版存的）。工具不補，列出 `檔案：節點路徑`；轉換見下一節。
- 保留 CRLF 與沒有結尾換行；要補 uid 的檔案寫回時拿掉開頭的 UTF-8 BOM（Godot 讀不懂有 BOM 的 `.tscn`），不用補的檔案不動。不是 `[gd_` 開頭的檔案整個跳過。已經有 uid 的不動，就算和路徑算出來的值不同。

## 場景檔由 Godot 存

`.tscn`／`.tres` 的內容一律由 Godot 序列化，Agent 不用寫檔工具手寫（GodotToolBox 的 docs/adr/0011）：手寫的檔案在編輯器存一次就整個重排、補上 `unique_id`，git 冒出一大段沒意義的 diff。流程（編輯器關著 → 新場景用 godot MCP、其餘用一次性 headless 腳本＋`BuildSceneFiles` → `tools/uids.gd`）寫在專案的 `.claude/rules/scene-files.md`，godot-template 已經帶好；hook 擋寫檔工具，`-Check` 擋缺 unique_id 的場景。

專案的 `.claude/settings.json` 要有這個 hook（範本已經有）：

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Write|Edit|MultiEdit|NotebookEdit",
        "hooks": [{ "type": "command", "command": "sh \"$CLAUDE_PROJECT_DIR/addons/build_kit/hooks/scene_files_guard.sh\"" }]
      }
    ]
  }
}
```

- hook 是 `sh` 腳本：macOS 直接跑；Windows 要有 Git Bash（Claude Code 預設用它跑 hook）。沒有 Git Bash 時 hook 不生效，靠 `-Check` 抓。
- `BuildSceneFiles` 要在一次性腳本的 `_initialize()` 呼叫（`_init()` 時 autoload 還沒登記），用 `preload("res://addons/build_kit/build_scene_files.gd")`；存檔前讀出標頭 uid、存完用 `ResourceSaver.set_uid` 寫回，只對 `res://` 有效。
- 不要用 godot MCP 改既有檔案：它會丟掉用 autoload 的腳本、拿掉 uid、把 instanced 子場景的屬性整批寫成覆寫（#179 的驗證）。
- **既有專案轉換一次**：關掉其他會寫場景的工具，在編輯器逐一打開 `-Check` 列出的場景存檔，看過 diff、`-Check` 通過再 commit。Project → Tools → Upgrade Project Files 也行，但它重寫整個專案（已經是新格式的檔案也重排，有 `@tool` 的場景會被存進工具產生的東西），只留缺 unique_id 的檔案、其他還原。

## 套件清單（packages.cfg）

專案根目錄的 `packages.cfg` 記錄 `addons/` 底下哪些是 GodotToolBox 的套件（ConfigFile，一個套件一段）：

```ini
[build_kit]
version="0.8.1"                 ; 套件 CHANGELOG.md 最新已發布的版本
commit="<GodotToolBox 的 commit>"  ; 從哪個 commit 複製；不知道時是空的
sha256="<內容雜湊>"

[fx_util]
version="0.1.0"
commit="…"
files=PackedStringArray("CONFETTI.md", "examples/fx_confetti.gd")   ; 部分複本才有：只複製了這些
sha256="…"
```

- **`-Check`、`-TestsOnly`（CI 推上 main 時跑）、建置前**都驗證每個套件的內容和 `sha256` 相同；不同就失敗，指出哪個套件，說明「套件要在 GodotToolBox 改」。沒有 `packages.cfg` 時不檢查。
- 雜湊：每個檔案「相對路徑\n內容（CRLF 換成 LF）的 SHA-256\n」依路徑排序串起來再算一次 SHA-256；`.uid`、`.import` 的本體檔在就不算（GodotToolBox 的 docs/adr/0005）。整包的套件算資料夾裡所有檔案（有複製 `tests/` 就含 `tests/`），部分複本只算 `files`（部分複本自己的 `README.md` 不列，可以自由改）。
- **`-Check` 提醒落後**：專案旁邊有 `../GodotToolBox`（上游）時，比對每個套件的 `version` 和上游 `addons/<套件>/CHANGELOG.md` 的最新版本，落後的每個一行「上游有新版：loc_kit 0.4.0 → 0.5.0（有「下游要做的事」，見 …/CHANGELOG.md）」；旁邊沒有上游（例如 CI）時一行「略過版本比對」。只是提醒，檢查照樣通過；什麼時候升級由專案自己決定（GodotToolBox 的 docs/adr/0006）。
- **不要手改**：由 GodotToolBox 的 `tools/check_package_copies.gd` 產生（`--write-manifest=<專案>`）與更新（`--update=<專案>:<套件>`，刪掉舊的再複製、改寫 `packages.cfg`、印出跳過版本的遷移步驟），見 GodotToolBox `tools/README.md`。

## Android（手機目標）

`build.cfg` 的 `targets` 加 `"android"`，`[presets] android="Android"`。在 Windows 本機與 CI（Linux）都能建；走 Godot 的**預建 APK 模板**（不用 Gradle build）。

1. 工具鏈（Android Studio、SDK 套件、JDK、debug keystore、模擬器）照 **GodotToolBox 的 `sop/mobile_export/`** 裝。
2. 編輯器「專案 → 匯出」新增 **Android** preset：
   - `package/unique_name`：`com.<github帳號>.<專案名小寫>`（例：`com.curtislo226.kingsball`；Android 與 iOS 相同）
   - `gradle_build/use_gradle_build=false`
   - architectures：`arm64-v8a`（手機）＋`x86_64`（模擬器）
   - 螢幕方向用專案設定 `display/window/handheld/orientation`：選一個方向並鎖住（`4` = sensor landscape、`5` = sensor portrait；見 GodotToolBox 的 `sop/mobile_export` §2）
3. 專案設定開 `rendering/textures/vram_compression/import_etc2_astc=true`（Android 匯出必須開）。
4. `./build.ps1 -Target android -DebugBuild` → `build/<版本>-debug/android/<name>-<版本>-android.apk`，`adb install -r` 裝到模擬器。

| | debug（`-DebugBuild`） | release |
|---|---|---|
| keystore | Godot 的 debug keystore（editor settings 的 `export/android/debug_keystore`，或 `GODOT_ANDROID_KEYSTORE_DEBUG_PATH`） | 你自己的：環境變數 `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`、`_USER`、`_PASSWORD`（Godot 本身就認這三個） |
| 沒有時 | `-Check`／建置一開始就失敗並說明 | 沒指定平台（建 `build.cfg` 全部 targets）時**略過 android**、印一行說缺哪幾個變數與 SOP「簽章（keystore）」，其他平台照建、結果通過（和 CI 沒有 keystore secrets 時一樣）；`build.cfg` 的平台全部被略過（例：MobileTest 只有 android、ios，在 Windows 上）時 `-Check` 只檢查設定、照樣通過，真的建置則因為沒有平台可建而失敗；明確 `-Target android` 才失敗。**密碼不寫進 repo**，CI 用 GitHub secrets（使用者自己設定） |

- `version/name` 寫入版本字串、`version/code`（versionCode）＝ major×10⁷＋minor×10⁵＋patch×10³＋tag 之後的 commit 數，新版一定比舊版大（minor、patch 最多 99，commit 數最多 999）。
- 建置前 `BuildAndroid` 先檢查：android 匯出模板、Android SDK 路徑、JDK（17 以上；PATH 上的 JDK 8 不能用）、keystore、ETC2/ASTC。**SDK 裡要哪一版 build-tools／platform 由 Godot 自己檢查**（4.8-stable 要 `build-tools;36.1.0` 與 `platforms;android-36`），匯出失敗時看印出的 Godot 輸出與 SOP「已知問題」。
- 產物不存在就算失敗（不會「成功但沒有產物」）。

## 本機裝置測試（Android）

**本機是主要的驗收迴路**（CI 額度用完或排隊時不用等）：`./build.ps1 -Target android -DebugBuild -DeviceTest`（`build.gd -- --target=android --debug --device-test [--device=<serial>]`）

1. 照常檢查 → 測試 → 建 APK；建置失敗就不往下做。
2. 找 adb：Android SDK（editor settings 的 `export/android/android_sdk_path`，沒有時 `ANDROID_HOME`）的 `platform-tools/adb`。找不到 → 失敗並指向 SOP。
3. 選裝置：先帶起 adb server（Windows 用 WMI，server 不算建置程序的子孫，建置結束時不會被它卡住；ADR-0007），再 `adb devices` 只有一台時用它；有好幾台要 `-Device <serial>`；沒有、`unauthorized` → 明確失敗並說明怎麼辦；`offline`、`authorizing`、`connecting`（adb server 被別的工具重啟後的暫時狀態）先等最多 30 秒，還是沒變成 `device` 才失敗。
4. `adb install -r`（保留 App 資料）→ `adb logcat -c` → 依序執行 `[device_test] steps`。package 從 Android preset 的 `package/unique_name` 讀。
5. 讀 `adb logcat -d -v raw -s godot`，每 2 秒一次，直到**最後出現的測試數量行**全過（`N / M 通過`，規則同 `BuildTestVerdict`），或出現 `SCRIPT ERROR`（馬上失敗），或超過 `timeout` 秒（用最後讀到的數量判失敗）。
6. 印 logcat 最後 40 行，**最後一行是 `N / M 通過`**；結束代碼 0 通過、1 失敗、2 參數錯（`--device-test` 只能配 android、不能和 `--check`／`--tests-only` 一起用）。

`build.cfg`：

```
[device_test]
steps=PackedStringArray("clear_data", "launch", "wait_log:通過,120", "wait:3", "force_stop", "launch", "wait_log:通過,120", "wait:3", "tap:0.8,0.3", "swipe:0.72,0.2,0.92,0.45,500", "home", "wait:4", "launch", "wait:3")
launch_args=PackedStringArray("--checklist-auto")
timeout=120
```

| 步驟 | adb |
|---|---|
| `launch` | `am start -a MAIN -c LAUNCHER -p <package>`（已在背景時是回到 App）；有 `launch_args` 時先用 `run-as <package>` 寫到 App 的 `user://build_kit_launch_args.txt`（一行一個），App 用 `BuildDevice.received_launch_args()` 讀；測試結束時刪掉 |
| `wait:<秒>` | 等（0 < 秒 ≤ 600） |
| `wait_log:<文字>,<最多秒>` | 等到 App 從上一次 `launch` 之後在 log（tag `godot`）印出含這段文字的行；時間到還沒印 → 失敗在這一步。模擬器忙的時候冷啟動可能要 30 秒以上，用它代替猜秒數 |
| `force_stop` | `am force-stop <package>` |
| `home` | `input keyevent KEYCODE_HOME`（切到背景） |
| `clear_data` | `pm clear <package>`（等於第一次安裝；`install -r` 會保留資料，要驗「第一次啟動」就先放這步） |
| `tap:<x>,<y>` | `input tap`；座標是**螢幕的比例**（0–1，以目前方向的 `dumpsys window displays` 的 `cur=寬x高` 換算），不綁定解析度 |
| `tap_node:<名稱>` | `input tap` 節點矩形的中心：從上一次 `launch` 之後 logcat 裡**最後一份印完的畫面快照**找這個名稱的節點（見下面「用節點名稱點」） |
| `swipe:<x1>,<y1>,<x2>,<y2>[,<毫秒>]` | `input swipe`（預設 300 毫秒） |

- 沒有 `[device_test]` 時：`launch`、`wait:5`、等 60 秒。步驟名稱或參數錯（`reboot`、`wait:0`、座標超出 0–1、`tap_node:` 沒有名稱或名稱有空白）是設定問題：`-Check` 就擋下，不會建完才發現。
- **App 要自己在 log 印測試數量**（`N / M 通過`），build_kit 只執行步驟與判定。要哪些操作（重開驗存檔、Home 驗暫停恢復、點擊）由專案決定。
- **啟動參數不走 intent**：Godot 4.8-dev6 的 Android 模板不收 `am start --esa command_line_params`（logcat 是 `Launch intent … with parameters []`），所以改寫檔案；`run-as` 只能用在 debug 建置（debuggable），release APK 的裝置測試不要用 `launch_args`。
- adb 的輸出用 `OS.execute_with_pipe` 讀原始位元組再當 UTF-8 解（`OS.execute` 在 Windows 會把中文變亂碼）。
- 模擬器同時給別的 Agent／專案用時，會搶前景：跑之前先看 `adb shell dumpsys activity activities | grep topResumedActivity`。
### 用節點名稱點（`tap_node`）

版面換了也不用改座標：App 用 capture_kit 的**畫面快照**把畫面上的按鈕印到 logcat，`tap_node:<名稱>` 照最後一份去點。

```
steps=PackedStringArray("clear_data", "launch", "wait_log:通過,120", "tap:0.5,0.05", "wait:1", "tap_node:StartButton", "wait:1", "tap_node:Confirm")
```

- **App 這邊**：debug 建置、掛 capture_kit 的 `CapSnapshot` autoload（capture_kit README「畫面快照」；`build.cfg` 的 `exclude` 要留下 `addons/capture_kit/snapshot/`）。build_kit 不依賴 capture_kit：格式由 build_kit 自己解析（`BuildDevice.snapshot_nodes()`），對應 **capture_kit 0.2.x** 的「畫面快照的格式」；capture_kit 改格式（升 minor）時 `build_device_tests.gd` 裡照它 README 範例寫的樣本要跟著改，build_kit 也要升版。
- 名稱是快照裡的名稱（Node 的 `name`，空白換成 `_`）；自動產生的名字（`@Button@15`）不穩定，在場景裡取名。
- 只看**上一次 `launch` 之後**印的快照（`force_stop` 後重開時，舊的那份座標可能已經不對）；沒有 `launch` 時看整段測試。快照在點擊放開、換場景後等畫面穩定才印（capture_kit 0.3 起：約 0.25 秒，畫面一直在變時最多 3 秒）：**連續兩個 `tap_node` 中間放 `wait:1`**，否則第二步看到的還是前一個畫面。
- 那一步失敗（不點）的情況：還沒有快照（App 沒掛 autoload、release 建置、或剛啟動還沒印——`launch` 後先 `wait:1`；capture_kit 0.2.x 啟動後不會自動印，要先 `tap` 一下空白處再 `wait:1`）、快照裡沒有這個名稱（訊息列出有哪些）、同名的有好幾個、節點是 `disabled`。
- 快照的像素是**視窗像素**；`screen/immersive_mode=true`（全螢幕）時就是螢幕像素，直接用 `input tap`；畫面被 stretch、有黑邊時快照已換算。不是全螢幕（狀態列、瀏海讓視窗不從左上角開始）時會偏一段，build_kit 不補償。
- adb server 被重啟（例如別的工具用了不同版本的 adb）時裝置會短暫 `offline`：選裝置時會等最多 30 秒；建置期間被重啟就在選裝置那步等。還是失敗就 `adb wait-for-device` 後再跑一次。

## macOS（桌面平台）

`build.cfg` 的 `targets` 加 `"macos"`、`[presets] macos="macOS"`、`[itch] macos="mac"`。**桌面平台，不是手機目標**：Windows、Mac、CI 的 Linux runner 都建得出來（`--no-mobile` 不會拿掉它），不需要 iOS 建置機、不用開 ETC2/ASTC。

1. 編輯器「專案 → 匯出 → 新增 → macOS」，名稱和 `[presets] macos` 一樣（`macOS`）：
   - `binary_format/architecture="universal"`（Intel＋Apple Silicon；`-Check` 會擋其他值）
   - `codesign/codesign`：**Built-in**（`1`，ad-hoc 簽章）。Apple Silicon 一定要有簽章才能執行，關掉（`0`）會被 `-Check` 擋
   - `application/bundle_identifier`：和 iOS、Android 同一個 App 識別碼 `com.<github帳號>.<專案名小寫>`（預設值會被擋）
   - `application/icon`：1024×1024 的 PNG（Godot 轉成 `icon.icns`）
2. `./build.ps1 -Target macos` → `build/<版本>/<name>-<版本>-macos.zip`，裡面是 `<name>.app` 與 `bundle` 的檔案。

- 版本：`application/short_version` = `1.2.3`、`application/version` = 遞增整數（和 iOS 同一組，等於 Android 的 versionCode）。
- 打包：複製 Godot 匯出的 zip，再用 `ZIPPacker.APPEND_ADDINZIP` 補 `bundle` 的檔案，原本的內容不動。**不能把 .app 解開再用 `zip_dir` 重壓**：ZIPPacker 寫不出 unix 執行權限，重壓後的 `.app` 在 Mac 上打不開。
- itch.io：channel 預設 `mac`；CI 用 `butler push <name>-<版本>-macos.zip`（推 zip 會保留執行權限，不是推資料夾）。GitHub Release 和其他 zip 一起附上。
- **沒有公證（notarization）**：沒有 Apple Developer 帳號（US$99/年）就只有 ad-hoc 簽章。玩家從網頁下載的 `.app` 第一次打開會被 Gatekeeper 擋，要到「系統設定 → 隱私權與安全性 → 強制打開」；用 itch app 安裝的不會被擋。
- 正式簽章＋公證要 Developer ID 憑證：使用者自己設成 GitHub secret，Godot 讀 `GODOT_MACOS_CODESIGN_*`、`GODOT_MACOS_NOTARIZATION_*` 環境變數，Agent 不經手。build_kit 目前不幫忙接這些 secrets。
- CI 只在 Linux 匯出、不在 macOS runner 上驗證（`codesign --verify`、`lipo -archs`、啟動）：私人 repo 的 macOS runner 分鐘數按 10 倍計。要驗證時在 Mac 上手動做（見下面）。

在 Mac 上驗收一個 zip：

```
ditto -x -k <name>-<版本>-macos.zip out && cd out
lipo -archs <name>.app/Contents/MacOS/<name>          # x86_64 arm64
codesign --verify --deep --strict <name>.app          # 沒有輸出 = 通過；codesign -dv 會顯示 Signature=adhoc
<name>.app/Contents/MacOS/<name> --headless --quit-after 120
```

## iOS（手機目標，只在 iOS 建置機上）

iOS 只能在 Mac 上匯出與簽章。`build.cfg` 可以照樣列 `ios`（設定跨機器共用）：

| 在哪裡 | 沒指定平台（`./build.ps1`、CI） | 指定 `ios` |
|---|---|---|
| Windows、Linux（CI） | **略過 ios**，印「略過 ios（這台機器建不了…）」，其他平台照建 | **失敗**：「iOS 只能在 iOS 建置機（使用者的 Mac）上建」 |
| Mac | 照建 | 照建 |

Mac 上用 `build.sh`（和 `build.ps1` 同一段程式、讀同一份 `build.cfg`）：

```
bash ./build.sh --target=ios --check --debug     # preset、ios 匯出模板、Xcode
bash ./build.sh --target=ios --debug             # build/<版本>-debug/ios/<name>.xcodeproj，產物 <name>-<版本>-ios.zip
```

- iOS preset：`application/export_project_only=true`（只匯出 Xcode 專案）、`application/app_store_team_id`（免費 Personal Team 也有）、`application/bundle_identifier` = `com.<github帳號>.<專案名小寫>`（和 Android 相同）。
- 版本：`application/short_version` = `1.2.3`、`application/version` = 和 Android versionCode 相同的遞增整數。
- 簽章與裝到 iPhone 在 Mac 上用 `xcodebuild`（參數見 `BuildIos.xcodebuild_args()`）。完整步驟與只有人能做的事（Apple ID、信任開發者、7 天重簽）：GodotToolBox 的 `docs/mac_agent_handoff.md`。
- iOS 不跑 CI（GitHub 的 macOS runner 分鐘數按 10 倍計）。

## 版本號

git tag 是唯一來源（`v0.4.2`）：

| 狀況 | 版本 | exe 檔案版本 |
|---|---|---|
| 就在 tag `v0.4.2` 上、工作區乾淨 | `0.4.2`（正式版） | 0.4.2.0 |
| tag 之後 7 個 commit | `0.4.2-dev.7+a1b2c3d` | 0.4.2.7 |
| 還沒有 tag | `0.0.0-dev.<commit 數>+a1b2c3d` | 0.0.0.N |
| 有沒提交的修改 | 再加 `.dirty`（不算正式版） | |

發佈：更新 `CHANGELOG.md` → commit → `git tag v0.4.2` → `git push --follow-tags`。

## CI（`.github/workflows/build_kit.yml`）

| 觸發 | 做什麼 |
|---|---|
| 推上 main | 只跑測試（`--tests-only`），不建置。其他分支、PR 不跑：開 PR 前在本機跑 `./build.ps1`。`[ci] run_on_main_push=false` 時連測試都不跑（見下面「推上 main 不跑 CI」） |
| 手動執行（使用者說「我要成品」：`gh workflow run build_kit.yml --ref <分支>`，或 Actions → Build → Run workflow） | 先跑測試，再匯出所有**桌面**平台（web、windows、macos；`--no-mobile`），zip 保留 3 天（Actions → 該次執行 → Artifacts） |
| 推 `v*` tag | 正式建置、建立 GitHub Release（說明用 `CHANGELOG.md`）；`[itch] target` 有填且設了 `BUTLER_API_KEY` 時上傳 itch.io |
| 手動執行勾「Build Android」、推 `v*` tag | `build.cfg` 有 android 時：Android job 建 debug APK（保留 3 天）；有 keystore secrets 時另外建 release APK，tag 時附在 Release。見下面「CI 的 Android」 |

- Godot 與匯出模板從 godotengine/godot-builds 下載，有快取（同版本第二次起約省一半時間）。
- 成品只在使用者明說要的時候建（GodotToolBox 的 docs/adr/0007）：push 不建置，省 Actions 分鐘數與 artifact 配額。
- 同一分支有新的 push 時，舊的執行會被取消（tag 不會）；push 與手動執行分開排隊，push 不會取消正在建的成品。
- 跑在 Linux runner（Windows 版也在 Linux 匯出）。GitHub Free 的私人 repo 每月 2000 分鐘。
- 失敗時 log 會有 `::error::` 註記；匯出失敗會印出 Godot 輸出的最後 30 行；匯入失敗會印出匯入輸出。
- 只有手機目標的專案（MobileTest）：桌面的 build job 會印「這次不建任何平台，略過（不是失敗）：android, ios 是手機目標…」，不算失敗（`--no-mobile --if-configured`）。
- **artifact 上傳失敗只警告、不讓建置失敗**：所有 `upload-artifact` 步驟都是 `continue-on-error: true`，失敗時下一步印 `::warning::`（成品其實有建出來，常見原因是帳號的 artifact 儲存配額用完）。原因：GitHub 的額度（分鐘數、artifact 儲存）用完時，CI 不該因為「存不了成品」變紅、蓋掉真正的建置結果。**本機建置（`./build.ps1`）才是主要驗收迴路**，CI 只是額外確認；建不出成品（匯出失敗、APK 沒產生）照樣失敗。

### 推上 main 不跑 CI（`[ci] run_on_main_push`）

私人 repo 想把 Actions 分鐘數只留給發版與成品時（例：ElementPath），在 `build.cfg` 關掉：

```ini
[ci]
run_on_main_push=false
```

然後重新產生 workflow，兩個檔案一起 commit：

```
godot --headless --path . -s res://addons/build_kit/tools/install.gd -- --workflow
```

- 關掉後推上 main 不啟動任何 job；推 `v*` tag 與手動執行照舊跑測試與建置。測試改成 push 前在本機跑（`./build.ps1` 或 `-TestsOnly`）。
- 設定只在 `build.cfg`：`install.gd` 照它產生 `build_kit.yml`（第一次安裝、`--workflow`），所以**不要直接把 `templates/ci.yml` 複製過去**、也不要手改 `build_kit.yml`。`--force` 會先用樣板蓋掉 `build.cfg`，開關回到 true（本來就不要用 `--force` 升級）。
- `-Check` 與每次建置前比對兩者：`build.cfg` 和 `build_kit.yml` 不一致（例如改了開關沒重新產生，或照舊複製了樣板）就失敗並給上面那行指令。沒有 `build_kit.yml` 的專案不檢查。
- 開關不在 workflow 裡讀 `build.cfg`，見 [ADR-0009](docs/adr/0009-workflow-generated-from-build-cfg.md)。

### CI 的 Android

- 只在**手動執行勾「Build Android」**（Actions → Build → Run workflow）或**推 `v*` tag** 時跑：Android 匯出要裝 JDK、SDK 套件，一次約多幾分鐘；GitHub Free 私人 repo 每月 2000 分鐘，不要每次 push 都建。
- 用 runner 內建的 Android SDK（`ANDROID_HOME`）＋ Temurin JDK 17，照 `build.cfg` 的 `[android] sdk_packages` 用 sdkmanager 安裝；debug keystore 每次臨時產生（不是秘密）。
- **release APK 的 keystore 由使用者自己設定**（Agent 不經手）。沒設定時 release 略過，log 有 `::warning::` 說明；debug APK 照建。設定：
  1. 建 keystore（一次，自己保管、不要進 repo）：
     `keytool -genkeypair -v -keystore release.keystore -alias <名稱> -keyalg RSA -keysize 2048 -validity 10000`
  2. 設三個 repo secrets（`gh secret set <名稱> -R curtislo226/<repo>`，或網頁 Settings → Secrets and variables → Actions）：
     - `ANDROID_KEYSTORE_BASE64`：keystore 檔案的 base64（PowerShell：`[Convert]::ToBase64String([IO.File]::ReadAllBytes("release.keystore")) | gh secret set ANDROID_KEYSTORE_BASE64 -R curtislo226/<repo>`）
     - `ANDROID_KEYSTORE_USER`：alias
     - `ANDROID_KEYSTORE_PASSWORD`：密碼
  3. 本機 release 建置用同一組值設環境變數 `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`／`_USER`／`_PASSWORD`。
- 換 Godot 版本時，`[android] sdk_packages` 跟著 Godot 要求的版本改（本機建置前的檢查與 CI 的安裝都讀它）。
- **CI 不自己解析 `build.cfg`**（ADR-0002）：test job 跑 `build.gd -- --tests-only` 時寫出 `android`（`targets` 有沒有 android，換行、註解都照 Godot 的 ConfigFile 讀）與 `android_sdk_packages`（空白分隔；沒寫時用 `BuildConfig` 的預設值，YAML 沒有第二份）；Android job 讀 `needs.test.outputs`，`targets` 沒有 android 時整個 job 顯示 skipped。
- 唯一的例外是 `setup-godot` 讀 `godot_version`：那時還沒有 Godot 可以跑 build.gd。
- 專案需要額外的 CI 步驟（例如 ElementPath 的整局試玩）：在自己的 workflow 另外加 job，不要改 `build_kit.yml`（重新安裝會蓋掉）。

## 上傳 itch.io

**Agent 注意：使用者表示要上傳 itch.io 時，提醒他 API key 要自己設定（Agent 不能經手 key），並給他下面的步驟。**

1. itch.io → 右上頭像 → Settings → **API keys** → Generate new API key，複製。
2. 設成 repo 的 secret（擇一）：
   - 終端機：`gh secret set BUTLER_API_KEY -R curtislo226/<repo>`，貼上 key、Enter
   - 網頁：GitHub repo → Settings → Secrets and variables → Actions → New repository secret，名稱 `BUTLER_API_KEY`
3. itch.io 上先建立遊戲頁面（Web 版要把「Kind of project」設成 HTML，上傳後勾「This file will be played in the browser」）。
4. `build.cfg` 的 `[itch] target="<itch 帳號>/<遊戲網址名稱>"`；channel 預設 `html5`、`windows`、`mac`（macOS），某個平台不想上傳就把它的 channel 留空（例如 `windows=""`）。
5. 推 `v*` tag，或 Actions → Build → Run workflow 勾「Also upload to itch.io」。

推什麼由 `build.gd` 決定，寫在 build job 的 `itch_pushes`（一行一個「路徑<Tab>user/game:channel」）：Web、Windows 推匯出的資料夾，macOS 推打包好的 `<name>-<版本>-macos.zip`（保留執行權限）；channel 留空的平台、手機目標（android、ios）不推。

沒設 secret 時 CI 只會出警告、不會失敗。Steam 維持手動上傳。

## 規則與限制

- **`prune_dirs` 只適合「有靜態引用」的素材**：排除邏輯從主場景、autoload、翻譯、圖示、`shipped_dirs` 出發，沿資源相依與程式碼裡的 `"res://…"` 字串找。用目錄列表或組字串（`"res://ui/%s.png" % name`）載入的檔案找不到，會被排掉——這種資料夾不要放進 `prune_dirs`，或放進 `shipped_dirs`。
- Web 版不含 GDExtension：程式裡呼叫 GodotSteam 這類擴充前先 `Engine.has_singleton("Steam")`。
- **換 Godot 版本後**：刪掉 `.godot/` 重新匯入一次，把變動的 `.import` 檔 commit。新版 Godot 常會在 `.import` 補新參數；沒 commit 的話 CI 從頭匯入時會改到它們，版本變成 `.dirty`，打 tag 也不算正式版（godot-template 從 4.6 升 4.8 時發生過）。
- `build.ps1` 只能有 ASCII（Windows PowerShell 5.1 用系統字碼頁讀）。
- 建置時會暫時改 `export_presets.cfg`（先備份到 `build/.export_presets.backup`）、寫 `addons/build_kit/build_info.gen.tres`，結束時還原／刪除。中途被強制結束（Ctrl+C、當掉）時，**下一次 check／test／build 一開始會自動還原並提示**。
- 測試需要環境變數（例如 ElementPath 的 `EP_TEST_LANGUAGE`）：寫在 `build.cfg` 的 `[test_env]`。
- 建置前的測試最多跑 `[build] test_timeout` 秒（沒寫是 600），超過就砍掉、判「逾時」、建置失敗。測試比較久的專案在 `build.cfg` 的 `[build]` 加 `test_timeout=<秒>`。匯出每個平台最多 `[build] export_timeout` 秒（沒寫是 1800），超過也砍掉、判失敗。
- **結束代碼 0 不代表通過**：`test()` 用 `BuildTestVerdict` 判定，測試輸出裡**一定要有測試數量**（GUT 會自己印；自己寫的測試最後印「N / M 通過」），否則判失敗。輸出裡有 `SCRIPT ERROR`、`Parse Error`、`Failed to load script` 也判失敗。GUT 略過測試檔（有語法錯誤，或檔名符合規則但沒繼承 `GutTest`）時判失敗，原因列出每一支被略過的檔案；這要靠 GUT 的警告，`log_level` 設 0 會關掉警告、就抓不到。直接跑 GUT 不會擋，驗收用 `./build.ps1 -TestsOnly`。GUT 的 Risky／Pending 不算失敗（和 GUT 一樣）。理由見 [ADR-0001](docs/adr/0001-exit-code-is-not-a-pass.md)。
- 需要「測試輸出檢查」這類專案專屬的把關：寫成專案自己的 GDScript 測試入口（像 GodotToolBox 的 `tools/run_all_tests.gd`），`test_args` 指向它。
- 只支援 GDScript 專案（沒有 .NET 匯出）。
- 裝置測試只支援 Android（iOS 的裝置測試要在 Mac 上，還沒有）；adb 做不到多指觸控；`tap`／`swipe` 座標是比例，App 的版面依螢幕比例變時要自己調，或改用 `tap_node`（要 capture_kit 的畫面快照，見「用節點名稱點」）。單次 adb 呼叫最多 120 秒（`BuildDevice.CALL_TIMEOUT`），超過就砍掉程序、那一步失敗並指向 SOP；整體等 logcat 結果的時間是 `[device_test] timeout`。
- 補 uid 只算得出正在跑的專案的 uid：`tools/uids.gd` 與 `-Check` 都要在那個專案裡跑；`BuildPipeline` 的 `build.cfg` 不屬於正在跑的專案時不查 uid（`uid_root` 空的）。
- Android 只支援預建模板：Gradle build、Android plugin、自訂 AndroidManifest 不支援（preset 開了 Gradle build 會被擋）。

## 測試與 Demo

```
godot --headless --path . -s res://addons/build_kit/tests/build_pipeline_tests.gd   # 一個模組的測試（不真的匯出）
./build.ps1                                                                      # 真的建一次（GodotToolBox 自己）
godot --path . -- --demo=build_kit
```

測試依模組分檔（`tests/`，共用的假物件與 `_check` 在 `build_kit_test_base.gd`，各檔 extends 它）：`build_version_config_tests.gd`（BuildVersion、BuildConfig、BuildInfo）、`build_presets_tests.gd`（BuildPresets、BuildExclusions）、`build_packager_tests.gd`（BuildPackager、BuildInstaller）、`build_pipeline_tests.gd`（BuildPipeline、BuildTestVerdict）、`build_packages_tests.gd`（BuildPackages、BuildChangelog、建置前的套件清單檢查與上游版本比對）、`build_toolchain_tests.gd`（BuildAndroid、BuildIos）、`build_device_tests.gd`（BuildDevice、BuildProcess）、`build_uids_tests.gd`（BuildUids、`tools/uids.gd`、`-Check` 的 uid 與 unique_id 檢查；在 user:// 建 fixture 專案，用另一個 Godot 行程匯入、跑工具，約 20 秒）、`build_scene_files_tests.gd`（BuildSceneFiles：在 user:// 建有 autoload 的 fixture 專案、另一個 Godot 行程跑一次性腳本；`hooks/scene_files_guard.sh`：用 sh 跑模擬的工具呼叫，Windows 要有 Git Bash）。每支最後印 `N / M 通過`；GodotToolBox 的 `tools/run_all_tests.gd` 全部登記。

Demo：這個專案自己的建置狀態（`BuildInfo`、`build.cfg`、git 版本、preset 檢查、缺的 uid 與 unique_id、排除清單），不會真的匯出。

## 遷移

### 既有專案加手機目標（從任何舊版）

只建 Web／Windows 的專案（godot-template 或 0.1.x 起的舊專案）要加 android／ios 時，照順序做；細節在 GodotToolBox 的 `sop/mobile_export/`（§2 專案設定、§4.1 升級）。

1. **更新套件**（編輯器關著、在專案根目錄）：整個 `addons/build_kit/` 刪掉再從 GodotToolBox 複製（避免留下舊檔），`templates/` 裡的 `build.ps1`、`build.sh` 覆蓋到專案根目錄，`setup-godot.yml` → `.github/actions/setup-godot/action.yml`，`.github/workflows/build_kit.yml` 用 `install.gd -- --workflow` 重新產生（照 `build.cfg`；0.8.2 以前是直接複製 `ci.yml`）。`build.sh` 第一次進 git 時 `git add build.sh` 後 `git update-index --chmod=+x build.sh`（`git ls-files -s build.sh` 要是 `100755`，否則 Mac 拒絕執行）。**不要**用 `install.gd -- --force`（會蓋掉 `build.cfg`）。專案改過 `build_kit.yml` 的話先看 diff。
2. **App 識別碼**：`com.<github帳號>.<專案名小寫>`，Android 的 `package/unique_name` 與 iOS 的 `application/bundle_identifier` 用同一個（例：`com.curtislo226.kingsball`）。編輯器預設的 `com.example.$genname` 會被 `-Check` 擋。
3. **專案設定**：`rendering/textures/vram_compression/import_etc2_astc=true`（手機目標必須開，`-Check` 會擋），之後 `--headless --path . --import` 重新匯入、有變動的 `.import` 要 commit；方向 `display/window/handheld/orientation`（選一個方向並鎖住：橫式 `4`、直式 `5`）。
4. **Android preset**：編輯器「專案 → 匯出 → 新增 → Android」，名稱和 `[presets] android` 一樣（`Android`）。要改：`package/unique_name`（App 識別碼）、`package/name`（遊戲名）、`gradle_build/use_gradle_build=false`、architectures `arm64-v8a`＋`x86_64`、`screen/immersive_mode=true`、App 圖示。存檔時 Godot 會順便改到其他 preset，一起 commit。**iOS preset 由 Mac Agent 在 Mac 上加**（`docs/mac_agent_handoff.md`），Windows 這邊不用先有。
5. **`build.cfg`**（其他段落不動；註解寫在自己的一行）：
   ```ini
   [build]
   targets=PackedStringArray("web", "windows", "android", "ios")

   [presets]
   android="Android"
   ios="iOS"

   [android]
   sdk_packages=PackedStringArray("platform-tools", "build-tools;36.1.0", "platforms;android-36")

   [itch]
   android=""
   ios=""
   ```
   要本機裝置測試時再加 `[device_test]`（見上面「本機裝置測試」）。`[presets]`／`[itch]` 的 android、ios 先寫著沒關係——只有列在 `targets` 的平台才會檢查 preset；**preset 還沒做好就不要先把 android 加進 `targets`**，否則 `./build.ps1` 會失敗（godot-template 就是這樣：段落寫好、`targets` 維持 web、windows）。
6. **檢查與建置**：`./build.ps1 -Target android -DebugBuild -Check` → `./build.ps1 -Target android -DebugBuild` → 裝到模擬器（或 `-DeviceTest`）。加了 android 之後，沒設 release keystore 環境變數時，不加 `-DebugBuild` 的 `./build.ps1`／`-Check` 會略過 android 並說明、其他平台照建；要 release APK 時設好 keystore 再 `./build.ps1 -Target android`（沒設就失敗）。工具鏈（SDK、JDK、debug keystore、模擬器）沒裝時 `-Check` 會說缺什麼、指向 SOP 哪一段。

### 各版本

- **0.12.1 → 0.13.0**（場景檔由 Godot 存：`BuildSceneFiles`、hook、`-Check` 擋缺 unique_id）：複製整個 `addons/build_kit/`（多了 `build_scene_files.gd`、`hooks/`），之後 `--headless --path . --import`。照 CHANGELOG 的「下游要做的事」加 hook 與規則、轉換一次舊場景。`build.ps1`、`build.sh`、yml、`build.cfg` 不用動。
- **0.12.0 → 0.12.1**（版本例子換成 4.8-stable）：複製整個 `addons/build_kit/`，其他檔案不用動。要換到 Godot 4.8 stable 照 CHANGELOG 的「下游要做的事」。
- **0.11.0 → 0.12.0**（本機缺桌面匯出模板時略過該平台、`-Target` 指定時提早失敗）：複製整個 `addons/build_kit/`，`build.ps1`、`build.sh`、yml、`build.cfg` 都不用動。`CLAUDE.md` 裡「這台沒有某平台的模板，建置要加 `-Target`」之類的警告可以刪。
- **0.10.1 → 0.11.0**（補齊缺的 uid、`-Check` 擋缺 uid）：複製整個 `addons/build_kit/`（多了 `build_uids.gd`、`tools/uids.gd`），之後 `--headless --path . --import`。`build.ps1`、`build.sh`、yml 不用動；`build.cfg` 不用改（沒有 `[uids]` 時跳過 `addons`），要多跳過資料夾時加 `[uids] skip`（見樣板）。然後 `./build.ps1 -Check`：列出缺 uid 的地方就跑一次 `tools/uids.gd` 補齊、commit；斷掉的引用自己修。
- **0.10.0 → 0.10.1**（全部平台都略過時 `-Check` 照樣通過）：複製整個 `addons/build_kit/`，其他都不用動。
- **0.9.0 → 0.10.0**（沒有 release keystore 時預設建置略過 android）：複製整個 `addons/build_kit/`，`build.cfg`（targets 保留 android，CI 的 Android job 讀它）、`build.ps1`、`build.sh`、yml 都不用動。之後沒設 release keystore 的 `./build.ps1 -Check`、`./build.ps1` 就會通過（略過 android 並印一行說明）。
- **0.8.2 → 0.9.0**（推上 main 可以不跑 CI、同一個 commit 重建時取代舊建置）：複製整個 `addons/build_kit/`，然後**用 `install.gd -- --workflow` 重新產生 `.github/workflows/build_kit.yml`**（不要再直接複製 `templates/ci.yml`；沒有 `[ci]` 的 `build.cfg` 照舊推上 main 跑測試，產生出來的內容和樣板一樣）。要推上 main 不跑 CI 的專案在 `build.cfg` 加 `[ci] run_on_main_push=false` 再產生一次（見「推上 main 不跑 CI」）。`build.ps1`、`build.sh` 不用動。
- **0.8.1 → 0.8.2**（GUT 略過的測試檔算失敗）：複製整個 `addons/build_kit/`，`build.cfg`、`build.ps1`、`build.sh`、yml 都不用動。之後驗收用 `./build.ps1 -TestsOnly`，不要直接跑 GUT；自己寫過「逐一 load 測試檔」守護測試的專案可以評估拿掉。
- **0.8.0 → 0.8.1**（成品等使用者明說才建）：`templates/ci.yml` 覆蓋 `.github/workflows/build_kit.yml`（只換 yml 也行，`addons/build_kit/` 其他檔案的行為沒變）。`build.cfg`、`build.ps1`、`build.sh` 不用動。專案自己的 workflow 照同一個原則改：推上 main 只跑檢查、建置與長時間的驗證改成手動執行。
- **0.7.1 → 0.8.0**（`-Check` 提醒落後）：整個 `addons/build_kit/` 換掉（多了 `build_changelog.gd`）。`build.ps1`、`build.sh`、CI 的 yml、`build.cfg` 不用動。
- **0.7.0 → 0.7.1**（`tap_node`）：整個 `addons/build_kit/` 換掉。`build.ps1`、`build.sh`、CI 的 yml、`build.cfg` 不用動；要用 `tap_node` 時 App 先掛 capture_kit 0.2.x 的 `CapSnapshot` autoload（capture_kit README「遷移 0.1.0 → 0.2.0」），再把 `[device_test] steps` 裡的 `tap:<x>,<y>` 換成 `tap_node:<名稱>`。
- **0.6.2 → 0.7.0**（套件清單 `packages.cfg`）：整個 `addons/build_kit/` 換掉（多了 `build_packages.gd`），之後 `--headless --path . --import`。`build.ps1`、`build.sh`、CI 的 yml、`build.cfg` 不用動。
  沒有 `packages.cfg` 時行為不變；要讓 `-Check` 與 CI 擋「在遊戲裡改了套件」：在 GodotToolBox 跑 `tools/check_package_copies.gd -- --write-manifest=<專案>`（部分複本加 `--partial=<套件>`；先加 `--dry-run` 看內容），把產生的 `packages.cfg` commit 進專案。之後更新套件改用 `--update=<專案>:<套件>`。
- **0.6.1 → 0.6.2**（CI 改讀 build.gd 的輸出）：整個 `addons/build_kit/` 換掉，**`templates/ci.yml` 一定要覆蓋 `.github/workflows/build_kit.yml`**（新的 build.gd 不再輸出 `itch_target`、`itch_<平台>`，舊的 workflow 會讀不到而不上傳 itch；改成讀 `itch_pushes`）。`build.cfg`、`build.ps1`、`build.sh` 不用動。專案自己的 workflow 讀了 `itch_target`／`itch_<平台>` 的改讀 `itch_pushes`。
- **0.6.0 → 0.6.1**（匯出也有逾時）：先**刪掉整個舊的 `addons/build_kit/`** 再複製，之後 `--headless --path . --import`。`build.ps1`、`build.sh`、CI 的 yml、`build.cfg` 不用動（匯出逾時預設 1800 秒；匯出特別久的專案在 `[build]` 加 `export_timeout=<秒>`）。專案的測試若呼叫 `BuildPipeline._print_tail()`，參數改成一個 String。升級後跑一次 `./build.ps1`，產物應該和之前一樣。
- **0.5.6 → 0.6.0**（加 macos 桌面平台）：整個 `addons/build_kit/` 換掉，`templates/build.ps1` 覆蓋根目錄的 `build.ps1`（`-Target` 多了 `macos`），`templates/ci.yml` 覆蓋 `.github/workflows/build_kit.yml`（itch 多推 `mac` channel）。不加 macos 的專案 `build.cfg` 不用改，輸出完全不變。
  要加 macOS：照上面「macOS（桌面平台）」新增 preset，`build.cfg` 的 `targets` 加 `"macos"`、`[presets] macos="macOS"`、`[itch] macos="mac"`（不想上傳就留空）。**preset 還沒做好就不要先加進 `targets`**。

- **0.5.5 → 0.5.6**（子程序集中到 `BuildProcess`、測試有逾時）：先**刪掉整個舊的 `addons/build_kit/`** 再複製（多了 `build_process.gd`），之後 `--headless --path . --import`。`build.ps1`、`build.sh`、CI 的 yml 不用動；`build.cfg` 不用改（測試逾時預設 600 秒，要更久時 `[build]` 加 `test_timeout=<秒>`）。專案程式或測試用到 `BuildDevice.Runner` 的改成 `BuildProcess`（`run()` 回傳 `BuildProcess.Outcome`，不是 `[code, text]`），`BuildPipeline.device_runner` 改成 `runner`。升級後跑一次 `./build.ps1 -TestsOnly`：輸出的中文應該正常、仍是「測試通過（N / M 項）」。
- **0.5.3 → 0.5.4**（每次建置前都匯入）：整個 `addons/build_kit/` 換掉，`templates/build.ps1`、`templates/build.sh` 覆蓋到專案根目錄的 `build.ps1`、`build.sh`（**這兩支才是修正本身**，只換套件不會生效）。`build.cfg`、CI 的兩個 yml 不用動。
- **0.5.1 → 0.5.2**（測試拆檔，行為不變）：先**刪掉整個舊的 `addons/build_kit/`** 再複製（只覆蓋的話舊的 `tests/build_kit_tests.gd` 會留著）；`build.ps1`、`build.sh`、`build.cfg` 不用動。專案自己的測試總管若登記了 `build_kit_tests.gd`，改成六支新檔名。
- **0.5.0 → 0.5.1**（adb 不會卡死）：整個 `addons/build_kit/` 換掉即可；`build.ps1`、`build.sh`、`build.cfg` 不用動。
- **0.4.1 → 0.5.0**（本機裝置測試）：複製整個 `addons/build_kit/`（多了 `build_device.gd`），`build.ps1` 從 `templates/build.ps1` 覆蓋（多了 `-DeviceTest`、`-Device`），`build.sh` 從 `templates/build.sh` 覆蓋（只改註解）。
  `build.cfg` 不用改也能跑（預設 `launch`、`wait:5`）；要裝置測試時加 `[device_test]`（`steps`、`launch_args`、`timeout`，見樣板與上面「本機裝置測試」），App 在 log 印 `N / M 通過`。沒用裝置測試的專案行為不變。
- **0.4.0 → 0.4.1**（artifact 上傳失敗只警告）：複製整個 `addons/build_kit/`，`templates/ci.yml` 覆蓋 `.github/workflows/build_kit.yml`。`build.cfg` 不用改。
- **0.3.0 → 0.4.0**（CI 建 Android）：複製整個 `addons/build_kit/`，`templates/ci.yml` 覆蓋 `.github/workflows/build_kit.yml`。`build.cfg` 加 `[android] sdk_packages`（沒寫時用 4.8-dev6 的預設值）。
  CI 的 build job 改成 `--no-mobile --if-configured`：沒有 Web 的專案每次 push 不會再失敗。
- **0.2.0 → 0.3.0**（加 ios、Mac 的 build.sh）：複製整個 `addons/build_kit/`（多了 `build_toolchain.gd`、`build_ios.gd`），`build.ps1` 從 `templates/build.ps1` 覆蓋，`templates/build.sh` 複製到專案根目錄（或 `install.gd` 只會補上不存在的檔案）。
  有 android 的專案：`BuildAndroid.problems()` 不再需要專案路徑；ETC2/ASTC 改由 preset 檢查回報（訊息相同）。程式沒有直接呼叫它們的話不用改。
  要加 iOS：`build.cfg` 的 `targets` 加 `"ios"`、`[presets] ios="iOS"`、`[itch] ios=""`；iOS preset 由 Mac Agent 在 Mac 上加（`docs/mac_agent_handoff.md`）。
- **0.1.3 → 0.2.0**（加手機目標 android）：複製整個 `addons/build_kit/`（多了 `build_android.gd`），`build.ps1` 從 `templates/build.ps1` 覆蓋（`-Target` 多了 `android`）。
  只建 Web／Windows 的專案不用改 `build.cfg`，行為不變。要加 Android：照上面「Android（手機目標）」做，`build.cfg` 加 `android` target、`[presets] android="Android"`、`[itch] android=""`。
- **0.1.2 → 0.1.3**：複製整個 `addons/build_kit/`（多了 `build_test_verdict.gd`）。先跑一次 `./build.ps1 -TestsOnly`：輸出要出現「測試通過（N / M 項）」。
  如果變成「沒有測試結果」，代表 `test_args` 跑的東西沒有印出測試數量——在測試入口最後印「N / M 通過」。
  2026-11-27 已用目前的輸出確認：ElementPath（`tools/run_gut.gd`，1378 項）、KingsBall（GUT，88 項）都會判為通過，不用改。

## 版本紀錄

見 [CHANGELOG.md](CHANGELOG.md)（每版改了什麼、下游要做的事）。

