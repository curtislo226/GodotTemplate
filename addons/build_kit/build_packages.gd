## 專案根目錄的套件清單 packages.cfg：每個 GodotToolBox 套件的版本、來源 commit、部分複本的檔案、內容雜湊（格式與雜湊見 GodotToolBox 的 docs/adr/0005）。
class_name BuildPackages
extends RefCounted

const FILE_NAME: String = "packages.cfg"
const HEADER: String = "; GodotToolBox 的套件清單：addons/ 底下的套件要在 GodotToolBox 改，用它的 tools/check_package_copies.gd --update 更新。\n; build_kit 的 -Check、-TestsOnly 驗證每個套件的內容雜湊（sha256）。\n"
const IGNORED_EXTENSIONS: Array[String] = ["uid", "import"]
const CR: int = 13
const LF: int = 10


## packages.cfg 的一段：一個套件。
class Entry:
	var name: String = ""
	## 套件 CHANGELOG.md 最新已發布的版本；沒有版本號 = ""
	var version: String = ""
	## 從 GodotToolBox 的哪個 commit 複製；不知道 = ""
	var commit: String = ""
	## 部分複本的檔案（相對套件資料夾）；空 = 整包
	var files: PackedStringArray = PackedStringArray()
	var sha256: String = ""

	func _init(package: String = "") -> void:
		name = package

	func is_partial() -> bool:
		return not files.is_empty()


var project_dir: String
## 套件名稱 → Entry（照名稱排序）
var entries: Dictionary[String, Entry] = {}
## packages.cfg 讀不懂時的說明；沒有這個檔或讀得懂 = ""
var read_error: String = ""


## 讀 project_dir/packages.cfg；沒有這個檔時 entries 是空的、exists() 回傳 false。
func _init(project: String) -> void:
	project_dir = project
	if not exists():
		return
	var file := ConfigFile.new()
	var error: Error = file.load(path())
	if error != OK:
		read_error = "%s 讀不懂（%s）" % [FILE_NAME, error_string(error)]
		return
	for section: String in file.get_sections():
		var entry := Entry.new(section)
		entry.version = str(file.get_value(section, "version", ""))
		entry.commit = str(file.get_value(section, "commit", ""))
		entry.files = PackedStringArray(file.get_value(section, "files", PackedStringArray()))
		entry.sha256 = str(file.get_value(section, "sha256", ""))
		entries[section] = entry
	entries.sort()


func path() -> String:
	return project_dir.path_join(FILE_NAME)


func exists() -> bool:
	return FileAccess.file_exists(path())


func package_dir(package: String) -> String:
	return project_dir.path_join("addons").path_join(package)


## 每個套件的內容和 sha256 不同、資料夾或清單裡的檔案不存在時的說明；沒有 packages.cfg 回傳空陣列。
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if not read_error.is_empty():
		out.append(read_error)
		return out
	for entry: Entry in entries.values():
		var dir: String = package_dir(entry.name)
		if not DirAccess.dir_exists_absolute(dir):
			out.append("套件 %s：%s 有列、addons/%s 不存在" % [entry.name, FILE_NAME, entry.name])
			continue
		var absent: PackedStringArray = PackedStringArray(Array(entry.files).filter(
			func(rel: String) -> bool: return not FileAccess.file_exists(dir.path_join(rel))))
		if not absent.is_empty():
			out.append("套件 %s：%s 列的檔案不存在：%s" % [entry.name, FILE_NAME, ", ".join(absent)])
		elif entry.sha256.is_empty():
			out.append("套件 %s：%s 沒有 sha256" % [entry.name, FILE_NAME])
		elif content_hash(dir, entry.files) != entry.sha256:
			out.append("套件 %s：addons/%s 和 %s 記錄的內容不同（在這個專案被改過）。套件要在 GodotToolBox 改，再用 GodotToolBox 的 tools/check_package_copies.gd --update 更新；git diff addons/%s 看改了什麼" % [entry.name, entry.name, FILE_NAME, entry.name])
	return out


func to_text() -> String:
	var file := ConfigFile.new()
	for entry: Entry in entries.values():
		file.set_value(entry.name, "version", entry.version)
		file.set_value(entry.name, "commit", entry.commit)
		if entry.is_partial():
			var files: PackedStringArray = entry.files.duplicate()
			files.sort()
			file.set_value(entry.name, "files", files)
		file.set_value(entry.name, "sha256", entry.sha256)
	return HEADER + "\n" + file.encode_to_text()


func save() -> Error:
	entries.sort()
	var file: FileAccess = FileAccess.open(path(), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_text())
	file.close()
	return OK


## 套件內容的 SHA-256（十六進位）：每個檔案「相對路徑\n檔案內容（CRLF 換成 LF）的 SHA-256\n」依路徑排序串起來再算一次；files 空 = list_files(package_dir)。
static func content_hash(package_dir: String, files: PackedStringArray = PackedStringArray()) -> String:
	var listed: PackedStringArray = files.duplicate() if not files.is_empty() else list_files(package_dir)
	listed.sort()
	var summary: String = ""
	for rel: String in listed:
		summary += "%s\n%s\n" % [rel, _sha256(normalized_bytes(package_dir.path_join(rel)))]
	return _sha256(summary.to_utf8_buffer())


## 套件裡算雜湊、比對的檔案（相對路徑，排序過）：.uid、.import 的本體檔在就略過；skipped_root_dirs 是根目錄要整個略過的資料夾。
static func list_files(package_dir: String, skipped_root_dirs: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var out := PackedStringArray()
	_walk(package_dir, "", skipped_root_dirs, out)
	out.sort()
	return out


## 檔案內容，CRLF 換成 LF（只拿掉後面接著 LF 的 CR）；檔案不存在回傳空陣列。
static func normalized_bytes(path: String) -> PackedByteArray:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var out := PackedByteArray()
	var start: int = 0
	var at: int = bytes.find(CR)
	while at != -1:
		if at + 1 < bytes.size() and bytes[at + 1] == LF:
			out.append_array(bytes.slice(start, at))
			start = at + 1
		at = bytes.find(CR, at + 1)
	out.append_array(bytes.slice(start))
	return out


static func _walk(root: String, rel: String, skipped_root_dirs: PackedStringArray, out: PackedStringArray) -> void:
	var access: DirAccess = DirAccess.open(root.path_join(rel))
	if access == null:
		return
	access.include_hidden = true
	var files: PackedStringArray = access.get_files()
	for file: String in files:
		if file.get_extension() in IGNORED_EXTENSIONS and files.has(file.get_basename()):
			continue
		out.append(rel.path_join(file) if not rel.is_empty() else file)
	for sub: String in access.get_directories():
		if rel.is_empty() and sub in skipped_root_dirs:
			continue
		_walk(root, rel.path_join(sub) if not rel.is_empty() else sub, skipped_root_dirs, out)


static func _sha256(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		context.update(bytes)
	return context.finish().hex_encode()
