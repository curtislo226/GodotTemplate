## 建置流程（本機與 CI 共用，見 ADR-0002）：check、test、build、device_test 各回傳 Result；開始時先還原上次被中斷留下的狀態。
class_name BuildPipeline
extends RefCounted

const EXPECTED: Dictionary = {"web": ["index.html", "index.pck", "index.wasm"]}
## 桌面平台 → 匯出模板檔名（%s = release／debug）；任一個在就算有
const DESKTOP_TEMPLATES: Dictionary = {
	"web": ["web_nothreads_%s.zip", "web_%s.zip"],
	"windows": ["windows_%s_x86_64.exe"],
	"macos": ["macos.zip"],
}
const EXPORT_LOG_TAIL: int = 30
## 上傳 itch 的平台 → 推哪個產物（outputs 的 key）；手機目標不推
const ITCH_UPLOADS: Dictionary = {"web": "web_dir", "windows": "windows_dir", "macos": "macos_zip"}
const MULTILINE_DELIMITER: String = "BUILD_KIT_EOF"


## 一次執行的結果；outputs 給 CI（android、android_sdk_packages、version、dir、<平台>_dir、<平台>_zip 或 android_apk、itch_pushes…）。
class Result:
	var ok: bool = true
	var lines: PackedStringArray = PackedStringArray()
	var outputs: Dictionary = {}

	## $GITHUB_OUTPUT 的格式（key=value，一行一個；多行的值用 key<<分隔字串）
	func github_output() -> String:
		var text: String = ""
		for key: String in outputs:
			var value: Variant = outputs[key]
			var line: String = str(value).to_lower() if value is bool else str(value)
			if line.contains("\n"):
				text += "%s<<%s\n%s\n%s\n" % [key, MULTILINE_DELIMITER, line, MULTILINE_DELIMITER]
			else:
				text += "%s=%s\n" % [key, line]
		return text


var _config: BuildConfig
var _project: String
var _godot: String = OS.get_executable_path()
var _result: Result
## 手機目標 → 這台機器的工具鏈（測試換成假的）
var toolchains: Dictionary = {"android": BuildAndroid.for_this_machine(), "ios": BuildIos.for_this_machine()}
## 建置前的測試、匯出、裝置測試的 adb 都經過它（測試換成假的）
var runner: BuildProcess = BuildProcess.new()
## 查 uid 的資料夾；空 = 不查（build.cfg 不在正在跑的專案時；測試換成 fixture 資料夾）
var uid_root: String = ""
## 沒指定平台時略過缺匯出模板的桌面平台；false（CI）= 照樣失敗
var skip_missing_templates: bool = OS.get_environment("GITHUB_ACTIONS").is_empty()
## 查桌面平台匯出模板的資料夾；空 = 不查
var templates_dir: String = ""


func _init(config: BuildConfig) -> void:
	_config = config
	_project = config.project_dir()
	if _project.simplify_path() == ProjectSettings.globalize_path("res://").simplify_path():
		uid_root = "res://"
		templates_dir = BuildToolchain.default_templates_dir()
	(toolchains["android"] as BuildAndroid).sdk_packages = config.android_sdk_packages


## 檢查 build.cfg、export_presets.cfg、Godot 版本、缺的 uid 與手機工具鏈（沒指定 targets 時略過這台機器建不了、release 沒有 keystore 的目標；全部略過時只檢查設定），並提醒比上游舊的套件（不影響結果）。
func check(targets: PackedStringArray = PackedStringArray(), debug: bool = false) -> Result:
	_begin()
	var wanted: PackedStringArray = _resolve(targets, debug)
	var all_skipped: bool = targets.is_empty() and wanted.is_empty() and not _config.targets.is_empty()
	if all_skipped:
		_say("build.cfg 的平台（%s）這台機器都略過了，只檢查了設定" % ", ".join(_config.targets))
	_check_into(wanted, debug, all_skipped)
	for line: String in BuildChangelog.upstream_reminders(_project):
		_say(line)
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
	if _packages_intact():
		_test_into()
	return _result


func build(targets: PackedStringArray = PackedStringArray(), debug: bool = false, run_tests: bool = true) -> Result:
	_begin()
	var wanted: PackedStringArray = _resolve(targets, debug)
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
	var removed: PackedStringArray = BuildPackager.prune(builds_dir, _config.keep_builds, out_dir.get_file())
	if not removed.is_empty():
		_say("清掉舊的建置：%s" % ", ".join(removed))
	_say("完成：%s" % out_dir)
	return _result


## 把 apk 裝到 serial（空 = 唯一一台）、跑 [device_test] steps、讀 logcat 判定；最後一行印「N / M 通過」。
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
	var device := BuildDevice.new(adb, package, runner)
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
	_print_tail(device.log_text, 40)
	if verdict.ok:
		_say("裝置測試通過（%s）" % verdict.summary())
	else:
		_fail("裝置測試失敗：%s（上面是 logcat 的最後幾行）" % verdict.reason)
	if verdict.total > 0:
		print("%d / %d 通過" % [verdict.passed, verdict.total])
	return _result


