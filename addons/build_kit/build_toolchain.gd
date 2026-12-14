## 手機目標的工具鏈介面（BuildAndroid、BuildIos 繼承）：這台機器能不能建、匯出檔名、產物是什麼。
class_name BuildToolchain
extends RefCounted

const SOP: String = "GodotToolBox 的 sop/mobile_export/README.md"


## 這台機器能不能建這個目標。不能時：沒指定平台的建置會略過它並提示；指定了就失敗（problems() 會說明）。
func available_here() -> bool:
	return true


## 沒指定平台的建置要略過這個目標的原因（"" = 照建）；指定了平台就不問這個，照 problems() 失敗。
func skip_reason(debug: bool) -> String:
	return "" if available_here() else "這台機器建不了：%s" % problems(debug)[0]


## 問題（空 = 可以建）。debug：debug 建置或 release（決定要哪個 keystore／簽章）。
func problems(_debug: bool) -> PackedStringArray:
	return PackedStringArray()


## 交給 Godot 匯出的檔名（放在 build/<版本>/<平台>/ 裡）。
func export_file(_project_name: String, _version_file: String) -> String:
	return ""


## 匯出後應該存在的東西（相對平台資料夾；資料夾結尾加 /）。
func expected_outputs(export_name: String) -> PackedStringArray:
	return PackedStringArray([export_name])


## 產物的副檔名："zip" = 把平台資料夾壓縮；其他（"apk"）= 匯出的檔案本身就是產物，不再壓縮。
func artifact_extension() -> String:
	return "zip"


## 匯出失敗時附加在錯誤訊息後面的說明。
func failure_hint() -> String:
	return ""


## Godot 的資料夾：Windows %APPDATA%/Godot、macOS ~/Library/Application Support/Godot、Linux ~/.local/share/godot。
static func default_data_dir() -> String:
	return OS.get_data_dir().path_join("godot" if OS.get_name() == "Linux" else "Godot")


## editor settings（Linux 在 ~/.config/godot，其他和資料夾相同）。
static func default_editor_settings() -> String:
	var info: Dictionary = Engine.get_version_info()
	var folder: String = OS.get_config_dir().path_join("godot" if OS.get_name() == "Linux" else "Godot")
	return folder.path_join("editor_settings-%d.%d.tres" % [info["major"], info["minor"]])


## 正在跑的 Godot 的匯出模板資料夾（4.8-stable → export_templates/4.8.stable）。
static func default_templates_dir() -> String:
	var info: Dictionary = Engine.get_version_info()
	var version: String = "%d.%d" % [info["major"], info["minor"]]
	if int(info["patch"]) > 0:
		version += ".%d" % info["patch"]
	return default_data_dir().path_join("export_templates").path_join("%s.%s" % [version, info["status"]])
