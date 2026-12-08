extends "res://tools/trailer/shot.gd"
## b05 · bar 5 · spring at Fran's glade (quest `apprentice`, step `c_e1_spring`, Fran at c_e1_springFran, morning): the
## bottle lesson. She stands 6 m from her bottle on its stump and sends a small wind at it: the gust runs through the
## grass, the bottle rattles and stands. The camera lies low in the grass east of the stump, on her line, and pushes in on the bottle.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const CAST_T := 0.55          # s: the throw (the gust leaves her hand ~0.2 s later)
var top := Vector3.ZERO       # the middle of her bottle
var her := Vector3.ZERO
var Y


func _init() -> void:
	seconds = 3.0
	handles = 0.5
	dialogue = false
	preroll = 1.5
	args = {"quality": "ultra", "hour": "9.0", "god": "1"}


func setup(R) -> void:
	await R.story("apprentice", "c_e1_spring")
	R.weather({"cover": 0.3, "rain": 0.0})
	var B = preload("res://systems/story/client/ep1_stage.gd").of(R.story_sys)
	await lib.start(R, func(): return not lib.talking(R) and str(B.task) == "wind", Vector3(0, 0, -1.6))
	Y = B.year
	top = B.year.bottle_top(0)
	# west of the stump on open grass (the boulders lie north of it), facing it: seen in profile from the meadow
	her = lib.open_spot(R, top, 5.2, -PI / 2.0 - 0.15, 0.8)
	await R.place(Vector3(her.x, 0.0, her.z), atan2(top.x - her.x, top.z - her.z))
	R.note("bottle top %s, she at %s" % [top, R.P.pos])


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - CAST_T) < 0.5 / 60.0:
		lib.cast(R, "wind", top + Vector3(0, 0.05, 0))
	if absf(t - 1.6) < 0.5 / 60.0:
		var b = Y._bottle(0)
		var rows: Array = b.log_rows() if b else []
		R.note("bottle: %s, state %s" % [str(rows[-1]) if rows.size() else "no gust", str(b.state) if b else "?"])


func camera(R, t: float):
	var u := along(t, -handles - preroll, seconds + handles, "smoother")
	var gy: float = R.ground(top.x + 2.0, top.z - 1.2)
	# low in the grass just east of the stump, on her line: the bottle big in the foreground, she behind it casting
	var from := Vector3(top.x + 3.1, gy + 0.5, top.z - 1.7)
	var to := Vector3(top.x + 1.9, gy + 0.55, top.z - 1.05)
	var look := top.lerp(Vector3(her.x, top.y + 0.6, her.z), lerpf(0.34, 0.26, u))
	return view(from.lerp(to, u), look, lerpf(42.0, 38.0, u))
