## 找出並補齊 .tscn／.tres 缺的 uid：只改文字，不載入也不重存資源（見 ADR-0010）。new() 掃描並算好所有要改的地方，write() 才寫。
## 也找出沒有 unique_id 的節點（不是 Godot 4.6 以後存的場景，見 GodotToolBox 的 docs/adr/0011）：只列出，不補。
## 只有正在跑的專案算得出 uid：標頭的 uid 由專案名稱與路徑決定、會避開已登記的 uid（和編輯器存檔給的相同）。
class_name BuildUids
extends RefCounted

const FIX_COMMAND: String = "godot --headless --path . -s res://addons/build_kit/tools/uids.gd"
const IMPORT_COMMAND: String = "godot --headless --path . --import"
const CONVERT_HINT: String = "新場景照 .claude/rules/scene-files.md 由 Godot 存；舊場景在編輯器逐一打開存檔（Upgrade Project Files 會重寫整個專案）"
const DEFAULT_SKIP: PackedStringArray = ["addons"]
const _SECTION: String = "uids"
const _KEY: String = "skip"
const _TEXT_EXTENSIONS: PackedStringArray = ["tscn", "tres"]
const _UID_ATTRIBUTE: String = " uid=\""
const _EXT_RESOURCE: String = "[ext_resource "
const _RESOURCE_HEADER: String = "[gd_"
const _SCENE_HEADER: String = "[gd_scene"
const _NODE: String = "[node "
const _NODE_ID_ATTRIBUTE: String = " unique_id="

## 缺 uid 的地方：標頭是「res://a.tscn」，引用是「res://a.tscn -> res://b.gd」；write() 之後移到 fixed
var missing: PackedStringArray = PackedStringArray()
## write() 補上的地方（格式同 missing）
var fixed: PackedStringArray = PackedStringArray()
## 斷掉的引用：「res://a.tscn -> res://gone.tscn」
var broken: PackedStringArray = PackedStringArray()
## 查不到 uid 的引用（專案還沒匯入）：「res://a.tscn -> res://b.png」
var not_imported: PackedStringArray = PackedStringArray()
## 沒有 unique_id 的節點：「res://a.tscn：Root/Child」（write() 不補）
var missing_node_ids: PackedStringArray = PackedStringArray()

var _skip: PackedStringArray = PackedStringArray()
var _planned: Dictionary[String, String] = {}
var _edits: Dictionary[String, PackedStringArray] = {}


## 掃 root 底下的 .tscn／.tres（跳過 skip 的資料夾、以 . 開頭的資料夾、有 .gdignore 的資料夾），算好要補的 uid；不寫檔。
# Godot 不認得還沒匯入的專案的 class_name（連這支自己也是），所以不做 static 工廠，見 ADR-0010
func _init(skip: PackedStringArray = DEFAULT_SKIP, root: String = "res://") -> void:
	for dir: String in skip:
		var cleaned: String = dir.strip_edges().trim_prefix("res://").trim_prefix("/").trim_suffix("/")
		if not cleaned.is_empty():
			_skip.append(root.path_join(cleaned))
	var files: PackedStringArray = _text_resources(root)
	for path: String in files:
		_plan_header(path)
	for path: String in files:
		_plan_ext_resources(path)
		_find_missing_node_ids(path)


## 寫回 new() 算好的修改（missing 移到 fixed）；有查不到 uid 的引用時一個檔案都不寫，回傳 ERR_UNCONFIGURED。
func write() -> Error:
	if not not_imported.is_empty():
		return ERR_UNCONFIGURED
	for path: String in _edits:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return FileAccess.get_open_error()
		file.store_string("\n".join(_edits[path]))
		file.close()
	fixed.append_array(missing)
	missing.clear()
	return OK


## 每個問題一行（空 = 沒有缺、沒有斷掉的引用、沒有查不到 uid 的、節點都有 unique_id）；缺 uid 時給補齊的指令，缺 unique_id 時給轉換的方法。
func problems() -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for line: String in not_imported:
		found.append("查不到 uid（專案還沒匯入？先跑 %s）：%s" % [IMPORT_COMMAND, line])
	for line: String in missing:
		found.append("缺 uid：" + line)
	for line: String in broken:
		found.append("斷掉的引用：%s（檔案不存在，那行不動）" % line)
	if not missing.is_empty():
		found.append("補齊缺的 uid：%s（只改那幾行文字）" % FIX_COMMAND)
	for line: String in missing_node_ids:
		found.append("缺 unique_id（不是 Godot 存的）：" + line)
	if not missing_node_ids.is_empty():
		found.append("轉成 Godot 存的格式：" + CONVERT_HINT)
	return found


