extends "res://tools/trailer/shot.gd"
## d37 · bar 37, the grey sea (chapter three, quest `flowers` at step `c_e3_crunch`, morning under the lead sky; the sea
## grey: dull, drooping, every head turned toward the siblings in its middle). Bar 19's move: she comes out of the wood's
## mouth on the broom over the sea, and the camera cranes up and back over it, so the whole grey field opens out ahead
## of her with the girl and her brother small in its middle.

const GIRL := Vector3(-1322.0, 0.0, 262.0)
const MOUTH := Vector3(-1386.0, 0.0, 251.5)
const SPEED := 8.0
const HEIGHT := 2.2

var HEAD := 0.0
var F := Vector3.ZERO
var Rt := Vector3.ZERO


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "7.9", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "c_e3_crunch")
	var X = R.story_sys.flowers.ext
	X.once("crunch")
	var d := GIRL - MOUTH
	HEAD = atan2(d.x, d.z)
	F = Vector3(sin(HEAD), 0, cos(HEAD))
	Rt = Vector3(F.z, 0, -F.x)
	var p0: Vector3 = MOUTH - F * SPEED * (preroll + handles) + F * 2.0
	await R.place(Vector3(p0.x, R.ground(p0.x, p0.z) + HEIGHT, p0.z), HEAD)
	await R.mount(SPEED)
	R.sky.set_time(R.sky.time)
	await R.frames(2)


func drive(R, _t: float) -> void:
	R.move(0.0, 1.0)
	var p: Vector3 = R.P.pos
	var aim := GIRL + Rt * 9.0
	R.steer(atan2(aim.x - p.x, aim.z - p.z), R.broom_pitch(HEIGHT))


func camera(R, t: float):
	# a crane riding with her: low behind her at the mouth → up and back from her (16 m back, 13 m up), looking down
	# ahead of her, so she stays in frame while the grey field opens out below with the siblings ahead
	var u := along(t, -0.5, seconds, "smoother")
	var her: Vector3 = R.P.visual_pos
	var pos: Vector3 = her - F * lerpf(4.5, 16.0, u) + Rt * lerpf(1.0, 4.0, u) + Vector3(0, lerpf(1.0, 13.0, u), 0)
	pos.y = maxf(pos.y, R.ground(pos.x, pos.z) + 1.5)
	var ahead: Vector3 = her + F * lerpf(6.0, 22.0, u)
	var look := Vector3(ahead.x, lerpf(her.y + 0.6, R.ground(ahead.x, ahead.z) + 1.0, u), ahead.z)
	return view(pos, look, lerpf(55.0, 60.0, u))
