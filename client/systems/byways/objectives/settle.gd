extends "res://systems/byways/objective.gd"
## settle — a shy thing in the air that comes only to somebody who stands still: {at, prop, word?, need = 7 s of
## stillness, wind? (variable: a gust brings it down at once, and tears it)}. Walking about sends it off again.

var _node: Node3D
var _pos := Vector3.INF
var _calm := 0.0
var _w := 0.0
var _spook := 0.0


func enter(_restore: bool) -> void:
	_node = Props.make(str(d.prop), G.t(str(d.word)) if d.has("word") else null)
	holder().add_child(_node)
	_pos = place("at") + Vector3(0, 3.2, 0)
	_node.global_position = _pos


func tick(dt: float, near: bool) -> int:
	if not near:
		return 0
	var P = pl()
	var at := place("at")
	var close := flat_to(at) < 26.0
	_w += dt * lerpf(0.9, 2.1, _calm)
	_spook = maxf(0.0, _spook - dt)
	if close and P.speed < 0.7 and not P.on_broom and _spook <= 0.0:
		_calm = minf(1.0, _calm + dt / (num("need", 7.0) / slack()))
	elif close and P.speed > 2.6 and _pos.distance_to(P.pos) < 9.0 and _spook <= 0.0:
		if _calm > 0.35:
			miss()
		_calm = maxf(0.0, _calm - 0.5)
		_spook = 1.2
		B.sfx("paper", {"pos": _pos, "vol": 0.6})
	else:
		_calm = maxf(0.0, _calm - dt * 0.05)
	# it circles the place; when she is still it circles her, nearer and lower with every turn
	var c: Vector3 = at.lerp(P.pos, smoothstep(0.0, 0.25, _calm)) if close else at
	var r := lerpf(7.0, 0.55, smoothstep(0.0, 1.0, _calm)) + _spook * 5.0
	var want := c + Vector3(sin(_w) * r, lerpf(3.4, 1.35, _calm) + _spook * 2.0 + 0.25 * sin(_w * 2.3), cos(_w) * r)
	_pos = _pos.lerp(want, 1.0 - exp(-dt * 2.6))
	_node.global_position = _pos
	_node.rotation = Vector3(0.3 * sin(_w * 1.9), -_w + PI * 0.5, 0.25 * cos(_w * 1.3))
	if _calm >= 1.0:
		B.burst("pages", _pos, {"scale": 0.5})
		B.sfx("paper", {"pos": _pos, "vol": 0.8})
		return 1
	return 0


func on_event(name: String, e: Dictionary) -> void:
	if name == "spell:cast" and d.has("wind") and gust_hits(e, _pos, 3.4, 24.0):
		run.vars[str(d.wind)] = float(run.vars.get(str(d.wind), 0.0)) + 1.0
		B.burst("pages", _pos, {"scale": 0.8})
		B.sfx("tear", {"pos": _pos, "vol": 0.9})
		run.settle(self)


func targets() -> Array:
	return [place("at")]


func progress() -> String:
	return count_text(int(_calm * 5.0), 5) if _calm > 0.05 else ""


func live() -> bool:
	return _calm > 0.05
