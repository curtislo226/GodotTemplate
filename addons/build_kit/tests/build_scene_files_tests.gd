## BuildSceneFiles（由 Godot 存場景與 Resource、保留標頭 uid）與 hooks/scene_files_guard.sh（擋寫檔工具寫 .tscn／.tres）的測試。
## BuildSceneFiles 照實際用法測：在 user:// 建 fixture 專案（有 autoload），用另一個 Godot 行程跑一次性腳本（ResourceSaver.set_uid 只對 res:// 有效）。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_scene_files_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"

const MODULE: String = "res://addons/build_kit/build_scene_files.gd"
const HOOK: String = "res://addons/build_kit/hooks/scene_files_guard.sh"
const WINDOWS_SHELLS: PackedStringArray = ["C:/Program Files/Git/bin/bash.exe", "C:/Program Files/Git/usr/bin/sh.exe"]
const RULE: String = ".claude/rules/scene-files.md"
const KEPT_UID: String = "uid://bkeptuid0001"
const GODOT_TIMEOUT: float = 90.0
const ONESHOT: String = """extends SceneTree

const SceneFiles := preload("res://addons/build_kit/build_scene_files.gd")


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("create"):
		_create()
	else:
		_edit()
	quit()


func _create() -> void:
	var player := Node2D.new()
	player.name = "Player"
	_add(player, Sprite2D.new(), "Body")
	print("new=", SceneFiles.save_scene(player, "res://new.tscn"))
	var card := Control.new()
	card.name = "Card"
	(_add(card, Label.new(), "Title") as Label).text = "base"
	(_add(card, Button.new(), "Btn") as Button).text = "ok"
	SceneFiles.save_scene(card, "res://card.tscn")
	var table := Node2D.new()
	table.name = "Table"
	var instance: Node = (load("res://card.tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	instance.name = "Card1"
	table.add_child(instance)
	instance.owner = table
	(instance.get_node("Title") as Label).text = "override"
	table.set_editable_instance(instance, true)
	(instance.get_node("Btn") as Button).pressed.connect(Callable(table, "queue_free"), CONNECT_PERSIST)
	SceneFiles.save_scene(table, "res://table.tscn")
	var scored := Node.new()
	scored.name = "Scored"
	scored.set_script(load("res://uses_game.gd"))
	SceneFiles.save_scene(scored, "res://scored.tscn")
	var style := StyleBoxFlat.new()
	style.bg_color = Color.RED
	print("style=", SceneFiles.save_resource(style, "res://style.tres"))


func _edit() -> void:
	print("rename=", SceneFiles.edit_scene("res://new.tscn", func(root: Node) -> void:
		root.name = "Renamed"
		_add(root, Node2D.new(), "Added")))
	SceneFiles.edit_scene("res://new.tscn", func(root: Node) -> void: _add(root, Node2D.new(), "Second"))
	SceneFiles.edit_scene("res://table.tscn", func(root: Node) -> void: _add(root, Node2D.new(), "Extra"))
	SceneFiles.edit_scene("res://scored.tscn", func(root: Node) -> void: _add(root, Node.new(), "Extra"))
	SceneFiles.edit_scene("res://big_card.tscn", func(root: Node) -> void: _add(root, Label.new(), "Subtitle"))
	var style: StyleBoxFlat = load("res://style.tres")
	style.bg_color = Color.BLUE
	print("style=", SceneFiles.save_resource(style, "res://style.tres"))
	print("gone=", SceneFiles.edit_scene("res://gone.tscn", func(_root: Node) -> void: print("edit called")))


func _add(parent: Node, child: Node, child_name: String) -> Node:
	child.name = child_name
	parent.add_child(child)
	child.owner = parent
	return child
"""


func _run() -> void:
	_test_scene_files()
	_test_hook()


