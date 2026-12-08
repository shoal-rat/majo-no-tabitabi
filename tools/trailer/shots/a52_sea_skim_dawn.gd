extends "res://tools/trailer/shot.gd"
## a52 · bar 52 (1:42), "the lake" at a forced rose dawn, shot on the eastern sea instead: the flooded trial lake draws
## a forest over its sky at water level (game issue), so she skims the open sea off the east cliffs. Flat out, a metre
## over the swell, heading south-south-east with the low sun ahead-left; the broom's wake throws a V of spray. The
## camera chases low behind her on the sea side, looking down the glitter path, the lit cliffs far right.

const START := Vector3(2430.0, 0.0, -300.0)
const HEADING := 0.6            # rad (0 = +z): SSE along the coast; the sun stands ~33° to her left
const HEIGHT := 0.95            # m over the water


func _init() -> void:
	seconds = 4.5
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "6.2", "god": "1", "outfit": "elaina", "broom": "1", "season": "off"}


func setup(R) -> void:
	R.weather({"cover": 0.45, "rain": 0.0})
	await R.place(Vector3(START.x, 3.0, START.z), HEADING)
	await R.mount(24.0)
	R.note("water here %s" % str(R.P.world_is_water(2480.0, -230.0)))


func drive(R, _t: float) -> void:
	R.P.mana = R.P.max_mana
	R.hold("sprint")
	R.move(0.0, 1.0)
	R.steer(HEADING, R.broom_pitch(HEIGHT, 0.5))


func frame(R, t: float) -> void:
	if int(round(t * 60.0)) % 30 == 0:
		R.note("pos %s speed %.1f skim %.2f" % [str(R.P.pos), R.P.broom.speed, R.P.broom.skim])


func camera(R, t: float):
	var u := along(t, -1.0, seconds + handles, "smooth")
	return R.chase({"back": lerpf(5.0, 4.2, u), "up": lerpf(0.55, 0.85, u), "side": lerpf(-1.8, -2.4, u),
		"ahead": 30.0, "look_up": lerpf(0.4, 1.2, u), "fov": 60.0, "lag": 0.25})
