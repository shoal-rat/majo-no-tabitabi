extends "res://tools/trailer/shot.gd"
## a02 · bar 2 (0:02), Fran's glade by the old forest at dawn: she stands on the lawn in front of the porch, calls the
## broom on the first beat (its column of light), and lifts off along the forest road over the open lawn, rising to
## treetop-under height. The camera tracks alongside on her west side, looking east into the low light, rising with her.

const FROM := Vector3(2061.0, 0.0, -20.0)
const ROAD := [Vector2(2061.0, -20.0), Vector2(2071.0, 4.0), Vector2(2100.0, 21.0), Vector2(2146.0, 18.0)]
const MOUNT_T := 0.0            # s: she calls the broom here
const LIFT := 5.5               # m over the ground she climbs to


func _init() -> void:
	seconds = 2.8
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "6.3", "god": "1", "outfit": "elaina", "broom": "1", "season": "off"}


var _mounted := false


func setup(R) -> void:
	R.weather({"cover": 0.45, "rain": 0.0})
	await R.place(FROM, atan2(ROAD[1].x - FROM.x, ROAD[1].y - FROM.z))


## pure pursuit along ROAD: the point `ahead` m past the nearest one
static func _aim(p: Vector3, ahead: float) -> Vector2:
	var q := Vector2(p.x, p.z)
	var best := 1e20
	var best_s := 0.0
	var acc := 0.0
	for i in ROAD.size() - 1:
		var a: Vector2 = ROAD[i]
		var ab: Vector2 = ROAD[i + 1] - a
		var L := ab.length()
		var u := clampf((q - a).dot(ab) / (L * L), 0.0, 1.0)
		if q.distance_to(a + ab * u) < best:
			best = q.distance_to(a + ab * u)
			best_s = acc + u * L
		acc += L
	var want := best_s + ahead
	acc = 0.0
	for i in ROAD.size() - 1:
		var a: Vector2 = ROAD[i]
		var b: Vector2 = ROAD[i + 1]
		var L := a.distance_to(b)
		if acc + L >= want:
			return a.lerp(b, (want - acc) / L)
		acc += L
	return ROAD[ROAD.size() - 1]


func drive(R, t: float) -> void:
	var p: Vector3 = R.P.pos
	var aim := _aim(p, 10.0)
	var hd := atan2(aim.x - p.x, aim.y - p.z)
	if t >= MOUNT_T and not _mounted:
		_mounted = true
		R.P.mount_broom()
		R.note("mount")
	if not _mounted or t < MOUNT_T + 0.45:
		R.steer(hd, -0.2)
		return
	R.move(0.0, 1.0)
	var gy: float = R.ground(p.x, p.z)
	R.hold("jump", p.y < gy + LIFT)
	R.steer(hd, -0.2)


func frame(R, t: float) -> void:
	if int(round(t * 60.0)) % 30 == 0:
		R.note("pos %s" % str(R.P.pos))


func camera(R, t: float):
	var u := along(t, -1.5, seconds + handles, "smooth")
	# the look stays on her (2 m ahead) and the height follows fast (lag 0.1: at 0.4 her climb outran the frame),
	# so she holds the frame as the camera rides beside her
	return R.chase({"back": lerpf(1.0, 2.0, u), "up": lerpf(0.9, 2.0, u), "side": lerpf(5.0, 4.5, u),
		"ahead": 2.0, "look_up": lerpf(0.8, 0.6, u), "fov": 50.0, "lag": 0.1})
