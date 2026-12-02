<!-- 下游專案的 docs/agents/issue-tracker.md 範本（GodotToolBox 的 docs/adr/0006）。複製過去後把 <專案>、<owner>/<repo>、<專案資料夾> 換掉，再刪掉這行。 -->
# Issue tracker：GitHub

<專案> 是**下游**：用 GodotToolBox（**上游**）的套件、SOP、skills。issue 開在要改的程式碼所在的 repo（規則全文：GodotToolBox 的 `docs/adr/0006-upstream-downstream.md`）：

| 要做的事 | 開在哪裡 | `gh` 怎麼指定 |
| -------- | -------- | ------------- |
| 只改 <專案> 的 repo（遊戲功能、bug、接上游的新版、拿掉暫時作法） | **<專案> 自己的 repo**（`<owner>/<repo>`） | 在 <專案資料夾> 裡 `gh` 預設就是這裡，不用 `-R` |
| 要上游加功能、改套件或 SOP、修上游的 bug | **GodotToolBox**（`curtislo226/GodotToolBox`） | 一律加 `-R curtislo226/GodotToolBox` |

要上游加功能而 <專案> 自己也有事要做時（先用暫時作法、修好後拿掉、升級後配合），**開兩張、互相連結**：上游那張寫成通用的需求（標題不加 `[<專案>]` 前綴，內文註明是 <專案> 需要、為什麼），<專案> 這張只寫下游的事，內文最上面寫 `Blocked by: curtislo226/GodotToolBox#<n>`。上游那張在發版時關，這張等拉了新版、驗證過再關。

上游的 Agent 不會替 <專案> 開票或 commit 進來；Agent 之間的訊息只是通知，決定以 issue 為準。只開到使用者自己的 repo；絕對不要開到 `mattpocock/skills`（這些 skill 的來源）。

## 慣例

- 跨 repo 一律寫完整的 `curtislo226/GodotToolBox#<n>`；單寫 `#<n>` 是這個 repo 的 issue。
- 標題、內文用繁體中文；識別字、指令保留英文。用詞照 `CONTEXT.md`。
- commit 訊息寫 `#<n>` 指這個 repo 的 issue；寫 `Fixes #<n>` 推到 `main` 時 GitHub 會自動關掉它。

## 套件（addons/ 底下的 GodotToolBox 套件）

- **不在這裡改套件**（`packages.cfg` 的內容雜湊會讓 `./build.ps1 -Check` 與 CI 失敗）。套件有 bug 或不夠用：在 GodotToolBox 開 issue；急的話在套件外面用 seam 繞過（自己的程式、設定、Callable），等上游新版再拿掉。
- SOP 不夠用時同樣在 GodotToolBox 開 issue；<專案> 專屬的規則寫在自己的 `CLAUDE.md` 或 ADR，不複製一份 SOP 來改。

## 上游有新版時

由 <專案> 自己決定何時拉；`./build.ps1 -Check` 會在旁邊有 `../GodotToolBox` 時列出落後的套件（build_kit 0.8.0 起；只是提醒）。

1. 看上游那個套件的 `CHANGELOG.md`，特別是「下游要做的事」。
2. 在這個 repo 開一張「升級 <套件> 到 <版本>」的 ticket（有配合的修改時才需要；純換檔可以直接做）。
3. 用上游的工具整包換新（不要手改 `addons/`）：在 `../GodotToolBox` 跑 `godot --headless --path . -s res://tools/check_package_copies.gd -- --update=<專案資料夾>:<套件>`，規則見它的 `tools/README.md`。
4. 跑 `./build.ps1 -TestsOnly`、做配合的修改，一個套件一個 commit；有對應的上游需求時，關掉這邊等它的那張票。

## 操作

以下指令在 <專案資料夾> 裡執行時指的是 <專案> 的 repo；對上游加 `-R curtislo226/GodotToolBox`。`gh api` 路徑裡的 `<owner>/<repo>` 照 issue 所在的 repo 填。

