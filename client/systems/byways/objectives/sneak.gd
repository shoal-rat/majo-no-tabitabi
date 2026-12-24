extends "res://systems/byways/objective.gd"
## sneak — past somebody who should not notice: {to: {place, r}, zone: {place, r}, foes: [{t, n, r, place}] (as many as the
## place does not hold already), least = 2, alarm = 100, hit = 25, keep? (a variable that loses one with every blow)}.
## The foes watch with their own eyes and ears (sight, broken by walls and by flying low; noise): once one has seen her
## the alarm climbs, out of sight it falls again. Nobody left to see her is a way through as well.

var _own: Array = []
var _there := false
var _alarm := 0.0
var _eyes: Array = []          # those who watch, looked up five times a second
var _eyes_t := 0.0


func enter(_restore: bool) -> void:
	_alarm = float(st.get("alarm", 0.0)) * 0.5


func _watchers() -> Array:
	var C = G.sys("combat")
	return C.within(place("zone"), float(d.zone.get("r", 40.0))) if C else []


func tick(dt: float, near: bool) -> int:
	if not near:
		return 0
	var P = pl()
	var z := place("zone")
	if not _there and flat_to(z) < float(d.zone.get("r", 40.0)) + 55.0:
		_there = true
		if _watchers().size() < int(num("least", 2.0)):
			for row in d.get("foes", []):
				_own.append_array(B.spawn(row, Places.at(row, run)))
	_eyes_t -= dt
	if _eyes_t <= 0.0:
		_eyes_t = 0.2
		_eyes = _watchers()
	var seen := false
	for e in _eyes:
		seen = seen or (not e.dead and e.aggro and e.pos.distance_to(P.pos) < 45.0)
	var was := _alarm
	_alarm = clampf(_alarm + dt * ((34.0 / slack()) if seen else -14.0), 0.0, 200.0)
	if seen and was < 8.0 and _alarm >= 8.0:
		B.sfx("shrine_bell", {"vol": 0.5, "pitch": 1.5})
		miss()
	if _alarm >= num("alarm", 100.0):
		return -1
	var to := place("to")
	if flat_to(to) < float(d.to.get("r", 8.0)) and absf(P.pos.y - to.y) < 14.0 and not seen:
		return 1
	return 0


func on_event(name: String, _e: Dictionary) -> void:
	if name == "player:damaged" and _there:
		_alarm += num("hit", 25.0)
		if d.has("keep"):
			run.vars[str(d.keep)] = maxf(0.0, float(run.vars.get(str(d.keep), 0.0)) - 1.0)
			B.burst("pages", here() + Vector3(0, 1.2, 0), {"scale": 0.6})
			B.sfx("paper", {"vol": 0.8})
		store("alarm", snappedf(_alarm, 1.0))


## Those who are still after her when she is through run a little farther; nobody stays behind for good.
func exit(how: String) -> void:
	B.let_go(_own, how == "done" or how == "failed")
	_own = []
	_eyes = []


func targets() -> Array:
	return [place("to")]


func area() -> Dictionary:
	return {"p": place("zone"), "r": float(d.zone.get("r", 40.0))}


func progress() -> String:
	return B.tt("ui.alarm", {"n": int(_alarm / num("alarm", 100.0) * 100.0)}) if _alarm > 1.0 else ""


func live() -> bool:
	return _alarm > 1.0
