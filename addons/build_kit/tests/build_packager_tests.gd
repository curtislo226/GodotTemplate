## BuildPackager（zip、清理舊建置）與 BuildInstaller（把 build_kit 裝進新專案）的測試。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_packager_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"


func _run() -> void:
	_test_packager()
	_test_installer()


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
