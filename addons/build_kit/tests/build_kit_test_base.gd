## build_kit 測試共用的基底（假物件、_check、暫存檔工具）；各測試檔 extends 它、覆寫 _run()，只在 user://build_kit_tests/ 讀寫。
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

[preset.4]

name="macOS"
platform="macOS"
exclude_filter=""

[preset.4.options]

binary_format/architecture="universal"
codesign/codesign=1
application/bundle_identifier="com.curtislo226.demo"
application/short_version="1.0"
application/version="1"
"""
const PROJECT_GODOT: String = "config_version=5\n\n[rendering]\n\ntextures/vram_compression/import_etc2_astc=true\n"

## 假的子程序（adb、godot）：照指令前綴依序回傳寫好的輸出（字串、[結束代碼, 字串]、BuildProcess.Outcome，或收到參數後回傳其中一種的 Callable；用完重複最後一個）、記錄呼叫、假的時鐘。
class FakeProcess extends BuildProcess:
	var replies: Array = []
	var calls: PackedStringArray = PackedStringArray()
	## 每次 run 的逾時秒數
	var timeouts: PackedFloat64Array = PackedFloat64Array()
	var clock: float = 0.0

	func _init(logcat: Array = ["8 / 8 通過"], devices: String = "List of devices attached\nemulator-5554\tdevice\n") -> void:
		reply("devices", [devices])
		reply("install", ["Performing Streamed Install\nSuccess\n"])
		reply("shell pm clear", ["Success"])
		reply("shell am start", ["Starting: Intent { act=android.intent.action.MAIN }"])
		reply("shell dumpsys window displays", ["  init=1080x2400 420dpi cur=2400x1080 app=2400x1036"])
		reply("logcat -d", logcat)

	## 後加的優先（同一個前綴可以蓋掉預設的）
	func reply(prefix: String, outputs: Array) -> FakeProcess:
		replies.push_front([prefix, outputs.duplicate()])
		return self

	func run(_program: String, args: PackedStringArray, timeout: float = DEFAULT_TIMEOUT) -> BuildProcess.Outcome:
		timeouts.append(timeout)
		var command: String = RegEx.create_from_string("^-s \\S+ ").sub(" ".join(args), "")
		calls.append(command)
		for entry: Array in replies:
			if command.begins_with(String(entry[0])):
				var outputs: Array = entry[1]
				var output: Variant = outputs[0] if outputs.size() == 1 else outputs.pop_front()
				if output is Callable:
					output = (output as Callable).call(args)
				if output is BuildProcess.Outcome:
					return output
				return BuildProcess.Outcome.new(output[0], output[1]) if output is Array else BuildProcess.Outcome.new(0, output)
		return BuildProcess.Outcome.new(0, "")

	func start_daemon(_program: String, args: PackedStringArray, _timeout: float = DEFAULT_TIMEOUT) -> int:
		calls.append("daemon " + " ".join(args))
		return 0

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
	_run()
	BuildPackager.remove_tree(_dir)
	print("\n%d / %d 通過" % [_n - _fail, _n])
	quit(1 if _fail > 0 else 0)


## 各測試檔覆寫：依序呼叫自己的 _test_…()。
func _run() -> void:
	pass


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


## 假的 iOS 建置機：os_name、匯出模板、Xcode 版本都可以換。
func _ios_machine(os_name: String = "macOS", xcode: String = "Xcode 26.1") -> BuildIos:
	var root: String = _dir.path_join("ios")
	_write(root.path_join("templates/ios.zip"), "")
	var machine := BuildIos.new()
	machine.os_name = os_name
	machine.templates_dir = root.path_join("templates")
	machine.xcode_version = xcode
	return machine


## 裝置測試用的 pipeline：假的 Android 工具鏈（有 adb）、假的 adb、build.cfg 可以覆寫（[device_test] 的 steps、launch_args、timeout）。
func _device_pipeline(adb: FakeProcess, overrides: Dictionary = {}) -> BuildPipeline:
	_write(_dir.path_join("export_presets.cfg"), PRESETS)
	var pipeline := BuildPipeline.new(_config(overrides))
	pipeline.toolchains = {"android": _android_machine(), "ios": _ios_machine("Windows")}
	pipeline.runner = adb
	return pipeline
