extends Control
## 气力 ring (web `src/ui/stamina.js`): twelve petals of ochre in a line of ink, beside her right shoulder showing her stamina. It appears only
## while the pool is not full or is being used and fades .9 s after it fills (.35 s). Winded, the petals turn crimson
## until it is full; nearly empty (< 22 %), they pulse. Reads ui.model.stamina() → {frac, show, tired | winded}.
## Placed each frame by projecting her shoulder (+1.45 m, +0.6 m swimming) and moving 46u right.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const HK = preload("res://ui/screens/hud/hk.gd")

const N := 12
const K := 34.0 / 40.0                   # svg viewBox 40 → 34u
const PT := Color("#ffcb52")
const WIND := Color("#ee6a66")
const P_DEAD := ["dead"]
const P_POS := ["pos"]
const P_STATE := ["state"]
const INK := Color(0.16, 0.10, 0.08)

var ui
var ring: Control
var polys: Array = []                     # 12 petals (rotated), design units round the centre
var rims: Array = []
var ops := PackedFloat32Array()
var on_a := 0.0
var full_t := 0.0
var wind := false
var wind_k := 0.0
var low := false
var _t := 0.0


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ops.resize(N)
	ops.fill(-1.0)
	# one petal: a pointed leaf from near the centre to the rim (M0,-6 C3.2,-9 3.2,-15 0,-18.5 C-3.2,-15 -3.2,-9 0,-6 Z)
	var leaf := PackedVector2Array()
	_bezier(leaf, Vector2(0, -6), Vector2(3.2, -9), Vector2(3.2, -15), Vector2(0, -18.5))
	_bezier(leaf, Vector2(0, -18.5), Vector2(-3.2, -15), Vector2(-3.2, -9), Vector2(0, -6))
	for i in N:
		var a := TAU * i / N
		var p := PackedVector2Array()
		for q in leaf:
			p.append(q.rotated(a) * K)
		p.remove_at(p.size() - 1)          # it closes on its first point
		polys.append(p)
		var rim := p.duplicate()
		rim.append(p[0])
		rims.append(rim)
	ring = U.drawer(self, Rect2(-21, -21, 42, 42), _draw_ring)
	ring.visible = false


static func _bezier(out: PackedVector2Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for i in 10:
		var t := i / 10.0
		var u := 1.0 - t
		out.append(a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t)


func update(rdt: float) -> void:
	_t += rdt
	var m = ui.model
	var d: Dictionary = m.stamina()
	var player = m.sys("player")
	var gallery: bool = m.sample.has("stamina")
	var dead: bool = m.prop(player, P_DEAD, false) == true
	var talking: bool = ui.get("talking") == true
	var play: bool = G.mode == "play" and (player != null or gallery) and not dead and not talking
	var k := clampf(float(d.get("frac", 1.0)), 0.0, 1.0)
	var busy: bool = k < 0.999 or d.get("show", false) == true or float(d.get("draining", 0.0)) > 0.05
	full_t = 0.0 if busy else full_t + rdt
	var show := play and full_t < 0.9
	var a := HK.tw(on_a, 1.0 if show else 0.0, 0.35, rdt)
	if a != on_a:
		on_a = a
		ring.modulate.a = a
		ring.visible = a > 0.0
	if not ring.visible:
		return
	var w: bool = d.get("tired", d.get("winded", false)) == true
	var dirty := false
	if w != wind:
		wind = w
	var wk := HK.tw(wind_k, 1.0 if wind else 0.0, 0.3, rdt)
	if wk != wind_k:
		wind_k = wk
		dirty = true
	low = not wind and k < 0.22
	ring.self_modulate.a = HK.pulse(_t, 0.5) if low else 1.0
	# petals fill in order round the ring; the last one fades with the fraction left
	for i in N:
		var o := roundf(clampf(k * N - i, 0.0, 1.0) * 20.0) / 20.0
		if o != ops[i]:
			ops[i] = o
			dirty = true
	if dirty:
		ring.queue_redraw()
	# beside her right shoulder in screen space
	var at = _shoulder(player, d)
	if at == null:
		return
	ring.position = (at as Vector2).round() - Vector2(21, 21)


func _shoulder(player, d: Dictionary):
	var cam := get_viewport().get_camera_3d()
	var pos = ui.model.prop(player, P_POS)
	if not (pos is Vector3) and player is Node3D:
		pos = player.global_position
	if cam == null or not (pos is Vector3):
		if ui.model.sample.has("stamina"):
			return Vector2(size.x * 0.5 + 46.0, size.y * 0.55)
		return null
	var swim: bool = ui.model.prop(player, P_STATE, "") == "swim"
	var wp: Vector3 = pos + Vector3(0, 0.6 if swim else 1.45, 0)
	var vv := cam.global_transform.affine_inverse() * wp
	if vv.z > -0.3:
		return null
	var vs := get_viewport().get_visible_rect().size
	var sp := cam.unproject_position(wp)
	return Vector2(sp.x / vs.x * size.x + 46.0, sp.y / vs.y * size.y)


func _draw_ring(ci: Control) -> void:
	ci.draw_set_transform(Vector2(21, 21), 0.0, Vector2.ONE)
	var col := PT.lerp(WIND, wind_k)
	for i in N:
		ci.draw_polyline(rims[i], T.a(INK, 0.38 + 0.42 * ops[i]), 2.6, true)
	for i in N:
		ci.draw_colored_polygon(polys[i], T.a(T.PARCH, 0.22))
		if ops[i] > 0.0:
			ci.draw_colored_polygon(polys[i], T.a(col, ops[i]))
			ci.draw_colored_polygon(polys[i], T.a(col.darkened(0.3), 0.3 * ops[i] * (i % 3) * 0.5))      # no two petals took the same paint
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
