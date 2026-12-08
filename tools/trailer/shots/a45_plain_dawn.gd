extends "res://tools/trailer/shot.gd"
## a45 · bar 45 (1:28, 「旅途继续」), the plain at a forced rose dawn: she breaks out over the open plain east of the
## deep wood on a boost, straight toward the low sun; the hills throw long shadows back toward the lens and the haze
## glows. The camera chases from behind, rising a little as the plain opens.

const START := Vector3(-1250.0, 0.0, 110.0)
const HEADING := 1.17           # rad (0 = +z): toward the sun at dawn (ESE)
const HEIGHT := 22.0            # m over the ground (clear of the plain's pines)


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 1.5
	dialogue = false
	args = {"quality": "ultra", "hour": "6.4", "god": "1", "outfit": "elaina", "broom": "1"}


func setup(R) -> void:
	R.weather({"cover": 0.45, "rain": 0.0})
	var gy: float = R.ground(START.x, START.z)
	await R.place(Vector3(START.x, gy + HEIGHT, START.z), HEADING)
	await R.mount(22.0)


func drive(R, _t: float) -> void:
	R.P.mana = R.P.max_mana
	R.hold("sprint")
	R.move(0.0, 1.0)
	R.steer(HEADING, R.broom_pitch(HEIGHT, 1.0))


func camera(R, t: float):
	var u := along(t, -2.0, seconds + handles, "smoother")
	return R.chase({"back": lerpf(6.5, 7.5, u), "up": lerpf(2.0, 3.4, u), "side": lerpf(1.2, 0.6, u),
		"ahead": 40.0, "look_up": lerpf(2.0, -3.0, u), "fov": 62.0, "lag": 0.35})
