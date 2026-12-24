extends "res://systems/byways/objective.gd"
## shy — something that comes only while nobody looks: {prop, from: place, to: place (behind her, where she waits), stand:
## {place, r = 6} (she has to be there), v = 2.4, back = 8 (m it backs off when somebody goes at it), sfx = "creak", says?
## [[share of its way, line], …] (what the others whisper), nudged? (a line when it touches her)}. Looked at, it stops and studies the horizon. With its nose at her back it is done.

const Coast := preload("res://systems/byways/props_coast.gd")
const LOOK := 42.0             # degrees off the middle of her view that count as looking
var _node: Node3D
var _s := 0.0                  # m it has come
var _all := 1.0
var _v := 0.0
var _seen := 0.0               # s she has been looking
var _creak := 1.0
var _shy := 0.0
var _scared := false           # she has gone at it, and not yet come away again: one mistake


func enter(_restore: bool) -> void:
	_node = Props.make(str(d.prop))
	holder().add_child(_node)
	_all = maxf(1.0, Places.flat(place("from"), place("to")))
	_s = float(st.get("s", 0.0))
	_put(0.0)


func _put(dt: float) -> void:
	var a := place("from")
	var b := place("to")
	var p := a.lerp(b, _s / _all)
	var water = G.sys("water")
	var y: float = (water.surface_at(p.x, p.z) if water else p.y) - 0.18
	_node.global_position = Vector3(p.x, lerpf(_node.global_position.y, y, 1.0 - exp(-dt * 4.0)) if dt > 0.0 else y, p.z)
	var yaw := atan2(b.x - a.x, b.z - a.z)
	# caught in the act it turns its head
	_node.rotation = Vector3(0.03 * sin(B.time * 0.9), yaw + 0.55 * _shy, 0.045 * sin(B.time * 1.2) + 0.05 * _shy)
	if _node.has_node("Eyes"):
		Coast.set_eyes(_node, _shy)


func _watched() -> bool:
	var c := G.camera as Camera3D
	if c == null or not c.is_inside_tree():
		return false
	var v := _node.global_position + Vector3(0, 0.5, 0) - c.global_position
	return rad_to_deg((-c.global_basis.z).angle_to(v)) < LOOK / slack()


func tick(dt: float, near: bool) -> int:
	if not near:
		return 0
	var there := flat_to(place("stand")) < float(d.stand.get("r", 6.0)) * slack()
	var gap := flat_to(_node.global_position)
	var watched := _watched()
	var P = pl()
	var want := 0.0
	if gap < num("back", 8.0) and not there:
		want = -2.2                                  # she goes at it
		if not _scared and _s > 1.0:
			_scared = true
			miss()
			B.sfx("splash", {"pos": _node.global_position, "vol": 0.5, "pitch": 1.3})
	elif there and not watched and P.speed < 1.0:
		want = num("v", 2.4)
	elif there and watched and slack() > 1.0:
		want = 0.5
	if there or gap > num("back", 8.0) + 2.0:
		_scared = false
	_seen = _seen + dt if watched and there else 0.0
	if _seen > 14.0:
		_seen = 0.0
		miss()
	_shy = lerpf(_shy, 1.0 if watched and there else 0.0, 1.0 - exp(-dt * 3.0))
	_v = lerpf(_v, want, 1.0 - exp(-dt * (6.0 if absf(want) < 0.1 else 1.4)))
	_s = clampf(_s + _v * dt, 0.0, _all)
	_put(dt)
	if absf(_v) > 0.3:
		_creak -= dt * absf(_v) / num("v", 2.4)
		if _creak <= 0.0:
			_creak = randf_range(1.4, 2.4)
			B.sfx(str(d.get("sfx", "door_creak")), {"pos": _node.global_position, "vol": 0.55 + 0.4 * _s / _all, "pitch": randf_range(0.8, 1.05)})
			var water = G.sys("water")
			if water:
				water.wake(_node.global_position, 0.5)
	var n := int(st.get("said", 0))
	if n < d.get("says", []).size() and _s / _all > float(d.says[n][0]):
		store("said", n + 1)
		B.toast(str(d.says[n][1]), run)
	if int(_s) != int(st.get("s", 0)):
		st["s"] = snappedf(_s, 0.1)
	if _s >= _all - 0.05 and there:
		B.sfx("hit_wood", {"pos": _node.global_position, "vol": 0.7, "pitch": 0.7})
		if d.has("nudged"):
			B.toast(str(d.nudged), run)
		return 1
	return 0


func targets() -> Array:
	return [place("stand")]


func progress() -> String:
	return "%d m" % int(_all - _s) if _s > 0.5 else ""


func live() -> bool:
	return _s > 0.5
