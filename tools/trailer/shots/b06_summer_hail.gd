extends "res://tools/trailer/shot.gd"
## b06 · bar 6 · summer at the washing line (quest `apprentice`, step `c_e1_summer`, Fran at c_e1_summerFran,
## afternoon): Fran's little rain cloud drifts in over the sheets and rains on them; she casts ice into it and the rain
## turns to hail that bounces off the sheets while the cloud shrinks. The camera dollies along the line on her side.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const CAST_T := 0.45
var Y
var line := Vector3.ZERO


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	dialogue = false
	preroll = 1.5
	args = {"quality": "ultra", "hour": "15.0", "god": "1"}


func setup(R) -> void:
	await R.story("apprentice", "c_e1_summer")
	R.weather({"cover": 0.25, "rain": 0.0})
	var B = preload("res://systems/story/client/ep1_stage.gd").of(R.story_sys)
	Y = B.year
	await lib.start(R, func(): return not lib.talking(R) and bool(Y._rain.on))
	line = Y._line_center()
	# stand on the cloud's side of the sheets, off its path (south), facing where it will hang
	var c: Vector3 = Y._rain.pos
	var v := Vector3(c.x - line.x, 0, c.z - line.z).normalized()
	var at := line + v * 3.0 + Vector3(0, 0, -3.5)
	var aim := line + v * 4.5
	await R.place(Vector3(at.x, 0.0, at.z), atan2(aim.x - at.x, aim.z - at.z))
	# let the cloud come in over the sheets (it rains from the first moment): the timeline starts when it is ~5.5 m out
	await R.until(func(): return Vector2(Y._rain.pos.x - line.x, Y._rain.pos.z - line.z).length() < 5.5, 20.0)
	R.note("cloud at %s, line %s, she at %s" % [Y._rain.pos, line, R.P.pos])


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - CAST_T) < 0.5 / 60.0:
		lib.cast(R, "ice", Y._rain.pos)
	if absf(t - CAST_T - 0.4) < 0.5 / 60.0:
		R.note("hail %.2f, wet %.2f" % [Y._rain.hail, Y._rain.wet])


func camera(R, t: float):
	var u := along(t, -handles - preroll, seconds + handles, "smoother")
	var gy: float = R.ground(line.x - 5.0, line.z - 4.0)
	# her side of the line (west), dollying along it (+z): she in the lower left, the sheets and the cloud over them
	var from := Vector3(line.x - 6.4, gy + 1.3, line.z - 8.0)
	var to := Vector3(line.x - 5.8, gy + 1.6, line.z - 2.2)
	var look := Vector3(line.x - lerpf(3.2, 2.2, u), gy + lerpf(3.1, 3.4, u), line.z + lerpf(-1.4, 0.0, u))
	return view(from.lerp(to, u), look, 54.0)
