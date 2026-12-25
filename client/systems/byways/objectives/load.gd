extends "res://systems/byways/objective.gd"
## load — the first barrow over what she has built: {a, b (from, to), npc | {value of `by`: npc}, by?, mass = 55 | {value:
## kg}, prop, back? (the value of `by` for which it starts at b), v = 1.1, on (metres of firm ground before and after), firm (the variable that says the way is broad)}. The
## barrow follows the timber, wobbles (far more on a narrow way) and leans its whole weight on it. Over: done. Nothing under
## the wheel: it goes into the river (-1).

const Timber := preload("res://systems/byways/timber.gd")
var _node: Node3D
var _s := 0.0
var _y := 0.0
var _off := 0.0
var _way: Array = []
var _who := ""
var _n
var _fall := -1.0
var _v := Vector3.ZERO
var _creak := 0.0
var _feel := 0.0
var _on := 0.0                 # the height of what the wheel stands on, and its part
var _under: CraftPart
var _air := 0.0                # s without anything under it
var _go := false
var _back := false


func _pick(key: String, def):
	var x = d.get(key, def)
	return x.get(str(run.vars.get(str(d.get("by", "")), "")), x.values()[0]) if x is Dictionary else x


## Where it starts and where it goes.
func _from() -> Vector3:
	return place("b" if _back else "a")


func _to() -> Vector3:
	return place("a" if _back else "b")


func enter(_restore: bool) -> void:
	_back = d.has("back") and str(run.vars.get(str(d.get("by", "")), "")) == str(d.back)
	if run.things.is_empty():
		Timber.bridge(run, place("a"), place("b"))
		Timber.peg(run, place("a"), place("b"))
		if d.has("firm"):
			run.vars[str(d.firm)] = 1.0
	_node = Props.make(str(d.prop))
	holder().add_child(_node)
	_who = str(_pick("npc", ""))
	_y = _from().y
	if _who != "":
		_n = B.people.take(_who)
	_put(0.0)
	hot(func(_o): return _node.global_position + Vector3(0, 0.7, 0) if _node else null, str(d.get("prompt", "push")), _start, {"enabled": func(): return B.can_talk() and not _go})


func _start() -> void:
	_go = true
	B.people.at_work = _who
	_way = Timber.way(_from(), _to(), 0.1)
	B.sfx("step_wood", {"pos": _node.global_position, "vol": 0.8, "pitch": 0.7})
	B.dirty()


func _put(side_step: float) -> void:
	var a := _from()
	var b := _to()
	var way := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var p := a + way * (_s - num("on", 2.0))
	var side := way.cross(Vector3.UP)
	var yaw := atan2(way.x, way.z)
	_node.global_position = Vector3(p.x, _y, p.z) + side * (_off + side_step)
	_node.rotation = Vector3(0.0, yaw, side_step * 0.5)
	if _n == null:
		return
	var back := p - way * 1.35 + side * _off
	_n.pos = Vector3(back.x, _y, back.z)
	_n.home = _n.pos
	_n.homed = true
	_n.yaw = yaw
	_n.face = yaw
	_n.cur_yaw = yaw
	if _n.actor == null:
		return
	if _go and _fall < 0.0:
		if _n.actor.has("push"):
			if _n.actor.current != "push":
				_n.actor.play("push")
		else:
			_n.actor.move(num("v", 1.1))
	elif _n.actor.current != "idle":
		_n.actor.play("idle")


func tick(dt: float, near: bool) -> int:
	if not near or _node == null:
		return 0
	if _fall >= 0.0:
		return _tumble(dt)
	if not _go:
		_put(0.0)
		return 0
	var a := _from()
	var b := _to()
	var gap := Places.flat(a, b)
	_s += num("v", 1.1) * dt
	var k := (_s - num("on", 2.0)) / gap
	var line := lerpf(a.y, b.y, clampf(k, 0.0, 1.0))
	var want := 0.0
	# he lines the wheel up with the timber two steps before the edge, and lets it go straight after the other one
	if k > -0.26 and k < 1.0 and _way.size():
		var r: Dictionary = _way[clampi(roundi((k + 0.03) * (_way.size() - 1)), 0, _way.size() - 1)]
		want = r.o if r.o != INF else _off
	_off = lerpf(_off, want, 1.0 - exp(-dt * 5.0))
	var firm: bool = not d.has("firm") or float(run.vars.get(str(d.firm), 1.0)) > 0.0
	var wob := (0.06 if firm else 0.06 + 0.30 * clampf(k * 1.6, 0.0, 1.0)) * sin(_s * 2.3)
	_feel -= dt
	if _feel <= 0.0:
		_feel = 0.06
		_air = 0.0 if _wheel(line, 0.38 if firm else 0.0) else _air + 0.06
		if _air > (0.30 if firm else 0.10):
			_drop()
			return 0
	_y = lerpf(_y, _on, 1.0 - exp(-dt * 14.0))
	if is_instance_valid(_under):
		# its weight goes down through the board it stands on, not past its edge
		var p := _under.to_local(_node.global_position)
		var half: Vector3 = Timber.SIZES.get(_under.type, Vector3.ONE) * 0.25
		p = Vector3(clampf(p.x, -half.x, half.x), 0.0, clampf(p.z, -half.z * 2.0, half.z * 2.0))
		_under.apply_force(Vector3(0, -float(_pick("mass", 55.0)) / slack() * 9.8, 0), _under.global_basis * p)
	_creak -= dt
	if _creak <= 0.0:
		_creak = 0.9
		B.sfx("step_wood", {"pos": _node.global_position, "vol": 0.8, "pitch": randf_range(0.6, 0.8) * (1.0 if firm else 1.35)})
	_put(wob)
	return 1 if _s >= gap + num("on", 2.0) * 2.0 else 0


## What the wheel stands on: the highest board under it and, on a broad way, a hand's breadth to each side. → nothing?
func _wheel(line: float, reach: float) -> bool:
	var at := _node.global_position
	var side := _node.global_basis.x
	var found := false
	_under = null
	for i in 3 if reach > 0.0 else 1:
		var o := reach * (i if i < 2 else -1)
		var hit := Timber.top(at.x + side.x * o, at.z + side.z * o, line, 1.1, 1.0)
		if hit.size() and (not found or hit.y > _on):
			found = true
			_on = hit.y
			_under = hit.body as CraftPart
	return found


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
	B.people.at_work = ""
	if _n:
		B.people.give(_who)
	_n = null


func targets() -> Array:
	return [_node.global_position] if _node else [_from()]


func progress() -> String:
	return B.tt("ui.load", {"n": int(clampf(_s / (Places.flat(place("a"), place("b")) + num("on", 2.0) * 2.0), 0.0, 1.0) * 100.0)}) if _go else ""


func live() -> bool:
	return _go
