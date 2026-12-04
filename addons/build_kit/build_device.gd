## 本機 Android 裝置測試：adb 安裝 APK、照 build.cfg 的 [device_test] steps 操作 App、讀 logcat 用 BuildTestVerdict 判定。
class_name BuildDevice
extends RefCounted

## 步驟名稱 → 說明（錯誤訊息用）；座標是螢幕的比例 0–1
const STEPS: Dictionary[String, String] = {
	"launch": "啟動 App（已在背景時是回到 App；有 launch_args 時先寫到 user://build_kit_launch_args.txt）",
	"wait": "wait:<秒>：等幾秒",
	"wait_log": "wait_log:<文字>,<最多秒>：等到 App 從上一次 launch 之後在 log 印出含這段文字的行（慢的模擬器用它代替固定秒數）",
	"force_stop": "強制結束 App（am force-stop）",
	"home": "按 Home 把 App 切到背景",
	"clear_data": "清掉 App 的資料（pm clear；等於第一次安裝）",
	"tap": "tap:<x>,<y>：點一下螢幕（比例 0–1）",
	"tap_node": "tap_node:<名稱>：點 launch 之後最後一份畫面快照裡這個節點的矩形中心（名稱沒有空白）",
	"swipe": "swipe:<x1>,<y1>,<x2>,<y2>[,<毫秒>]：拖曳（比例 0–1；預設 300 毫秒）",
}
## 畫面快照的格式是 capture_kit 的契約（它的 README「畫面快照的格式」）；build_kit 不依賴 capture_kit，自己解析
const SNAPSHOT_BEGIN: String = "UI-SNAPSHOT:"
const SNAPSHOT_END: String = "UI-SNAPSHOT-END"
const SNAPSHOT_NODE_LINE: String = "(\\S+)  \"((?:[^\"\\\\]|\\\\.)*)\"  \\[(-?\\d+),(-?\\d+) (\\d+)×(\\d+)\\]  disabled=(true|false)\\s*$"
const DEFAULT_STEPS: PackedStringArray = ["launch", "wait:5"]
const MAX_WAIT: float = 600.0
## 讀 logcat 的間隔（秒）
const POLL_SECONDS: float = 2.0
## 裝置在 TRANSIENT_STATES 時最多等幾秒
const OFFLINE_WAIT: float = 30.0
## adb server 重啟後短暫出現的狀態
const TRANSIENT_STATES: PackedStringArray = ["offline", "authorizing", "connecting"]
const LOG_TAG: String = "godot"
## launch_args 寫到 App 的這個檔案（user:// = Android 的 files/）
const LAUNCH_ARGS_FILE: String = "build_kit_launch_args.txt"
## 單次 adb 呼叫的逾時（秒）
const CALL_TIMEOUT: float = 120.0


var adb: String = ""
var package: String = ""
## pick() 選好的裝置
var serial: String = ""
## launch 步驟寫給 App 的啟動參數（App 用 received_launch_args() 讀）
var launch_args: PackedStringArray = PackedStringArray()
## adb 的執行、等待、時間（測試換成假的）
var runner: BuildProcess
## 最後一次讀到的 logcat（tag godot，只有訊息本身）
var log_text: String = ""
## 最後一次 _pick_once 看到的是暫時的狀態
var _transient: bool = false
## 最後一次 launch 之前 logcat 的內容（wait_log、tap_node 只看這之後新印的）
var _log_at_launch: String = ""
## 步驟裡有 wait_log、tap_node 時才在 launch 前讀 logcat
var _reads_log_since_launch: bool = false


func _init(adb_path: String, app_package: String, adb_runner: BuildProcess = null) -> void:
	adb = adb_path
	package = app_package
	runner = adb_runner if adb_runner != null else BuildProcess.new()


## App 這邊：裝置測試寫入的啟動參數（沒有檔案 = 空）。
static func received_launch_args(path: String = "user://" + LAUNCH_ARGS_FILE) -> PackedStringArray:
	if not FileAccess.file_exists(path):
		return PackedStringArray()
	return FileAccess.get_file_as_string(path).strip_edges().split("\n", false)


