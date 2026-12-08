extends "res://tools/trailer/shot.gd"
## a48 · bar 48 (1:34), open sky at night: she skims the moonlit cloud tops on a boost, heading for the Moon (SSW, ~30°
## up at 23 h). The camera rides low behind her left shoulder, just over the crowns, so the deck streams past under the
## lens and the Moon with its halo sits over her.

const START := Vector3(-1500.0, 0.0, -250.0)
const HEADING := -0.32          # rad (0 = +z): toward the Moon at 23 h
const ALT := 173.0              # m: in the tops of the crowns (~171 m with this cover)


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 1.5
	dialogue = false
	args = {"quality": "ultra", "hour": "23", "god": "1", "outfit": "elaina", "broom": "1"}


func setup(R) -> void:
	R.weather({"cover": 0.55, "rain": 0.0})
	await R.place(Vector3(START.x, ALT, START.z), HEADING)
	await R.mount(24.0)


func drive(R, _t: float) -> void:
	R.P.mana = R.P.max_mana
	R.hold("sprint")
	R.move(0.0, 1.0)
	# hold the deck height: a gentle correction toward ALT
	var dy: float = ALT - R.P.pos.y
	# a slow banking curve to the right toward the Moon
	var h := HEADING - 0.22 + 0.3 * along(_t, -1.5, seconds, "smooth")
	R.steer(h, -0.2 + clampf(dy * 0.03, -0.25, 0.25))


func camera(R, t: float):
	var u := along(t, -0.5, seconds + handles, "smooth")
	return R.chase({"back": lerpf(5.2, 4.2, u), "up": lerpf(1.5, 1.1, u), "side": lerpf(-2.0, -1.4, u),
		"ahead": 30.0, "look_up": lerpf(3.5, 4.5, u), "fov": 64.0, "lag": 0.35, "roll": lerpf(0.0, -0.06, u)})
