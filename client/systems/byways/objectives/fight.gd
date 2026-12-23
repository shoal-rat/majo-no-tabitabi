extends "res://systems/byways/objective.gd"
## fight — {foes: [{t, n, r, hp}], at, wake = 45, tame? (beaten, they come to hand instead of dying), word? (written on
## them), wind? (a variable that counts her gusts against them: wind settles it at once, and costs something), sfx?}.
## The foes stand there from `wake` metres on and are put away again beyond 130 m.

var _foes: Array = []
var _spawned := false


func tick(_dt: float, _near: bool) -> int:
	var at := place("at")
	var dist := flat_to(at)
	if not _spawned:
		if dist < num("wake", 45.0):
			_spawned = true
			for row in d.foes:
				for e in B.spawn(row, at):
					_foes.append(e)
					if d.get("tame", false):
						e.on_zero = func(_info): _tamed(e)
					if d.has("word") and e.node:
						for s in [0.0, PI]:
							var l := Props.word(G.t(str(d.word)), 0.42, Color("7b2f3a"), "title", 70.0)
							l.position = Vector3(0, e.height * 0.55, 0) + Basis(Vector3.UP, s) * Vector3(0, 0, e.radius * 0.5 + 0.06)
							l.rotation.y = s
							e.node.add_child(l)
		return 0
	if dist > 130.0:
		_away()
		return 0
	_foes = _foes.filter(func(e): return not e.dead)
	return 1 if _foes.is_empty() else 0


func _tamed(e) -> void:
	var at: Vector3 = e.center()
	B.burst("pages", at, {"scale": 0.8})
	B.sfx(str(d.get("sfx", "paper")), {"pos": at, "vol": 0.9})
	G.sys("combat").despawn(e)
	_foes.erase(e)


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast" or not d.has("wind"):
		return
	for f in _foes.duplicate():
		if not f.dead and gust_hits(e, f.center(), 3.0, 24.0):
			run.vars[str(d.wind)] = float(run.vars.get(str(d.wind), 0.0)) + 1.0
			_tamed(f)


func _away() -> void:
	var C = G.sys("combat")
	for e in _foes:
		if C and not e.dead:
			C.despawn(e)
	_foes.clear()
	_spawned = false


func exit(_how: String) -> void:
	_away()


func targets() -> Array:
	return [place("at")]
