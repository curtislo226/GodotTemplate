## BuildDevice（Android 裝置測試：步驟、選裝置、adb 流程、logcat 判定）與真的 BuildProcess（子行程、逾時）的測試。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_device_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"


## capture_kit README「畫面快照的格式」的範例，前面加上 logcat 的前綴（契約：用「包含」找）
const SNAPSHOT: String = """12-01 10:00:00.000  4321  4350 I godot   : UI-SNAPSHOT: Title 1080×2400
12-01 10:00:00.001  4321  4350 I godot   : StartButton  "開始"  [312,880 96×48]  disabled=false
12-01 10:00:00.002  4321  4350 I godot   : score: 3
12-01 10:00:00.003  4321  4350 I godot   : UI-SNAPSHOT-END 1
"""


func _run() -> void:
	_test_device()
	_test_tap_node()
	_test_runner()


func _test_device() -> void:
	print("[BuildDevice]")
	var steps: PackedStringArray = PackedStringArray(["clear_data", "launch", "wait:3", "wait_log:通過,30", "force_stop", "launch", "wait:2.5",
		"tap:0.8,0.3", "swipe:0.7,0.3,0.9,0.5", "swipe:0,0,1,1,800", "home", "launch"])
	_check(BuildDevice.step_problems(steps).is_empty(), "每種步驟都認得、參數格式對：%s" % BuildDevice.step_problems(steps))
	var all: String = "\n".join(BuildDevice.step_problems(PackedStringArray(["launch", "reboot"])))
	_check(all.contains("「reboot」") and all.contains("force_stop"), "不認得的步驟名稱 → 指出哪一個、列出認得的")
	var bad: PackedStringArray = PackedStringArray(["wait", "wait:0", "wait:abc", "tap:1.5,0.2", "swipe:0,0,1", "home:3", "swipe:0,0,1,1,0",
		"wait_log:通過", "wait_log:,10", "wait_log:通過,0"])
	_check(BuildDevice.step_problems(bad).size() == bad.size(),
		"參數錯（wait 沒秒數、0 秒、不是數字、座標超出 0–1、swipe 少座標、不收參數的步驟帶參數、0 毫秒、wait_log 少秒數或文字）每個都指出來")
	_check(not BuildDevice.step_problems(PackedStringArray()).is_empty(), "步驟是空的 → 問題")
	var config: BuildConfig = _config({"steps": "PackedStringArray(\"launch\", \"jump\", \"tap_node:\")", "launch_args": "PackedStringArray(\"--a b\")"})
	all = "\n".join(config.problems())
	_check(all.contains("「jump」") and all.contains("「tap_node:」") and all.contains("launch_args"), "build.cfg 的 [device_test]：錯的步驟名稱、tap_node 沒有名稱、有空白的啟動參數 → 設定問題（-Check 就擋下、不會建完才發現）")
	config = _config()
	_check(config.device_steps == BuildDevice.DEFAULT_STEPS and config.device_timeout == 60.0 and config.device_launch_args.is_empty(),
		"樣板的 [device_test]：launch、wait:5，等 60 秒")

	var started := FakeProcess.new()
	BuildDevice.new("adb", "com.x", started).pick()
	_check(started.calls.size() >= 2 and started.calls[0] == "daemon start-server" and started.calls[1] == "devices",
		"選裝置前先用 start_daemon 帶起 adb server（之後的 adb 呼叫不會變成常駐服務的父程序）：%s" % [started.calls])
	var device := BuildDevice.new("adb", "com.x", FakeProcess.new([], "List of devices attached\n\n"))
	var error: String = device.pick()
	_check(error.contains("沒有開著的") and error.contains("sop/mobile_export"), "沒有裝置 → 明確失敗並指向 SOP")
	device = BuildDevice.new("adb", "com.x", FakeProcess.new([], "* daemon started successfully\nList of devices attached\nemulator-5554\toffline\n"))
	_check(device.pick().contains("offline") and device.serial.is_empty() and (device.runner as FakeProcess).clock >= BuildDevice.OFFLINE_WAIT,
		"裝置一直 offline → 等 %d 秒後失敗並說明怎麼辦，不選它" % BuildDevice.OFFLINE_WAIT)
	var reconnecting := FakeProcess.new().reply("devices", ["List of devices attached
emulator-5554	offline
",
		"List of devices attached
emulator-5554	authorizing
", "List of devices attached
emulator-5554	device
"])
	device = BuildDevice.new("adb", "com.x", reconnecting)
	_check(device.pick().is_empty() and device.serial == "emulator-5554", "裝置暫時 offline → authorizing（adb server 被重啟）→ 等它變成 device 再選")
	device = BuildDevice.new("adb", "com.x", FakeProcess.new([], "List of devices attached\nemulator-5554\tdevice\nR58M\tdevice\n"))
	_check(device.pick().contains("-Device"), "有兩台、沒指定 → 要用 -Device 指定")
	_check(device.pick("R58M").is_empty() and device.serial == "R58M", "指定 serial → 用那一台")
	_check(device.pick("emulator-5556").contains("找不到裝置"), "指定的裝置不在 adb devices 裡")

	var adb := FakeProcess.new()
	var pipeline: BuildPipeline = _device_pipeline(adb)
	DirAccess.remove_absolute(_dir.path_join("android/sdk/platform-tools/adb"))
	var apk: String = _dir.path_join("Demo-android.apk")
	_write(apk, "apk")
	var result: BuildPipeline.Result = pipeline.device_test(apk)
	all = "\n".join(result.lines)
	_check(not result.ok and all.contains("找不到 adb") and all.contains("sop/mobile_export") and adb.calls.is_empty(),
		"找不到 adb（SDK 裡沒有 platform-tools）→ 明確失敗並指向 SOP，不呼叫 adb")

	adb = FakeProcess.new(["[checklist] PASS 一項\n8 / 8 通過\n[checklist] PERF fps=60.0"])
	steps.remove_at(steps.find("wait_log:通過,30"))   # wait_log 另外測（要會變的 logcat）
	pipeline = _device_pipeline(adb, {"steps": "PackedStringArray(\"%s\")" % "\", \"".join(steps), "launch_args": "PackedStringArray(\"--checklist-auto\")"})
	result = pipeline.device_test(apk)
	_check(result.ok and result.outputs.get("device_passed") == 8 and result.outputs.get("device_total") == 8 and result.outputs.get("device_serial") == "emulator-5554",
		"logcat 最後的數量行 8 / 8 → 通過：%s" % result.lines)
	var calls: String = "\n".join(adb.calls)
	_check(adb.calls.size() > 4 and adb.calls[0] == "daemon start-server" and adb.calls[1] == "devices" and adb.calls[2] == "install -r " + apk
		and adb.calls[3] == "logcat -c" and adb.calls[4] == "shell pm clear com.curtislo226.demo",
		"順序：帶起 adb server → 選裝置 → install -r → 清 logcat → 步驟（package 從 Android preset 的 package/unique_name）")
	_check(adb.count("shell am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p com.curtislo226.demo") == 3
		and adb.count("shell run-as com.curtislo226.demo sh -c 'mkdir -p files && rm -f files/build_kit_launch_args.txt && echo --checklist-auto >> files/build_kit_launch_args.txt'") == 3
		and calls.contains("shell am force-stop com.curtislo226.demo") and calls.contains("shell input keyevent KEYCODE_HOME"),
		"launch：先用 run-as 把啟動參數寫到 App 的 user://（Godot 的 Android 模板不收 intent 參數）再啟動；force_stop、home")
	_check(adb.calls[adb.calls.size() - 1] == "shell run-as com.curtislo226.demo rm -f files/build_kit_launch_args.txt",
		"測試結束時刪掉啟動參數檔（之後自己開 App 是完整清單）")
	_check(calls.contains("shell input tap 1920 324") and calls.contains("shell input swipe 1680 324 2160 540 300") and calls.contains("shell input swipe 0 0 2400 1080 800"),
		"tap／swipe 的比例換成目前方向的螢幕像素（橫向 2400×1080），swipe 預設 300 毫秒")
	_check(is_equal_approx(adb.clock, 5.5) and adb.count("logcat -d") == 1, "wait 照秒數等；一讀到全過就停（不等到逾時）")

	adb = FakeProcess.new(["舊的 1 / 2 通過
", "舊的 1 / 2 通過
[checklist] 開始
", "舊的 1 / 2 通過
[checklist] 開始
0 / 2 通過
", "2 / 2 通過"])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"launch\", \"wait_log:通過,30\")"}).device_test(apk)
	_check(result.ok and is_equal_approx(adb.clock, 1.0), "wait_log：只看 launch 之後新印的 log，印出「通過」就往下（慢的模擬器不用猜秒數）")
	adb = FakeProcess.new(["1 / 2 通過
"])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"launch\", \"wait_log:通過,10\")"}).device_test(apk)
	all = "
".join(result.lines)
	_check(not result.ok and all.contains("「wait_log:通過,10」") and adb.clock >= 10.0 and adb.clock <= 11.0, "wait_log：時間到還沒印出 → 失敗在那一步")
	_write(_dir.path_join("args.txt"), "--checklist-auto
--x=1
")
	_check(BuildDevice.received_launch_args(_dir.path_join("args.txt")) == PackedStringArray(["--checklist-auto", "--x=1"])
		and BuildDevice.received_launch_args(_dir.path_join("none.txt")).is_empty(), "App 這邊讀得到啟動參數；沒有檔案 = 沒有參數")

	adb = FakeProcess.new(["7 / 8 通過"])
	result = _device_pipeline(adb, {"timeout": "10", "steps": "PackedStringArray(\"launch\")"}).device_test(apk)
	all = "\n".join(result.lines)
	_check(not result.ok and all.contains("7 / 8") and result.outputs.get("device_passed") == 7, "數量行 7 / 8（N ≠ M）→ 失敗")
	_check(adb.clock >= 10.0 and adb.clock <= 10.0 + BuildDevice.POLL_SECONDS and all.contains("等了 10 秒"), "沒全過時讀到逾時就停（不會無限等），原因說等了幾秒")
	result = _device_pipeline(FakeProcess.new(["[checklist] 開始\n[checklist] PASS 一項"]), {"timeout": "4"}).device_test(apk)
	_check(not result.ok and "\n".join(result.lines).contains("沒有測試結果"), "logcat 沒有數量行 → 失敗")
	adb = FakeProcess.new(["3 / 8 通過", "3 / 8 通過\n5 / 8 通過", "5 / 8 通過\n8 / 8 通過"])
	result = _device_pipeline(adb, {"timeout": "2"}).device_test(apk)
	all = "\n".join(result.lines)
	_check(not result.ok and all.contains("等了 2 秒") and all.contains("5 / 8"), "逾時：時間到時還沒全過 → 失敗，用最後讀到的數量")
	adb = FakeProcess.new(["3 / 8 通過", "3 / 8 通過\n5 / 8 通過", "5 / 8 通過\n8 / 8 通過"])
	_check(_device_pipeline(adb, {"timeout": "30"}).device_test(apk).ok and adb.count("logcat -d") == 3, "還在跑（3 / 8 → 5 / 8 → 8 / 8）時繼續讀，全過就通過")
	adb = FakeProcess.new(["USER SCRIPT ERROR: Invalid call\n8 / 8 通過"])
	var verdict: BuildTestVerdict = BuildDevice.new("adb", "com.x", adb).wait_for_result(30.0)   # 不經過 pipeline：它會轉印 logcat，測試輸出就會有那個標記
	_check(not verdict.ok and verdict.reason.contains("Invalid call") and adb.count("logcat -d") == 1, "logcat 有腳本錯誤的標記 → 馬上失敗")
	adb = FakeProcess.new().reply("install", [[1, "adb: failed to install x.apk: INSTALL_FAILED_UPDATE_INCOMPATIBLE"]])
	result = _device_pipeline(adb).device_test(apk)
	_check(not result.ok and "\n".join(result.lines).contains("INSTALL_FAILED_UPDATE_INCOMPATIBLE") and adb.count("logcat") == 0, "adb install 失敗 → 失敗並帶 adb 的訊息，不跑步驟")
	adb = FakeProcess.new().reply("shell am start", ["Error: Activity not started, unable to resolve Intent"])
	result = _device_pipeline(adb).device_test(apk)
	_check(not result.ok and "\n".join(result.lines).contains("「launch」") and adb.count("logcat -d") == 0, "啟動不了（am start 印 Error、結束代碼卻是 0）→ 失敗在那一步")
	_check(not _device_pipeline(FakeProcess.new()).device_test(_dir.path_join("missing.apk")).ok, "APK 不存在 → 失敗")
	adb = FakeProcess.new().reply("install", [BuildProcess.Outcome.new(-1, "adb install 超過 120 秒沒有結束（逾時），已砍掉程序", true)])
	result = _device_pipeline(adb).device_test(apk)
	_check(not result.ok and "
".join(result.lines).contains("逾時") and "
".join(result.lines).contains(BuildToolchain.SOP),
		"adb 呼叫逾時 → 失敗並指向 SOP")
	adb = FakeProcess.new().reply("shell input keyevent", [[1, "adb.exe: device offline"], [0, ""]])
	adb.reply("devices", ["List of devices attached\nemulator-5554\tdevice\n", "List of devices attached\nemulator-5554\toffline\n",
		"List of devices attached\nemulator-5554\tdevice\n"])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"home\")"}).device_test(apk)
	_check(result.ok and adb.count("shell input keyevent") == 2 and adb.count("daemon start-server") == 2,
		"步驟中途 adb server 被重啟（device offline）→ 用 start_daemon 帶起 server、等裝置回來、重跑那個指令")


func _test_tap_node() -> void:
	print("[BuildDevice tap_node]")
	var nodes: Array[Dictionary] = BuildDevice.snapshot_nodes(SNAPSHOT)
	_check(nodes.size() == 1 and nodes[0].name == "StartButton" and nodes[0].rect == Rect2i(312, 880, 96, 48) and nodes[0].disabled == false,
		"畫面快照的格式（capture_kit 0.2.x 的契約，樣本照它 README 的範例、帶 logcat 前綴）→ 名稱、像素矩形、disabled；遊戲狀態行略過：%s" % [nodes])
	var later: String = SNAPSHOT + "UI-SNAPSHOT: Game 1080×2400\nPause  \"暫停 \\\"II\\\"\"  [0,0 100×50]  disabled=true\nUI-SNAPSHOT-END 1\nUI-SNAPSHOT: Game 1080×2400\nHalf  \"\"  [1,1 2×2]  disabled=false\n"
	nodes = BuildDevice.snapshot_nodes(later)
	_check(nodes.size() == 1 and nodes[0].name == "Pause" and nodes[0].disabled == true,
		"取最後一份印完的（印到一半的不算）；文字有跳脫的引號也認得：%s" % [nodes])
	_check(BuildDevice.snapshot_nodes("8 / 8 通過\n").is_empty(), "log 裡沒有快照 → 空的")

	_check(BuildDevice.step_problems(PackedStringArray(["tap_node:StartButton", "tap_node:@Button@15"])).is_empty(), "tap_node:<名稱> 認得")
	var bad: PackedStringArray = PackedStringArray(["tap_node", "tap_node:", "tap_node:  ", "tap_node:Start Button"])
	_check(BuildDevice.step_problems(bad).size() == bad.size(), "tap_node 沒有名稱、名稱有空白（快照裡的名稱沒有空白）→ -Check 擋下")

	var adb := FakeProcess.new(["", SNAPSHOT, SNAPSHOT + "8 / 8 通過"])
	var result: BuildPipeline.Result = _device_pipeline(adb, {"steps": "PackedStringArray(\"launch\", \"tap_node:StartButton\")"}).device_test(_apk())
	_check(result.ok and adb.count("shell input tap 360 904") == 1, "tap_node：從 launch 之後的最後一份快照找到節點 → 點矩形中心的像素（312+96/2, 880+48/2）：%s" % [adb.calls])
	adb = FakeProcess.new(["", SNAPSHOT])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"launch\", \"tap_node:Quit\")"}).device_test(_apk())
	var all: String = "\n".join(result.lines)
	_check(not result.ok and all.contains("「tap_node:Quit」") and all.contains("Quit") and all.contains("StartButton") and adb.count("shell input tap") == 0,
		"找不到節點 → 那一步失敗，說明快照裡有哪些節點，不點")
	adb = FakeProcess.new([SNAPSHOT, SNAPSHOT])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"launch\", \"tap_node:StartButton\")"}).device_test(_apk())
	all = "\n".join(result.lines)
	_check(not result.ok and all.contains("CapSnapshot") and all.contains("debug") and adb.count("shell input tap") == 0,
		"launch 之後還沒有快照（舊的那份不算）→ 失敗並說明：要掛 CapSnapshot autoload、用 debug 建置、啟動後先點一下")
	adb = FakeProcess.new(["", SNAPSHOT.replace("disabled=false", "disabled=true")])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"launch\", \"tap_node:StartButton\")"}).device_test(_apk())
	_check(not result.ok and "\n".join(result.lines).contains("disabled") and adb.count("shell input tap") == 0, "節點是 disabled → 失敗（點了也沒反應），不點")
	var twice: String = SNAPSHOT + SNAPSHOT.replace("UI-SNAPSHOT-END 1", "StartButton  \"開始\"  [0,0 10×10]  disabled=false\nUI-SNAPSHOT-END 2")
	adb = FakeProcess.new(["", twice])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"launch\", \"tap_node:StartButton\")"}).device_test(_apk())
	_check(not result.ok and "\n".join(result.lines).contains("2 個") and adb.count("shell input tap") == 0, "同名的節點有好幾個 → 失敗，要取唯一的名稱")


