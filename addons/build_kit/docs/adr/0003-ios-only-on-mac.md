# iOS 只在 iOS 建置機（Mac）上建，不進 CI

iOS 的匯出與簽章需要 Xcode，只能在 macOS 上做；GitHub 的 macOS runner 分鐘數按 10 倍計，免費方案撐不住。
決定：`BuildIos.available_here()` 只在 macOS 為 true；其他機器沒指定平台時略過 ios（`build.cfg` 可以照樣列 ios，設定跨機器共用），指定 ios 就明確失敗並指向交接文件 `docs/mac_agent_handoff.md`。Mac 上用 `build.sh` 跑同一段程式，由 Mac Agent 負責；CI 的 workflow 不建 iOS。
