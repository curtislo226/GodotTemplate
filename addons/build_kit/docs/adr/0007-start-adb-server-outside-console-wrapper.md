# adb server 用 WMI 帶起來，不當 Godot 的子孫程序

Windows 的 console 版 Godot（`*_console.exe`，build.ps1 用的）會等所有子孫程序結束才退出。adb server 沒在跑時，第一個 adb 指令會把它帶起來成為建置程序的子孫，而它是常駐的，所以裝置測試通過後建置程序永遠不結束（GodotToolBox#43）。`OS.execute`、`OS.create_process`、`Start-Process` 帶起來的都一樣會被等。
決定：`BuildDevice.pick()` 先呼叫 `Runner.start_daemon(adb, ["start-server"])`，adb 說 server 不見了要重試前也再呼叫一次。Windows 上 `start_daemon` 用 PowerShell 的 `Invoke-CimMethod Win32_Process Create` 啟動（程序由 WMI 建立，不屬於 Godot），再等那個指令本身結束；其他平台照一般的 `run()`。

## Consequences

- Windows 的裝置測試需要 PowerShell 與 WMI（Windows 內建）。WMI 失敗時 `start_daemon` 回傳非 0，接下來的 `adb devices` 仍會自己帶起 server，又回到會卡住的情況。
