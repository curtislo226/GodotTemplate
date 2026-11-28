## 建置：本機（build.ps1）與 CI 跑的是同一段程式。三件事，各回傳一個 Result：
##   check()                          build.cfg、export_presets.cfg、Godot 版本對不對
##   test()                           跑 build.cfg 的測試
##   build(targets, debug, run_tests) 檢查 → 測試 → 版本 → 排除清單 → 建置資訊 → 匯出 → 打包 → 清理舊建置
##   device_test(apk, serial)         本機裝置測試：adb 安裝 → build.cfg 的 [device_test] steps → 讀 logcat 判定（BuildDevice）
## 專案 = build.cfg 所在的資料夾；排除清單與 BuildInfo 針對正在執行的專案（實際使用時是同一個）。
## 上一次建置被強制結束留下的髒狀態（改過的 export_presets.cfg、build_info.gen.tres），每次開始時自動還原。
class_name BuildPipeline
extends RefCounted

const EXPECTED: Dictionary = {"web": ["index.html", "index.pck", "index.wasm"]}
const EXPORT_LOG_TAIL: int = 30


## 一次執行的結果。outputs 給 CI：version、version_file、release、dir、<平台>_dir、<平台>_zip（產物不是 zip 的手機目標是 <平台>_<副檔名>：android_apk）、itch_target、itch_<平台>。
class Result:
	var ok: bool = true
	var lines: PackedStringArray = PackedStringArray()
	var outputs: Dictionary = {}

	## $GITHUB_OUTPUT 的格式（key=value，一行一個）
	func github_output() -> String:
		var text: String = ""
		for key: String in outputs:
			var value: Variant = outputs[key]
			text += "%s=%s\n" % [key, str(value).to_lower() if value is bool else str(value)]
		return text


var _config: BuildConfig
var _project: String
var _godot: String = OS.get_executable_path()
var _result: Result
## 手機目標 → 這台機器的工具鏈（測試換成假的）
var toolchains: Dictionary = {"android": BuildAndroid.for_this_machine(), "ios": BuildIos.for_this_machine()}
## 裝置測試的 adb 呼叫（null = 真的 adb；測試換成假的 BuildDevice.Runner）
var device_runner: BuildDevice.Runner = null


func _init(config: BuildConfig) -> void:
	_config = config
	_project = config.project_dir()
	(toolchains["android"] as BuildAndroid).sdk_packages = config.android_sdk_packages


## 設定的問題：build.cfg、export_presets.cfg（存在、有進 git、preset 正確）、正在跑的 Godot 是不是 build.cfg 釘的版本、
## 有手機目標時這台機器的工具鏈（debug 決定檢查 debug 還是 release 的 keystore）。
## 沒指定 targets 時用 build.cfg 的，這台機器建不了的手機目標（Windows 上的 ios）略過並提示；指定了就檢查（建不了 → 失敗）。
func check(targets: PackedStringArray = PackedStringArray(), debug: bool = false) -> Result:
	_begin()
	_check_into(_resolve(targets), debug)
	if _result.ok:
		_say("設定沒有問題")
	return _result


func test() -> Result:
	_begin()
	var problems: PackedStringArray = _config.problems()
	if not problems.is_empty():
		for problem: String in problems:
			_fail("設定問題：" + problem)
		return _result
	_test_into()
	return _result


func build(targets: PackedStringArray = PackedStringArray(), debug: bool = false, run_tests: bool = true) -> Result:
	_begin()
	var wanted: PackedStringArray = _resolve(targets)
	if not _check_into(wanted, debug):
		return _result
	if run_tests and not _test_into():
		_fail("測試失敗，停止建置（本機可以加 -SkipTests 略過）")
		return _result
	var version: BuildVersion = BuildVersion.from_git(_project)
	_say("版本 %s%s" % [version.text(), "（正式版）" if version.is_release() else ""])
	if version.dirty and not OS.get_environment("GITHUB_ACTIONS").is_empty():
		_say("工作區有沒提交的修改，所以不算正式版：\n" + BuildVersion.git(_project, ["status", "--porcelain", "--untracked-files=no"]))
	var builds_dir: String = _project.path_join("build")
	var out_dir: String = builds_dir.path_join(version.file_text() + ("-debug" if debug else ""))
	if DirAccess.dir_exists_absolute(out_dir):
		BuildPackager.remove_tree(out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir)
	_touch(builds_dir.path_join(".gdignore"))
	if not _export_all(wanted, version, out_dir, debug) or not _package(wanted, version, out_dir, debug, run_tests):
		return _result
	var removed: PackedStringArray = BuildPackager.prune(builds_dir, _config.keep_builds)
	if not removed.is_empty():
		_say("清掉舊的建置：%s" % ", ".join(removed))
	_say("完成：%s" % out_dir)
	return _result


