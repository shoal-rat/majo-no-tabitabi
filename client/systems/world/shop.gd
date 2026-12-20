extends "res://systems/world/street_garden.gd"
## Local +Z is out of the wall. Repeat the ironwork, vary the living plants
## and shop colours. Only the two solid, ground-level planters bear weight.
const CORAL := Color("f0686b")
const BLUE := Color("357098")
const LAUREL := Color("297e69")
const BERRY := Color("a13a57")
const LILAC := Color("cb99f2")
const SKY := Color("7cd9c8")
const COPPER := Color("bf7549")
const Z_FACE := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
const X_FACE := Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP)
const SIGN := 0
const SIGN_RED := 1
const LATTICE := 2
const BOWER := 3
const SHUTTER := 4
const BASKET := 5
const ROOF := 6
const PORCH := 7
const WISTERIA := 8
const GARLAND := 9
const TRELLIS := 24
const PLANTER_CENTRE := Vector3(0, 0.24, 0.34)
const PLANTER_SIZE := Vector3(2.21, 0.48, 0.706)
const POT_SCALE := 1.27
const POT_CENTRE := Vector3(0, 0, 0.32)


func make(which: int) -> ArrayMesh:
	match which:
		SIGN, SIGN_RED: _shop(which == SIGN_RED)
		LATTICE: _climbing_rose()
		BOWER: _bower()
		SHUTTER: _rail()
		BASKET: _hanging()
		ROOF: _hood()
		PORCH: _porch()
		WISTERIA: _grapes()
		GARLAND: _fete()
	# Fittings that project into the camera arm. Keep the existing
	# finish and tag the whole piece, including brackets and glass.
	if which == PORCH or which == ROOF or which in [SIGN, SIGN_RED, BASKET]:
		var tag := 64.0 if which == PORCH else (96.0 if which == ROOF else 128.0)
		for index in _uvs.size():
			_uvs[index].x += tag
	return build()


func _shop(red: bool) -> void:
	var p := Vector3(0, 0, 0.82)
	beam(-F * 0.07, F * 1.46, 0.081, IRON)
	beam(-U * 0.52, F * 0.54, 0.06, IRON)
	block(-U * 0.17, Vector3(0.18, 0.82, 0.18), DARK)
	for y in [-0.48, 0, 0.19]:
		block(U * y, Vector3(0.23, 0.042, 0.23), GILT, Basis.IDENTITY, BRASS)
	hoop(F * 0.52 + U * 0.17, 0.17, 0.028, IRON, X_FACE)
	bead(F * 1.47, 0.096, 0.16, GILT, BRASS)
	for sign_z in [-1.0, 1.0]:
		var q: Vector3 = p + F * sign_z * 0.285
		beam(q, q - U * 0.43, 0.025, IRON)
		hoop(q - U * 0.19, 0.054, 0.017, GILT, X_FACE, 8)
	p -= U * 0.69
	var tint := BERRY if red else TEAL
	lathe(p, PackedVector2Array([Vector2(0.01, -0.054), Vector2(0.43, -0.054),
		Vector2(0.43, 0.054), Vector2(0.01, 0.054)]), tint, 12, BASE, X_FACE)
	hoop(p, 0.427, 0.041, OAK, X_FACE, 12, BASE)
	for s in [-1.0, 1.0]:
		var c: Vector3 = p + R * (0.065 * s)
		hoop(c, 0.38, 0.015, GILT, X_FACE, 12)
		if red:
			# Bread and wheat, legible from either end of the street.
			for k in 5:
				var b := c + U * (0.098 * k - 0.21)
				var d := F * (0.122 if k % 2 else -0.122)
				leaf(b, U * 0.14 + d, 0.071, CREAM, R * s)
			beam(c - U * 0.27, c + U * 0.21, 0.024, GILT)
		else:
			hoop(c, 0.16, 0.028, GILT, X_FACE, 10)
			block(c, Vector3(0.035, 0.16, 0.16), SKY, Basis(R, 0.785), LAMP)
			for i in 4:
				var d := X_FACE * radial(i * PI / 2.0)
				beam(c + d * 0.13, c + d * 0.29, 0.052, CREAM)
	bead(p - U * 0.49, 0.058, 0.091, GILT, BRASS)


