## BuildPackages（packages.cfg、內容雜湊、套件被改過的檢查）與 BuildPipeline 的套件清單檢查。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_packages_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"

## sha256("a.txt\n" + sha256("x\n") + "\n" + "sub/b.gd\n" + sha256("extends Node\n") + "\n")，用 Python 算的（GodotToolBox 的 docs/adr/0005 的演算法）
const REFERENCE_HASH: String = "268fa1ef9fe8e8635df8087c2172cbb35836466c31c5285e35bb2f6f22071d64"


func _run() -> void:
	_test_hash()
	_test_file()
	_test_problems()
	_test_pipeline()


func _test_hash() -> void:
	print("[BuildPackages 內容雜湊]")
	var dir: String = _package("hash/a")
	_check(BuildPackages.content_hash(dir) == REFERENCE_HASH,
		"演算法固定：每個檔案「路徑\\n內容的 SHA-256\\n」排序串起來再算一次（其他工具算得出一樣的值）")
	_write(dir.path_join("sub/b.gd.uid"), "uid://abc")
	_write(dir.path_join("a.txt.import"), "[remap]")
	_write(dir.path_join("sub/b.gd"), "extends Node\r\n")
	_check(BuildPackages.content_hash(dir) == REFERENCE_HASH, "忽略 .uid、.import（本體檔在）與 CRLF／LF")
	_write(dir.path_join("gone.gd.uid"), "uid://old")
	_check(BuildPackages.content_hash(dir) != REFERENCE_HASH, "本體檔不在的 .uid 照一般檔案算")
	DirAccess.remove_absolute(dir.path_join("gone.gd.uid"))
	_write(dir.path_join("a.txt"), "y\n")
	_check(BuildPackages.content_hash(dir) != REFERENCE_HASH, "改一個字 → 雜湊不同")
	var partial: String = BuildPackages.content_hash(dir, PackedStringArray(["sub/b.gd"]))
	_write(dir.path_join("a.txt"), "z\n")
	_check(BuildPackages.content_hash(dir, PackedStringArray(["sub/b.gd"])) == partial, "部分複本只算清單裡的檔案")
	_check(BuildPackages.list_files(dir) == PackedStringArray(["a.txt", "sub/b.gd"]), "list_files：相對路徑、排序、略過 .uid／.import")


func _test_file() -> void:
	print("[packages.cfg 讀寫]")
	var project: String = _dir.path_join("file")
	var packages := BuildPackages.new(project)
	_check(not packages.exists() and packages.entries.is_empty() and packages.problems().is_empty(), "沒有 packages.cfg → 沒有套件、沒有問題")
	var full := BuildPackages.Entry.new("loc_kit")
	full.version = "0.4.0"
	full.commit = "abc123"
	full.sha256 = "f00"
	var partial := BuildPackages.Entry.new("fx_util")
	partial.files = PackedStringArray(["examples/z.gd", "CONFETTI.md"])
	partial.sha256 = "ba7"
	packages.entries = {"loc_kit": full, "fx_util": partial}
	DirAccess.make_dir_recursive_absolute(project)
	_check(packages.save() == OK, "save()")
	var text: String = FileAccess.get_file_as_string(packages.path())
	_check(text.find("[fx_util]") < text.find("[loc_kit]") and text.count("files=") == 1,
		"照名稱排序；整包的套件不寫 files")
	var again := BuildPackages.new(project)
	var read: BuildPackages.Entry = again.entries.get("fx_util")
	_check(again.entries.keys() == ["fx_util", "loc_kit"] and read.files == PackedStringArray(["CONFETTI.md", "examples/z.gd"])
		and read.is_partial() and (again.entries["loc_kit"] as BuildPackages.Entry).version == "0.4.0"
		and (again.entries["loc_kit"] as BuildPackages.Entry).commit == "abc123" and not (again.entries["loc_kit"] as BuildPackages.Entry).is_partial(),
		"讀回來一樣（files 排序過）")


