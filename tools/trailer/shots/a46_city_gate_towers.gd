extends "res://tools/trailer/shot.gd"
## a46 · bar 46 (1:30), the City of Magic at golden hour: she flies north into the city between the two gate towers
## (122 m tops, 44 m apart), over the gate and on over the roofs toward the bell keep. The low sun (WSW) throws the
## towers' shadows east across the roofs to the far wall. The camera chases behind and above, sliding from her left to
## her right as she threads the gap.

const START := Vector3(-2160.0, 112.0, -350.0)
const HEADING := PI             # north (-z)
const ALT := 112.0             # m: over the gate house, between the towers' upper storeys
const ALT2 := 84.0             # m: over the roofs once inside


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.5
	dialogue = false
	args = {"quality": "ultra", "hour": "17.6", "god": "1", "outfit": "elaina", "broom": "1"}


func setup(R) -> void:
	R.weather({"cover": 0.35, "rain": 0.0})
	await R.place(START, HEADING)
	await R.mount(24.0)


func drive(R, _t: float) -> void:
	R.P.mana = R.P.max_mana
	R.hold("sprint")
	R.move(0.0, 1.0)
	var p: Vector3 = R.P.pos
	# hold the gap's centre line and the height
	# past the towers (z -458) she dips toward the roofs
	var want := lerpf(ALT, ALT2, smoothstep(-470.0, -530.0, p.z))
	var aim := Vector3(-2160.0, want, p.z - 40.0)
	R.steer(atan2(aim.x - p.x, aim.z - p.z), -0.2 + clampf((want - p.y) * 0.04, -0.35, 0.25))


func camera(R, t: float):
	var u := along(t, -2.0, seconds + handles, "smoother")
	return R.chase({"back": lerpf(7.5, 5.5, u), "up": lerpf(2.6, 1.6, u), "side": lerpf(-3.0, 2.5, u),
		"ahead": 40.0, "look_up": lerpf(-3.0, -9.0, u), "fov": 64.0, "lag": 0.3})
