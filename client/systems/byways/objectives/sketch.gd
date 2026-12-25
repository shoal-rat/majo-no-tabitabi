extends "res://systems/byways/objective.gd"
## sketch — draw something as it stands: {target: place, dist: [6, 60], from?: {place, r} (the side it is drawn from),
## frame = 11 (degrees off the middle of her view), when?: cond, hold = 1.6 s of standing still}. A pencil frame closes
## round the view while she holds it; then the page is torn off (systems/byways/easel.gd) and the drawing is what she saw.

const Cond := preload("res://systems/byways/cond.gd")
const Easel := preload("res://systems/byways/easel.gd")
var _t := 0.0
var _ease_frame                 # easel.gd while she is close to it
var _look := 0.0


func tick(dt: float, near: bool) -> int:
	var at := place("target")
	var there: bool = near and G.mode == "play" and flat_to(at) < float(d.dist[1]) * 1.1 \
		and (not d.has("from") or flat_to(place("from")) < float(d.from.get("r", 12.0)) * slack())
	if not there:
		_t = 0.0
		_drop()
		return 0
	if _ease_frame == null:
		_ease_frame = Easel.new()
		B.root.add_child(_ease_frame)
	var P = pl()
	var off := _aim(at)
	var gap: float = P.pos.distance_to(at)
	var good: bool = off < num("frame", 11.0) * slack() and gap >= float(d.dist[0]) and gap <= float(d.dist[1]) and P.speed < 1.2 \
		and Cond.test(d.get("when", {}), run) and _clear(at)
	_t = minf(num("hold", 1.6), _t + dt) if good else maxf(0.0, _t - dt * 1.5)
	_ease_frame.show_state(clampf(1.0 - off / 40.0, 0.0, 1.0), _t / num("hold", 1.6))
	if good:
		_look -= dt
		if _look <= 0.0:
			_look = 0.42
			B.sfx("paper", {"vol": 0.35, "pitch": randf_range(1.5, 1.9)})
	if _t >= num("hold", 1.6):
		_ease_frame.take(B.fill(G.t(str(d.caption)), run.vars) if d.has("caption") else "")
		_ease_frame = null
		B.sfx("book_open", {"vol": 0.7})
		return 1
	return 0


## Degrees between the middle of her view and the thing.
func _aim(at: Vector3) -> float:
	var c := G.camera as Camera3D
	if c == null or not c.is_inside_tree():
		return 180.0
	var v := at - c.global_position
	return rad_to_deg((-c.global_basis.z).angle_to(v)) if v.length_squared() > 0.01 else 0.0


func _clear(at: Vector3) -> bool:
	var C = G.sys("combat")
	var c := G.camera as Camera3D
	return C == null or c == null or C.solid_fraction(c.global_position, at - c.global_position) > 0.85


func _drop() -> void:
	if _ease_frame:
		_ease_frame.fold()
	_ease_frame = null


func exit(_how: String) -> void:
	_drop()


func targets() -> Array:
	return [place("from") if d.has("from") else place("target")]


func progress() -> String:
	return "%d%%" % int(_t / num("hold", 1.6) * 100.0) if _t > 0.05 else ""


func live() -> bool:
	return _t > 0.05
