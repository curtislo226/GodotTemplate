# CLAUDE.md（暫時版本）

這是從 godot-template 開的專案：先跑 `/godot-bootstrap`，它會依建置目標與專案類型勾選 GodotToolBox 套件，並產生正式版 CLAUDE.md。

## 結構與命名

- `scripts/domain/`：Domain，純邏輯，可以不開場景用 GUT 測。
- `scripts/presentation/`：Presentation，Godot 節點腳本；場景放 `scenes/`，與 `scripts/presentation/` 對應。
- `assets/{audio,images,fonts}/`：素材。
- `tests/`：GUT 測試（`test_*.gd`）。
- N 前綴規則：
  1. 繼承 Node（含 Control、Node2D…）的 class_name 一律 N 開頭，autoload 腳本也是（`NAudioManager`）。
  2. autoload 註冊名稱不加 N（`AudioManager`），避免和 class_name 撞名。
  3. Domain 類別不加 N，不可以引用 N 類別或 Node；依賴只有 Presentation → Domain。
  4. GodotToolBox 套件內的類別維持套件前綴（`Loc…`、`Spr…`），不加 N。

## 註解

`.gd` 零註解，`#`、`##` 都不寫（GodotToolBox ADR-0009）。`tests/contracts/test_no_comments.gd` 掃 `scripts/`，字串裡的 `#` 與 `#region`／`#endregion` 不算。原本想寫的改放到：

| 原本想寫的 | 改放到 |
|---|---|
| 契約 | 命名與型別 |
| 後果警告 | 函式名，或所在目錄的 CLAUDE.md |
| regex、格式字串 | 有名字的常數 |
| Godot 怪行為 | 所在目錄的 CLAUDE.md＋ADR |

- 測試因為註解失敗時，先做 code review：註解代表程式或文件不夠清楚，改名、拆函式，或寫進所在目錄的 CLAUDE.md、ADR，不要只刪註解。
- 例外清單 `tests/contracts/comment_exceptions.txt` **只有使用者能加**：一行一筆 `路徑 | 行內容的開頭 | 使用者要求的原因`（例 `res://scripts/domain/x.gd | # 保留 | 使用者要求`）。

## 規則

- 名詞見 `CONTEXT.md`：用表裡的詞、不用「別說」；新概念先寫進 `CONTEXT.md` 再命名。目錄的規則寫在那個目錄的 `CLAUDE.md`（用到才建），重大決策寫 `docs/adr/`；分工見 `docs/agents/domain.md`。
- `addons/` 不要改；套件問題開 GodotToolBox issue（見 `docs/agents/issue-tracker.md`）。
- **畫面驗收**：改了看得到的東西（Shader、材質、粒子、Theme、UI 排版、燈光、攝影機、新的畫面節點），回報完成前照 skill `visual-check`（GodotToolBox `sop/visual_check`）用 capture_kit 的 `cap_shot` 截圖、自己打開看、照硬標準逐條寫結論；只截不看不算，拿不準就做。還沒裝 capture_kit（範本不預裝）：先問使用者，再從 GodotToolBox 用 `check_package_copies.gd -- --update=<專案資料夾名>:capture_kit` 複製。
- 測試：`./build.ps1 -TestsOnly`（看輸出的通過數，結束代碼 0 不代表通過）。
- 建置：`./build.ps1`；成品（CI 的 build）等使用者明說才建（GodotToolBox ADR-0007）。
- commit、push 前要先問使用者。
