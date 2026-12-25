extends "res://systems/byways/objective.gd"
## herd — a flock into its fold before the rain: {mark: "fold_flock" (marks/flock.gd owns the animals), before = 330 (s; a
## front of the sky's own that comes sooner decides), cloud? (one of them is a little cloud: its variable), var, out? (the
## variable for how many are not)}.
## They go away from her: slowly from a slow step, all together from a gust, not at all when she stands. Close to the gate
## they find the way in by themselves. All in, or the first drops: done; var = how many are in.

const R_RUN := 9.5
const R_WALK := 7.0
const R_CALM := 4.6
var _f                          # the flock piece
var _left := 0.0
var _gust_t := 0.0
var _cloud: Node3D
var _cp := Vector3.INF
var _cv := Vector3.ZERO
var _cin := false
var _save_t := 0.0
var _bell := 2.0
var _told := false


func enter(_restore: bool) -> void:
	if not st.has("left"):
		var s := num("before", 330.0)
		var W = G.sys("weather")
		var c := place("pen")
		if W:
			for i in range(int(num("least", 150.0)), int(s), 10):
				if W.natural_rain(c.x, c.z, W._clock() + i) > 0.3:
					s = i
					break
		st["left"] = s
	_left = float(st.left)
	if d.has("cloud"):
		_cloud = Props.make("cloudlet")
		holder().add_child(_cloud)
		_cp = Places.at(d.cloud_at, run)
		_cloud.global_position = _cp


func _flock():
	if _f == null or not is_same(B.marks.piece(str(d.mark), "flock"), _f):
		_f = B.marks.piece(str(d.mark), "flock")
		if _f:
			_f.led = true
	return _f


func tick(dt: float, near: bool) -> int:
	_left = maxf(0.0, _left - dt)
	_save_t -= dt
	if _save_t <= 0.0:
		_save_t = 5.0
		st["left"] = snappedf(_left, 1.0)
	if _left <= 45.0 and not _told:
		_told = true
		B.sfx("rumble", {"vol": 0.6})
		if d.has("soon"):
			B.toast(str(d.soon), run)
	var f = _flock() if near else null
	if f and f.g:
		_drive(f, dt)
		if _cloud:
			_drift(f, dt)
		if f.count() >= f.inside.size() and (_cloud == null or _cin or _left < 1.0):
			return _end(f)
	if _left <= 0.0:
		var el = G.sys("elements")
		var c := place("pen")
		if el and not el.is_raining_at(c.x, c.z):
			el.add_rain(c.x, c.z, 130.0, 150.0)
		return _end(f)
	return 0


func _end(f) -> int:
	var n: int = f.count() if f else (run.vars.get("in", []) as Array).size()
	give(float(n))
	give(num("n", 9.0) - n, "out")
	if d.has("cloud"):
		run.vars[str(d.cloud)] = 1.0 if _cin else 0.0
	return 1


func _drive(f, dt: float) -> void:
	var P = pl()
	var r := R_CALM
	if P.on_broom:
		r = 14.0 if P.pos.y - G.sys("world").height_at(P.pos.x, P.pos.z) < 9.0 else 0.0
	elif P.speed > 6.2:
		r = R_RUN
	elif P.speed > 1.0:
		r = R_WALK
	_gust_t = maxf(0.0, _gust_t - dt)
	var L: Array = f.g.agents
	f.g.sx = P.pos.x
	f.g.sz = P.pos.z
	var mouth: Vector3 = f.gate(1.6)
	var near_one := 1e9
	for i in L.size():
		var a = L[i]
		if f.inside[i]:
			continue
		var away := Vector2(a.x - P.pos.x, a.z - P.pos.z)
		var dist := away.length()
		near_one = minf(near_one, dist)
		# who stands by it, who crowds it
		var mid := Vector2.ZERO
		var n := 0
		var push := Vector2.ZERO
		var stir := 0.0
		for j in L.size():
			if j == i or f.inside[j]:
				continue
			var q := Vector2(L[j].x - a.x, L[j].z - a.z)
			var ql := q.length()
			if ql < 13.0:
				mid += Vector2(L[j].x, L[j].z)
				n += 1
				stir = maxf(stir, L[j].want)
			if ql < 1.7 and ql > 0.01:
				push -= q / ql * (1.7 - ql)
		var m: Vector2 = f.measure(a.x, a.z)
		# to the mouth of the gate first; from there it looks in
		var at_door: bool = m.x < 1.5 and absf(m.y) < f.pen.half * 1.3
		var to_gate := Vector2(f.pen.c.x - a.x, f.pen.c.z - a.z) if at_door else Vector2(mouth.x - a.x, mouth.z - a.z)
		var want := 0.0
		var dir := Vector2.ZERO
		if r > 0.0 and dist < r:
			var k := 1.0 - dist / r
			dir = away / maxf(dist, 0.1) * (0.7 + k)
			want = lerpf(1.3, 3.8, k) * (1.0 if P.speed > 2.5 or P.on_broom else 0.6)
		elif stir > 0.9 and n > 0:
			want = stir * 0.8      # the one beside it goes, so it goes
		if want > 0.0:
			if n > 0:
				dir += (mid / n - Vector2(a.x, a.z)).normalized() * 0.42
			var gl := to_gate.length()
			if gl < 15.0 * slack() and absf(m.y) < 1.15:
				dir = dir * 0.45 + to_gate / maxf(gl, 0.1) * 1.3
		elif at_door:
			dir = to_gate.normalized()
			want = 0.9
		# in through the gap; anywhere else along the wall until there is one
		if m.x < 1.12 and absf(m.y) < f.pen.half * slack():
			f.put_in(i)
			run.vars["in"] = range(L.size()).filter(func(x): return f.inside[x])
			a.gx = f._rest[i].x
			a.gz = f._rest[i].z
			a.want = 2.0
			B.sfx("bell_small", {"pos": Vector3(a.x, a.y + 0.6, a.z), "vol": 0.6, "pitch": 0.9 + 0.05 * f.count()})
			B.dirty()
			continue
		if m.x < 1.16 and absf(m.y) >= f.pen.half * slack():
			var out := Vector2(a.x - f.pen.c.x, a.z - f.pen.c.z).normalized()
			var ease_out := (1.16 - m.x) * minf(4.0, dt * 60.0)
			a.x += out.x * ease_out
			a.z += out.y * ease_out
			dir += out + Vector2(-out.y, out.x) * signf(m.y) * 1.6      # along it, to the gate
			want = maxf(want, 1.0)
		dir += push
		if want > 0.0 and dir.length_squared() > 1e-4:
			dir = dir.normalized()
			a.gx = a.x + dir.x * 4.0
			a.gz = a.z + dir.y * 4.0
		a.want = maxf(want, a.want - dt * 1.6) if want < a.want else want
	_bell -= dt
	if _bell <= 0.0 and near_one < 30.0:
		_bell = randf_range(2.5, 6.0)
		B.sfx("bell_small", {"pos": P.pos + Vector3(randf_range(-9, 9), 0.5, randf_range(-9, 9)), "vol": 0.3, "pitch": randf_range(0.62, 0.8)})


