## 執行子程序：逾時就砍掉、stdout 與 stderr 輪流讀、輸出當 UTF-8 解（見 ADR-0005、ADR-0008）；測試換成假的（覆寫 run、start_daemon、sleep、now）。
class_name BuildProcess
extends RefCounted

const DEFAULT_TIMEOUT: float = 120.0


## 一次執行的結果。
class Outcome:
	## 結束代碼；無法執行或逾時是 -1
	var code: int = -1
	## stdout＋stderr（UTF-8）；逾時時最後一行說明逾時
	var text: String = ""
	var timed_out: bool = false

	func _init(exit_code: int = 0, output: String = "", killed: bool = false) -> void:
		code = exit_code
		text = output
		timed_out = killed


## 跑到結束；超過 timeout 秒就砍掉程序（timed_out、結束代碼 -1）。
# 不用 OS.execute：Windows 上中文會變亂碼，先讀完一條管線另一條塞滿會卡住，見 ADR-0005
func run(program: String, args: PackedStringArray, timeout: float = DEFAULT_TIMEOUT) -> Outcome:
	var info: Dictionary = OS.execute_with_pipe(program, args, false)
	if info.is_empty():
		return Outcome.new(-1, "無法執行 %s" % program)
	var pid: int = int(info["pid"])
	var stdio: FileAccess = info["stdio"]
	var stderr: FileAccess = info.get("stderr")
	var bytes := PackedByteArray()
	var deadline: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while OS.is_process_running(pid):
		var size_before: int = bytes.size()
		bytes.append_array(_drain(stdio))
		bytes.append_array(_drain(stderr))
		if Time.get_ticks_msec() > deadline:
			OS.kill(pid)
			bytes.append_array(_drain(stdio))
			bytes.append_array(_drain(stderr))
			return Outcome.new(-1, bytes.get_string_from_utf8() + "\n%s %s 超過 %.0f 秒沒有結束（逾時），已砍掉程序" % [
				program.get_file(), " ".join(args), timeout], true)
		if bytes.size() == size_before:
			OS.delay_msec(10)
	bytes.append_array(_drain(stdio))
	bytes.append_array(_drain(stderr))
	return Outcome.new(OS.get_process_exit_code(pid), bytes.get_string_from_utf8())


## 執行一個會在背景留下常駐程序的指令（adb start-server），等它本身結束；回傳結束代碼。
# Windows 的 console 版 Godot 會等所有子孫程序結束才退出，見 ADR-0007
func start_daemon(program: String, args: PackedStringArray, timeout: float = DEFAULT_TIMEOUT) -> int:
	if OS.get_name() != "Windows":
		return run(program, args, timeout).code
	return run("powershell.exe", PackedStringArray(["-NoProfile", "-NonInteractive", "-Command", _wmi_start_and_wait(program, args, timeout)]), timeout).code


func _wmi_start_and_wait(program: String, args: PackedStringArray, timeout: float) -> String:
	var quoted: PackedStringArray = PackedStringArray(['"%s"' % program])
	quoted.append_array(args)
	var command_line: String = " ".join(quoted).replace("'", "''")
	return ("$s = New-CimInstance -ClassName Win32_ProcessStartup -ClientOnly -Property @{ShowWindow=[uint16]0}; " +
		"$p = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine='%s'; ProcessStartupInformation=$s}; " +
		"if ($p.ReturnValue -ne 0) { exit 1 }; " +
		"Wait-Process -Id $p.ProcessId -Timeout %d -ErrorAction SilentlyContinue; exit 0") % [command_line, int(timeout)]


func sleep(seconds: float) -> void:
	OS.delay_msec(int(seconds * 1000.0))


## 秒（只用來算逾時）
func now() -> float:
	return Time.get_ticks_msec() / 1000.0


## 管線裡目前有的資料（非阻塞）
func _drain(pipe: FileAccess) -> PackedByteArray:
	var bytes := PackedByteArray()
	while pipe != null:
		var chunk: PackedByteArray = pipe.get_buffer(65536)
		if chunk.is_empty():
			break
		bytes.append_array(chunk)
	return bytes
