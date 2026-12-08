extends "res://tools/trailer/shot.gd"
## s04 · Fran's glade in autumn (chapter one, quest `apprentice` at step `c_e1_autumn`: the leaf lesson by the stone
## ring). The camera cranes down from high over the glade's south-east side and settles low behind her as she walks
## north-west toward the ring, with the pine, the birch and the broadleaf wood beyond it and the cottage on the left.

const FROM := Vector3(2102.0, 0.0, -53.0)
const TO := Vector3(2097.0, 0.0, -45.5)       # short of the ring (c_e1_ring 2092, -40) and Fran (2095.5, -42)
const PACE := 0.36                            # stick: a slow walk
const KEYS := [Vector2(2122.0, -74.0), Vector2(2113.0, -64.0), Vector2(2106.5, -56.5)]   # camera path (x, z)
const LIFT := [22.0, 9.0, 3.0]                # m over the ground at each key


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.5
	args = {"quality": "ultra", "hour": "15.5", "god": "1"}


func setup(R) -> void:
	await R.story("apprentice", "c_e1_autumn")
	R.weather({"cover": 0.4, "rain": 0.0})
	await R.place(FROM, atan2(TO.x - FROM.x, TO.z - FROM.z))


func drive(R, _t: float) -> void:
	var p: Vector3 = R.P.pos
	var d := Vector2(TO.x - p.x, TO.z - p.z)
	R.steer(atan2(d.x, d.y))
	R.move(0.0, PACE * smoothstep(0.4, 2.5, d.length()))


func camera(R, t: float):
	var u := along(t, -2.0, seconds + handles, "smoother")
	var pts := []
	for i in KEYS.size():
		var k: Vector2 = KEYS[i]
		pts.append(Vector3(k.x, R.ground(k.x, k.y) + LIFT[i], k.y))
	var gy: float = R.ground(2090.0, -38.0)
	var look := Vector3(lerpf(2092.0, 2086.0, u), gy + lerpf(-1.0, 3.0, u), lerpf(-42.0, -34.0, u))
	return view(spline(pts, u), look, lerpf(55.0, 48.0, u))
