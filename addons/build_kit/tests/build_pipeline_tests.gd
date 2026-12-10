## BuildPipeline（check、test、build、GITHUB_OUTPUT）與 BuildTestVerdict（測試輸出判定）的測試。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_pipeline_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"


func _run() -> void:
	_test_verdict()
	_test_pipeline()
	_test_build()
	_test_desktop_templates()


func _test_verdict() -> void:
	print("[BuildTestVerdict]")
	var v: BuildTestVerdict = BuildTestVerdict.judge(0, "...\n12 / 12 通過\n")
	_check(v.ok and v.passed == 12 and v.total == 12, "「N / M 通過」全過 → 通過")
	_check(not BuildTestVerdict.judge(0, "11 / 12 通過").ok, "結束代碼 0 但 11 / 12 → 失敗")
	_check(not BuildTestVerdict.judge(0, "0 / 0 通過").ok, "0 項 → 失敗")
	_check(not BuildTestVerdict.judge(0, "").ok, "沒有輸出 → 失敗")
	_check(not BuildTestVerdict.judge(1, "5 / 5 通過").ok, "數量全過但結束代碼 1 → 失敗")
	v = BuildTestVerdict.judge(0, "SCRIPT ERROR: Invalid call\n5 / 5 通過")
	_check(not v.ok and v.reason.contains("Invalid call"), "輸出有腳本錯誤的標記 → 失敗，原因帶錯誤內容（標籤不能寫出那個字，否則測試總管會判這支測試失敗）")
	_check(not BuildTestVerdict.judge(0, "5 / 5 通過", true).ok, "逾時 → 失敗")
	_check(BuildTestVerdict.judge(0, "128 passed, 0 failed").ok and not BuildTestVerdict.judge(0, "127 passed, 1 failed").ok,
		"「N passed, M failed」")
	v = BuildTestVerdict.judge(0, "  通過  a.gd 3 / 3 項\n\n12 / 12 個測試套件通過（略過 13 個需要 GPU 的）\nRUN-ALL-TESTS: PASS 12/12")
	_check(v.ok and v.total == 12, "測試總管的 RUN-ALL-TESTS 行")
	_check(not BuildTestVerdict.judge(0, "RUN-ALL-TESTS: FAIL 11/12").ok, "測試總管 FAIL 11/12 → 失敗")
	var gut: String = "Totals\n------\nScripts              4\nTests                9\nPassing Tests        7\nRisky/Pending        2\nAsserts             30\n---- 2 pending/risky tests. ----"
	_check(BuildTestVerdict.judge(0, gut).ok, "GUT：Risky／Pending 不算失敗（和 GUT 一樣）")
	gut = "Tests                9\n[0mPassing Tests        8\nFailing Tests        1[0m\n---- 1 failing tests ----"
	v = BuildTestVerdict.judge(0, gut)
	_check(not v.ok and v.passed == 8 and v.total == 9, "GUT：Failing Tests 1（含 ANSI 色碼）→ 8 / 9 失敗")
	_check(not BuildTestVerdict.judge(0, "Nothing was run.\nTests                0").ok, "GUT：沒有跑任何測試 → 失敗")
	_test_verdict_skipped_gut_scripts()


func _test_verdict_skipped_gut_scripts() -> void:
	const GUT_PASSED: String = "Totals\n------\nWarnings              1\n\nScripts               1\nTests                 1\nPassing Tests         1\nAsserts               1\n\n\u001b[32m---- All tests passed! ----\n\u001b[0m"
	const NOT_GUT_TEST: String = "\u001b[33m[GUT WARNING]:  \u001b[0mIgnoring script res://tests/test_node.gd because it does not extend GutTest\n"
	var v: BuildTestVerdict = BuildTestVerdict.judge(0, NOT_GUT_TEST + GUT_PASSED)
	_check(not v.ok and v.reason.contains("res://tests/test_node.gd"), "GUT 略過沒繼承 GutTest 的測試檔 → 失敗，原因列出檔案")
	var parse_failed: String = ""
	for path: String in ["res://tests/test_a.gd", "res://tests/sub/test_b.gd"]:
		parse_failed += "ERROR: Failed to load script \"%s\" with error \"Parse error\".\n" % path
		parse_failed += "\u001b[33m[GUT WARNING]:  \u001b[0mIgnoring script %s because it does not extend GutTest\n" % path
	v = BuildTestVerdict.judge(0, parse_failed + GUT_PASSED)
	_check(not v.ok and v.reason.contains("res://tests/test_a.gd") and v.reason.contains("res://tests/sub/test_b.gd"),
		"兩支有語法錯誤的測試檔被略過 → 失敗，原因列出兩支")
	v = BuildTestVerdict.judge(0, parse_failed.replace("\n", "\r\n") + GUT_PASSED)
	_check(not v.reason.contains("\r") and v.reason.contains("res://tests/sub/test_b.gd"), "Windows 換行（CRLF）：原因是一行，不夾 CR")
	v = BuildTestVerdict.judge(1, NOT_GUT_TEST + GUT_PASSED)
	_check(not v.ok and v.reason.contains("res://tests/test_node.gd"), "結束代碼非 0 時，原因也列出被略過的測試檔")
	_check(BuildTestVerdict.judge(0, GUT_PASSED).ok, "GUT 全過、沒有略過的測試檔 → 通過")


