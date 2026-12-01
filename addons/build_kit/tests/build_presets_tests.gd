## BuildPresets（export_presets.cfg 的檢查、寫入、備份還原）與 BuildExclusions（匯出排除清單）的測試。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_presets_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"


func _run() -> void:
	_test_exclusions()
	_test_presets()


func _test_exclusions() -> void:
	print("[BuildExclusions]")
	var config: BuildConfig = _config()
	config.exclude = PackedStringArray(["dev/*"])
	config.kit_excludes = PackedStringArray()        # fixture 放在 tests/ 底下，平常會被排除
	config.shipped_dirs = PackedStringArray([FIXTURE + "shipped"])
	config.prune_dirs = PackedStringArray([FIXTURE + "assets"])
	var exclusions := BuildExclusions.new(config)
	var excluded: PackedStringArray = exclusions.compute()
	var prefix: String = FIXTURE.trim_prefix("res://")
	_check(exclusions.is_shipped(FIXTURE + "assets/used.tres") and not excluded.has(prefix + "assets/used.tres"), "資源相依找得到的留下")
	_check(not excluded.has(prefix + "assets/literal.txt"), "設定檔裡的 \"res://…\" 字串找得到的留下")
	_check(excluded.has(prefix + "assets/unused.txt") and excluded.has(prefix + "assets/sub/deep.txt"), "沒用到的（含子資料夾）排除")
	_check(not excluded.has(prefix + "assets/hidden/skip.txt"), ".gdignore 的資料夾不看（Godot 本來就不匯出）")
	_check(excluded.has("dev/*"), "固定樣式一定在清單裡")


