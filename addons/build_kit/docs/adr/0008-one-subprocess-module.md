# 長時間的子程序都經過 BuildProcess，建置前的測試有逾時

ADR-0005 的做法（`execute_with_pipe`、輪流讀兩條管線、UTF-8、逾時就砍）原本只在 `BuildDevice.Runner`；GodotToolBox 的測試總管自己又寫了一份，`BuildPipeline` 跑建置前的遊戲測試則用 `OS.execute`：測試卡住時建置永遠等，Windows 上中文輸出是亂碼（數量行判得對只是正規式剛好吞掉亂碼），`BuildTestVerdict.judge` 的 `timed_out` 從沒被傳入（GodotToolBox#52）。
決定：抽成 `BuildProcess`（`run(程式, 參數, 逾時) -> Outcome{code, text, timed_out}`、`start_daemon`、`sleep`、`now`），`BuildDevice.Runner` 拿掉、不留別名。`BuildPipeline.runner` 是唯一的接縫：建置前的測試與裝置測試的 adb 都經過它，測試換成假的（`FakeProcess`）。測試的逾時是 `build.cfg` 的 `[build] test_timeout`（預設 600 秒）；adb 單次呼叫仍是 `BuildDevice.CALL_TIMEOUT`，逾時時由 `BuildDevice` 補上 SOP 的指引（`BuildProcess` 不知道 adb）。

## Consequences

- 刻意不走 `BuildProcess` 的：`BuildVersion` 的 `git`、`BuildIos` 的 `xcodebuild -version`、`BuildInstaller` 的 `chmod`——瞬間結束、輸出不轉印、不需要逾時。
- 匯出（`BuildPipeline._export`）在 0.6.1 接上 `runner`（GodotToolBox#57）：逾時另設 `[build] export_timeout`（預設 1800 秒），和測試的 `test_timeout` 分開——匯出慢的是專案大小，不是測試數量。
- 舊的 `BuildDevice.Runner`／`device_runner`／`run()` 回傳 `[code, text]` 不相容；只有 build_kit 自己的測試用到（README「遷移」0.5.5 → 0.5.6）。
