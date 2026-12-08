extends "res://tools/trailer/shot.gd"
## a47 · bar 47 (1:32), the deep wood at dawn: she threads the wood's light shafts at full boost along the lane under
## the closed canopy (chapter three, quest `flowers` at step `canopy`: the shafts she follows, the 11 m ceiling). She
## takes the first three (each bursts into sparks as she passes through) and slips past the fourth a few metres aside,
## so the step stays put. The camera rides low behind her.

const PATH := [Vector2(-1705.0, 142.0), Vector2(-1668.0, 158.0), Vector2(-1612.0, 182.0), Vector2(-1556.0, 170.0),
	Vector2(-1506.0, 196.0)]     # the lane (journey-map DEEPWOOD.lane), led in from the open
const HEIGHT := 3.0
const AHEAD := 9.0


func _init() -> void:
	seconds = 5.5
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "6.8", "god": "1", "outfit": "elaina", "broom": "1"}


func setup(R) -> void:
	await R.story("flowers", "canopy")
	R.weather({"cover": 0.4, "rain": 0.0})
	# on the lane just inside its mouth: the first shaft ~1 s into the shot
	var a := Vector2(-1671.0, 156.6)
	var b: Vector2 = PATH[2]
	var gy: float = R.ground(a.x, a.y)
	await R.place(Vector3(a.x, gy + HEIGHT, a.y), atan2(b.x - a.x, b.y - a.y))
	await R.mount(15.0)


## the point `ahead` m further along PATH than the point nearest to p
static func _aim(p: Vector3, ahead: float) -> Vector2:
	var q := Vector2(p.x, p.z)
	var best := 1e20
	var best_s := 0.0
	var acc := 0.0
	for i in PATH.size() - 1:
		var a: Vector2 = PATH[i]
		var b: Vector2 = PATH[i + 1]
		var ab := b - a
		var L := ab.length()
		var u := clampf((q - a).dot(ab) / (L * L), 0.0, 1.0)
		var d := q.distance_to(a + ab * u)
		if d < best:
			best = d
			best_s = acc + u * L
		acc += L
	var want := best_s + ahead
	acc = 0.0
	for i in PATH.size() - 1:
		var a: Vector2 = PATH[i]
		var b: Vector2 = PATH[i + 1]
		var L := a.distance_to(b)
		if acc + L >= want:
			return a.lerp(b, (want - acc) / L)
		acc += L
	return PATH[PATH.size() - 1]


func drive(R, _t: float) -> void:
	R.move(0.0, 1.0)
	var p: Vector3 = R.P.pos
	var aim := _aim(p, AHEAD)
	R.steer(atan2(aim.x - p.x, aim.y - p.z), R.broom_pitch(HEIGHT, 0.6))


func frame(R, t: float) -> void:
	if int(round(t * 60.0)) % 30 == 0:
		R.note("pos %s speed %.1f" % [str(R.P.pos), R.P.broom.speed])


func camera(R, t: float):
	var u := along(t, -1.5, seconds + handles, "smooth")
	return R.chase({"back": lerpf(3.8, 3.3, u), "up": lerpf(1.0, 0.8, u), "side": 0.0,
		"ahead": 14.0, "look_up": 1.4, "fov": 66.0, "lag": 0.3})
