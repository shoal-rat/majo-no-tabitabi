extends "res://tools/trailer/shot.gd"
## c27 · bar 27 · the north gate (quest `flowers`, step `c_e3_queue`, afternoon): the camera drops out of the sky over the
## slope north of the wall, down to the queue at the gate, where she waits at its end with the bouquet; as she joins the
## line it moves up (the step's own walk). The brazier by the gate burns the day's flowers, its flames whipped by a
## strong wind. Substitute: the game lights that brazier only at dusk (ep3-06); here the town's own brazier fire
## (ep3_town._brazier) is lit for the afternoon, and the wind is pinned strong (weather.force).

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
var b := Vector3.ZERO
var q := Vector3.ZERO


func _init() -> void:
	seconds = 2.5
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "god": "1"}


func setup(R) -> void:
	await lib.jump(R, "c_e3_queue")
	R.weather({"wind": 1.0, "rain": 0.0})
	var X = lib.X()
	var a: Vector3 = R.story_sys.anchor("c_e3_brazier")
	b = Vector3(a.x, R.ground(a.x, a.z) + 1.05, a.z)
	X.town._brazier(true)
	q = R.story_sys.anchor("c_e3_queueEnd")
	# she waits a step short of the line's end; in the take she steps up to it and the queue moves on
	await R.place(Vector3(q.x + 0.4, 0.0, q.z - 3.6), 0.0)
	R.settle(b)
	R.note("queue end %s, she %s, brazier %s, q_state %s, hour %.2f" % [q, R.P.pos, b, X.town.q_state, R.sky.hour()])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	# she walks up to the end of the line (the step's `line` → `advance`: the two ahead of her move up)
	if t > -0.2 and t < 1.2 and R.P.pos.distance_to(q) > 0.6:
		R.steer(atan2(q.x - R.P.pos.x, q.z - R.P.pos.z))
		R.move(0.0, 0.55)
	else:
		R.move(0.0, 0.0)


var _st := ""

func frame(R, t: float) -> void:
	var s: String = str(lib.X().town.q_state)
	if s != _st:
		_st = s
		R.note("queue state %s at t=%.3f (frame %d)" % [s, t, roundi((t + handles) * 60.0)])


func camera(_R, t: float):
	var u := along(t, -0.5, seconds + handles, "out")
	var p := spline([Vector3(-1228.0, 102.0, 352.0), Vector3(-1232.0, 78.0, 368.0), Vector3(-1236.5, 58.0, 386.0), Vector3(-1238.6, 52.4, 396.2)], u)
	var look := Vector3(-1249.0, 56.0, 418.0).lerp(Vector3(-1247.0, 51.3, 408.0), along(t, -0.5, seconds + handles, "smoother"))
	return view(p, look, lerpf(55.0, 50.0, u))
