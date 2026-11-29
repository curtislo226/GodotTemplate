## build_kit 測試用：在子行程裡用 BuildDevice.Runner 跑 noisy.gd，印一行 PROBE <JSON>（結束代碼、輸出長度、有沒有收到 stdout、花幾毫秒、輸出結尾）。
## 在子行程跑是為了讓測試有自己的逾時保護：Runner 卡住時測試砍掉這個行程、判失敗，不會讓測試總管卡死。
## 參數：-- <KB> <秒> <Runner 逾時秒數>
extends SceneTree


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 3:
		printerr("要三個參數：<KB> <秒> <Runner 逾時秒數>")
		quit(2)
		return
	var runner := BuildDevice.Runner.new()
	runner.timeout = args[2].to_float()
	var start: int = Time.get_ticks_msec()
	var result: Array = runner.run(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://addons/build_kit/tests/fixture/noisy.gd", "--", args[0], args[1]]))
	var output: String = result[1]
	print("PROBE " + JSON.stringify({"code": result[0], "length": output.length(), "stdout": output.contains("STDOUT-END"),
		"msec": Time.get_ticks_msec() - start, "tail": output.right(300)}))
	quit(0)
