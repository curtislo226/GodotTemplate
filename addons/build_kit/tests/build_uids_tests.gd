## BuildUids（補齊缺的 uid）與命令列 tools/uids.gd 的測試：在 user:// 建 fixture 專案，用另一個 Godot 行程匯入、跑工具。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_uids_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"

const PROJECT_NAME: String = "UidProto"
## UidProto 專案的 res://scenes/plain.tscn 在編輯器存檔時拿到的 uid
const EDITOR_PLAIN_UID: String = "uid://cwbqbibd31h4q"
const TOOL: String = "res://addons/build_kit/tools/uids.gd"
const KIT_FILES: PackedStringArray = ["res://addons/build_kit/build_uids.gd", "res://addons/build_kit/tools/uids.gd"]
const GODOT_TIMEOUT: float = 90.0
const IMPORT_NOISE: PackedStringArray = ["empty.tscn", "not_resource.tres", "error != OK"]


func _run() -> void:
	_test_config()
	_test_pipeline_check()
	_test_node_ids()
	_test_tool_arguments()
	_test_fix_project()
	_test_clean_project()
	_test_not_imported_project()


func _test_config() -> void:
	print("[BuildConfig [uids]]")
	_check(_config().uid_skip == PackedStringArray(["res://addons"]), "樣板的 [uids] skip：跳過 addons（套件的 uid 在上游補）")
	_check(_config({"skip": "PackedStringArray(\"addons/\", \"res://dev_log\")"}).uid_skip == PackedStringArray(["res://addons", "res://dev_log"]),
		"skip 的寫法：addons/、res://dev_log 都變成 res:// 開頭的資料夾")
	var text: String = FileAccess.get_file_as_string(_dir.path_join("build.cfg"))
	_write(_dir.path_join("build.cfg"), RegEx.create_from_string("(?ms)^\\[uids\\].*?(?=^\\[)").sub(text, ""))
	_check(BuildConfig.load_from(_dir.path_join("build.cfg")).uid_skip == PackedStringArray(["res://addons"]), "沒有 [uids] 段：預設跳過 addons")
	var config: BuildConfig = _config({"skip": "\"addons\""})
	_check(" ".join(config.problems()).contains("[uids] skip"), "skip 不是 PackedStringArray → 設定問題")


func _test_pipeline_check() -> void:
	print("[BuildPipeline 的 uid 檢查]")
	_write(_dir.path_join("export_presets.cfg"), PRESETS)
	var root: String = DIR.path_join("uid_check")
	_write(root.path_join("a.tscn"), "[gd_scene format=3]\n\n[node name=\"A\" type=\"Node\" unique_id=1]\n")
	_write(root.path_join("b.tscn"), "[gd_scene format=3 uid=\"uid://bbbbbbbbbbbb\"]\n\n[ext_resource type=\"PackedScene\" path=\"%s\" id=\"1_a\"]\n\n[node name=\"B\" type=\"Node\" unique_id=2]\n" % root.path_join("a.tscn"))
	var pipeline := BuildPipeline.new(_config())
	_check(pipeline.uid_root.is_empty(), "build.cfg 不在正在跑的專案：不查 uid（算不出那個專案的 uid）")
	var quiet: String = "\n".join(pipeline.check().lines)
	pipeline.uid_root = root
	var result: BuildPipeline.Result = pipeline.check()
	var text: String = "\n".join(result.lines)
	_check(not result.ok and text.contains(root.path_join("a.tscn")) and text.contains("%s -> %s" % [root.path_join("b.tscn"), root.path_join("a.tscn")]),
		"check：缺 uid → 失敗，列出缺的標頭與引用：%s" % text)
	_check(text.contains(BuildUids.FIX_COMMAND), "check：缺 uid 時給補齊的指令")
	_check(BuildUids.new(PackedStringArray(), root).write() == OK, "補齊 user:// 的 fixture")
	result = pipeline.check()
	_check(result.ok and "\n".join(result.lines) == quiet, "補齊後 check 通過，輸出和不查 uid 時一樣：%s" % result.lines)
	_write(root.path_join("c.tscn"), "[gd_scene format=3 uid=\"uid://cccccccccccc\"]\n\n[ext_resource type=\"PackedScene\" path=\"%s\" id=\"1_g\"]\n" % root.path_join("gone.tscn"))
	result = pipeline.check()
	_check(not result.ok and "\n".join(result.lines).contains("gone.tscn"), "check：斷掉的引用 → 失敗，列出來")


