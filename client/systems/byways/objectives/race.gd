extends "res://systems/byways/objective.gd"
## race — through the rings before somebody else is: {start: place (they wait there), gates: [place, …], r = 5, prop (who
## she flies against) | rider (somebody on a broom, rider.gd), v = 14 (their speed, m/s), learn? (a variable: how often she has come first
## before; each time makes them 4 % faster, at most 16 %), mount = 16 (m from the start: on her broom there the count begins),
## var? ("first" | "second"), secs? (a variable: her time)}. Rings count in their order. Nobody loses: whoever comes in
## second hears about it. Far ahead the other one looks back, far behind it stops being polite; up a tower nobody is
## quicker than a broom climbs.

const Beasts := preload("res://systems/byways/props_beasts.gd")
const Rider := preload("res://systems/byways/rider.gd")
const LEARN := 0.04
const LEARN_MAX := 4.0
const COUNT := 3.0             # s from "ready" to "go"
const LEAD := 26.0             # m in front of her at which the other one eases off
const CLIMB := 7.0             # m/s: the most the other one gains in height (her own broom does 9 at its best)
const IDLE := 45.0             # s after the other is home until it is over anyway

var _gates: Array = []         # {p, dir, node, k}
var _node: Node3D
var _way: Curve3D
var _bp := Vector3.INF
var _v := 14.0                 # the other's speed
var _s := 0.0                  # the other's metres along the way
var _marks: PackedFloat32Array = []   # metres along the way at each ring
var _i := 0                    # her next ring
var _t := -1.0                 # -1 waiting, then the count, then her time (from COUNT on)
var _home := -1.0              # when the other came in
var _was := Vector3.INF
var _near := false
var _beat := 0
var _shown := false            # she has seen where the first ring hangs


## The other one's way: from the start through all rings, rounded at each.
static func course(pts: Array) -> Curve3D:
	var way := Curve3D.new()
	for j in pts.size():
		var h: Vector3 = (pts[mini(j + 1, pts.size() - 1)] - pts[maxi(j - 1, 0)]) / 6.0
		way.add_point(pts[j], -h, h)
	return way


