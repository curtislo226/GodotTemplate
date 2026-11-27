## build_kit 測試用：第一個參數當結束代碼（"env:NAME" = 用環境變數 NAME 的值，測 [test_env]），其餘參數一個一行印出來（模擬測試輸出）。
extends SceneTree


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var value: String = args[0] if not args.is_empty() else "0"
	if value.begins_with("env:"):
		value = OS.get_environment(value.trim_prefix("env:"))
	for i: int in range(1, args.size()):
		print(args[i])
	quit(value.to_int())