## The tenth one: it keeps to the middle of the flock, is as shy as they are, and a gust blows it about.
func _drift(f, dt: float) -> void:
	var P = pl()
	var mid := Vector3.ZERO
	var n := 0
	for i in f.g.agents.size():
		if not f.inside[i]:
			mid += Vector3(f.g.agents[i].x, 0, f.g.agents[i].z)
			n += 1
	var goal: Vector3 = mid / n if n > 0 else f.gate(-3.0)
	var to := goal - Vector3(_cp.x, 0, _cp.z)
	to.y = 0.0
	var acc := to.limit_length(6.0) * 0.12
	var away := Vector3(_cp.x - P.pos.x, 0, _cp.z - P.pos.z)
	if away.length() < 6.5:
		acc += away.normalized() * (6.5 - away.length()) * 0.8
	_cv = (_cv + acc * dt) * (1.0 - minf(1.0, dt * 0.5))
	_cv = _cv.limit_length(7.0)
	_cp += _cv * dt
	var g: float = G.sys("world").height_at(_cp.x, _cp.z)
	_cp.y = lerpf(_cp.y, g + 1.15 + 0.12 * sin(B.time * 1.4), 1.0 - exp(-dt * 3.0))
	_cloud.global_position = _cp
	_cloud.scale = Vector3.ONE * (1.0 + 0.03 * sin(B.time * 2.0))
	var was := _cin
	_cin = f.measure(_cp.x, _cp.z).x < 0.95
	if _cin and not was:
		_cv *= 0.2
		B.sfx("bell_small", {"pos": _cp, "vol": 0.7, "pitch": 1.6})
		if d.has("cloud_in"):
			B.toast(str(d.cloud_in), run)


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast" or _f == null or _f.g == null:
		return
	var dir := (e.dir as Vector3) if e.get("dir") is Vector3 else Vector3.ZERO
	if _cloud and gust_hits(e, _cp, 4.0, 24.0):
		_cv += Vector3(dir.x, 0, dir.z).normalized() * 6.5
		B.sfx("whoosh", {"pos": _cp, "vol": 0.5, "pitch": 1.3})
	for i in _f.g.agents.size():
		var a = _f.g.agents[i]
		if not _f.inside[i] and gust_hits(e, Vector3(a.x, a.y + 0.6, a.z), 3.0, 20.0):
			a.gx = a.x + dir.x * 9.0
			a.gz = a.z + dir.z * 9.0
			a.want = 3.8


func exit(_how: String) -> void:
	if _f:
		_f.led = false
	_f = null


func targets() -> Array:
	return [place("pen")]


func area() -> Dictionary:
	return {"p": place("pen"), "r": num("r", 110.0)}


func progress() -> String:
	var n: int = _f.count() if _f else (run.vars.get("in", []) as Array).size()
	return B.tt("ui.herd", {"n": n, "of": int(num("n", 9.0)), "t": clock_text(_left)})


func live() -> bool:
	return true
