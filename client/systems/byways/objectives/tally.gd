extends "res://systems/byways/objective.gd"
## tally — count somebody's flock for him: {mark: "fold_flock", log (where the hurdle lies in the fold), steps: [1, 2, -1,
## "c", …] (how many go over at once; -1: one goes back; "c": the little cloud), cloud_at, at (where he stands), r}. One by
## one they jump, each with its bell. Counting makes sleepy: the lids come down, and she rubs her eyes (interact). Eyes
## shut, she has lost count, and they all go over again, the other way. How many there were is asked by the talk after it.

const LIDS := """shader_type canvas_item;
uniform float shut = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float open = mix(1.55, -0.12, shut) * (1.0 - 0.34 * p.x * p.x * shut);
	float k = smoothstep(open - 0.30, open + 0.04, abs(p.y + 0.10 * shut));
	COLOR = vec4(0.05, 0.035, 0.075, k * smoothstep(0.02, 0.22, shut) * 0.985);
}"""
const HOP := 0.72              # m over the log
const TIRED := 0.022           # drowsiness per second …
const JUMP := 0.095            # … and per sheep
const NAP := 2.2               # s her eyes stay shut

var _f
var _log: Vector3
var _u: Vector3                # the way over the log, from the first side to the second
var _jobs: Array = []          # {i, dir, z, phase}
var _step := 0
var _next := 3.0
var _sleep := 0.0
var _nap := 0.0
var _on := false
var _mat: ShaderMaterial
var _cloud: Node3D
var _cloud_t := -1.0
var _side := 1.0               # the side they are going to
var _over: Array = []


func enter(_restore: bool) -> void:
	_log = place("log")
	var yaw := Places.yaw(d.log)
	_u = Vector3(cos(yaw), 0.0, -sin(yaw))
	var h: Node3D = Props.make("hurdle")
	holder().add_child(h)
	h.global_position = _log
	h.rotation.y = yaw
	var lids := CanvasLayer.new()
	lids.layer = -4
	holder().add_child(lids)
	var c := ColorRect.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = LIDS
	c.material = _mat
	lids.add_child(c)
	hot(func(_out): return here() + Vector3(0, 1.1, 0), "rub", _rub, {"priority": 9, "enabled": func(): return not over and _on and _nap <= 0.0 and _sleep > 0.42})


func _rub() -> void:
	_sleep = maxf(0.0, _sleep - 0.75)
	B.sfx("cloth_rustle", {"vol": 0.5, "pitch": 1.3})


func _flock() -> void:
	_f = B.marks.piece(str(d.mark), "flock")
	if _f == null or _f.g == null:
		_f = null
		return
	_f.led = true
	_f.busy = true
	for i in _f.inside.size():
		_f.put_in(i)
		var a = _f.g.agents[i]
		if _f.measure(a.x, a.z).x > 1.0:       # one that never came through the gate is not left out of the count
			var in_there: Vector3 = _f.pen_point(-_side * 0.5, 0.0)
			a.x = in_there.x
			a.z = in_there.z
	_over.resize(_f.inside.size())
	_over.fill(false)
	for i in _over.size():
		_to_place(i, -_side)


## Its place in the waiting half of the fold (side -1 or 1 of the log).
func _to_place(i: int, side: float) -> void:
	var a = _f.g.agents[i]
	var p: Vector3 = _f.pen_point(side * (0.40 + 0.17 * (i % 3)), -0.44 + 0.40 * (i / 3))
	a.gx = p.x
	a.gz = p.z
	a.want = 1.5


func tick(dt: float, near: bool) -> int:
	if not near:
		return 0
	if _f == null or not is_same(B.marks.piece(str(d.mark), "flock"), _f):
		_flock()
		if _f == null:
			return 1 if G.sys("life") == null else 0
	var here_now := flat_to(place("at")) < num("r", 9.0)
	_on = here_now
	_walk()
	_hop()
	_lids(dt)
	if _cloud_t >= 0.0:
		_drift(dt)
	if not here_now or _nap > 0.0:
		return 0
	_next -= dt
	if _next > 0.0 or _jobs.size() > 0 or (_cloud_t >= 0.0 and _cloud_t < 1.0):
		return 0
	var steps: Array = d.steps
	if _step >= steps.size():
		return 1
	_send(steps[_step])
	_step += 1
	_next = [1.0, 0.45, 1.5, 0.8, 1.9][_step % 5]
	return 0