## 本機 Android 裝置測試：把 apk 裝到 serial（空 = 唯一一台開著的）、執行 build.cfg 的 [device_test] steps、
## 讀 logcat（tag godot）直到最後的測試數量行全過或逾時。outputs：device_serial、device_passed、device_total。
## 最後一行印「N / M 通過」（有讀到數量時），和測試的慣例相同。
func device_test(apk: String, serial: String = "") -> Result:
	_begin()
	var problems: PackedStringArray = _config.problems()
	var android: BuildAndroid = toolchains.get("android") as BuildAndroid
	var adb: String = android.adb_path() if android != null else ""
	if adb.is_empty():
		problems.append("找不到 adb（Android SDK 的 platform-tools/adb；SDK 照 editor settings 的 export/android/android_sdk_path 或 ANDROID_HOME 找）；見 %s「Android 工具鏈」" % BuildToolchain.SOP)
	var package: String = str(BuildPresets.new(_project).option(_config.presets.get("android", ""), "package/unique_name"))
	if package in ["", "<null>"]:
		problems.append("export_presets.cfg 的 Android preset「%s」沒有 package/unique_name" % _config.presets.get("android", ""))
	if not FileAccess.file_exists(apk):
		problems.append("APK 不存在：%s" % apk)
	for problem: String in problems:
		_fail("裝置測試：" + problem)
	if not problems.is_empty():
		return _result
	var device := BuildDevice.new(adb, package, device_runner)
	device.launch_args = _config.device_launch_args
	var error: String = device.pick(serial)
	if error.is_empty():
		_result.outputs["device_serial"] = device.serial
		_say("裝置 %s：安裝 %s" % [device.serial, apk.get_file()])
		error = device.install(apk)
	if error.is_empty():
		error = device.run_steps(_config.device_steps, func(step: String) -> void: _say("  步驟 " + step))
	if not error.is_empty():
		device.cleanup()
		_fail("裝置測試：" + error)
		return _result
	_say("讀 logcat（tag %s，最多等 %d 秒）" % [BuildDevice.LOG_TAG, roundi(_config.device_timeout)])
	var verdict: BuildTestVerdict = device.wait_for_result(_config.device_timeout)
	device.cleanup()
	_result.outputs["device_passed"] = verdict.passed
	_result.outputs["device_total"] = verdict.total
	_print_tail([device.log_text], 40)
	if verdict.ok:
		_say("裝置測試通過（%s）" % verdict.summary())
	else:
		_fail("裝置測試失敗：%s（上面是 logcat 的最後幾行）" % verdict.reason)
	if verdict.total > 0:
		print("%d / %d 通過" % [verdict.passed, verdict.total])
	return _result


func _begin() -> void:
	_result = Result.new()
	if BuildPresets.recover(_project):
		_say("上次建置沒有正常結束：已還原 export_presets.cfg")
	var info: String = ProjectSettings.globalize_path(BuildInfo.GENERATED_PATH)
	if FileAccess.file_exists(info):
		DirAccess.remove_absolute(info)
		DirAccess.remove_absolute(info + ".uid")
		_say("上次建置沒有正常結束：已刪除留下的 build_info.gen.tres")


## 產物的檔名：<name>-<版本>-<平台>.zip（安裝檔類的手機目標換副檔名：android → .apk）。
static func artifact_file(project_name: String, version_file: String, target: String, extension: String = "zip") -> String:
	return "%s-%s-%s.%s" % [project_name, version_file, target, extension]


## 要建的平台：指定的照用；沒指定時用 build.cfg 的，略過這台機器建不了的。
func _resolve(targets: PackedStringArray) -> PackedStringArray:
	if not targets.is_empty():
		return targets
	var wanted: PackedStringArray = PackedStringArray()
	for target: String in _config.targets:
		if toolchains.has(target) and not (toolchains[target] as BuildToolchain).available_here():
			_say("略過 %s（這台機器建不了：%s）" % [target, (toolchains[target] as BuildToolchain).problems(false)[0]])
		else:
			wanted.append(target)
	return wanted


