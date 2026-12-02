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
	_test_changelog()
	_test_upstream_versions()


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


const CHANGELOG: String = """# demo_kit 更新紀錄

## [Unreleased]

### 下游要做的事

- 還沒發布的不算

## [0.5.0] - 2026-12-01

### Added

- 新功能：1.0.0 不是版本

## [0.4.1] - 2026-11-30

### 下游要做的事

- 改 build.cfg

## [0.4.0] - 2026-11-20

- 舊的
"""


func _test_changelog() -> void:
	print("[BuildChangelog]")
	_check(BuildChangelog.latest_version(CHANGELOG) == "0.5.0", "最新版本 = 第一個有版本號的標題（Unreleased 不算）")
	_check(BuildChangelog.latest_version(CHANGELOG.replace("\n", "\r\n")) == "0.5.0", "CRLF 也讀得懂")
	_check(BuildChangelog.latest_version("# x\n\n## [Unreleased]\n\n- 還沒發布\n") == "", "只有 Unreleased → 沒有版本號")
	_check(BuildChangelog.latest_version("") == "", "空的 CHANGELOG → 沒有版本號")
	var fenced: String = CHANGELOG.replace("- 新功能：1.0.0 不是版本", "```markdown\n## [9.0.0] - 範例\n### 下游要做的事\n```")
	_check(BuildChangelog.latest_version(fenced.replace("## [Unreleased]", "## [Unreleased]\n\n```\n## [8.0.0]\n```")) == "0.5.0"
		and not BuildChangelog.has_actions(fenced, "0.4.1", "0.5.0"), "``` 圍起來的範例不算版本、不算下游要做的事")
	_check(BuildChangelog.has_actions(CHANGELOG, "0.4.0", "0.5.0"), "0.4.0 → 0.5.0 之間的 0.4.1 有「下游要做的事」")
	_check(not BuildChangelog.has_actions(CHANGELOG, "0.4.1", "0.5.0"), "0.4.1 → 0.5.0：0.4.1 自己不算（已經升過），0.5.0 沒有")
	_check(not BuildChangelog.has_actions(CHANGELOG, "0.5.0", "0.5.0"), "同一版 → 沒有要做的事（Unreleased 的不算）")
	_check(BuildChangelog.compare_versions("0.4.1", "0.5.0") < 0 and BuildChangelog.compare_versions("0.10.0", "0.9.0") > 0
		and BuildChangelog.compare_versions("0.5", "0.5.0") == 0, "版本號逐段比數字（0.10.0 > 0.9.0、0.5 = 0.5.0）")


func _test_upstream_versions() -> void:
	print("[-Check 的上游版本比對]")
	var root: String = _dir.path_join("down")
	var game: BuildConfig = _project_at(root.path_join("game"), "0.4.0")
	var result: BuildPipeline.Result = BuildPipeline.new(game).check(PackedStringArray(["web"]))
	_check(result.ok and _lines_with(result, "略過版本比對").size() == 1 and _lines_with(result, "→").is_empty(),
		"旁邊沒有 ../GodotToolBox → 一行「略過版本比對」、照樣通過：%s" % result.lines)
	_write(root.path_join("GodotToolBox/addons/demo_kit/CHANGELOG.md"), CHANGELOG)
	result = BuildPipeline.new(game).check(PackedStringArray(["web"]))
	var behind: PackedStringArray = _lines_with(result, "demo_kit 0.4.0 → 0.5.0")
	_check(result.ok and behind.size() == 1 and behind[0].contains("有「下游要做的事」") and behind[0].contains("CHANGELOG.md"),
		"落後、落後的版本裡有「下游要做的事」→ 一行提醒並註明、照樣通過：%s" % result.lines)
	game = _project_at(root.path_join("game"), "0.4.1")
	behind = _lines_with(BuildPipeline.new(game).check(PackedStringArray(["web"])), "demo_kit 0.4.1 → 0.5.0")
	_check(behind.size() == 1 and not behind[0].contains("下游要做的事"), "落後、但之間沒有「下游要做的事」→ 提醒不註明：%s" % behind)
	game = _project_at(root.path_join("game"), "0.5.0")
	result = BuildPipeline.new(game).check(PackedStringArray(["web"]))
	_check(result.ok and _lines_with(result, "→").is_empty() and _lines_with(result, "略過版本比對").is_empty(), "版本相同 → 沒有提醒：%s" % result.lines)
	var upstream: BuildConfig = _project_at(root.path_join("GodotToolBox"), "0.1.0")
	result = BuildPipeline.new(upstream).check(PackedStringArray(["web"]))
	_check(result.ok and _lines_with(result, "→").is_empty() and _lines_with(result, "略過版本比對").is_empty(),
		"在上游自己跑 -Check → 不比對版本：%s" % result.lines)
	BuildPackager.remove_tree(root)


## 在 dir 放一個用 demo_kit（版本 version）的假專案：build.cfg、export_presets.cfg、addons/demo_kit、packages.cfg。
func _project_at(dir: String, version: String) -> BuildConfig:
	var config: BuildConfig = _config()
	_write(dir.path_join("build.cfg"), FileAccess.get_file_as_string(config.path))
	_write(dir.path_join("export_presets.cfg"), PRESETS)
	_write(dir.path_join("addons/demo_kit/a.txt"), "x\n")
	var packages := BuildPackages.new(dir)
	var entry := BuildPackages.Entry.new("demo_kit")
	entry.version = version
	entry.sha256 = BuildPackages.content_hash(packages.package_dir("demo_kit"))
	packages.entries = {"demo_kit": entry}
	packages.save()
	return BuildConfig.load_from(dir.path_join("build.cfg"))


func _lines_with(result: BuildPipeline.Result, text: String) -> PackedStringArray:
	return PackedStringArray(Array(result.lines).filter(func(line: String) -> bool: return line.contains(text)))
