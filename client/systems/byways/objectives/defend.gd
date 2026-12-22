extends "res://systems/byways/objective.gd"
## defend — something that cannot run: {at, hp = 100, waves: [{t (s after the start), foes: [rows]}], harm = 6 (per second
## and foe within `reach` 3.4 m), prop?, r = 30}. It begins when she is there; every foe goes for the thing until
## she draws it off. All waves beaten = done (var: what is left of it, 0-100); nothing left = failed (-1).

var _t := 0.0
var _on := false
var _hp := 100.0
var _foes: Array = []
var _node: Node3D
var _thud := 0.0


func enter(_restore: bool) -> void:
	_hp = num("hp", 100.0)
	st["w"] = 0
	if d.has("prop"):
		_node = Props.make(str(d.prop))
		holder().add_child(_node)
		_node.global_position = place("at")
		_node.rotation.y = Places.yaw(d.at, num("face", 0.0))


func tick(dt: float, near: bool) -> int:
	if not near:
		return 0
	var at := place("at")
	if not _on:
		_on = flat_to(at) < num("wake", 10.0)
		return 0
	_t += dt
	var waves: Array = d.waves
	_foes = _foes.filter(func(e): return not e.dead)
	if int(st.w) < waves.size() and (_t >= float(waves[int(st.w)].t) or (_foes.is_empty() and int(st.w) > 0 and _t > float(waves[int(st.w) - 1].t) + 2.0)):
		for row in waves[int(st.w)].foes:
			var p := Places.at(row, run)
			_foes.append_array(B.spawn(row, p if p != Vector3.INF else at))
		st["w"] = int(st.w) + 1
		B.sfx("gust", {"pos": at, "vol": 0.8, "pitch": 0.7})
		B.dirty()
	var biting := 0
	for e in _foes:
		if Places.flat(e.pos, at) < num("reach", 3.4):
			biting += 1
			if not e.aggro:
				e.move = Vector3.ZERO
		elif not e.aggro:
			send(e, at)
	_hp = maxf(0.0, _hp - dt * num("harm", 6.0) * biting / slack())
	_thud -= dt
	if biting > 0 and _thud <= 0.0:
		_thud = 0.8
		B.sfx("paper", {"pos": at, "vol": 0.9, "pitch": 0.8})
		B.burst("pages", at + Vector3(0, 0.6, 0), {"scale": 0.4})
	if _hp <= 0.0:
		return -1
	if int(st.w) >= waves.size() and _foes.is_empty() and _t > float(waves.back().t) + 1.0:
		give(roundf(_hp))
		return 1
	return 0


func exit(_how: String) -> void:
	var C = G.sys("combat")
	for e in _foes:
		if C and not e.dead:
			C.despawn(e)
	_foes.clear()


func targets() -> Array:
	return [place("at")]


func progress() -> String:
	return "%d%%" % int(_hp / num("hp", 100.0) * 100.0) if _on else ""


func live() -> bool:
	return _on
