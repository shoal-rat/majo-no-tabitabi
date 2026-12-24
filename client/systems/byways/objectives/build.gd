extends "res://systems/byways/objective.gd"
## build — lay a way across a gap: {a: place, b: place (the two edges), pile: {place, face}, firm? (only a broad one will do),
## var}. The timber lies ready; she lifts it with the star thread and ties it as she likes. Whatever lies all the way from
## edge to edge, near their height, and keeps still for 1.5 s is a bridge; var = 1 when it is broad enough for a barrow (two
## beams, or boards across), 0 for a single beam. Then it is pegged down. The parts belong to the run and stay for the next
## node.

const Timber := preload("res://systems/byways/timber.gd")
const BROAD := 1.9             # rays (0.3 m apart) that must find timber at each step, on the average
var _t := 0.0
var _look := 0.0
var _have := 0.0
var _gap := 9.0
var _wide := 0.0
var _laid := false
var _mine: CraftPart           # what her thread held last


func enter(restore: bool) -> void:
	if run.things.is_empty() or (restore and not d.get("firm", false)):
		run.clear_things()
		Timber.pile(run, place("pile"), Places.yaw(d.pile, float(d.pile.get("face", 0.0))))


func tick(dt: float, near: bool) -> int:
	if not near:
		return 0
	_look -= dt
	if _look > 0.0:
		return 0
	_look = 0.5
	for q in run.things:
		if is_instance_valid(q) and q.held:
			Timber.unpeg(q)
			_mine = q
	_fish_out()
	var a := place("a")
	var b := place("b")
	_gap = Places.flat(a, b)
	if minf(flat_to(a), flat_to(b)) > 40.0:
		return 0
	var line := Timber.way(a, b)
	var got := 0
	var sum := 0.0
	for r in line:
		got += int(r.n > 0)
		sum += r.n
	_have = _gap * got / line.size()
	_wide = sum / line.size()
	var C = G.sys("craft")
	var whole: bool = got == line.size() and (_wide >= BROAD or not d.get("firm", false))
	if whole and not _laid:
		B.sfx("chime", {"pos": a.lerp(b, 0.5), "vol": 0.8})
	_laid = whole
	_t = _t + 0.5 if whole and (C == null or C.mode != "hold") else 0.0
	B.dirty()
	if _t >= 1.5:
		give(1.0 if _wide >= BROAD else 0.0)
		Timber.peg(run, a, b)
		return 1
	return 0


## A beam that rolled into the river comes back to the pile: she need not dive for it; what broke lies there anew. The one
## that slipped from her thread is a try that went wrong, whatever it took along.
func _fish_out() -> void:
	var p := place("pile")
	var slipped := false
	if run.things.any(func(q): return not is_instance_valid(q)):
		Timber.refill(run, p, Places.yaw(d.pile, float(d.pile.get("face", 0.0))))
	for q in run.things:
		if is_instance_valid(q) and not q.held and (q.global_position.y < p.y - 2.6 or Places.flat(q.global_position, p) > 45.0):
			q.global_position = p + Vector3(randf_range(-0.4, 0.4), 1.2, 0)
			q.global_basis = Basis(Vector3.UP, Places.yaw(d.pile, float(d.pile.get("face", 0.0))))
			q.linear_velocity = Vector3.ZERO
			q.angular_velocity = Vector3.ZERO
			B.sfx("splash", {"pos": q.global_position, "vol": 0.6})
			slipped = slipped or q == _mine
	if slipped:
		_mine = null
		miss()


func targets() -> Array:
	return [place("a").lerp(place("b"), 0.5)]


func progress() -> String:
	if _laid:
		return B.tt("ui.spanOk")
	if _have >= _gap - 0.05:
		return B.tt("ui.spanThin")
	return B.tt("ui.span", {"n": "%.1f" % _have, "m": "%.1f" % maxf(0.0, _gap - _have)})


func live() -> bool:
	return true
