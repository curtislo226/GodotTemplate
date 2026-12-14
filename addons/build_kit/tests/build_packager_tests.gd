## BuildPackager（zip、清理舊建置）與 BuildInstaller（把 build_kit 裝進新專案）的測試。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_packager_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"


## 一個 .app 執行檔（unix 權限 0755）的 zip，像 Godot 匯出 macOS 的產物；ZIPPacker 寫不出這種權限。
const APP_ZIP: String = "UEsDBBQAAAAAAAAAIQDtWieqAwAAAAMAAAAcAAAAR2FtZS5hcHAvQ29udGVudHMvTWFjT1MvR2FtZWJpblBLAQIUAxQAAAAAAAAAIQDtWieqAwAAAAMAAAAcAAAAAAAAAAAAAADtgQAAAABHYW1lLmFwcC9Db250ZW50cy9NYWNPUy9HYW1lUEsFBgAAAAABAAEASgAAAD0AAAAAAA=="
const APP_BINARY: String = "Game.app/Contents/MacOS/Game"
const CENTRAL_HEADER: int = 0x02014b50
## 一般檔案、rwxr-xr-x（八進位 100755）
const EXECUTABLE_FILE_MODE: int = 0x81ED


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
	var godot_zip: String = _dir.path_join("pack/Game.zip")
	var bytes: PackedByteArray = Marshalls.base64_to_raw(APP_ZIP)
	var godot_file: FileAccess = FileAccess.open(godot_zip, FileAccess.WRITE)
	godot_file.store_buffer(bytes)
	godot_file.close()
	var mac_zip: String = _dir.path_join("pack/Game-macos.zip")
	_check(BuildPackager.append_to_copy(godot_zip, mac_zip, {"LICENSE.txt": _dir.path_join("LICENSE.txt")}) == OK, "macOS：複製 Godot 的 zip 再補檔成功")
	reader.open(mac_zip)
	_check(reader.read_file(APP_BINARY).get_string_from_utf8() == "bin" and reader.read_file("LICENSE.txt").get_string_from_utf8() == "license",
		"macOS zip 裡有原本的 .app 與補進去的檔案")
	reader.close()
	_check(_unix_mode(FileAccess.get_file_as_bytes(mac_zip), APP_BINARY) == EXECUTABLE_FILE_MODE, "補檔後 .app 執行檔的 unix 權限（755）還在")
	_check(FileAccess.get_file_as_bytes(godot_zip) == bytes, "Godot 匯出的原始 zip 不動")
	var builds: String = _dir.path_join("builds")
	_write(builds.path_join("ElementPath_20261116_ver0.1_web").path_join("index.html"), "舊流程的輸出")
	for name: String in ["old", "mid", "new"]:
		_write(builds.path_join(name).path_join("build_info.json"), name)
		OS.delay_msec(1100)                              # 修改時間以秒為單位
	_check(BuildPackager.prune(builds, 2) == PackedStringArray(["old"]) and DirAccess.dir_exists_absolute(builds.path_join("new"))
		and DirAccess.dir_exists_absolute(builds.path_join("mid")), "只留最新的 2 次建置")
	_check(DirAccess.dir_exists_absolute(builds.path_join("ElementPath_20261116_ver0.1_web")), "不是 build_kit 建的資料夾（沒有 build_info.json）不碰")
	_test_prune_same_commit()


func _test_prune_same_commit() -> void:
	var builds: String = _dir.path_join("same_commit")
	_write(builds.path_join("hand_made").path_join("index.html"), "自己放的")
	var built: Array[Array] = [["0.4.2-dev.7_aaaaaaa", "aaaaaaa", false], ["0.4.2-dev.7_aaaaaaa-debug", "aaaaaaa", true],
		["0.4.2-dev.8_bbbbbbb", "bbbbbbb", false], ["0.4.2-dev.8_bbbbbbb.dirty", "bbbbbbb", false]]
	for entry: Array in built:
		_write(builds.path_join(entry[0]).path_join("build_info.json"), JSON.stringify({"commit": entry[1], "debug": entry[2]}))
	_check(BuildPackager.prune(builds, 5, "0.4.2-dev.8_bbbbbbb.dirty") == PackedStringArray(["0.4.2-dev.8_bbbbbbb"]),
		"同一個 commit 重建（含 .dirty）：取代這個 commit 的舊建置，只留剛建的那份")
	_check(DirAccess.dir_exists_absolute(builds.path_join("0.4.2-dev.7_aaaaaaa")) and DirAccess.dir_exists_absolute(builds.path_join("0.4.2-dev.7_aaaaaaa-debug"))
		and DirAccess.dir_exists_absolute(builds.path_join("hand_made")), "別的 commit、沒有 build_info.json 的資料夾不動")
	_write(builds.path_join("0.4.2-dev.7_aaaaaaa.dirty").path_join("build_info.json"), JSON.stringify({"commit": "aaaaaaa", "debug": false}))
	_check(BuildPackager.prune(builds, 5, "0.4.2-dev.7_aaaaaaa.dirty") == PackedStringArray(["0.4.2-dev.7_aaaaaaa"]),
		"debug 建置分開算：重建一般版不刪同一個 commit 的 -debug")


