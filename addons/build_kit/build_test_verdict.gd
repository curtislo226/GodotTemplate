@tool
class_name BuildTestVerdict
extends RefCounted
## 判斷「跑一次測試的行程」有沒有通過。結束代碼 0 不代表通過（Godot 在腳本出錯時常常照樣回傳 0，
## 見 https://github.com/hibi/godot-claude-kit ），要同時滿足：
##   1. 沒有逾時、結束代碼 0
##   2. 輸出裡找得到測試數量，而且總數 > 0、全部通過。認得的格式（從最後一行往回找）：
##        「N / M 通過」（GodotToolBox 的測試）、「N passed, M failed」、「RUN-ALL-TESTS: PASS n/m」（測試總管）、
##        GUT 的「Tests N」＋「Failing Tests K」（Risky／Pending 不算失敗，和 GUT 自己的判定一樣）
##   3. 輸出裡沒有 SCRIPT ERROR、Parse Error、Failed to load script
## 測試總管（tools/run_all_tests.gd）與 BuildPipeline.test() 共用這一份判定。

const SCRIPT_ERROR_MARKERS: Array[String] = ["SCRIPT ERROR", "Parse Error", "Failed to load script"]

var ok: bool = false
var passed: int = 0
var total: int = 0
## 沒通過的原因（通過時是空字串）
var reason: String = ""

static var _slash_re: RegEx = RegEx.create_from_string(r'^(\d+) / (\d+)\s*\S*$')
static var _passed_failed_re: RegEx = RegEx.create_from_string(r'(\d+) passed, (\d+) failed')
static var _run_all_re: RegEx = RegEx.create_from_string(r'^RUN-ALL-TESTS: (?:PASS|FAIL) (\d+)/(\d+)$')
static var _gut_tests_re: RegEx = RegEx.create_from_string(r'^Tests\s+(\d+)$')
static var _gut_failing_re: RegEx = RegEx.create_from_string(r'^Failing Tests\s+(\d+)$')
static var _ansi_re: RegEx = RegEx.create_from_string("\u001b\\[[0-9;]*[A-Za-z]")


## 「12 / 12 項」；找不到數量時是空字串。
func summary() -> String:
	return "%d / %d 項" % [passed, total] if total > 0 else ""


static func judge(code: int, text: String, timed_out: bool = false) -> BuildTestVerdict:
	var v := BuildTestVerdict.new()
	var clean: String = _ansi_re.sub(text, "", true)
	var counts: Vector2i = _counts(clean)
	v.passed = counts.x
	v.total = counts.y
	var script_error: String = ""
	for marker: String in SCRIPT_ERROR_MARKERS:
		var at: int = clean.find(marker)
		if at >= 0:
			script_error = clean.substr(at, 120).split("\n")[0]
			break
	if timed_out:
		# 常見原因：_initialize 裡出現執行時錯誤，函式中止、quit() 永遠沒被呼叫
		v.reason = "逾時，已砍掉行程%s" % ("；" + script_error if not script_error.is_empty() else "")
	elif code != 0:
		v.reason = "結束代碼 %d %s" % [code, v.summary()]
	elif not script_error.is_empty():
		v.reason = "腳本出錯（結束代碼卻是 0）：%s" % script_error
	elif v.total == 0:
		v.reason = "沒有測試結果：輸出裡沒有測試數量，或是 0 項（結束代碼卻是 0）"
	elif v.passed != v.total:
		v.reason = "%s 沒有全過（結束代碼卻是 0）" % v.summary()
	v.ok = v.reason.is_empty()
	return v


## 最後一個認得的數量：(通過數, 總數)，找不到是 (0, 0)。
static func _counts(text: String) -> Vector2i:
	var lines: PackedStringArray = text.strip_edges().split("\n")
	var gut_failing: int = 0
	for i: int in range(lines.size() - 1, -1, -1):
		var line: String = lines[i].strip_edges()
		var m: RegExMatch = _slash_re.search(line)
		if m == null:
			m = _run_all_re.search(line)
		if m != null:
			return Vector2i(m.get_string(1).to_int(), m.get_string(2).to_int())
		m = _passed_failed_re.search(line)
		if m != null:
			var ok_count: int = m.get_string(1).to_int()
			return Vector2i(ok_count, ok_count + m.get_string(2).to_int())
		m = _gut_failing_re.search(line)
		if m != null:
			gut_failing = m.get_string(1).to_int()
			continue
		m = _gut_tests_re.search(line)
		if m != null:
			var tests: int = m.get_string(1).to_int()
			return Vector2i(maxi(tests - gut_failing, 0), tests)
	return Vector2i.ZERO