## 步驟序列的問題（空 = 都認得、參數都對）。
static func step_problems(steps: PackedStringArray) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if steps.is_empty():
		found.append("[device_test] steps 是空的（至少要有 launch）")
	for step: String in steps:
		var problem: String = _step_problem(step)
		if not problem.is_empty():
			found.append("[device_test] steps 的「%s」：%s" % [step, problem])
	return found


static func _step_problem(step: String) -> String:
	var name: String = step.get_slice(":", 0)
	var arg: String = step.substr(name.length() + 1) if step.contains(":") else ""
	if not STEPS.has(name):
		return "不認得的步驟（只有 %s）" % ", ".join(STEPS.keys())
	if name == "wait_log":
		var seconds: String = arg.get_slice(",", arg.get_slice_count(",") - 1)
		var text: String = arg.substr(0, arg.length() - seconds.length() - 1) if arg.contains(",") else ""
		if text.strip_edges().is_empty() or not seconds.is_valid_float() or seconds.to_float() <= 0.0 or seconds.to_float() > MAX_WAIT:
			return "要寫成 wait_log:<文字>,<最多秒>，0 < 秒 ≤ %d" % MAX_WAIT
		return ""
	if name == "tap_node":
		if arg.is_empty() or RegEx.create_from_string("\\s").search(arg) != null:
			return "要寫成 tap_node:<名稱>，名稱是畫面快照裡的節點名稱（沒有空白，Node 名稱的空白在快照裡是 _）"
		return ""
	var numbers: PackedFloat64Array = PackedFloat64Array()
	for part: String in arg.split(",", false):
		if not part.strip_edges().is_valid_float():
			return "參數「%s」不是數字（%s）" % [part, STEPS[name]]
		numbers.append(part.strip_edges().to_float())
	match name:
		"wait":
			if numbers.size() != 1 or numbers[0] <= 0.0 or numbers[0] > MAX_WAIT:
				return "要寫成 wait:<秒>，0 < 秒 ≤ %d" % MAX_WAIT
		"tap", "swipe":
			var wanted: int = 2 if name == "tap" else 4
			if numbers.size() != wanted and not (name == "swipe" and numbers.size() == 5):
				return STEPS[name]
			for i: int in wanted:
				if numbers[i] < 0.0 or numbers[i] > 1.0:
					return "座標是螢幕的比例，要在 0–1 之間（%s）" % STEPS[name]
			if numbers.size() == 5 and numbers[4] <= 0.0:
				return "毫秒要大於 0"
		_:
			if step.contains(":"):
				return "這個步驟沒有參數（%s）" % STEPS[name]
	return ""


## logcat 裡最後一份印完的畫面快照（capture_kit 的格式）的節點：[{name, rect: Rect2i, disabled}]；沒有時回傳 []。
static func snapshot_nodes(log: String) -> Array[Dictionary]:
	var lines: PackedStringArray = log.split("\n")
	var end: int = _last_line_containing(lines, SNAPSHOT_END, lines.size())
	var begin: int = _last_line_containing(lines, SNAPSHOT_BEGIN, end)
	var nodes: Array[Dictionary] = []
	if end < 0 or begin < 0:
		return nodes
	var pattern: RegEx = RegEx.create_from_string(SNAPSHOT_NODE_LINE)
	for i: int in range(begin + 1, end):
		var found: RegExMatch = pattern.search(lines[i].strip_edges(false, true))
		if found != null:
			nodes.append({
				"name": found.get_string(1),
				"rect": Rect2i(found.get_string(3).to_int(), found.get_string(4).to_int(), found.get_string(5).to_int(), found.get_string(6).to_int()),
				"disabled": found.get_string(7) == "true",
			})
	return nodes


static func _last_line_containing(lines: PackedStringArray, text: String, before: int) -> int:
	for i: int in range(before - 1, -1, -1):
		if lines[i].contains(text):
			return i
	return -1