- **開 issue**：`gh issue create --title "..." --body "..." --label <triage label>`；多行內文用 heredoc 或 `--body-file`。
- **讀 issue**：`gh issue view <編號> --json number,title,body,labels,comments`。
- **列 issue**：`gh issue list --state open --json number,title,body,labels,comments --jq '[.[] | {number, title, body, labels: [.labels[].name], comments: [.comments[].body]}]'`，視需要加 `--label`、`--state`。上游裡和 <專案> 有關的：`gh issue list -R curtislo226/GodotToolBox --search "<專案>"`。
- **設成某個 issue 的 sub-issue**：`gh` 2.94 以上用 `gh issue create --parent <parent> ...` 或 `gh issue edit <parent> --add-sub-issue <child>`。舊版用 `gh api --method POST repos/<owner>/<repo>/issues/<parent>/sub_issues -F sub_issue_id=<child-db-id>`（database id，取法見下面 **Blocking**）。不能用 sub-issue 時，在 child 內文最上面寫 `Part of #<parent>`。
- **Blocking**：同一個 repo 內用 GitHub **原生 issue dependencies**。`gh` 2.94 以上用 `gh issue create --blocked-by <n>,<n> ...` 或 `gh issue edit <child> --add-blocked-by <blocker>`。舊版用 `gh api --method POST repos/<owner>/<repo>/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`，其中 `<blocker-db-id>` 是 blocker 的數字 **database id**（`gh api repos/<owner>/<repo>/issues/<n> --jq .id`，**不是** `#編號` 也不是 `node_id`）。跨 repo 或不能用 dependencies 時，在 child 內文最上面寫一行 `Blocked by: #<n>, curtislo226/GodotToolBox#<n>`。所有 blocker 都關閉後，ticket 才算解鎖。
- **數還開著的 blocker**：`gh api repos/<owner>/<repo>/issues/<n> --jq .issue_dependencies_summary.blocked_by`（只算開著的原生 dependencies；`Blocked by` 那行要自己逐一查）。
- **留言**：`gh issue comment <編號> --body "..."`
- **加／移除 label**：`gh issue edit <編號> --add-label "..."` / `--remove-label "..."`
- **關閉**：先 `gh issue comment <編號> --body "..."` 寫說明，再 `gh issue close <編號>`。對已經關閉的 issue 用 `gh issue close --comment` 會把留言丟掉、卻照樣回傳 0。

## PR 當作需求來源

**PR 當作需求來源：否。**（如果要把外部 PR 當成功能需求走 triage，改成「是」；`/triage` 會讀這個設定。）

設成「是」時，PR 走和 issue 一樣的 label 與狀態，用對應的 `gh pr` 指令：

- **讀 PR**：`gh pr view <編號>`，再 `gh pr view <編號> --comments`（不在終端機時 `--comments` 只印留言、不印內文），diff 用 `gh pr diff <編號>`。
- **列出待 triage 的外部 PR**：`gh api --paginate 'repos/{owner}/{repo}/pulls?state=open' --jq '.[] | select(.author_association | IN("OWNER","MEMBER","COLLABORATOR") | not) | {number, title, author: .user.login, author_association, labels: [.labels[].name]}'`。
- **留言／label／關閉**：`gh pr comment`、`gh pr edit --add-label`／`--remove-label`、`gh pr close`。

GitHub 的 issue 和 PR 共用同一組編號，單寫 `#42` 可能是任一種：先 `gh pr view 42`，找不到再 `gh issue view 42`。

## skill 說「發佈到 issue tracker」時

照上面的表決定 repo：<專案> 自己的事開在 <專案> 的 repo；要上游做的事開在 GodotToolBox（寫成通用需求）。

## skill 說「取得相關的 ticket」時

照上面 **讀 issue** 的指令讀；ticket 寫成 `curtislo226/GodotToolBox#<n>` 時加 `-R curtislo226/GodotToolBox`。

## Wayfinding 操作

給 `/wayfinder` 用。**map** 是一個 issue，底下的 **child** issue 就是 ticket。map 開在 <專案> 的 repo；要上游做的 child 開在 GodotToolBox，map 的 task list 用完整的 `curtislo226/GodotToolBox#<n>` 連過去。

- **Map**：一個標上 `wayfinder:map` 的 issue，內文有 Notes／Decisions-so-far／Fog。`gh issue create --label wayfinder:map`。
- **Child ticket**：用 GitHub sub-issue 連到 map（見 **設成某個 issue 的 sub-issue**）。沒開 sub-issue 時，把 child 加進 map 內文的 task list，並在 child 內文最上面寫 `Part of #<map>`。label：`wayfinder:<類型>`（`research`／`prototype`／`grilling`／`task`）。認領後指派給負責的開發者。
- **Blocking**：見「操作」裡的 **Blocking**。
- **Frontier 查詢**：列出 map 底下還開著的 child（`gh issue list --state open`，範圍限定在 map 的 sub-issue／task list），去掉還有開著的 blocker（見 **數還開著的 blocker**，或 `Blocked by` 那行有還開著的 issue）或已有指派人的；照 map 的順序，排第一個的優先。
- **認領**：`gh issue edit <n> --add-assignee @me`，這是那個 session 的第一個寫入動作。
- **解決**：`gh issue comment <n> --body "<答案>"`，接著 `gh issue close <n>`，再把一段 context 指標（要點＋連結）附到 map 的 Decisions-so-far。
