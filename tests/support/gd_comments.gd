extends RefCounted

const REGION_MARKERS: Array[String] = ["#region", "#endregion"]
const EXCEPTION_FIELDS: int = 3


static func scripts_under(dir: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var d: DirAccess = DirAccess.open(dir)
	if d == null:
		return found
	for sub: String in d.get_directories():
		found.append_array(scripts_under(dir.path_join(sub)))
	for file: String in d.get_files():
		if file.get_extension() == "gd":
			found.append(dir.path_join(file))
	return found


static func comments(source: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var code_lines: PackedStringArray = source.split("\n")
	var line: int = 1
	var i: int = 0
	var quote: String = ""
	while i < source.length():
		var c: String = source[i]
		if quote != "":
			if c == "\\":
				if source.substr(i + 1, 1) == "\n":
					line += 1
				i += 2
				continue
			if source.substr(i, quote.length()) == quote:
				i += quote.length()
				quote = ""
				continue
			if c == "\n":
				line += 1
			i += 1
		elif c == "\"" or c == "'":
			var triple: String = c.repeat(3)
			quote = triple if source.substr(i, 3) == triple else c
			i += quote.length()
		elif c == "#":
			var end: int = source.find("\n", i)
			if end == -1:
				end = source.length()
			if not _is_region_marker(source.substr(i, end - i)):
				found.append({"line": line, "code_line": code_lines[line - 1]})
			i = end
		else:
			if c == "\n":
				line += 1
			i += 1
	return found


static func read_exceptions(text: String) -> Array[PackedStringArray]:
	var exceptions: Array[PackedStringArray] = []
	for row: String in text.split("
", false):
		var fields: PackedStringArray = _exception_fields(row)
		if not fields.is_empty():
			exceptions.append(fields)
	return exceptions


static func malformed_exception_rows(text: String) -> PackedStringArray:
	var malformed: PackedStringArray = PackedStringArray()
	for row: String in text.split("
", false):
		if not row.strip_edges().is_empty() and _exception_fields(row).is_empty():
			malformed.append(row)
	return malformed


static func is_excepted(exceptions: Array[PackedStringArray], path: String, code_line: String) -> bool:
	for fields: PackedStringArray in exceptions:
		if fields[0] == path and code_line.strip_edges().begins_with(fields[1]):
			return true
	return false


static func _exception_fields(row: String) -> PackedStringArray:
	var fields: PackedStringArray = row.split("|")
	if fields.size() != EXCEPTION_FIELDS:
		return PackedStringArray()
	for index: int in fields.size():
		fields[index] = fields[index].strip_edges()
		if fields[index].is_empty():
			return PackedStringArray()
	return fields


static func _is_region_marker(comment: String) -> bool:
	for marker: String in REGION_MARKERS:
		if comment.strip_edges() == marker or comment.begins_with(marker + " "):
			return true
	return false