## 啟動參數的問題：只收英數與 _ . = : / -（會經過 adb shell 與 sh -c）。
static func launch_arg_problems(args: PackedStringArray) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for arg: String in args:
		if RegEx.create_from_string("^[A-Za-z0-9_.=:/-]+$").search(arg) == null:
			found.append("[device_test] launch_args 的「%s」只能有英數與 _ . = : / -（例：--checklist-auto）" % arg)
	return found


## 選裝置（wanted 空 = 唯一一台開著的）；回傳錯誤說明，空 = 成功、serial 設好。暫時狀態時最多等 OFFLINE_WAIT 秒。
func pick(wanted: String = "") -> String:
	runner.start_daemon(adb, PackedStringArray(["start-server"]), CALL_TIMEOUT)
	var deadline: float = runner.now() + OFFLINE_WAIT
	_transient = false
	var error: String = _pick_once(wanted)
	while _transient and runner.now() < deadline:
		runner.sleep(POLL_SECONDS)
		_transient = false
		error = _pick_once(wanted)
	return error


func _pick_once(wanted: String) -> String:
	var result: BuildProcess.Outcome = _call(PackedStringArray(["devices"]))
	if result.code != 0:
		return "adb devices 失敗（結束代碼 %d）：%s" % [result.code, result.text.strip_edges()]
	var states: Dictionary[String, String] = {}
	for line: String in result.text.split("\n"):
		var parts: PackedStringArray = line.strip_edges().split("\t")
		if parts.size() == 2 and not line.begins_with("*"):
			states[parts[0]] = parts[1]
	var listed: String = ", ".join(PackedStringArray(states.keys().map(func(key: String) -> String: return "%s（%s）" % [key, states[key]])))
	if states.is_empty():
		return "沒有開著的 Android 裝置（adb devices 是空的）：先開模擬器（Android Studio → Device Manager，或 emulator -avd <名稱>），或接上手機並允許 USB 偵錯；見 %s「模擬器」" % BuildToolchain.SOP
	if wanted.is_empty():
		if states.size() > 1:
			return "有 %d 台裝置：%s。用 -Device <serial>（build.gd：--device=<serial>）指定一台" % [states.size(), listed]
		wanted = states.keys()[0]
	if not states.has(wanted):
		return "找不到裝置 %s（adb devices：%s）" % [wanted, listed]
	_transient = TRANSIENT_STATES.has(states[wanted])
	match states[wanted]:
		"device":
			serial = wanted
			return ""
		"offline":
			return "裝置 %s 等了 %d 秒還是 offline（adb server 被重啟、或模擬器還在開機）：adb wait-for-device 後再試；一直這樣就重開模擬器" % [wanted, roundi(OFFLINE_WAIT)]
		"unauthorized":
			return "裝置 %s 是 unauthorized：在手機上允許這台電腦的 USB 偵錯" % wanted
	return "裝置 %s 的狀態是 %s（要是 device%s）" % [wanted, states[wanted], "；等了 %d 秒" % roundi(OFFLINE_WAIT) if _transient else ""]


## adb install -r（保留 App 資料；要從頭來在步驟裡放 clear_data）。
func install(apk: String) -> String:
	var result: BuildProcess.Outcome = _adb(["install", "-r", apk])
	if result.code != 0 or not result.text.contains("Success"):
		return "adb install 失敗（結束代碼 %d）：%s" % [result.code, result.text.strip_edges().right(400)]
	return ""


## 清掉 logcat、照順序執行步驟（步驟先用 step_problems 檢查過）。錯誤時回傳說明，停在那一步。
func run_steps(steps: PackedStringArray, on_step: Callable = Callable()) -> String:
	_adb(["logcat", "-c"])
	_reads_log_since_launch = Array(steps).any(func(step: String) -> bool: return step.begins_with("wait_log:") or step.begins_with("tap_node:"))
	for step: String in steps:
		if on_step.is_valid():
			on_step.call(step)
		var error: String = _run_step(step)
		if not error.is_empty():
			return "步驟「%s」失敗：%s" % [step, error]
	return ""


