## 補齊 .tscn／.tres 缺的 uid（只改那幾行文字；跳過的資料夾照 build.cfg 的 [uids] skip）：
##   godot --headless --path . -s res://addons/build_kit/tools/uids.gd [-- --check]
## --check 只列出、不改。專案要先匯入過（build.ps1 每次都會先匯入）。每處一行，最後一行 BUILD-UIDS: 總結。
## 沒有 unique_id 的節點只列出、不補（要由 Godot 存）。
## 結束代碼：0 沒問題；1 有斷掉的引用、缺 unique_id、專案還沒匯入、寫檔失敗，或 --check 有缺；2 參數或 build.cfg 的 [uids] 錯。
# Godot 不認得還沒匯入的專案的 class_name，所以用 preload，見 ADR-0010
extends SceneTree

const Uids := preload("res://addons/build_kit/build_uids.gd")
const CHECK: String = "--check"
const CONFIG_PATH: String = "res://build.cfg"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if arg != CHECK:
			printerr("不認得的參數「%s」（只收 %s）" % [arg, CHECK])
			quit(2)
			return
	var config := ConfigFile.new()
	var problem: String = _config_problem(config)
	if not problem.is_empty():
		printerr(problem)
		quit(2)
		return
	quit(_run(Uids.new(Uids.skip_from(config)), args.has(CHECK)))


func _config_problem(config: ConfigFile) -> String:
	if not FileAccess.file_exists(CONFIG_PATH):
		return ""
	var error: Error = config.load(CONFIG_PATH)
	if error != OK:
		return "讀不到 %s（%s）" % [CONFIG_PATH, error_string(error)]
	return Uids.skip_problem(config)


func _run(report: Uids, check_only: bool) -> int:
	if not report.not_imported.is_empty():
		_print_lines(report.problems())
		print("BUILD-UIDS: 專案還沒匯入，沒有改任何檔案")
		return 1
	if not check_only:
		var error: Error = report.write()
		if error != OK:
			print("BUILD-UIDS: 寫檔失敗（%s）" % error_string(error))
			return 1
	for line: String in report.fixed:
		print("已補 uid：" + line)
	_print_lines(report.problems())
	print("BUILD-UIDS: %s %d 處、斷掉的引用 %d 處、缺 unique_id %d 處" % [
		"缺" if check_only else "補了", report.missing.size() if check_only else report.fixed.size(), report.broken.size(), report.missing_node_ids.size()])
	return 1 if not report.missing.is_empty() or not report.broken.is_empty() or not report.missing_node_ids.is_empty() else 0


func _print_lines(lines: PackedStringArray) -> void:
	for line: String in lines:
		print(line)
