extends "res://systems/byways/objective.gd"
## chase — something that does not want to be caught: {path: [place, …], prop, word?, v = 11, stay = 0 (s it rests on
## each point: a hopper), shy = 7 (it is off when she comes this near; a slow step halves it), catch = 3, hold = 1,
## lose = 60, loop?, wind? (a variable that counts gusts: it falls at once, torn), waits? (it stays by the first point
## until she is there)}. Within `catch` for `hold` seconds it is hers; farther than `lose` for four seconds it is gone (-1).
## A thing with wings (props_beasts magpie) beats them on the way and bows where it sits.

const Beasts := preload("res://systems/byways/props_beasts.gd")

var _node: Node3D
var _bird := false
var _pts: Array = []
var _seg := 0
var _s := 0.0                  # metres along this leg
var _rest := 0.0
var _hold := 0.0
var _far := 0.0
var _pos := Vector3.INF
var _puff := 0.0


func enter(_restore: bool) -> void:
	for p in d.path:
		var q := Places.at(p, run)
		if q != Vector3.INF:
			_pts.append(q)
	_node = Props.make(str(d.prop), G.t(str(d.word)) if d.has("word") else null)
	holder().add_child(_node)
	_bird = _node.has_node("WingL")
	_seg = clampi(int(st.get("seg", 0)), 0, _pts.size() - 1)
	_pos = _pts[_seg]
	_rest = num("stay", 0.0)
	_node.global_position = _pos


func tick(dt: float, near: bool) -> int:
	if _pts.size() < 2:
		return 1
	var P = pl()
	var gap := _pos.distance_to(P.pos + Vector3(0, 1.0, 0))
	if not near and st.get("on", false):
		return 0
	if d.get("waits", true) and not st.get("on", false):
		_float(dt)
		if gap < num("shy", 7.0) * 2.0:
			store("on", true)
		return 0
	_hold = _hold + dt if gap < num("catch", 3.0) * slack() else maxf(0.0, _hold - dt * 0.5)
	if _hold >= num("hold", 1.0) / slack():
		B.burst("sparkle_hang", _pos, {"scale": 0.8})
		B.sfx("pickup", {"pos": _pos, "vol": 0.8})
		return 1
	_far = _far + dt if gap > num("lose", 60.0) * slack() else 0.0
	if _far > 4.0:
		return -1
	var hopper := d.has("stay")
	if hopper and _rest > 0.0:
		_float(dt)
		var shy := num("shy", 7.0) * (0.45 if P.speed < 2.6 and not P.on_broom else 1.0)
		_rest -= dt * 0.35
		if gap > shy and _rest > 0.0:
			return 0
		if gap <= shy:
			miss()
		_rest = 0.0
	# along the leg: a shallow arc, faster while she is at its heels, patient while she is far behind
	var a: Vector3 = _pts[_seg]
	var nxt := (_seg + 1) % _pts.size()
	var b: Vector3 = _pts[nxt]
	var leg := maxf(0.1, a.distance_to(b))
	_s += num("v", 11.0) * dt * (1.12 if gap < 6.0 else (0.45 if gap > 34.0 else 1.0)) / slack()
	var t := minf(1.0, _s / leg)
	var at := a.lerp(b, t) + Vector3(0, sin(t * PI) * minf(5.0, leg * 0.16) + 0.4 * sin(B.time * 5.0), 0)
	var v := at - _pos
	_pos = at
	_node.global_position = _pos
	if v.length_squared() > 1e-6:
		_node.rotation = Vector3(-0.6 * atan2(v.y, Vector2(v.x, v.z).length()), atan2(v.x, v.z), 0.3 * sin(B.time * 1.9)) if _bird \
			else Vector3(0.35 * sin(B.time * 6.0), atan2(v.x, v.z) + 0.6 * sin(B.time * 2.1), 0.5 * sin(B.time * 4.3))
	if _bird:
		Beasts.set_bird(_node, 0.15 + 0.75 * sin(B.time * 17.0))
	_puff -= dt
	if _puff <= 0.0:
		_puff = 0.3
		B.burst("sparkle_hang", _pos, {"scale": 0.45})
	if t >= 1.0:
		_s = 0.0
		_seg = nxt
		store("seg", _seg)
		_rest = num("stay", 0.0)
		if nxt == _pts.size() - 1 and not d.get("loop", true):
			return -1
	return 0


func _float(dt: float) -> void:
	if _bird:
		var her := here()
		_pos = _pts[_seg]
		_node.global_position = _pos
		_node.rotation = Vector3(0.55 * maxf(0.0, sin(B.time * 2.3)), lerp_angle(_node.rotation.y, atan2(her.x - _pos.x, her.z - _pos.z), 1.0 - exp(-dt * 4.0)), 0.0)
		Beasts.set_bird(_node, 0.0, true)
		return
	_pos = _pts[_seg] + Vector3(0, 0.12 * sin(B.time * 2.2), 0)
	_node.global_position = _pos
	_node.rotation = Vector3(0.12 * sin(B.time * 1.7), _node.rotation.y + dt * 0.6, 0.1 * sin(B.time * 2.9))


func on_event(name: String, e: Dictionary) -> void:
	if name == "spell:cast" and gust_hits(e, _pos, 3.4, 26.0):
		if d.has("wind"):
			run.vars[str(d.wind)] = float(run.vars.get(str(d.wind), 0.0)) + 1.0
			B.sfx("tear", {"pos": _pos, "vol": 0.9})
			run.settle(self)
		else:
			_s = maxf(0.0, _s - 7.0)   # a head wind holds it back


func targets() -> Array:
	return [_pos] if _pos != Vector3.INF else []


func live() -> bool:
	return st.get("on", false)
