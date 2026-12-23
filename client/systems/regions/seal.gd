extends RefCounted
## A seal out of the mesh kit (systems/regions/places/seal_rink.gd): body, head and fore flippers apart, so that a few
## transforms make it breathe, look about, clap and shuffle along. Origin on the ground under its belly, nose along +z.

const Kit := preload("res://systems/world/wonder_mesh.gd")
const Forms := preload("res://systems/regions/forms.gd")
const NECK := Vector3(0, 0.60, 0.74)
const COATS := [["aab4bd", "5f6b78"], ["c3b59c", "7c6a52"], ["8d99a6", "4a5563"], ["d2cdc0", "8f8672"], ["f3efe4", "e3dccb"]]

var node := Node3D.new()
var head := MeshInstance3D.new()
var fins: Array = []                 # the two fore flippers
var at := Vector2.ZERO
var home := Vector2.ZERO
var yaw := 0.0
var want_yaw := 0.0
var to := Vector2.INF                # where it is shuffling to
var clap := 0.0                      # s left
var pout := 0.0                      # s its face stays down
var size := 1.0
var _t := 0.0
var _look := Vector2.ZERO


func _init(coat: int, scale: float, place: Vector2, look: float, paint: Material) -> void:
	size = scale
	at = place
	home = place
	yaw = look
	want_yaw = look
	_t = coat * 1.7
	var trunk := MeshInstance3D.new()
	trunk.mesh = _body(coat)
	head.mesh = _head(coat)
	head.position = NECK
	node.add_child(trunk)
	node.add_child(head)
	for s in [-1.0, 1.0]:
		var f := MeshInstance3D.new()
		f.mesh = _flipper(coat, s)
		f.position = Vector3(s * 0.22, 0.20, 0.36)
		node.add_child(f)
		fins.append(f)
	for m: MeshInstance3D in [trunk, head, fins[0], fins[1]]:
		m.material_override = paint
		m.visibility_range_end = 170.0
	node.scale = Vector3.ONE * scale


static func _body(coat: int) -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 11 + coat
	var c := Color(COATS[coat][0])
	var dark := Color(COATS[coat][1])
	var line := PackedVector3Array([Vector3(0, 0.10, -1.00), Vector3(0, 0.13, -0.86), Vector3(0, 0.19, -0.62), Vector3(0, 0.25, -0.30), Vector3(0, 0.30, 0.04), Vector3(0, 0.34, 0.34), Vector3(0, 0.43, 0.58), Vector3(0, 0.55, 0.72), Vector3(0, 0.66, 0.78), Vector3(0, 0.72, 0.79)])
	var r := PackedVector2Array([Vector2(0.04, 0.03), Vector2(0.10, 0.08), Vector2(0.20, 0.16), Vector2(0.29, 0.23), Vector2(0.33, 0.28), Vector2(0.31, 0.29), Vector2(0.25, 0.24), Vector2(0.18, 0.18), Vector2(0.13, 0.12), Vector2(0.03, 0.03)])
	Forms.tube(k, line, r, [c, c, c, c, c.lightened(0.05), c.lightened(0.08), c.lightened(0.12), c.lightened(0.12)], 0, 14)
	k.bead(Vector3(0, 0.02, 0.10), 0.27, 0.10, c.lightened(0.35), 0)
	if coat != 4:                                   # freckles along the back
		for i in 22:
			var z: float = k.rng.randf_range(-0.72, 0.44)
			var a: float = k.rng.randf_range(-0.95, 0.95)
			var u := clampf((z + 1.0) / 1.4, 0.0, 1.0)
			var wide := lerpf(0.10, 0.325, sin(u * PI * 0.52))
			var top := lerpf(0.12, 0.33, u) + lerpf(0.08, 0.285, sin(u * PI * 0.52)) * cos(a)
			k.bead(Vector3(sin(a) * wide * 0.985, top - 0.004, z), k.rng.randf_range(0.016, 0.040), 0.018, dark.lerp(c, k.rng.randf() * 0.5), 0)
	for s in [-1.0, 1.0]:                           # the hind flippers, folded like a fan
		for q in 3:
			Forms.petal(k, Vector3(s * 0.02, 0.11, -0.97), Vector3(s * (0.06 + 0.075 * q), 0.07, -1.30 + 0.05 * q), 0.055, dark.lerp(c, 0.45))
	return k.build()


