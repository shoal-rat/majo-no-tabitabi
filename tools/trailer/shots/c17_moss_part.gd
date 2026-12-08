extends "res://tools/trailer/shot.gd"
## c17 · bar 17 (0:32) · the moss curtain (quest `flowers`, step c_e3_moss): the way runs between two boulders under a
## log, closed by a hanging curtain of moss. Flying at it slowly she throws wind ahead; the wood's magic carries it on,
## the curtain is flung back and up in a burst of leaves, and she flies through the gap under the log. The camera rides
## behind her and goes through the curtain after her.
## Workaround: passing the gap ends the step, and the step's end takes the log away at once (ep3_wood reset frees the
## lintel): from t = 0.2 (before the cast: the parting itself ends the step) the story is held busy, which keeps the step (and the log) while she flies under it.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const SPEED := 6.0
const CAST_T := 0.25
var W
var pts: Array = []


func _init() -> void:
	seconds = 3.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	W = lib.X(R).wood
	var m := lib.anchor(R, "c_e3_moss")
	var sm: float = W.lane_of(m).x
	var a0: Array = W.at_s(sm - 24.0)
	await R.place(Vector3(a0[0].x, 0.0, a0[0].z), atan2(a0[1].x, a0[1].z))
	await R.story("flowers", "c_e3_moss")
	var S = R.story_sys
	await lib.read(R, func(): return not S.busy and not lib.talking(R), 60)
	var x = lib.X(R)
	for k in ["mossSeen", "mossWind", "mossThread"]:
		x._told[k] = true
	var d: Vector3 = W.d_moss
	for s in [-8.0, 0.0, 6.0, 20.0]:
		var q: Array = W.at_s(sm + s)
		pts.append(Vector3(q[0].x, R.ground(q[0].x, q[0].z) + 2.0, q[0].z))
	var st: Array = W.at_s(sm - 21.0)
	var sp := Vector3(st[0].x, R.ground(st[0].x, st[0].z) + 2.0, st[0].z)
	await R.place(Vector3(sp.x, 0.0, sp.z), atan2(d.x, d.z))
	await R.mount(SPEED)
	R.P.teleport(sp, false)
	R.note("moss %s lintel %s open %.2f step %s she %s" % [W.p_moss, W.lintel.global_position if W.lintel else null, W._open, S.current_id(), R.P.pos])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	lib.pilot(R, pts, SPEED, 3.0)
	if t > 0.2:
		R.story_sys.busy = true
	if absf(t - CAST_T) < 0.5 / 60.0:
		lib.cast(R, "wind", W.p_moss + Vector3(0, 1.8, 0))
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("she %s open %.2f parted %.1f step %s" % [R.P.pos, W._open, W.parted, R.story_sys.current_id()])


func camera(R, t: float):
	# off her right shoulder and a little above: the curtain beside her, not behind her body, as it parts
	return R.chase({"back": 3.0, "up": 1.0, "side": 1.0, "ahead": 8.0, "look_up": 0.7, "fov": 60.0, "lag": 0.4})
