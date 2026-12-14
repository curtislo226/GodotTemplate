---
paths:
  - "**/*.tscn"
  - "**/*.tres"
---

# 場景檔（.tscn／.tres）由 Godot 存

不用寫檔、改檔工具產生或修改 `.tscn`／`.tres`（hook 會擋），新建和修改都一樣；讀檔照常。決策：GodotToolBox `docs/adr/0011`。

1. **編輯器要關著**：查有沒有這個專案的 Godot 編輯器（命令列有 `--path <專案>` 和 `-e` 或 `--editor`）。開著就停下來請使用者關掉，關了才往下做。
   - Windows：`Get-CimInstance Win32_Process -Filter "Name like 'Godot%'" | Select-Object CommandLine`
   - macOS：`ps -ax -o command | grep -i godot`
2. **新場景**：godot MCP 的 `create_scene`（根節點名稱固定是 `root`，要改名走第 3 步）、`add_node`（只用內建節點型別；`properties` 只給 bool、數字、字串、`"#rrggbb"` 顏色，`Vector2` 之類會被靜默忽略）、`load_sprite`。只在檔案還沒補 uid 之前用 MCP；沒裝 godot MCP 就用第 3 步建。
3. **其他全部**用一次性 headless 腳本：修改既有的 `.tscn`／`.tres`、建 `.tres`、Resource 型別的屬性、`sub_resource`、instanced 子場景、有腳本的節點、根節點改名。**不要**用 MCP 改既有檔案：它會丟掉用 autoload 的腳本、拿掉 uid、把子場景的屬性整批寫成覆寫。
   腳本放 Agent 的工作區（不進 repo），寫在 `_initialize()`（`_init()` 時 autoload 還沒登記），用 `BuildSceneFiles` 存：

   ```gdscript
   extends SceneTree

   const SceneFiles := preload("res://addons/build_kit/build_scene_files.gd")


   func _initialize() -> void:
   	var error: Error = SceneFiles.edit_scene("res://scenes/player.tscn", func(root: Node) -> void:
   		root.name = "Player"
   		var shape := CollisionShape2D.new()
   		shape.name = "Shape"
   		shape.shape = CircleShape2D.new()
   		root.add_child(shape)
   		shape.owner = root)
   	print("edit_scene: ", error_string(error))
   	quit(0 if error == OK else 1)
   ```

   跑：`godot --headless --path . -s <腳本的絕對路徑>`。新節點的 `owner` 要設成根節點才會存進去；新場景用 `SceneFiles.save_scene(root, path)`，`.tres` 用 `SceneFiles.save_resource(resource, path)`；加 instanced 子場景用 `instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)`。
4. **補 uid**：`godot --headless --path . -s res://addons/build_kit/tools/uids.gd`，最後一行 `BUILD-UIDS:` 要沒有缺 unique_id、沒有斷掉的引用。
5. 打開改過的檔案確認內容（只讀）。

**新的繼承場景**（New Inherited Scene）腳本建不出來（會存成一般場景），請使用者在編輯器建好、存檔；之後要改再用第 3 步。
做不到時（headless 存出來的場景不對、要靠編輯器才存得了）：不退回手寫，告訴使用者原因，請他在編輯器裡處理。
