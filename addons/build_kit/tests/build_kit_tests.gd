## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_kit_tests.gd
## 不真的匯出（那要匯出模板、幾十秒）；真的建置用 ./build.ps1 驗證。只在 user://build_kit_tests/ 讀寫。
extends SceneTree

const DIR: String = "user://build_kit_tests/"
const FIXTURE: String = "res://addons/build_kit/tests/fixture/"
const PRESETS: String = """[preset.0]

name="Web"
platform="Web"
exclude_filter=""

[preset.0.options]

variant/thread_support=false
variant/extensions_support=false

[preset.1]

name="Windows"
platform="Windows Desktop"
exclude_filter=""

[preset.1.options]

application/file_version=""
application/product_version=""

[preset.2]

name="Android"
platform="Android"
exclude_filter=""

[preset.2.options]

gradle_build/use_gradle_build=false
package/unique_name="com.curtislo226.demo"
version/code=1
version/name="1.0"

[preset.3]

name="iOS"
platform="iOS"
exclude_filter=""

[preset.3.options]

application/export_project_only=true
application/app_store_team_id="ABCDE12345"
application/bundle_identifier="com.curtislo226.demo"
application/short_version="1.0"
application/version="1"
"""
const PROJECT_GODOT: String = "config_version=5\n\n[rendering]\n\ntextures/vram_compression/import_etc2_astc=true\n"

## 假的 adb（BuildDevice 的 runner）：照指令前綴回傳寫好的輸出、記錄每次呼叫（不含 -s <serial>）、假的時鐘（sleep 只把時間往前推）。
## 同一個前綴給好幾個輸出時依序使用，用完後重複最後一個。輸出可以是字串（結束代碼 0）或 [結束代碼, 字串]；沒寫到的指令回傳 [0, ""]。
class FakeAdb extends BuildDevice.Runner:
	var replies: Array = []
	var calls: PackedStringArray = PackedStringArray()
	var clock: float = 0.0

	func _init(logcat: Array = ["8 / 8 通過"], devices: String = "List of devices attached\nemulator-5554\tdevice\n") -> void:
		reply("devices", [devices])
		reply("install", ["Performing Streamed Install\nSuccess\n"])
		reply("shell pm clear", ["Success"])
		reply("shell am start", ["Starting: Intent { act=android.intent.action.MAIN }"])
		reply("shell dumpsys window displays", ["  init=1080x2400 420dpi cur=2400x1080 app=2400x1036"])
		reply("logcat -d", logcat)

	## 後加的優先（同一個前綴可以蓋掉預設的）
	func reply(prefix: String, outputs: Array) -> FakeAdb:
		replies.push_front([prefix, outputs.duplicate()])
		return self

	func run(_program: String, args: PackedStringArray) -> Array:
		var command: String = RegEx.create_from_string("^-s \\S+ ").sub(" ".join(args), "")
		calls.append(command)
		for entry: Array in replies:
			if command.begins_with(String(entry[0])):
				var outputs: Array = entry[1]
				var output: Variant = outputs[0] if outputs.size() == 1 else outputs.pop_front()
				return output if output is Array else [0, output]
		return [0, ""]

	func sleep(seconds: float) -> void:
		clock += seconds

	func now() -> float:
		return clock

	func count(prefix: String) -> int:
		return Array(calls).filter(func(call: String) -> bool: return call.begins_with(prefix)).size()


var _fail: int = 0
var _n: int = 0
var _dir: String = ""


func _check(cond: bool, what: String) -> void:
	_n += 1
	if not cond:
		_fail += 1
	print("  %s %s" % ["ok  " if cond else "FAIL", what])


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_dir = ProjectSettings.globalize_path(DIR)
	_test_version()
	_test_config()
	_test_exclusions()
	_test_presets()
	_test_packager()
	_test_info()
	_test_installer()
	_test_verdict()
	_test_android()
	_test_ios()
	_test_pipeline()
	_test_device()
	_test_runner()
	BuildPackager.remove_tree(_dir)
	print("\n%d / %d 通過" % [_n - _fail, _n])
	quit(1 if _fail > 0 else 0)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## 在 user://build_kit_tests/ 放一份 build.cfg（從樣板，填名稱與目前的 Godot 版本），可以覆寫某幾行。
func _config(overrides: Dictionary = {}) -> BuildConfig:
	var text: String = FileAccess.get_file_as_string("res://addons/build_kit/templates/build.cfg")
	text = text.replace("{name}", "Demo").replace("{godot_version}", BuildConfig.running_godot_version())
	for key: String in overrides:
		text = RegEx.create_from_string("(?m)^%s=.*$" % key).sub(text, "%s=%s" % [key, overrides[key]])
	_write(_dir.path_join("build.cfg"), text)
	return BuildConfig.load_from(_dir.path_join("build.cfg"))


func _test_version() -> void:
	print("[BuildVersion]")
	var release: BuildVersion = BuildVersion.parse("v0.4.2-0-ga1b2c3d")
	_check(release.is_release() and release.text() == "0.4.2", "就在 tag 上 → 正式版 0.4.2")
	var dev: BuildVersion = BuildVersion.parse("v0.4.2-7-ga1b2c3d")
	_check(not dev.is_release() and dev.text() == "0.4.2-dev.7+a1b2c3d", "tag 之後 7 個 commit → 0.4.2-dev.7+a1b2c3d")
	_check(dev.windows_file_version() == "0.4.2.7" and dev.file_text() == "0.4.2-dev.7_a1b2c3d", "exe 檔案版本四段、檔名把 + 換掉")
	var dirty: BuildVersion = BuildVersion.parse("v1.0-0-gabcdef0", 0, "", true)
	_check(not dirty.is_release() and dirty.text() == "1.0.0-dev.0+abcdef0.dirty", "tag 上但有沒提交的修改 → 不是正式版、標 .dirty")
	var none: BuildVersion = BuildVersion.parse("", 42, "1234567")
	_check(not none.has_tag and none.text() == "0.0.0-dev.42+1234567", "沒有 tag → 0.0.0-dev.<commit 數>+hash")
	_check(release.android_version_code() == 402000 and dev.android_version_code() == 402007 and none.android_version_code() == 42,
		"Android versionCode：0.4.2 → 402000、之後 7 個 commit → 402007、沒有 tag → commit 數")
	_check(BuildVersion.parse("v1.0-0-gabcdef0").android_version_code() > BuildVersion.parse("v0.99.99-998-gabcdef0").android_version_code(),
		"versionCode 隨版本遞增（新版裝得上去）")
	_check(BuildVersion.parse("fatal: not a git repository").text() == "0.0.0-dev.0+nogit", "不是 git repo 也有版本，不會當掉")
	var here: BuildVersion = BuildVersion.from_git(ProjectSettings.globalize_path("res://"))
	_check(here.commit.length() == 7, "讀這個 repo 的 git：%s" % here.text())


