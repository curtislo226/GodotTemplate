---
paths:
  - "**/*.gd"
---

# GDScript

## 命名

1. 繼承 Node（含 Control、Node2D…）的 class_name 一律 N 開頭，autoload 腳本也是（`NAudioManager`）。
2. autoload 註冊名稱不加 N（`AudioManager`），避免和 class_name 撞名。
3. Domain（`scripts/domain/`）類別不加 N，不可以引用 N 類別或 Node；依賴只有 Presentation → Domain（`tests/contracts/test_domain_boundary.gd` 擋）。
4. GodotToolBox 套件內的類別維持套件前綴（`Loc…`、`Spr…`），不加 N。

## 註解

`scripts/` 的 `.gd` 零註解（`tests/contracts/test_no_comments.gd` 擋）。原本想寫的改放到：

| 原本想寫的 | 改放到 |
|---|---|
| 契約 | 命名與型別 |
| 後果警告 | 函式名，或所在目錄的 CLAUDE.md |
| regex、格式字串 | 有名字的常數 |
| Godot 怪行為 | 所在目錄的 CLAUDE.md＋ADR |

- 測試因為註解失敗時，先做 code review：改名、拆函式，或寫進所在目錄的 CLAUDE.md、ADR，不要只刪註解。
- 例外清單 `tests/contracts/comment_exceptions.txt` **只有使用者能加**：一行一筆 `路徑 | 行內容的開頭 | 使用者要求的原因`。