## 刪掉寫給 App 的啟動參數檔。
func cleanup() -> void:
	if not launch_args.is_empty() and not serial.is_empty():
		_adb(["shell", "run-as %s rm -f files/%s" % [package, LAUNCH_ARGS_FILE]])


## 讀 logcat 直到測試全過、出現腳本錯誤或逾時（timeout 秒）。判定看最後出現的數量行。
func wait_for_result(timeout: float) -> BuildTestVerdict:
	var deadline: float = runner.now() + timeout
	while true:
		var result: BuildProcess.Outcome = _adb(["logcat", "-d", "-v", "raw", "-s", LOG_TAG])
		log_text = result.text.replace("\r", "")
		var verdict: BuildTestVerdict = BuildTestVerdict.judge(result.code, log_text)
		if verdict.ok or verdict.reason.begins_with("腳本出錯"):
			return verdict
		if runner.now() >= deadline:
			verdict.reason = "等了 %d 秒還沒通過：%s" % [roundi(timeout), verdict.reason]
			return verdict
		runner.sleep(POLL_SECONDS)
	return null


func _run_step(step: String) -> String:
	var name: String = step.get_slice(":", 0)
	var numbers: PackedFloat64Array = PackedFloat64Array()
	for part: String in step.substr(name.length() + 1).split(",", false):
		numbers.append(part.to_float())
	match name:
		"wait":
			runner.sleep(numbers[0])
			return ""
		"wait_log":
			var text_and_seconds: PackedStringArray = step.substr(name.length() + 1).rsplit(",", true, 1)
			var text: String = text_and_seconds[0]
			var seconds: float = text_and_seconds[1].to_float()
			var deadline: float = runner.now() + seconds
			while _new_log().count(text) == 0:
				if runner.now() >= deadline:
					return "等了 %d 秒，App 從上一次 launch 之後沒有在 log 印出「%s」" % [roundi(seconds), text]
				runner.sleep(1.0)
			return ""
		"launch":
			if _reads_log_since_launch:
				_log_at_launch = _read_log()
			if not launch_args.is_empty():
				var write: String = _write_launch_args()
				if not write.is_empty():
					return "寫不進啟動參數檔（run-as 只能用在 debug 建置）：" + write
			return _expect(_adb(["shell", "am", "start", "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", "-p", package]), "", "Error")
		"force_stop":
			return _expect(_adb(["shell", "am", "force-stop", package]))
		"home":
			return _expect(_adb(["shell", "input", "keyevent", "KEYCODE_HOME"]))
		"clear_data":
			return _expect(_adb(["shell", "pm", "clear", package]), "Success")
		"tap", "swipe":
			var screen: Vector2i = _screen_size()
			if screen == Vector2i.ZERO:
				return "讀不到螢幕大小（adb shell dumpsys window displays 沒有 cur=寬x高）"
			var points: PackedStringArray = PackedStringArray()
			for i: int in (2 if name == "tap" else 4):
				points.append(str(roundi(numbers[i] * (screen.x if i % 2 == 0 else screen.y))))
			var args: PackedStringArray = PackedStringArray(["shell", "input", name])
			args.append_array(points)
			if name == "swipe":
				args.append(str(roundi(numbers[4])) if numbers.size() == 5 else "300")
			return _expect(_adb(args))
		"tap_node":
			return _tap_node(step.substr(name.length() + 1))
	return "不認得的步驟"


