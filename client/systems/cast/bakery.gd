extends "res://systems/world/atelier_mesh.gd"
## The corner shop on the way to the inn. The window, carrier, and supper
## have independent lifetimes. Price the collision by furniture, never by
## the number of wicker strands or scores on a roll.
const WALNUT := Color("774938")
const HONEY := Color("d18a4d")
const CLAY := Color("c24742")
const PALE := Color("ffedbc")
const COPPER := Color("eba35e")
const BLUE := Color("337886")
const INK := Color("344053")
const FIR := 9
const PITCH := 0.303
const AWNING_CENTER := Vector3(0, 2.71, 0.95)
const AWNING_SIZE := Vector3(3.28, 0.066, 1.48)
const TOP := 0.862
const RUN := 1.87
const FRONT := Vector3(0, TOP, RUN * 0.5 + 0.27)
const STOOL := 0.477
const SEAT := Vector3(0, STOOL, 0)
const SUPPER := Vector3(0.795, 0.775, 0)


static func _body(parent: Node3D, moving := false) -> StaticBody3D:
	var b: StaticBody3D
	if moving:
		var carry := AnimatableBody3D.new()
		carry.sync_to_physics = false
		b = carry
	else:
		b = StaticBody3D.new()
	b.set_meta("climb", false)
	parent.add_child(b)
	return b