static func _head(coat: int) -> ArrayMesh:
	var k = Kit.new()
	var c := Color(COATS[coat][0]).lightened(0.10)
	var dark := Color(COATS[coat][1])
	Forms.tube(k, PackedVector3Array([Vector3(0, 0.05, -0.17), Vector3(0, 0.07, -0.11), Vector3(0, 0.085, 0.0), Vector3(0, 0.075, 0.11), Vector3(0, 0.050, 0.20), Vector3(0, 0.035, 0.27), Vector3(0, 0.03, 0.295)]),
		PackedVector2Array([Vector2(0.05, 0.05), Vector2(0.135, 0.125), Vector2(0.172, 0.158), Vector2(0.142, 0.132), Vector2(0.098, 0.085), Vector2(0.062, 0.050), Vector2(0.01, 0.01)]), [c], 0, 14)
	for s in [-1.0, 1.0]:
		k.bead(Vector3(s * 0.045, 0.018, 0.255), 0.052, 0.075, c.lightened(0.30), 0)              # the lips
		k.bead(Vector3(s * 0.098, 0.115, 0.128), 0.040, 0.088, Color("1b1f2a"), 0)                 # eyes, large and dark
		k.bead(Vector3(s * 0.094, 0.137, 0.160), 0.011, 0.022, Color("ffffff"), 0)
		k.bead(Vector3(s * 0.080, 0.188, 0.128), 0.020, 0.012, c.lightened(0.30), 0)
		for i in 4:
			var from := Vector3(s * 0.070, 0.022 + 0.012 * i, 0.272)
			k.beam(from, from + Vector3(s * (0.15 + 0.02 * i), -0.045 + 0.022 * i, 0.03), 0.005, Color("f6f3ea"), 0, 0.005)
	k.bead(Vector3(0, 0.052, 0.292), 0.026, 0.030, dark.darkened(0.45), 0)
	k.beam(Vector3(-0.03, -0.005, 0.300), Vector3(0.03, -0.005, 0.300), 0.007, dark.darkened(0.3), 0, 0.005)
	return k.build()


static func _flipper(coat: int, s: float) -> ArrayMesh:
	var k = Kit.new()
	var c := Color(COATS[coat][0]).lerp(Color(COATS[coat][1]), 0.40)
	Forms.tube(k, PackedVector3Array([Vector3(0, 0.02, 0), Vector3(s * 0.08, -0.05, 0.03), Vector3(s * 0.17, -0.13, 0.08), Vector3(s * 0.27, -0.175, 0.15), Vector3(s * 0.33, -0.185, 0.20)]),
		PackedVector2Array([Vector2(0.06, 0.05), Vector2(0.085, 0.035), Vector2(0.095, 0.026), Vector2(0.075, 0.018), Vector2(0.015, 0.008)]), [c], 0, 8)
	return k.build()


## look: what its head follows. y: the ice under it.
func live(dt: float, y: float, look: Vector2) -> void:
	_t += dt
	var hop := 0.0
	if to != Vector2.INF:
		var d := to - at
		if d.length() < 0.06:
			to = Vector2.INF
		else:
			var step := minf(d.length(), 1.15 * dt * (0.6 + 0.7 * absf(sin(_t * 5.0))))
			at += d.normalized() * step
			want_yaw = atan2(d.x, d.y)
			hop = absf(sin(_t * 5.0))
	yaw += clampf(angle_difference(yaw, want_yaw), -2.6 * dt, 2.6 * dt)
	clap = maxf(0.0, clap - dt)
	pout = maxf(0.0, pout - dt)
	node.transform = Transform3D((Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.10 * hop - (0.16 if clap > 0.0 else 0.0))).scaled(Vector3(1.0 + 0.012 * sin(_t * 1.6), 1.0 + 0.02 * sin(_t * 1.6) + 0.05 * hop, 1.0 - 0.05 * hop) * size), Vector3(at.x, y + 0.05 * hop, at.y))
	var l := look - at
	var turn := clampf(angle_difference(yaw, atan2(l.x, l.y)), -1.15, 1.15) if l.length_squared() > 0.04 else 0.0
	_look = _look.lerp(Vector2(turn, 0.62 if pout > 0.0 else 0.06 * sin(_t * 0.7) - (0.30 if clap > 0.0 else 0.0)), 1.0 - exp(-5.0 * dt))
	head.transform = Transform3D(Basis(Vector3.UP, _look.x) * Basis(Vector3.RIGHT, _look.y), NECK)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var beat := (0.5 + 0.5 * sin(_t * 17.0)) if clap > 0.0 else 0.0
		var lift := 1.0 if clap > 0.0 else 0.0
		fins[i].rotation = Vector3(-0.9 * lift, s * (0.9 * beat - 0.2) * lift, s * (0.35 * lift - 0.10 * hop))
