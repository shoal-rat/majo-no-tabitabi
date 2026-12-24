extends RefCounted
## courier — the letter carrier of the ring courses has one more letter, for the next place with a name, and does not like to
## be second. She draws level, says where it goes, and is off. Whoever flies along is in the race; nobody has to be.

const Rider := preload("res://systems/byways/rider.gd")
const GOAL_LOW := 460.0        # m to the place
const GOAL_HIGH := 920.0
const WIDE := 0.9              # rad either side of the way she is going
const RISE := 45.0             # m the land on the straight way there may stand over her: no race ends at a cliff
const SPEED := 16.3            # m/s: a broom at its ease does 15, in a hurry 26 as long as the mana lasts
const PRIZE := 20
const IN := 30.0               # m round the middle of the place: there
const LOST := 120.0            # m behind: she has other things to do
const OVER := 15.0             # m over what lies in her way
const HOP := 9.0               # m/s up or down
const TALK := 2.4              # s side by side

enum { COMES, LEVEL, RACE, THERE, GOES }

var D                          # sky.gd
var goal := Vector3.ZERO
var state := COMES
var won := false
var _name := ""
var _r: Node3D
var _p := Vector3.ZERO
var _v := Vector3.ZERO
var _t := 0.0
var _side := 1.0
var _idle := 0.0               # s she has not been flying that way
var _over := 0.0               # the height that clears what lies before her, asked five times a second
var _look := 0.0


func begin(p: Vector3, v: Vector3) -> bool:
	var P = G.sys("player")
	var Wl = G.sys("wilds")
	var h: float = D.S.hour()
	if not P.on_broom or Wl == null or h < 6.5 or h > 19.5 or D.sky("rain") > 0.5 or D.night() > 0.6:
		return false
	var yaw: float = D.course(v)
	var best := {}
	var fit := INF
	for e: Dictionary in Wl.lms:
		var to := Vector2(float(e.l.x) - p.x, float(e.l.z) - p.z)
		var d := to.length()
		var off := absf(angle_difference(yaw, atan2(to.x, to.y)))
		if d < GOAL_LOW or d > GOAL_HIGH or off > WIDE or absf(d - 660.0) + off * 200.0 > fit:
			continue
		if D.S.still(float(e.l.x), float(e.l.z), 0.0) or _shut(Vector3(float(e.l.x), 0, float(e.l.z))) or D.floor_at(float(e.l.x), float(e.l.z)) > p.y + 90.0:
			continue
		if _crest(p, to) > p.y + RISE:
			continue
		fit = absf(d - 660.0) + off * 200.0
		best = e.l
	if best.is_empty():
		return false
	goal = Vector3(float(best.x), D.floor_at(float(best.x), float(best.z)) + OVER, float(best.z))
	_name = Wl.lm_name(str(best.id))
	_side = 1.0 if D.rng.randf() < 0.5 else -1.0
	_p = p - Vector3(sin(yaw), 0, cos(yaw)) * 52.0 + Vector3(cos(yaw), 0, -sin(yaw)) * (_side * 13.0) + Vector3(0, 5, 0)
	_p.y = maxf(_p.y, D.floor_at(_p.x, _p.z) + 8.0)
	_r = Rider.make(G.data("ring_variants", {}).rival.rider)
	D.root.add_child(_r)
	_r.global_position = _p
	return true


## The highest land on that way.
func _crest(p: Vector3, to: Vector2) -> float:
	var top := -INF
	var n := ceili(to.length() / 40.0)
	for i in range(1, n + 1):
		top = maxf(top, D.floor_at(p.x + to.x * i / n, p.z + to.y * i / n))
	return top


static func _shut(q: Vector3) -> bool:
	var bells = G.sys("windbells")
	return bells != null and int(bells.locked_at(q)) >= 0


