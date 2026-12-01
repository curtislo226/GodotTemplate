## BuildPipeline（check、test、GITHUB_OUTPUT）與 BuildTestVerdict（測試輸出判定）的測試。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_pipeline_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"


func _run() -> void:
	_test_verdict()
	_test_pipeline()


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
	_check(not result.ok and "\n".join(result.lines).contains("沒有"), "check：略過之後沒有平台可以建 → 失敗")
	result = BuildPipeline.new(_config({"godot_version": "\"4.7-stable\""})).check()
	_check(not result.ok and "\n".join(result.lines).contains("4.7-stable"), "check：正在跑的 Godot 和 build.cfg 不同")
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
	outputs.outputs = {"version": "0.4.2", "release": true, "web_dir": "/b/web", "itch_web": ""}
	_check(outputs.github_output() == "version=0.4.2\nrelease=true\nweb_dir=/b/web\nitch_web=\n", "GITHUB_OUTPUT 的格式（ci.yml 依賴這些 key）")