func _test_config() -> void:
	print("[BuildConfig]")
	var config: BuildConfig = _config()
	_check(config.problems().is_empty(), "樣板填好名稱與版本就沒有問題：%s" % config.problems())
	_check(config.name == "Demo" and config.targets == PackedStringArray(["web", "windows"]) and config.presets["windows"] == "Windows",
		"讀到名稱、平台、preset 名稱")
	_check(config.project_dir() == _dir.trim_suffix("/"), "專案資料夾 = build.cfg 所在的資料夾")
	var all: String = "\n".join(_config({"name": "\"My Game\"", "godot_version": "\"4.8\"", "targets": "PackedStringArray(\"web\", \"mac\")",
		"target": "\"no slash\""}).problems())
	_check(all.contains("不能當檔名") and all.contains("godot_version") and all.contains("「mac」") and all.contains("[itch]"),
		"名稱有空白、版本格式、不支援的平台、itch 格式都會指出來")
	var android: BuildConfig = _config({"targets": "PackedStringArray(\"web\", \"android\")"})
	_check(android.problems().is_empty() and android.presets["android"] == "Android" and android.itch_channels["android"] == "",
		"android 是手機目標：preset 預設「Android」、itch 預設不上傳")
	var ios: BuildConfig = _config({"targets": "PackedStringArray(\"android\", \"ios\")"})
	_check(ios.problems().is_empty() and ios.presets["ios"] == "iOS" and BuildConfig.MOBILE_TARGETS.has("ios"),
		"ios 也是手機目標：build.cfg 認得、preset 預設「iOS」（build.cfg 跨機器共用，在哪台機器能建由工具鏈決定）")
	_check(BuildConfig.TARGETS == PackedStringArray(BuildConfig.PLATFORMS.keys()), "平台清單只有一份（BuildConfig.PLATFORMS）")
	_check(config.android_sdk_packages.has("build-tools;36.1.0") and config.android_sdk_packages.has("platforms;android-36"),
		"[android] sdk_packages：Godot 匯出要的 SDK 套件（樣板是 4.8 的版本；本機檢查與 CI 安裝都讀它）")
	var mixed: BuildConfig = _config({"targets": "PackedStringArray(\"web\", \"windows\", \"android\", \"ios\")"})
	_check(mixed.select(PackedStringArray(), true, false) == PackedStringArray(["web", "windows"]), "select：--no-mobile 拿掉手機目標")
	_check(mixed.select(PackedStringArray(["web", "linux"]), false, true) == PackedStringArray(["web"]), "select：--if-configured 拿掉 build.cfg 沒有的平台")
	var mobile_only: BuildConfig = _config({"targets": "PackedStringArray(\"android\", \"ios\")"})
	_check(mobile_only.select(PackedStringArray(["web"]), true, true).is_empty() and mobile_only.select(PackedStringArray(), true, false).is_empty(),
		"select：只有手機目標的專案在 CI 的桌面建置 → 沒有要建的（build.gd 略過、不算失敗）")
	_check(BuildConfig.load_from(_dir.path_join("nothing.cfg")).problems()[0].contains("讀不到"), "沒有 build.cfg")
	_check(_config({"prune_dirs": "PackedStringArray(\"assets/\", \"res://ui/\", \"/art\")"}).prune_dirs == PackedStringArray(["res://assets", "res://ui", "res://art"]),
		"prune_dirs 寫相對路徑也從專案根目錄算（assets/ → res://assets）")
	_check(config.fixed_excludes().has("addons/build_kit/tools/*") and config.fixed_excludes().has("addons/gut/*"),
		"固定排除：設定的樣式＋build_kit 自己的工具")
	for version: String in ["4.8-stable", "4.8.1-rc2", "4.9-beta3"]:
		_check(_config({"godot_version": "\"%s\"" % version}).problems().is_empty(), "接受 godot_version %s" % version)
	_config()
	var with_env: String = FileAccess.get_file_as_string(_dir.path_join("build.cfg")).replace("[test_env]\n", "[test_env]\n\nLANG_CODE=\"en\"\n")
	_write(_dir.path_join("build.cfg"), with_env)
	_check(BuildConfig.load_from(_dir.path_join("build.cfg")).test_env == {"LANG_CODE": "en"}, "[test_env] 讀成環境變數")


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
	presets.apply(wanted, PackedStringArray(["x"]), BuildVersion.parse(""))   # 之後「當掉」：沒有 restore
	_check(BuildPresets.recover(_dir) and FileAccess.get_file_as_string(path) == PRESETS and not FileAccess.file_exists(backup),
		"建置中途被強制結束：下一次 recover() 從備份還原")
	_check(not BuildPresets.recover(_dir), "沒有備份時 recover() 什麼都不做")
	_check(not BuildPresets.new(_dir.path_join("none")).problems(wanted).is_empty(), "沒有 export_presets.cfg")


