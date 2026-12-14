## 手機工具鏈的測試：BuildAndroid（SDK、JDK、模板、keystore 檢查）與 BuildIos（iOS 建置機、Xcode 參數）。
## 執行：godot --headless --path . -s res://addons/build_kit/tests/build_toolchain_tests.gd
extends "res://addons/build_kit/tests/build_kit_test_base.gd"


func _run() -> void:
	_test_android()
	_test_ios()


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
	var skip: String = machine.skip_reason(false)
	_check(skip.contains("GODOT_ANDROID_KEYSTORE_RELEASE_PATH") and skip.contains("GODOT_ANDROID_KEYSTORE_RELEASE_USER")
		and skip.contains("GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD") and skip.contains("sop/mobile_export") and skip.contains("簽章（keystore）"),
		"沒指定平台的 release 建置、沒設 keystore → 略過 android，說缺哪三個變數、指向 SOP「簽章（keystore）」：%s" % skip)
	_check(machine.skip_reason(true).is_empty(), "debug 建置不需要 release keystore → 不略過")
	_write(root.path_join("release.keystore"), "")
	machine.env = {"GODOT_ANDROID_KEYSTORE_RELEASE_PATH": root.path_join("release.keystore"),
		"GODOT_ANDROID_KEYSTORE_RELEASE_USER": "me", "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD": "x"}
	_check(machine.problems(false).is_empty() and machine.skip_reason(false).is_empty(), "release keystore 從環境變數讀（不進 repo）；設好了就不略過")
	machine = _android_machine()
	machine.sdk_packages = PackedStringArray(["build-tools;36.1.0", "platforms;android-36"])
	_write(root.path_join("sdk/platforms/android-36/android.jar"), "")
	all = "\n".join(machine.problems(true))
	_check(all.contains("build-tools;36.1.0") and all.contains("sdkmanager") and not all.contains("android-36\""),
		"build.cfg 要的 SDK 套件沒裝 → 指出哪一個與 sdkmanager 指令（4.8-stable 要 build-tools 36.1.0，Android Studio 預設只裝 36.0.0）")
	_write(root.path_join("sdk/build-tools/36.1.0/apksigner"), "")
	_check(machine.problems(true).is_empty(), "SDK 套件都在 → 沒問題")
	machine = _android_machine()
	DirAccess.remove_absolute(root.path_join("data/keystores/debug.keystore"))
	_write(root.path_join("ci.keystore"), "")
	machine.env = {"GODOT_ANDROID_KEYSTORE_DEBUG_PATH": root.path_join("ci.keystore")}
	_check(machine.problems(true).is_empty(), "debug keystore 也可以用 GODOT_ANDROID_KEYSTORE_DEBUG_PATH（CI 臨時產生的）")
	_check(machine.export_file("Demo", "0.4.2") == "Demo-0.4.2-android.apk" and machine.artifact_extension() == "apk"
		and BuildPipeline.artifact_file("Demo", "0.4.2", "web") == "Demo-0.4.2-web.zip", "產物命名：<name>-<版本>-android.apk（安裝檔本身；其他平台是 zip）")


func _test_ios() -> void:
	print("[BuildIos]")
	var windows: BuildIos = _ios_machine("Windows")
	var all: String = "\n".join(windows.problems(true))
	_check(not windows.available_here() and all.contains("iOS 建置機") and all.contains("mac_agent_handoff")
		and windows.skip_reason(true).contains("iOS 建置機"),
		"在 Windows 上：不能建（沒指定平台時略過），明確說要到 iOS 建置機（Mac）上做，指向交接文件")
	_check(_ios_machine().skip_reason(false).is_empty(), "Mac 上：不略過 ios")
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
