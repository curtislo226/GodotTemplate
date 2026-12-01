## build_kit 測試用：用 BuildProcess.start_daemon 執行一個會在背景留下常駐程序的指令，然後結束。
extends SceneTree


func _initialize() -> void:
	var code: int = BuildProcess.new().start_daemon("cmd.exe", PackedStringArray(["/c", "start", "/b", "ping", "-n", "30", "127.0.0.1"]))
	print("DAEMON-PROBE %d" % code)
	quit(0)
