extends RefCounted
## Both adapters return ONE latest observation, never replay a backlog after a stall.
## No camera data or permission decision is persisted. Only pose and error codes enter gameplay.
enum Pose { ABSENT, PALM, FIST, SPLIT, UNCERTAIN, PREPARING, DENIED, UNAVAILABLE, STOPPED }
const NONE := -1

var _web
var _pipe := {}
var _path := ""


func setup() -> void:
	if OS.has_feature("web"):
		var host = JavaScriptBridge.get_interface("window").MajoWeb
		if host:
			_web = host.hand
	elif OS.has_feature("macos") and not OS.has_feature("editor"):
		var helper := OS.get_executable_path().get_base_dir().get_base_dir().path_join("Helpers/MajoHand")
		if FileAccess.file_exists(helper):
			_path = helper


func available() -> bool:
	return _web != null or not _path.is_empty()


func start() -> bool:
	if _web != null:
		_web.start()
		return true
	if _path.is_empty():
		return false
	_pipe = OS.execute_with_pipe(_path, PackedStringArray(["--camera"]), false)
	if _pipe.is_empty():
		return false
	return _pipe.stdio.store_8(1)


func read() -> int:
	if _web != null:
		return int(_web.read())
	if not _pipe.is_empty():
		var n: int = _pipe.stdio.get_length()
		if n > 0:
			var data: PackedByteArray = _pipe.stdio.get_buffer(n)
			if not data.is_empty():
				return data[-1]
		if not OS.is_process_running(_pipe.pid):
			return Pose.UNAVAILABLE
	return NONE


func stop() -> void:
	if _web != null:
		_web.stop()
	if not _pipe.is_empty():
		var pid: int = _pipe.pid
		_pipe.stdio.store_8(0)
		_pipe.stdio.close()
		_pipe.stderr.close()
		_pipe.clear()
		_reap(pid)


# Unix children stay in the process table until their parent collects their status.
# Allow the capture session to exit without ever blocking a render or physics tick.
func _reap(pid: int) -> void:
	var tree = Engine.get_main_loop()
	while tree is SceneTree and OS.is_process_running(pid):
		await tree.create_timer(0.25, true, false, true).timeout
