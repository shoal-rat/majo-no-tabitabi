extends "res://systems/byways/objective.gd"
## ferry — bring somebody over the water, whatever way she thinks of: {npc, from: place (where they stand), to: {place, r =
## 5}, scream = 9 (m/s they put up with behind her on the broom), timber? [places] (driftwood that lies about), var?
## ("broom" | "ice" | "raft"), cry? (a line when it goes too fast), wet? (a line when they have had to swim back)}.
## Broom: hover beside them and take them on; too fast and they take hold of the handle. Ice: they walk as far as it
## holds, and what freezes on their way holds three times as long.
## A raft: they step on whatever log comes near and off it at the other side. Whoever gets wet is back at the start.

const ROOM := 1.5              # m round `from`: what they stand on there carries them (a rock of a mark: _top() looks through it)
var _n                          # the traveller
var _how := ""                  # "" standing | "broom" | "ice" | "raft"
var _log = null                 # the piece of timber they stand on
var _scare := 0.0
var _u := Vector3.ZERO
var _t := 0.0


func enter(_restore: bool) -> void:
	_n = B.people.take(str(d.npc))
	var a := place("from")
	var b := place("to")
	_u = Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	_stand()
	var C = G.sys("craft")
	for p in (d.get("timber", []) if C and run.things.is_empty() else []):
		run.things.append(C.spawn("log", Places.at(p) + Vector3(0, 0.4, 0), {"basis": Basis(Vector3.UP, 0.7 * p.p[0]), "persistent": true}))
	hot(func(_o): return _n.pos + Vector3(0, 0.9, 0), "ride", _ride, {"radius": 5.0, "priority": 6, "broom": true,
		"enabled": func(): return _how == "" and pl().on_broom and pl().speed < 4.0 and B.can_talk()})
	hot(func(_o): return _n.pos + Vector3(0, 0.9, 0), "talkWait", func(): B.say_soon(str(d.dlg), str(d.npc), run), {"radius": 2.8, "priority": 3,
		"enabled": func(): return d.has("dlg") and _how == "" and not pl().on_broom and B.can_talk()})


func _stand() -> void:
	_how = ""
	_scare = 0.0
	_log = null
	var a := place("from")
	B.people._put(_n, a, atan2(_u.x, _u.z), "idle")


func _ride() -> void:
	_how = "broom"
	_scare = 0.0
	_n.pose = "sit"
	if _n.actor and _n.actor.has("sit"):
		_n.actor.play("sit")
	B.sfx("cloth_rustle", {"vol": 0.8})


func _solid(p: Vector3) -> bool:
	var W = G.sys("world")
	var el = G.sys("elements")
	if W == null or Places.flat(p, place("from")) < ROOM or W.height_at(p.x, p.z) > W.water_level_at(p.x, p.z) - 0.15 or _top(p) > W.water_level_at(p.x, p.z) - 0.1:
		return true
	var f = el.floe_at(p) if el and el.has_method("floe_at") else null
	return f is Dictionary and not f.is_empty()


## What stands out of the water at p (a rock, a floe), at least its level less a metre.
func _top(p: Vector3) -> float:
	return Places.surface(p.x, p.z, G.sys("world").water_level_at(p.x, p.z) - 1.0, 3.0)


