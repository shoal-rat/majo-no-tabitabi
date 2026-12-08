extends "res://tools/trailer/shot.gd"
## a01 · bar 1 (0:00, the cold open), Fran's cottage at a forced rose dawn: a low crane from in among the lawn's blades
## just off the porch (c_e1_porch), the low sun raking across them from the east, rising past the porch corner and
## lifting its look to the meadow, the trunks of the old forest and the rose clouds.

const PORCH := Vector3(2060.0, 0.0, -24.5)


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "6.3", "god": "1", "outfit": "elaina", "season": "off"}


func setup(R) -> void:
	R.weather({"cover": 0.45, "rain": 0.0})
	# she waits on the porch, out of this frame (bar 2 lifts off from here)
	await R.place(Vector3(PORCH.x - 1.0, 0.0, PORCH.z), 0.0)


func camera(R, t: float):
	var u := along(t, -0.5, seconds + handles, "inOut")
	var gy: float = R.ground(2064.0, -19.0)
	var pos := spline([Vector3(2063.6, gy + 0.22, -20.6), Vector3(2064.2, gy + 1.4, -20.0),
		Vector3(2064.9, gy + 4.2, -19.2), Vector3(2065.4, gy + 7.0, -18.6)], u)
	var look := Vector3(2078.0, gy + lerpf(-0.6, 4.5, u), lerpf(-10.0, -5.0, u))
	return view(pos, look, lerpf(42.0, 54.0, u))
