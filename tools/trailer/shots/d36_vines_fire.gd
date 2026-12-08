extends "res://tools/trailer/shot.gd"
## d36 · bar 36, the vines (chapter three, quest `flowers` at step `c_e3_vines`, morning, lead sky): the first wall of living
## vines strung trunk to trunk across the grey lane. She comes up the lane low on the broom and casts fire at it (the
## fire element selected, the cast key tapped, the spell aimed at the wall): it scorches dark and sags, and the lane's
## grass catches round it (the game's ground fire). She flies through the scorched gap over the flames, and once she is
## past it the wall creeps shut behind her (systems/story/client/ep3_wood.gd _burn / _regrow). The camera faces her from
## further up the lane and backs away as she comes, so the wall closing behind her stays in the frame.

const T_CAST := -0.4         # s: the cast key (the fire lands ~0.2 s later)
const T_GO := 0.15           # s: she speeds up through the gap
const HEIGHT := 2.0          # m over the ground
const STOP := 7.0            # m past the wall she comes to a stop (wall 2 stands 21 m on)

var W: Dictionary            # the wall (ep3_wood.gd walls[0])
var ALONG := Vector3.ZERO    # the lane's direction at the wall (toward the flower sea)
var ACROSS := Vector3.ZERO   # to the lane's left
var YAW := 0.0
var sp
var _cast := false


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "7.9", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "c_e3_vines")
	var X = R.story_sys.flowers.ext
	for k in ["vines", "vineFire", "vineBack", "vineWind"]:
		X.once(k)          # her lines play in the edit's silence: no dialogue takes the controls
	W = X.wood.walls[0]
	YAW = (W.node as Node3D).rotation.y
	ALONG = Vector3(sin(YAW), 0, cos(YAW))
	ACROSS = Vector3(-ALONG.z, 0, ALONG.x)
	var p: Vector3 = W.pos - ALONG * 11.0 + ACROSS * 0.5
	await R.place(Vector3(p.x, R.ground(p.x, p.z) + HEIGHT, p.z), YAW)
	await R.mount(4.0)
	R.sky.set_time(R.sky.time)
	sp = G.sys("spells")
	if sp:
		sp.select("fire")
	await R.frames(2)


## How far along the lane past the wall a point is.
func _s(p: Vector3) -> float:
	return (p - W.pos).dot(ALONG)


func drive(R, t: float) -> void:
	var p: Vector3 = R.P.pos
	var s := _s(p)
	var goal: Vector3 = W.pos + ALONG * (s + 8.0) + ACROSS * 0.5
	if t >= T_CAST and not _cast:
		_cast = true
		R.tap("cast")
		R.note("cast at s %.1f" % s)
	var want := 4.0 if t < T_GO else (8.0 if s < STOP - 4.0 else 0.0)
	if R.P.broom:
		var b = R.P.broom
		b.speed = move_toward(float(b.speed), want, (6.0 if want > float(b.speed) else 7.0) / 60.0)
	R.move(0.0, 1.0 if s < STOP else 0.0)
	R.steer(atan2(goal.x - p.x, goal.z - p.z), R.broom_pitch(HEIGHT))


## Her aim stays on the wall (the game's aim follows the camera, and this camera faces her).
func frame(R, t: float) -> void:
	if sp and t < T_CAST + 0.6:
		var at: Vector3 = W.pos + ACROSS * 0.5 + Vector3(0, 1.4, 0)
		sp.aim.point = at
		sp.aim.dir = (at - sp.hand_pos()).normalized()
		sp.aim.target = null
		sp.aim.body = null
	if W.burnt and not W.has("_told"):
		W["_told"] = true
		R.note("wall scorched")
	if not W.burnt and W.has("_told") and not W.has("_back"):
		W["_back"] = true
		R.note("wall creeps back, she at s %.1f" % _s(R.P.pos))


func camera(R, t: float):
	var u := along(t, -1.0, 2.6, "smoother")
	var s := lerpf(5.0, 15.5, u)
	var pos: Vector3 = W.pos + ALONG * s - ACROSS * 0.9
	pos.y = R.ground(pos.x, pos.z) + lerpf(2.7, 2.3, u)
	var her: Vector3 = R.P.visual_pos + Vector3(0, 0.7, 0)
	var wall: Vector3 = W.pos + ACROSS * 0.5 + Vector3(0, 1.0, 0)
	var look: Vector3 = her.lerp(wall, 0.35)
	return view(pos, look, lerpf(55.0, 50.0, u))