func _send(what) -> void:
	if what is String:
		_cloud_t = 0.0
		if _cloud == null:
			_cloud = Props.make("cloudlet")
			holder().add_child(_cloud)
		return
	var n := absi(int(what))
	var dir := _side * signf(float(what))
	for i in _over.size():
		if n > 0 and _over[i] == (dir != _side) and not _jobs.any(func(j): return j.i == i):
			n -= 1
			_jobs.append({"i": i, "dir": dir, "z": 0.62 * (n * 2 - (absi(int(what)) - 1)), "run": false})


## Up to the log at a walk, over it at a run.
func _walk() -> void:
	var v := Vector3(-_u.z, 0.0, _u.x)
	for k in range(_jobs.size() - 1, -1, -1):
		var j: Dictionary = _jobs[k]
		var a = _f.g.agents[j.i]
		var way: float = ((a.x - _log.x) * _u.x + (a.z - _log.z) * _u.z) * float(j.dir)
		var start: Vector3 = _log + _u * float(j.dir) * -2.5 + v * float(j.z)
		if not j.run:
			a.gx = start.x
			a.gz = start.z
			a.want = 1.9
			j.run = Vector2(a.x - start.x, a.z - start.z).length() < 0.5
		else:
			var land: Vector3 = _log + _u * float(j.dir) * 4.0 + v * float(j.z)
			a.gx = land.x
			a.gz = land.z
			a.want = 3.1
			if way > 0.0 and not j.has("rung"):
				j["rung"] = true
				_ring(j.i, a, float(j.dir) != _side)
			if way > 1.7:
				_over[j.i] = float(j.dir) == _side
				_to_place(j.i, float(j.dir))
				_jobs.remove_at(k)
	for i in _over.size():
		var a = _f.g.agents[i]
		if a.want > 0.05 and Vector2(a.gx - a.x, a.gz - a.z).length() < 0.4:
			a.want = 0.0


func _ring(i: int, a, back: bool) -> void:
	B.sfx("bell_small", {"pos": Vector3(a.x, a.y + 0.8, a.z), "vol": 0.8, "pitch": 0.72 if back else 0.88 + 0.045 * (i * 5 % 7)})
	B.burst("leaves", Vector3(a.x, a.y + 0.1, a.z), {"scale": 0.4})
	_sleep += JUMP / slack()


## Whatever crosses the log is in the air over it.
func _hop() -> void:
	for a in _f.g.agents:
		var x: float = absf((a.x - _log.x) * _u.x + (a.z - _log.z) * _u.z)
		var z: float = absf((a.z - _log.z) * _u.x - (a.x - _log.x) * _u.z)
		a.lift = HOP * sqrt(maxf(0.0, 1.0 - x * x / 1.9)) if z < 1.9 else 0.0


func _lids(dt: float) -> void:
	if _nap > 0.0:
		_nap -= dt
		_sleep = 1.0 if _nap > 0.5 else 0.25
		if _nap <= 0.0:
			_again()
	elif _on and (_step > 0):
		_sleep += dt * TIRED / slack()
		if _sleep >= 1.0:
			_nap = NAP
			B.sfx("canopy", {"vol": 0.35, "pitch": 0.7})
			miss()
	else:
		_sleep = maxf(0.0, _sleep - dt * 0.5)
	var shut := smoothstep(0.36, 1.0, _sleep)
	_mat.set_shader_parameter("shut", clampf(shut + (0.05 * sin(B.time * 2.6) if shut > 0.05 and shut < 0.95 else 0.0), 0.0, 1.0))


## She lost count: whoever is not over yet goes over unseen, and all of them come back the way they went.
func _again() -> void:
	_jobs.clear()
	_step = 0
	_cloud_t = -1.0
	_next = 3.0
	_side = -_side
	for i in _over.size():
		_over[i] = false
		_to_place(i, -_side)
	if d.has("nod"):
		B.toast(str(d.nod), run)


## The cloud: over the log like the others, only slower and without a bell.
func _drift(dt: float) -> void:
	var was := _cloud_t
	_cloud_t = minf(1.0, _cloud_t + dt / 3.4)
	var x := lerpf(-5.0, 3.6, _cloud_t) * _side
	_cloud.global_position = _log + _u * x + Vector3(0, 1.15 + 0.9 * exp(-x * x / 3.0) + 0.08 * sin(B.time * 1.6), 0)
	_cloud.scale = Vector3.ONE * smoothstep(0.0, 0.12, _cloud_t)
	if was < 0.58 and _cloud_t >= 0.58:
		B.sfx("whoosh", {"pos": _cloud.global_position, "vol": 0.4, "pitch": 1.5})
		_sleep += JUMP / slack()


func exit(_how: String) -> void:
	if _f and _f.g:
		_f.led = false
		_f.busy = false
		for a in _f.g.agents:
			a.lift = 0.0
	_f = null


func targets() -> Array:
	return [place("at")]


func live() -> bool:
	return true