func tick(dt: float, near: bool) -> int:
	if _n == null:
		return 0
	if not near:                      # she flew off with them and minds something else: they had better wait at the water
		if _how != "":
			_stand()
		return 0
	var P = pl()
	_t += dt
	var to := place("to")
	var there := Places.flat(_n.pos, to) < float(d.to.get("r", 5.0)) * slack()
	match _how:
		"":
			if int(_t * 4.0) != int((_t - dt) * 4.0):
				_look_round()
		"broom":
			if not P.on_broom:
				if there or _solid(P.pos) and Places.flat(P.pos, place("from")) > 8.0 and Places.flat(P.pos, to) < 25.0:
					return _over("broom")
				if not _solid(P.pos):
					_wet()
				else:
					_stand()
				return 0
			var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
			_n.pos = P.visual_pos - f * 0.62 + Vector3(0, -0.10, 0)
			_n.home = _n.pos
			_n.face = P.yaw
			_n.cur_yaw = P.yaw
			if _n.holder:
				_n.holder.global_position = _n.pos
				_n.holder.rotation = Vector3(0, P.yaw, 0)
			var fast: bool = P.speed > num("scream", 9.0) * slack()
			_scare = clampf(_scare + dt * (0.55 if fast else -0.5), 0.0, 1.0)
			if _scare >= 1.0:
				_scare = 0.4
				P.broom.speed = minf(P.broom.speed, 4.0)
				B.sfx("squeak", {"pos": _n.pos, "vol": 0.9, "pitch": 0.8})
				if d.has("cry"):
					B.toast(str(d.cry), run)
				miss()
			if there and P.pos.y - to.y < 3.2 and P.speed < 5.0:
				return _over("broom")
		"ice":
			if not _solid(_n.pos):
				_wet()
				return 0
			if there:
				return _over("ice")
			if _solid(_n.pos + _u * 1.3):
				var s := minf(1.25 * dt, 0.2)
				var p: Vector3 = _n.pos + _u * s
				var W = G.sys("world")
				p.y = maxf(maxf(W.height_at(p.x, p.z), _top(p)), W.water_level_at(p.x, p.z) + 0.18)
				if Places.flat(p, place("from")) < ROOM:
					p.y = maxf(p.y, place("from").y)
				_n.pos = p
				_n.face = atan2(_u.x, _u.z)
				if _n.actor:
					_n.actor.move(1.25)
			elif Places.flat(_n.pos, place("from")) < ROOM:
				_stand()                      # it has melted before they were on it
			elif _n.actor:
				_n.actor.play("idle")
		"raft":
			if _log == null or not is_instance_valid(_log):
				_wet()
				return 0
			var q: Vector3 = _log.global_position
			_n.pos = _n.pos.lerp(q + Vector3(0, 0.22, 0), 1.0 - exp(-dt * 9.0))
			if _n.holder:
				_n.holder.global_position = _n.pos
			if there or (_solid(q + _u * 2.2) and Places.flat(q, place("from")) > 12.0):
				return _over("raft")
			if q.y < G.sys("world").water_level_at(q.x, q.z) - 0.8:
				_wet()
	return 0


## Standing: is there ice before their feet, without a gap, or timber?
func _look_round() -> void:
	if _solid(_n.pos + _u * 1.6) and _solid(_n.pos + _u * 2.4) and _solid(_n.pos + _u * 3.4) and _solid(_n.pos + _u * 4.4):
		_how = "ice"
		return
	var C = G.sys("craft")
	if C == null or C.mode == "hold":
		return
	for p in C.get("parts") if C.get("parts") is Array else []:
		if is_instance_valid(p) and p.type in ["log", "beam", "board", "bw_beam", "raft"] and Places.flat(p.global_position, _n.pos) < 3.4 and absf(p.global_position.y - _n.pos.y) < 1.6:
			_how = "raft"
			_log = p
			B.sfx("step_wood", {"pos": _n.pos, "vol": 0.9})
			return


func on_event(name: String, e: Dictionary) -> void:
	if name == "element:reaction" and e.get("floe") is Dictionary:
		var a := place("from")
		var v: Vector3 = e.pos - a
		var s := v.x * _u.x + v.z * _u.z
		if s > -4.0 and s < Places.flat(a, place("to")) + 4.0 and absf(v.x * _u.z - v.z * _u.x) < 5.0:
			e.floe.duration = 90.0


func _over(how: String) -> int:
	give(how)
	var to := place("to")
	_n.pose = "idle"
	B.people._put(_n, to, atan2(-_u.x, -_u.z), "idle")
	if _n.actor:
		_n.actor.play("idle")
	B.burst("sparkle_hang", to + Vector3(0, 1.2, 0), {"scale": 0.9})
	return 1


func _wet() -> void:
	B.burst("splash", _n.pos, {"scale": 1.4})
	B.sfx("splash", {"pos": _n.pos, "vol": 1.0})
	if d.has("wet"):
		B.toast(str(d.wet), run)
	miss()
	_stand()


func exit(how: String) -> void:
	if _n == null:
		return
	if how == "done" and d.get("stays", true):
		run.led.append(str(d.npc))
	else:
		B.people.give(str(d.npc))


func targets() -> Array:
	return [place("to") if _how != "" else _n.pos] if _n else []


func progress() -> String:
	return "" if _how == "" else ("%d m" % int(Places.flat(_n.pos, place("to"))) if _scare < 0.35 else B.tt("ui.scared"))


func live() -> bool:
	return _how != ""
