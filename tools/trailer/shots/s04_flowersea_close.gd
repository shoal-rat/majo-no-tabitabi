extends "res://tools/trailer/shot.gd"
## s04 · close on the flower sea (chapter three, quest `flowers` at step `girl`: the sea bright). A slow push-in 1 m over
## the ground into a patch where the red, blue and yellow bands meet, with pale heads between: the flowers at eye height,
## the sea and the wood's edge behind. She stands out of shot behind the camera. The look test for the flower heads up close.

const PATCH := Vector3(-1351.5, 0.0, 241.5)   # a seam of the three bands, 36 m south-west of the girl
const FROM := Vector3(0.3, 0.0, -0.954)      # the camera comes in with the low sun on its right, ahead (petals lit from the side and behind)
const EYE := 1.0                             # m over the ground


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "16.5", "god": "1"}


func setup(Rg) -> void:
	await Rg.story("flowers", "girl")
	Rg.weather({"cover": 0.3, "rain": 0.0})
	var p := PATCH + FROM * 9.0
	await Rg.place(Vector3(p.x, Rg.ground(p.x, p.z), p.z), atan2(-FROM.x, -FROM.z))


func camera(Rg, t: float):
	var u := along(t, -1.0, seconds + 1.0, "linear")
	var d := lerpf(4.2, 1.5, u)
	var p := PATCH + FROM * d
	var look := PATCH - FROM * 1.5
	return view(Vector3(p.x, Rg.ground(p.x, p.z) + EYE, p.z), Vector3(look.x, Rg.ground(look.x, look.z) + 0.45, look.z), 50.0)
