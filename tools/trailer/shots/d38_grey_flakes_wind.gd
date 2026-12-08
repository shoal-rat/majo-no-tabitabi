extends "res://tools/trailer/shot.gd"
## d38 · bar 38, ash on the wind (chapter three, quest `flowers` at step `c_e3_crunch`, morning under the lead sky). Bar
## 20's move on the grey sea: she skims low over the dull heads on the broom and casts her wind ahead of her (the wind
## element selected, the cast key tapped every 0.9 s); the brittle heads give up grey flakes that lift like ash and move
## nothing else (ep3_flowersea.gd wind(), grey). Low chase behind her, outside her line.

const GIRL := Vector3(-1322.0, 0.0, 262.0)
const SPEED := 12.0
const HEIGHT := 1.5
const OFF := 24.0            # m: her line passes this far south of the siblings
const CASTS := [-0.35, 0.55, 1.45, 2.35, 3.25]

var F := Vector3(1, 0, 0)    # east along her line
var Rt := Vector3(0, 0, -1)  # her right (south)
var LINE0 := Vector3.ZERO    # her line's point abeam of the siblings
var sp
var _next := 0


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "7.9", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "c_e3_crunch")
	var X = R.story_sys.flowers.ext
	for k in ["crunch", "greyWind", "greyWater", "greyFire"]:
		X.once(k)
	LINE0 = GIRL + Rt * OFF
	var p0: Vector3 = LINE0 - F * 40.0
	await R.place(Vector3(p0.x, R.ground(p0.x, p0.z) + HEIGHT, p0.z), atan2(F.x, F.z))
	await R.mount(SPEED)
	R.sky.set_time(R.sky.time)
	sp = G.sys("spells")
	if sp:
		R.note("wind known %s level %d" % [sp.knows("wind"), sp.level("wind")])
		sp.select("wind")
	await R.frames(2)


func drive(R, t: float) -> void:
	R.move(0.0, 1.0)
	var p: Vector3 = R.P.pos
	var s: float = (p - LINE0).dot(F)
	var aim: Vector3 = LINE0 + F * (s + 10.0)
	R.steer(atan2(aim.x - p.x, aim.z - p.z), R.broom_pitch(HEIGHT))
	if _next < CASTS.size() and t >= float(CASTS[_next]):
		_next += 1
		R.tap("cast")


## Her aim: the heads 7 m ahead of her (the game aims along the camera; this one rides beside her).
func frame(R, _t: float) -> void:
	if sp == null:
		return
	var p: Vector3 = R.P.pos
	var at: Vector3 = p + F * 7.0
	at.y = R.ground(at.x, at.z) + 0.3
	sp.aim.point = at
	sp.aim.dir = (at - sp.hand_pos()).normalized()
	sp.aim.target = null
	sp.aim.body = null


func camera(R, t: float):
	var u := along(t, -1.5, seconds + handles, "smooth")
	return R.chase({"back": lerpf(4.6, 3.6, u), "up": lerpf(0.9, 0.75, u), "side": lerpf(1.9, 2.6, u),
		"ahead": 9.0, "look_up": 0.1, "fov": 55.0, "lag": 0.3})
