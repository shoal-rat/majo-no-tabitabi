extends "res://tools/trailer/shot.gd"
## d42 · bar 42, the downpour arrives (chapter three, quest `flowers`: she leaves the grey sea at step `c_e3_try` and the
## step turns to the trial's `rain`, whose story cue is the downpour over the plain; data/story/cues.json). The step
## changes as in play (the stage's finish("e3_try"), without her parting line) a moment before the recorded frames, so
## the lead sky turns to the downpour during the take at the sky's own pace: the deck darkens, rain streaks thicken round
## the camera, the ground goes wet. She flies east over the plain toward the road and climbs into it. Wide, from the
## plain: the camera low beside her line, panning as she passes and rises.

const GIRL := Vector3(-1322.0, 0.0, 262.0)
const WALKER := Vector3(-1015.0, 0.0, 120.0)
const SPEED := 15.0
const T_STEP := -0.6         # s: the step turns to `rain`
const T_CLIMB := 1.2         # s: she pulls up
const HEIGHT := 12.0         # m over the plain, above the pine tops

var X
var HEAD := 0.0              # her heading (rad), from the field toward the walker
var F := Vector3.ZERO        # along her line
var Rt := Vector3.ZERO       # her right
var P0 := Vector3.ZERO       # her place at t = 0 (on her line)
var _stepped := false


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "8.5", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "c_e3_try")
	X = R.story_sys.flowers.ext
	X.field._leaving = true      # her parting line (still: the broom stops) is left to the edit's silence
	for k in ["greyWind", "greyWater", "greyFire", "greyRewind", "greyThread"]:
		X.once(k)
	var d := WALKER - GIRL
	HEAD = atan2(d.x, d.z)
	F = Vector3(sin(HEAD), 0, cos(HEAD))
	Rt = Vector3(-F.z, 0, F.x)
	P0 = GIRL + F * 125.0
	var p0: Vector3 = P0 - F * SPEED * (preroll + handles)
	await R.place(Vector3(p0.x, R.ground(p0.x, p0.z) + HEIGHT, p0.z), HEAD)
	await R.mount(SPEED)
	R.sky.set_time(R.sky.time)   # the lead sky at once (the jump is a cut)
	await R.frames(2)


func drive(R, t: float) -> void:
	if t >= T_STEP and not _stepped:
		_stepped = true
		X.finish("e3_try")
		R.note("step → %s" % R.story_sys.current_id())
	R.move(0.0, 1.0)
	var pitch: float = R.broom_pitch(HEIGHT) if t < T_CLIMB else lerpf(R.broom_pitch(HEIGHT), 0.42, along(t, T_CLIMB, T_CLIMB + 1.5, "smooth"))
	R.steer(HEAD, pitch)


func frame(R, t: float) -> void:
	if int(round(t * 60.0)) % 60 == 0:
		R.note("rain %.2f cover %.2f" % [float(R.weather_sys.state.rain), float(R.weather_sys.state.cover)])


func camera(R, t: float):
	var u := along(t, -1.5, seconds + handles, "smooth")
	var v: Dictionary = R.chase({"back": lerpf(8.0, 12.0, u), "up": lerpf(1.6, 0.6, u), "side": lerpf(3.5, 5.0, u),
		"ahead": 24.0, "look_up": lerpf(0.0, 4.0, u), "fov": lerpf(60.0, 64.0, u), "lag": 0.45})
	var pos: Vector3 = v.pos
	pos.y = maxf(pos.y, R.ground(pos.x, pos.z) + 11.0)
	v.pos = pos
	return v