func _test_check_workflow_switch() -> void:
	var workflow: String = _dir.path_join(".github/workflows/build_kit.yml")
	_write(workflow, FileAccess.get_file_as_string(BuildInstaller.TEMPLATES + "ci.yml"))
	var result: BuildPipeline.Result = BuildPipeline.new(_config({"run_on_main_push": "false"})).check()
	_check(not result.ok and "\n".join(result.lines).contains("run_on_main_push") and "\n".join(result.lines).contains("--workflow"),
		"check：build.cfg 關掉推上 main 的 CI、workflow 卻還會跑 → 失敗，說明怎麼重新產生")
	result = BuildPipeline.new(_config({"run_on_main_push": "false", "targets": "PackedStringArray(\"web\", \"mac\")"})).check()
	_check("\n".join(result.lines).contains("「mac」") and "\n".join(result.lines).contains("run_on_main_push"),
		"check：設定還有別的問題時，workflow 不一致也一起列出")
	BuildInstaller.install_workflow(_dir)
	_check(BuildPipeline.new(_config({"run_on_main_push": "false"})).check().ok, "check：重新產生 workflow 後一致 → 通過")
	result = BuildPipeline.new(_config()).check()
	_check(not result.ok and "\n".join(result.lines).contains("run_on_main_push"), "check：反過來（build.cfg 要跑、workflow 不跑）也算不一致")
	_write(workflow, FileAccess.get_file_as_string(BuildInstaller.TEMPLATES + "ci.yml").replace("\n", "\r\n"))
	_check(BuildPipeline.new(_config()).check().ok, "check：workflow 是 CRLF 換行（Windows 的 git）也認得推上 main 會跑")
	DirAccess.remove_absolute(workflow)
	_check(BuildPipeline.new(_config()).check().ok, "check：沒有 workflow（不用 CI 的專案）不檢查")


