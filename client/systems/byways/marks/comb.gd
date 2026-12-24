extends "res://systems/byways/marks/piece.gd"
## comb — a pane of comb on two legs with a bee on it that tells the way: {at, face, to: place, unit = 50 (m)}. Up on the comb
## means towards the sun: she runs at the angle the way makes with the sun's, and wags once for every `unit` metres. The
## sun moves on and the dance with it. A key takes her close enough to read it, a step takes her back; nobody dances at
## night. turn() and count() are the answer, `watched` the rounds she has seen from close by.

const West := preload("res://systems/byways/props_west.gd")
const Lens := preload("res://systems/byways/lens.gd")

var watched := 0
var close := false
var _n: Node3D
var _t := 0.0
var _wag := 0


func build() -> void:
	var at := Places.at(d.at)
	_n = add(Props.make("dance_comb"), at, float(d.get("face", 0.0)))
	hot(_n.to_global(Vector3(0, 1.0, 0.9)), "comb", _look, {"radius": 2.6, "priority": 5, "enabled": func(): return not close and awake() and B.can_talk()})
	hot(_n.to_global(Vector3(0, 1.0, 0.9)), "wait", func(): await B.rest_until(8.0), {"radius": 2.6, "enabled": func(): return not close and not awake() and B.can_talk()})


## The angle of her run from the vertical, clockwise as one looks at the comb.
func turn() -> float:
	var a := Places.at(d.at)
	var b := Places.at(d.to)
	var sun: Vector3 = G.sys("sky").sun_dir
	return wrapf(atan2(sun.x, sun.z) - atan2(b.x - a.x, b.z - a.z), -PI, PI)


func count() -> int:
	return maxi(1, roundi(Places.flat(Places.at(d.at), Places.at(d.to)) / float(d.get("unit", 50.0))))


static func awake() -> bool:
	return G.sys("sky").sun_dir.y > 0.06


func _look() -> void:
	if Lens.on(_n.to_global(Vector3(0.06, 1.66, 1.95)), _n.to_global(Vector3(0.0, 1.60, 0.0)), _n.to_global(Vector3(-1.12, 0.0, 0.78))):
		close = true
		_t = 0.0


func tick(dt: float) -> void:
	_t += dt
	if not awake():
		if close:
			_back()
		return
	var was := _wag
	_wag = West.set_dancer(_n, _t, turn(), count())
	if _wag != was and _wag > 0 and Places.flat(G.sys("player").pos, _n.global_position) < 9.0:
		B.sfx("wings", {"pos": _n.global_position + Vector3(0, 1.6, 0), "vol": 0.42 if close else 0.12, "pitch": 1.9})
	if close:
		if _wag == 0 and was > 0:
			watched += 1
		if not Lens.open() or Lens.asked(dt):
			_back()


func _back() -> void:
	close = false
	Lens.off()


func free_all() -> void:
	if close:
		_back()
	super()
