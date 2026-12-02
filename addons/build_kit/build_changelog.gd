## 套件的 CHANGELOG.md（Keep a Changelog 1.1.0 ＋ SemVer，見 GodotToolBox 的 docs/adr/0006）：最新已發布的版本、「下游要做的事」，以及 -Check 時和上游比版本。
class_name BuildChangelog
extends RefCounted

const FILE_NAME: String = "CHANGELOG.md"
const ACTIONS_HEADING: String = "下游要做的事"
## 下游專案旁邊的上游（相對專案根目錄）
const UPSTREAM: String = "../GodotToolBox"


## 第一個有版本號的「## [x.y.z]」標題（Unreleased 不算）；沒有回傳 ""。
static func latest_version(text: String) -> String:
	for line: String in _outside_fences(text):
		var version: String = _release_of(line)
		if not version.is_empty():
			return version
	return ""


## after（不含）到 upto（含）之間的版本有沒有「### 下游要做的事」。
static func has_actions(text: String, after: String, upto: String) -> bool:
	var in_range: bool = false
	for line: String in _outside_fences(text):
		if line.begins_with("## "):
			var version: String = _release_of(line)
			in_range = not version.is_empty() and compare_versions(version, after) > 0 and compare_versions(version, upto) <= 0
		elif in_range and line.begins_with("### ") and line.contains(ACTIONS_HEADING):
			return true
	return false


## 比版本號（逐段比數字，缺的段當 0）：a < b 回傳 -1、相等 0、a > b 1。
static func compare_versions(a: String, b: String) -> int:
	var pa: PackedStringArray = a.split(".")
	var pb: PackedStringArray = b.split(".")
	for i: int in maxi(pa.size(), pb.size()):
		var x: int = pa[i].to_int() if i < pa.size() else 0
		var y: int = pb[i].to_int() if i < pb.size() else 0
		if x != y:
			return -1 if x < y else 1
	return 0


## 套件資料夾裡 CHANGELOG.md 的最新版本；沒有檔案或沒有版本回傳 ""。
static func read_version(package_dir: String) -> String:
	var path: String = package_dir.path_join(FILE_NAME)
	return latest_version(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else ""


## project_dir 的 packages.cfg 和旁邊上游的 CHANGELOG 比：落後的套件每個一行；旁邊沒有上游時一行「略過版本比對」；project_dir 就是上游、沒有 packages.cfg 時回傳空陣列。
static func upstream_reminders(project_dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var project: String = project_dir.simplify_path()
	var upstream: String = project.path_join(UPSTREAM).simplify_path()
	var packages := BuildPackages.new(project)
	if upstream == project or not packages.exists() or not packages.read_error.is_empty():
		return out
	if not DirAccess.dir_exists_absolute(upstream.path_join("addons")):
		out.append("略過版本比對（旁邊沒有 %s）" % UPSTREAM)
		return out
	for entry: BuildPackages.Entry in packages.entries.values():
		var changelog: String = upstream.path_join("addons").path_join(entry.name).path_join(FILE_NAME)
		var text: String = FileAccess.get_file_as_string(changelog) if FileAccess.file_exists(changelog) else ""
		var latest: String = latest_version(text)
		if entry.version.is_empty() or latest.is_empty() or compare_versions(entry.version, latest) >= 0:
			continue
		out.append("上游有新版：%s %s → %s（%s見 %s/addons/%s/%s）" % [entry.name, entry.version, latest,
			"有「%s」，" % ACTIONS_HEADING if has_actions(text, entry.version, latest) else "", UPSTREAM, entry.name, FILE_NAME])
	if not out.is_empty():
		out.append("要升級時在 %s 跑 tools/check_package_copies.gd --update=<這個專案>:<套件>（不升級也不影響這次檢查）" % UPSTREAM)
	return out


## 每一行（去掉前後空白），略過 ``` 圍起來的程式碼。
static func _outside_fences(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var in_fence: bool = false
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with("```"):
			in_fence = not in_fence
		elif not in_fence:
			out.append(line)
	return out


static func _release_of(line: String) -> String:
	var found: RegExMatch = RegEx.create_from_string("^##\\s*\\[v?(\\d+(?:\\.\\d+)*)\\]").search(line)
	return found.get_string(1) if found != null else ""
