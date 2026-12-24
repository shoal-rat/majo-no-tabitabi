extends "res://systems/byways/objective.gd"
## escort — walk with somebody: {npc, pts: [place, …], v = 1.5, near = 12 (they stop when she is farther), when? (a condition
## without which they stand: mist), waves: [{i (the point where it happens), foes: [rows]}], says: [{i, say: "text key"}],
## fear = 100}. A foe within 8 m frightens them, she within 6 calms them; at 100 they run and it has failed (-1).

const Cond := preload("res://systems/byways/cond.gd")
var _n                          # the traveller
var _pts: Array = []
var _fear := 0.0
var _foes: Array = []
var _stop := ""
var _keep := 0.0
var _cry := 0.0


func enter(restore: bool) -> void:
	for p in d.pts:
		_pts.append(Places.at(p, run))
	if not st.has("i"):
		st["i"] = 0
		st["done_waves"] = []
	_n = B.people.take(str(d.npc))
	if restore and st.get("at") is Array:
		B.people._put(_n, Places.at(st.at), 0.0, "idle")
	elif _n and _n.homed:
		st["at"] = Places.pack(_n.pos)


func tick(dt: float, near: bool) -> int:
	if not near or _n == null:
		return 0
	var P = pl()
	var i := int(st.i)
	var gap: float = _n.pos.distance_to(P.pos)
	cull(_foes)
	var close := 0
	for e in _foes:
		if e.pos.distance_to(_n.pos) < 8.0:
			close += 1
		elif not e.aggro:
			send(e, _n.pos)
	_fear = clampf(_fear + dt * ((20.0 * minf(2.0, close)) / slack() - (10.0 if gap < 6.0 else 3.0)), 0.0, 120.0)
	_cry -= dt
	if close > 0 and _cry <= 0.0:
		_cry = 6.0
		if d.has("cry"):
			B.toast(str(d.cry), run)
	if _fear >= num("fear", 100.0):
		B.burst("pages", _n.pos + Vector3(0, 1.4, 0), {"scale": 1.4})
		return -1
	# why they stand: she is far, something is after them, the weather is not theirs
	var why := ""
	if gap > num("near", 12.0) * (1.25 if _stop != "far" else 1.0) * slack():
		why = "far"
	elif close > 0:
		why = "foe"
	elif d.has("when") and not Cond.test(d.when, run):
		why = "when"
	_stop = why
	if why != "":
		if _n.walk != null:
			_n.walk = null
			if _n.actor:
				_n.actor.play("idle")
		return 0
	if _n.walk == null:
		B.people.npcs.walk_to(_n.id, [_pts[i]], num("v", 1.5))
	_keep -= dt
	if _keep <= 0.0:
		_keep = 2.0
		st["at"] = Places.pack(_n.pos)
	if Places.flat(_n.pos, _pts[i]) < 0.6:
		_arrive(i)
		if i + 1 >= _pts.size():
			return 1
		st["at"] = Places.pack(_n.pos)
		store("i", i + 1)
		_n.walk = null
	return 0


func _arrive(i: int) -> void:
	for w in d.get("waves", []):
		if int(w.i) == i and not (st.done_waves as Array).any(func(x): return int(x) == i):
			st.done_waves.append(i)
			B.sfx("growl", {"pos": _n.pos, "vol": 0.7})
			for row in w.foes:
				var at := Places.at(row, run)
				_foes.append_array(B.spawn(row, at if at != Vector3.INF else _n.pos + Vector3(14, 0, 6)))
			for e in _foes:
				send(e, _n.pos)
	for s in d.get("says", []):
		if int(s.i) == i:
			B.toast(str(s.say), run)


func exit(how: String) -> void:
	var C = G.sys("combat")
	for e in _foes:
		if C and not e.dead:
			C.despawn(e)
	_foes.clear()
	if _n:
		if _n.walk != null:
			_n.walk = null
			if _n.actor:
				_n.actor.play("idle")
		if how == "done" and d.get("stays", false):
			run.led.append(str(d.npc))
		else:
			B.people.give(str(d.npc))


func targets() -> Array:
	return [_n.pos] if _n else []


func progress() -> String:
	if _stop != "":
		return B.tt("ui.stop." + _stop)
	return B.tt("ui.fear", {"n": int(_fear)}) if _fear > 5.0 else count_text(int(st.i), _pts.size())


func live() -> bool:
	return _fear > 5.0 or _stop != ""
