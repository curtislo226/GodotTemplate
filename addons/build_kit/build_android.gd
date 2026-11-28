## Android 工具鏈的檢查：匯出前先確定這台機器建得出 APK，缺什麼就明確說出來（附 SOP 段落），不會「成功但沒有產物」。
## 讀的東西和 Godot 匯出時一樣：
##   editor settings 的 export/android/android_sdk_path、java_sdk_path、debug_keystore（沒有這一項時用 ANDROID_HOME、JAVA_HOME）
##   匯出模板 android_debug.apk／android_release.apk（走預建模板，不用 Gradle build）
##   release 的 keystore：GODOT_ANDROID_KEYSTORE_RELEASE_PATH／_USER／_PASSWORD（Godot 本身就認這三個環境變數；密碼不進 repo）
## 專案設定（ETC2/ASTC）是 BuildPresets 檢查（iOS 也要）。
## SDK 裡要裝哪個版本的 build-tools／platform 由 Godot 自己檢查（每個 Godot 版本不同），失敗時看匯出的輸出。
class_name BuildAndroid
extends BuildToolchain

const MIN_JAVA: int = 17
const RELEASE_ENV: PackedStringArray = ["GODOT_ANDROID_KEYSTORE_RELEASE_PATH", "GODOT_ANDROID_KEYSTORE_RELEASE_USER",
	"GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD"]
const TOOLCHAIN_ENV: PackedStringArray = ["JAVA_HOME", "ANDROID_HOME", "ANDROID_SDK_ROOT", "GODOT_ANDROID_KEYSTORE_DEBUG_PATH"]

## editor_settings-<主版本>.<次版本>.tres 的路徑
var editor_settings: String = ""
## 這個 Godot 版本的匯出模板資料夾（…/export_templates/4.8.dev6）
var templates_dir: String = ""
## Godot 的資料夾（預設的 debug keystore 在 <data_dir>/keystores/debug.keystore）
var data_dir: String = ""
## build.cfg 的 [android] sdk_packages：SDK 裡要有的套件（"build-tools;36.1.0" → <sdk>/build-tools/36.1.0）
var sdk_packages: PackedStringArray = PackedStringArray()
## 環境變數（只看 TOOLCHAIN_ENV 與 RELEASE_ENV；沒有的 = 沒設定）
var env: Dictionary = {}


## 這台機器：Windows %APPDATA%/Godot、macOS ~/Library/Application Support/Godot、Linux ~/.config/godot 與 ~/.local/share/godot。
static func for_this_machine() -> BuildAndroid:
	var machine := BuildAndroid.new()
	machine.data_dir = BuildToolchain.default_data_dir()
	machine.editor_settings = BuildToolchain.default_editor_settings()
	machine.templates_dir = BuildToolchain.default_templates_dir()
	for key: String in TOOLCHAIN_ENV + RELEASE_ENV:
		if not OS.get_environment(key).is_empty():
			machine.env[key] = OS.get_environment(key)
	return machine


