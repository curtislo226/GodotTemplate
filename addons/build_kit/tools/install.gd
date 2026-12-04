## 把 build_kit 裝進專案：複製樣板（已經存在的不覆蓋，加 --force 才覆蓋）、補 .gitignore。
##   godot --headless --path . -s res://addons/build_kit/tools/install.gd [-- --force]
##   godot --headless --path . -s res://addons/build_kit/tools/install.gd -- --workflow   只照 build.cfg 重新產生 .github/workflows/build_kit.yml
## 用 preload、不靠 class_name：還沒匯入過的專案也能跑。
extends SceneTree

const Installer: GDScript = preload("res://addons/build_kit/build_installer.gd")
const KNOWN_ARGS: PackedStringArray = ["--force", "--workflow"]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if not KNOWN_ARGS.has(arg):
			printerr("不認得的參數「%s」（只收 %s）" % [arg, ", ".join(KNOWN_ARGS)])
			quit(2)
			return
	if args.has("--workflow") and args.has("--force"):
		printerr("--workflow 只重新產生 workflow，不能和 --force 一起用")
		quit(2)
		return
	var root: String = ProjectSettings.globalize_path("res://")
	if args.has("--workflow"):
		print("  " + Installer.install_workflow(root))
		quit()
		return
	var name: String = String(ProjectSettings.get_setting("application/config/name", "Game"))
	var done: PackedStringArray = Installer.install(root, name, Installer.running_godot_version(), args.has("--force"))
	for line: String in done:
		print("  " + line)
	if not FileAccess.file_exists(root.path_join("export_presets.cfg")):
		print("\n還沒有 export_presets.cfg：在編輯器「專案 → 匯出」新增 Web 與 Windows Desktop 兩個 preset（名稱照 build.cfg 的 [presets]）。")
	print("\n下一步：檢查 build.cfg，然後 ./build.ps1 -Check（每次都會先匯入專案）")
	quit()
