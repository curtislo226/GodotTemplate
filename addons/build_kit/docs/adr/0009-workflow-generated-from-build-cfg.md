# build_kit.yml 由 install.gd 照 build.cfg 產生，不是直接複製的樣板

私人 repo 的 Actions 每分鐘都算額度；ElementPath 決定平常的測試、建置都在本機做，只讓發版與手動執行用 CI（GodotToolBox#140）。要「推上 main 不啟動任何 job」，只能從 workflow 的觸發條件拿掉 main：GitHub 在 job 開始前不讀 repo 裡的檔案，job 的 `if:` 只看得到 `github`、`inputs`、`vars` 這些 context。讀 `build.cfg` 的閘門 job 每次 push 仍要開 runner、算至少 1 分鐘；repo 變數（`vars`）則讓設定離開 `build.cfg`，重新安裝 workflow 時也看不出來。
決定：`build.cfg` 的 `[ci] run_on_main_push`（預設 true）是唯一的設定，`BuildInstaller` 用它把 `templates/ci.yml` 產生成 `.github/workflows/build_kit.yml`（false 時拿掉 push 的 `branches: [main]`，只留 `v*` tag 與手動執行）。`install.gd -- --workflow` 只重新產生 workflow；`-Check` 與每次建置前比對 workflow 和開關，不一致就失敗並給這行指令。

## Consequences

- workflow 不再等於樣板：升級時「`templates/ci.yml` 覆蓋 `build_kit.yml`」改成「跑 `install.gd -- --workflow`」。照舊直接複製的專案，關掉開關時本機 `-Check`／建置會擋下來。
- 推上 main 不跑 CI 的專案，CI 不再檢查 main 上的每個 commit：測試要在本機 push 前跑（`./build.ps1` 或 `-TestsOnly`）。
- 產生只做一件事（拿掉一行）；之後要依 `build.cfg` 改 workflow 的其他部分時沿用同一個產生器，不要讓下游手改 `build_kit.yml`。
