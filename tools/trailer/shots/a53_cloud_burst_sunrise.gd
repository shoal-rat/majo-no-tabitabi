extends "res://tools/trailer/shot.gd"
## a53 · bar 53 (1:44, the biggest hit), open sky at sunrise: from under a broken deck she climbs flat out (boost, full
## climb) up through the cloud and bursts out over the crowns into the low rose sun. The camera rises behind and below
## her, looking up past her into the sun.

const START := Vector3(-1000.0, 50.0, 120.0)
const HEADING := 1.17           # rad (0 = +z): toward the sun at dawn (ESE)


func _init() -> void:
	seconds = 6.0
	handles = 0.5
	preroll = 1.5
	dialogue = false
	args = {"quality": "ultra", "hour": "6.4", "god": "1", "outfit": "elaina", "broom": "1"}


func setup(R) -> void:
	R.weather({"cover": 0.6, "rain": 0.0})
	await R.place(START, HEADING)
	await R.mount(24.0)


func drive(R, _t: float) -> void:
	R.P.mana = R.P.max_mana
	R.hold("sprint")
	R.hold("jump")
	R.move(0.0, 1.0)
	R.steer(HEADING, 0.6)


func frame(R, t: float) -> void:
	if int(round(t * 60.0)) % 30 == 0:
		R.note("y %.1f" % R.P.pos.y)


func camera(R, t: float):
	var u := along(t, -2.0, seconds + handles, "smoother")
	# a short lag: at ~19 m/s climb a longer one leaves the camera metres under her and she climbs out of the frame
	return R.chase({"back": lerpf(5.5, 6.5, u), "up": lerpf(-0.3, 0.3, u), "side": lerpf(1.4, 1.0, u),
		"ahead": 30.0, "look_up": lerpf(7.0, 5.0, u), "fov": 64.0, "lag": 0.08})
