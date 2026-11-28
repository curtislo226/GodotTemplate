## iOS 工具鏈：只在 iOS 建置機（使用者的 Mac）上能建。在其他系統上 available_here() 是 false，problems() 說明要到 Mac 上做。
## Godot 匯出 Xcode 專案（preset 的 application/export_project_only=true），產物是 <name>-<版本>-ios.zip；
## 之後在 Mac 上用 xcodebuild（xcodebuild_args）以免費的 Personal Team 自動簽章、裝到 iPhone。
## Mac 上的入口是 build.sh（讀同一份 build.cfg）。交接文件：GodotToolBox 的 docs/mac_agent_handoff.md。
class_name BuildIos
extends BuildToolchain

const HANDOFF: String = "GodotToolBox 的 docs/mac_agent_handoff.md"

## 這台機器的系統（測試換成 "Windows"、"macOS"）
var os_name: String = OS.get_name()
## 這個 Godot 版本的匯出模板資料夾（裡面要有 ios.zip）
var templates_dir: String = ""
## `xcodebuild -version` 的第一行；空 = 沒有 Xcode
var xcode_version: String = ""


static func for_this_machine() -> BuildIos:
	var machine := BuildIos.new()
	machine.templates_dir = BuildToolchain.default_templates_dir()
	if machine.os_name == "macOS":
		var output: Array = []
		if OS.execute("xcodebuild", PackedStringArray(["-version"]), output, true) == 0 and not output.is_empty():
			machine.xcode_version = String(output[0]).split("\n")[0].strip_edges()
	return machine


## xcodebuild 建到 iPhone 的參數（匯出 Xcode 專案之後，在 Mac 上跑）：自動簽章、允許 Xcode 自動建立 provisioning profile（Personal Team 需要）。
## device_id：`xcrun xctrace list devices` 或 `xcrun devicectl list devices` 看到的 iPhone UDID。
static func xcodebuild_args(project: String, scheme: String, team_id: String, device_id: String, debug: bool) -> PackedStringArray:
	return PackedStringArray(["-project", project, "-scheme", scheme, "-configuration", "Debug" if debug else "Release",
		"-destination", "id=%s" % device_id, "-allowProvisioningUpdates", "CODE_SIGN_STYLE=Automatic",
		"DEVELOPMENT_TEAM=%s" % team_id, "build"])


func available_here() -> bool:
	return os_name == "macOS"


func problems(_debug: bool) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if not available_here():
		found.append("iOS 只能在 iOS 建置機（使用者的 Mac）上建，這台是 %s：請 Mac Agent 照 %s 在 Mac 上跑 ./build.sh --target=ios" % [os_name, HANDOFF])
		return found
	var template: String = templates_dir.path_join("ios.zip")
	if not FileAccess.file_exists(template):
		found.append("找不到 iOS 匯出模板 %s（Godot 編輯器：編輯器 → 管理匯出模板 → 下載；見 %s「iOS」）" % [template, SOP])
	if xcode_version.is_empty():
		found.append("沒有 Xcode（xcodebuild -version 跑不起來）：從 App Store 安裝 Xcode，開一次並同意授權條款，再 `sudo xcode-select -s /Applications/Xcode.app`；見 %s「iOS」" % SOP)
	return found


func export_file(project_name: String, _version_file: String) -> String:
	return "%s.ipa" % project_name


## export_project_only 時 Godot 只寫出 Xcode 專案：<name>.xcodeproj（資料夾）與 <name>/。
func expected_outputs(export_name: String) -> PackedStringArray:
	return PackedStringArray(["%s.xcodeproj/" % export_name.get_basename()])


func failure_hint() -> String:
	return "iOS 的匯出問題（模板、Xcode、Team ID）見 %s「iOS」與 %s" % [SOP, HANDOFF]