func _test_presets() -> void:
	print("[BuildPresets]")
	var path: String = _dir.path_join("export_presets.cfg")
	var backup: String = _dir.path_join(BuildPresets.BACKUP)
	_write(path, PRESETS)
	var presets := BuildPresets.new(_dir)
	var wanted: Dictionary = {"web": "Web", "windows": "Windows"}
	_check(presets.platform_of("Windows") == "Windows Desktop" and presets.problems(wanted).is_empty(), "標準的 preset 沒有問題")
	var all: String = "\n".join(presets.problems({"web": "Windows", "windows": "Mac"}))
	_check(all.contains("沒有名為「Mac」") and all.contains("平台是 Windows Desktop"), "找不到 preset、平台不對")
	_write(path, PRESETS.replace("thread_support=false", "thread_support=true").replace("extensions_support=false", "extensions_support=true"))
	all = "\n".join(BuildPresets.new(_dir).problems(wanted))
	_check(all.contains("執行緒") and all.contains("GDExtension"), "Web 開了執行緒或 GDExtension 會指出來（標準是關閉）")
	_write(path, PRESETS)
	_write(_dir.path_join("project.godot"), PROJECT_GODOT)
	_check(BuildPresets.new(_dir).problems({"android": "Android", "ios": "iOS"}).is_empty(), "標準的 Android、iOS preset 沒有問題")
	_write(_dir.path_join("project.godot"), "config_version=5\n")
	all = "\n".join(BuildPresets.new(_dir).problems({"android": "Android", "ios": "iOS"}))
	_check(all.contains("ETC2") and all.count("ETC2") == 1, "手機目標要開 ETC2/ASTC（專案設定，android、ios 共用一則）")
	_check(BuildPresets.new(_dir).problems({"web": "Web"}).is_empty(), "只建 web 不檢查 ETC2")
	_write(_dir.path_join("project.godot"), PROJECT_GODOT)
	_check("\n".join(BuildPresets.new(_dir).problems({"android": "Web"})).contains("Android"), "android 用了不是 Android 平台的 preset")
	_write(path, PRESETS.replace("use_gradle_build=false", "use_gradle_build=true").replace("com.curtislo226.demo", "com.example.$genname"))
	all = "\n".join(BuildPresets.new(_dir).problems({"android": "Android"}))
	_check(all.contains("Gradle") and all.contains("com.<github帳號>"), "Android 開了 Gradle build、App 識別碼還是預設值會指出來")
	_write(path, PRESETS.replace("export_project_only=true", "export_project_only=false").replace("ABCDE12345", "")
		.replace("bundle_identifier=\"com.curtislo226.demo\"", "bundle_identifier=\"com.example.game\""))
	all = "\n".join(BuildPresets.new(_dir).problems({"ios": "iOS"}))
	_check(all.contains("export_project_only") and all.contains("Team ID") and all.contains("com.<github帳號>"),
		"iOS 沒勾只匯出 Xcode 專案、沒填 Team ID、Bundle ID 是預設值會指出來")
	_write(path, PRESETS)
	_write(_dir.path_join("project.godot"), "config_version=5\n")
	_check(BuildPresets.new(_dir).problems({"macos": "macOS"}).is_empty(), "標準的 macOS preset 沒有問題（桌面平台，不要求 ETC2/ASTC）")
	_write(path, PRESETS.replace("binary_format/architecture=\"universal\"\ncodesign/codesign=1\napplication/bundle_identifier=\"com.curtislo226.demo\"",
		"binary_format/architecture=\"arm64\"\ncodesign/codesign=0\napplication/bundle_identifier=\"com.example.$genname\""))
	all = "\n".join(BuildPresets.new(_dir).problems({"macos": "macOS"}))
	_check(all.contains("universal") and all.contains("簽章") and all.contains("com.<github帳號>"),
		"macOS 不是 universal、沒開簽章、Bundle ID 是預設值會指出來：%s" % all)
	_write(_dir.path_join("project.godot"), PROJECT_GODOT)
	_write(path, PRESETS)
	presets = BuildPresets.new(_dir)
	presets.apply(wanted, PackedStringArray(["dev/*", "assets/a.png"]), BuildVersion.parse("v1.2.3-4-gabcdef0"))
	var file := ConfigFile.new()
	file.load(path)
	_check(file.get_value("preset.0", "exclude_filter") == "dev/*,assets/a.png" and file.get_value("preset.1", "exclude_filter") == "dev/*,assets/a.png",
		"每個 preset 都寫入排除清單")
	_check(file.get_value("preset.1.options", "application/file_version") == "1.2.3.4" and not file.has_section_key("preset.0.options", "application/file_version"),
		"只有 Windows 寫入檔案版本")
	_check(file.get_value("preset.2.options", "version/code") == 1, "沒被要求的 preset（Android）不動")
	_check(FileAccess.get_file_as_string(backup) == PRESETS, "寫入前先備份原檔")
	_check(presets.restore() == OK and FileAccess.get_file_as_string(path) == PRESETS and not FileAccess.file_exists(backup),
		"restore：位元組完全相同、刪掉備份")
	presets = BuildPresets.new(_dir)
	presets.apply({"android": "Android"}, PackedStringArray(["dev/*"]), BuildVersion.parse("v1.2.3-4-gabcdef0"))
	file.load(path)
	_check(file.get_value("preset.2.options", "version/name") == "1.2.3-dev.4+abcdef0" and file.get_value("preset.2.options", "version/code") == 10203004,
		"Android 寫入 version/name 與 versionCode")
	presets.restore()
	presets = BuildPresets.new(_dir)
	presets.apply({"ios": "iOS"}, PackedStringArray(), BuildVersion.parse("v1.2.3-4-gabcdef0"))
	file.load(path)
	_check(file.get_value("preset.3.options", "application/short_version") == "1.2.3" and file.get_value("preset.3.options", "application/version") == "10203004",
		"iOS 寫入 short_version（三段數字）與 version（遞增的整數，和 Android 的 versionCode 一樣）")
	presets.restore()
	presets = BuildPresets.new(_dir)
	presets.apply({"macos": "macOS"}, PackedStringArray(), BuildVersion.parse("v1.2.3-4-gabcdef0"))
	file.load(path)
	_check(file.get_value("preset.4.options", "application/short_version") == "1.2.3" and file.get_value("preset.4.options", "application/version") == "10203004",
		"macOS 寫入 short_version 與 version（和 iOS 同一組）")
	presets.restore()
	presets = BuildPresets.new(_dir)
	presets.apply(wanted, PackedStringArray(["x"]), BuildVersion.parse(""))   # 之後「當掉」：沒有 restore
	_check(BuildPresets.recover(_dir) and FileAccess.get_file_as_string(path) == PRESETS and not FileAccess.file_exists(backup),
		"建置中途被強制結束：下一次 recover() 從備份還原")
	_check(not BuildPresets.recover(_dir), "沒有備份時 recover() 什麼都不做")
	_check(not BuildPresets.new(_dir.path_join("none")).problems(wanted).is_empty(), "沒有 export_presets.cfg")