func _test_node_ids() -> void:
	print("[缺 unique_id：不是 Godot 存的場景]")
	var root: String = DIR.path_join("node_ids")
	_write(root.path_join("saved.tscn"), "[gd_scene format=3 uid=\"uid://bsaved000001\"]\n\n"
		+ "[ext_resource type=\"PackedScene\" uid=\"uid://bsaved000002\" path=\"%s\" id=\"1_a\"]\n\n" % root.path_join("card.tscn")
		+ "[node name=\"Table\" type=\"Node2D\" unique_id=11]\n\n"
		+ "[node name=\"Card1\" parent=\".\" unique_id=12 instance=ExtResource(\"1_a\")]\n\n"
		+ "[node name=\"Title\" parent=\"Card1\" index=\"0\" unique_id=13]\ntext = \"override\"\n\n"
		+ "[editable path=\"Card1\"]\n")
	_write(root.path_join("card.tscn"), "[gd_scene format=3 uid=\"uid://bsaved000002\"]\n\n[node name=\"Card\" type=\"Control\" unique_id=21]\n\n[node name=\"Title\" type=\"Label\" parent=\".\" unique_id=22]\n")
	_write(root.path_join("data.tres"), "[gd_resource type=\"StyleBoxFlat\" format=3 uid=\"uid://bsaved000003\"]\n\n[resource]\nbg_color = Color(1, 0, 0, 1)\n")
	_write(root.path_join("addons/kit/hand.tscn"), "[gd_scene format=3 uid=\"uid://bsaved000004\"]\n\n[node name=\"Skipped\" type=\"Node\"]\n")
	var clean := BuildUids.new(PackedStringArray(["addons"]), root)
	_check(clean.missing_node_ids.is_empty() and clean.problems().is_empty(),
		"Godot 存的場景（instanced 子場景、有 parent 路徑的覆寫）、.tres、跳過的資料夾：不報：%s" % clean.problems())
	_write(root.path_join("hand.tscn"), "[gd_scene format=3 uid=\"uid://bsaved000005\"]\r\n\r\n[node name=\"Root\" type=\"Node2D\"]\r\n\r\n"
		+ "[node name=\"Child\" type=\"Node2D\" parent=\".\"]\r\n\r\n[node name=\"Grand\" type=\"Node2D\" parent=\"Child\"]\r\n\r\n"
		+ "[node name=\"Ok\" type=\"Node2D\" parent=\".\" unique_id=31]\r\n")
	var hand := BuildUids.new(PackedStringArray(["addons"]), root)
	var hand_path: String = root.path_join("hand.tscn")
	_check(hand.missing_node_ids == PackedStringArray(["%s：Root" % hand_path, "%s：Root/Child" % hand_path, "%s：Root/Child/Grand" % hand_path]),
		"手寫的場景（CRLF）：逐一列出沒有 unique_id 的節點：%s" % hand.missing_node_ids)
	var text: String = "\n".join(hand.problems())
	_check(text.contains("缺 unique_id") and text.contains(BuildUids.CONVERT_HINT) and not text.contains(BuildUids.FIX_COMMAND),
		"problems()：列出每一處，給轉換的方法（不是補 uid 的指令）：%s" % text)
	var before: String = FileAccess.get_file_as_string(hand_path)
	_check(hand.write() == OK and FileAccess.get_file_as_string(hand_path) == before and not hand.missing_node_ids.is_empty(), "write() 不補 unique_id、不動那個檔")
	_write(root.path_join("build.cfg"), "")
	var pipeline := BuildPipeline.new(_config())
	pipeline.uid_root = root
	var result: BuildPipeline.Result = pipeline.check()
	_check(not result.ok and "\n".join(result.lines).contains("%s：Root/Child/Grand" % hand_path), "-Check：缺 unique_id → 失敗，列出來：%s" % result.lines)


func _test_tool_arguments() -> void:
	print("[tools/uids.gd 的參數]")
	var project: String = _dir.path_join("uids/args")
	_make_project(project)
	var run: BuildProcess.Outcome = _tool(project, ["--chek"])
	_check(run.code == 2 and run.text.contains("--chek"), "不認得的參數 → 結束代碼 2，說是哪個：%s" % run.text)
	_write(project.path_join("build.cfg"), "[uids]\n\nskip=\"scenes\"\n")
	run = _tool(project, ["--check"])
	_check(run.code == 2 and run.text.contains("[uids] skip"), "build.cfg 的 [uids] skip 格式錯 → 結束代碼 2：%s" % run.text)


