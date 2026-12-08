extends "res://tools/trailer/shot.gd"
## d40b · bar 40 beat 3, she leaves the siblings (chapter three, quest `flowers` at step `c_e3_try`, morning under the
## lead sky). On foot beside the girl and her brother she turns away (her steps crunch, grey flakes break off the heads),
## mounts the broom and lifts away over the grey sea. The camera cranes up from her shoulder height, the siblings below
## and the field opening round them as she climbs out of the frame's top.

const T_TURN := -0.4         # s: she turns away and walks
const T_MOUNT := 0.6         # s: on the broom
const SPEED := 6.0

var X
var G0 := Vector3.ZERO
var HER := Vector3.ZERO
var OUT := Vector3.ZERO      # away from the siblings
var SD := Vector3.ZERO
var _mounted := false


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "7.9", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "c_e3_try")
	X = R.story_sys.flowers.ext
	X.field._leaving = true      # her parting line (the broom stops for it) is left to the edit's silence
	for k in ["greyRewind", "greyWind", "greyWater", "greyFire", "greyThread"]:
		X.once(k)
	G0 = X.anchor("flowerGirl")
	G0.y = X.height(G0.x, G0.z)
	var f: float = X.face("flowerGirl")
	var fd := Vector3(sin(f), 0, cos(f))
	OUT = fd.rotated(Vector3.UP, 0.5)
	SD = Vector3(-OUT.z, 0, OUT.x)
	HER = G0 + OUT * 2.6
	await R.place(Vector3(HER.x, 0.0, HER.z), atan2(-OUT.x, -OUT.z))   # facing the siblings
	HER = R.P.pos
	R.sky.set_time(R.sky.time)
	await R.frames(2)


func drive(R, t: float) -> void:
	if t < T_TURN:
		R.move(0.0, 0.0)
		R.steer(atan2(-OUT.x, -OUT.z))
		return
	if not _mounted:
		R.steer(atan2(OUT.x, OUT.z))
		R.move(0.0, 0.32 if t > T_TURN + 0.25 else 0.0)
		if t >= T_MOUNT:
			_mounted = true
			R.P.mount_broom()
			if R.P.broom:
				R.P.broom.speed = SPEED
				R.P.broom.heading = atan2(OUT.x, OUT.z)
				R.P.broom.course = R.P.broom.heading
			R.note("mount")
		return
	R.move(0.0, 1.0)
	R.steer(atan2(OUT.x, OUT.z), lerpf(0.1, 0.55, along(t, T_MOUNT, T_MOUNT + 0.9, "smooth")))


func camera(R, t: float):
	var u := along(t, -1.5, seconds + handles, "smoother")
	var base: Vector3 = HER - OUT * 1.0 + SD * 3.2
	var pos: Vector3 = base + Vector3(0, lerpf(1.5, 13.0, u), 0) - OUT * lerpf(0.0, 3.0, u)
	var her: Vector3 = R.P.visual_pos + Vector3(0, 0.9, 0)
	var mid: Vector3 = (G0 + Vector3(0, 0.8, 0)).lerp(her, 0.6)
	return view(pos, mid, lerpf(50.0, 58.0, u))
