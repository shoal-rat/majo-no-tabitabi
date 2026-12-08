extends "res://tools/trailer/shot.gd"
## s02 · Fran's cottage yard in winter (chapter one, quest `apprentice` at step `c_e1_eave`: snow on the porch, the
## teacup and the ember, Fran on her bench, the woodpile lean-to on the east wall with three runs of snow and an icicle
## under each). She walks across the clearing in front of the porch at an easy pace; the camera cranes down from over
## the clearing's north side and pushes in on the porch and the lean-to.

const FROM := Vector3(2072.0, 0.0, -7.0)
const TO := Vector3(2064.0, 0.0, -19.5)      # short of the porch (c_e1_porch 2060, -24.5)
const PACE := 0.42                           # stick: 0.42 × 5.5 m/s, a walk
const KEYS := [Vector2(2073.0, -1.0), Vector2(2069.5, -7.5), Vector2(2067.5, -12.0)]   # camera path (x, z)
const LIFT := [7.0, 3.6, 2.1]                # m over the ground at each key


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.5
	args = {"quality": "ultra", "hour": "14.5", "god": "1"}


func setup(R) -> void:
	await R.story("apprentice", "c_e1_eave")
	R.weather({"cover": 0.62, "rain": 0.0})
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
	var gy: float = R.ground(2061.0, -26.0)
	var look := Vector3(lerpf(2060.5, 2062.0, u), gy + lerpf(0.8, 1.1, u), lerpf(-25.0, -27.0, u))
	return view(spline(pts, u), look, lerpf(50.0, 42.0, u))