func _test_fix_project() -> void:
	print("[補齊：各種例外]")
	var project: String = _dir.path_join("uids/p")
	_make_project(project)
	var imported: BuildProcess.Outcome = _godot(project, ["--import"])
	_check(imported.text.contains("bom.tscn") and imported.text.contains("Parse Error"), "前提：補之前 Godot 讀不懂有 BOM 的 bom.tscn")
	var script_uid: String = FileAccess.get_file_as_string(project.path_join("scripts/thing.gd.uid")).strip_edges()
	var before: Dictionary = _snapshot(project)
	var run: BuildProcess.Outcome = _tool(project, ["--check"])
	_check(run.text.contains("缺 uid：res://scenes/refs.tscn -> res://scenes/plain.tscn"), "--check：引用到同一輪才補標頭的檔案，算缺：%s" % run.text)
	_check(run.text.contains("斷掉的引用：res://scenes/refs.tscn -> res://scenes/gone.tscn"), "--check：引用的檔案不存在，列成斷掉的引用")
	_check(run.code == 1 and _snapshot(project) == before, "--check：有缺 → 結束代碼 1，不改任何檔案")
	_check(not run.text.contains("gone_too.gd"), "不是 [gd_ 開頭的 .tres 整個跳過，裡面的 ext_resource 也不看")
	run = _tool(project)
	_check(run.code == 1, "補齊：有斷掉的引用 → 結束代碼 1")
	_check(not _first_line(project, "ignored/x.tscn").contains("uid="), "有 .gdignore 的資料夾不動")
	_check(not _first_line(project, "addons/foo/x.tscn").contains("uid="), "預設跳過 addons/")
	var bom: PackedByteArray = FileAccess.get_file_as_bytes(project.path_join("scenes/bom.tscn"))
	_check(bom.slice(0, 3) != PackedByteArray([0xEF, 0xBB, 0xBF]) and _first_line(project, "scenes/bom.tscn").contains("uid="),
		"拿掉 BOM（Godot 讀不懂），也補了 uid")
	_check(_lines(project, "scenes/ext_order.tscn").has("[ext_resource type=\"Script\" uid=\"%s\" path=\"res://scripts/thing.gd\" id=\"1_a\"]" % script_uid),
		"path 在 type 前面的 ext_resource 改成編輯器的順序 type uid path id")
	_check(_first_line(project, "scenes/plain.tscn").contains("uid=\"%s\"" % EDITOR_PLAIN_UID), "標頭 uid 和編輯器存檔給的相同")
	var crlf: PackedByteArray = FileAccess.get_file_as_bytes(project.path_join("scenes/crlf.tscn"))
	_check(crlf.slice(crlf.size() - 2) == PackedByteArray([0x0D, 0x0A]) and _first_line(project, "scenes/crlf.tscn").ends_with("\"]\r"),
		"保留 CRLF")
	_check(FileAccess.get_file_as_string(project.path_join("scenes/no_eol.tscn")).ends_with("]"), "保留沒有結尾換行")
	_check(_lines(project, "scenes/refs.tscn").has("[ext_resource type=\"PackedScene\" path=\"res://scenes/gone.tscn\" id=\"4_d\"]"), "斷掉的引用那行不動")
	var icon_uid: String = _imported_uid(project, "scenes/icon.png")
	_check(not icon_uid.is_empty() and _lines(project, "scenes/refs.tscn").has("[ext_resource type=\"Texture2D\" uid=\"%s\" path=\"res://scenes/icon.png\" id=\"3_c\"]" % icon_uid),
		"引用匯入的素材（png）：填匯入時登記的 uid")
	_check(_first_line(project, "scenes/has_uid.tscn") == "[gd_scene format=3 uid=\"uid://bexisting000\"]", "已經有 uid 的不動")
	_check(_first_line(project, "scenes/中文 空白.tscn").contains("uid=") and _first_line(project, "res/data.tres").contains("uid="), "中文與空白的路徑、.tres 也補")
	var fixed: Dictionary = _snapshot(project)
	_tool(project)
	_check(_snapshot(project) == fixed, "再跑一次不改任何檔案")


