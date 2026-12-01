## 檢查與暫時修改 export_presets.cfg：apply() 先備份再寫入、restore() 寫回；被中斷留下的備份由 recover() 還原。
class_name BuildPresets
extends RefCounted

const FILE_NAME: String = "export_presets.cfg"
const BACKUP: String = "build/.export_presets.backup"
const _MACOS_CODESIGN_DISABLED: int = 0

var path: String
var _project: String
var _original: String = ""
var _file: ConfigFile = ConfigFile.new()
var _load_error: Error = OK


func _init(project_dir: String) -> void:
	_project = project_dir
	path = project_dir.path_join(FILE_NAME)
	_original = FileAccess.get_file_as_string(path)
	_load_error = _file.parse(_original) if not _original.is_empty() else ERR_FILE_NOT_FOUND


## 上次建置沒有還原（留下備份）時，還原 export_presets.cfg。回傳有沒有還原。
static func recover(project_dir: String) -> bool:
	var backup: String = project_dir.path_join(BACKUP)
	if not FileAccess.file_exists(backup):
		return false
	var file: FileAccess = FileAccess.open(project_dir.path_join(FILE_NAME), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(FileAccess.get_file_as_string(backup))
	file.close()
	DirAccess.remove_absolute(backup)
	return true


## preset 的平台（"Web"、"Windows Desktop"）；沒有這個 preset 時是 ""。
func platform_of(preset: String) -> String:
	var section: String = _section_of(preset)
	return String(_file.get_value(section, "platform", "")) if not section.is_empty() else ""


## 問題（空 = 這些 preset 都可以建）：preset 存在、平台對、各平台必要的選項（macOS：universal、有簽章、Bundle ID）、手機目標開了 ETC2/ASTC。
func problems(wanted: Dictionary) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if _load_error != OK:
		found.append("找不到或讀不懂 %s（在編輯器的「專案 → 匯出」新增 preset 後會產生；它要進 git）" % FILE_NAME)
		return found
	var expected: Dictionary[String, String] = BuildConfig.PLATFORMS
	for target: String in wanted:
		var preset: String = wanted[target]
		var platform: String = platform_of(preset)
		if platform.is_empty():
			found.append("export_presets.cfg 沒有名為「%s」的 preset（%s 用）" % [preset, target])
		elif platform != expected.get(target, platform):
			found.append("preset「%s」的平台是 %s，%s 應該是 %s" % [preset, platform, target, expected[target]])
		elif target == "web":
			if bool(_option(preset, "variant/thread_support")):
				found.append("Web preset「%s」開了執行緒（thread_support）：itch.io 需要另外設 SharedArrayBuffer，標準是關閉" % preset)
			if bool(_option(preset, "variant/extensions_support")):
				found.append("Web preset「%s」開了 GDExtension 支援：標準是 Web 版不含 GDExtension" % preset)
		elif target == "macos":
			if str(_option(preset, "binary_format/architecture")) != "universal":
				found.append("macOS preset「%s」的 binary_format/architecture 要是 universal（Intel 與 Apple Silicon 都能玩）" % preset)
			var codesign: Variant = _option(preset, "codesign/codesign")
			if codesign == null or int(codesign) == _MACOS_CODESIGN_DISABLED:
				found.append("macOS preset「%s」沒開簽章（codesign/codesign）：Apple Silicon 一定要有簽章才能執行，至少選 Built-in（ad-hoc）" % preset)
			var mac_bundle: String = str(_option(preset, "application/bundle_identifier"))
			if _is_placeholder_id(mac_bundle):
				found.append("macOS preset「%s」的 Bundle ID（application/bundle_identifier）還是「%s」：照規則填 com.<github帳號>.<專案名小寫>（和 iOS、Android 相同）" % [preset, mac_bundle])
		elif target == "android":
			if bool(_option(preset, "gradle_build/use_gradle_build")):
				found.append("Android preset「%s」開了 Gradle build：build_kit 只支援預建模板（gradle_build/use_gradle_build=false）" % preset)
			var package: String = str(_option(preset, "package/unique_name"))
			if _is_placeholder_id(package):
				found.append("Android preset「%s」的 App 識別碼（package/unique_name）還是「%s」：照規則填 com.<github帳號>.<專案名小寫>" % [preset, package])
		elif target == "ios":
			if not bool(_option(preset, "application/export_project_only")):
				found.append("iOS preset「%s」要勾 application/export_project_only（build_kit 只匯出 Xcode 專案，簽章與安裝在 Mac 上用 xcodebuild）" % preset)
			if str(_option(preset, "application/app_store_team_id")).strip_edges() in ["", "<null>"]:
				found.append("iOS preset「%s」沒填 Team ID（application/app_store_team_id；免費的 Personal Team 也有，Xcode → Settings → Accounts）" % preset)
			var bundle: String = str(_option(preset, "application/bundle_identifier"))
			if _is_placeholder_id(bundle):
				found.append("iOS preset「%s」的 Bundle ID（application/bundle_identifier）還是「%s」：照規則填 com.<github帳號>.<專案名小寫>（和 Android 相同）" % [preset, bundle])
	for target: String in wanted:
		if BuildConfig.MOBILE_TARGETS.has(target) and not _etc2_enabled():
			found.append("專案沒開 ETC2/ASTC 貼圖匯入（手機目標必須開）：project.godot 的 [rendering] 加 textures/vram_compression/import_etc2_astc=true，再匯入一次")
			break
	return found


## 備份原檔，再寫入每個 preset 的排除清單與版本欄位。
func apply(wanted: Dictionary, exclude_filter: PackedStringArray, version: BuildVersion) -> Error:
	var backup_path: String = _project.path_join(BACKUP)
	DirAccess.make_dir_recursive_absolute(backup_path.get_base_dir())
	var backup: FileAccess = FileAccess.open(backup_path, FileAccess.WRITE)
	if backup == null:
		return FileAccess.get_open_error()
	backup.store_string(_original)
	backup.close()
	for target: String in wanted:
		var section: String = _section_of(wanted[target])
		if section.is_empty():
			continue
		_file.set_value(section, "exclude_filter", ",".join(exclude_filter))
		if platform_of(wanted[target]) == "Windows Desktop":
			_file.set_value(section + ".options", "application/file_version", version.windows_file_version())
			_file.set_value(section + ".options", "application/product_version", version.windows_file_version())
		elif platform_of(wanted[target]) == "Android":
			_file.set_value(section + ".options", "version/name", version.text())
			_file.set_value(section + ".options", "version/code", version.android_version_code())
		elif platform_of(wanted[target]) in ["iOS", "macOS"]:
			_file.set_value(section + ".options", "application/short_version", "%d.%d.%d" % [version.major, version.minor, version.patch])
			_file.set_value(section + ".options", "application/version", str(version.android_version_code()))
	return _file.save(path)


## 寫回原本的內容（位元組完全相同）並刪掉備份。
func restore() -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(_original)
	file.close()
	DirAccess.remove_absolute(_project.path_join(BACKUP))
	return OK


func _is_placeholder_id(id: String) -> bool:
	return id.contains("$genname") or id.begins_with("com.example") or id in ["", "<null>"]


func _etc2_enabled() -> bool:
	var project := ConfigFile.new()
	return project.load(_project.path_join("project.godot")) == OK \
		and bool(project.get_value("rendering", "textures/vram_compression/import_etc2_astc", false))


## preset 的選項（[preset.N.options] 的 key）；沒有時是 null。例：Android 的 package/unique_name。
func option(preset: String, key: String) -> Variant:
	return _option(preset, key)


func _option(preset: String, key: String) -> Variant:
	var section: String = _section_of(preset)
	return _file.get_value(section + ".options", key, null) if not section.is_empty() else null


func _section_of(preset: String) -> String:
	for section: String in _file.get_sections():
		if section.begins_with("preset.") and not section.ends_with(".options") and String(_file.get_value(section, "name", "")) == preset:
			return section
	return ""
