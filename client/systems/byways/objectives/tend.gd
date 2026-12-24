extends "res://systems/byways/objective.gd"
## tend — water a garden from a small cloud: {garden: mark, piece = "garden", cloud: {place, h}, need, over (s of rain a bed
## wants, and what is too much), water (s of rain in the cloud)}. A gust of hers pushes the cloud, the breeze drags at it,
## it rains straight down wherever it is. Every bed watered, or the cloud empty: done; vars right, flood, dry count the
## beds. It cannot fail: whatever comes of it grows.

const PUSH := 5.2
var _g                          # the garden piece
var _cloud: Node3D
var _p := Vector3.INF
var _v := Vector3.ZERO
var _w := 0.0                   # water left (s)
var _veil: Node3D
var _on := false
var _seen := [0, 0, 0, 0, 0, 0]
var _keep := 0.0
var _loop


func enter(_restore: bool) -> void:
	_w = float(st.get("water", num("water", 80.0)))
	_p = Places.at(st.at) if st.get("at") is Array else place("cloud") + Vector3(0, float(d.cloud.get("h", 4.6)), 0)
	_cloud = Props.make("raincloud")
	holder().add_child(_cloud)
	_cloud.global_position = _p
	_veil = _cloud.get_node("Rain")
	_veil.visible = false


func _garden():
	_g = B.marks.piece(str(d.garden), str(d.get("piece", "garden")))
	if _g:
		_g.need = num("need", 6.0)
		_g.over = num("over", 12.0) * slack()
	return _g


func tick(dt: float, near: bool) -> int:
	if not near or _garden() == null:
		return 0
	if not _on:
		# it hangs there, full, until the first gust
		_cloud.global_position = _p + Vector3(0, 0.15 * sin(B.time * 1.1), 0)
		return 0
	var el = G.sys("elements")
	var W = G.sys("world")
	var air: Vector3 = el.breeze() if el else Vector3.ZERO
	_v += (air.limit_length(4.0) * 0.10 - _v * 0.42) * dt
	_p += _v * dt
	# it does not leave the valley: the far edge sends it back
	var c := place("cloud")
	var off := Vector3(_p.x - c.x, 0, _p.z - c.z)
	if off.length() > num("reach", 34.0):
		_v -= off.normalized() * dt * 6.0
	var ground: float = W.height_at(_p.x, _p.z) if W else 0.0
	_p.y = lerpf(_p.y, ground + float(d.cloud.get("h", 4.6)), 1.0 - exp(-dt * 1.5))
	_w = maxf(0.0, _w - dt)
	var k := clampf(_w / num("water", 80.0), 0.0, 1.0)
	_cloud.global_position = _p + Vector3(0, 0.12 * sin(B.time * 1.3), 0)
	_cloud.scale = Vector3.ONE * lerpf(0.62, 1.0, k)
	_cloud.rotation.y += dt * 0.12
	_veil.scale.y = maxf(0.2, (_p.y - ground) / 4.6) / _cloud.scale.y
	if _loop:
		_loop.set_pos(_p - Vector3(0, 3.0, 0))
	var i: int = _g.pour(_p, num("r", 2.6), dt)
	if i >= 0:
		var s: int = _g.state(i)
		if s != _seen[i]:
			_seen[i] = s
			if s == 1:
				B.sfx("chime", {"pos": _g.beds[i].at, "pitch": 0.9 + 0.12 * i, "vol": 0.9})
				B.burst("sparkle_hang", _g.beds[i].at + Vector3(0, 0.5, 0), {"scale": 0.9, "color": Color("#cfe6a8")})
			else:
				B.sfx("splash", {"pos": _g.beds[i].at, "vol": 0.6})
				miss()
			B.dirty()
	_keep -= dt
	if _keep <= 0.0:
		_keep = 3.0
		_store()
	var right := 0
	for j in _g.beds.size():
		right += int(_g.state(j) >= 1)
	if right >= _g.beds.size() or _w <= 0.0:
		_store()
		var n := [0, 0, 0]
		for j in _g.beds.size():
			n[_g.state(j)] += 1
		run.vars["dry"] = float(n[0])
		run.vars["right"] = float(n[1])
		run.vars["flood"] = float(n[2])
		return 1
	return 0


func _store() -> void:
	st["water"] = snappedf(_w, 0.1)
	st["at"] = Places.pack(_p)
	run.vars["wet"] = _g.wet.map(func(x): return snappedf(x, 0.1))


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast" or _p == Vector3.INF or not gust_hits(e, _p, 4.6, 26.0):
		return
	if not _on:
		_on = true
		_veil.visible = true
		var a = G.sys("audio")
		if a:
			_loop = a.loop("rain_loop", {"pos": _p, "vol": 0.7})
	var dir: Vector3 = e.dir
	_v = _v * 0.35 + Vector3(dir.x, 0, dir.z).normalized() * PUSH
	B.sfx("whoosh", {"pos": _p, "vol": 0.6, "pitch": 1.2})


func exit(_how: String) -> void:
	if _loop:
		_loop.stop(1.2)
	_loop = null


func targets() -> Array:
	return [place("cloud")] if not _on else []


func area() -> Dictionary:
	return {"p": place("cloud"), "r": 34.0} if _on else {}


func progress() -> String:
	if _g == null:
		return ""
	var n := 0
	for j in _g.beds.size():
		n += int(_g.state(j) >= 1)
	return B.tt("ui.water", {"n": n, "of": _g.beds.size(), "w": int(ceilf(_w / num("water", 80.0) * 100.0))})


func live() -> bool:
	return _on
