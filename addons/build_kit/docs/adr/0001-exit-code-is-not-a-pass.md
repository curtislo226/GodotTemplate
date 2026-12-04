# 結束代碼 0 不代表測試通過

Godot 在腳本出錯（Parse Error、`_initialize` 中途中止、`quit()` 沒被呼叫）時常常照樣回傳 0，只看結束代碼會把沒跑完的測試當成通過（0.1.3 以前就是這樣）。
決定：`BuildTestVerdict` 同時要求結束代碼 0、輸出裡找得到測試數量（從最後一行往回找 `N / M 通過`、`N passed, M failed`、`RUN-ALL-TESTS`、GUT 的 `Tests`／`Failing Tests`）且總數 > 0、全部通過，並且沒有 `SCRIPT ERROR`、`Parse Error`、`Failed to load script`，GUT 也沒有略過測試檔（`Ignoring script <路徑> because …`：語法錯誤或沒繼承 `GutTest`，GUT 自己照樣回報全過）。
代價是每個專案的測試入口都必須印出測試數量；`BuildPipeline.test()`、裝置測試的 logcat 判定與 GodotToolBox 的測試總管共用這一份規則。做法參考 https://github.com/hibi/godot-claude-kit 。
