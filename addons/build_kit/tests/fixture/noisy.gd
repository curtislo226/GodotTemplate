## build_kit 測試用（BuildDevice.Runner）：先往 stderr 寫 <KB> 千位元組，再往 stdout 印一行 STDOUT-END、等 <秒> 秒後結束（結束代碼 3）。
## 參數：-- <KB> <秒>。模擬 adb 往 stderr 寫很長的錯誤（超過管線緩衝區）或卡住不結束。
extends SceneTree


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var kilobytes: int = args[0].to_int() if args.size() > 0 else 0
	var seconds: float = args[1].to_float() if args.size() > 1 else 0.0
	var line: String = "x".repeat(16383)   # 一行 16 KB（printerr 一行一行很慢）
	for i: int in ceili(kilobytes / 16.0):
		printerr(line)
	print("STDOUT-END")
	OS.delay_msec(int(seconds * 1000.0))
	quit(3)
