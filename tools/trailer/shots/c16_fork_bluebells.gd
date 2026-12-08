extends "res://tools/trailer/shot.gd"
## c16 · bar 16 (0:30) · the fork (quest `flowers`, step c_e3_fork): the lane splits round a mossy boulder; bluebells
## grow only on the right, under a thin shaft of light; on the left, shade and dead bracken. She comes down the lane and
## banks right past the boulder into the bluebells (the step ends at their far end). A high chase on her left down the lane stops
## at the fork's mouth and drifts right, panning with her as she banks through the shaft over the bells and away.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const SPEED := 7.5
var W
var fd := Vector3.ZERO
var fr := Vector3.ZERO
var pts: Array = []
var _look := Vector3.INF
var _stop_t := -1.0
var _stop_pos := Vector3.ZERO
var _stop_look := Vector3.ZERO


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func _on(s: float, lat: float, h: float, R) -> Vector3:
	var a: Array = W.at_s(s)
	var p: Vector3 = a[0] + fr * lat
	return Vector3(p.x, R.ground(p.x, p.z) + h, p.z)


func setup(R) -> void:
	lib.fast(R, true)
	W = lib.X(R).wood
	var mouth := lib.anchor(R, "c_e3_forkMouth")
	var s0: float = W.lane_of(mouth).x
	var a0: Array = W.at_s(s0 - 24.0)
	await R.place(Vector3(a0[0].x, 0.0, a0[0].z), atan2(a0[1].x, a0[1].z))
	await R.story("flowers", "c_e3_fork")
	var S = R.story_sys
	await lib.read(R, func(): return not S.busy and not lib.talking(R), 60)
	lib.X(R)._told["fork"] = true
	var f: Array = W.at_s(s0)
	fd = f[1]
	fr = Vector3(-fd.z, 0, fd.x)
	# the right-hand way: past the boulder (on the lane at s0 + 7) over the bluebells, out at the fork's end
	pts = [_on(s0 - 2.0, 0.6, 2.4, R), _on(s0 + 6.0, 3.6, 2.0, R), _on(s0 + 13.0, 3.2, 2.0, R), _on(s0 + 24.0, 1.0, 2.4, R)]
	var st: Vector3 = _on(s0 - 16.0, 0.0, 2.6, R)
	await R.place(Vector3(st.x, 0.0, st.z), atan2(fd.x, fd.z))
	await R.mount(SPEED)
	R.P.teleport(st, false)
	R.note("fork s %.1f mouth %s she %s step %s" % [s0, mouth, R.P.pos, S.current_id()])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.pilot(R, pts, SPEED, 3.0)
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("she %s step %s" % [R.P.pos, R.story_sys.current_id()])


func camera(R, t: float):
	# a high chase on her left down the lane to the fork's mouth; there the lens stops (it would go into the boulder and
	# then the shaft) and drifts right onto the lit lane's line (3.2 m up, clear over the boulder's right shoulder), the
	# look following her as she banks past the boulder through the shaft over the bluebells and away down the lane
	var mouth := lib.anchor(R, "c_e3_forkMouth")
	var s0: float = W.lane_of(mouth).x
	var sh: float = W.lane_of(R.P.pos).x
	var her: Vector3 = R.P.visual_pos + Vector3(0, 0.3, 0)
	if _look == Vector3.INF:
		_look = her
	_look = _look.lerp(her, 1.0 - exp(-(1.0 / 60.0) / 0.18))
	if _stop_t < 0.0:
		var v: Dictionary = R.chase({"back": 3.4, "up": 1.4, "side": -1.6, "ahead": 6.0, "look_up": -0.6, "fov": 62.0, "lag": 0.3})
		if sh < s0 + 1.5:
			return v
		_stop_t = t
		_stop_pos = v.pos
		_stop_look = v.look
	var k := clampf((t - _stop_t) / 1.3, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var to := _on(s0 + 0.5, 1.6, 3.2, R)
	return view(_stop_pos.lerp(to, k), _stop_look.lerp(_look, k), 62.0)