## build.cfg 的 [uids] skip（沒寫 = 跳過 addons）；格式錯時也回傳預設值，錯誤看 skip_problem()。
static func skip_from(file: ConfigFile) -> PackedStringArray:
	if not skip_problem(file).is_empty():
		return DEFAULT_SKIP
	return PackedStringArray(file.get_value(_SECTION, _KEY, DEFAULT_SKIP))


## build.cfg 的 [uids] skip 格式錯的說明（空 = 沒問題）。
static func skip_problem(file: ConfigFile) -> String:
	var value: Variant = file.get_value(_SECTION, _KEY, DEFAULT_SKIP)
	if value is PackedStringArray or (value is Array and (value as Array).all(func(item: Variant) -> bool: return item is String)):
		return ""
	return "[uids] skip 要是資料夾清單，例：PackedStringArray(\"addons\")（現在是 %s）" % var_to_str(value)


func _text_resources(folder: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if _skip.has(folder.trim_suffix("/")) or FileAccess.file_exists(folder.path_join(".gdignore")):
		return found
	for file: String in DirAccess.get_files_at(folder):
		if _TEXT_EXTENSIONS.has(file.get_extension()) and _lines_of(folder.path_join(file))[0].begins_with(_RESOURCE_HEADER):
			found.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		if not sub.begins_with("."):
			found.append_array(_text_resources(folder.path_join(sub)))
	return found


func _plan_header(path: String) -> void:
	var lines: PackedStringArray = _lines_of(path)
	if lines[0].contains(_UID_ATTRIBUTE):
		_planned[path] = _quoted_after(lines[0], _UID_ATTRIBUTE.strip_edges())
		return
	var uid: String = ResourceUID.id_to_text(ResourceUID.create_id_for_path(path))
	_planned[path] = uid
	missing.append(path)
	var line_end: String = _line_end(lines[0])
	lines[0] = lines[0].trim_suffix(line_end).trim_suffix("]") + _UID_ATTRIBUTE + uid + "\"]" + line_end
	_edits[path] = lines


func _plan_ext_resources(path: String) -> void:
	var lines: PackedStringArray = _edits.get(path, _lines_of(path))
	var changed: bool = false
	for index: int in lines.size():
		var line: String = lines[index]
		if not line.begins_with(_EXT_RESOURCE) or line.contains(_UID_ATTRIBUTE):
			continue
		var target: String = _quoted_after(line, "path=\"")
		var reference: String = "%s -> %s" % [path, target]
		if not FileAccess.file_exists(target):
			broken.append(reference)
			continue
		var uid: String = _uid_of(target)
		if uid.is_empty():
			not_imported.append(reference)
			continue
		missing.append(reference)
		lines[index] = _in_editor_order(line, uid)
		changed = true
	if changed:
		_edits[path] = lines


func _find_missing_node_ids(path: String) -> void:
	var lines: PackedStringArray = _lines_of(path)
	if not lines[0].begins_with(_SCENE_HEADER):
		return
	var root_name: String = ""
	for line: String in lines:
		if not line.begins_with(_NODE):
			continue
		var node_name: String = _quoted_after(line, "name=\"")
		var parent: String = _quoted_after(line, "parent=\"")
		var node_path: String = node_name
		if not line.contains(" parent=\""):
			root_name = node_name
		elif parent == ".":
			node_path = root_name.path_join(node_name)
		else:
			node_path = root_name.path_join(parent).path_join(node_name)
		if not line.contains(_NODE_ID_ATTRIBUTE):
			missing_node_ids.append("%s：%s" % [path, node_path])


func _in_editor_order(ext_resource_line: String, uid: String) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var type: String = _quoted_after(ext_resource_line, "type=\"")
	if not type.is_empty():
		parts.append("type=\"%s\"" % type)
	parts.append("uid=\"%s\"" % uid)
	parts.append("path=\"%s\"" % _quoted_after(ext_resource_line, "path=\""))
	parts.append("id=\"%s\"" % _quoted_after(ext_resource_line, " id=\""))
	return _EXT_RESOURCE + " ".join(parts) + "]" + _line_end(ext_resource_line)


func _uid_of(target: String) -> String:
	if _planned.has(target):
		return _planned[target]
	if FileAccess.file_exists(target + ".uid"):
		return FileAccess.get_file_as_string(target + ".uid").strip_edges()
	var id: int = ResourceLoader.get_resource_uid(target)
	return ResourceUID.id_to_text(id) if id != ResourceUID.INVALID_ID else ""


static func _line_end(line: String) -> String:
	return "\r" if line.ends_with("\r") else ""


static func _quoted_after(line: String, opening: String) -> String:
	var start: int = line.find(opening)
	if start == -1:
		return ""
	start += opening.length()
	return line.substr(start, line.find("\"", start) - start)


# Godot 讀檔時就拿掉開頭的 UTF-8 BOM，所以寫回的檔案沒有 BOM，見 ADR-0010
static func _lines_of(path: String) -> PackedStringArray:
	return FileAccess.get_file_as_string(path).split("\n")