func _test_pipeline() -> void:
	print("[BuildPipeline]")
	_write(_dir.path_join("export_presets.cfg"), PRESETS)
	var config: BuildConfig = _config()
	var result: BuildPipeline.Result = BuildPipeline.new(config).check()
	_check(result.ok, "check：設定、preset、Godot 版本都對：%s" % result.lines)
	_check(BuildPipeline.new(config).check(PackedStringArray(["macos"])).ok, "check：macos 是桌面平台，任何機器都不略過")
	result = BuildPipeline.new(config).check(PackedStringArray(["web", "linux"]))
	_check(not result.ok and "\n".join(result.lines).contains("「linux」"), "check：不認得的平台")
	var pipeline := BuildPipeline.new(config)
	pipeline.toolchains = {"android": _android_machine({"export/android/android_sdk_path": ""}), "ios": _ios_machine("Windows")}
	result = pipeline.check(PackedStringArray(["android"]), true)
	_check(not result.ok and "\n".join(result.lines).contains("Android SDK"), "check：android 缺 SDK 時失敗並說明原因")
	_check(pipeline.check(PackedStringArray(["web"])).ok, "check：沒有要建 android 就不檢查 Android 工具鏈")
	result = pipeline.check(PackedStringArray(["ios"]), true)
	_check(not result.ok and "\n".join(result.lines).contains("iOS 建置機"), "check：在 Windows 上指定建 ios → 明確拒絕")
	pipeline = BuildPipeline.new(_config({"targets": "PackedStringArray(\"web\", \"ios\")"}))
	pipeline.toolchains = {"ios": _ios_machine("Windows")}
	result = pipeline.check()
	_check(result.ok and "\n".join(result.lines).contains("略過 ios"), "check：build.cfg 有 ios、但沒指定平台 → 這台機器建不了的略過並提示（不讓 Windows、CI 的預設建置一直失敗）")
	pipeline = BuildPipeline.new(_config({"targets": "PackedStringArray(\"ios\")"}))
	pipeline.toolchains = {"ios": _ios_machine("Windows")}
	result = pipeline.check()
	_check(result.ok and "\n".join(result.lines).contains("略過 ios") and "\n".join(result.lines).contains("只檢查了設定"),
		"check：全部平台都略過（這台機器建不了）→ 只檢查設定、結果 ok，並說沒有平台可建：%s" % "\n".join(result.lines))
	result = pipeline.build(PackedStringArray(), false, false)
	_check(not result.ok and "\n".join(result.lines).contains("沒有可以在這台機器上建的平台"), "build：全部平台都略過 → 失敗（沒有產物不算建好）")
	pipeline = BuildPipeline.new(_config({"targets": "PackedStringArray(\"android\", \"ios\")"}))
	pipeline.toolchains = {"android": _android_machine(), "ios": _ios_machine("Windows")}
	result = pipeline.check()
	_check(result.ok and "\n".join(result.lines).contains("略過 android") and "\n".join(result.lines).contains("略過 ios"),
		"check：只有手機目標、release 沒設 keystore、在 Windows（MobileTest）→ 兩個都略過、結果 ok：%s" % "\n".join(result.lines))
	pipeline = BuildPipeline.new(_config({"targets": "PackedStringArray(\"web\", \"android\")"}))
	pipeline.toolchains = {"android": _android_machine(), "ios": _ios_machine("Windows")}
	result = pipeline.check()
	var lines: String = "\n".join(result.lines)
	_check(result.ok and lines.contains("略過 android") and lines.contains("GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD"),
		"check：build.cfg 有 android、沒指定平台、release 沒設 keystore → 略過 android 並說明，結果 ok：%s" % lines)
	result = pipeline.check(PackedStringArray(["android"]))
	_check(not result.ok and "\n".join(result.lines).contains("GODOT_ANDROID_KEYSTORE_RELEASE_PATH"),
		"check：明確指定 android 的 release、沒設 keystore → 照舊失敗（要上架時不能默默沒產物）")
	_check(not "\n".join(pipeline.check(PackedStringArray(), true).lines).contains("略過 android"), "check：debug 不需要 release keystore → 不略過 android")
	result = BuildPipeline.new(_config({"godot_version": "\"4.7-stable\""})).check()
	_check(not result.ok and "\n".join(result.lines).contains("4.7-stable"), "check：正在跑的 Godot 和 build.cfg 不同")
	_test_check_workflow_switch()
	result = BuildPipeline.new(_config({"godot_version": "\"4.7-stable\""})).build()
	_check(not result.ok and not FileAccess.file_exists(_dir.path_join(BuildPresets.BACKUP)), "build：檢查沒過就不動任何檔案")
	config = _config()
	_write(_dir.path_join(BuildPresets.BACKUP), PRESETS)
	_write(_dir.path_join("export_presets.cfg"), PRESETS.replace("exclude_filter=\"\"", "exclude_filter=\"dirty\""))
	result = BuildPipeline.new(config).check()
	_check(FileAccess.get_file_as_string(_dir.path_join("export_presets.cfg")) == PRESETS and "\n".join(result.lines).contains("沒有正常結束"),
		"上次建置被強制結束：開始時自動還原 export_presets.cfg")
	config = BuildConfig.load_from()                 # 測試要在真的 Godot 專案裡跑：用這個專案的 build.cfg，只換測試參數
	config.test_args = PackedStringArray(["-s", FIXTURE + "exit_with.gd", "--", "1"])
	result = BuildPipeline.new(config).test()
	_check(not result.ok and "\n".join(result.lines).contains("測試失敗"), "test：失敗回報")
	config.test_args = PackedStringArray(["-s", FIXTURE + "exit_with.gd", "--", "0", "3 / 3 通過"])
	_check(BuildPipeline.new(config).test().ok, "test：結束代碼 0 而且 3 / 3 → 通過")
	config.test_args = PackedStringArray(["-s", FIXTURE + "exit_with.gd", "--", "0"])
	result = BuildPipeline.new(config).test()
	_check(not result.ok and "\n".join(result.lines).contains("沒有測試結果"), "test：結束代碼 0 但沒印出測試數量 → 失敗")
	config.test_args = PackedStringArray(["-s", FIXTURE + "exit_with.gd", "--", "env:LOC_TEST"])
	config.test_env = {"LOC_TEST": "7"}
	_check(not BuildPipeline.new(config).test().ok and OS.get_environment("LOC_TEST").is_empty(), "test：[test_env] 傳給測試（結束代碼 7），之後清掉")
	config.test_env = {}
	config.test_args = PackedStringArray(["-s", FIXTURE + "exit_with.gd", "--", "1", "中文輸出：第二項失敗"])
	result = BuildPipeline.new(config).test()
	_check(not result.ok and result.lines.has("    中文輸出：第二項失敗"), "test：失敗時印出的測試輸出，中文照原樣（Windows 不變亂碼）：%s" % result.lines)
	config.test_args = PackedStringArray(["-s", "res://tests/run.gd"])
	config.test_timeout = 42.0
	var pipeline_with_fake := BuildPipeline.new(config)
	var fake := FakeProcess.new().reply("--headless", ["5 / 5 通過"])
	pipeline_with_fake.runner = fake
	_check(pipeline_with_fake.test().ok and fake.count("--headless --path") == 1 and fake.calls[0].ends_with("-s res://tests/run.gd") and fake.timeouts[0] == 42.0,
		"test：子程序經過可以換掉的 runner，逾時是 build.cfg 的 test_timeout：%s %s" % [fake.calls, fake.timeouts])
	pipeline_with_fake.runner = FakeProcess.new().reply("--headless", [BuildProcess.Outcome.new(-1, "2 / 5 通過
godot 超過 42 秒沒有結束（逾時），已砍掉程序", true)])
	result = pipeline_with_fake.test()
	_check(not result.ok and result.lines[-1].contains("逾時") and result.lines[-1].contains("test_timeout"),
		"test：測試卡住超過逾時 → 失敗、說明是逾時：%s" % result.lines[-1])
	var outputs := BuildPipeline.Result.new()
	outputs.outputs = {"version": "0.4.2", "release": true, "web_dir": "/b/web", "itch_pushes": ""}
	_check(outputs.github_output() == "version=0.4.2\nrelease=true\nweb_dir=/b/web\nitch_pushes=\n", "GITHUB_OUTPUT 的格式（ci.yml 依賴這些 key）")
	outputs.outputs = {"itch_pushes": "/b/web\tme/game:html5\n/b/m.zip\tme/game:mac", "dir": "/b"}
	_check(outputs.github_output() == "itch_pushes<<BUILD_KIT_EOF\n/b/web\tme/game:html5\n/b/m.zip\tme/game:mac\nBUILD_KIT_EOF\ndir=/b\n",
		"GITHUB_OUTPUT：多行的值用 <<分隔字串 的格式：%s" % outputs.github_output().c_escape())
	pipeline_with_fake.runner = FakeProcess.new().reply("--headless", ["5 / 5 通過"])
	result = pipeline_with_fake.test()
	_check(result.outputs.get("android") == false and result.outputs.get("android_sdk_packages") == " ".join(config.android_sdk_packages),
		"test：結果帶著 CI 要的設定（CI 的 test job 由它決定要不要建 android、裝哪些 SDK 套件）：%s" % result.outputs)


## 假的 Godot 匯出：在 args 最後的路徑旁邊產生那個平台匯出會有的檔案。
func _fake_export(args: PackedStringArray) -> BuildProcess.Outcome:
	var target_path: String = args[args.size() - 1]
	var dir: String = target_path.get_base_dir()
	match target_path.get_extension():
		"html":
			for file: String in BuildPipeline.EXPECTED["web"]:
				_write(dir.path_join(file), file)
		"exe":
			_write(target_path, "exe")
			_write(target_path.get_basename() + ".pck", "pck")
		"zip":
			var packer := ZIPPacker.new()
			packer.open(target_path)
			packer.start_file("Demo.app/Contents/MacOS/Demo")
			packer.write_file("mach-o".to_utf8_buffer())
			packer.close_file()
			packer.close()
		"apk":
			_write(target_path, "apk")
		"ipa":
			_write(dir.path_join("Demo.xcodeproj/project.pbxproj"), "pbxproj")
			_write(dir.path_join("Demo/Demo-Info.plist"), "plist")
	return BuildProcess.Outcome.new(0, "匯出 %s" % target_path.get_file())


func _zip_files(zip_path: String) -> PackedStringArray:
	var reader := ZIPReader.new()
	if reader.open(zip_path) != OK:
		return PackedStringArray()
	var files: PackedStringArray = PackedStringArray(Array(reader.get_files()).filter(
		func(file: String) -> bool: return not file.ends_with("/")))
	reader.close()
	files.sort()
	return files


## 一個可以建五個目標的專案（preset、ETC2/ASTC、bundle 檔）的 build.cfg。
func _build_config() -> BuildConfig:
	_write(_dir.path_join("export_presets.cfg"), PRESETS)
	_write(_dir.path_join("project.godot"), PROJECT_GODOT)
	_write(_dir.path_join("CHANGELOG.md"), "changes")
	return _config({"targets": "PackedStringArray(\"web\", \"windows\", \"macos\", \"android\", \"ios\")",
		"bundle": "PackedStringArray(\"CHANGELOG.md\")"})


## 假的工具鏈（android 用 debug keystore、ios 在 Mac 上）與假的匯出。
func _build_pipeline(fake: FakeProcess, config: BuildConfig = _build_config()) -> BuildPipeline:
	var pipeline := BuildPipeline.new(config)
	pipeline.toolchains = {"android": _android_machine(), "ios": _ios_machine("macOS")}
	pipeline.runner = fake
	return pipeline


func _test_build() -> void:
	print("[BuildPipeline.build]")
	var fake := FakeProcess.new().reply("--headless --path", [_fake_export])
	var config: BuildConfig = _build_config()
	config.export_timeout = 1234.0
	var pipeline: BuildPipeline = _build_pipeline(fake, config)
	var result: BuildPipeline.Result = pipeline.build(PackedStringArray(), true, false)
	var out: Dictionary = result.outputs
	var version: String = String(out.get("version_file", ""))
	var lines: String = "\n".join(result.lines)
	_check(result.ok and fake.count("--headless --path") == 5, "build：五個目標都經過 runner 匯出：%s" % result.lines[-1])
	_check(Array(fake.timeouts) == [1234.0, 1234.0, 1234.0, 1234.0, 1234.0] and fake.calls[0].contains("--export-debug Web "),
		"build：匯出的逾時是 build.cfg 的 export_timeout、debug 用 --export-debug：%s %s" % [fake.timeouts, fake.calls])
	_check(String(out.get("web_zip", "")).ends_with("Demo-%s-web.zip" % version)
		and _zip_files(out["web_zip"]) == PackedStringArray(["index.html", "index.pck", "index.wasm"]),
		"web：<name>-<版本>-web.zip，只有匯出的檔案（不放 bundle）：%s" % _zip_files(out.get("web_zip", "")))
	_check(_zip_files(out.get("windows_zip", "")) == PackedStringArray(["CHANGELOG.md", "Demo.exe", "Demo.pck"]),
		"windows：zip 有 exe、pck 與 bundle：%s" % _zip_files(out.get("windows_zip", "")))
	_check(String(out.get("macos_zip", "")).ends_with("Demo-%s-macos.zip" % version)
		and _zip_files(out["macos_zip"]) == PackedStringArray(["CHANGELOG.md", "Demo.app/Contents/MacOS/Demo"])
		and String(out.get("macos_app_zip", "")).ends_with("macos/Demo.zip"),
		"macos：複製 Godot 的 zip 再補 bundle：%s" % _zip_files(out.get("macos_zip", "")))
	_check(String(out.get("android_apk", "")).ends_with("android/Demo-%s-android.apk" % version) and not out.has("android_zip"),
		"android：產物是 APK 本身、不再壓縮：%s" % out.get("android_apk", ""))
	_check(_zip_files(out.get("ios_zip", "")) == PackedStringArray(["Demo.xcodeproj/project.pbxproj", "Demo/Demo-Info.plist"]),
		"ios：Xcode 專案壓成 zip：%s" % _zip_files(out.get("ios_zip", "")))
	_check(out.get("itch_pushes") == "" and String(out.get("dir", "")).ends_with(version + "-debug")
		and FileAccess.file_exists(String(out.get("dir", "")).path_join("build_info.json")),
		"outputs：沒有 [itch] target 就不推 itch、輸出資料夾（debug 加 -debug）、build_info.json")
	_check(FileAccess.get_file_as_string(_dir.path_join("export_presets.cfg")) == PRESETS
		and not FileAccess.file_exists(BuildInfo.GENERATED_PATH), "build 之後還原 export_presets.cfg、刪掉建置資訊檔")

	config = _build_config()
	config.itch_target = "me/demo"
	config.itch_channels["windows"] = ""
	config.itch_channels["android"] = "android"
	result = _build_pipeline(FakeProcess.new().reply("--headless --path", [_fake_export]), config).build(PackedStringArray(), true, false)
	out = result.outputs
	_check(out.get("itch_pushes") == "%s\tme/demo:html5\n%s\tme/demo:mac" % [out.get("web_dir"), out.get("macos_zip")],
		"itch：每行「路徑<Tab>user/game:channel」，web 推資料夾、macos 推打包好的 zip、channel 空的不推、手機目標不推：%s" % String(out.get("itch_pushes", "")).c_escape())

	fake = FakeProcess.new().reply("--headless --path", [_fake_export])
	result = _build_pipeline(fake).build(PackedStringArray(), false, false)
	_check(result.ok and fake.count("--headless --path") == 4 and not result.outputs.has("android_apk")
		and "\n".join(result.lines).contains("略過 android"),
		"build：release、沒設 keystore、沒指定平台 → 略過 android，其他四個照建：%s" % result.lines[-1])

	fake = FakeProcess.new().reply("--headless --path", [[0, "第一行\n找不到匯出模板"]])
	result = _build_pipeline(fake).build(PackedStringArray(["web"]), false, false)
	lines = "\n".join(result.lines)
	_check(not result.ok and lines.contains("少了 index.html") and result.lines.has("    找不到匯出模板"),
		"匯出結束代碼 0 但檔案沒產生 → 失敗，說少了什麼、印出 Godot 的輸出（中文照原樣）：%s" % lines)
	fake = FakeProcess.new().reply("--headless --path", [BuildProcess.Outcome.new(-1, "godot 超過 1800 秒沒有結束（逾時），已砍掉程序", true)])
	result = _build_pipeline(fake).build(PackedStringArray(["windows"]), false, false)
	_check(not result.ok and result.lines[-1].contains("export_timeout") and result.lines[-1].contains("1800"),
		"匯出卡住超過逾時 → 失敗、說明是 export_timeout：%s" % result.lines[-1])


func _test_desktop_templates() -> void:
	print("[匯出模板]")
	_write(_dir.path_join("export_presets.cfg"), PRESETS)
	var templates: String = _dir.path_join("templates")
	for file: String in ["web_nothreads_release.zip", "windows_release_x86_64.exe"]:
		_write(templates.path_join(file), "x")
	var pipeline := BuildPipeline.new(_config({"targets": "PackedStringArray(\"web\", \"windows\", \"macos\")"}))
	pipeline.templates_dir = templates
	var result: BuildPipeline.Result = pipeline.check()
	var lines: String = "\n".join(result.lines)
	_check(result.ok and lines.contains("略過 macos") and lines.contains("macos.zip") and not lines.contains("略過 web") and not lines.contains("略過 windows"),
		"沒指定平台、這台缺 macos 的匯出模板 → 略過 macos 並說缺哪個檔，其他照建：%s" % lines)
	result = pipeline.check(PackedStringArray(["macos"]))
	lines = "\n".join(result.lines)
	_check(not result.ok and lines.contains("macos.zip") and lines.contains("-Target"),
		"指定建 macos、這台沒有模板 → 一開始就失敗，說缺哪個檔、提示用 -Target 建別的：%s" % lines)
	_check(pipeline.check(PackedStringArray(["web", "windows"])).ok, "指定的平台模板都在 → 通過")
	pipeline.skip_missing_templates = false
	result = pipeline.check()
	_check(not result.ok and "\n".join(result.lines).contains("macos.zip"), "CI（不略過缺模板的平台）：沒指定平台也失敗，不會默默少建一個平台")
	_write(templates.path_join("macos.zip"), "x")
	result = pipeline.check()
	_check(result.ok and not "\n".join(result.lines).contains("略過"), "三個平台的模板都在 → 一個都不略過")
	pipeline = BuildPipeline.new(_config({"targets": "PackedStringArray(\"web\", \"windows\", \"macos\")"}))
	pipeline.templates_dir = _dir.path_join("no_templates")
	result = pipeline.build(PackedStringArray(), false, false)
	lines = "\n".join(result.lines)
	_check(not result.ok and lines.contains("略過 web") and lines.contains("沒有可以在這台機器上建的平台"),
		"全部都沒有模板 → 全部略過、建置失敗（沒有產物不算建好）：%s" % lines)