func _test_scene_files() -> void:
	print("[BuildSceneFiles：一次性腳本建場景與 .tres]")
	var project: String = _dir.path_join("scene_files")
	BuildPackager.remove_tree(project)
	_write(project.path_join("project.godot"), "config_version=5\n\n[application]\n\nconfig/name=\"SceneProto\"\nconfig/features=PackedStringArray(\"4.8\")\n\n[autoload]\n\nGame=\"*res://game.gd\"\n")
	_write(project.path_join("addons/build_kit/build_scene_files.gd"), FileAccess.get_file_as_string(MODULE))
	_write(project.path_join("game.gd"), "extends Node\n\nvar score: int = 3\n")
	_write(project.path_join("uses_game.gd"), "extends Node\n\n\nfunc _ready() -> void:\n\tprint(Game.score)\n")
	_write(project.path_join("oneshot.gd"), ONESHOT)
	var run: BuildProcess.Outcome = _oneshot(project, "create")
	_check(run.text.contains("new=0") and run.text.contains("style=0"), "建：存檔都成功：%s" % run.text)
	var lines: PackedStringArray = _lines(project, "new.tscn")
	_check(lines[0] == "[gd_scene format=3]", "新檔的標頭沒有 uid（之後跑 tools/uids.gd）：%s" % lines[0])
	_check(not _node_id(lines, "Player").is_empty() and not _node_id(lines, "Body").is_empty(), "根節點用指定的名字；節點都有 unique_id")
	_check(_lines(project, "scored.tscn").has("script = ExtResource(\"%s\")" % _script_id(_lines(project, "scored.tscn"))), "腳本用 autoload 的節點：script 有存進去")
	for file: String in ["new.tscn", "table.tscn", "scored.tscn", "style.tres"]:
		_set_header_uid(project.path_join(file))
	_write(project.path_join("big_card.tscn"), "[gd_scene format=3 uid=\"%s\"]\n\n[ext_resource type=\"PackedScene\" path=\"res://card.tscn\" id=\"1_a\"]\n\n" % KEPT_UID
		+ "[node name=\"BigCard\" unique_id=1 instance=ExtResource(\"1_a\")]\n\n[node name=\"Title\" parent=\".\" index=\"0\" unique_id=2]\ntext = \"big\"\n")
	var table_before: String = FileAccess.get_file_as_string(project.path_join("table.tscn"))
	var scored_before: String = FileAccess.get_file_as_string(project.path_join("scored.tscn"))

	print("[BuildSceneFiles：一次性腳本改既有的檔案]")
	run = _oneshot(project, "edit")
	lines = _lines(project, "new.tscn")
	_check(run.text.contains("rename=0") and lines[0] == "[gd_scene format=3 uid=\"%s\"]" % KEPT_UID, "edit_scene 改完存回：標頭 uid 照舊：%s" % lines[0])
	_check(not _node_id(lines, "Renamed").is_empty() and not _node_id(lines, "Added").is_empty(), "根節點改名、加的節點都存進去")
	_check(not _node_id(lines, "Second").is_empty(), "同一支腳本連續改同一個檔：第二次讀到第一次存的內容，兩次的修改都在")
	var table: String = FileAccess.get_file_as_string(project.path_join("table.tscn"))
	var added: String = "[node name=\"Extra\" type=\"Node2D\" parent=\".\" unique_id=%s]\n\n" % _node_id(table.split("\n"), "Extra")
	_check(table == table_before.replace("[connection", added + "[connection"),
		"instanced 子場景：只多了加的節點；覆寫、[connection]、[editable] 照舊，子場景的節點沒有多寫屬性：\n%s" % table)
	var scored: PackedStringArray = _lines(project, "scored.tscn")
	_check(scored[0].contains(KEPT_UID) and FileAccess.get_file_as_string(project.path_join("scored.tscn")).begins_with(scored_before.get_slice("[node", 0)) \
		and scored.has("script = ExtResource(\"%s\")" % _script_id(scored)) and not _node_id(scored, "Extra").is_empty(),
		"腳本用 autoload 的場景（一次性腳本寫在 _initialize）：script 照舊、加的節點存進去：%s" % scored)
	var style: PackedStringArray = _lines(project, "style.tres")
	_check(run.text.contains("style=0") and style[0] == "[gd_resource type=\"StyleBoxFlat\" format=3 uid=\"%s\"]" % KEPT_UID and style.has("bg_color = Color(0, 0, 1, 1)"),
		"save_resource 改完存回：標頭 uid 照舊、值改了：%s" % style)
	_check(run.text.contains("gone=%d" % ERR_CANT_OPEN) and not run.text.contains("edit called"), "場景不存在 → ERR_CANT_OPEN，不呼叫 edit")
	var node_ids: PackedStringArray = BuildUids.new(PackedStringArray(), project).missing_node_ids
	var big_card: PackedStringArray = _lines(project, "big_card.tscn")
	_check(big_card[0].contains(KEPT_UID) and big_card.has("[node name=\"BigCard\" unique_id=1 instance=ExtResource(\"1_a\")]") and big_card.has("text = \"big\"")
		and not _node_id(big_card, "Subtitle").is_empty(), "改既有的繼承場景：還是繼承、覆寫照舊、加的節點存進去：%s" % big_card)
	_check(node_ids.is_empty(), "Godot 存的場景（instanced 子場景、覆寫、繼承場景）BuildUids 都不報缺 unique_id：%s" % node_ids)


