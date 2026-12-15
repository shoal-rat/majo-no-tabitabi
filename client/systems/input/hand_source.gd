extends RefCounted
## Both adapters return ONE latest observation, never replay a backlog after a stall.
## All camera data is transient. A low-resolution texture exists only while the mirror is on.
enum Pose { ABSENT, PALM, FIST, SPLIT, UNCERTAIN, PREPARING, DENIED, UNAVAILABLE, STOPPED, UPRIGHT, POINTING, JOINED }
const NONE := -1
# Match Hint in tools/web/hand.mjs. No additional video data crosses the bridge.
const HINTS := ["raise", "seen", "frame", "closer", "spread", "light"]
var hint := "raise"

var _web
var _pipe := {}
var _path := ""
var _buffer := PackedByteArray()
var roll := 0.0
var late_close := false
var tip := Vector2.ZERO
# Lens-centred eye midpoint and separation in mirrored guide widths. Zero means unavailable.
var eyes := Vector3.ZERO
var palm_radius := 0.0
var mirror := true
var beauty := 1
var texture: ImageTexture
var face := Vector4.ZERO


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
		_web.start(mirror, beauty > 0)
		return true
	if _path.is_empty():
		return false
	# Early accelerated launchers reconstruct all files outside MacOS/ with
	# owner read/write only. Repair just our signed, bundled helper on opt-in.
	var mode := FileAccess.get_unix_permissions(_path)
	if mode == (FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER):
		var parent := DirAccess.open(_path.get_base_dir())
		if not parent or parent.is_link("MajoHand"):
			return false
		if FileAccess.set_unix_permissions(_path, mode | FileAccess.UNIX_EXECUTE_OWNER) != OK:
			return false
	_pipe = OS.execute_with_pipe(_path, PackedStringArray(["--camera"]), false)
	if _pipe.is_empty():
		return false
	return _pipe.stdio.store_8(1 if not mirror else (3 if beauty > 0 else 2))


func read() -> int:
	if _web != null:
		var code := int(_web.read())
		eyes = Vector3(_web.ex, _web.ey, _web.es) if code == Pose.POINTING else Vector3.ZERO
		late_close = code == Pose.FIST and _web.lateClose == true
		if code >= 0 and (code < Pose.DENIED or code == Pose.UPRIGHT or code == Pose.POINTING or code == Pose.JOINED):
			hint = HINTS[clampi(int(_web.hint), 0, HINTS.size()-1)]
			roll = float(_web.roll)
			if code == Pose.UPRIGHT or code == Pose.POINTING:
				tip = Vector2(_web.tx, _web.ty)
				palm_radius = float(_web.radius)
			if mirror:
				var raw = _web.takePreview()
				if raw != null and JavaScriptBridge.is_js_buffer(raw):
					var rgba := JavaScriptBridge.js_buffer_to_packed_byte_array(raw)
					if rgba.size() % 960 == 0 and rgba.size() > 0 and rgba.size() <= 960 * 320:
						_present(Image.create_from_data(240, rgba.size() / 960, false, Image.FORMAT_RGBA8, rgba),
							Vector4(_web.fx, _web.fy, _web.fw, _web.fh))
		return code
	if not _pipe.is_empty():
		var n: int = _pipe.stdio.get_length()
		if n > 0:
			var code := ingest(_pipe.stdio.get_buffer(n))
			if code != NONE:
				return code
		if not OS.is_process_running(_pipe.pid):
			return Pose.UNAVAILABLE
	return NONE


# A pipe read can split the header, optional fingertip or JPEG. Decode only the latest complete
# mirror, even after a slow render. Pose-only messages do not invalidate the last texture.
func ingest(bytes: PackedByteArray) -> int:
	_buffer.append_array(bytes)
	var at := 0
	var pose := NONE
	var photo := -1
	var pixels := -1
	while _buffer.size() - at >= 8:
		var length := _buffer.decode_u16(at + 6)
		var with_eyes := _buffer[at] == (Pose.POINTING | 0x80)
		var finger := _buffer[at] == Pose.UPRIGHT or _buffer[at] == Pose.POINTING or with_eyes
		var header := 13 if with_eyes else (10 if finger else 8)
		if _buffer.size() - at < header + length:
			break
		pose = Pose.POINTING if with_eyes else _buffer[at]
		eyes = Vector3(_buffer[at+10], _buffer[at+11], _buffer[at+12]) / 255.0 if with_eyes else Vector3.ZERO
		roll = float(_buffer[at + 1]) - 90.0
		if finger:
			tip = Vector2(_buffer[at+8], _buffer[at+9]) / 255.0
		if length > 0 and mirror:
			photo = at
			pixels = at + header
		at += header + length
	if photo >= 0:
		var jpg := Image.new()
		if jpg.load_jpg_from_buffer(_buffer.slice(pixels, pixels + _buffer.decode_u16(photo + 6))) == OK:
			_present(jpg, Vector4(_buffer[photo+2], _buffer[photo+3], _buffer[photo+4], _buffer[photo+5]) / 255.0)
	if at:
		_buffer = _buffer.slice(at)
	return pose


func _present(img: Image, region: Vector4) -> void:
	if texture == null or texture.get_size() != Vector2(img.get_size()) or texture.get_format() != img.get_format():
		texture = ImageTexture.create_from_image(img)
	else:
		texture.update(img)
	face = face.lerp(region, 0.38) if region.z > 0.0 and face.z > 0.0 else region


func stop() -> void:
	hint = "raise"
	texture = null
	_buffer.clear()
	face = Vector4.ZERO
	roll = 0.0
	tip = Vector2.ZERO
	eyes = Vector3.ZERO
	palm_radius = 0.0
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
