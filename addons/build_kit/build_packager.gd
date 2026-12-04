## 打包與清理（都用作業系統的絕對路徑；build/ 有 .gdignore，不在 Godot 的檔案系統裡）。
class_name BuildPackager
extends RefCounted


## 把資料夾裡的所有檔案（含子資料夾）與額外檔案 {zip 裡的名稱: 絕對路徑} 壓成 zip。
static func zip_dir(dir: String, zip_path: String, extra: Dictionary = {}) -> Error:
	var packer := ZIPPacker.new()
	var error: Error = packer.open(zip_path)
	if error != OK:
		return error
	for relative: String in files_in(dir):
		error = _add(packer, relative, dir.path_join(relative))
		if error != OK:
			packer.close()
			return error
	for inside: String in extra:
		error = _add(packer, inside, String(extra[inside]))
		if error != OK:
			packer.close()
			return error
	return packer.close()


## 複製 source_zip 成 zip_path，再把額外檔案 {zip 裡的名稱: 絕對路徑} 補進去；原本的內容（含 unix 執行權限）不動。
## macOS 的 .app 要用它：ZIPPacker 重新壓縮寫不出執行權限，Mac 上會打不開。
static func append_to_copy(source_zip: String, zip_path: String, extra: Dictionary = {}) -> Error:
	var error: Error = DirAccess.copy_absolute(source_zip, zip_path)
	if error != OK or extra.is_empty():
		return error
	var packer := ZIPPacker.new()
	error = packer.open(zip_path, ZIPPacker.APPEND_ADDINZIP)
	if error != OK:
		return error
	for inside: String in extra:
		error = _add(packer, inside, String(extra[inside]))
		if error != OK:
			packer.close()
			return error
	return packer.close()


## 資料夾裡所有檔案的相對路徑（排序）。
static func files_in(dir: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for file: String in _list(dir, false):
		found.append(file)
	for sub: String in _list(dir, true):
		for inside: String in files_in(dir.path_join(sub)):
			found.append(sub.path_join(inside))
	found.sort()
	return found


## builds_dir 底下有 build_info.json 的資料夾：和 latest（剛建的資料夾名稱）同 commit、同 debug 的只留 latest，總共留最新的 keep 個；回傳刪掉的名稱，其他資料夾不碰。
static func prune(builds_dir: String, keep: int, latest: String = "") -> PackedStringArray:
	var dirs: Array[Dictionary] = []
	for sub: String in _list(builds_dir, true):
		var full: String = builds_dir.path_join(sub)
		if FileAccess.file_exists(full.path_join("build_info.json")):
			dirs.append({"name": sub, "time": _newest_time(full), "kind": _build_kind(full)})
	var removed: PackedStringArray = PackedStringArray()
	var latest_kind: String = _build_kind(builds_dir.path_join(latest)) if not latest.is_empty() else ""
	if not latest_kind.is_empty():
		for dir: Dictionary in dirs.filter(func(d: Dictionary) -> bool: return d["kind"] == latest_kind and d["name"] != latest):
			remove_tree(builds_dir.path_join(dir["name"]))
			removed.append(dir["name"])
			dirs.erase(dir)
	dirs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["time"]) > int(b["time"]))
	for index: int in range(keep, dirs.size()):
		var name: String = dirs[index]["name"]
		remove_tree(builds_dir.path_join(name))
		removed.append(name)
	return removed


## 同一份建置的識別：「commit:debug」；build_info.json 讀不到 commit 時空字串（不和別的建置比）。
static func _build_kind(build_dir: String) -> String:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(build_dir.path_join("build_info.json"))) != OK or not json.data is Dictionary:
		return ""
	var info: Dictionary = json.data
	var commit: String = String(info.get("commit", ""))
	return "" if commit.is_empty() else "%s:%s" % [commit, bool(info.get("debug", false))]


static func remove_tree(dir: String) -> void:
	for file: String in _list(dir, false):
		DirAccess.remove_absolute(dir.path_join(file))
	for sub: String in _list(dir, true):
		remove_tree(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


## 資料夾裡的檔案或子資料夾，包含點開頭的（DirAccess.get_files_at() 在 Linux 不含）。
static func _list(dir: String, directories: bool) -> PackedStringArray:
	var access: DirAccess = DirAccess.open(dir)
	if access == null:
		return PackedStringArray()
	access.include_hidden = true
	return access.get_directories() if directories else access.get_files()


static func _add(packer: ZIPPacker, inside: String, source: String) -> Error:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(source)
	if bytes.is_empty() and not FileAccess.file_exists(source):
		return ERR_FILE_NOT_FOUND
	var error: Error = packer.start_file(inside)
	if error != OK:
		return error
	error = packer.write_file(bytes)
	packer.close_file()
	return error


static func _newest_time(dir: String) -> int:
	var newest: int = FileAccess.get_modified_time(dir) if FileAccess.file_exists(dir) else 0
	for file: String in DirAccess.get_files_at(dir):
		newest = maxi(newest, FileAccess.get_modified_time(dir.path_join(file)))
	return newest
