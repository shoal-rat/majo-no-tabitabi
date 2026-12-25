extends "res://systems/byways/objective.gd"
## carry — a train of lit paper lanterns on a string behind her, on foot or on the broom: {to: {place, r}, n, grip = 8
## (m/s of air past a flame before it gutters), rain? (drain per second), gusts: [{at, dir: [x, z], r, every, for, s}],
## var}. A flame that has gone out lets its lantern slip the string and drift off. Slow down, wait out a gust, or hold up
## the guard: behind it a flame feels next to nothing. All gone = failed; set down in the circle = done, var = how many.

const LINK := 0.72
const DRAIN := 0.05            # per second and m/s over the grip
const MEND := 0.07
const DRIFT := 14.0            # s a lost lantern is seen floating away
const LEAP := 8.0              # m in one frame: she was set down elsewhere (a respawn, a ferry), nothing blew

var _p := PackedVector3Array()     # where each hangs (0 = the end of her broom)
var _from := Vector3.ZERO          # her end of the string a frame ago
var _v := PackedVector3Array()
var _nodes: Array = []
var _lost: Array = []              # {node, t}
var _light
var _winds: Array = []             # {def, at, t, field}
var _note := 0.0


func enter(_restore: bool) -> void:
	if not (st.get("f") is Array):
		var f := []
		f.resize(int(num("n", 6.0)))
		f.fill(1.0)
		st["f"] = f
	var a := _anchor()
	_from = a
	for i in st.f.size():
		var n: Node3D = Props.lantern()
		holder().add_child(n)
		_nodes.append(n)
		_p.append(a + Vector3(0, -0.2, 0) * i)
		_v.append(Vector3.ZERO)
		n.visible = float(st.f[i]) > 0.0
		n.global_position = _p[i]
	for g in d.get("gusts", []):
		_winds.append({"d": g, "at": Places.at(g.at, run), "t": -float(g.get("phase", 0.0)), "field": null})


func _anchor() -> Vector3:
	var P = pl()
	var back := Vector3(-sin(P.yaw), 0.0, -cos(P.yaw))
	return P.visual_pos + (back * 1.15 + Vector3(0, 0.55, 0) if P.on_broom else back * 0.45 + Vector3(0, 1.45, 0))


func alive() -> int:
	var n := 0
	for f in st.f:
		n += int(float(f) > 0.0)
	return n


func tick(dt: float, near: bool) -> int:
	_blow(dt)
	_drift(dt)
	if not near:
		return 0
	var P = pl()
	var el = G.sys("elements")
	var W = G.sys("world")
	var wet: bool = el != null and el.is_raining_at(P.pos.x, P.pos.z)
	var prev := _anchor()
	if _from.distance_to(prev) > LEAP:
		for i in _p.size():
			_p[i] += prev - _from
			_v[i] = Vector3.ZERO
	_from = prev
	var grip := num("grip", 8.0) * slack()
	var worst := 1.0
	for i in _nodes.size():
		var f := float(st.f[i])
		if f <= 0.0:
			continue
		# a light thing on a string: it hangs a little, trails with the air, never stretches the string
		var air: Vector3 = el.wind_at(_p[i]) if el else Vector3.ZERO
		_v[i] += ((air * 0.6 - _v[i]) * 2.2 + Vector3(0, -2.6, 0)) * dt
		var q := _p[i] + _v[i] * dt
		var off := q - prev
		if off.length() > LINK:
			q = prev + off.normalized() * LINK
		var floor_y: float = (W.height_at(q.x, q.z) if W else 0.0) + 0.42
		q.y = maxf(q.y, floor_y)
		var moved := (q - _p[i]) / maxf(dt, 0.001)
		_v[i] = _v[i].lerp(moved, 0.6).limit_length(40.0)
		_p[i] = q
		var past := (moved - air).length()
		var drain := maxf(0.0, past - grip) * DRAIN + (num("rain", 0.2) if wet else 0.0)
		if P.guarding:
			drain *= 0.12
		f = clampf(f - drain * dt + (MEND * dt if drain <= 0.0 else 0.0), 0.0, 1.0)
		st.f[i] = f
		worst = minf(worst, f)
		var n: Node3D = _nodes[i]
		n.global_position = q
		n.rotation = Vector3(clampf(-_v[i].z * 0.05, -0.6, 0.6), n.rotation.y, clampf(_v[i].x * 0.05, -0.6, 0.6))
		Props.set_flame(n, f, B.time * 1.3 + i * 2.1)
		if f <= 0.0:
			_slip(i)
		prev = q
	_shine(prev, worst)
	var left := alive()
	if left == 0:
		return -1
	var to := place("to")
	if flat_to(to) < float(d.to.get("r", 6.0)) and absf(P.pos.y - to.y) < 7.0 and P.speed < 3.0:
		give(float(left))
		return 1
	return 0