func tick(dt: float, p: Vector3) -> bool:
	_t += dt
	var P = G.sys("player")
	match state:
		COMES, LEVEL:
			var yaw: float = D.course(P.vel)
			var at := p + Vector3(cos(yaw), 0, -sin(yaw)) * (_side * 5.2) + Vector3(sin(yaw), 0, cos(yaw)) * 2.6 + Vector3(0, 0.3, 0)
			var to := at - _p
			_v = _v.lerp(P.vel + (to * 1.4).limit_length(15.0), 1.0 - exp(-5.0 * dt))
			_go(dt)
			if state == COMES and to.length() < 4.0:
				state = LEVEL
				_t = 0.0
				D.sfx("bell_small", {"pos": _p, "vol": 0.9, "pitch": 1.1})
				D.say("winds.courier.go", {"place": _name}, "flag", 5.0)
				_pin(true)
			elif state == LEVEL and _t > TALK:
				state = RACE
				_t = 0.0
				D.sfx("race_ring", {"vol": 0.9, "pitch": 1.2})
			elif state == COMES and (_t > 14.0 or not P.on_broom):
				_leave_her()
		RACE:
			_race(dt, p, P)
		THERE:
			_r.wait(_p, p, dt)
			if _t > 6.0:
				_leave_her()
		GOES:
			_v = _v.lerp(Vector3(_v.x, 0, _v.z).normalized() * 19.0 + Vector3(0, 3.5, 0), 1.0 - exp(-1.5 * dt))
			_go(dt)
			if _t > 14.0 or _p.distance_to(p) > 280.0:
				leave()
				return true
	return false


func _race(dt: float, p: Vector3, P) -> void:
	var hers := Vector2(goal.x - p.x, goal.z - p.z).length()
	var mine := Vector2(goal.x - _p.x, goal.z - _p.z).length()
	var gap := hers - mine                                    # how far she is ahead of her
	var v := SPEED - clampf((gap - 28.0) * 0.07, 0.0, 2.4) + clampf((-gap - 24.0) * 0.05, 0.0, 1.5)
	var yaw := atan2(goal.x - _p.x, goal.z - _p.z)
	_look -= dt
	if _look <= 0.0:
		_look = 0.2
		_over = maxf(D.ridge_ahead(_p, yaw, 75.0), D.floor_at(_p.x, _p.z)) + OVER
	var y := lerpf(goal.y, maxf(_over, minf(_p.y, p.y)), smoothstep(40.0, 160.0, mine))
	_v = _v.lerp(Vector3(sin(yaw) * v, clampf((y - _p.y) * 0.8, -HOP, HOP), cos(yaw) * v), 1.0 - exp(-3.0 * dt))
	_go(dt)
	var way := Vector2(P.vel.x, P.vel.z).normalized().dot(Vector2(goal.x - p.x, goal.z - p.z) / maxf(hers, 0.1))
	_idle = _idle + dt if way < 0.25 or not (P.on_broom or P.gliding) else maxf(0.0, _idle - dt)
	if hers < IN and mine >= IN:
		_end(true, p)
	elif mine < IN:
		if hers < LOST:
			_end(false, p)
		else:
			_leave_her()
	elif gap > LOST or _idle > 6.0:
		_leave_her()


func _go(dt: float) -> void:
	_p += _v * dt
	_r.fly(_p, _v, dt)


func _end(first: bool, p: Vector3) -> void:
	won = first
	state = THERE
	_t = 0.0
	_pin(false)
	D.S.met("courier")
	if not first:
		D.sfx("bell_small", {"vol": 0.8, "pitch": 0.8})
		D.say("winds.courier.lost", {"place": _name}, "flag", 5.0)
		return
	D.sfx("race_ring", {"vol": 1.0, "pitch": 1.5})
	var fx = G.sys("fx")
	if fx:
		fx.burst("pages", p + Vector3(0, 0.5, 0), {"scale": 1.4})
	var tale: Dictionary = D.rumour(p) if D.rng.randf() < 0.4 or D.left() < PRIZE else {}
	if tale.is_empty():
		D.say("winds.courier.won" if D.pay(PRIZE, p) > 0 else "winds.courier.even", {"place": _name}, "flag", 5.0)
	else:
		D.tell(tale, "winds.courier.tale")


func part() -> void:
	if state < THERE:
		_leave_her()


func _leave_her() -> void:
	state = GOES
	_t = 0.0
	_pin(false)


func _pin(on: bool) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.set_markers([{"id": "winds_goal", "pos": goal + Vector3(0, 8, 0), "icon": "flag", "kind": "quest", "label": _name, "color": "#f2d9a0", "range": 1200.0}] if on else [], "winds")


func leave() -> void:
	_pin(false)
	if is_instance_valid(_r):
		_r.queue_free()
