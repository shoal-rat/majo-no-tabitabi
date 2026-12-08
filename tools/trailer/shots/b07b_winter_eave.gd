extends "res://tools/trailer/shot.gd"
## b07b · bar 7 beat 3 · winter at the cottage (quest `apprentice`, step `c_e1_eave`, by the porch c_e1_porch): snow
## falls on the lean-to over the woodpile, three runs of snow on its roof and an icicle under each. From the deep end
## she sends a gust along the eave: the snow slides off the runs and the icicles stay. The camera pushes in through the
## falling snow on the eave and the cottage wall.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const CAST_T := 0.5
var Y
var KP
var deep := Vector3.ZERO
var mid := Vector3.ZERO
var her := Vector3.ZERO


func _init() -> void:
	seconds = 3.0
	handles = 0.5
	dialogue = false
	preroll = 1.5
	args = {"quality": "ultra", "hour": "14.5", "god": "1"}


func setup(R) -> void:
	await R.story("apprentice", "c_e1_eave")
	R.weather({"cover": 0.86, "rain": 0.5, "wind": 0.15})
	var B = preload("res://systems/story/client/ep1_stage.gd").of(R.story_sys)
	Y = B.year
	await lib.start(R, func(): return not lib.talking(R) and str(B.task) == "wind")
	KP = B.kit_props()
	deep = KP.center(Y.EAVE[2])
	mid = KP.center(Y.EAVE[1])
	her = deep + Vector3(4.3, 0.0, -2.7)
	await R.place(Vector3(her.x, 0.0, her.z), atan2(deep.x - her.x, deep.z - her.z))
	await R.frames(30)
	R.note("eave deep %s mid %s, she at %s, runs left %d" % [deep, mid, R.P.pos, Y._eave_left()])


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - CAST_T) < 0.5 / 60.0:
		lib.cast(R, "wind", deep)
	if absf(t - 2.0) < 0.5 / 60.0:
		R.note("runs left %d, drops %d" % [Y._eave_left(), int(Y._eave.drops)])


func camera(R, t: float):
	var u := along(t, -handles - preroll, seconds + handles, "smoother")
	# from out in the yard (east, a little south of her), through the falling snow toward the eave and the wall
	var a := Vector3(mid.x + 10.5, mid.y - 0.4, mid.z - 5.5)
	var b := Vector3(mid.x + 4.6, mid.y - 0.2, mid.z - 2.6)
	var look := Vector3(mid.x - 0.4, mid.y - 0.55, mid.z + lerpf(0.4, 0.0, u))
	return view(a.lerp(b, u), look, lerpf(44.0, 40.0, u))
