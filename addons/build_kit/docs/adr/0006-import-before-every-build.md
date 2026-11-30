# 每次建置前都先匯入專案

`build.ps1`、`build.sh` 用 `-s` 跑 `build.gd`，測試也是 `-s` 子行程；`-s` 不會掃描專案，只認上次匯入留下的類別快取與已匯入的資源。原本只在類別快取裡沒有 `BuildPipeline` 時才匯入，所以已經建置過的專案 pull 到新的 `class_name`（MobileTest 加 font_kit 的 `FontKitSet`）後，測試 Parse Error；同一次 pull 新增的字型檔也還沒匯入，`.tres` 讀不到它。

決定：殼層腳本每次都先跑一次 `--import`（輸出丟掉，不看結束代碼），之後類別快取裡還是沒有 `BuildPipeline` 才再跑一次。兩支腳本行為一致；CI 本來就從頭匯入，不變。

- **一次就夠**：Godot 4.8-dev6（Windows）實測，已建置的專案加新 `class_name`、從 MobileTest 38ea6a5 換到 ec6b266（新類別＋新字型）、刪掉 `.godot/` 從頭匯入，都是一次 `--import` 後類別快取就完整、測試通過。issue 裡「要手動跑兩次」在 Windows 重現不出來（回報者在 Mac 上）；第二次只留給第一次後仍沒有 `BuildPipeline` 的情況，和舊版首次匯入跑兩次的保險相同。
- **代價**：每次建置多 3–5 秒（已匯入的 MobileTest 約 3 秒、GodotToolBox 約 5 秒）；`-Check`、`-TestsOnly` 也一樣。
- **沒採用「比對類別快取與專案所有 `class_name`、不一致才匯入」**：要在 PowerShell 與 bash 各寫一份解析（還要處理 `.gdignore`、改名、刪除），違反 ADR-0002 殼層不加判斷的原則；而且只看類別抓不到新增、改過的素材，匯入本來就是 Godot 判斷「哪些要重做」的地方，已匯入的檔案它會略過。
- 不能把匯入搬進 `BuildPipeline`：`build.gd` 自己就要靠類別快取找到 build_kit 的類別（升級 build_kit 新增類別時也一樣），只能由殼層先匯入。
