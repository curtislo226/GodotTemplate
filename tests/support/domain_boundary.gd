extends RefCounted

const DOMAIN_DIR: String = "res://scripts/domain/"
const NODE_ACCESS := [
	["引用 N 類別", "\\bN[A-Z][a-z]\\w*"],
	["get_node／get_tree", "\\bget_(node|tree)\\s*\\("],
	["$ 節點路徑", "\\$[\\w\"%]"],
]


static func violations(source: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var extends_line := RegEx.create_from_string("^\\s*extends\\s+(\\w+)")
	var number: int = 0
	for line: String in source.split("\n"):
		number += 1
		var parent: RegExMatch = extends_line.search(line)
		if parent != null and _is_node_class(parent.get_string(1)):
			found.append("%d  extends %s" % [number, parent.get_string(1)])
			continue
		for rule: Array in NODE_ACCESS:
			if RegEx.create_from_string(rule[1]).search(line) != null:
				found.append("%d  %s：%s" % [number, rule[0], line.strip_edges()])
	return found


static func scripts() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	_collect(DOMAIN_DIR, out)
	return out


static func _is_node_class(name: String) -> bool:
	return name == "Node" or ClassDB.is_parent_class(name, "Node") or RegEx.create_from_string("^N[A-Z][a-z]").search(name) != null


static func _collect(dir: String, out: PackedStringArray) -> void:
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() == "gd":
			out.append(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub), out)