func _test_packager() -> void:
	print("[BuildPackager]")
	var source: String = _dir.path_join("pack/web")
	_write(source.path_join("index.html"), "<html>")
	_write(source.path_join("sub/a.txt"), "a")
	_write(source.path_join(".hidden"), "h")
	_write(_dir.path_join("LICENSE.txt"), "license")
	var zip: String = _dir.path_join("pack/out.zip")
	_check(BuildPackager.zip_dir(source, zip, {"LICENSE.txt": _dir.path_join("LICENSE.txt")}) == OK, "壓縮成功")
	var reader := ZIPReader.new()
	reader.open(zip)
	var files: PackedStringArray = PackedStringArray(Array(reader.get_files()).filter(func(f: String) -> bool: return not f.ends_with("/")))
	files.sort()
	_check(files == PackedStringArray([".hidden", "LICENSE.txt", "index.html", "sub/a.txt"]) and reader.read_file("sub/a.txt").get_string_from_utf8() == "a",
		"zip 裡有資料夾的檔案（含子資料夾、點開頭的檔案）與額外檔案：%s" % files)
	reader.close()
	_check(BuildPackager.zip_dir(source, zip, {"X": _dir.path_join("missing.txt")}) != OK, "額外檔案不存在時失敗")
	var builds: String = _dir.path_join("builds")
	_write(builds.path_join("ElementPath_20261116_ver0.1_web").path_join("index.html"), "舊流程的輸出")
	for name: String in ["old", "mid", "new"]:
		_write(builds.path_join(name).path_join("build_info.json"), name)
		OS.delay_msec(1100)                              # 修改時間以秒為單位
	_check(BuildPackager.prune(builds, 2) == PackedStringArray(["old"]) and DirAccess.dir_exists_absolute(builds.path_join("new"))
		and DirAccess.dir_exists_absolute(builds.path_join("mid")), "只留最新的 2 次建置")
	_check(DirAccess.dir_exists_absolute(builds.path_join("ElementPath_20261116_ver0.1_web")), "不是 build_kit 建的資料夾（沒有 build_info.json）不碰")


func _test_info() -> void:
	print("[BuildInfo]")
	BuildInfo.refresh(_dir.path_join("nothing.tres"))
	_check(BuildInfo.version() == "dev" and BuildInfo.label() == "dev" and not BuildInfo.is_release(), "沒有建置資訊 → dev")
	var path: String = _dir.path_join("info.tres")
	BuildInfo.write(path, {"version": "0.4.2", "release": true, "commit": "a1b2c3d", "date": "2026-11-18", "godot_version": "4.8-dev6"})
	BuildInfo.refresh(path)
	_check(BuildInfo.label() == "v0.4.2" and BuildInfo.commit() == "a1b2c3d" and BuildInfo.date() == "2026-11-18", "正式版 → v0.4.2")
	BuildInfo.write(path, {"version": "0.4.2-dev.7+a1b2c3d", "release": false})
	BuildInfo.refresh(path)
	_check(BuildInfo.label() == "0.4.2-dev.7+a1b2c3d", "開發版照原樣")
	BuildInfo.refresh()


func _test_installer() -> void:
	print("[BuildInstaller]")
	var root: String = _dir.path_join("new_project")
	DirAccess.make_dir_recursive_absolute(root)
	_write(root.path_join(".gitignore"), ".godot/\r\n/build/\r\n")
	var done: String = "\n".join(BuildInstaller.install(root, "My Game", "4.8-dev6"))
	_check(FileAccess.file_exists(root.path_join(".github/workflows/build_kit.yml")) and FileAccess.file_exists(root.path_join(".github/actions/setup-godot/action.yml"))
		and FileAccess.file_exists(root.path_join("build.ps1")) and FileAccess.file_exists(root.path_join("build.sh")),
		"寫入 build.ps1、build.sh（Mac）、CI workflow、setup-godot action")
	var config: BuildConfig = BuildConfig.load_from(root.path_join("build.cfg"))
	_check(config.name == "MyGame" and config.godot_version == "4.8-dev6", "build.cfg 填好名稱（去掉空白）與 Godot 版本")
	var ignore: String = FileAccess.get_file_as_string(root.path_join(".gitignore"))
	_check(ignore.count("/build/") == 1 and ignore.contains("build_info.gen.tres*") and done.contains("加上"), ".gitignore 補上沒有的行、不重複（CRLF 也認得）")
	_write(root.path_join("build.ps1"), "mine")
	BuildInstaller.install(root, "My Game", "4.8-dev6")
	_check(FileAccess.get_file_as_string(root.path_join("build.ps1")) == "mine", "已經存在的檔案不覆蓋")
	BuildInstaller.install(root, "My Game", "4.8-dev6", true)
	var ps1: PackedByteArray = FileAccess.get_file_as_bytes(root.path_join("build.ps1"))
	_check(FileAccess.get_file_as_string(root.path_join("build.ps1")) != "mine", "force 才覆蓋")
	var ascii: bool = true
	for byte: int in ps1:
		ascii = ascii and byte < 128
	_check(ascii, "build.ps1 只有 ASCII（PowerShell 5.1 才讀得對）")


