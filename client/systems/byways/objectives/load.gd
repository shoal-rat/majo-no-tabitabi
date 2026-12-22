extends "res://systems/byways/objective.gd"
## load — the first barrow over what she has built: {a, b (from, to), npc | {variant of `by`: npc}, by?, mass = 55 | {variant:
## kg}, prop, v = 1.1, on (metres of firm ground before and after)}. The barrow rolls where the timber is, wobbles a little
## and leans its whole weight on it. Over: done. Nothing under the wheel: it goes into the river (-1).

const Timber := preload("res://systems/byways/timber.gd")
var _node: Node3D
var _s := 0.0
var _y := 0.0
var _who := ""
var _n
var _fall := -1.0
var _v := Vector3.ZERO
var _creak := 0.0
var _go := false


func _pick(key: String, def):
	var x = d.get(key, def)
	return x.get(str(run.vars.get(str(d.get("by", "")), "")), x.values()[0]) if x is Dictionary and not x.has("p") and not x.has("lm") else x


func enter(restore: bool) -> void:
	if restore or run.things.is_empty():
		run.clear_things()
		Timber.bridge(run, place("a"), place("b"))
	_node = Props.make(str(d.prop))
	holder().add_child(_node)
	_who = str(_pick("npc", ""))
	_y = place("a").y
	if _who != "":
		_n = B.people.take(_who)
	_put(0.0, 0.0)
	hot(func(_o): return _node.global_position + Vector3(0, 0.7, 0) if _node else null, str(d.get("prompt", "push")), _start, {"enabled": func(): return B.can_talk() and not _go})


func _start() -> void:
	_go = true
	B.sfx("step_wood", {"pos": _node.global_position, "vol": 0.8, "pitch": 0.7})
	B.dirty()


func _put(s: float, wob: float) -> void:
	var a := place("a")
	var b := place("b")
	var way := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var p := a + way * (s - num("on", 2.0))
	var side := Vector3(way.z, 0, -way.x)
	_node.global_position = Vector3(p.x, _y, p.z) + side * wob
	_node.rotation = Vector3(0.0, atan2(way.x, way.z), wob * 0.35)
	if _n:
		var back := _node.global_position - way * 1.35
		_n.pos = Vector3(back.x, _y, back.z)
		_n.home = _n.pos
		_n.yaw = atan2(way.x, way.z)
		_n.face = _n.yaw
		_n.cur_yaw = _n.yaw
		if _n.actor and _go and _fall < 0.0:
			if _n.actor.has("push"):
				if _n.actor.current != "push":
					_n.actor.play("push")
			else:
				_n.actor.move(num("v", 1.1))
		elif _n.actor and not _go and _n.actor.current != "idle":
			_n.actor.play("idle")


func tick(dt: float, near: bool) -> int:
	if not near or _node == null:
		return 0
	if _fall >= 0.0:
		return _tumble(dt)
	var a := place("a")
	var b := place("b")
	var len := Places.flat(a, b) + num("on", 2.0) * 2.0
	if not _go:
		_put(0.0, 0.0)
		return 0
	_s += num("v", 1.1) * dt
	var wob := 0.16 * sin(_s * 2.3)
	var at := _node.global_position
	var line := lerpf(a.y, b.y, clampf((_s - num("on", 2.0)) / maxf(0.1, Places.flat(a, b)), 0.0, 1.0))
	var hit := Timber.top(at.x, at.z, line, 1.1, 1.5)
	if hit.is_empty() or hit.y < line - 1.05:
		_drop()
		return 0
	_y = lerpf(_y, hit.y, 1.0 - exp(-dt * 14.0))
	if hit.body is CraftPart:
		var kg := float(_pick("mass", 55.0)) / slack()
		hit.body.apply_force(Vector3(0, -kg * 9.8, 0), at - hit.body.global_position)
		_creak -= dt
		if _creak <= 0.0:
			_creak = 0.9
			B.sfx("step_wood", {"pos": at, "vol": 0.8, "pitch": randf_range(0.6, 0.8)})
	_put(_s, wob)
	if _s >= len:
		return 1
	return 0


func _drop() -> void:
	_fall = 0.0
	_v = Vector3(0, 1.0, 0)
	B.sfx("wood_break", {"pos": _node.global_position, "vol": 1.0})
	if _n and _n.actor:
		_n.actor.play("surprised" if _n.actor.has("surprised") else "idle")


func _tumble(dt: float) -> int:
	_fall += dt
	_v.y -= 14.0 * dt
	_node.global_position += _v * dt
	_node.rotate_object_local(Vector3.RIGHT, dt * 2.2)
	if _node.visible and _node.global_position.y < 0.1:
		_node.visible = false
		B.sfx("splash", {"pos": _node.global_position, "vol": 1.0})
		B.burst("splash", _node.global_position + Vector3(0, 0.3, 0), {"scale": 2.2})
	return -1 if _fall > 2.2 else 0


func exit(_how: String) -> void:
	if _n:
		B.people.give(_who)
	_n = null


func targets() -> Array:
	return [_node.global_position] if _node else [place("a")]


func progress() -> String:
	return B.tt("ui.load", {"n": int(clampf(_s / (Places.flat(place("a"), place("b")) + num("on", 2.0) * 2.0), 0.0, 1.0) * 100.0)}) if _go else ""


func live() -> bool:
	return _go
