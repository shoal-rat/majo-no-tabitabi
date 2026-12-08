extends "res://tools/trailer/shot.gd"
## c17b · bar 17 beat 3 (0:33) · under the trunk, low (quest `flowers`, step c_e3_moss). Substitute: the `snag` spot has
## no fallen trunk (the trial's snag is a branch that hooks her hat), so this is the moss gap's own log, laid across its
## two boulders. The curtain is already flung open by her wind (cast in setup from 14 m); she comes at the gap a little
## high, dips under the log and rises again beyond it. The camera chases close behind her at her height and ducks under
## the log with her (a camera in front of her, low, ran into the slope's tall grass).
## Workaround (as c17): the story is held busy while she passes, so the step's end does not take the log away.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const SPEED := 7.0
var W
var pts: Array = []


func _init() -> void:
	seconds = 2.5
	handles = 0.5
	preroll = 1.5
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
	# her wind from 14 m out flings the curtain open (it stays open 12 s)
	var c0: Array = W.at_s(sm - 14.0)
	await R.place(Vector3(c0[0].x, 0.0, c0[0].z), atan2(d.x, d.z))
	await lib.cast_now(R, "wind", W.p_moss + Vector3(0, 1.8, 0))
	R.note("after the cast: parted %.1f" % W.parted)
	# a little high on the way in, down under the log, up again beyond it
	for k in [[-9.0, 2.9], [-3.0, 2.2], [0.0, 1.55], [3.5, 1.9], [10.0, 2.9], [24.0, 3.0]]:
		var q: Array = W.at_s(sm + float(k[0]))
		pts.append(Vector3(q[0].x, R.ground(q[0].x, q[0].z) + float(k[1]), q[0].z))
	var st: Array = W.at_s(sm - 26.5)
	var sp := Vector3(st[0].x, R.ground(st[0].x, st[0].z) + 2.9, st[0].z)
	await R.place(Vector3(sp.x, 0.0, sp.z), atan2(d.x, d.z))
	await R.mount(SPEED)
	R.P.teleport(sp, false)
	R.note("moss %s lintel %s she %s" % [W.p_moss, W.lintel.global_position if W.lintel else null, R.P.pos])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	lib.pilot(R, pts, SPEED, 2.5)
	if t > -0.5:
		R.story_sys.busy = true
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("she %s h %.2f open %.2f step %s" % [R.P.pos, R.P.pos.y - R.ground(R.P.pos.x, R.P.pos.z), W._open, R.story_sys.current_id()])


func camera(R, t: float):
	# in front of her, flying backwards, low: looking back at her face as she dips under the log
	return R.chase({"back": 3.0, "up": 0.15, "side": 0.4, "ahead": 6.0, "look_up": 0.45, "fov": 62.0, "lag": 0.2})