func _test_verdict() -> void:
	print("[BuildTestVerdict]")
	var v: BuildTestVerdict = BuildTestVerdict.judge(0, "...\n12 / 12 通過\n")
	_check(v.ok and v.passed == 12 and v.total == 12, "「N / M 通過」全過 → 通過")
	_check(not BuildTestVerdict.judge(0, "11 / 12 通過").ok, "結束代碼 0 但 11 / 12 → 失敗")
	_check(not BuildTestVerdict.judge(0, "0 / 0 通過").ok, "0 項 → 失敗")
	_check(not BuildTestVerdict.judge(0, "").ok, "沒有輸出 → 失敗")
	_check(not BuildTestVerdict.judge(1, "5 / 5 通過").ok, "數量全過但結束代碼 1 → 失敗")
	v = BuildTestVerdict.judge(0, "SCRIPT ERROR: Invalid call\n5 / 5 通過")
	_check(not v.ok and v.reason.contains("Invalid call"), "輸出有腳本錯誤的標記 → 失敗，原因帶錯誤內容（標籤不能寫出那個字，否則測試總管會判這支測試失敗）")
	_check(not BuildTestVerdict.judge(0, "5 / 5 通過", true).ok, "逾時 → 失敗")
	_check(BuildTestVerdict.judge(0, "128 passed, 0 failed").ok and not BuildTestVerdict.judge(0, "127 passed, 1 failed").ok,
		"「N passed, M failed」")
	v = BuildTestVerdict.judge(0, "  通過  a.gd 3 / 3 項\n\n12 / 12 個測試套件通過（略過 13 個需要 GPU 的）\nRUN-ALL-TESTS: PASS 12/12")
	_check(v.ok and v.total == 12, "測試總管的 RUN-ALL-TESTS 行")
	_check(not BuildTestVerdict.judge(0, "RUN-ALL-TESTS: FAIL 11/12").ok, "測試總管 FAIL 11/12 → 失敗")
	var gut: String = "Totals\n------\nScripts              4\nTests                9\nPassing Tests        7\nRisky/Pending        2\nAsserts             30\n---- 2 pending/risky tests. ----"
	_check(BuildTestVerdict.judge(0, gut).ok, "GUT：Risky／Pending 不算失敗（和 GUT 一樣）")
	gut = "Tests                9\n[0mPassing Tests        8\nFailing Tests        1[0m\n---- 1 failing tests ----"
	v = BuildTestVerdict.judge(0, gut)
	_check(not v.ok and v.passed == 8 and v.total == 9, "GUT：Failing Tests 1（含 ANSI 色碼）→ 8 / 9 失敗")
	_check(not BuildTestVerdict.judge(0, "Nothing was run.\nTests                0").ok, "GUT：沒有跑任何測試 → 失敗")


## 假的 Android 工具鏈（都在 user://build_kit_tests/android/）：SDK、JDK、匯出模板、debug keystore、editor settings。
func _android_machine(settings: Dictionary = {}, java_version: String = "25.0.4") -> BuildAndroid:
	var root: String = _dir.path_join("android")
	_write(root.path_join("sdk/platform-tools/adb"), "")
	_write(root.path_join("jdk/bin/java"), "")
	_write(root.path_join("jdk/release"), "JAVA_VERSION=\"%s\"\n" % java_version)
	_write(root.path_join("templates/android_debug.apk"), "")
	_write(root.path_join("data/keystores/debug.keystore"), "")
	var lines: PackedStringArray = PackedStringArray(["[gd_resource type=\"EditorSettings\" format=3]", "", "[resource]", ""])
	var sdk: String = root.path_join("sdk")
	if OS.get_name() == "Windows":
		sdk = sdk.replace("/", "\\\\")              # editor settings 存成 C:\Users\…（跳脫過的反斜線）
	var values: Dictionary = {"export/android/android_sdk_path": sdk,
		"export/android/java_sdk_path": root.path_join("jdk")}
	values.merge(settings, true)
	for key: String in values:
		if values[key] != null:
			lines.append("%s = \"%s\"" % [key, values[key]])
	_write(root.path_join("editor_settings-4.8.tres"), "\n".join(lines) + "\n")
	var machine := BuildAndroid.new()
	machine.editor_settings = root.path_join("editor_settings-4.8.tres")
	machine.templates_dir = root.path_join("templates")
	machine.data_dir = root.path_join("data")
	machine.env = {}
	return machine


func _test_android() -> void:
	print("[BuildAndroid]")
	var root: String = _dir.path_join("android")
	var machine: BuildAndroid = _android_machine()
	_check(machine.problems(true).is_empty(), "SDK、JDK、模板、debug keystore、ETC2 都在 → debug 可以建：%s" % machine.problems(true))
	DirAccess.remove_absolute(root.path_join("templates/android_debug.apk"))
	var all: String = "\n".join(machine.problems(true))
	_check(all.contains("android_debug.apk") and all.contains("匯出模板"), "少了 android 匯出模板")
	_check(all.contains("sop/mobile_export"), "問題訊息指向 SOP")
	all = "\n".join(_android_machine({"export/android/android_sdk_path": ""}).problems(true))
	_check(all.contains("Android SDK"), "editor settings 沒填 Android SDK")
	all = "\n".join(_android_machine({"export/android/java_sdk_path": root.path_join("nothing")}).problems(true))
	_check(all.contains("JDK") and all.contains("nothing"), "JDK 路徑不存在")
	all = "\n".join(_android_machine({}, "1.8.0_402").problems(true))
	_check(all.contains("JDK") and all.contains("1.8"), "JDK 8 太舊（Godot 要 17 以上）")
	machine = _android_machine({"export/android/java_sdk_path": null})
	_check(not machine.problems(true).is_empty(), "editor settings 沒有 JDK 這一項、也沒有 JAVA_HOME → 有問題")
	machine.env = {"JAVA_HOME": root.path_join("jdk")}
	_check(machine.problems(true).is_empty(), "editor settings 沒有這一項時用 JAVA_HOME（和 Godot 一樣；CI 用這個）")
	machine = _android_machine()
	DirAccess.remove_absolute(root.path_join("data/keystores/debug.keystore"))
	_check("\n".join(machine.problems(true)).contains("debug.keystore"), "debug keystore 不存在（Godot 不會自己產生）")
	machine = _android_machine()
	_write(root.path_join("templates/android_release.apk"), "")
	all = "\n".join(machine.problems(false))
	_check(all.contains("GODOT_ANDROID_KEYSTORE_RELEASE_PATH"), "release 沒設 keystore 環境變數 → 明確失敗，說要設哪些")
	_write(root.path_join("release.keystore"), "")
	machine.env = {"GODOT_ANDROID_KEYSTORE_RELEASE_PATH": root.path_join("release.keystore"),
		"GODOT_ANDROID_KEYSTORE_RELEASE_USER": "me", "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD": "x"}
	_check(machine.problems(false).is_empty(), "release keystore 從環境變數讀（不進 repo）")
	machine = _android_machine()
	machine.sdk_packages = PackedStringArray(["build-tools;36.1.0", "platforms;android-36"])
	_write(root.path_join("sdk/platforms/android-36/android.jar"), "")
	all = "\n".join(machine.problems(true))
	_check(all.contains("build-tools;36.1.0") and all.contains("sdkmanager") and not all.contains("android-36\""),
		"build.cfg 要的 SDK 套件沒裝 → 指出哪一個與 sdkmanager 指令（4.8-dev6 要 build-tools 36.1.0，Android Studio 預設只裝 36.0.0）")
	_write(root.path_join("sdk/build-tools/36.1.0/apksigner"), "")
	_check(machine.problems(true).is_empty(), "SDK 套件都在 → 沒問題")
	machine = _android_machine()
	DirAccess.remove_absolute(root.path_join("data/keystores/debug.keystore"))
	_write(root.path_join("ci.keystore"), "")
	machine.env = {"GODOT_ANDROID_KEYSTORE_DEBUG_PATH": root.path_join("ci.keystore")}
	_check(machine.problems(true).is_empty(), "debug keystore 也可以用 GODOT_ANDROID_KEYSTORE_DEBUG_PATH（CI 臨時產生的）")
	_check(machine.export_file("Demo", "0.4.2") == "Demo-0.4.2-android.apk" and machine.artifact_extension() == "apk"
		and BuildPipeline.artifact_file("Demo", "0.4.2", "web") == "Demo-0.4.2-web.zip", "產物命名：<name>-<版本>-android.apk（安裝檔本身；其他平台是 zip）")


