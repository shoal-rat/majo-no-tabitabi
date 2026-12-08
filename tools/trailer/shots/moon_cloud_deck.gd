extends "res://tools/trailer/shot.gd"
## moon_cloud_deck · a night flight over the cloud deck at 23 h: she rides the broom ~30 m over the crowns, heading
## for the Moon (SSW, ~30° up at this hour). The camera rides low behind her right shoulder and looks up past her, so
## the frame holds her, the moonlit crowns below and the Moon with its halo above. The look check for the night sky
## (docs/systems/sky.md "The Moon").

const START := Vector3(-1650.0, 0.0, -150.0)
const HEADING := -0.32          # rad (0 = +z): toward the Moon at 23 h
const SPEED := 14.0
const ALT := 208.0              # m: the deck's crowns sit at ~176 m with this cover


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.5
	args = {"quality": "ultra", "hour": "23", "god": "1", "outfit": "elaina", "broom": "1"}


func setup(R) -> void:
	R.weather({"cover": 0.55, "rain": 0.0})
	var gy: float = R.ground(START.x, START.z)
	R.note("ground %.1f m under the start" % gy)
	await R.place(Vector3(START.x, maxf(ALT, gy + 120.0), START.z), HEADING)
	await R.mount(SPEED)


func drive(R, _t: float) -> void:
	R.move(0.0, 1.0)
	R.steer(HEADING, -0.2)


func camera(R, t: float):
	var u := along(t, -0.5, seconds + handles, "smooth")
	return R.chase({"back": lerpf(6.0, 5.0, u), "up": lerpf(0.2, 0.7, u), "side": lerpf(2.2, 1.6, u),
		"ahead": 30.0, "look_up": lerpf(8.5, 9.5, u), "fov": 60.0, "lag": 0.4})
