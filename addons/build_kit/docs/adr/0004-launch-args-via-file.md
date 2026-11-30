# 裝置測試的啟動參數寫成 App 的檔案，不走 intent

Godot 4.8 的 Android 模板不收 `am start` 傳的 `command_line_params`（logcat 顯示 `with parameters []`），App 用 `OS.get_cmdline_args()` 讀不到。
決定：每次 `launch` 前用 `run-as <package>` 把 `launch_args` 寫到 App 的 `user://build_kit_launch_args.txt`（一行一個），App 用 `BuildDevice.received_launch_args()` 讀，測試結束時刪掉。
代價：`run-as` 只能用在 debug（debuggable）建置；參數經過 Windows 命令列、adb shell 與 `sh -c`，所以只收英數與 `_ . = : / -`、只用單引號。Godot 之後若支援 intent 參數，可以改回去。