## 假的 iOS 建置機：os_name、匯出模板、Xcode 版本都可以換。
func _ios_machine(os_name: String = "macOS", xcode: String = "Xcode 26.1") -> BuildIos:
	var root: String = _dir.path_join("ios")
	_write(root.path_join("templates/ios.zip"), "")
	var machine := BuildIos.new()
	machine.os_name = os_name
	machine.templates_dir = root.path_join("templates")
	machine.xcode_version = xcode
	return machine


func _test_ios() -> void:
	print("[BuildIos]")
	var windows: BuildIos = _ios_machine("Windows")
	var all: String = "\n".join(windows.problems(true))
	_check(not windows.available_here() and all.contains("iOS 建置機") and all.contains("mac_agent_handoff"),
		"在 Windows 上：不能建，明確說要到 iOS 建置機（Mac）上做，指向交接文件")
	_check(_ios_machine().available_here() and _ios_machine().problems(true).is_empty(), "Mac、有 iOS 匯出模板、有 Xcode → 可以建")
	var mac: BuildIos = _ios_machine()
	DirAccess.remove_absolute(_dir.path_join("ios/templates/ios.zip"))
	_check("\n".join(mac.problems(false)).contains("ios.zip"), "少了 iOS 匯出模板")
	_check("\n".join(_ios_machine("macOS", "").problems(true)).contains("Xcode"), "沒有 Xcode（xcodebuild 跑不起來）")
	_check(mac.export_file("Demo", "0.4.2") == "Demo.ipa" and mac.expected_outputs("Demo.ipa") == PackedStringArray(["Demo.xcodeproj/"])
		and mac.artifact_extension() == "zip", "匯出 Xcode 專案（Demo.xcodeproj），產物是它的 zip")
	var args: PackedStringArray = BuildIos.xcodebuild_args("/b/ios/Demo.xcodeproj", "Demo", "ABCDE12345", "00008110-001", true)
	_check(args.has("-project") and args.has("/b/ios/Demo.xcodeproj") and args.has("DEVELOPMENT_TEAM=ABCDE12345")
		and args.has("-allowProvisioningUpdates") and args.has("id=00008110-001") and args.has("Debug"),
		"Mac 上接著用 xcodebuild 建到 iPhone 的參數（自動簽章、Personal Team、指定裝置）")