func _climbing_rose() -> void:
	var frame := _uvs.size()
	for i in 3:
		block(Vector3((i - 1) * 0.32, 1.95, 0.12), Vector3(0.038, 3.94, 0.042), OAK)
	for i in 9:
		block(Vector3(0, 0.46 + i * 0.41, 0.12), Vector3(0.83, 0.039, 0.05), OAK)
	for j in 3:
		var pts := PackedVector3Array()
		for i in 20:
			var p := Vector3(0.27 * (j - 1) + sin(i * 0.65 + j) * 0.162, 0.18 + i * (0.18 + j * 0.014), 0.24)
			pts.append(p)
			var d := Vector3(-0.19 if i % 2 else 0.24, 0.15 * sin(i * 2.3) + 0.17, 0.12)
			leaf(p, d, 0.133, LAUREL if (j + i) % 4 else LIME)
			leaf(p, Vector3(d.x * -0.89, 0.132, 0.072), 0.102, LEAF)
			if (i + j * 3) % 5 == 3:
				var center := p + d * 0.53 + F * 0.111
				var axis := (F + Vector3(sin(i * 2.71) * 0.61, 0.24 + cos(j + i * 0.7) * 0.31, 0.0)).normalized()
				beam(p, center, 0.012, MOSS)
				rosette(center, axis, 0.126 + 0.017 * sin(i * 4.6), CORAL if j != 0 else CREAM, i + j * 7, true)
		cord(pts, 0.021, MOSS, BASE, 4)
	# Hardware in front of the house is as thin as its vines. Only
	# mark the lattice. The load-bearing flower pot stays solid.
	for i in range(frame, _uvs.size()):
		if _uvs[i].x == BASE:
			_uvs[i].x = TRELLIS
	pot(POT_CENTRE, POT_SCALE, 2, CORAL)


func _bower() -> void:
	block(Vector3(0, 0.24, 0.33), Vector3(2.19, 0.48, 0.58), OAK)
	for k in 11:
		var x := (k - 5) * 0.195
		block(Vector3(x, 0.24, 0.64), Vector3(0.182, 0.46, 0.054), LAUREL if k % 3 else Color("296363"))
	for h in [0.11, 0.43]:
		block(Vector3(0, h, 0.34), Vector3(PLANTER_SIZE.x, 0.057, PLANTER_SIZE.z), STONE)
	for k in 5:
		flowers(Vector3((k - 2) * 0.409, 0.445, 0.36), 1.15 - k * 0.047, k, CORAL if k % 2 else CREAM)
	for k in 3:
		ivy(Vector3(-0.92 + k * 0.85, 0.56, 0.68), 0.37 - 0.063 * k, k)


func _rail() -> void:
	var center := Vector3(0, -0.94, 0.42)
	block(center, Vector3(2.28, 0.13, 0.94), STONE)
	block(center - U * 0.09, Vector3(2.2, 0.09, 0.88), OAK)
	for side in [-1.0, 1.0]:
		var foot: Vector3 = center + R * side * 0.91
		beam(foot + F * 0.362, foot - U * 0.81 - F * 0.46, 0.127, OAK)
		beam(foot - U * 0.82 - F * 0.43, foot - F * 0.43, 0.108, OAK)
		var a: Vector3 = center + R * side * 1.08
		beam(a - F * 0.47 + U * 0.72, a + F * 0.443 + U * 0.72, 0.058, IRON)
		for k in 4:
			var b := a + F * (0.43 - 0.236 * k)
			beam(b, b + U * 0.73, 0.038, IRON)
		ivy(a + U * 0.61 + F * 0.46, 1.26 if side < 0 else 0.68, 6)
	for k in 11:
		var p := center + Vector3((k - 5) * 0.216, 0, 0.43)
		beam(p, p + U * 0.75, 0.037, IRON)
		if k % 2 == 1:
			block(p + U * 0.42, Vector3(0.13, 0.13, 0.043), GILT, Basis(F, PI / 4), BRASS)
	block(center + Vector3(0, 0.71, 0.433), Vector3(2.26, 0.058, 0.07), OAK)
	pot(center - R * 0.74 + U * 0.065, 1.16, 7, CORAL)


func _hanging() -> void:
	beam(Vector3.ZERO, F * 0.79, 0.053, IRON)
	beam(-U * 0.32, F * 0.33, 0.052, IRON)
	var p := F * 0.67
	bead(p + U * 0.036, 0.067, 0.13, GILT, BRASS)
	for j in 3:
		beam(p, p + radial(j * TAU / 3) * 0.319 - U * 0.61, 0.018, ROPE)
	pot(p - U * 1.04, 1.3, 2, LILAC)
	ivy(p + F * 0.28 - U * 0.55, 0.61, 2)


