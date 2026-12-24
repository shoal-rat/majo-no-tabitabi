extends "res://systems/byways/objective.gd"
## follow — something that knows the way takes her along: {prop, arg?, path: [place, …], v = 6 (m/s), up = 2.4 (m over the
## ground between its points), wait = 22 (farther behind than this and it goes round in a circle until she is there),
## into? (the last point is a hole: it goes in), sfx?, says? [[share of the way, line], …]}. It cannot be lost. prop "ghost" is
## a dog nobody can see (ghost.gd): only its prints show the way, the map a circle, and it barks when she falls behind.
## behind: the other way round, it goes where she goes: {from: place, to: {place, r = 9}, v, wait = 24, left? (a line when she
## has left it behind: it sits down where it is until she is back)}.

const Beasts := preload("res://systems/byways/props_beasts.gd")
const Ghost := preload("res://systems/byways/ghost.gd")

var _n: Node3D
var _pts := PackedVector3Array()
var _all := 0.0
var _s := 0.0
var _v := 0.0
var _round := 0.0
var _in := 0.0
var _hum := 0.0
var _hold := 0.0
var _ghost := false
var _bark := 1.0


func enter(_restore: bool) -> void:
	for p in d.get("path", []):
		_pts.append(Places.at(p, run))
	for i in range(1, _pts.size()):
		_all += Places.flat(_pts[i], _pts[i - 1])
	_s = clampf(float(st.get("s", 0.0)), 0.0, _all)
	_ghost = str(d.prop) == "ghost"
	_n = Ghost.make(str(d.get("arg", "prints"))) if _ghost else Props.make(str(d.prop), d.get("arg"))
	holder().add_child(_n)
	_n.global_position = (Places.at({"p": st.pos}) if st.has("pos") else place("from")) if d.get("behind", false) else _on_way(_s)


## Its place s metres along the way: as high as its points, and never lower than `up` over the ground between them.
func _on_way(s: float) -> Vector3:
	var i := 1
	while i < _pts.size() - 1 and s > Places.flat(_pts[i], _pts[i - 1]):
		s -= Places.flat(_pts[i], _pts[i - 1])
		i += 1
	var leg := maxf(0.1, Places.flat(_pts[i], _pts[i - 1]))
	var u := clampf(s / leg, 0.0, 1.0)
	var p := _pts[i - 1].lerp(_pts[i], u)
	var W = G.sys("world")
	var low: float = maxf(W.height_at(p.x, p.z), W.water_level_at(p.x, p.z)) + num("up", 2.4)
	return Vector3(p.x, lerpf(p.y, maxf(p.y, low), smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.88, u)), p.z)


## It comes after her, no faster than it can, a little above and behind.
func _after(dt: float) -> int:
	var P = pl()
	var gap := flat_to(_n.global_position)
	if not st.get("on", false):
		if gap < 7.0:
			store("on", true)
	elif st.get("sat", false):
		if gap < 8.0:
			store("sat", false)
	elif gap > num("wait", 24.0) * slack():
		store("sat", true)
		miss()
		if d.has("left"):
			B.toast(str(d.left), run)
	var goes: bool = st.get("on", false) and not st.get("sat", false)
	_v = lerpf(_v, clampf((gap - 3.0) * 1.4, 0.0, num("v", 9.0)) if goes else 0.0, 1.0 - exp(-dt * 1.8))
	var p := _n.global_position
	var to: Vector3 = P.pos - p
	to.y = 0.0
	p += to.normalized() * minf(_v * dt, to.length())
	var W = G.sys("world")
	var ground: float = maxf(W.height_at(p.x, p.z), W.water_level_at(p.x, p.z))
	var y: float = maxf(ground + 1.5, P.pos.y + 1.6) if goes else ground + 1.1
	p.y = lerpf(p.y, y, 1.0 - exp(-dt * 1.4))
	_n.global_position = p
	if _n is MultiMeshInstance3D:
		Beasts.set_swarm(_n, 0.8 if goes else 0.55, 0.5 + 0.5 * _v / num("v", 9.0))
	_buzz(dt, gap, p)
	_hold -= dt
	if _hold <= 0.0:
		_hold = 2.0
		store("pos", Places.pack(p))
	return 1 if goes and Places.flat(p, place("to")) < float(d.to.get("r", 9.0)) else 0


func _buzz(dt: float, gap: float, p: Vector3) -> void:
	_hum -= dt
	if d.has("sfx") and _hum <= 0.0 and gap < 40.0:
		_hum = randf_range(0.5, 0.9)
		B.sfx(str(d.sfx), {"pos": p, "vol": 0.5, "pitch": randf_range(1.3, 1.6)})


func tick(dt: float, near: bool) -> int:
	if d.get("behind", false):
		return _after(dt) if near else 0
	var gap := flat_to(_n.global_position)
	var waits := gap > num("wait", 22.0)
	if _s >= _all - 0.05:
		_in += dt
		if d.get("into", false) and _n is MultiMeshInstance3D:
			Beasts.set_swarm(_n, maxf(0.05, 1.0 - _in * 0.5), 1.0)
		return 1 if _in > 1.8 else 0
	_v = lerpf(_v, 0.0 if waits or not near else num("v", 6.0), 1.0 - exp(-dt * 1.6))
	_s = minf(_all, _s + _v * dt)
	_round += dt * (1.0 - _v / num("v", 6.0))
	var p := _on_way(_s) + Vector3(cos(_round * 1.7), 0.35 * sin(B.time * 1.3), sin(_round * 1.7)) * Vector3(1.6, 1.0, 1.6) * clampf(1.0 - _v / num("v", 6.0), 0.0, 1.0)
	var way := p - _n.global_position
	_n.global_position = p
	if _ghost:
		_n.global_position.y = G.sys("world").height_at(p.x, p.z)
		_n.trace(dt)
		_bark -= dt
		if _bark <= 0.0 and gap > 12.0:
			_bark = 3.2
			_n.bark()
	elif _n is MultiMeshInstance3D:
		Beasts.set_swarm(_n, 1.5 if waits else 0.85, 0.6 + 0.4 * _v / num("v", 6.0))
	elif way.length_squared() > 1e-6:
		_n.rotation.y = lerp_angle(_n.rotation.y, atan2(way.x, way.z), 1.0 - exp(-dt * 5.0))
	if int(_s / 20.0) != int(float(st.get("s", 0.0)) / 20.0):
		store("s", _s)
	var says: Array = d.get("says", [])
	var k := int(st.get("said", 0))
	if k < says.size() and _s / _all > float(says[k][0]):
		store("said", k + 1)
		B.toast(str(says[k][1]), run)
	_buzz(dt, gap, p)
	return 0


func targets() -> Array:
	if d.get("behind", false):
		return [place("to")] if st.get("on", false) and not st.get("sat", false) else [_n.global_position]
	return [_n.global_position] if _n and not _ghost else []


func along() -> Array:
	return [_n.global_position] if _n and d.get("behind", false) else []


func area() -> Dictionary:
	return {"p": _n.global_position, "r": 16.0} if _ghost and _n else {}


func progress() -> String:
	return B.tt("ui.behind", {"n": roundi(flat_to(_n.global_position))}) if _n and d.get("behind", false) and st.get("on", false) else ""


func live() -> bool:
	return true
