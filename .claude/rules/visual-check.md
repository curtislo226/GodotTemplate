---
paths:
  - "**/*.tscn"
  - "**/*.gdshader"
  - "**/*.tres"
  - "**/*.theme"
  - "scripts/presentation/**"
---

# 畫面驗收

改了這些檔案，回報完成前照 skill `visual-check` 做：用 capture_kit 的 `cap_shot` 截圖、自己打開看、照硬標準逐條寫結論。只截不看不算。
還沒裝 capture_kit：先問使用者，再從 GodotToolBox 用 `check_package_copies.gd -- --update=<專案資料夾名>:capture_kit` 複製。
