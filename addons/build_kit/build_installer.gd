## 把 build_kit 的樣板裝進專案（tools/install.gd 呼叫它）：已經存在的檔案不覆蓋（force 才覆蓋），.gitignore 補上建置輸出。
class_name BuildInstaller
extends RefCounted

const TEMPLATES: String = "res://addons/build_kit/templates/"
## 樣板 → 專案裡的位置；照順序寫，ci.yml 讀前面已寫好的 build.cfg
const COPIES: Dictionary = {
	"build.cfg": "build.cfg",
	"build.ps1": "build.ps1",
	"build.sh": "build.sh",
	"ci.yml": WORKFLOW,
	"setup-godot.yml": ".github/actions/setup-godot/action.yml",
}
const WORKFLOW: String = ".github/workflows/build_kit.yml"
const MAIN_PUSH_LINE: String = "    branches: [main]\n"
const REGENERATE_WORKFLOW: String = "godot --headless --path . -s res://addons/build_kit/tools/install.gd -- --workflow"
const GITIGNORE_LINES: PackedStringArray = ["/build/", "addons/build_kit/build_info.gen.tres*"]


## root：專案資料夾（絕對路徑）。回傳做了什麼（一行一件）。
static func install(root: String, project_name: String, godot_version: String, force: bool = false) -> PackedStringArray:
	var done: PackedStringArray = PackedStringArray()
	for template: String in COPIES:
		var target: String = root.path_join(COPIES[template])
		if FileAccess.file_exists(target) and not force:
			done.append("略過（已經存在）：%s" % COPIES[template])
			continue
		var text: String = FileAccess.get_file_as_string(TEMPLATES + template)
		if template == "build.cfg":
			text = text.replace("{name}", file_name(project_name)).replace("{godot_version}", godot_version)
		elif template == "ci.yml":
			text = _workflow_text(_runs_on_main_push_at(root))
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		var file: FileAccess = FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			done.append("寫不進：%s（%s）" % [COPIES[template], error_string(FileAccess.get_open_error())])
			continue
		file.store_string(text)
		file.close()
		if template.ends_with(".sh") and OS.get_name() != "Windows":
			OS.execute("chmod", PackedStringArray(["+x", target]))
		done.append("寫入：%s" % COPIES[template])
	var added: PackedStringArray = _extend_gitignore(root.path_join(".gitignore"))
	if not added.is_empty():
		done.append(".gitignore 加上：%s" % ", ".join(added))
	return done


## 照 root/build.cfg 的 [ci] run_on_main_push 重寫 build_kit.yml（只動這一個檔案）；回傳做了什麼。
static func install_workflow(root: String) -> String:
	var target: String = root.path_join(WORKFLOW)
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var file: FileAccess = FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return "寫不進：%s（%s）" % [WORKFLOW, error_string(FileAccess.get_open_error())]
	var run_on_main_push: bool = _runs_on_main_push_at(root)
	file.store_string(_workflow_text(run_on_main_push))
	file.close()
	return "寫入：%s（推上 main %s）" % [WORKFLOW, "跑測試" if run_on_main_push else "不跑"]


## root 的 build_kit.yml 和 build.cfg 的開關不一致時的問題（沒有 workflow 時不檢查）。
static func workflow_problems(root: String, run_on_main_push: bool) -> PackedStringArray:
	var path: String = root.path_join(WORKFLOW)
	if not FileAccess.file_exists(path):
		return PackedStringArray()
	var runs: bool = FileAccess.get_file_as_string(path).replace("\r", "").contains(MAIN_PUSH_LINE)
	if runs == run_on_main_push:
		return PackedStringArray()
	return PackedStringArray(["build.cfg 的 [ci] run_on_main_push=%s，但 %s 推上 main %s：重新產生 workflow：%s" % [
		str(run_on_main_push).to_lower(), WORKFLOW, "會跑" if runs else "不跑", REGENERATE_WORKFLOW]])


## build.cfg 的 [ci] run_on_main_push（沒寫 = true）；BuildConfig 也用它讀。
static func runs_on_main_push(file: ConfigFile) -> bool:
	return bool(file.get_value("ci", "run_on_main_push", true))


## ci.yml 樣板照開關產生的內容（換行一律 LF）：run_on_main_push = false 時 push 只留 v* tag。
static func _workflow_text(run_on_main_push: bool) -> String:
	var text: String = FileAccess.get_file_as_string(TEMPLATES + "ci.yml").replace("\r", "")
	return text if run_on_main_push else text.replace(MAIN_PUSH_LINE, "")


## 沒有 build.cfg 時是預設值（true）。
static func _runs_on_main_push_at(root: String) -> bool:
	var file := ConfigFile.new()
	file.load(root.path_join("build.cfg"))
	return runs_on_main_push(file)


## 正在跑的 Godot 的版本名稱（4.8-stable、4.8.1-rc2）；這支不引用 class_name，還沒匯入的專案也能用。
static func running_godot_version() -> String:
	var info: Dictionary = Engine.get_version_info()
	var number: String = "%d.%d" % [info["major"], info["minor"]]
	if int(info["patch"]) > 0:
		number += ".%d" % info["patch"]
	return "%s-%s" % [number, info["status"]]


## 專案名稱 → 檔名（去掉空白與不能當檔名的字）。
static func file_name(project_name: String) -> String:
	var cleaned: String = ""
	for character: String in project_name:
		if character != " " and character.is_valid_filename():
			cleaned += character
	return cleaned if not cleaned.is_empty() else "Game"


static func _extend_gitignore(path: String) -> PackedStringArray:
	var text: String = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var lines: PackedStringArray = text.replace("\r", "").split("\n")
	var added: PackedStringArray = PackedStringArray()
	for line: String in GITIGNORE_LINES:
		if not lines.has(line):
			added.append(line)
	if added.is_empty():
		return added
	if not text.is_empty() and not text.ends_with("\n"):
		text += "\n"
	text += "\n# build_kit\n" + "\n".join(added) + "\n"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()
	return added
