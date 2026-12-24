extends RefCounted
## teller — the three chapters by their routes (tests/story/route_ep*.gd) with the careless acts in the middle of every step, and
## of every scene that waits for her hands (tests/test_careless.gd `--story=<quest>[:<from>[:<to>]]`). A step that cannot be
## finished is a fault and is skipped.

const Acts := preload("res://tests/careless/acts.gd")
const ROUNDS := 3
const TURNS := 7
const ROUTES := {"apprentice": "res://tests/story/route_ep1.gd", "mages": "res://tests/story/route_ep2.gd", "flowers": "res://tests/story/route_ep3.gd"}


class Hands extends Acts.Hands:
	var last := ""              # the step this part ends before
	var skipped: Array = []
	var tries := {}

	func quest() -> String:
		var q := super()
		return "" if last != "" and q != "" and (step() == last or Q.passed(q, last)) else q

	## Not finished: interrupted, she takes it up again. A step nobody could finish in so many turns is noted, and the next begun.
	func stuck(id: String) -> bool:
		if step() == id:
			tries[id] = int(tries.get(id, 0)) + 1
			if tries[id] < TURNS:
				return false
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
var _vars := ""
var _rounds := 0
var _next := 0.0
var _busy := false
var _at := ""               # the step she is at, and since when (trace)
var _t0 := 0.0
var _scene := ""            # the step whose scene waits for her, what she has not done in it yet, and when she does the next
var _left: Array = []
var _then := 0.0


func _init(tt) -> void:
	R = Hands.new(tt)
	R.hook = _hook
	A = Acts.new(R)
	g = R.g
	P = R.P


func play(quest: String, from := "", to := "") -> void:
	R.last = to
	R.Q.debug_skip_to(quest, from if from != "" else str(R.Q.defs[quest].steps[0].id))
	if quest != "apprentice":                 # what the meteor of the first chapter has made
		R.sv.set_flag("majo_trial_lake", true)
		g.sys("world").set_flooded(true)
	await R.t.frames(20)
	await load(ROUTES[quest]).new().play(R)
	_key = ""
	_scene = ""


func _hook() -> void:
	if _busy or P.dead or R.quest() == "":
		return
	if trace and "%s/%s" % [R.quest(), R.step()] != _at:
		if _at != "":
			print("    %s %.0f s" % [_at, R.game_time() - _t0])
		_at = "%s/%s" % [R.quest(), R.step()]
		_t0 = R.game_time()
	if g.mode == "play" and not R.S.busy and not R.S.dialogue.active:
		await _between()
	elif not A.cuts.is_empty():
		_busy = true
		var id: String = R.step()
		if await A.inside("%s/%s" % [R.quest(), id]):
			R.tries.clear()               # a scene of eight talks may be left sixteen times
			await _again(id)
		_busy = false
	elif g.mode == "play" and P.control and not R.S.dialogue.active and not todo.is_empty():
		await _within()


## The journey is hers again after a cut: she goes back to whoever had the word and asks, as a player does. The route's hands, still
## in the middle of the scene, find it going on.
func _again(id: String) -> void:
	await A.wait(0.8)                     # a scene that begins by itself has begun by now
	var free := func() -> bool: return R.step() == id and g.mode == "play" and P.control and not R.S.busy and not R.S.dialogue.active
	if not free.call() or not (R.S.current() is Dictionary):
		return
	var at: Vector3 = R.S.target(R.S.current())
	if not R._story_offered() and at != Vector3.ZERO:
		await A._back(at + Vector3(0, 0, 1.6))
	if await A.until(R._story_offered, 2.0) and free.call():
		R.inp.sim_tap("interact")
		await A.frames(3)


## In a scene that waits for her hands (toast over a fire, a tray of cups, the tables to listen at): everything out of `todo` once.
func _within() -> void:
	var key := "%s/%s" % [R.quest(), R.step()]
	if key != _scene:
		_scene = key
		_left = todo.duplicate()
		_then = R.game_time() + 1.0
	if _left.is_empty() or R.game_time() < _then:
		return
	_busy = true
	if trace:
		print("    %s in its scene: %s" % [key, _left[0]])
	await A.act(_left.pop_front(), key + " (in its scene)")
	_then = R.game_time() + 1.0
	_busy = false


## At the start of every step, and again when something of it is done (at most ROUNDS times a step): beside its place she does
## everything out of `todo`, one after the other.
func _between() -> void:
	var st = R.S.current()
	if not (st is Dictionary) or todo.is_empty():
		return
	var key := "%s/%s" % [R.quest(), st.id]
	var vars := JSON.stringify(R.S.vars())
	if key != _key:
		_key = key
		_rounds = 0
		_next = R.game_time() + 0.2
	elif vars == _vars or _rounds >= ROUNDS:
		return
	if R.game_time() < _next:
		return
	_busy = true
	_rounds += 1
	var was: Vector3 = P.pos
	var at = R.S.target(st)
	var near: bool = at is Vector3 and at != Vector3.ZERO and Vector2(at.x - P.pos.x, at.z - P.pos.z).length() > 6.0
	for a in todo:
		if "%s/%s" % [R.quest(), R.step()] != key or R.S.busy or R.S.dialogue.active:
			break
		if near and not P.on_broom:
			var u := Vector3(was.x - at.x, 0, was.z - at.z).normalized()
			await A._back(at + u * 3.5)
			if g.mode != "play" or R.S.busy:
				break
		await A.act(a, "%s (%d)" % [key, _rounds], "", at if at is Vector3 and at.distance_to(P.pos) < 14.0 else Vector3.INF)
	if near and "%s/%s" % [R.quest(), R.step()] == key and g.mode == "play" and not R.S.busy:
		await A._back(was)
	_vars = JSON.stringify(R.S.vars())
	_next = R.game_time() + 2.0
	_busy = false