func _check_into(targets: PackedStringArray, debug: bool) -> bool:
	var problems: PackedStringArray = _config.problems()
	if targets.is_empty() and problems.is_empty():
		problems.append("沒有可以在這台機器上建的平台（build.cfg 的 targets：%s）" % ", ".join(_config.targets))
	for target: String in targets:
		if not BuildConfig.TARGETS.has(target):
			problems.append("不認得的平台「%s」（只支援 %s）" % [target, ", ".join(BuildConfig.TARGETS)])
	if problems.is_empty():
		problems.append_array(BuildPresets.new(_project).problems(_presets_for(targets)))
	for target: String in targets:
		if toolchains.has(target):
			problems.append_array((toolchains[target] as BuildToolchain).problems(debug))
	var running: String = BuildConfig.running_godot_version()
	if not _config.godot_version.is_empty() and running != _config.godot_version:
		problems.append("正在跑的 Godot 是 %s，build.cfg 釘的是 %s（匯出模板會對不上）" % [running, _config.godot_version])
	if _is_git_repo() and FileAccess.file_exists(_project.path_join(BuildPresets.FILE_NAME)) \
			and BuildVersion.git(_project, ["ls-files", BuildPresets.FILE_NAME]).is_empty():
		# 只警告：剛安裝、還沒 commit 時本機要能先建；CI 那邊沒有這個檔案會直接失敗
		_say("注意：export_presets.cfg 還沒進 git（commit 它；也檢查 .gitignore 有沒有排除它），否則 CI 會找不到")
	for problem: String in problems:
		_fail("設定問題：" + problem)
	return problems.is_empty()