func _test_pipeline() -> void:
	print("[BuildPipeline]")
	_write(_dir.path_join("export_presets.cfg"), PRESETS)
	var config: BuildConfig = _config()
	var result: BuildPipeline.Result = BuildPipeline.new(config).check()
	_check(result.ok, "check：設定、preset、Godot 版本都對：%s" % result.lines)
	result = BuildPipeline.new(config).check(PackedStringArray(["web", "linux"]))
	_check(not result.ok and "\n".join(result.lines).contains("「linux」"), "check：不認得的平台")
	var pipeline := BuildPipeline.new(config)
	pipeline.toolchains = {"android": _android_machine({"export/android/android_sdk_path": ""}), "ios": _ios_machine("Windows")}
	result = pipeline.check(PackedStringArray(["android"]), true)
	_check(not result.ok and "\n".join(result.lines).contains("Android SDK"), "check：android 缺 SDK 時失敗並說明原因")
	_check(pipeline.check(PackedStringArray(["web"])).ok, "check：沒有要建 android 就不檢查 Android 工具鏈")
	result = pipeline.check(PackedStringArray(["ios"]), true)
	_check(not result.ok and "\n".join(result.lines).contains("iOS 建置機"), "check：在 Windows 上指定建 ios → 明確拒絕")
	pipeline = BuildPipeline.new(_config({"targets": "PackedStringArray(\"web\", \"ios\")"}))
	pipeline.toolchains = {"ios": _ios_machine("Windows")}
	result = pipeline.check()
	_check(result.ok and "\n".join(result.lines).contains("略過 ios"), "check：build.cfg 有 ios、但沒指定平台 → 這台機器建不了的略過並提示（不讓 Windows、CI 的預設建置一直失敗）")
	pipeline = BuildPipeline.new(_config({"targets": "PackedStringArray(\"ios\")"}))
	pipeline.toolchains = {"ios": _ios_machine("Windows")}
	result = pipeline.check()
	_check(not result.ok and "\n".join(result.lines).contains("沒有"), "check：略過之後沒有平台可以建 → 失敗")
	result = BuildPipeline.new(_config({"godot_version": "\"4.7-stable\""})).check()
	_check(not result.ok and "\n".join(result.lines).contains("4.7-stable"), "check：正在跑的 Godot 和 build.cfg 不同")
	result = BuildPipeline.new(_config({"godot_version": "\"4.7-stable\""})).build()
	_check(not result.ok and not FileAccess.file_exists(_dir.path_join(BuildPresets.BACKUP)), "build：檢查沒過就不動任何檔案")
	config = _config()
	_write(_dir.path_join(BuildPresets.BACKUP), PRESETS)
	_write(_dir.path_join("export_presets.cfg"), PRESETS.replace("exclude_filter=\"\"", "exclude_filter=\"dirty\""))
	result = BuildPipeline.new(config).check()
	_check(FileAccess.get_file_as_string(_dir.path_join("export_presets.cfg")) == PRESETS and "\n".join(result.lines).contains("沒有正常結束"),
		"上次建置被強制結束：開始時自動還原 export_presets.cfg")
	config = BuildConfig.load_from()                 # 測試要在真的 Godot 專案裡跑：用這個專案的 build.cfg，只換測試參數
	config.test_args = PackedStringArray(["-s", FIXTURE + "exit_with.gd", "--", "1"])
	result = BuildPipeline.new(config).test()
	_check(not result.ok and "\n".join(result.lines).contains("測試失敗"), "test：失敗回報")
	config.test_args = PackedStringArray(["-s", FIXTURE + "exit_with.gd", "--", "0", "3 / 3 通過"])
	_check(BuildPipeline.new(config).test().ok, "test：結束代碼 0 而且 3 / 3 → 通過")
	config.test_args = PackedStringArray(["-s", FIXTURE + "exit_with.gd", "--", "0"])
	result = BuildPipeline.new(config).test()
	_check(not result.ok and "\n".join(result.lines).contains("沒有測試結果"), "test：結束代碼 0 但沒印出測試數量 → 失敗")
	config.test_args = PackedStringArray(["-s", FIXTURE + "exit_with.gd", "--", "env:LOC_TEST"])
	config.test_env = {"LOC_TEST": "7"}
	_check(not BuildPipeline.new(config).test().ok and OS.get_environment("LOC_TEST").is_empty(), "test：[test_env] 傳給測試（結束代碼 7），之後清掉")
	var outputs := BuildPipeline.Result.new()
	outputs.outputs = {"version": "0.4.2", "release": true, "web_dir": "/b/web", "itch_web": ""}
	_check(outputs.github_output() == "version=0.4.2\nrelease=true\nweb_dir=/b/web\nitch_web=\n", "GITHUB_OUTPUT 的格式（ci.yml 依賴這些 key）")


## 裝置測試用的 pipeline：假的 Android 工具鏈（有 adb）、假的 adb、build.cfg 可以覆寫（[device_test] 的 steps、launch_args、timeout）。
func _device_pipeline(adb: FakeAdb, overrides: Dictionary = {}) -> BuildPipeline:
	_write(_dir.path_join("export_presets.cfg"), PRESETS)
	var pipeline := BuildPipeline.new(_config(overrides))
	pipeline.toolchains = {"android": _android_machine(), "ios": _ios_machine("Windows")}
	pipeline.device_runner = adb
	return pipeline


