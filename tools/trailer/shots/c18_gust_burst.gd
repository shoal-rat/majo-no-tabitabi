extends "res://tools/trailer/shot.gd"
## c18 · bar 18 (0:34) · the wood's mouth (quest `flowers`, step c_e3_gust): low boughs hang across the last of the
## way with bright light behind them. Slowing in front of them she throws an ordinary small wind; the wood makes it
## enormous: the boughs are thrown back, leaves burst out over the flower sea, the light floods in and she is stopped in
## the air (the step's own beat; its lines wait unread). The camera, close behind her, pulls back fast and up as the
## light bursts in.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const SPEED := 5.0
const CAST_T := 0.35
var W
var pts: Array = []
var _t_gust := -99.0


func _init() -> void:
	seconds = 3.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	W = lib.X(R).wood
	var e := lib.anchor(R, "c_e3_edge")
	var se: float = W.lane_of(e).x
	var a0: Array = W.at_s(se - 24.0)
	await R.place(Vector3(a0[0].x, 0.0, a0[0].z), atan2(a0[1].x, a0[1].z))
	await R.story("flowers", "c_e3_gust")
	var S = R.story_sys
	await lib.read(R, func(): return not S.busy and not lib.talking(R), 60)
	lib.X(R)._told["edge"] = true
	lib.X(R)._told["edgeHint"] = true
	var d: Vector3 = W.d_edge
	for s in [-12.0, -7.0, -4.0]:
		var q: Array = W.at_s(se + s)
		pts.append(Vector3(q[0].x, R.ground(q[0].x, q[0].z) + 2.2, q[0].z))
	var st: Array = W.at_s(se - 19.0)
	var sp := Vector3(st[0].x, R.ground(st[0].x, st[0].z) + 2.2, st[0].z)
	await R.place(Vector3(sp.x, 0.0, sp.z), atan2(d.x, d.z))
	await R.mount(SPEED)
	R.P.teleport(sp, false)
	R.note("edge %s d %s flung %s she %s step %s" % [W.p_edge, d, W.flung, R.P.pos, S.current_id()])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	# slowing toward the boughs: off the stick from t = 0 (the broom coasts down)
	if t < 0.0:
		lib.pilot(R, pts, SPEED, 2.0)
	else:
		R.move(0.0, 0.0)
	if absf(t - CAST_T) < 0.5 / 60.0:
		lib.cast(R, "wind", W.p_edge + Vector3(0, 2.0, 0))
	if W.flung and _t_gust < -50.0:
		_t_gust = t
		R.note("gust at t=%.2f she %s" % [t, R.P.pos])


func camera(R, t: float):
	var d: Vector3 = W.d_edge
	var her: Vector3 = R.P.visual_pos
	# close behind her shoulder before the burst; from the burst a fast pull-back (0.9 s), short (4.6 m: further back the
	# trunks close in front of the lens) and up, the lens widening hard as the light comes in
	var g := _t_gust if _t_gust > -50.0 else 99.0
	var k := along(t, g + 0.05, g + 0.95, "out")
	var back := lerpf(2.6, 4.6, k)
	var up := lerpf(0.55, 1.7, k)
	var sh: float = W.lane_of(her).x
	var a: Array = W.at_s(sh - back)
	var lp: Vector3 = a[0]
	var ld: Vector3 = a[1]
	var side := Vector3(-ld.z, 0, ld.x)
	var pos := Vector3(lp.x, her.y + up, lp.z) + side * lerpf(0.5, 0.3, k)
	var look: Vector3 = W.p_edge + Vector3(0, lerpf(2.0, 3.0, k), 0)
	return view(pos, look, lerpf(56.0, 82.0, k))
