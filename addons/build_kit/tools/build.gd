## 建置的命令列入口（本機 build.ps1 與 CI 都呼叫它）：
##   godot --headless --path . -s res://addons/build_kit/tools/build.gd -- [選項]
## 選項：
##   --target=web|windows|android|ios|all   只建某個平台（預設 build.cfg 的 targets，略過這台機器建不了的；ios 只能在 Mac 上）
##   --skip-tests               不跑測試
##   --tests-only               只跑測試（CI 的測試步驟）
##   --check                    只檢查 build.cfg、export_presets.cfg、Godot 版本（有 android 時也檢查工具鏈；加 --debug 檢查 debug keystore）
##   --debug                    匯出 debug 版（輸出資料夾加 -debug；Android 用 debug keystore）
##   --no-mobile                不建手機目標（CI 的桌面建置；手機目標有自己的 job）
##   --if-configured            只建 build.cfg 有列的（CI 每次 push 的 Web 檢查）
##   兩個都會讓「沒有要建的平台」變成略過（結束代碼 0），不是失敗。
##   --device-test              建好 android 後裝到開著的裝置、跑 build.cfg 的 [device_test] steps、讀 logcat 判定（只能配 android）
##   --device=<serial>          裝置測試用哪一台（adb devices 的名稱；只開一台時不用）
## 結束代碼：0 成功，1 失敗，2 參數錯誤。在 CI 時把結果寫進 $GITHUB_OUTPUT。
extends SceneTree


func _initialize() -> void:
	var config: BuildConfig = BuildConfig.load_from()
	var targets: PackedStringArray = PackedStringArray()
	var mode: String = "build"
	var debug: bool = false
	var run_tests: bool = true
	var no_mobile: bool = false
	var if_configured: bool = false
	var device_test: bool = false
	var serial: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--target="):
			var target: String = arg.trim_prefix("--target=")
			targets = PackedStringArray() if target == "all" else PackedStringArray([target])
		elif arg == "--skip-tests":
			run_tests = false
		elif arg == "--tests-only":
			mode = "test"
		elif arg == "--check":
			mode = "check"
		elif arg == "--debug":
			debug = true
		elif arg == "--no-mobile":
			no_mobile = true
		elif arg == "--if-configured":
			if_configured = true
		elif arg == "--device-test":
			device_test = true
		elif arg.begins_with("--device=") and arg.length() > "--device=".length():
			serial = arg.trim_prefix("--device=")
		else:
			printerr("[build_kit] 不認得的選項：%s" % arg)
			quit(2)
			return
	var misuse: String = _device_test_misuse(device_test, serial, mode, targets, no_mobile)
	if not misuse.is_empty():
		printerr("[build_kit] " + misuse)
		quit(2)
		return
	if device_test:
		targets = PackedStringArray(["android"])
	if no_mobile or if_configured:
		var requested: PackedStringArray = targets if not targets.is_empty() else config.targets
		targets = config.select(targets, no_mobile, if_configured)
		if targets.is_empty() and mode != "test":
			print("[build_kit] 這次不建任何平台，略過（不是失敗）：%s" % _skip_reason(config, requested, no_mobile))
			quit(0)
			return
	var pipeline := BuildPipeline.new(config)
	var result: BuildPipeline.Result
	match mode:
		"check":
			result = pipeline.check(targets, debug)
		"test":
			result = pipeline.test()
		_:
			result = pipeline.build(targets, debug, run_tests)
	_write_github_output(result)
	if device_test and result.ok:
		result = pipeline.device_test(String(result.outputs.get("android_apk", "")), serial)
	quit(0 if result.ok else 1)


## --device-test／--device= 用錯的說明（空 = 沒問題）。
func _device_test_misuse(device_test: bool, serial: String, mode: String, targets: PackedStringArray, no_mobile: bool) -> String:
	if not serial.is_empty() and not device_test:
		return "--device=<serial> 要和 --device-test 一起用"
	if not device_test:
		return ""
	if mode != "build":
		return "--device-test 要建置後才能測，不能和 --check、--tests-only 一起用"
	if no_mobile or not (targets.is_empty() or targets == PackedStringArray(["android"])):
		return "--device-test 只支援 android（--target=android）"
	return ""


## 說明 --no-mobile／--if-configured 為什麼把每個要建的平台都拿掉了。
## 例：「android, ios 是手機目標（--no-mobile 這次不建）」、「web 不在 build.cfg 的 targets（只有 android, ios；--if-configured 只建有列的）」。
func _skip_reason(config: BuildConfig, requested: PackedStringArray, no_mobile: bool) -> String:
	if requested.is_empty():
		return "build.cfg 的 targets 是空的"
	var mobile: PackedStringArray = PackedStringArray()
	var unlisted: PackedStringArray = PackedStringArray()
	for target: String in requested:
		if no_mobile and BuildConfig.MOBILE_TARGETS.has(target):
			mobile.append(target)
		else:
			unlisted.append(target)
	var reasons: PackedStringArray = PackedStringArray()
	if not mobile.is_empty():
		reasons.append("%s 是手機目標（--no-mobile 這次不建，手機目標有自己的建置）" % ", ".join(mobile))
	if not unlisted.is_empty():
		var listed: String = ", ".join(config.targets) if not config.targets.is_empty() else "空的"
		reasons.append("%s 不在 build.cfg 的 targets（targets：%s；--if-configured 只建有列的）" % [", ".join(unlisted), listed])
	return "；".join(reasons)


func _write_github_output(result: BuildPipeline.Result) -> void:
	var path: String = OS.get_environment("GITHUB_OUTPUT")
	if path.is_empty() or result.outputs.is_empty():
		return
	var file: FileAccess = FileAccess.open(path, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("[build_kit] 寫不進 GITHUB_OUTPUT：%s" % path)
		return
	file.seek_end()
	file.store_string(result.github_output())
	file.close()