func _apk() -> String:
	var apk: String = _dir.path_join("Demo-android.apk")
	_write(apk, "apk")
	return apk


## 真的 BuildProcess（不是 FakeProcess）：在子行程（fixture/runner_probe.gd）裡跑，這裡自己有逾時保護——BuildProcess 卡住時砍掉子行程、判失敗。
func _test_runner() -> void:
	print("[BuildProcess]")
	var probe: Dictionary = _probe(["1200", "0", "60"], 90.0)
	_check(int(probe.get("code", -99)) == 3 and probe.get("stdout", false) and int(probe.get("length", 0)) > 1200 * 1000,
		"stderr 寫了 1.2 MB 再寫 stdout → 不會卡住、兩邊都收到、結束代碼照實回報：%s" % _probe_summary(probe))
	probe = _probe(["0", "30", "2"], 25.0)
	var tail: String = probe.get("tail", "")
	_check(int(probe.get("code", 0)) != 0 and probe.get("timed_out", false) and int(probe.get("msec", 99999)) < 15000 and tail.contains("逾時"),
		"超過逾時（2 秒）→ 砍掉程序、timed_out、輸出說明逾時：%s" % _probe_summary(probe))
	if OS.get_name() == "Windows":
		var seconds: float = _seconds_until_console_exits(FIXTURE + "daemon_probe.gd", 60.0)
		_check(seconds >= 0.0 and seconds < 10.0,
			"start_daemon 留下的常駐程序（例：adb server）不會讓 console 版 Godot 等到它結束才退出：%s" % ("%.1f 秒" % seconds if seconds >= 0.0 else "超過 60 秒"))
	else:
		print("  略過 start_daemon 的檢查（只有 Windows 的 console 版 Godot 會等子孫程序）")


