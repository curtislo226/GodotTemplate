---
paths:
  - "build.cfg"
  - "export_presets.cfg"
---

# 建置目標

- `build.cfg` 的 `targets` 只放已經有 preset 的平台；preset 沒做好就加進去會讓 `./build.ps1` 失敗。
- android／ios：先照 GodotToolBox 的 `sop/mobile_export`（skill `/mobile-export`）做 preset；macos：照 `addons/build_kit/README.md`「macOS（桌面平台）」。
- 這台沒有某個平台的匯出模板時，`./build.ps1` 會自己略過它；只建一個平台用 `./build.ps1 -Target <平台>`。
