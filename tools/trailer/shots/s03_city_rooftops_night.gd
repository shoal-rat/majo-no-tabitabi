extends "res://tools/trailer/shot.gd"
## s03 · the City of Magic's rooftops at night under moonlit clouds. She stands on one of the highest roofs of the
## north quarter (a `roof` perch of data/life_city.json, 65.6 m) in the witch's robe and hat, looking over the city to
## the bell keep. The camera holds behind her shoulder, then cranes up past her and drifts out over the roofs while the
## view lifts from her to the keep and the night clouds over the towers.

const HER := Vector3(-2205.56, 65.64, -524.66)  # a roof perch west of the main street
const KEEP := Vector3(-2160.0, 70.0, -678.0)    # the bell keep's tower (poi bellkeep)
const YAW := 2.85                               # her facing, toward the keep


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.5
	args = {"quality": "ultra", "hour": "22.5", "god": "1", "outfit": "elaina"}


func setup(R) -> void:
	R.weather({"cover": 0.5, "rain": 0.0})
	await R.place(HER, YAW)


## A point in her frame: `ahead` m in front of her, `right` m to her right, `up` m over her feet.
static func _her(ahead: float, right: float, up: float) -> Vector3:
	return HER + Vector3(sin(YAW), 0, cos(YAW)) * ahead + Vector3(-cos(YAW), 0, sin(YAW)) * right + Vector3.UP * up


func camera(_R, t: float):
	var u := along(t, -0.5, seconds + handles, "smoother")
	var pos := spline([_her(-3.8, 1.3, 2.2), _her(-2.6, 2.4, 3.6), _her(5.0, 3.6, 8.0), _her(16.0, 4.0, 11.0)], u)
	var look := _her(18.0, -0.6, 0.6).lerp(KEEP, along(t, 0.5, seconds + handles, "smooth"))
	return view(pos, look, lerpf(45.0, 50.0, u))
