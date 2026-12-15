extends "res://systems/world/atelier_mesh.gd"
## A single letter at reading height. The painted birds, the wax and
## the two folds in the paper are part of the relief.
const FIR := 9
const LAC := Color("294862")
const SEA := Color("247892")
const PEACOCK := Color("48c9bf")
const BLUE := Color("499cea")
const ASH := Color("bc754e")
const EDGING := Color("ffd074")
const MILK := Color("fff0c8")
const STAMP := Color("b52947")
const NIGHT := Color("3f3444")


static func contact(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.set_meta("climb", false)
	parent.add_child(body)
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = center
	body.add_child(shape)


func bounds(board: Node3D) -> void:
	contact(board, Vector3(0, 1.53, 0.083), Vector3(1.97, 1.32, 0.182))


func button(p: Vector3, r: float, c: Color, gild := BRASS) -> void:
	lathe(p, PackedVector2Array([Vector2(r, 0), Vector2(r, r * 0.24), Vector2(r * 0.82, r * 0.38),
			Vector2(0.0003, r * 0.4)]), c, 12 if r > 0.022 else 7, gild, Basis(R, PI * 0.5))


func mount() -> void:
	block(Vector3(0, 1.594, 0.018), Vector3(1.858, 1.242, 0.111), NIGHT)
	for i in 11:
		var x := (i - 5) * 0.167
		block(Vector3(x, 1.59, 0.087), Vector3(0.165, 1.12, 0.047), OAK.lerp(ASH, 0.53 + 0.31 * sin(i * 7.6)), Basis.IDENTITY, FIR)
	for side: float in [-1.0, 1.0]:
		var x := side * 0.929
		block(Vector3(x, 1.547, 0.091), Vector3(0.135, 1.355, 0.129), DARK, Basis.IDENTITY, FIR)
		block(Vector3(x, 1.546, 0.154), Vector3(0.098, 1.311, 0.023), SEA)
		block(Vector3(x * 0.936, 1.585, 0.147), Vector3(0.016, 1.193, 0.023), GILT, Basis.IDENTITY, BRASS)
		for h in [0.96, 2.158]:
			var pin := Vector3(x, h, 0.176)
			block(pin, Vector3(0.127, 0.127, 0.026), EDGING, Basis(F, PI / 4.0), BRASS)
			button(pin + F * 0.016, 0.051, LAC)
			button(pin + F * 0.035, 0.028, EDGING)
		for h in [-1.0, 1.0]:
			var corner := Vector3(side * 0.853, 1.58 + h * 0.541, 0.127)
			var dx: Vector3 = R * side
			var dy: Vector3 = U * h
			face(corner, corner - dx * 0.243, corner - (dx + dy) * 0.069, corner - dy * 0.241, LAC)
			beam(corner - dx * 0.126 - dy * 0.018, corner - dy * 0.132 - dx * 0.02, 0.017, EDGING, BRASS)
			button(corner - (dx + dy) * 0.04, 0.021, EDGING)
		for h in [1.314, 1.86]:
			button(Vector3(side * 0.793, h, 0.11), 0.013, ROPE)
		# A short folded bracket beneath each overhanging end.
		beam(Vector3(x, 1.897, 0.127), Vector3(x, 2.081, 0.347), 0.035, LAC)
		block(Vector3(0, 1.548 + side * 0.596, 0.096), Vector3(2.045, 0.119, 0.146), LAC)
		block(Vector3(0, 1.548 + side * 0.531, 0.14), Vector3(1.831, 0.018, 0.038), EDGING, Basis.IDENTITY, BRASS)
	block(Vector3(0, 0.872, 0.116), Vector3(2.068, 0.043, 0.235), ASH, Basis.IDENTITY, FIR)
	block(Vector3(0, 2.158, 0.19), Vector3(2.227, 0.059, 0.414), NIGHT, Basis(R, 0.38))
	for i in 17:
		var x := (i - 8) * 0.129
		block(Vector3(x, 2.209, 0.207), Vector3(0.126, 0.052, 0.464), SEA.lerp(PEACOCK, 0.27 + 0.13 * sin(i * 2.3)), Basis(R, 0.38), BRASS)
		block(Vector3(x, 2.115, 0.419), Vector3(0.128, 0.035, 0.043), EDGING, Basis(R, 0.38), BRASS)
	# A travelling star in a metal bezel, visible at grazing angles.
	var crest := Vector3(0, 2.118, 0.423)
	button(crest, 0.169, LAC)
	hoop(crest + F * 0.069, 0.14, 0.011, EDGING, Basis(R, PI * 0.5), 24)
	star(crest + F * 0.075, 0.118, EDGING)
	for s: float in [-1.0,1.0]:
		for i in 3:
			var p := crest + Vector3(0.116 * s, 0.017 - i * 0.046, 0.027)
			var span := R * s * (0.248 - i * 0.057)
			face(p, p + span + U * 0.024, p + span * 0.81 - U * 0.015, p - U * 0.046, EDGING if i != 1 else CREAM, BRASS)
		var q := Vector3(0.616 * s, 1.584, 0.125)
		var a := -s * 0.19
		block(q, Vector3(0.323, 0.521, 0.012), LAC, Basis(F, a))
		block(q + F * 0.009, Vector3(0.277, 0.476, 0.011), SEA, Basis(F, a))
		star(q + F * 0.018, 0.095, EDGING)
		button(q + Vector3(s * 0.04, 0.217, 0.017), 0.019, GILT)
		for i in 3:
			block(q - U * (0.127 + i * 0.025) + F * 0.02 - R * s * 0.026, Vector3(0.154 - i * 0.026, 0.01, 0.003), CREAM, Basis(F,a))


func star(p: Vector3, r: float, c: Color) -> void:
	for i in 4:
		var a := PI * 0.5 * i
		var l := Vector3(sin(a), cos(a), 0) * r
		var d := l.cross(F)
		face(p, p + (l + d) * 0.216, p + l, p + (l - d) * 0.216, c, BRASS)


func _print(p: Vector3, w: float, a: float, color: Color) -> void:
	var d := Basis(F, a).scaled(Vector3.ONE * w)
	var long := d.y
	var wide := d.x
	for s: float in [-1.0, 1.0]:
		var x := wide * s
		face(p, p + long * 0.24 + x * 0.42, p + long * 0.14 + x, p - long * 0.041 + x * 0.53, color)
		face(p + long * 0.127, p - long * 0.21 + x * 0.17, p - long * 0.5 + x * 0.28, p - long * 0.29, color)
		face(p + x * 0.067 - long * 0.181, p - long * 0.101, p + x * 0.63 + long * 0.031, p + x * 0.53 - long * 0.062, color)
	face(p - wide * 0.113, p + long * 0.319, p + wide * 0.123, p - long * 0.187, color)


func sheet(reply: bool) -> void:
	var mid := Vector3(0, 1.596, 0.145)
	# Let both edges curl away from the pinned surface. The central
	# rectangle stays flat beneath the ink and the wax.
	block(mid - U * 0.02, Vector3(0.804, 0.767, 0.008), MILK)
	for s: float in [-1.0, 1.0]:
		block(mid + Vector3(0.356 * s, -0.012, 0.006), Vector3(0.008, 0.688, 0.002), ASH)
		var a := mid + U * (0.385 * s - 0.02)
		for j in 6:
			var b := a + U * (s * (0.017 - j * 0.002)) + F * (0.003 + j * 0.004)
			face(a - R * 0.402, a + R * 0.402, b + R * 0.402, b - R * 0.402, MILK.lerp(ROPE, 0.14 + 0.041 * j))
			a = b
		block(mid + Vector3(0, 0.321 * s - 0.015, 0.006), Vector3(0.742, 0.007, 0.003), ASH)
		button(mid + Vector3(0.353 * s, 0.321, 0.006), 0.018, GILT)
		star(mid + Vector3(s * 0.277, 0.19, 0.012), 0.046, ASH)
	var ink := mid + Vector3(0, 0.156, 0.012)
	if reply:
		button(mid + Vector3(0, 0.022, 0.005), 0.26, Color("ffcc7f"), BASE)
		_print(ink + Vector3(-0.09, -0.01, 0.108), 0.238, 0.35, LAC)
		_print(ink + Vector3(0.094, -0.214, 0.109), 0.222, 0.21, SEA)
	else:
		_print(ink, 0.214, -0.147, SEA)
		for i in 5:
			for j in 2:
				var p := mid + Vector3(-0.205 + 0.233 * j, -0.038 - i * 0.045, 0.008)
				var run := 0.186 + 0.029 * sin(i + j * 7.88)
				beam(p - R * 0.096, p + R * (run - 0.096) + U * 0.006, 0.01, OAK)
	var stamp := mid + Vector3(0.219, -0.25, 0.006)
	for s: float in [-1.0, 1.0]:
		block(stamp + Vector3(s * 0.036, -0.079, 0.003), Vector3(0.051, 0.156, 0.007), STAMP, Basis(F, 0.32 * s))
	button(stamp + F * 0.008, 0.071, STAMP, BASE)
	hoop(stamp + F * 0.041, 0.047, 0.0055, ROPE, Basis(R, PI * 0.5))
	star(stamp + F * 0.043, 0.031, EDGING)


func package() -> void:
	var p := Vector3(0, 1.004, 0.212)
	block(p, Vector3(0.901, 0.161, 0.068), ASH, Basis.IDENTITY, FIR)
	block(p + U * 0.084, Vector3(0.917, 0.018, 0.094), ROPE, Basis.IDENTITY, FIR)
	for s: float in [-1.0, 1.0]:
		block(p + R * (0.29 * s), Vector3(0.033, 0.215, 0.102), BLUE)
		var end := p + Vector3(0.305 * s, 0.14, 0.002)
		button(end, 0.026, GILT)
		swag(end, p + R * (0.283 * s) + F * 0.057, 0.027, 0.012, BLUE)
		star(p + Vector3(0.42 * s, 0, 0.036), 0.032, EDGING)
	star(p + F * 0.036, 0.063, MILK)
