# adb 用 execute_with_pipe、輪流讀 stdout 與 stderr

`OS.execute` 在 Windows 會把 adb 輸出的中文變成亂碼；而先讀完 stdout 再讀 stderr 時，adb 往 stderr 寫超過管線緩衝區就會卡在寫入、永遠不結束（0.5.1 修正）。
決定：`BuildDevice.Runner.run` 用 `OS.execute_with_pipe` 讀原始位元組再當 UTF-8 解，邊等程序結束邊非阻塞地輪流讀兩條管線，並設單次逾時（`CALL_TIMEOUT`），超過就 `OS.kill`、結束代碼 -1。
