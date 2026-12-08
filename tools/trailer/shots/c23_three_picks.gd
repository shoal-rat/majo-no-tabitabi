extends "res://tools/trailer/shot.gd"
## c23 · bar 23 (0:44) · the crown's three flowers (quest `flowers`, step c_e3_crown: one from each of the red, blue and
## yellow bands). Low over the sea on the broom she crosses the bands in a straight line: slow over a band she still
## lacks (the game's own pick: dwell 0.6 s under 2.4 m and 5 m/s, she leans, a stem snaps, a few petals of its colour
## fly), a dash over a band she has (braking hard into the next). Yellow, red, blue. The camera tracks alongside a
## little ahead of her and above the meadow grass.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const SLOW := 3.2
const FAST := 10.0
const LOW := 1.35
var cr := {}
var pts: Array = []
var picks := 0


func _init() -> void:
	seconds = 6.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	await lib.sea_setup(R, false)
	var x = lib.X(R)
	var sea = x.sea
	var girl = lib.npc("flowerGirl")
	var gp: Vector3 = girl if girl is Vector3 else lib.anchor(R, "flowerGirl")
	cr = lib.crossing(R, sea, [2, 0, 1, 2], 5.0, gp, 14.0, 10.0, 30.0)
	var d: Vector3 = cr.dir
	var r0: float = float(cr.marks[1][0])
	var b0: float = float(cr.marks[2][0])
	var b1: float = float(cr.marks[2][1])
	# in high (no dwell up there) to 6 m before the red, then low: the yellow's end (pick), the red, the blue, on past it
	for sv in [r0 - 6.0, r0 + 3.0, b0 + 3.0, b1 - 1.0, b1 + 8.0]:
		var q: Vector3 = cr.p + d * sv
		pts.append(Vector3(q.x, R.ground(q.x, q.z) + LOW, q.z))
	var st: Vector3 = pts[0] - d * (SLOW * 1.5 + 0.5)
	await R.place(Vector3(st.x, 0.0, st.z), atan2(d.x, d.z))
	await R.mount(SLOW)
	R.P.teleport(Vector3(st.x, R.ground(st.x, st.z) + 3.0, st.z), false)
	R.note("crossing %s start %s picks %s" % [cr, R.P.pos, x.vars().get("e3_picks")])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	var P = R.P
	var x = lib.X(R)
	var have = x.vars().get("e3_picks")
	var n: int = have.size() if have is Dictionary else 0
	if n != picks:
		picks = n
		R.note("pick %d (%s) over band %d at %s v %.1f" % [n, have, x.sea.band_at(P.pos.x, P.pos.z), P.pos, float(P.broom.speed)])
	# high (3 m) until 1 m short of the first low point, then the pilot holds LOW
	if lib.pilot_i == 0 and Vector2(pts[0].x - P.pos.x, pts[0].z - P.pos.z).length() > 1.0:
		lib.fly_to(R, pts[0] + Vector3(0, 1.6, 0), SLOW, 2.9)
		return
	if lib.pilot_i == 0:
		lib.pilot_i = 1
	# slow over a band she lacks, a dash over one she has; brake hard (back on the stick) into a band she lacks
	var b: int = x.sea.band_at(P.pos.x, P.pos.z)
	var lacks: bool = b >= 0 and b <= 2 and not (have is Dictionary and (have as Dictionary).has(str(b)))
	var want := SLOW if lacks else FAST
	lib.pilot(R, pts, want, 2.0)
	if float(P.broom.speed) > want + 0.6:
		R.move(0.0, -1.0)
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("t %.1f band %d lacks %s v %.1f alt %.2f" % [t, b, lacks, float(P.broom.speed), P.pos.y - R.ground(P.pos.x, P.pos.z)])


func camera(R, t: float):
	# a little above her (lower, the meadow grass hides the heads she picks from)
	return R.chase({"back": -1.6, "up": 0.8, "side": 4.4, "ahead": 0.6, "look_up": -0.25, "fov": 44.0, "lag": 0.35})
