# Project Name (replace this)

A Godot 4 project, scaffolded from
[godot-template](https://github.com/Curtis/godot-template).

> **This CLAUDE.md is a stub.** Run `/godot-bootstrap` in Claude Code to
> generate conventions tailored to this project's scope (lifespan,
> localization needs, team size). After running the skill, replace this
> entire file with the generated one.

---

## Always-applicable rules (don't remove these)

### Git policy — explicit consent required

- **Never** run `git commit`, `git push`, `git reset`, `git rebase`,
  `git checkout` (in a way that discards work), `git branch -D`, `git tag`,
  or any other state-changing git operation without the user's explicit
  consent for **that specific action**.
- Read-only git inspection is fine without asking: `git status`, `git log`,
  `git diff`, `git show`, `git branch` (list), `git remote -v`.
- After file edits, **stop and tell the user what changed and that it is
  uncommitted** — let them decide when to commit. Do not stage or commit
  automatically.
- You may **propose** git actions ("want me to commit this?") — just don't
  execute until the user says yes.
- A "yes" to one git action does not authorize future ones. Ask each time.

### Don't touch `addons/`

Don't modify files under `addons/`. Extend via composition or subclassing.
Updates come from upstream (AssetLib / git clone replacements), not local
edits.

### Testing

GUT is pre-installed under `addons/gut/`. Run tests via:

```bash
godot -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json -gexit
```

Exit code 0 = all pass.

### Build & CI（build_kit）

`addons/build_kit/` comes from GodotToolBox (upstream; this project is downstream) — don't modify it. Problems → issue on `curtislo226/GodotToolBox`;
new versions are pulled by this project itself (read its `CHANGELOG.md`「下游要做的事」, then `--update`). Issues: see `docs/agents/issue-tracker.md`
(after creating a project from this template, replace its `<專案>`, `<owner>/<repo>`, `<專案資料夾>` placeholders).
Settings live in `build.cfg`; local `./build.ps1` and `.github/workflows/build_kit.yml` run the same code.
Versions come from git tags (`v0.1.0`). Details: `addons/build_kit/README.md`.
When the user wants to upload to itch.io, remind them to set the `BUTLER_API_KEY` secret themselves
(never handle the key) and give them the README's "上傳 itch.io" steps.

加手機目標（Android／iOS）：照根目錄 `README.md` 的「加手機目標」與 GodotToolBox 的 `sop/mobile_export/`（`/mobile-export` skill）。
`targets` 預設只有 web、windows——先做 Android preset（App 識別碼 `com.<github帳號>.<專案名小寫>`、ETC2/ASTC）再加 `android`、`ios`。
方向由遊戲決定（`display/window/handheld/orientation`：4 = sensor landscape、5 = sensor portrait；見 GodotToolBox `sop/mobile_export` §2）。
keystore 密碼、Apple ID 由使用者自己處理，Agent 不經手。

---

## What `/godot-bootstrap` will add to this file

When you run the bootstrap skill, it will replace this CLAUDE.md with a
fuller version covering:

- Platform targets (desktop / mobile / web)
- Scripting language preference (GDScript / GDScript + C#)
- Folder layout conventions (domain/presentation/input split, or simpler
  for short-lived projects)
- Audio + settings + localization conventions
- Naming + style conventions
- Communication language (繁體中文 / English / etc.)

Until then, treat this as a vanilla Godot 4 project with the rules above.
