extends GutTest

const GdComments := preload("res://tests/support/gd_comments.gd")
const SCRIPTS_DIR: String = "res://scripts/"
const EXCEPTIONS_PATH: String = "res://tests/contracts/comment_exceptions.txt"
const REVIEW_HINT: String = "註解代表程式或文件不夠清楚：先做 code review（改名、拆函式、寫進所在目錄的 CLAUDE.md 或 ADR），不要只刪註解。例外清單（tests/contracts/comment_exceptions.txt）只有使用者能加。"


func test_scripts_have_no_comments() -> void:
	var exceptions: Array[PackedStringArray] = GdComments.read_exceptions(FileAccess.get_file_as_string(EXCEPTIONS_PATH))
	var found: PackedStringArray = PackedStringArray()
	for path: String in GdComments.scripts_under(SCRIPTS_DIR):
		for comment: Dictionary in GdComments.comments(FileAccess.get_file_as_string(path)):
			if not GdComments.is_excepted(exceptions, path, comment.code_line):
				found.append("%s:%d  %s" % [path, comment.line, comment.code_line.strip_edges()])
	assert_true(found.is_empty(), "scripts/ 的 .gd 不寫註解：\n%s\n%s" % ["\n".join(found), REVIEW_HINT])


func test_exception_rows_are_well_formed() -> void:
	var malformed: PackedStringArray = GdComments.malformed_exception_rows(FileAccess.get_file_as_string(EXCEPTIONS_PATH))
	assert_true(malformed.is_empty(), "例外清單每行要是「路徑 | 行內容的開頭 | 使用者要求的原因」，三欄都不能空：
%s" % "
".join(malformed))


func test_empty_or_missing_fields_are_malformed() -> void:
	var text: String = "res://scripts/a.gd |  | 原因
res://scripts/a.gd | # x
res://scripts/a.gd | # x | 原因
"
	assert_eq(GdComments.malformed_exception_rows(text).size(), 2)
	assert_eq(GdComments.read_exceptions(text).size(), 1)


func test_line_and_trailing_comments_are_found() -> void:
	var lines: Array[int] = _lines("var a: int = 1\n# 說明\n## 契約\nvar b: int = 2  # 後面\n")
	assert_eq(lines, [2, 3, 4] as Array[int])


func test_hash_inside_strings_is_not_a_comment() -> void:
	var source: String = "var c: String = \"#ffffff\"\nvar d: String = '[color=#f00]'\nvar e: String = \"a\\\"# b\"\nvar f: String = \"\"\"\n# 多行字串\n\"\"\"\n"
	assert_eq(_lines(source), [] as Array[int])


func test_region_markers_are_not_comments() -> void:
	assert_eq(_lines("#region 設定\nvar a: int = 1\n#endregion\n"), [] as Array[int])


func test_exception_needs_matching_path_and_line_start() -> void:
	var exceptions: Array[PackedStringArray] = GdComments.read_exceptions("res://scripts/a.gd | # 保留 | 使用者要求\n")
	assert_true(GdComments.is_excepted(exceptions, "res://scripts/a.gd", "\t# 保留這行"))
	assert_false(GdComments.is_excepted(exceptions, "res://scripts/b.gd", "# 保留這行"))
	assert_false(GdComments.is_excepted(exceptions, "res://scripts/a.gd", "# 別的"))


func _lines(source: String) -> Array[int]:
	var lines: Array[int] = []
	for comment: Dictionary in GdComments.comments(source):
		lines.append(comment.line)
	return lines