func _test_hook() -> void:
	print("[hooks/scene_files_guard.sh]")
	var shell: String = _shell()
	_check(not shell.is_empty(), "找得到 sh（Windows 是 Git Bash）：%s" % shell)
	if shell.is_empty():
		return
	var cases: Array[Array] = [
		["Write", "file_path", "C:\\\\game\\\\scenes\\\\x.tscn", 2, "Write .tscn（Windows 路徑）"],
		["Edit", "file_path", "/game/data/Card.TRES", 2, "Edit .tres（大寫副檔名）"],
		["MultiEdit", "file_path", "/game/x.tscn", 2, "MultiEdit .tscn"],
		["NotebookEdit", "notebook_path", "/game/x.tres", 2, "NotebookEdit .tres"],
		["Write", "file_path", "/game/x.gd", 0, "Write .gd"],
		["Write", "file_path", "/game/x.tscn.uid", 0, "Write .tscn.uid"],
		["Read", "file_path", "/game/x.tscn", 0, "Read .tscn"],
		["Bash", "command", "cat x.tscn", 0, "其他工具"],
	]
	for case: Array in cases:
		var run: BuildProcess.Outcome = _hook(shell, "{\"tool_name\":\"%s\",\"tool_input\":{\"%s\":\"%s\",\"content\":\"x\"}}" % [case[0], case[1], case[2]])
		var blocked: bool = case[3] == 2
		_check(run.code == case[3] and (run.text.contains(RULE) if blocked else run.text.strip_edges().is_empty()),
			"%s → %s：%d %s" % [case[4], "擋下、訊息指向規則" if blocked else "放行", run.code, run.text.strip_edges()])
	var quoted: BuildProcess.Outcome = _hook(shell, "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"/game/a.gd\",\"content\":\"{\\\"file_path\\\": \\\"b.tscn\\\"}\"}}")
	_check(quoted.code == 0, "內容裡寫了 \"file_path\": \"b.tscn\" 的 .gd → 放行：%d" % quoted.code)


func _oneshot(project: String, step: String) -> BuildProcess.Outcome:
	return BuildProcess.new().run(OS.get_executable_path(), ["--headless", "--path", project, "-s", "res://oneshot.gd", "--", step], GODOT_TIMEOUT)


func _hook(shell: String, input: String) -> BuildProcess.Outcome:
	var json_path: String = _dir.path_join("hook_input.json")
	_write(json_path, input)
	return BuildProcess.new().run(shell, ["-c", "sh \"$1\" < \"$2\"", "guard", ProjectSettings.globalize_path(HOOK), json_path])


func _shell() -> String:
	if OS.get_name() != "Windows":
		return "/bin/sh"
	var configured: String = OS.get_environment("CLAUDE_CODE_GIT_BASH_PATH")
	if not configured.is_empty() and FileAccess.file_exists(configured):
		return configured
	for candidate: String in WINDOWS_SHELLS:
		if FileAccess.file_exists(candidate):
			return candidate
	return ""


## 模擬 tools/uids.gd 補了標頭 uid。
func _set_header_uid(path: String) -> void:
	var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
	lines[0] = lines[0].trim_suffix("]") + " uid=\"%s\"]" % KEPT_UID
	_write(path, "\n".join(lines))


func _node_id(lines: PackedStringArray, node_name: String) -> String:
	for line: String in lines:
		if line.begins_with("[node name=\"%s\"" % node_name) and line.contains("unique_id="):
			return line.get_slice("unique_id=", 1).get_slice(" ", 0).trim_suffix("]")
	return ""


func _script_id(lines: PackedStringArray) -> String:
	for line: String in lines:
		if line.begins_with("[ext_resource type=\"Script\"") and line.contains("path=\"res://uses_game.gd\""):
			return line.get_slice(" id=\"", 1).get_slice("\"", 0)
	return "（沒有 uses_game.gd 的 ext_resource）"


func _lines(project: String, file: String) -> PackedStringArray:
	return FileAccess.get_file_as_string(project.path_join(file)).split("\n")