static func _box(b: StaticBody3D, c: Vector3, size: Vector3, tilt := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var s := CollisionShape3D.new()
	s.shape = shape
	s.position = c
	s.rotation.x = tilt
	b.add_child(s)


static func _round(b: StaticBody3D, c: Vector3, r: float, h: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = h
	var s := CollisionShape3D.new()
	s.shape = shape
	s.position = c
	b.add_child(s)


static func shop_bounds(parent: Node3D) -> void:
	var b := _body(parent)
	_box(b, FRONT - U * (TOP * 0.5), Vector3(1.26, TOP, RUN))
	_box(b, AWNING_CENTER, AWNING_SIZE, PITCH)
	for side in [-1.0, 1.0]:
		_box(b, Vector3(side * 1.49, 1.48, 0.41), Vector3(0.12, 2.96, 0.12))
		_round(b, Vector3(side * 1.47, 0.25, 0.83), 0.275, 0.5)


static func tray_bounds(parent: Node3D) -> void:
	var b := _body(parent, true)
	for side in [-1.0, 1.0]:
		_round(b, R * (0.282 * side) + U * 0.185, 0.27, 0.37)


static func seat_bounds(parent: Node3D) -> void:
	var b := _body(parent)
	_box(b, SEAT * 0.5, Vector3(0.46, STOOL, 0.56))
	_box(b, SUPPER - U * 0.385, Vector3(0.74, 0.77, 1.12))


## A gently flattened loaf, toasted along the shoulder. The split in
## the crust follows the actual dome, with a second, paler inner lip.
func _bun(p: Vector3, size: Vector3, yaw: float, tint: Color, cuts: int) -> void:
	var frame := Basis(U, yaw)
	var first := _p.size()
	const N := 12
	for j in 7:
		var phi := -1.51 + 3.08 * j / 6.0
		var col := tint.lerp(Color("9e4c29"), 0.70 * (1.0 - smoothstep(-0.95, 0.08, sin(phi))))
		col = col.lerp(Color("ffce79"), 0.54 * smoothstep(0.4, 1.0, sin(phi)))
		for i in N:
			var q := radial(i * TAU / N) * cos(phi) + U * sin(phi)
			point(p + frame * (q * size), frame * (q / size).normalized(), col, BASE, 0.0)
			if j > 0:
				var a := first + (j - 1) * N + i
				var b := first + (j - 1) * N + (i + 1) % N
				_tri.append_array(PackedInt32Array([a,a+N,b+N, a,b+N,b]))
	for k in cuts:
		var x := (k - (cuts - 1) * 0.5) * 1.24 / cuts
		var prev := PackedVector3Array()
		for j in 7:
			var t := (j - 3.0) / 3.0
			var w := 0.006 + 0.119 * (1.0 - t * t)
			var line := PackedVector3Array()
			for offset in [-w, -w * 0.36, w]:
				var c: float = x + offset + t * 0.217
				var d := t * 0.73
				var h := sqrt(maxf(0.0, 1.0 - c * c - d * d))
				line.append(p + frame * (Vector3(c, h + 0.016, d) * size))
			if j:
				face(prev[0], line[0], line[1], prev[1], HONEY.lightened(0.27))
				face(prev[1], line[1], line[2], prev[2], PALE)
			prev = line


func _willow(c: Vector3) -> void:
	lathe(c, PackedVector2Array([Vector2(0.01, 0), Vector2(0.18, 0), Vector2(0.244, 0.10),
		Vector2(0.271, 0.197), Vector2(0.254, 0.205), Vector2(0.008, 0.137)]), Color("a96838"), 22)
	for j in 18:
		var v := radial(j * TAU / 18.0)
		var rib := c + v * 0.183
		cord(PackedVector3Array([rib, c + v * 0.247 + U * 0.095, c + v * 0.274 + U * 0.198]),
			0.009, Color("f5bd6f"), BASE, 4)
	# Weavers go to opposite sides of the uprights in alternate courses.
	for j in 5:
		var path := PackedVector3Array()
		var h := 0.033 + j * 0.034
		var r := 0.18 + minf(h, 0.10) * 0.64 + maxf(h - 0.10, 0) * 0.28
		for i in 37:
			var a := i * TAU / 36.0
			path.append(c + radial(a) * (r + 0.006 + 0.009 * cos(a * 9.0 + j * PI)) + U * h)
		cord(path, 0.011, Color("e4a058") if j % 2 else Color("ffc779"), BASE, 4)
	hoop(c + U * 0.198, 0.265, 0.017, Color("fbb863"), Basis.IDENTITY, 24, BASE)
	hoop(c + U * 0.012, 0.186, 0.012, HONEY, Basis.IDENTITY, 17, BASE)


func rolls() -> void:
	# Two baskets share a low serving board. One end has a palm grip.
	block(Vector3.ZERO, Vector3(1.11, 0.028, 0.55), HONEY, Basis.IDENTITY, FIR)
	for side in [-1.0, 1.0]:
		var basket := Vector3(side * 0.282, 0.013, 0)
		_willow(basket)
		for j in 4:
			var q := radial(0.54 + j * PI * 0.5)
			var at := basket + q * 0.149 + U * (0.214 + 0.007 * j)
			if side < 0:
				_bun(at, Vector3(0.108, 0.081, 0.092), 0.5 + j * 1.61, Color("e69649"), 2)
			else:
				_bun(at, Vector3(0.13, 0.072, 0.083), 0.54 + j * PI * 0.5, Color("bb6931"), 3)
		_bun(basket + U * 0.303, Vector3(0.164, 0.083, 0.097), 0.62 * side, Color("d77b36"), 3)
	for s in [-1.0, 1.0]:
		beam(Vector3(0.54, 0.012, 0.19 * s), Vector3(0.649, 0.094, 0.19 * s), 0.029, WALNUT)
	beam(Vector3(0.649, 0.094, -0.20), Vector3(0.649, 0.094, 0.20), 0.027, COPPER, BRASS)
	for s in [-1, 1]:
		bead(Vector3(0.649, 0.094, s * 0.2), 0.023, 0.023, COPPER, BRASS)


func _sign() -> void:
	# Seen side-on from the western gate: a single twisted dough loop
	# suspended by two small chains from a scrolled iron bracket.
	var pivot := Vector3(-1.78, 3.68, 0.30)
	block(pivot, Vector3(0.125, 0.66, 0.081), INK)
	beam(pivot, pivot + F * 1.39, 0.052, INK)
	for k in [-1.0, 1.0]:
		bead(pivot + Vector3(0, k * 0.252, 0.049), 0.036, 0.033, COPPER, BRASS)
	var curve := PackedVector3Array()
	for j in 19:
		var a := j * PI * 0.097
		var r := 0.282 - 0.011 * j
		curve.append(pivot + F * (0.555 - cos(a) * r) + U * (sin(a) * r - 0.024))
	cord(curve, 0.022, INK)
	cord(PackedVector3Array([pivot - U * 0.23, pivot + F * 0.262 - U * 0.19,
		pivot + F * 0.75 - U * 0.055, pivot + F * 1.21 - U * 0.042, pivot + F * 1.37 + U * 0.14]), 0.022, INK)
	bead(pivot + F * 1.37 + U * 0.14, 0.055, 0.087, GILT, BRASS)
	var c := pivot + F * 0.858 - U * 0.524
	for k in [-1.0, 1.0]:
		var p: Vector3 = c + F * (k * 0.234) + U * 0.236
		beam(p, p + U * 0.278, 0.018, INK)
		hoop(p, 0.068, 0.014, COPPER, Basis(F, PI * 0.5), 10)
	# A smooth open pretzel with the ends passing over one another.
	var half := [Vector2(0.293, -0.139), Vector2(0.144, -0.085), Vector2(0, 0.025),
		Vector2(-0.141, 0.209), Vector2(-0.271, 0.217), Vector2(-0.39, 0.107),
		Vector2(-0.397, -0.042), Vector2(-0.30, -0.137), Vector2(-0.15, -0.201), Vector2(0, -0.22)]
	curve.clear()
	for k in 19:
		var j := mini(k, 18 - k)
		var a: Vector2 = half[j]
		var side := 1.0 if k <= 9 else -1.0
		var x := 0.118 if j == 0 else (0.068 * side if j == 2 or j == 3 else 0.0)
		curve.append(c + Vector3(x, a.y, a.x * side))
	cord(curve, 0.059, Color("ffbf51"), BRASS, 9)
	for k in [0, 18]:
		bead(curve[k], 0.064, 0.059, PALE, BRASS)


func _canvas() -> void:
	var basis := Basis(R, PITCH)
	var mid := AWNING_CENTER
	var end := mid + basis.z * 0.74
	beam(end - R * 1.71, end + R * 1.71, 0.075, WALNUT)
	for i in 11:
		var col := CLAY if i % 2 == 0 else PALE
		var p := mid + R * ((i - 5) * 0.298)
		var flap := end + R * ((i - 5) * 0.298) + F * 0.048
		# The top bows gently in the span between ribs.
		for k in 4:
			var a := (k - 2) * 0.0745
			var b := a + 0.0745
			var u := p + R * a - U * (0.024 * sin(k * PI / 4))
			var v := p + R * b - U * (0.024 * sin((k + 1) * PI / 4))
			var dz := basis.z * 0.76
			face(u + dz, v + dz, v - dz, u - dz, col.lightened(0.04 * k))
		# A sewn, scalloped edge. Only the free edge moves.
		for k in 8:
			var a := k * PI / 8.0
			var b := a + PI / 8.0
			var u := flap - R * (0.149 * cos(a))
			var v := flap - R * (0.149 * cos(b))
			var u1 := u - U * (0.134 + 0.124 * sin(a))
			var v1 := v - U * (0.134 + 0.124 * sin(b))
			face(v, u, u1, v1, col, SILK, 0.0, 0.047)
			face(v1, u1, u1 - U * 0.018, v1 - U * 0.018, GILT, SILK, 0.047, 0.047)
		bead(flap - U * 0.048, 0.016, 0.016, COPPER, BRASS)
	for s in [-1.0, 1.0]:
		var root := Vector3(s * 1.49, 0, 0.41)
		beam(root, root + U * 3.0, 0.111, WALNUT, FIR)
		beam(root + U * 2.92, end + R * (1.49 * s), 0.088, WALNUT)
		beam(root + U * 2.14, root + U * 2.68 + F * 0.55, 0.068, COPPER, BRASS)
		for y in [0.26, 2.14, 2.88]:
			block(root + U * y, Vector3(0.128, 0.084, 0.13), COPPER, Basis.IDENTITY, BRASS)
		var cap: Vector3 = end + R * (1.73 * s)
		bead(cap, 0.085, 0.086, GILT, BRASS)
		var base := Vector3(s * 1.47, 0, 0.83)
		pot(base, 1.11, int(s) + 2, Color("f3655d"))
		flowers(base + U * 0.43 + R * 0.062, 0.91, int(s) + 42, Color("ffa5b7"))


func _shutters() -> void:
	# Two small folding shutters around the hatch. The painted bottom
	# frame is flush with the plaster. Keep the delivery side open.
	var c := Vector3(0, 1.63, 0.31)
	block(c, Vector3(1.47, 1.21, 0.065), WALNUT)
	for i in 4:
		for j in 2:
			var p := c + R * ((i - 1.5) * 0.344) + U * ((j - 0.5) * 0.546) + F * 0.036
			block(p, Vector3(0.31, 0.507, 0.014), Color("669096"), Basis.IDENTITY, 10, 0.427)
			for s in [-1.0, 1.0]:
				var v: Vector3 = R * (s * 0.147) + U * 0.241
				beam(p + F * 0.018 - v, p + F * 0.018 + v, 0.015, Color("a4734f"), BRASS)
	for j in [-1, 1]:
		var p: Vector3 = c + R * (0.963 * j) + F * 0.069
		block(p, Vector3(0.416, 1.18, 0.052), BLUE.darkened(0.21))
		for k in 8:
			block(p + U * ((k - 3.5) * 0.134) + F * 0.037,
				Vector3(0.339, 0.116, 0.047), BLUE.lightened(0.016 * k), Basis(R, -0.21))
		for sign_y in [-1, 1]:
			block(p + U * (sign_y * 0.432) + F * 0.077, Vector3(0.391, 0.048, 0.022), INK)
			bead(p + Vector3(j * 0.125, sign_y * 0.432, 0.096), 0.02, 0.019, GILT, BRASS)
	for i in [-1, 1]:
		block(c + U * (i * 0.62) + F * 0.062, Vector3(1.61, 0.08, 0.177), COPPER)


func shop() -> void:
	_canvas()
	_sign()
	_shutters()
	# Counter on four turned legs, a slatted lower stretch and a runner.
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			var p := FRONT + Vector3(s * 0.511, -TOP, t * 0.81)
			lathe(p, PackedVector2Array([Vector2(0.083, 0), Vector2(0.064, 0.10), Vector2(0.071, 0.238),
				Vector2(0.046, 0.34), Vector2(0.074, 0.63), Vector2(0.078, 0.78)]), WALNUT, 8, FIR)
			hoop(p + U * 0.234, 0.071, 0.013, COPPER, Basis.IDENTITY, 8)
		block(FRONT + R * (s * 0.52) - U * 0.15, Vector3(0.065, 0.182, RUN - 0.11), WALNUT, Basis.IDENTITY, FIR)
	for i in 5:
		block(FRONT + R * ((i - 2) * 0.168) - U * 0.616, Vector3(0.16, 0.046, RUN - 0.12), HONEY)
	for i in 7:
		block(FRONT + R * ((i - 3) * 0.18) - U * 0.039, Vector3(0.177, 0.078, RUN),
			Color("c38154").lightened(0.025 * (i % 3)), Basis.IDENTITY, FIR)
	block(FRONT + U * 0.003, Vector3(0.815, 0.009, RUN + 0.014), PALE)
	var fold := FRONT + F * (RUN * 0.5 + 0.012)
	for i in 16:
		var x := (i - 8) * 0.051
		var a := fold + Vector3(x, 0.007, 0)
		var b := a + R * 0.051
		var u := fold + Vector3(x, -0.322 - 0.047 * cos(x * PI * 4.0), 0.023 + 0.04 * cos(x * 29))
		var v := fold + Vector3(x + 0.051, -0.322 - 0.047 * cos((x + 0.051) * PI * 4.0), 0.023 + 0.04 * cos((x + 0.051) * 29))
		face(b, a, u, v, CLAY if i in [1, 14] else PALE, SILK, 0.0, 0.027)
		face(v, u, u - U * 0.031, v - U * 0.031, CLAY, SILK, 0.027, 0.027)
	for s in [-1, 1]:
		block(FRONT + Vector3(s * 0.335, 0.008, 0), Vector3(0.051, 0.002, RUN + 0.015), CLAY)


func place() -> void:
	# Leave knee room and space for both feet between the trestles.
	for c in [SEAT, SUPPER]:
		var desk: bool = c == SUPPER
		var t: float = c.y
		var width := 0.74 if desk else 0.46
		var length := 1.12 if desk else 0.56
		for s in [-1, 1]:
			var p: Vector3 = c + F * (s * (length * 0.5 - 0.085))
			block(p - U * 0.096, Vector3(width - 0.086, 0.12, 0.055), WALNUT, Basis.IDENTITY, FIR)
			for k in [-1, 1]:
				var foot: Vector3 = p + R * ((width * 0.5 - 0.097) * k) - U * t
				beam(foot, foot + U * (t - 0.075), 0.067, WALNUT, FIR)
				block(foot + U * 0.052, Vector3(0.081, 0.091, 0.082), COPPER, Basis.IDENTITY, BRASS)
			block(p - U * (t - 0.13), Vector3(width - 0.134, 0.051, 0.049), OAK)
		block(c - U * 0.067, Vector3(width - 0.008, 0.042, length - 0.008), HONEY)
		for j in 4:
			block(c + R * ((j - 1.5) * width * 0.25) - U * 0.024, Vector3(width * 0.25 - 0.003, 0.048, length),
				Color("b47449").lightened(0.029 * ((j + 1) % 3)), Basis.IDENTITY, FIR)


func dinner() -> void:
	var c := SUPPER + U * 0.011
	block(c - U * 0.005, Vector3(0.76, 0.009, 0.825), PALE)
	for s in [-1, 1]:
		block(c + F * (s * 0.379), Vector3(0.759, 0.006, 0.031), BLUE)
		block(c + R * (s * 0.378) - U * 0.105, Vector3(0.009, 0.215, 0.824), PALE)
		block(c + R * (s * 0.378) - U * 0.213, Vector3(0.012, 0.025, 0.824), BLUE)
	var bowl := c - R * 0.084
	lathe(bowl, PackedVector2Array([Vector2(0.063, 0), Vector2(0.09, 0.02), Vector2(0.146, 0.06),
		Vector2(0.174, 0.135), Vector2(0.158, 0.135), Vector2(0.148, 0.102)]), BLUE, 24)
	hoop(bowl + U * 0.132, 0.168, 0.009, CREAM, Basis.IDENTITY, 24, BASE)
	hoop(bowl + U * 0.021, 0.09, 0.008, COPPER)
	lathe(bowl + U * 0.114, PackedVector2Array([Vector2(0.159, 0), Vector2(0.0001, 0.001)]), Color("e78227"), 22)
	for j in 12:
		var p := bowl + radial(j * 2.4) * sqrt(j + 0.2) * 0.036 + U * 0.115
		bead(p, 0.022, 0.013, [PALE, Color("ef5722"), LIME][j % 3])
	beam(bowl + U * 0.112 + F * 0.057, bowl + Vector3(-0.15, 0.202, 0.18), 0.015, Color("cf8348"))
	bead(bowl + Vector3(-0.15, 0.202, 0.18), 0.019, 0.013, HONEY)
	var bun := c + Vector3(-0.083, 0, -0.286)
	lathe(bun, PackedVector2Array([Vector2(0.002, 0.013), Vector2(0.10, 0.011), Vector2(0.127, 0.026)]), BLUE, 16)
	_bun(bun + U * 0.067, Vector3(0.102, 0.059, 0.086), -0.7, Color("df9234"), 2)
	var drink := c + Vector3(0.176, 0, 0.174)
	lathe(drink, PackedVector2Array([Vector2(0.049, 0), Vector2(0.064, 0.096), Vector2(0.064, 0.128),
		Vector2(0.057, 0.128), Vector2(0.057, 0.105)]), CLAY, 15)
	lathe(drink + U * 0.107, PackedVector2Array([Vector2(0.058, 0), Vector2(0.0001, 0.002)]), WALNUT, 15)
	hoop(drink + U * 0.128, 0.061, 0.005, PALE)
	hoop(drink + U * 0.066 + F * 0.064, 0.033, 0.011, CLAY, Basis(F, PI * 0.5), 14, BASE)
