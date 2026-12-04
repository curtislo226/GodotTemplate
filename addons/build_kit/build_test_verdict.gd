@tool
class_name BuildTestVerdict
extends RefCounted
## 判斷一次測試行程有沒有真的通過：結束代碼 0、找得到測試數量且全過、沒有腳本錯誤、GUT 沒略過測試檔（見 ADR-0001）。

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
static var _gut_skipped_re: RegEx = RegEx.create_from_string(r'Ignoring script (\S+) because')
static var _ansi_re: RegEx = RegEx.create_from_string("\u001b\\[[0-9;]*[A-Za-z]")


## 「12 / 12 項」；找不到數量時是空字串。
func summary() -> String:
	return "%d / %d 項" % [passed, total] if total > 0 else ""


## code：結束代碼；text：完整輸出；timed_out：行程逾時被砍掉。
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
			script_error = clean.substr(at, 120).split("\n")[0].strip_edges()
			break
	if timed_out:
		v.reason = "逾時，已砍掉行程%s" % ("；" + script_error if not script_error.is_empty() else "")
	elif code != 0:
		v.reason = "結束代碼 %d %s" % [code, v.summary()]
	elif not script_error.is_empty():
		v.reason = "腳本出錯（結束代碼卻是 0）：%s" % script_error
	elif v.total == 0:
		v.reason = "沒有測試結果：輸出裡沒有測試數量，或是 0 項（結束代碼卻是 0）"
	elif v.passed != v.total:
		v.reason = "%s 沒有全過（結束代碼卻是 0）" % v.summary()
	var skipped: PackedStringArray = _gut_skipped_scripts(clean)
	if not skipped.is_empty():
		var skipped_reason: String = "GUT 略過 %d 支測試檔（語法錯誤或沒繼承 GutTest）：%s" % [skipped.size(), "、".join(skipped)]
		v.reason = skipped_reason if v.reason.is_empty() else "%s；%s" % [v.reason, skipped_reason]
	v.ok = v.reason.is_empty()
	return v


## GUT 沒有執行的測試檔路徑（依出現順序、不重複）。
static func _gut_skipped_scripts(text: String) -> PackedStringArray:
	var paths: PackedStringArray = []
	for m: RegExMatch in _gut_skipped_re.search_all(text):
		var path: String = m.get_string(1)
		if not paths.has(path):
			paths.append(path)
	return paths


## 從最後一行往回找第一個認得的數量：(通過數, 總數)，找不到是 (0, 0)。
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
