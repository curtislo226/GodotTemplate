# Godot 4.8 Template

Opinionated starter for new Godot 4 projects. Pairs with the `/godot-bootstrap`
Claude Code skill, which fills in autoloads + `CLAUDE.md` based on the
project's scope.

## Usage

```bash
gh repo create my-game --template Curtis/godot-template --clone
cd my-game
# (Optional, recommended) In Claude Code:
#   /godot-bootstrap
# — scaffolds autoload .gd files and tailors CLAUDE.md to the project.

# Open in Godot (don't use "New Project" — project.godot already exists):
godot project.godot
# or: Godot launcher → Import → select my-game/project.godot
```

## What's pre-installed

| Artifact | Purpose |
|----------|---------|
| `addons/gut/` | [GUT](https://github.com/bitwes/Gut) 9.7.1 — Godot Unit Testing framework, ready to use |
| `addons/build_kit/` | From [GodotToolBox](https://github.com/curtislo226/GodotToolBox) (build_kit 0.5.0): Windows + Web builds, mobile targets (Android; iOS on the Mac), git-tag versions, CI, itch.io upload (see `addons/build_kit/README.md`) |
| `build.cfg` | build_kit settings — **set `name` to your game's file name**. `targets` = web, windows; the android／ios sections are pre-filled (see「加手機目標」below) |
| `build.ps1` | Local build: tests → Web + Windows → `build/<version>/` (same code as CI) |
| `build.sh` | Same build on macOS (the iOS build machine); tracked as executable (`100755`) |
| `export_presets.cfg` | Web (no threads, no GDExtension) + Windows (embedded pck) presets — tracked in git |
| `.gutconfig.json` | Default GUT config; tests discovered under `res://tests/` |
| `.github/workflows/build_kit.yml` | CI: tests + Web export on every push; desktop platforms kept 1 day on main; `v*` tag → GitHub Release (+ itch.io if configured); Android only when run manually with「Build Android」or on a tag |
| `.gitignore` | Godot + .NET + OS noise excluded |
| `project.godot` | Godot 4.8, GL Compatibility renderer (needed for Web), GUT plugin enabled, no `main_scene` set |
| `icon.svg` | Default Godot icon — replace with your game's icon |
| Empty folder skeleton | `domain/`, `presentation/`, `input/`, `scripts/`, `tests/domain/`, `assets/audio/{ui/}`, `assets/images/`, `assets/fonts/`, `localization/` |

## What this template DOESN'T include

These are project-specific decisions and live in the `/godot-bootstrap` skill:

- Autoload `.gd` files (AudioManager / SceneLoader / SettingsManager)
- Domain logic patterns (bounded contexts, event streams)
- Localization CSV (only if multi-language)
- Specific game addons (card-framework, dialogue plugins, etc.)
- Full `CLAUDE.md` — only a stub is shipped

## After cloning

1. **Open in Godot** to trigger the initial import scan:
   ```bash
   godot project.godot
   ```
   Or use the launcher → Import → select `project.godot`.

2. **Run `/godot-bootstrap`** in Claude Code (in the project root) to scaffold
   autoloads and write a project-specific `CLAUDE.md`.

3. **Replace `icon.svg`** with your game's icon.

4. **Set `config/name`** in Project Settings (or edit `project.godot` directly), the `name` in `build.cfg`,
   and `application/product_name` in the Windows export preset.

5. **Start building.** Verify GUT works at any time:
   ```bash
   godot -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json -gexit
   ```
   Exit code 0 = all tests passed. Build everything locally with `./build.ps1`
   (`-Check` only validates the settings). Show the version in game with `BuildInfo.label()`.

## 加手機目標（Android／iOS）

樣板預設只建 Web 與 Windows：手機目標需要專案自己的 Android preset 與 App 識別碼，樣板沒辦法先填好，`targets` 先加 `android` 會讓 `./build.ps1` 失敗。`build.cfg` 的 `[presets] android／ios`、`[android] sdk_packages`、`[device_test]`、`[itch] android／ios` 都已經寫好，只差下面幾步。

完整步驟（工具鏈、keystore、模擬器、實機驗收）照 GodotToolBox 的 [`sop/mobile_export/`](https://github.com/curtislo226/GodotToolBox/tree/main/sop/mobile_export)；Claude Code 裡可以用 `/mobile-export`。要做的事：

1. **工具鏈**（每台電腦一次）：Android Studio、SDK 套件（`build.cfg` 的 `[android] sdk_packages`）、JDK 17 以上、debug keystore、模擬器——SOP §1。
2. **App 識別碼**：`com.<github帳號>.<專案名小寫>`，Android 與 iOS 相同（例：`com.curtislo226.kingsball`）。
3. **方向**：專案設定 `display/window/handheld/orientation`，由遊戲決定並鎖住（4 = sensor landscape、5 = sensor portrait）——SOP §2。
4. **ETC2/ASTC**：專案設定 `rendering/textures/vram_compression/import_etc2_astc=true`，然後 `--headless --path . --import` 重新匯入，有變動的 `.import` 要 commit。
5. **Android preset**：編輯器「專案 → 匯出 → 新增 → Android」，名稱 `Android`；`package/unique_name` = App 識別碼、`package/name` = 遊戲名、`gradle_build/use_gradle_build=false`、architectures `arm64-v8a`＋`x86_64`、`screen/immersive_mode=true`、App 圖示——SOP §2 第 5 點。
6. **`build.cfg` 的 `targets`** 改成 `PackedStringArray("web", "windows", "android", "ios")`（ios 在 Windows 上自動略過；iOS preset 由 Mac Agent 在 Mac 上加）。
7. 檢查與建置：`./build.ps1 -Target android -DebugBuild -Check`、`./build.ps1 -Target android -DebugBuild`。加了 android 之後，不加 `-DebugBuild` 的 `./build.ps1`／`-Check` 會因為沒有 release keystore 而失敗；桌面版用 `-Target web`／`-Target windows`。

## Updating build_kit

build_kit 出新版時：照 GodotToolBox 的 `sop/mobile_export/README.md` §4.1 與 `addons/build_kit/README.md`「遷移」——整個 `addons/build_kit/` 換掉，`build.ps1`、`build.sh`（之後 `git update-index --chmod=+x build.sh`）、`.github/workflows/build_kit.yml`、`.github/actions/setup-godot/action.yml` 從 `addons/build_kit/templates/` 覆蓋，`build.cfg` 照遷移段落補新段落（不要用 `install.gd -- --force`，它會蓋掉 `build.cfg`）。然後跑一次 `./build.ps1`。

## Updating bundled GUT

GUT ships pre-installed. To update it later:

- Replace `addons/gut/` with a fresh download from the GUT AssetLib entry
  (or `git clone https://github.com/bitwes/Gut.git`).
- Test passes still run after the swap? Good. Otherwise check the migration
  notes in GUT's CHANGELOG.

## License

This template scaffold is freely reusable. GUT is bundled under its own MIT
license (see `addons/gut/LICENSE.md`).
