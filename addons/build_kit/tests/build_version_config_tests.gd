## BuildVersion（git tag → 版本號）、BuildConfig（build.cfg 的讀取與檢查）、BuildInfo（遊戲裡讀到的建置資訊）的測試。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_version_config_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"


func _run() -> void:
	_test_version()
	_test_config()
	_test_info()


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
	var macos: BuildConfig = _config({"targets": "PackedStringArray(\"windows\", \"macos\")"})
	_check(macos.problems().is_empty() and macos.presets["macos"] == "macOS" and macos.itch_channels["macos"] == "mac"
		and macos.select(PackedStringArray(), true, false) == PackedStringArray(["windows", "macos"]),
		"macos 是桌面平台：preset 預設「macOS」、itch channel 預設 mac、--no-mobile 不拿掉它（CI 的 Linux runner 就建得出來）")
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
	var no_ci_section: String = RegEx.create_from_string(r"(?s)\[ci\].*?(?=\n\[)").sub(FileAccess.get_file_as_string(_dir.path_join("build.cfg")), "")
	_write(_dir.path_join("build.cfg"), no_ci_section)
	_check(config.run_on_main_push and BuildConfig.load_from(_dir.path_join("build.cfg")).run_on_main_push
		and not _config({"run_on_main_push": "false"}).run_on_main_push,
		"[ci] run_on_main_push：樣板與沒有 [ci] 的舊 build.cfg 都是推上 main 跑測試；設 false 就不跑")
	_check(_config({"prune_dirs": "PackedStringArray(\"assets/\", \"res://ui/\", \"/art\")"}).prune_dirs == PackedStringArray(["res://assets", "res://ui", "res://art"]),
		"prune_dirs 寫相對路徑也從專案根目錄算（assets/ → res://assets）")
	_check(config.fixed_excludes().has("addons/build_kit/tools/*") and config.fixed_excludes().has("addons/gut/*"),
		"固定排除：設定的樣式＋build_kit 自己的工具")
	for version: String in ["4.8-stable", "4.8.1-rc2", "4.9-beta3", "4.9-dev2"]:
		_check(_config({"godot_version": "\"%s\"" % version}).problems().is_empty(), "接受 godot_version %s" % version)
	var template: String = FileAccess.get_file_as_string(_dir.path_join("build.cfg"))
	_write(_dir.path_join("build.cfg"), template.replace("[build]\n", "[build]\n\ntest_timeout=45\nexport_timeout=90\n"))
	var timed: BuildConfig = BuildConfig.load_from(_dir.path_join("build.cfg"))
	timed.test_timeout = 0.0
	_check(config.test_timeout == BuildConfig.DEFAULT_TEST_TIMEOUT and BuildConfig.load_from(_dir.path_join("build.cfg")).test_timeout == 45.0
		and "\n".join(timed.problems()).contains("test_timeout"),
		"[build] test_timeout：沒寫是預設值、可以在 build.cfg 改、0 秒是設定問題")
	timed = BuildConfig.load_from(_dir.path_join("build.cfg"))
	var export_timeout: float = timed.export_timeout
	timed.export_timeout = 0.0
	_check(config.export_timeout == 1800.0 and export_timeout == 90.0 and "\n".join(timed.problems()).contains("export_timeout"),
		"[build] export_timeout：沒寫是 1800 秒、可以在 build.cfg 改、0 秒是設定問題")
	_config()
	var multiline: String = FileAccess.get_file_as_string(_dir.path_join("build.cfg"))
	multiline = multiline.replace("targets=PackedStringArray(\"web\", \"windows\")", "; targets=PackedStringArray(\"web\")\ntargets=PackedStringArray(\n\t\"web\",\n\t\"android\"\n)")
	multiline = RegEx.create_from_string("(?m)^sdk_packages=.*$").sub(multiline, "")
	_write(_dir.path_join("build.cfg"), multiline)
	var ci: Dictionary = BuildConfig.load_from(_dir.path_join("build.cfg")).ci_outputs()
	_check(ci.get("android") == true and ci.get("android_sdk_packages") == " ".join(BuildConfig.new().android_sdk_packages),
		"CI 讀的設定：targets 分好幾行寫也認得 android；沒寫 sdk_packages 時用 BuildConfig 的預設值（唯一一份）：%s" % ci)
	_check(_config({"targets": "PackedStringArray(\"web\")\n; targets=PackedStringArray(\"android\")"}).ci_outputs().get("android") == false,
		"CI 讀的設定：註解掉的 android 不算")
	_config()
	var with_env: String = FileAccess.get_file_as_string(_dir.path_join("build.cfg")).replace("[test_env]\n", "[test_env]\n\nLANG_CODE=\"en\"\n")
	_write(_dir.path_join("build.cfg"), with_env)
	_check(BuildConfig.load_from(_dir.path_join("build.cfg")).test_env == {"LANG_CODE": "en"}, "[test_env] 讀成環境變數")


func _test_info() -> void:
	print("[BuildInfo]")
	BuildInfo.refresh(_dir.path_join("nothing.tres"))
	_check(BuildInfo.version() == "dev" and BuildInfo.label() == "dev" and not BuildInfo.is_release(), "沒有建置資訊 → dev")
	var path: String = _dir.path_join("info.tres")
	BuildInfo.write(path, {"version": "0.4.2", "release": true, "commit": "a1b2c3d", "date": "2026-11-18", "godot_version": "4.8-stable"})
	BuildInfo.refresh(path)
	_check(BuildInfo.label() == "v0.4.2" and BuildInfo.commit() == "a1b2c3d" and BuildInfo.date() == "2026-11-18", "正式版 → v0.4.2")
	BuildInfo.write(path, {"version": "0.4.2-dev.7+a1b2c3d", "release": false})
	BuildInfo.refresh(path)
	_check(BuildInfo.label() == "0.4.2-dev.7+a1b2c3d", "開發版照原樣")
	BuildInfo.refresh()