## 問題（空 = 可以建）。debug：debug 建置（用 debug keystore）或 release（用環境變數的 keystore）。
func problems(debug: bool) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var settings: Dictionary = _read_settings()
	var template: String = templates_dir.path_join("android_debug.apk" if debug else "android_release.apk")
	if not FileAccess.file_exists(template):
		found.append("找不到 android 匯出模板 %s（Godot 編輯器：編輯器 → 管理匯出模板 → 下載；見 %s「Android 工具鏈」）" % [template, SOP])
	var sdk: String = _sdk_path(settings)
	if sdk.is_empty():
		found.append("Godot 的 editor settings 沒有填 Android SDK 路徑（export/android/android_sdk_path，或設 ANDROID_HOME；見 %s「Android 工具鏈」）" % SOP)
	elif not DirAccess.dir_exists_absolute(sdk):
		found.append("Android SDK 路徑不存在：%s（見 %s「Android 工具鏈」）" % [sdk, SOP])
	else:
		var missing: PackedStringArray = PackedStringArray()
		for package: String in sdk_packages:
			if not DirAccess.dir_exists_absolute(sdk.path_join(package.replace(";", "/"))):
				missing.append(package)
		if not missing.is_empty():
			found.append("Android SDK 少了 %s（build.cfg 的 [android] sdk_packages；Android Studio 的 SDK Manager → SDK Tools 勾 Show Package Details，或 sdkmanager \"%s\"；見 %s「Android 工具鏈」）"
				% [", ".join(missing), "\" \"".join(missing), SOP])
	var jdk: String = _setting(settings, "export/android/java_sdk_path", String(env.get("JAVA_HOME", "")))
	var java_problem: String = _java_problem(jdk)
	if not java_problem.is_empty():
		found.append("%s（Godot 的 editor settings：export/android/java_sdk_path，或設 JAVA_HOME；Windows 可用 Android Studio 附的 jbr；見 %s「Android 工具鏈」）" % [java_problem, SOP])
	if debug:
		var keystore: String = String(env.get("GODOT_ANDROID_KEYSTORE_DEBUG_PATH", ""))
		if keystore.is_empty():
			keystore = _setting(settings, "export/android/debug_keystore", data_dir.path_join("keystores/debug.keystore"))
		if not FileAccess.file_exists(keystore):
			found.append("debug keystore 不存在：%s（Godot 不會自己產生；用 JDK 的 keytool 建，見 %s「簽章（keystore）」）" % [keystore, SOP])
	else:
		var missing: PackedStringArray = PackedStringArray()
		for key: String in RELEASE_ENV:
			if String(env.get(key, "")).is_empty():
				missing.append(key)
		if not missing.is_empty():
			found.append("release 建置要用你自己的 keystore：設定環境變數 %s（密碼不進 repo；只是要裝到自己的手機就用 debug 建置）；見 %s「簽章（keystore）」"
				% [", ".join(missing), SOP])
		elif not FileAccess.file_exists(String(env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"])):
			found.append("GODOT_ANDROID_KEYSTORE_RELEASE_PATH 指到的 keystore 不存在：%s" % env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"])
	return found


## adb 的路徑（<SDK>/platform-tools/adb.exe 或 adb，SDK 照 problems() 的找法）；找不到是 ""。
func adb_path() -> String:
	var sdk: String = _sdk_path(_read_settings())
	if sdk.is_empty():
		return ""
	for file: String in ["platform-tools/adb.exe", "platform-tools/adb"]:
		if FileAccess.file_exists(sdk.path_join(file)):
			return sdk.path_join(file)
	return ""


## 產物就是安裝檔：<name>-<版本>-android.apk
func export_file(project_name: String, version_file: String) -> String:
	return BuildPipeline.artifact_file(project_name, version_file, "android", artifact_extension())


func artifact_extension() -> String:
	return "apk"


func failure_hint() -> String:
	return "Android 的工具鏈問題（SDK 套件版本、JDK、keystore）見 %s「已知問題」" % SOP


## Android SDK：editor settings 的 export/android/android_sdk_path，沒有這一項時用 ANDROID_HOME、ANDROID_SDK_ROOT（和 Godot 一樣）。
func _sdk_path(settings: Dictionary) -> String:
	return _setting(settings, "export/android/android_sdk_path", String(env.get("ANDROID_HOME", env.get("ANDROID_SDK_ROOT", ""))))


## editor settings 有這一項就用它（就算是空的，和 Godot 一樣），沒有才用 fallback。
func _setting(settings: Dictionary, key: String, fallback: String) -> String:
	return String(settings[key]) if settings.has(key) else fallback


## 沒問題時是 ""。JDK 的版本從 <jdk>/release 的 JAVA_VERSION 讀（1.8.0_402 → 8、25.0.4 → 25）。
func _java_problem(jdk: String) -> String:
	if jdk.is_empty():
		return "沒有設定 JDK"
	var java: String = jdk.path_join("bin/java.exe" if OS.get_name() == "Windows" else "bin/java")
	if not FileAccess.file_exists(java) and not FileAccess.file_exists(jdk.path_join("bin/java")):
		return "JDK 路徑裡沒有 bin/java：%s" % jdk
	var release: String = FileAccess.get_file_as_string(jdk.path_join("release"))
	var found: RegExMatch = RegEx.create_from_string(r'JAVA_VERSION="([^"]+)"').search(release)
	if found != null:
		var parts: PackedStringArray = found.get_string(1).split(".")
		var major: int = parts[1].to_int() if parts[0] == "1" and parts.size() > 1 else parts[0].to_int()
		if major < MIN_JAVA:
			return "JDK 版本 %s 太舊（Godot 要 %d 以上）：%s" % [found.get_string(1), MIN_JAVA, jdk]
	return ""


## editor_settings-*.tres 的 export/android/* 這幾行（key = "value"，值是跳脫過的字串）。
func _read_settings() -> Dictionary:
	var settings: Dictionary = {}
	var text: String = FileAccess.get_file_as_string(editor_settings) if FileAccess.file_exists(editor_settings) else ""
	var line: RegEx = RegEx.create_from_string(r'(?m)^(export/android/[\w/]+) = "(.*)"\s*$')
	for found: RegExMatch in line.search_all(text):
		settings[found.get_string(1)] = _unescape(found.get_string(2))
	return settings


## 只還原 \\ 與 \"（String.c_unescape() 會把路徑裡的 \a、\t、\n 當成控制字元：C:\\Godot\\app → 響鈴字元）。
static func _unescape(text: String) -> String:
	var out: String = ""
	var index: int = 0
	while index < text.length():
		var character: String = text[index]
		if character == "\\" and index + 1 < text.length():
			index += 1
			character = text[index]
		out += character
		index += 1
	return out