func _hood() -> void:
	for j in 11:
		var a := Vector3((j - 5.5) * 0.24, 0, 0.03)
		var tint := TEAL if j % 2 == 0 else CREAM
		for k in 5:
			var q := (k + 1) * 0.2
			var b := Vector3(a.x, -0.58 * q + q * q * 0.13, 0.03 + 1.26 * q)
			face(a, b, b + R * 0.24, a + R * 0.24, tint)
			a = b
		face(a, a - U * 0.17, a + R * 0.24 - U * 0.17, a + R * 0.24, tint, SILK, 0.0, 0.044)
		face(a - U * 0.17, a + R * 0.056 - U * 0.257, a + R * 0.184 - U * 0.257, a + R * 0.24 - U * 0.17,
			tint, SILK, 0.044, 0.067)
	beam(Vector3(-1.4, -0.46, 1.27), Vector3(1.4, -0.46, 1.27), 0.069, OAK)
	for s in [-1.0, 1.0]:
		var end := Vector3(s * 1.28, -0.478, 1.27)
		beam(Vector3(end.x, -1.05, 0.0), end, 0.069, OAK)
		beam(Vector3(end.x, -0.01, 0.0), end, 0.052, IRON)
		bead(end, 0.066, 0.077, GILT, BRASS)


func _porch() -> void:
	beam(-U * 0.068, F * 0.784, 0.097, OAK)
	beam(-U * 0.52, F * 0.54, 0.08, OAK)
	beam(F * 0.69, F * 0.69 - U * 0.15, 0.039, GILT, BRASS)
	lamp(F * 0.69 - U * 0.56, 1.49)


func _grapes() -> void:
	for j in 5:
		var head := Vector3((j - 2) * 0.289, 0.0, 0.18)
		ivy(head, 0.71 + 0.34 * sin(j * 2.3), j)
		# A raceme hangs from the rail. The largest flowers open along
		# the shoulder, the youngest buds sit at the trailing end.
		var path := PackedVector3Array()
		var length := 0.45 + 0.17 * sin(j * 2.52)
		for i in 13:
			var t := i / 12.0
			var p := head + Vector3(0.061 * sin(j + t * 3.2), -length * t, 0.10 + 0.052 * t)
			path.append(p)
			var dir := radial(2.4 * i + j * 1.48)
			var axis := (dir - U * (0.25 + 0.56 * t)).normalized()
			var ray := (U - axis * axis.y).normalized()
			var r := 0.105 * (1.0 - 0.64 * t)
			var tint := LILAC.lerp(Color("9061cb"), t)
			var side := axis.cross(ray)
			var w := t * 0.16
			petal(p, axis, ray, r, 0.81, 0.45, tint, i, w)
			for k in [-1, 1]:
				petal(p, axis, (side * k - ray * 0.76).normalized(), r * 0.71, 0.73, 1.12, tint.lerp(CREAM, 0.19), k + j, w)
		cord(path, 0.009, MOSS, BASE, 4)


# A slack lane span. Local X in metres, 14 m nominal length. All knots
# use the same parabola as the messenger rope, including the lamp hooks.
func _fete() -> void:
	swag(-R * 7.0, R * 7.0, 1.15, 0.033, DARK)
	for i in range(1, 20):
		var t := i / 20.0
		var p := R * (t * 14 - 7) - U * (4.6 * t * (1.0 - t))
		if i % 5 == 0:
			beam(p, p - U * 0.18, 0.03, IRON)
			lamp(p - U * 0.534, 1.29)
			continue
		var tint := BERRY if i % 3 == 0 else (TEAL if i % 3 == 1 else Color("f2ad51"))
		var a := Vector3(0.234, (t - 0.5) * 0.15, 0.0)
		face(p - a, p + a, p + Vector3(0.17, -0.31, 0.02), p + Vector3(-0.17, -0.31, 0.02), tint, SILK, 0.0, 0.08)
		face(p + Vector3(-0.17, -0.31, 0.02), p + Vector3(0.17, -0.31, 0.02),
			p + Vector3(0.012, -0.59, 0.045), p + Vector3(-0.012, -0.59, 0.045), tint, SILK, 0.08, 0.19)