func _begin() -> void:
	_result = Result.new()
	_result.outputs = _config.ci_outputs()
	if BuildPresets.recover(_project):
		_say("上次建置沒有正常結束：已還原 export_presets.cfg")
	var info: String = ProjectSettings.globalize_path(BuildInfo.GENERATED_PATH)
	if FileAccess.file_exists(info):
		DirAccess.remove_absolute(info)
		DirAccess.remove_absolute(info + ".uid")
		_say("上次建置沒有正常結束：已刪除留下的 build_info.gen.tres")


## 這台機器缺的桌面平台匯出模板（"" = 有，或不是桌面平台、不查）。
func _missing_template(target: String, debug: bool) -> String:
	if templates_dir.is_empty() or not DESKTOP_TEMPLATES.has(target):
		return ""
	var mode: String = "debug" if debug else "release"
	var candidates: Array = (DESKTOP_TEMPLATES[target] as Array).map(func(pattern: String) -> String: return pattern % mode)
	for file: String in candidates:
		if FileAccess.file_exists(templates_dir.path_join(file)):
			return ""
	return "這台沒有 %s 的匯出模板 %s（%s）" % [target, " 或 ".join(candidates), templates_dir]


## 產物的檔名：<name>-<版本>-<平台>.<副檔名>
static func artifact_file(project_name: String, version_file: String, target: String, extension: String = "zip") -> String:
	return "%s-%s-%s.%s" % [project_name, version_file, target, extension]


## 要建的平台：指定的照用；沒指定時用 build.cfg 的，略過工具鏈說要略過的（這台機器建不了、release 沒有 keystore）。
func _resolve(targets: PackedStringArray, debug: bool) -> PackedStringArray:
	if not targets.is_empty():
		return targets
	var wanted: PackedStringArray = PackedStringArray()
	for target: String in _config.targets:
		var reason: String = ""
		if toolchains.has(target):
			reason = (toolchains[target] as BuildToolchain).skip_reason(debug)
		elif skip_missing_templates:
			reason = _missing_template(target, debug)
		if reason.is_empty():
			wanted.append(target)
		else:
			_say("略過 %s（%s）" % [target, reason])
	return wanted


func _check_into(targets: PackedStringArray, debug: bool, nothing_to_build_ok: bool = false) -> bool:
	var problems: PackedStringArray = _config.problems()
	if targets.is_empty() and problems.is_empty() and not nothing_to_build_ok:
		problems.append("沒有可以在這台機器上建的平台（build.cfg 的 targets：%s）" % ", ".join(_config.targets))
	for target: String in targets:
		if not BuildConfig.TARGETS.has(target):
			problems.append("不認得的平台「%s」（只支援 %s）" % [target, ", ".join(BuildConfig.TARGETS)])
	if problems.is_empty():
		problems.append_array(BuildPresets.new(_project).problems(_presets_for(targets)))
	problems.append_array(BuildInstaller.workflow_problems(_project, _config.run_on_main_push))
	for target: String in targets:
		var missing_template: String = _missing_template(target, debug)
		if toolchains.has(target):
			problems.append_array((toolchains[target] as BuildToolchain).problems(debug))
		elif not missing_template.is_empty():
			problems.append("%s；只建別的平台用 -Target <平台>（例 -Target web）" % missing_template)
	var running: String = BuildConfig.running_godot_version()
	if not _config.godot_version.is_empty() and running != _config.godot_version:
		problems.append("正在跑的 Godot 是 %s，build.cfg 釘的是 %s（匯出模板會對不上）" % [running, _config.godot_version])
	_warn_if_presets_untracked()
	for problem: String in problems:
		_fail("設定問題：" + problem)
	var uids_ok: bool = _uids_intact()
	return _packages_intact() and uids_ok and problems.is_empty()


## uid_root 底下沒有缺 uid、斷掉的引用、缺 unique_id 的節點（uid_root 空 = 不查）；有問題的逐一 _fail。
func _uids_intact() -> bool:
	if uid_root.is_empty():
		return true
	var problems: PackedStringArray = BuildUids.new(_config.uid_skip, uid_root).problems()
	for problem: String in problems:
		_fail("uid：" + problem)
	return problems.is_empty()


## packages.cfg 列的套件都和記錄的內容雜湊相同（沒有 packages.cfg 也算）；不同的逐一 _fail。
func _packages_intact() -> bool:
	var packages := BuildPackages.new(_project)
	var problems: PackedStringArray = packages.problems()
	for problem: String in problems:
		_fail("套件清單：" + problem)
	if problems.is_empty() and packages.exists():
		_say("%s：%d 個套件和記錄的內容相同（%s）" % [BuildPackages.FILE_NAME, packages.entries.size(), ", ".join(packages.entries.keys())])
	return problems.is_empty()


