extends "res://tools/trailer/shot.gd"
## a03 · bar 3 (0:04), over the old forest toward Fran's trial ground (franTrial) at dawn: she cruises over the crowns,
## the low sun on her right throws every tree's shadow hundreds of metres west across the glades (the ultra cascades
## reach 360 m). A high chase from behind and above while she banks slowly right, toward the sun.

const START := Vector3(2030.0, 0.0, -5.0)
const H0 := 2.55                # rad (0 = +z): north-east, toward franTrial
const H1 := 1.75                # rad: the bank brings her round toward the sun
const HEIGHT := 34.0            # m over the ground


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 1.5
	dialogue = false
	args = {"quality": "ultra", "hour": "6.3", "god": "1", "outfit": "elaina", "broom": "1", "season": "off"}


func setup(R) -> void:
	R.weather({"cover": 0.45, "rain": 0.0})
	var gy: float = R.ground(START.x, START.z)
	await R.place(Vector3(START.x, gy + HEIGHT, START.z), H0)
	await R.mount(15.0)


func drive(R, t: float) -> void:
	R.move(0.0, 1.0)
	R.steer(lerp_angle(H0, H1, along(t, 0.0, seconds, "smooth")), R.broom_pitch(HEIGHT, 1.5))


func camera(R, t: float):
	var u := along(t, -2.0, seconds + handles, "smooth")
	return R.chase({"back": lerpf(11.0, 9.0, u), "up": lerpf(7.5, 5.5, u), "side": lerpf(-2.0, -3.5, u),
		"ahead": 30.0, "look_up": lerpf(-14.0, -10.0, u), "fov": 60.0, "lag": 0.5, "roll": lerpf(0.0, 0.05, u)})
