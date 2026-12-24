extends "res://systems/byways/objective.gd"
## call — somebody who makes a small noise every now and then, to be found by ear in thick air: {pts: [place, …], r = 4.5,
## call: {sfx, every = 3.4, vol, pitch}, finds: [thing | "", …] (what he left at each place), says: [text key | "", …], area = 34}.
## One place after the other, the noise moves on when she has found where it was. No pin: the map shows a circle that
## closes in; at each call the air stirs where it came from, for those who play without sound.

const SHRINK := [1.0, 0.7, 0.45]
var _pts: Array = []
var _i := 0
var _call := 1.2
var _t := 0.0
var _node: Node3D


func enter(_restore: bool) -> void:
	for p in d.pts:
		_pts.append(Places.at(p, run))
	_i = int(st.get("i", 0))
	_lay()


func _lay() -> void:
	if _node:
		_node.queue_free()
	_node = null
	var what := str(d.get("finds", [])[_i]) if _i < d.get("finds", []).size() else ""
	if what != "":
		_node = Props.make(what)
		holder().add_child(_node)
		_node.global_position = _pts[_i]
		_node.rotation.y = float(_i) * 1.7
		mow(_pts[_i], 1.2)


func tick(dt: float, near: bool) -> int:
	if _i >= _pts.size():
		return 1
	if not near:
		return 0
	_t += dt
	_call -= dt
	var at: Vector3 = _pts[_i]
	if _call <= 0.0:
		_call = float(d.call.get("every", 3.4)) * randf_range(0.85, 1.25)
		B.sfx(str(d.call.sfx), {"pos": at + Vector3(0, 1.2, 0), "vol": float(d.call.get("vol", 0.9)), "pitch": float(d.call.get("pitch", 1.0)) * randf_range(0.97, 1.03)})
		B.burst("sparkle_hang", at + Vector3(0, 1.6, 0), {"scale": 0.9, "color": Color("#ffeec8")})
	if flat_to(at) < num("r", 4.5) * slack() and absf(here().y - at.y) < 8.0:
		if _i < d.get("says", []).size() and str(d.says[_i]) != "":
			B.note(str(d.says[_i]), run)
		B.sfx("ui_page", {"vol": 0.5})
		_i += 1
		_t = 0.0
		_call = 2.2
		store("i", _i)
		if _i < _pts.size():
			_lay()
	return 0


func area() -> Dictionary:
	if _i >= _pts.size():
		return {}
	var k: float = SHRINK[clampi(int(_t / 50.0), 0, 2)]
	var r := num("area", 34.0) * k
	# he is somewhere in the circle, not in the middle of it
	return {"p": _pts[_i] + Vector3(sin(_i * 2.3 + 0.7), 0, cos(_i * 2.3 + 0.7)) * r * 0.45, "r": r}


func progress() -> String:
	return count_text(_i, _pts.size())