func _tap_node(node_name: String) -> String:
	var log: String = _new_log()
	if not log.contains(SNAPSHOT_END):
		return ("App 從上一次 launch 之後沒有印畫面快照（%s）：遊戲要掛 capture_kit 的 CapSnapshot autoload、用 debug 建置；"
			+ "capture_kit 0.3.0 以前啟動後不會自動印，前面先 tap 一下空白處再 wait:1（或升級 capture_kit）") % SNAPSHOT_BEGIN
	var nodes: Array[Dictionary] = snapshot_nodes(log)
	var matches: Array[Dictionary] = nodes.filter(func(node: Dictionary) -> bool: return node.name == node_name)
	if matches.is_empty():
		var names: PackedStringArray = PackedStringArray(nodes.map(func(node: Dictionary) -> String: return node.name))
		return "最後一份畫面快照裡沒有「%s」（有：%s）" % [node_name, ", ".join(names) if not names.is_empty() else "沒有節點"]
	if matches.size() > 1:
		return "最後一份畫面快照裡有 %d 個「%s」：在場景裡取唯一的名稱" % [matches.size(), node_name]
	if matches[0].disabled:
		return "「%s」是 disabled（點了也沒反應）" % node_name
	var center: Vector2i = (matches[0].rect as Rect2i).get_center()
	return _expect(_adb(["shell", "input", "tap", str(center.x), str(center.y)]))


## 啟動參數寫成 App 的檔案，不走 intent，見 ADR-0004
func _write_launch_args() -> String:
	# 雙引號經過 Windows 命令列與 adb shell 會被拆掉：只用單引號、一個參數一行 echo，見 ADR-0004
	var lines: PackedStringArray = PackedStringArray(["mkdir -p files", "rm -f files/" + LAUNCH_ARGS_FILE])
	for arg: String in launch_args:
		lines.append("echo %s >> files/%s" % [arg, LAUNCH_ARGS_FILE])
	return _expect(_adb(["shell", "run-as %s sh -c '%s'" % [package, " && ".join(lines)]]))


func _read_log() -> String:
	return String(_adb(["logcat", "-d", "-v", "raw", "-s", LOG_TAG]).text).replace("\r", "")


## 上一次 launch 之後新印的 log
func _new_log() -> String:
	var text: String = _read_log()
	return text.substr(_log_at_launch.length()) if text.begins_with(_log_at_launch) else text


## 目前方向的螢幕大小（橫向時寬 > 高）：dumpsys window displays 的 cur=寬x高。
func _screen_size() -> Vector2i:
	var text: String = String(_adb(["shell", "dumpsys", "window", "displays"]).text)
	var found: RegExMatch = RegEx.create_from_string(r"\bcur=(\d+)x(\d+)").search(text)
	return Vector2i(found.get_string(1).to_int(), found.get_string(2).to_int()) if found != null else Vector2i.ZERO


## 結束代碼 0、輸出有 must（空 = 不檢查）、沒有 must_not（空 = 不檢查）→ ""；否則是錯誤說明。
func _expect(result: BuildProcess.Outcome, must: String = "", must_not: String = "") -> String:
	var output: String = result.text.strip_edges()
	if result.code != 0 or (not must.is_empty() and not output.contains(must)) or (not must_not.is_empty() and output.contains(must_not)):
		return "結束代碼 %d：%s" % [result.code, output.right(400)]
	return ""


## 執行 adb；選好裝置後若 adb 說裝置不見了，等它回來（最多 OFFLINE_WAIT 秒）再重跑一次。
func _adb(args: PackedStringArray) -> BuildProcess.Outcome:
	var full: PackedStringArray = PackedStringArray(["-s", serial]) if not serial.is_empty() else PackedStringArray()
	full.append_array(args)
	var result: BuildProcess.Outcome = _call(full)
	if serial.is_empty() or result.code == 0 or _lost_device_re.search(result.text) == null:
		return result
	var deadline: float = runner.now() + OFFLINE_WAIT
	runner.start_daemon(adb, PackedStringArray(["start-server"]), CALL_TIMEOUT)
	while runner.now() < deadline:
		runner.sleep(POLL_SECONDS)
		if _pick_once(serial).is_empty():
			return _call(full)
	return result



func _call(args: PackedStringArray) -> BuildProcess.Outcome:
	var result: BuildProcess.Outcome = runner.run(adb, args, CALL_TIMEOUT)
	if result.timed_out:
		result.text += "；見 %s" % BuildToolchain.SOP
	return result


static var _lost_device_re: RegEx = RegEx.create_from_string(r"device offline|device '[^']*' not found|no devices|daemon not running|cannot connect to daemon|device still authorizing")
