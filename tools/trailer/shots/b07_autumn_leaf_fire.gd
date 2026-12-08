extends "res://tools/trailer/shot.gd"
## b07 · bar 7 · autumn by the stone ring (quest `apprentice`, step `c_e1_autumn`, Fran at c_e1_autumnFran): the three
## drifts of leaves are gusted into the ring before the take (as a player does it), and she waters a firebreak 6.5 m round the stones (closer, the blast made steam);
## in the take she sends fire into the ring, the leaf pile goes up in flames, and her gust (t 1.9) throws the sparks. The camera
## cranes down from over the glade to 6.5 m above the ring (lower, it went into the smoke).

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const CAST_T := 0.2
const GUST_T := 1.9
var Y
var c := Vector3.ZERO
var her := Vector3.ZERO


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	dialogue = false
	preroll = 1.5
	args = {"quality": "ultra", "hour": "15.5", "god": "1"}


func setup(R) -> void:
	await R.story("apprentice", "c_e1_autumn")
	R.weather({"cover": 0.35, "rain": 0.0, "wind": 0.2})
	var B = preload("res://systems/story/client/ep1_stage.gd").of(R.story_sys)
	Y = B.year
	await lib.start(R, func(): return not lib.talking(R) and bool(Y._rake.on))
	c = Y.ring_pos()
	# rake: each drift gusted toward the ring from 3 m behind it (untimed, the viewport off)
	lib.fast(R, true)
	for k in Y.drifts.size():
		for tries in 5:
			var q = Y.drift_pos(k)
			if q == null:
				break
			var back: Vector3 = q - c
			back.y = 0.0
			var at: Vector3 = q + back.normalized() * 3.0
			await R.place(Vector3(at.x, 0.0, at.z), atan2(c.x - at.x, c.z - at.z))
			await lib.cast_now(R, "wind", c + Vector3(0, 0.3, 0))
			await R.until(func(): return float(Y.drifts[k].t) < 0.0, 2.0)
			await R.frames(30)
	lib.fast(R, false)
	R.note("raked %d of %d" % [int(Y._rake.n), Y.drifts.size()])
	await lib.read(R, func(): return bool(Y._leaves.on) and not lib.talking(R) or R.story_sys.current_id() != "c_e1_autumn")
	# 5 m from the ring on the cottage side, facing it
	var v := Vector3(-0.8, 0.0, 0.6).normalized()
	her = c + v * 5.0
	await R.place(Vector3(her.x, 0.0, her.z), atan2(-v.x, -v.z))
	# a careful hand first: a ring of water on the grass 6.5 m out (puddles ~2 m in radius: their inner edge stays outside
	# the fireball's 3 m blast, which would turn a puddle into a steam cloud), so a grass fire stops short of the lawn
	lib.fast(R, true)
	for ring_r in [6.5]:
		var n := 12
		for i in n:
			var a := TAU * i / n
			var q := Vector3(c.x + sin(a) * ring_r, 0.0, c.z + cos(a) * ring_r)
			q.y = R.ground(q.x, q.z) + 0.05
			await lib.cast_now(R, "water", q)
			await R.frames(12)
	await R.frames(90)
	lib.fast(R, false)
	await R.frames(20)
	R.note("leaves on %s, ring %s, she at %s" % [Y._leaves.on, c, R.P.pos])


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - CAST_T) < 0.5 / 60.0:
		lib.cast(R, "fire", c + Vector3(0, 0.25, 0))
	if absf(t - GUST_T) < 0.5 / 60.0:
		# a gust from her side through the burning pile: the sparks fly
		lib.cast(R, "wind", c + Vector3(0, 0.4, 0))
	if absf(t - 2.5) < 0.5 / 60.0:
		R.note("lit %s, burn %.2f, sparks %d" % [Y._leaves.lit, Y._leaves.burn, Y._leaves.sparks])


func camera(R, t: float):
	var u := along(t, -handles - preroll, seconds + handles, "smoother")
	var gy: float = R.ground(c.x, c.z)
	# crane down from high over the ring's south-west side (she beyond it, Fran off to the right) to a high three-quarter
	var a := Vector3(c.x - 3.2, gy + 13.0, c.z - 4.2)
	# ends 6.5 m up and 7 m out: above the smoke, the pile still filling the lower middle
	var b := Vector3(c.x - 4.6, gy + 6.5, c.z - 5.6)
	var look := Vector3(c.x, gy + lerpf(0.0, 0.5, u), c.z + lerpf(0.6, 0.3, u))
	return view(a.lerp(b, u), look, lerpf(52.0, 44.0, u))
