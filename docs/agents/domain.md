# 名詞與決策放哪裡

給 Agent 的 skill（`/domain-modeling`、`/grill-with-docs`…）用：讀名詞、記決策時照這裡。單一 context。

## 名詞表是 `CONTEXT.md`

- 每列是 `名詞（English）｜意思｜別說`。括號裡的英文是正式英文名（程式識別字、issue 標題用它）；「別說」是不要用的說法，中英文都可以。
- skill 說讀或更新 `GLOSSARY.md` 時，用 `CONTEXT.md`。只寫名詞的意思，不寫類別名稱、檔案路徑、可調的數值。
- 命名、issue、測試名稱用表裡的詞；需要的概念不在表裡，先加一列再命名。

## 決策：ADR 與目錄的 CLAUDE.md

- **`docs/adr/`**：同時符合三點的決策才寫（難反悔、沒上下文會訝異、有真的取捨），寫為什麼這樣、放棄了什麼。繁體中文，檔名 `0001-slug.md`，用到才建。
- **目錄的 `CLAUDE.md`**（例 `scripts/domain/CLAUDE.md`）：寫那個目錄現在要守的規則，每條一行原因，有 ADR 就附連結。理由只寫在 ADR，不在 CLAUDE.md 重複。用到才建。
- 沒有取捨的規則（例：「enum 不要和 Godot 的全域名稱同名」）只留在 CLAUDE.md，不寫 ADR。
- `.gd` 不寫註解（`.claude/rules/gdscript.md`「註解」），原本想寫在程式裡的約束放進所在目錄的 CLAUDE.md。

目錄的 CLAUDE.md 在讀那個目錄的檔案時會自動載入；動手前也讀相關的 ADR，做法和 ADR 衝突時明講，不要默默推翻。