func _test_problems() -> void:
	print("[BuildPackages.problems]")
	var project: String = _dir.path_join("game")
	_package("game/addons/demo_kit")
	_write(project.path_join("addons/part_kit/keep.gd"), "extends Node\n")
	_write(project.path_join("addons/part_kit/README.md"), "# 專案自己的說明\n")
	var packages := BuildPackages.new(project)
	var full := BuildPackages.Entry.new("demo_kit")
	full.sha256 = BuildPackages.content_hash(packages.package_dir("demo_kit"))
	var partial := BuildPackages.Entry.new("part_kit")
	partial.files = PackedStringArray(["keep.gd"])
	partial.sha256 = BuildPackages.content_hash(packages.package_dir("part_kit"), partial.files)
	packages.entries = {"demo_kit": full, "part_kit": partial}
	packages.save()
	_check(BuildPackages.new(project).problems().is_empty(), "內容和 sha256 相同 → 沒有問題")
	_write(project.path_join("addons/part_kit/README.md"), "# 改了專案自己的說明\n")
	_check(BuildPackages.new(project).problems().is_empty(), "部分複本：清單外的檔案改了不算")
	_write(project.path_join("addons/demo_kit/a.txt"), "x!\n")
	var problems: PackedStringArray = BuildPackages.new(project).problems()
	_check(problems.size() == 1 and problems[0].contains("demo_kit") and problems[0].contains("GodotToolBox"),
		"改一個字 → 指出哪個套件、說明要在 GodotToolBox 改（實際：%s）" % "；".join(problems))
	_write(project.path_join("addons/demo_kit/a.txt"), "x\n")
	DirAccess.remove_absolute(project.path_join("addons/part_kit/keep.gd"))
	problems = BuildPackages.new(project).problems()
	_check(problems.size() == 1 and problems[0].contains("part_kit") and problems[0].contains("keep.gd"), "清單裡的檔案不見了 → 說是哪個檔")
	BuildPackager.remove_tree(project.path_join("addons/part_kit"))
	problems = BuildPackages.new(project).problems()
	_check(problems.size() == 1 and problems[0].contains("addons/part_kit 不存在"), "有列、資料夾不存在")
	_write(project.path_join(BuildPackages.FILE_NAME), "[demo_kit\nversion=\"0.1.0\"\n")
	problems = BuildPackages.new(project).problems()
	_check(problems.size() == 1 and problems[0].contains("讀不懂"), "packages.cfg 讀不懂 → 失敗（不當成沒有套件）")


func _test_pipeline() -> void:
	print("[BuildPipeline 的套件清單檢查]")
	_write(_dir.path_join("export_presets.cfg"), PRESETS)
	var config: BuildConfig = _config()
	_package("addons/demo_kit")
	var packages := BuildPackages.new(_dir)
	var entry := BuildPackages.Entry.new("demo_kit")
	entry.sha256 = BuildPackages.content_hash(packages.package_dir("demo_kit"))
	packages.entries = {"demo_kit": entry}
	packages.save()
	var result: BuildPipeline.Result = BuildPipeline.new(config).check(PackedStringArray(["web"]))
	_check(result.ok and "\n".join(result.lines).contains("demo_kit"), "check：套件和 packages.cfg 相同 → 通過，並列出檢查了哪些套件")
	_write(_dir.path_join("addons/demo_kit/sub/b.gd"), "extends Node2D\n")
	result = BuildPipeline.new(config).check(PackedStringArray(["web"]))
	_check(not result.ok and "\n".join(result.lines).contains("demo_kit"), "check（-Check）：addons 改一個字 → 失敗並指出套件")
	result = BuildPipeline.new(config).test()
	_check(not result.ok and "\n".join(result.lines).contains("demo_kit"), "test（CI 每次 push 的 --tests-only）也擋")
	DirAccess.remove_absolute(_dir.path_join(BuildPackages.FILE_NAME))


## 在 _dir/rel 放一份假的套件：a.txt、sub/b.gd（REFERENCE_HASH 的內容）。
func _package(rel: String) -> String:
	var dir: String = _dir.path_join(rel)
	_write(dir.path_join("a.txt"), "x\n")
	_write(dir.path_join("sub/b.gd"), "extends Node\n")
	return dir
