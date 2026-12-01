## build_kit 測試用：在子行程裡用 BuildProcess 跑 noisy.gd，印一行 PROBE <JSON>（結束代碼、逾時、輸出長度、有沒有收到 stdout、花幾毫秒、輸出結尾）。
## 參數：-- <KB> <秒> <逾時秒數>
extends SceneTree


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 3:
		printerr("要三個參數：<KB> <秒> <逾時秒數>")
		quit(2)
		return
	var start: int = Time.get_ticks_msec()
	var result: BuildProcess.Outcome = BuildProcess.new().run(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://addons/build_kit/tests/fixture/noisy.gd", "--", args[0], args[1]]), args[2].to_float())
	var output: String = result.text
	print("PROBE " + JSON.stringify({"code": result.code, "timed_out": result.timed_out, "length": output.length(), "stdout": output.contains("STDOUT-END"),
		"msec": Time.get_ticks_msec() - start, "tail": output.right(300)}))
	quit(0)
