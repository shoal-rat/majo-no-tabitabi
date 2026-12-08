extends "res://tools/trailer/shot.gd"
## c20 · bar 20 (0:38) · the wind on the flowers (quest `flowers`, step c_e3_crown, the sea `bloom`): she skims the
## red band low along its longest straight run heading east (the sea's open side and the ruin ahead, sky behind the
## petals) and casts wind just ahead of her three times; where it lands the heads bow in a wave and a whirl of red
## petals goes up (the band's own colours), and she flies through it with her own wake of petals behind the broom.
## The camera chases close behind her at her height (lower, the meadow grass fills the frame's foot), tilted up a
## little so the petals rise against the sky, through the whirl.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const SPEED := 8.5
const HEIGHT := 1.7
const CASTS := [0.0, 1.2, 2.4]
const AHEAD := 6.0
var run := {}
var pts: Array = []


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	await lib.sea_setup(R)
	var sea = lib.X(R).sea
	run = lib.longest(R, sea, 0, 3.0, Vector3(1, 0, 0), deg_to_rad(45.0))
	R.note("red run %s" % [run])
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
	R.P.teleport(Vector3(st.x, R.ground(st.x, st.z) + HEIGHT, st.z), false)
	R.note("start %s girl %s" % [R.P.pos, lib.npc("flowerGirl")])
	lib.fast(R, false)


func drive(R, t: float) -> void:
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
	return R.chase({"back": lerpf(3.0, 2.6, along(t, -0.5, 4.0)), "up": 0.0, "side": 0.5, "ahead": 6.0, "look_up": 1.0, "fov": 64.0, "lag": 0.25})
