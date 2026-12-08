extends "res://tools/trailer/shot.gd"
## s01 · broom flight low over the flower sea (chapter three, quest `flowers` at step `girl`: the sea bright, the girl
## sitting in its middle, petals stirred up in the broom's wake). At cruise (15 m/s) the sea is crossed in ~5 s, so she
## circles the girl instead: a banked left turn 30 m round her, 1.6 m over the ground, steered like a player (pure
## pursuit of a point 0.55 rad ahead on the circle). The camera rides over the flower heads behind her, outside the turn.

const GIRL := Vector3(-1322.0, 0.0, 262.0)   # anchor flowerGirl
const R := 30.0              # m, the circle round her
const A0 := -2.25            # rad, her place on the circle at the first preroll frame (0 = +z of the girl)
const SPEED := 15.0          # the broom's cruise
const HEIGHT := 1.6          # m over the ground


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "16.5", "god": "1"}


func setup(Rg) -> void:
	await Rg.story("flowers", "girl")
	Rg.weather({"cover": 0.3, "rain": 0.0})
	var p := ring(GIRL, R, A0)
	var gy: float = Rg.P.ground_y_at(p.x, p.z, 400.0)
	await Rg.place(Vector3(p.x, gy + HEIGHT, p.z), A0 + PI / 2.0)
	await Rg.mount(SPEED)


func drive(Rg, _t: float) -> void:
	var p: Vector3 = Rg.P.pos
	var a := atan2(p.x - GIRL.x, p.z - GIRL.z)
	var aim := ring(GIRL, R, a + 0.55)
	Rg.move(0.0, 1.0)
	Rg.steer(atan2(aim.x - p.x, aim.z - p.z), Rg.broom_pitch(HEIGHT))


func camera(Rg, t: float):
	var u := along(t, -1.5, seconds + handles, "smooth")
	return Rg.chase({"back": lerpf(4.6, 3.8, u), "up": lerpf(1.4, 1.05, u), "side": lerpf(1.6, 2.8, u),
		"ahead": 10.0, "look_up": 0.25, "fov": 55.0, "lag": 0.35})