func _slip(i: int) -> void:
	var n: Node3D = _nodes[i]
	_lost.append({"node": n, "t": 0.0, "v": _v[i]})
	Props.set_flame(n, 0.12, 0.0)
	B.sfx("lantern_out", {"pos": _p[i], "vol": 0.9})
	miss()
	store("f", st.f)
	give(float(alive()))
	B.dirty()


## A lost one rises, turning, and goes with the wind until it is too far to see.
func _drift(dt: float) -> void:
	for i in range(_lost.size() - 1, -1, -1):
		var l: Dictionary = _lost[i]
		l.t += dt
		l.v = (l.v as Vector3).lerp(Vector3(2.2, 1.5, 1.1), 1.0 - exp(-dt * 0.9))
		l.node.global_position += l.v * dt
		l.node.rotation.y += dt * 0.8
		if l.t > DRIFT:
			l.node.visible = false
			_lost.remove_at(i)


## The gust gaps: a breath first (leaves), then the blow, then quiet again.
func _blow(dt: float) -> void:
	var el = G.sys("elements")
	for w in _winds:
		var g: Dictionary = w.d
		w.t += dt
		if flat_to(w.at) > 110.0:
			continue
		var dir := Vector3(float(g.dir[0]), 0.0, float(g.dir[1])).normalized()
		var r := float(g.get("r", 14.0))
		if w.t > float(g.every) - 1.4 and not w.get("told", false):
			w["told"] = true
			B.burst("leaves", w.at + Vector3(0, 1.6, 0) - dir * r * 0.5, {"scale": 1.4})
			B.sfx("gust", {"pos": w.at, "vol": 0.8, "pitch": 0.8})
		if w.t > float(g.every):
			w.t = 0.0
			w["told"] = false
			if el:
				el.add_wind({"kind": "gust", "pos": w.at + Vector3(0, 1.5, 0), "dir": dir, "radius": r, "strength": float(g.get("s", 24.0)),
					"duration": float(g.get("for", 2.8))})
			for i in 3:
				B.burst("leaves", w.at + dir * (i - 1.0) * r * 0.45 + Vector3(0, 1.0 + i * 0.5, 0), {"scale": 1.6})


func _shine(at: Vector3, worst: float) -> void:
	var fx = G.sys("fx")
	if _light == null and fx:
		_light = fx.light(at, Color("#ffb45e"), 1.8, 9.0)
	if _light:
		_light.pos = _anchor().lerp(at, 0.5)
		_light.energy = 2.2 * lerpf(0.45, 1.0, worst)


func on_event(name: String, _e: Dictionary) -> void:
	if name == "player:damaged":
		for i in range(st.f.size() - 1, -1, -1):
			if float(st.f[i]) > 0.0:
				st.f[i] = maxf(0.01, float(st.f[i]) - 0.4)
				return


func exit(_how: String) -> void:
	if _light:
		_light.remove()
	_light = null


func targets() -> Array:
	return [place("to")]


func along() -> Array:
	return [here()]


func progress() -> String:
	return count_text(alive(), st.f.size())


func live() -> bool:
	return true