func _test_device() -> void:
	print("[BuildDevice]")
	var steps: PackedStringArray = PackedStringArray(["clear_data", "launch", "wait:3", "wait_log:通過,30", "force_stop", "launch", "wait:2.5",
		"tap:0.8,0.3", "swipe:0.7,0.3,0.9,0.5", "swipe:0,0,1,1,800", "home", "launch"])
	_check(BuildDevice.step_problems(steps).is_empty(), "每種步驟都認得、參數格式對：%s" % BuildDevice.step_problems(steps))
	var all: String = "\n".join(BuildDevice.step_problems(PackedStringArray(["launch", "reboot"])))
	_check(all.contains("「reboot」") and all.contains("force_stop"), "不認得的步驟名稱 → 指出哪一個、列出認得的")
	var bad: PackedStringArray = PackedStringArray(["wait", "wait:0", "wait:abc", "tap:1.5,0.2", "swipe:0,0,1", "home:3", "swipe:0,0,1,1,0",
		"wait_log:通過", "wait_log:,10", "wait_log:通過,0"])
	_check(BuildDevice.step_problems(bad).size() == bad.size(),
		"參數錯（wait 沒秒數、0 秒、不是數字、座標超出 0–1、swipe 少座標、不收參數的步驟帶參數、0 毫秒、wait_log 少秒數或文字）每個都指出來")
	_check(not BuildDevice.step_problems(PackedStringArray()).is_empty(), "步驟是空的 → 問題")
	var config: BuildConfig = _config({"steps": "PackedStringArray(\"launch\", \"jump\")", "launch_args": "PackedStringArray(\"--a b\")"})
	all = "\n".join(config.problems())
	_check(all.contains("「jump」") and all.contains("launch_args"), "build.cfg 的 [device_test]：錯的步驟名稱、有空白的啟動參數 → 設定問題（-Check 就擋下、不會建完才發現）")
	config = _config()
	_check(config.device_steps == BuildDevice.DEFAULT_STEPS and config.device_timeout == 60.0 and config.device_launch_args.is_empty(),
		"樣板的 [device_test]：launch、wait:5，等 60 秒")

	var device := BuildDevice.new("adb", "com.x", FakeAdb.new([], "List of devices attached\n\n"))
	var error: String = device.pick()
	_check(error.contains("沒有開著的") and error.contains("sop/mobile_export"), "沒有裝置 → 明確失敗並指向 SOP")
	device = BuildDevice.new("adb", "com.x", FakeAdb.new([], "* daemon started successfully\nList of devices attached\nemulator-5554\toffline\n"))
	_check(device.pick().contains("offline") and device.serial.is_empty() and (device.runner as FakeAdb).clock >= BuildDevice.OFFLINE_WAIT,
		"裝置一直 offline → 等 %d 秒後失敗並說明怎麼辦，不選它" % BuildDevice.OFFLINE_WAIT)
	var reconnecting := FakeAdb.new().reply("devices", ["List of devices attached
emulator-5554	offline
",
		"List of devices attached
emulator-5554	authorizing
", "List of devices attached
emulator-5554	device
"])
	device = BuildDevice.new("adb", "com.x", reconnecting)
	_check(device.pick().is_empty() and device.serial == "emulator-5554", "裝置暫時 offline → authorizing（adb server 被重啟）→ 等它變成 device 再選")
	device = BuildDevice.new("adb", "com.x", FakeAdb.new([], "List of devices attached\nemulator-5554\tdevice\nR58M\tdevice\n"))
	_check(device.pick().contains("-Device"), "有兩台、沒指定 → 要用 -Device 指定")
	_check(device.pick("R58M").is_empty() and device.serial == "R58M", "指定 serial → 用那一台")
	_check(device.pick("emulator-5556").contains("找不到裝置"), "指定的裝置不在 adb devices 裡")

	var adb := FakeAdb.new()
	var pipeline: BuildPipeline = _device_pipeline(adb)
	DirAccess.remove_absolute(_dir.path_join("android/sdk/platform-tools/adb"))
	var apk: String = _dir.path_join("Demo-android.apk")
	_write(apk, "apk")
	var result: BuildPipeline.Result = pipeline.device_test(apk)
	all = "\n".join(result.lines)
	_check(not result.ok and all.contains("找不到 adb") and all.contains("sop/mobile_export") and adb.calls.is_empty(),
		"找不到 adb（SDK 裡沒有 platform-tools）→ 明確失敗並指向 SOP，不呼叫 adb")

	adb = FakeAdb.new(["[checklist] PASS 一項\n8 / 8 通過\n[checklist] PERF fps=60.0"])
	steps.remove_at(steps.find("wait_log:通過,30"))   # wait_log 另外測（要會變的 logcat）
	pipeline = _device_pipeline(adb, {"steps": "PackedStringArray(\"%s\")" % "\", \"".join(steps), "launch_args": "PackedStringArray(\"--checklist-auto\")"})
	result = pipeline.device_test(apk)
	_check(result.ok and result.outputs.get("device_passed") == 8 and result.outputs.get("device_total") == 8 and result.outputs.get("device_serial") == "emulator-5554",
		"logcat 最後的數量行 8 / 8 → 通過：%s" % result.lines)
	var calls: String = "\n".join(adb.calls)
	_check(adb.calls.size() > 3 and adb.calls[0] == "devices" and adb.calls[1] == "install -r " + apk and adb.calls[2] == "logcat -c"
		and adb.calls[3] == "shell pm clear com.curtislo226.demo",
		"順序：選裝置 → install -r → 清 logcat → 步驟（package 從 Android preset 的 package/unique_name）")
	_check(adb.count("shell am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p com.curtislo226.demo") == 3
		and adb.count("shell run-as com.curtislo226.demo sh -c 'mkdir -p files && rm -f files/build_kit_launch_args.txt && echo --checklist-auto >> files/build_kit_launch_args.txt'") == 3
		and calls.contains("shell am force-stop com.curtislo226.demo") and calls.contains("shell input keyevent KEYCODE_HOME"),
		"launch：先用 run-as 把啟動參數寫到 App 的 user://（Godot 的 Android 模板不收 intent 參數）再啟動；force_stop、home")
	_check(adb.calls[adb.calls.size() - 1] == "shell run-as com.curtislo226.demo rm -f files/build_kit_launch_args.txt",
		"測試結束時刪掉啟動參數檔（之後自己開 App 是完整清單）")
	_check(calls.contains("shell input tap 1920 324") and calls.contains("shell input swipe 1680 324 2160 540 300") and calls.contains("shell input swipe 0 0 2400 1080 800"),
		"tap／swipe 的比例換成目前方向的螢幕像素（橫向 2400×1080），swipe 預設 300 毫秒")
	_check(is_equal_approx(adb.clock, 5.5) and adb.count("logcat -d") == 1, "wait 照秒數等；一讀到全過就停（不等到逾時）")

	adb = FakeAdb.new(["舊的 1 / 2 通過
", "舊的 1 / 2 通過
[checklist] 開始
", "舊的 1 / 2 通過
[checklist] 開始
0 / 2 通過
", "2 / 2 通過"])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"launch\", \"wait_log:通過,30\")"}).device_test(apk)
	_check(result.ok and is_equal_approx(adb.clock, 1.0), "wait_log：只看 launch 之後新印的 log，印出「通過」就往下（慢的模擬器不用猜秒數）")
	adb = FakeAdb.new(["1 / 2 通過
"])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"launch\", \"wait_log:通過,10\")"}).device_test(apk)
	all = "
".join(result.lines)
	_check(not result.ok and all.contains("「wait_log:通過,10」") and adb.clock >= 10.0 and adb.clock <= 11.0, "wait_log：時間到還沒印出 → 失敗在那一步")
	_write(_dir.path_join("args.txt"), "--checklist-auto
--x=1
")
	_check(BuildDevice.received_launch_args(_dir.path_join("args.txt")) == PackedStringArray(["--checklist-auto", "--x=1"])
		and BuildDevice.received_launch_args(_dir.path_join("none.txt")).is_empty(), "App 這邊讀得到啟動參數；沒有檔案 = 沒有參數")

	adb = FakeAdb.new(["7 / 8 通過"])
	result = _device_pipeline(adb, {"timeout": "10", "steps": "PackedStringArray(\"launch\")"}).device_test(apk)
	all = "\n".join(result.lines)
	_check(not result.ok and all.contains("7 / 8") and result.outputs.get("device_passed") == 7, "數量行 7 / 8（N ≠ M）→ 失敗")
	_check(adb.clock >= 10.0 and adb.clock <= 10.0 + BuildDevice.POLL_SECONDS and all.contains("等了 10 秒"), "沒全過時讀到逾時就停（不會無限等），原因說等了幾秒")
	result = _device_pipeline(FakeAdb.new(["[checklist] 開始\n[checklist] PASS 一項"]), {"timeout": "4"}).device_test(apk)
	_check(not result.ok and "\n".join(result.lines).contains("沒有測試結果"), "logcat 沒有數量行 → 失敗")
	adb = FakeAdb.new(["3 / 8 通過", "3 / 8 通過\n5 / 8 通過", "5 / 8 通過\n8 / 8 通過"])
	result = _device_pipeline(adb, {"timeout": "2"}).device_test(apk)
	all = "\n".join(result.lines)
	_check(not result.ok and all.contains("等了 2 秒") and all.contains("5 / 8"), "逾時：時間到時還沒全過 → 失敗，用最後讀到的數量")
	adb = FakeAdb.new(["3 / 8 通過", "3 / 8 通過\n5 / 8 通過", "5 / 8 通過\n8 / 8 通過"])
	_check(_device_pipeline(adb, {"timeout": "30"}).device_test(apk).ok and adb.count("logcat -d") == 3, "還在跑（3 / 8 → 5 / 8 → 8 / 8）時繼續讀，全過就通過")
	adb = FakeAdb.new(["USER SCRIPT ERROR: Invalid call\n8 / 8 通過"])
	var verdict: BuildTestVerdict = BuildDevice.new("adb", "com.x", adb).wait_for_result(30.0)   # 不經過 pipeline：它會轉印 logcat，測試輸出就會有那個標記
	_check(not verdict.ok and verdict.reason.contains("Invalid call") and adb.count("logcat -d") == 1, "logcat 有腳本錯誤的標記 → 馬上失敗")
	adb = FakeAdb.new().reply("install", [[1, "adb: failed to install x.apk: INSTALL_FAILED_UPDATE_INCOMPATIBLE"]])
	result = _device_pipeline(adb).device_test(apk)
	_check(not result.ok and "\n".join(result.lines).contains("INSTALL_FAILED_UPDATE_INCOMPATIBLE") and adb.count("logcat") == 0, "adb install 失敗 → 失敗並帶 adb 的訊息，不跑步驟")
	adb = FakeAdb.new().reply("shell am start", ["Error: Activity not started, unable to resolve Intent"])
	result = _device_pipeline(adb).device_test(apk)
	_check(not result.ok and "\n".join(result.lines).contains("「launch」") and adb.count("logcat -d") == 0, "啟動不了（am start 印 Error、結束代碼卻是 0）→ 失敗在那一步")
	_check(not _device_pipeline(FakeAdb.new()).device_test(_dir.path_join("missing.apk")).ok, "APK 不存在 → 失敗")
	adb = FakeAdb.new().reply("shell input keyevent", [[1, "adb.exe: device offline"], [0, ""]])
	adb.reply("devices", ["List of devices attached\nemulator-5554\tdevice\n", "List of devices attached\nemulator-5554\toffline\n",
		"List of devices attached\nemulator-5554\tdevice\n"])
	result = _device_pipeline(adb, {"steps": "PackedStringArray(\"home\")"}).device_test(apk)
	_check(result.ok and adb.count("shell input keyevent") == 2, "步驟中途 adb server 被重啟（device offline）→ 等裝置回來、重跑那個指令")


## 真的 Runner（不是 FakeAdb）：在子行程（fixture/runner_probe.gd）裡跑，這裡自己有逾時保護——Runner 卡住時砍掉子行程、判失敗。
func _test_runner() -> void:
	print("[BuildDevice.Runner]")
	var probe: Dictionary = _probe(["1200", "0", "60"], 90.0)
	_check(int(probe.get("code", -99)) == 3 and probe.get("stdout", false) and int(probe.get("length", 0)) > 1200 * 1000,
		"stderr 寫了 1.2 MB 再寫 stdout → 不會卡住、兩邊都收到、結束代碼照實回報：%s" % _probe_summary(probe))
	probe = _probe(["0", "30", "2"], 25.0)
	var tail: String = probe.get("tail", "")
	_check(int(probe.get("code", 0)) != 0 and int(probe.get("msec", 99999)) < 15000 and tail.contains("逾時") and tail.contains("sop/mobile_export"),
		"單次呼叫超過逾時（2 秒）→ 砍掉程序、回報失敗並指向 SOP：%s" % _probe_summary(probe))


## 跑 runner_probe.gd，回傳它印的 PROBE JSON；超過 limit 秒就砍掉，回傳 {"hung": true}。
func _probe(args: Array[String], limit: float) -> Dictionary:
	var full: PackedStringArray = PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", FIXTURE + "runner_probe.gd", "--"])
	full.append_array(PackedStringArray(args))
	var proc: Dictionary = OS.execute_with_pipe(OS.get_executable_path(), full, false)
	if proc.is_empty():
		return {"error": "無法啟動子行程"}
	var pid: int = proc.pid
	var bytes := PackedByteArray()
	var deadline: int = Time.get_ticks_msec() + int(limit * 1000.0)
	while OS.is_process_running(pid):
		bytes.append_array((proc.stdio as FileAccess).get_buffer(65536))
		bytes.append_array((proc.stderr as FileAccess).get_buffer(65536))
		if Time.get_ticks_msec() > deadline:
			OS.kill(pid)
			return {"hung": true, "limit": limit}
		OS.delay_msec(20)
	bytes.append_array((proc.stdio as FileAccess).get_buffer(1 << 20))
	for line: String in bytes.get_string_from_utf8().split("\n"):
		if line.begins_with("PROBE "):
			var parsed: Variant = JSON.parse_string(line.trim_prefix("PROBE "))
			if parsed is Dictionary:
				return parsed
	return {"error": "沒有 PROBE 行：" + bytes.get_string_from_utf8().right(300)}


func _probe_summary(probe: Dictionary) -> String:
	if probe.get("hung", false):
		return "卡住，%.0f 秒後砍掉" % float(probe.limit)
	if probe.has("error"):
		return String(probe.error).strip_edges()
	return "結束代碼 %d、%d 字、stdout %s、%d 毫秒、結尾「%s」" % [int(probe.code), int(probe.length), "有" if probe.stdout else "沒有",
		int(probe.msec), String(probe.tail).strip_edges().right(120)]