func _test_into() -> bool:
	if _config.test_args.is_empty():
		_say("build.cfg 沒有設定測試（test_args），略過")
		return true
	var args: PackedStringArray = PackedStringArray(["--headless", "--path", _project])
	args.append_array(_config.test_args)
	_say("跑測試：godot %s" % " ".join(_config.test_args))
	for key: String in _config.test_env:
		OS.set_environment(key, _config.test_env[key])
	var output: Array = []
	var code: int = OS.execute(_godot, args, output, true)
	for key: String in _config.test_env:
		OS.unset_environment(key)
	var verdict: BuildTestVerdict = BuildTestVerdict.judge(code, "
".join(output))
	if verdict.ok:                                   # 通過時不轉印（Windows 上子行程的中文會變亂碼，也太長）
		_say("測試通過（%s）" % verdict.summary())
		return true
	_print_tail(output, 200)
	_fail("測試失敗：%s" % verdict.reason)
	return false


## 匯出每個平台。export_presets.cfg 與建置資訊檔在這裡還原／刪除；被強制結束時由下一次的 _begin() 處理。
func _export_all(targets: PackedStringArray, version: BuildVersion, out_dir: String, debug: bool) -> bool:
	var excluded: PackedStringArray = BuildExclusions.new(_config).compute()
	_say("排除 %d 項（固定樣式＋沒用到的素材）" % excluded.size())
	var error: Error = BuildInfo.write(BuildInfo.GENERATED_PATH, {
		"version": version.text(), "commit": version.commit, "release": version.is_release(),
		"date": Time.get_date_string_from_system(true), "godot_version": _config.godot_version,
	})
	if error != OK:
		_fail("寫不進 %s：%s" % [BuildInfo.GENERATED_PATH, error_string(error)])
		return false
	var presets := BuildPresets.new(_project)
	error = presets.apply(_presets_for(targets), excluded, version)
	var ok: bool = error == OK
	if not ok:
		_fail("寫不進 export_presets.cfg：%s" % error_string(error))
	else:
		for target: String in targets:
			ok = _export(target, version, out_dir, debug) and ok
	error = presets.restore()
	if error != OK:
		_fail("還原 export_presets.cfg 失敗（%s）：請用 git checkout export_presets.cfg" % error_string(error))
		ok = false
	var info: String = ProjectSettings.globalize_path(BuildInfo.GENERATED_PATH)
	DirAccess.remove_absolute(info)
	DirAccess.remove_absolute(info + ".uid")
	return ok


func _export(target: String, version: BuildVersion, out_dir: String, debug: bool) -> bool:
	var dir: String = out_dir.path_join(target)
	DirAccess.make_dir_recursive_absolute(dir)
	var toolchain: BuildToolchain = toolchains.get(target) as BuildToolchain
	var main_file: String = "%s.exe" % _config.name
	if target == "web":
		main_file = "index.html"
	elif toolchain != null:
		main_file = toolchain.export_file(_config.name, version.file_text())
	var preset: String = _config.presets[target]
	_say("匯出 %s（preset「%s」）" % [target, preset])
	var output: Array = []
	var code: int = OS.execute(_godot, PackedStringArray(["--headless", "--path", _project,
		"--export-debug" if debug else "--export-release", preset, dir.path_join(main_file)]), output, true)
	var missing: PackedStringArray = PackedStringArray()
	var expected: Array = EXPECTED.get(target, Array(toolchain.expected_outputs(main_file)) if toolchain != null else [main_file])
	for file: Variant in expected:
		var produced: String = dir.path_join(String(file))
		if not (DirAccess.dir_exists_absolute(produced) if String(file).ends_with("/") else FileAccess.file_exists(produced)):
			missing.append(String(file))
	if code != 0 or not missing.is_empty():
		_print_tail(output, EXPORT_LOG_TAIL)
		_fail("%s 匯出失敗（結束代碼 %d%s；匯出模板裝了嗎？上面是 Godot 輸出的最後幾行）%s"
			% [target, code, "，少了 " + ", ".join(missing) if not missing.is_empty() else "",
			"\n  " + toolchain.failure_hint() if toolchain != null else ""])
		return false
	if toolchain != null and toolchain.artifact_extension() != "zip":
		_result.outputs["%s_%s" % [target, toolchain.artifact_extension()]] = dir.path_join(main_file)
	_result.outputs["%s_dir" % target] = dir
	return true


func _package(targets: PackedStringArray, version: BuildVersion, out_dir: String, debug: bool, ran_tests: bool) -> bool:
	var extra: Dictionary = {}
	for file: String in _config.bundle:
		var source: String = _project.path_join(file)
		if not FileAccess.file_exists(source):
			_fail("bundle 的檔案不存在：%s" % file)
			return false
		extra[file.get_file()] = source
	for target: String in targets:
		if toolchains.has(target) and (toolchains[target] as BuildToolchain).artifact_extension() != "zip":
			continue                                   # 安裝檔本身就是產物，不再壓縮
		var zip: String = out_dir.path_join(artifact_file(_config.name, version.file_text(), target))
		var error: Error = BuildPackager.zip_dir(_result.outputs["%s_dir" % target], zip, extra if target == "windows" else {})
		if error != OK:
			_fail("打包 %s 失敗：%s" % [target, error_string(error)])
			return false
		_result.outputs["%s_zip" % target] = zip
	var info: FileAccess = FileAccess.open(out_dir.path_join("build_info.json"), FileAccess.WRITE)
	if info == null:
		_fail("寫不進 build_info.json：%s" % error_string(FileAccess.get_open_error()))
		return false
	info.store_string(JSON.stringify({
		"name": _config.name, "version": version.text(), "release": version.is_release(), "commit": version.commit,
		"godot_version": _config.godot_version, "targets": targets, "debug": debug,
		"date": Time.get_datetime_string_from_system(true) + "Z", "tests_skipped": not ran_tests,
	}, "  "))
	info.close()
	_result.outputs["version"] = version.text()
	_result.outputs["version_file"] = version.file_text()
	_result.outputs["release"] = version.is_release()
	_result.outputs["dir"] = out_dir
	_result.outputs["itch_target"] = _config.itch_target
	for target: String in targets:
		_result.outputs["itch_%s" % target] = _config.itch_channels.get(target, "")
	return true


func _presets_for(targets: PackedStringArray) -> Dictionary:
	var wanted: Dictionary = {}
	for target: String in targets:
		if _config.presets.has(target):
			wanted[target] = _config.presets[target]
	return wanted


func _is_git_repo() -> bool:
	return not BuildVersion.git(_project, ["rev-parse", "--git-dir"]).is_empty()


func _print_tail(output: Array, count: int) -> void:
	var all: PackedStringArray = PackedStringArray()
	for chunk: Variant in output:
		all.append_array(String(chunk).split("\n"))
	for line: String in all.slice(maxi(0, all.size() - count)):
		if not line.strip_edges().is_empty():
			print("    " + line)


func _touch(path: String) -> void:
	if not FileAccess.file_exists(path):
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.close()


func _say(line: String) -> void:
	_result.lines.append(line)
	print("[build_kit] " + line)


func _fail(line: String) -> void:
	_result.ok = false
	_result.lines.append(line)
	printerr("[build_kit] " + line)
	if not OS.get_environment("GITHUB_ACTIONS").is_empty():
		print("::error::" + line.replace("\n", "%0A"))
