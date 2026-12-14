## 由 Godot 序列化 .tscn／.tres，給 Agent 的一次性 headless 腳本用（GodotToolBox 的 docs/adr/0011）：打開場景來改、存場景、存 Resource。
## 存檔時保留檔案原本的標頭 uid；新檔沒有 uid，存完跑 tools/uids.gd。編輯器開著時不要用（編輯器會換掉 uid）。
## 呼叫的腳本要寫在 SceneTree 的 _initialize()：_init() 時 autoload 還沒登記，用到它的腳本會編譯失敗、存出沒有 script 的場景。
class_name BuildSceneFiles
extends RefCounted

const _UID_ATTRIBUTE: String = "uid=\""


## 從檔案重新載入 path（不用快取）、以編輯狀態實例化（instanced 子場景只存覆寫），交給 edit(root: Node) 改完存回 path；載入失敗回傳 ERR_CANT_OPEN。
static func edit_scene(path: String, edit: Callable) -> Error:
	var scene: PackedScene = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	if scene == null:
		return ERR_CANT_OPEN
	var root: Node = scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	edit.call(root)
	var error: Error = save_scene(root, path)
	root.free()
	return error


## 把 root 和 owner 是 root 的節點存成 path（root 的名字就是根節點的名字）；不釋放 root。
static func save_scene(root: Node, path: String) -> Error:
	var packed := PackedScene.new()
	var error: Error = packed.pack(root)
	if error != OK:
		return error
	return save_resource(packed, path)


## 存 resource 到 path（要是 res://）；path 原本的標頭有 uid 就照舊寫回。
# 命令列的 ResourceSaver.save 會拿掉既有的標頭 uid，set_uid 只對 res:// 有效，見 GodotToolBox 的 docs/adr/0011
static func save_resource(resource: Resource, path: String) -> Error:
	var uid: int = _header_uid(path)
	var error: Error = ResourceSaver.save(resource, path)
	if error != OK or uid == ResourceUID.INVALID_ID:
		return error
	return ResourceSaver.set_uid(path, uid)


static func _header_uid(path: String) -> int:
	if not FileAccess.file_exists(path):
		return ResourceUID.INVALID_ID
	var header: String = FileAccess.get_file_as_string(path).get_slice("\n", 0)
	var start: int = header.find(_UID_ATTRIBUTE)
	if not header.begins_with("[gd_") or start == -1:
		return ResourceUID.INVALID_ID
	start += _UID_ATTRIBUTE.length()
	return ResourceUID.text_to_id(header.substr(start, header.find("\"", start) - start))
