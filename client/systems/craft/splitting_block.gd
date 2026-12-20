extends "res://systems/world/atelier_mesh.gd"
## Non-grabbable scenery for the first work site. One surface and one
## short compound collider. Keep the centre clear for moving assemblies.
const HEART := Color("e1a75e")
const SAP := Color("ffdb91")
const BARK := Color("724538")


func stand(parent: Node3D, at: Vector3, world) -> StaticBody3D:
	var base := at + Vector3(2.84, 0, -0.83)
	base.y = world.height_at(base.x, base.z)
	var stump := StaticBody3D.new()
	stump.name = "SplittingBlock"
	stump.collision_mask = 0
	stump.set_meta("surface", "wood")
	stump.set_meta("climb", false)
	parent.add_child(stump)
	stump.global_position = base
	_section()
	var wood := CylinderShape3D.new()
	wood.radius = 0.365
	wood.height = 0.57
	_solid(stump, wood, U * 0.185)
	_hatchet(stump)
	_chips(base, world)
	var view := MeshInstance3D.new()
	view.mesh = build()
	view.material_override = world.details.material()
	view.visibility_range_end = 72.0
	view.visibility_range_end_margin = 7.0
	stump.add_child(view)
	return stump


static func _solid(body: StaticBody3D, cut: Shape3D, p: Vector3, frame := Basis.IDENTITY) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = cut
	collider.transform = Transform3D(frame, p)
	body.add_child(collider)


func _section() -> void:
	# Leave occasional ridges of split bark proud of the cut.
	for i in 28:
		var a := TAU * i / 28.0
		var b := TAU * (i + 1) / 28.0
		var d := radial(a)
		var e := radial(b)
		var p := U * 0.465 + d * (0.36 + 0.012 * sin(7.0 * a))
		var q := U * 0.465 + e * (0.36 + 0.012 * sin(7.0 * b))
		var u := d * (0.43 + 0.027 * sin(5.0 * a)) - U * 0.18
		var v := e * (0.43 + 0.027 * sin(5.0 * b)) - U * 0.18
		var shade := BARK.lerp(Color("b76942"), 0.42 + 0.35 * cos(11.0 * a))
		gradient(u, v, q, p, shade.darkened(0.35), shade)
		if i % 3 != 1:
			var cut := u.lerp(p, 0.73 + 0.2 * sin(4.0 * a))
			face(u, u.lerp(v, 0.36) + d * 0.02, cut + d * 0.012, cut, shade.darkened(0.18))
		face(p, q, U * 0.465 + e * 0.315, U * 0.465 + d * 0.315, BARK)
	var cap := U * 0.465
	lathe(cap, PackedVector2Array([Vector2(0.32, 0), Vector2(0.306, 0.006), Vector2(0, 0.006)]), SAP, 28)
	# Off-centre growth rings and a few thin radial checks.
	for j in 6:
		for i in 27:
			var a := TAU * i / 27.0
			var b := a + TAU / 27.0
			var radius := 0.054 + 0.042 * j
			var x := cap + Vector3(-0.02, 0.007, 0.015)
			var p := x + radial(a) * (radius + 0.005 * sin(5 * a))
			var q := x + radial(b) * (radius + 0.005 * sin(5 * b))
			face(p, q, q - radial(b) * 0.009, p - radial(a) * 0.009, HEART)
	for angle in [0.28, 2.45, 4.1]:
		var d := radial(angle)
		beam(cap + d * 0.17 + U * 0.008, cap + d * 0.325 + U * 0.008, 0.007, BARK)


func _hatchet(stump: StaticBody3D) -> void:
	var head := Vector3(-0.1, 0.51, 0.07)
	var butt := head + Vector3(0.39, 0.35, -0.065)
	var axis := axis_basis(head.direction_to(butt))
	var end := (head + butt) / 2.0
	var h := head.distance_to(butt)
	lathe(head, PackedVector2Array([Vector2(0.023, -0.05), Vector2(0.032, 0.01), Vector2(0.021, 0.2),
		Vector2(0.031, h - 0.055), Vector2(0.036, h - 0.01), Vector2(0.03, h), Vector2(0, h)]), HEART, 10, BASE, axis)
	for i in 8:
		hoop(butt - axis.y * (0.044 + 0.014 * i), 0.028, 0.008, DARK if i < 7 else GILT, axis, 10)
	var blade := Basis(F, -0.59)
	block(head, Vector3(0.083, 0.151, 0.076), IRON, blade)
	block(head - blade.y * 0.084, Vector3(0.175, 0.075, 0.043), SLATE, blade)
	block(head - blade.y * 0.124, Vector3(0.184, 0.02, 0.029), Color("bdd5da"), blade, BRASS)
	var grip := BoxShape3D.new()
	grip.size = Vector3(0.083, h + 0.07, 0.083)
	_solid(stump, grip, end, axis)


func _chips(base: Vector3, world) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 98753
	for i in 176:
		var dir := radial(rng.randf() * TAU)
		var dist := rng.randf_range(0.40, 1.03)
		var p := dir * dist
		if i % 3 == 0:
			p += Vector3(-2.61, 0, 0.70) + dir * 0.9
		var x := base.x + p.x
		var z := base.z + p.z
		p.y = world.terrain_top_at(x, z) - base.y + 0.012
		var frame := axis_basis(world.ground_normal(x, z)) * Basis(U, rng.randf() * TAU)
		var a := frame.x * rng.randf_range(0.019, 0.081)
		var b := frame.z * rng.randf_range(0.005, 0.021)
		var tip := p + a + U * rng.randf_range(0.0, 0.019)
		var hue: Color = [SAP, BARK, HEART, OAK][i % 4]
		face(p - a - b, p - a + b, tip + b * 0.38, tip - b * 0.68, hue)
		face(tip - b * 0.68, tip + b * 0.38, tip + b * 0.38 - U * 0.014, tip - b * 0.68 - U * 0.014, hue.darkened(0.24))
