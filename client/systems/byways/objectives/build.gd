extends "res://systems/byways/objective.gd"
## build — lay a way across a gap: {a: place, b: place (the two edges), pile: {place, face}, width = 0.5}. The timber lies ready;
## she lifts it with the star thread and ties it as she likes. Whatever covers the whole line from edge to edge, close to
## its height, and lies still for 1.5 s is a bridge. The parts belong to the run and stay for the next node.

const Timber := preload("res://systems/byways/timber.gd")
const STEP := 0.4
var _t := 0.0
var _look := 0.0
var _have := 0.0
var _gap := 1.0
var _best := 0.0


func enter(restore: bool) -> void:
	var p := place("pile")
	if run.things.is_empty() or restore:
		run.clear_things()
		Timber.pile(run, p, Places.yaw(d.pile, float(d.pile.get("face", 0.0))))


func tick(dt: float, near: bool) -> int:
	if not near:
		return 0
	_look -= dt
	if _look > 0.0:
		return 0
	_look = 0.25
	var a := place("a")
	var b := place("b")
	_gap = Places.flat(a, b)
	var side := (b - a).cross(Vector3.UP).normalized() * num("width", 0.5) * 0.5
	var n := int(_gap / STEP)
	var got := 0
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		var ok := 0
		for s in [-1.0, 1.0]:
			var hit := Timber.top(p.x + side.x * s, p.z + side.z * s, p.y)
			ok += int(not hit.is_empty() and hit.body is CraftPart and hit.body.linear_velocity.length() < 0.35)
		got += int(ok > 0)
	_have = _gap * got / maxf(1.0, n - 1.0)
	var C = G.sys("craft")
	var busy: bool = C != null and C.mode == "hold"
	_t = _t + 0.25 if got >= n - 1 and not busy else 0.0
	if _have > _best + 0.8:
		_best = _have
		B.dirty()
	# a beam that rolled into the river comes back to the pile, she need not dive for it
	for q in run.things:
		if is_instance_valid(q) and q.global_position.y < a.y - 3.2 and q.linear_velocity.length() < 3.0 and not q.held:
			q.global_position = place("pile") + Vector3(randf_range(-0.4, 0.4), 1.0, 0)
			q.linear_velocity = Vector3.ZERO
			q.angular_velocity = Vector3.ZERO
			miss()
	return 1 if _t >= 1.5 else 0


func targets() -> Array:
	return [place("a").lerp(place("b"), 0.5)]


func progress() -> String:
	if _have >= _gap - 0.05:
		return B.tt("ui.spanOk")
	return B.tt("ui.span", {"n": "%.1f" % _have, "m": "%.1f" % maxf(0.0, _gap - _have)})


func live() -> bool:
	return true