## 用 console 版 Godot（build.ps1 用的那個）跑 script，回傳幾秒後結束；超過 limit 秒回傳 -1。
func _seconds_until_console_exits(script: String, limit: float) -> float:
	var console: String = OS.get_executable_path().get_basename().trim_suffix("_console") + "_console.exe"
	var pid: int = OS.create_process(console, PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", script]))
	var start: int = Time.get_ticks_msec()
	while OS.is_process_running(pid):
		if Time.get_ticks_msec() - start > int(limit * 1000.0):
			OS.kill(pid)
			return -1.0
		OS.delay_msec(50)
	return (Time.get_ticks_msec() - start) / 1000.0


## 跑 runner_probe.gd，回傳它印的 PROBE JSON；超過 limit 秒就砍掉，回傳 {"hung": true}。
func _probe(args: Array[String], limit: float) -> Dictionary:
	var full: PackedStringArray = PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", FIXTURE + "runner_probe.gd", "--"])
	full.append_array(PackedStringArray(args))
	var proc: Dictionary = OS.execute_with_pipe(OS.get_executable_path(), full, false)
	if proc.is_empty():
		return {"error": "無法啟動子行程"}
	var pid: int = proc.pid
	var bytes := PackedByteArray()
	var deadline: int = Time.get_ticks_msec() + int(limit * 1000.0)
	while OS.is_process_running(pid):
		bytes.append_array((proc.stdio as FileAccess).get_buffer(65536))
		bytes.append_array((proc.stderr as FileAccess).get_buffer(65536))
		if Time.get_ticks_msec() > deadline:
			OS.kill(pid)
			return {"hung": true, "limit": limit}
		OS.delay_msec(20)
	bytes.append_array((proc.stdio as FileAccess).get_buffer(1 << 20))
	for line: String in bytes.get_string_from_utf8().split("\n"):
		if line.begins_with("PROBE "):
			var parsed: Variant = JSON.parse_string(line.trim_prefix("PROBE "))
			if parsed is Dictionary:
				return parsed
	return {"error": "沒有 PROBE 行：" + bytes.get_string_from_utf8().right(300)}


func _probe_summary(probe: Dictionary) -> String:
	if probe.get("hung", false):
		return "卡住，%.0f 秒後砍掉" % float(probe.limit)
	if probe.has("error"):
		return String(probe.error).strip_edges()
	return "結束代碼 %d、%d 字、stdout %s、%d 毫秒、結尾「%s」" % [int(probe.code), int(probe.length), "有" if probe.stdout else "沒有",
		int(probe.msec), String(probe.tail).strip_edges().right(120)]