func _warn_if_presets_untracked() -> void:
	if _is_git_repo() and FileAccess.file_exists(_project.path_join(BuildPresets.FILE_NAME)) \
			and BuildVersion.git(_project, ["ls-files", BuildPresets.FILE_NAME]).is_empty():
		_say("注意：export_presets.cfg 還沒進 git（commit 它；也檢查 .gitignore 有沒有排除它），否則 CI 會找不到")


func _test_into() -> bool:
	if _config.test_args.is_empty():
		_say("build.cfg 沒有設定測試（test_args），略過")
		return true
	var args: PackedStringArray = PackedStringArray(["--headless", "--path", _project])
	args.append_array(_config.test_args)
	_say("跑測試：godot %s" % " ".join(_config.test_args))
	for key: String in _config.test_env:
		OS.set_environment(key, _config.test_env[key])
	var run: BuildProcess.Outcome = runner.run(_godot, args, _config.test_timeout)
	for key: String in _config.test_env:
		OS.unset_environment(key)
	var verdict: BuildTestVerdict = BuildTestVerdict.judge(run.code, run.text, run.timed_out)
	if verdict.ok:
		_say("測試通過（%s）" % verdict.summary())
		return true
	_print_tail(run.text, 200)
	_fail("測試失敗：%s%s" % [verdict.reason,
		"（超過 %d 秒，build.cfg 的 [build] test_timeout）" % roundi(_config.test_timeout) if run.timed_out else ""])
	return false


## 匯出每個平台；結束時還原 export_presets.cfg、刪掉建置資訊檔。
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
	elif target == "macos":
		main_file = "%s.zip" % _config.name
	elif toolchain != null:
		main_file = toolchain.export_file(_config.name, version.file_text())
	var preset: String = _config.presets[target]
	_say("匯出 %s（preset「%s」）" % [target, preset])
	var run: BuildProcess.Outcome = runner.run(_godot, PackedStringArray(["--headless", "--path", _project,
		"--export-debug" if debug else "--export-release", preset, dir.path_join(main_file)]), _config.export_timeout)
	var missing: PackedStringArray = PackedStringArray()
	var expected: Array = EXPECTED.get(target, Array(toolchain.expected_outputs(main_file)) if toolchain != null else [main_file])
	for file: Variant in expected:
		var produced: String = dir.path_join(String(file))
		if not (DirAccess.dir_exists_absolute(produced) if String(file).ends_with("/") else FileAccess.file_exists(produced)):
			missing.append(String(file))
	if run.code != 0 or not missing.is_empty():
		_print_tail(run.text, EXPORT_LOG_TAIL)
		var how: String = "超過 %d 秒，build.cfg 的 [build] export_timeout" % roundi(_config.export_timeout) if run.timed_out \
			else "結束代碼 %d" % run.code
		_fail("%s 匯出失敗（%s%s；匯出模板裝了嗎？上面是 Godot 輸出的最後幾行）%s"
			% [target, how, "，少了 " + ", ".join(missing) if not missing.is_empty() else "",
			"\n  " + toolchain.failure_hint() if toolchain != null else ""])
		return false
	if toolchain != null and toolchain.artifact_extension() != "zip":
		_result.outputs["%s_%s" % [target, toolchain.artifact_extension()]] = dir.path_join(main_file)
	if target == "macos":
		_result.outputs["macos_app_zip"] = dir.path_join(main_file)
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
			continue
		var zip: String = out_dir.path_join(artifact_file(_config.name, version.file_text(), target))
		var error: Error
		if target == "macos":
			error = BuildPackager.append_to_copy(_result.outputs["macos_app_zip"], zip, extra)
		else:
			error = BuildPackager.zip_dir(_result.outputs["%s_dir" % target], zip, extra if target == "windows" else {})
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
	_result.outputs["itch_pushes"] = _itch_pushes(targets)
	return true


## butler push 的參數，一行一個「路徑<Tab>user/game:channel」；沒有 [itch] target、channel 空的、手機目標不推。
func _itch_pushes(targets: PackedStringArray) -> String:
	var pushes: PackedStringArray = PackedStringArray()
	for target: String in targets:
		var channel: String = String(_config.itch_channels.get(target, ""))
		if _config.itch_target.is_empty() or channel.is_empty() or not ITCH_UPLOADS.has(target):
			continue
		pushes.append("%s\t%s:%s" % [_result.outputs[ITCH_UPLOADS[target]], _config.itch_target, channel])
	return "\n".join(pushes)


func _presets_for(targets: PackedStringArray) -> Dictionary:
	var wanted: Dictionary = {}
	for target: String in targets:
		if _config.presets.has(target):
			wanted[target] = _config.presets[target]
	return wanted


func _is_git_repo() -> bool:
	return not BuildVersion.git(_project, ["rev-parse", "--git-dir"]).is_empty()


## 印出 text 的最後 count 行，也記進 Result.lines。
func _print_tail(text: String, count: int) -> void:
	var all: PackedStringArray = text.replace("\r", "").split("\n")
	for line: String in all.slice(maxi(0, all.size() - count)):
		if not line.strip_edges().is_empty():
			_result.lines.append("    " + line)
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