func _test_clean_project() -> void:
	print("[補齊：沒有斷掉的引用]")
	var project: String = _dir.path_join("uids/clean")
	_make_project(project, false)
	_write(project.path_join("scenes/plain.tscn"), "[gd_scene format=3]\n\n[node name=\"Plain\" type=\"Node2D\" unique_id=1]\n")
	_godot(project, ["--import"])
	_write(project.path_join("build.cfg"), "[uids]\n\nskip=PackedStringArray(\"scenes\")\n")
	var run: BuildProcess.Outcome = _tool(project, ["--check"])
	_check(run.text.contains("缺 uid：res://res/data.tres") and not run.text.contains("res://scenes/"), "build.cfg 的 [uids] skip 設定要跳過的資料夾：%s" % run.text)
	DirAccess.remove_absolute(project.path_join("build.cfg"))
	run = _tool(project)
	_check(run.code == 0 and run.text.contains("BUILD-UIDS:"), "補齊：沒有斷掉的引用 → 結束代碼 0，最後印總結：%s" % run.text)
	run = _tool(project, ["--check"])
	_check(run.code == 0 and run.text.contains("BUILD-UIDS: 缺 0 處"), "補齊後 --check 結束代碼 0、沒有缺：%s" % run.text)
	BuildPackager.remove_tree(project.path_join(".godot"))
	var imported: BuildProcess.Outcome = _godot(project, ["--import"])
	var noise: PackedStringArray = PackedStringArray()
	for line: String in imported.text.split("\n"):
		var lower: String = line.to_lower()
		if (lower.contains("invalid uid") or lower.contains("warning") or lower.contains("error")) and not Array(IMPORT_NOISE).any(func(skip: String) -> bool: return line.contains(skip)):
			noise.append(line)
	_check(noise.is_empty(), "補齊後重新匯入沒有警告：%s" % noise)
	_write(project.path_join("scenes/hand.tscn"), "[gd_scene format=3 uid=\"uid://bhand0000001\"]\n\n[node name=\"Hand\" type=\"Node2D\"]\n")
	run = _tool(project, ["--check"])
	_check(run.code == 1 and run.text.contains("缺 unique_id（不是 Godot 存的）：res://scenes/hand.tscn：Hand") and run.text.contains("缺 unique_id 1 處"),
		"--check：缺 unique_id → 結束代碼 1，列出來，總結有數量：%s" % run.text)
	run = _tool(project)
	_check(run.code == 1 and run.text.contains("缺 unique_id 1 處"), "補齊：還有缺 unique_id → 結束代碼 1（只列出、不補）：%s" % run.text)


func _test_not_imported_project() -> void:
	print("[補齊：還沒匯入]")
	var project: String = _dir.path_join("uids/fresh")
	_make_project(project, false)
	var before: Dictionary = _snapshot(project)
	var run: BuildProcess.Outcome = _tool(project)
	_check(run.code == 1 and run.text.contains("還沒匯入"), "還沒匯入 → 結束代碼 1，提示先 --import：%s" % run.text)
	_check(_snapshot(project) == before, "還沒匯入：一個檔案都不改")


