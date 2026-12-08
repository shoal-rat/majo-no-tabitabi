extends "res://tools/trailer/shot.gd"
## c50 · bar 50 (1:38) · the climax's flower sea, full colour (quest `flowers`, step c_e3_crown, the sea `bloom`): fast
## and low along the red band (cruise, no boost: the boost wake's white streaks cover her), she throws wind ahead of
## her four times and tears through each whirl of petals it lifts. The camera chases low and close on her left, wide.
## (v1 crossed the bands at boost: the wake hid her and the line ran over grass gaps.)

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const SPEED := 10.5
const HEIGHT := 1.8
const CASTS := [-0.3, 0.45, 1.2, 1.95]
const AHEAD := 7.5
var run := {}
var pts: Array = []
var _st := Vector3.ZERO


func _init() -> void:
	seconds = 3.0
	handles = 0.5
	# a long preroll: 90 frames after setup the world's first rescan from the lens rebuilt the near flowers and grass for
	# ~2.7 s (v3/v2: near sea and grass gone f29-190, flat ground); it now happens before the recording
	preroll = 4.5
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	await lib.sea_setup(R)
	var sea = lib.X(R).sea
	# the red band's longest full run heading east (c20's: 50 m in the open; the yellow's ran along the rim into the wood)
	run = lib.longest(R, sea, 0, 3.0, Vector3(1, 0, 0), deg_to_rad(45.0))
	R.note("run %s" % [run])
	var p: Vector3 = run.p
	var d: Vector3 = run.dir
	var L0: float = run.len
	# the flight: from 20 m before the run's start (over the bands before it) to beyond its end
	for s in [L0 * 0.25, L0 * 0.5, L0 * 0.75, L0, maxf(L0 + 30.0, 50.0)]:
		var q: Vector3 = p + d * s
		pts.append(Vector3(q.x, R.ground(q.x, q.z) + HEIGHT, q.z))
	var st: Vector3 = p - d * (SPEED * 1.2)
	await R.place(Vector3(st.x, 0.0, st.z), atan2(d.x, d.z))
	await R.mount(SPEED)
	_st = Vector3(st.x, R.ground(st.x, st.z) + HEIGHT, st.z)
	R.P.teleport(_st, false)
	R.note("start %s girl %s" % [R.P.pos, lib.npc("flowerGirl")])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	# held at the start through the long preroll (the flight then runs as with a 1 s preroll)
	if t < -1.5:
		R.P.teleport(_st, false)
		R.P.broom.speed = SPEED
		return
	lib.tick(R)
	lib.pilot(R, pts, SPEED, 5.0)
	for c in CASTS:
		if absf(t - c) < 0.5 / 60.0:
			var P = R.P
			var f := Vector3(sin(P.broom.course), 0, cos(P.broom.course))
			var q: Vector3 = P.pos + f * AHEAD
			lib.cast(R, "wind", Vector3(q.x, R.ground(q.x, q.z) + 0.3, q.z))
			R.note("wind at %s band %d" % [q, lib.X(R).sea.band_at(q.x, q.z)])


func camera(R, t: float):
	# low and close behind her on her left, wide, looking up a little: she tears through each whirl, the petals past the lens
	return R.chase({"back": 2.6, "up": -0.1, "side": -0.9, "ahead": 7.0, "look_up": 0.9, "fov": 70.0, "lag": 0.2})