func enter(_restore: bool) -> void:
	_bp = place("start")
	var pts: Array = [_bp]
	for g in d.gates:
		pts.append(Places.at(g, run))
	_way = course(pts)
	for j in range(1, pts.size()):
		var node: Node3D = Props.make("note_ring")
		holder().add_child(node)
		node.global_position = pts[j]
		var dir: Vector3 = ((pts[mini(j + 1, pts.size() - 1)] - pts[j - 1]) as Vector3).normalized()
		node.look_at(pts[j] + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		node.scale = Vector3.ONE * num("r", 5.0) / 3.0
		Props.set_note(node, 0.0)
		_gates.append({"p": pts[j], "dir": dir, "node": node, "k": 0.0})
		_marks.append(_way.get_closest_offset(pts[j]))
	_node = Rider.make(d.rider) if d.has("rider") else Props.make(str(d.prop))
	holder().add_child(_node)
	_node.global_position = _bp
	_v = num("v", 14.0) * (1.0 + LEARN * minf(LEARN_MAX, float(run.vars.get(str(d.get("learn", "")), 0.0))))
	_sit(0.0)


func _bird() -> bool:
	return _node.has_node("WingL")


func _sit(dt: float) -> void:
	var her := here()
	if d.has("rider"):
		_node.wait(_bp, her, dt)
		return
	_node.rotation = Vector3(0.0, lerp_angle(_node.rotation.y, atan2(her.x - _bp.x, her.z - _bp.z), 1.0 - exp(-dt * 4.0)), 0.0)
	if _bird():
		Beasts.set_bird(_node, 0.0, true)
		# it bows
		_node.rotation.x = 0.55 * maxf(0.0, sin(B.time * 2.3)) if _t < 0.0 else 0.0


func tick(dt: float, near: bool) -> int:
	if _i >= _gates.size():
		return 1
	if not near:
		if _home >= 0.0:
			return _late()
		if _t >= 0.0:
			_again()
		return 0
	var P = pl()
	_light(dt)
	if _t < 0.0:
		_sit(dt)
		if P.on_broom and P.pos.distance_to(_bp) < num("mount", 16.0):
			_t = 0.0
			_beat = 0
		return 0
	_t += dt
	if _t < COUNT:
		_sit(dt)
		if not _shown and P.speed < 5.0:
			_show(P.pos, dt)
		if int(_t) >= _beat:
			_beat += 1
			B.sfx("bell_small", {"pos": _bp, "vol": 0.8, "pitch": 0.9})
		if P.pos.distance_to(_bp) > num("mount", 16.0) * 2.0:
			_again()
		return 0
	if _beat < 9:
		_beat = 9
		_was = P.pos
		B.sfx("race_ring", {"vol": 0.9, "pitch": 1.2})
	_fly(dt)
	_pass(P.pos)
	if _i >= _gates.size():
		give("second" if _home >= 0.0 else "first")
		give(roundf((_t - COUNT) * 10.0) / 10.0, "secs")
		return 1
	if _home >= 0.0 and _t - _home > IDLE:
		return _late()
	return 0


func _late() -> int:
	give("second")
	give(0.0, "secs")
	return 1


## While the bell counts and she hovers there, her eyes go to the first ring once.
func _show(from: Vector3, dt: float) -> void:
	var cam = G.sys("camera")
	var to: Vector3 = _gates[0].p - from
	var yaw := atan2(-to.x, -to.z)
	if cam:
		cam.yaw = lerp_angle(cam.yaw, yaw, 1.0 - exp(-dt * 6.0))
	_shown = cam == null or absf(angle_difference(cam.yaw, yaw)) < 0.05


## Back to the start: she has flown off before it began, or in the middle of it.
func _again() -> void:
	_t = -1.0
	_shown = false
	_i = 0
	_s = 0.0
	_home = -1.0
	_bp = place("start")
	_node.global_position = _bp
	for g in _gates:
		(g.node as Node3D).visible = true
	miss()


## The other one along its way: a wave in the flight, its eyes on her when it is far ahead.
func _fly(dt: float) -> void:
	var all := _way.get_baked_length()
	if _s >= all:
		_sit(dt)
		return
	var hers: float = _marks[_i - 1] if _i > 0 else 0.0
	if _i < _gates.size():
		var a: float = _marks[_i - 1] if _i > 0 else 0.0
		var leg := maxf(1.0, _marks[_i] - a)
		hers = a + leg * clampf(1.0 - here().distance_to(_gates[_i].p) / leg, 0.0, 1.0)
	var lead := _s - hers
	var rise := (_way.sample_baked(minf(_s + 2.0, all), true).y - _way.sample_baked(_s, true).y) * 0.5
	var v0 := minf(_v, CLIMB / rise) if rise > 0.2 else _v
	_s += v0 / slack() * dt * (0.78 if lead > LEAD else (1.10 if lead < -LEAD else 1.0))
	var p := _way.sample_baked(minf(_s, all), true)
	p.y += 0.5 * sin(B.time * 3.1)
	var v := p - _bp
	_bp = p
	if d.has("rider"):
		_node.fly(p, v / maxf(dt, 1e-4), dt)
	_node.global_position = p
	if v.length_squared() > 1e-6 and not d.has("rider"):
		_node.rotation = Vector3(-atan2(v.y, Vector2(v.x, v.z).length()) * 0.6, atan2(v.x, v.z), 0.35 * sin(B.time * 1.7))
	if _bird():
		Beasts.set_bird(_node, 0.15 + 0.75 * sin(B.time * 17.0) * (0.35 if sin(B.time * 0.9) > 0.55 else 1.0))
	if _s >= all:
		_home = _t
		B.sfx("chime", {"pos": _bp, "vol": 0.9, "pitch": 1.3})


func _pass(now: Vector3) -> void:
	var a := _was + Vector3(0, 0.9, 0)
	var b := now + Vector3(0, 0.9, 0)
	_was = now
	var g: Dictionary = _gates[_i]
	var r := num("r", 5.0) * slack()
	var q := Geometry3D.get_closest_point_to_segment(g.p, a, b)
	if q.distance_to(g.p) < r:
		B.sfx("race_ring", {"pos": g.p, "vol": 0.9, "pitch": 0.9 + 0.05 * _i})
		B.burst("sparkle_hang", g.p, {"scale": 1.8, "color": Color("#bfe2ff")})
		(g.node as Node3D).visible = false
		_i += 1
		_near = false
		return
	var gap := now.distance_to(g.p)
	if gap < r * 2.6:
		_near = true
	elif _near and gap > r * 5.0:
		_near = false
		miss()


## The ring that is next stands bright, the one after it half awake.
func _light(dt: float) -> void:
	for j in range(_i, _gates.size()):
		var g: Dictionary = _gates[j]
		var want := 0.94 + 0.06 * sin(B.time * 4.0) if j == _i else (0.42 if j == _i + 1 else 0.10)
		if absf(g.k - want) > 0.004:
			g.k = lerpf(g.k, want, 1.0 - exp(-dt * 6.0))
			Props.set_note(g.node, g.k)
		(g.node as Node3D).rotate_object_local(Vector3.FORWARD, dt * (0.5 if j == _i else 0.15))


func targets() -> Array:
	if _t < COUNT:
		return [place("start")]
	return [_gates[_i].p] if _i < _gates.size() else []


func progress() -> String:
	return count_text(_i, _gates.size()) if _t >= COUNT else ""


func live() -> bool:
	return _t >= 0.0
