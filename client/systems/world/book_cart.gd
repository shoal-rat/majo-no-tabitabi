extends "res://systems/world/atelier_mesh.gd"
## Both book carts share the binding. The parked one already has closed
## blocks and two black wheels in the bake. Keep their original footprint.
const VOLUME := 19
const OPEN := 20
const TURN := 21
const CLOTH := [Color("ac4245"), Color("2e6888"), Color("edaf44"), Color("427560"), Color("743953")]
const EDGE := Color("ffdf84")
const LINEN := Color("f5dbb3")
const OXIDE := Color("472839")
const WALNUT := Color("904f32")


func binding(at: Vector3, size: Vector3, dye: Color) -> void:
	var dx := R * (size.x * 0.5)
	var dy := U * (size.y * 0.5)
	var dz := F * (size.z * 0.5)
	block(at, size, dye)
	# Inset paper edges between projecting covers. The spine bows
	# out between the two boards and has real, raised binding bands.
	var top := at + dy + U * 0.0016
	var x := dx * 0.79
	var z := dz * 0.954
	face(top - x - z, top - x + z, top + x + z, top + x - z, LINEN)
	var end := at - dz - F * 0.0016
	face(end + x - dy, end - x - dy, end - x + dy, end + x + dy, LINEN)
	var low := at + dz - dy
	for j in 4:
		var s := 0.5 * j - 1.0
		var t := s + 0.5
		var a := low + dx * s + F * (0.002 + 0.011 * (1.0 - s * s))
		var b := low + dx * t + F * (0.002 + 0.011 * (1.0 - t * t))
		face(a, b, b + dy * 2, a + dy * 2, dye, VOLUME, 0.0, 1.0)
		for k in [0.173, 0.802]:
			var shift: Vector3 = dy * k * 2.0 + F * 0.002
			var p := a + shift
			var q := b + shift
			face(p, q, q + U * 0.0075, p + U * 0.0075, EDGE)
	var mark := at + dz + dy * 0.167 + F * 0.015
	face(mark - x * 0.74, mark - U * 0.036, mark + x * 0.74, mark + U * 0.036, EDGE)
	face(mark - x * 0.41 + F * 0.001, mark - U * 0.019 + F * 0.001, mark + x * 0.41 + F * 0.001,
		mark + U * 0.019 + F * 0.001, dye)


func _rack(w: float, top: float, reach: float) -> void:
	var rail := Vector3(0, top, reach)
	for s: float in [-1.0, 1.0]:
		var p := rail + R * (w * s)
		block(p + U * 0.035, Vector3(0.097, 0.235, 0.033), IRON)
		block(p, Vector3(0.104, 0.021, 0.038), GILT)
		block(p + U * 0.162, Vector3(0.097, 0.019, 0.046), GILT)
		var pull := p - U * 0.038 + F * 0.018
		hoop(pull, 0.045, 0.007, GILT, Basis(R, PI / 2.0), 9)
		beam(p - F * (2.0 * reach + 0.01), p, 0.024, GILT)
	block(rail - U * 0.036, Vector3(2.0 * w + 0.02, 0.076, 0.016), IRON)
	block(rail - U * 0.017, Vector3(2.0 * w - 0.048, 0.009, 0.026), EDGE)


func flying() -> ArrayMesh:
	block(Vector3(0, 0.042, 0), Vector3(1, 0.084, 0.56), WALNUT)
	for s: float in [-1.0, 1.0]:
		block(R * (0.5 * s) + U * 0.173, Vector3(0.068, 0.263, 0.56), WALNUT)
		block(R * (0.5 * s) + U * 0.308, Vector3(0.082, 0.023, 0.572), GILT)
	_rack(0.49, 0.072, 0.286)
	for i in 8:
		var height := 0.22 + (i % 3) * 0.06
		var z := 0.027 * sin(i * 13.54)
		binding(Vector3(-0.402 + i * 0.114, 0.084 + 0.5 * height, z),
			Vector3(0.097, height, 0.325 + z), CLOTH[i % 5])
	_ledger()
	return build()


func _ledger() -> void:
	var spine := U * 0.473
	for s: float in [-1.0, 1.0]:
		var frame := Basis(F, s * 0.183)
		var p := spine + frame.x * 0.114 * s
		block(p, Vector3(0.238, 0.012, 0.306), CLOTH[0], frame, OPEN)
		block(p + frame.y * 0.022, Vector3(0.218, 0.034, 0.284), LINEN, frame, OPEN)
		for i in 5:
			var q := p + frame.y * 0.041 + frame.z * (i - 2) * 0.033
			block(q, Vector3(0.139 - i * 0.006, 0.002, 0.008), OXIDE, frame, OPEN)
	block(spine, Vector3(0.022, 0.069, 0.33), CLOTH[1], Basis.IDENTITY, OPEN)
	# A turning leaf pivots about the sewn fold, with a wandering free edge.
	for i in 4:
		var x := 0.052 * i
		var a := Vector3(x, 0.523 + 0.031 * sin(x * 12.4), 0)
		var b := Vector3(x + 0.052, 0.523 + 0.031 * sin((x + 0.052) * 12.4), 0)
		var long := F * 0.134
		face(a - long, a + long, b + long, b - long, CREAM, TURN)
		face(a + long, a - long, b - long, b + long, CREAM, TURN)

func parked() -> ArrayMesh:
	for i in 7:
		var height := 0.205 + 0.05 * (i % 3)
		binding(Vector3(-0.38 + i * 0.12, 0.519 + height * 0.5, 0),
			Vector3(0.096, height, 0.327), CLOTH[i % 5])
	_rack(0.447, 0.52, 0.256)
	# Turned hubs, a transverse axle at each end, and the two rear wheels
	# hidden under the sill. The black front rims belong to the bake.
	for side: float in [-1.0, 1.0]:
		var axle := Vector3(side * 0.375, 0.2, 0)
		block(axle + U * 0.118, Vector3(0.077, 0.289, 0.326), WALNUT, Basis.IDENTITY, 9)
		beam(axle - F * 0.303, axle + F * 0.312, 0.078, IRON)
		block(axle + U * 0.237, Vector3(0.142, 0.062, 0.482), OAK)
		var wheel := axle + F * 0.317
		var hub := Basis(R, PI / 2.0)
		lathe(axle - F * 0.183, PackedVector2Array([Vector2(0.001, -0.026), Vector2(0.193, -0.026),
			Vector2(0.193, 0.026), Vector2(0.001, 0.026)]), IRON, 10, BASE, hub)
		hoop(wheel, 0.156, 0.016, ROPE, hub, 12)
		for j in 4:
			var ray := Vector3(cos(j * PI / 4.0), sin(j * PI / 4.0), 0) * 0.162
			beam(wheel - ray, wheel + ray, 0.019, WALNUT)
		lathe(wheel, PackedVector2Array([Vector2(0.055, 0), Vector2(0.046, 0.029),
			Vector2(0.001, 0.031)]), GILT, 8, BRASS, hub)
	return build()
