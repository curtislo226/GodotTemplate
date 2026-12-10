# Godot 4.8 範本

新 Godot 專案的起點：只放每個專案都一樣的東西（資料夾結構、測試、建置）。其他功能由 `/godot-bootstrap` skill 依建置目標與專案類型，從 [GodotToolBox](https://github.com/curtislo226/GodotToolBox) 勾選套件加進來。

## 怎麼用

1. 在 GitHub 用這個 template 開新 repo：`gh repo create <遊戲名> --template curtislo226/GodotTemplate --private --clone`
2. clone 下來後，在專案根目錄開 Claude Code，跑 `/godot-bootstrap`：它會加套件、問要不要裝 Godot MCP（預設 Coding-Solo 的 `godot-mcp`，只裝在這個專案）、產生正式版 `CLAUDE.md`。
3. 用 Godot 開 `project.godot`（不要用「新增專案」）。

## 預裝

- `addons/gut/`：GUT 測試框架，測試放 `tests/`（`.gutconfig.json`）。
- `addons/build_kit/`：GodotToolBox 的建置套件，`build.cfg` 一份設定，本機 `./build.ps1` 與 GitHub Actions 跑同一段程式；預設建 Web、Windows。細節見 `addons/build_kit/README.md`。
- 套件版本看 `packages.cfg`。

## 結構

- `scripts/domain/`：純邏輯（Domain）
- `scripts/presentation/`：Godot 節點腳本（Presentation，類別 N 開頭）
- `scenes/`：場景，與 `scripts/presentation/` 對應
- `assets/audio/`、`assets/images/`、`assets/fonts/`：素材
- `tests/`：GUT 測試

名詞見 `CONTEXT.md`，命名規則見 `.claude/rules/gdscript.md`。

## 手機目標

Android／iOS 照 GodotToolBox 的 [`sop/mobile_export`](https://github.com/curtislo226/GodotToolBox/tree/main/sop/mobile_export)（Claude Code 裡用 `/mobile-export`）。

## 更新套件

在 GodotToolBox 跑 `check_package_copies.gd --update=<專案>:<套件>`（見 GodotToolBox 的 `tools/README.md`），再在這裡跑一次 `./build.ps1`。