func _test_installer() -> void:
	print("[BuildInstaller]")
	var root: String = _dir.path_join("new_project")
	DirAccess.make_dir_recursive_absolute(root)
	_write(root.path_join(".gitignore"), ".godot/\r\n/build/\r\n")
	var done: String = "\n".join(BuildInstaller.install(root, "My Game", "4.8-stable"))
	_check(FileAccess.file_exists(root.path_join(".github/workflows/build_kit.yml")) and FileAccess.file_exists(root.path_join(".github/actions/setup-godot/action.yml"))
		and FileAccess.file_exists(root.path_join("build.ps1")) and FileAccess.file_exists(root.path_join("build.sh")),
		"寫入 build.ps1、build.sh（Mac）、CI workflow、setup-godot action")
	var config: BuildConfig = BuildConfig.load_from(root.path_join("build.cfg"))
	_check(config.name == "MyGame" and config.godot_version == "4.8-stable", "build.cfg 填好名稱（去掉空白）與 Godot 版本")
	var ignore: String = FileAccess.get_file_as_string(root.path_join(".gitignore"))
	_check(ignore.count("/build/") == 1 and ignore.contains("build_info.gen.tres*") and done.contains("加上"), ".gitignore 補上沒有的行、不重複（CRLF 也認得）")
	_write(root.path_join("build.ps1"), "mine")
	BuildInstaller.install(root, "My Game", "4.8-stable")
	_check(FileAccess.get_file_as_string(root.path_join("build.ps1")) == "mine", "已經存在的檔案不覆蓋")
	BuildInstaller.install(root, "My Game", "4.8-stable", true)
	var ps1: PackedByteArray = FileAccess.get_file_as_bytes(root.path_join("build.ps1"))
	_check(FileAccess.get_file_as_string(root.path_join("build.ps1")) != "mine", "force 才覆蓋")
	var ascii: bool = true
	for byte: int in ps1:
		ascii = ascii and byte < 128
	_check(ascii, "build.ps1 只有 ASCII（PowerShell 5.1 才讀得對）")
	_test_installer_workflow()


func _test_installer_workflow() -> void:
	var root: String = _dir.path_join("ci_project")
	var workflow: String = root.path_join(".github/workflows/build_kit.yml")
	BuildInstaller.install(root, "Game", "4.8-stable")
	_check(_runs_on_main_push(workflow), "預設的 workflow：推上 main、推 v* tag、手動執行都會跑")
	var cfg: String = root.path_join("build.cfg")
	_write(cfg, FileAccess.get_file_as_string(cfg).replace("run_on_main_push=true", "run_on_main_push=false"))
	var done: String = BuildInstaller.install_workflow(root)
	var text: String = FileAccess.get_file_as_string(workflow)
	_check(not _runs_on_main_push(workflow) and text.contains("tags: [\"v*\"]") and text.contains("workflow_dispatch:") and done.contains("build_kit.yml"),
		"install_workflow：[ci] run_on_main_push=false 時推上 main 不跑，推 v* tag 與手動執行照舊")
	_check(FileAccess.get_file_as_string(cfg).contains("run_on_main_push=false"), "install_workflow 只重寫 workflow，build.cfg 不動")
	DirAccess.remove_absolute(workflow)
	BuildInstaller.install(root, "Game", "4.8-stable")
	_check(not _runs_on_main_push(workflow), "重新安裝 workflow 時照 build.cfg 的開關產生（設定只在 build.cfg）")


func _runs_on_main_push(workflow: String) -> bool:
	return RegEx.create_from_string(r"(?m)^\s+branches:\s*\[\s*main\s*\]").search(FileAccess.get_file_as_string(workflow)) != null


## zip 中央目錄裡某個檔案的 unix 權限（external attributes 的高 16 位）；找不到時 -1。
func _unix_mode(zip: PackedByteArray, inside: String) -> int:
	for offset: int in range(zip.size() - 46):
		if zip.decode_u32(offset) != CENTRAL_HEADER:
			continue
		var name_length: int = zip.decode_u16(offset + 28)
		if zip.slice(offset + 46, offset + 46 + name_length).get_string_from_utf8() == inside:
			return zip.decode_u32(offset + 38) >> 16
	return -1