## 各種例外的 fixture 專案（專案名稱 UidProto、裝了補齊工具；with_gone = refs.tscn 引用不存在的 gone.tscn）。
func _make_project(project: String, with_gone: bool = true) -> void:
	BuildPackager.remove_tree(project)
	_write(project.path_join("project.godot"), "config_version=5\n\n[application]\n\nconfig/name=\"%s\"\nconfig/features=PackedStringArray(\"4.8\")\n" % PROJECT_NAME)
	for kit_file: String in KIT_FILES:
		_write(project.path_join(kit_file.trim_prefix("res://")), FileAccess.get_file_as_string(kit_file))
	_write(project.path_join("scripts/thing.gd"), "extends Node\n")
	var icon: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	icon.fill(Color.RED)
	DirAccess.make_dir_recursive_absolute(project.path_join("scenes"))
	icon.save_png(project.path_join("scenes/icon.png"))
	_write(project.path_join("scenes/plain.tscn"), "[gd_scene format=3]\n\n[node name=\"Plain\" type=\"Node2D\"]\n")
	var refs: String = "[gd_scene load_steps=5 format=3]\n\n" \
		+ "[ext_resource type=\"Script\" path=\"res://scripts/thing.gd\" id=\"1_a\"]\n" \
		+ "[ext_resource type=\"PackedScene\" path=\"res://scenes/plain.tscn\" id=\"2_b\"]\n" \
		+ "[ext_resource type=\"Texture2D\" path=\"res://scenes/icon.png\" id=\"3_c\"]\n" \
		+ ("[ext_resource type=\"PackedScene\" path=\"res://scenes/gone.tscn\" id=\"4_d\"]\n" if with_gone else "") \
		+ "\n[node name=\"Refs\" type=\"Node2D\" unique_id=101]\nscript = ExtResource(\"1_a\")\n"
	_write(project.path_join("scenes/refs.tscn"), refs)
	_write(project.path_join("res/data.tres"), "[gd_resource type=\"Resource\" format=3]\n\n[ext_resource type=\"Script\" path=\"res://scripts/thing.gd\" id=\"1_a\"]\n\n[resource]\nscript = ExtResource(\"1_a\")\n")
	_write(project.path_join("scenes/has_uid.tscn"), "[gd_scene format=3 uid=\"uid://bexisting000\"]\n\n[node name=\"HasUid\" type=\"Node2D\" unique_id=102]\n")
	_write(project.path_join("scenes/crlf.tscn"), "[gd_scene format=3]\r\n\r\n[node name=\"Crlf\" type=\"Node2D\" unique_id=103]\r\n")
	var bom: FileAccess = FileAccess.open(project.path_join("scenes/bom.tscn"), FileAccess.WRITE)
	bom.store_buffer(PackedByteArray([0xEF, 0xBB, 0xBF]) + "[gd_scene format=3]\n\n[node name=\"Bom\" type=\"Node2D\" unique_id=104]\n".to_utf8_buffer())
	bom.close()
	_write(project.path_join("scenes/empty.tscn"), "")
	_write(project.path_join("scenes/中文 空白.tscn"), "[gd_scene format=3]\n\n[node name=\"Unicode\" type=\"Node2D\" unique_id=105]\n")
	_write(project.path_join("scenes/ext_order.tscn"), "[gd_scene load_steps=2 format=3]\n\n[ext_resource path=\"res://scripts/thing.gd\" type=\"Script\" id=\"1_a\"]\n\n[node name=\"ExtOrder\" type=\"Node2D\" unique_id=106]\nscript = ExtResource(\"1_a\")\n")
	_write(project.path_join("ignored/.gdignore"), "")
	_write(project.path_join("ignored/x.tscn"), "[gd_scene format=3]\n\n[node name=\"Ignored\" type=\"Node2D\"]\n")
	_write(project.path_join("addons/foo/x.tscn"), "[gd_scene format=3]\n\n[node name=\"Addon\" type=\"Node2D\"]\n")
	_write(project.path_join("res/not_resource.tres"), "hello\n[ext_resource type=\"Script\" path=\"res://gone_too.gd\" id=\"1_a\"]\n")
	_write(project.path_join("scenes/no_eol.tscn"), "[gd_scene format=3]\n\n[node name=\"NoEol\" type=\"Node2D\" unique_id=109]")


func _godot(project: String, args: PackedStringArray) -> BuildProcess.Outcome:
	var all: PackedStringArray = PackedStringArray(["--headless", "--path", project])
	all.append_array(args)
	return BuildProcess.new().run(OS.get_executable_path(), all, GODOT_TIMEOUT)


func _tool(project: String, args: PackedStringArray = PackedStringArray()) -> BuildProcess.Outcome:
	var all: PackedStringArray = PackedStringArray(["-s", TOOL, "--"])
	all.append_array(args)
	return _godot(project, all)


## 專案裡每個 .tscn／.tres（.godot 以外）→ 內容的 MD5。
func _snapshot(folder: String) -> Dictionary:
	var found: Dictionary = {}
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() in ["tscn", "tres"]:
			found[folder.path_join(file)] = FileAccess.get_md5(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		if sub != ".godot":
			found.merge(_snapshot(folder.path_join(sub)))
	return found


## 素材匯入時寫進 <檔名>.import 的 uid（沒有 = 空字串）。
func _imported_uid(project: String, file: String) -> String:
	var info := ConfigFile.new()
	if info.load(project.path_join(file + ".import")) != OK:
		return ""
	return String(info.get_value("remap", "uid", ""))


func _lines(project: String, file: String) -> PackedStringArray:
	return FileAccess.get_file_as_string(project.path_join(file)).split("\n")


func _first_line(project: String, file: String) -> String:
	return _lines(project, file)[0]
