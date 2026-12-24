extends RefCounted
## teller — the three chapters by their routes (tests/story/route_ep*.gd) with the careless acts in the middle of every step
## (tests/test_careless.gd `--story=<quest>[:<from>[:<to>]]`). A step that cannot be finished is a fault and is skipped.

const Acts := preload("res://tests/careless/acts.gd")
const ROUTES := {"apprentice": "res://tests/story/route_ep1.gd", "mages": "res://tests/story/route_ep2.gd", "flowers": "res://tests/story/route_ep3.gd"}


class Hands extends Acts.Hands:
	var last := ""              # the step this part ends before
	var skipped: Array = []

	func quest() -> String:
		var q := super()
		return "" if last != "" and q != "" and (step() == last or Q.passed(q, last)) else q

	## A step nobody could finish: noted, and the next one is begun.
	func stuck(id: String) -> bool:
		if step() == id:
			skipped.append("%s cannot be finished: %s mode %s, she at %s %s, seen: %s" % [id, S.debug(), g.mode, P.pos.snapped(Vector3.ONE * 0.1), P.state, soft.slice(-3)])
			print("  CARELESS " + skipped[-1])
			var q: String = str(Q.tracked_id())
			S.dialogue.reset()
			Q.debug_skip_to(q, Q.step_index(q) + 1)
			g.mode = "play"
			P.set_control(true)
		return false


var R
var A
var g
var P
var todo: Array = []
var trace := false
var _key := ""
var _left: Array = []
var _next := 0.0
var _busy := false
var _t0 := 0.0


func _init(tt) -> void:
	R = Hands.new(tt)
	R.hook = _hook
	A = Acts.new(R)
	g = R.g
	P = R.P


func play(quest: String, from := "", to := "") -> void:
	R.last = to
	R.Q.debug_skip_to(quest, from if from != "" else str(R.Q.defs[quest].steps[0].id))
	await R.t.frames(20)
	await load(ROUTES[quest]).new().play(R)
	_key = ""


func _hook() -> void:
	if _busy or todo.is_empty() or g.mode != "play" or P.dead or R.S.busy or R.S.dialogue.active:
		return
	var st = R.S.current()
	if not (st is Dictionary) or R.quest() == "":
		return
	var key := "%s/%s" % [R.quest(), st.id]
	if key != _key:
		if trace and _key != "":
			print("    %s %.0f s" % [_key, R.game_time() - _t0])
		_key = key
		_t0 = R.game_time()
		_left = todo.duplicate()
		_next = R.game_time() + (0.1 if str(st.get("action", "")) != "" or str(st.get("kind", "")) in ["talk", "object", "choose", "cast_at"] else 1.5)
	if _left.is_empty() or R.game_time() < _next:
		return
	var at = R.S.target(st)
	if at is Vector3 and Vector2(at.x - P.pos.x, at.z - P.pos.z).length() > 30.0 and R.game_time() < _next + 5.0:
		return
	_busy = true
	if await A.act(_left[0], key, "", at if at is Vector3 and at.distance_to(P.pos) < 14.0 else Vector3.INF) or R.game_time() > _next + 20.0:
		_left.pop_front()
	_busy = false
	_next = maxf(_next, R.game_time() + 0.6)
