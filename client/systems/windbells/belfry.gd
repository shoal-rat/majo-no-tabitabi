extends "res://systems/world/atelier_mesh.gd"
## A walk-through timber belfry. All four ground-level sites and the
## tower share one set of fittings. Only the bronze casting pivots.
const PIER := 1.77
const BEARING := 4.99
const SILL := 5.29
const SCALE := 2.19
const OXIDE := Color("256572")
const PATINA := Color("368586")
const COPPER := Color("a95631")
const BRONZE := Color("cc803b")
const LIP := Color("ffce70")
const BEAM := Color("783d32")
const END := Color("a65536")
const GRANITE := Color("9b9891")
const BASALT := Color("666575")
const CORD := Color("c44335")
const TILES := [Color("237482"), Color("206479"), Color("32848b"), Color("286878")]


func _jamb(sign_x: float, base: float) -> void:
	var p := R * (sign_x * PIER)
	var x := R * sign_x
	# Octagonal foot, weathered shoulder and separate wooden shoe.
	lathe(p, PackedVector2Array([Vector2(0.48, base), Vector2(0.48, 0.1), Vector2(0.42, 0.16),
		Vector2(0.41, 0.57), Vector2(0.36, 0.62), Vector2(0.15, 0.62)]), GRANITE, 8)
	lathe(p, PackedVector2Array([Vector2(0.414, 0.22), Vector2(0.421, 0.26),
		Vector2(0.421, 0.47), Vector2(0.412, 0.5)]), BASALT, 8)
	for i in 8:
		var b := Basis(U, TAU * (i + 0.5) / 8.0)
		block(p + b.z * 0.39 + U * 0.36, Vector3(0.08, 0.08, 0.028), GILT, b * Basis(F, PI * 0.25), BRASS)
	block(p + U * 2.92, Vector3(0.395, 4.61, 0.395), BEAM)
	for side: float in [-1.0, 1.0]:
		var f := F * side
		block(p + f * 0.198 + U * 2.47, Vector3(0.251, 2.94, 0.025), END)
		for edge: float in [-1.0, 1.0]:
			block(p + f * 0.208 + R * edge * 0.094 + U * 2.47, Vector3(0.016, 2.66, 0.015), GILT, Basis.IDENTITY, BRASS)
		for y: float in [1.32, 3.64]:
			var center := p + f * 0.226 + U * y
			block(center, Vector3(0.124, 0.124, 0.03), LIP, Basis(F, PI * 0.25), BRASS)
			block(center + f * 0.02, Vector3(0.067, 0.067, 0.042), OXIDE, Basis(F, PI * 0.25))
		var knee := p + f * 0.17 + U * 3.66
		beam(knee, knee + f * 0.77 + U * 1.35, 0.166, END)
		var pin := p + f * 0.23 + U * 4.81
		lathe(pin, PackedVector2Array([Vector2(0.08, -0.07), Vector2(0.08, 0.02), Vector2(0.02, 0.051)]),
			GILT, 8, BRASS, axis_basis(f))
	# Arc braces and a warm recess under the rafter.
	var start := p + U * 3.37
	for i in 6:
		var angle := (i + 1) * PI / 12.0
		var end := p + U * (3.37 + sin(angle) * 1.43) - x * (1.13 * (1.0 - cos(angle)))
		beam(start, end, 0.19, BEAM)
		for z: float in [-0.111, 0.111]:
			beam(start + F * z, end + F * z, 0.042, GILT, BRASS)
		start = end
	for y: float in [0.72, 0.935, 3.45, 4.14, 4.49]:
		block(p + U * y, Vector3(0.47, 0.11, 0.46), IRON)
		block(p + U * y, Vector3(0.478, 0.059, 0.47), GILT, Basis.IDENTITY, BRASS)
	block(p + U * 5.08, Vector3(0.59, 0.21, 2.31), BEAM)
	block(p + U * 4.94, Vector3(0.64, 0.09, 1.53), END)
	lamp(p + x * 0.58 + U * 4.295, 1.27)
	beam(p + x * 0.58 + U * 4.58, p + x * 0.58 + U * 4.92, 0.067, GILT, BRASS)


func _pull() -> void:
	# Return via a sheave, so the end of the rope never occupies the
	# walk-through passage under the bell.
	var hub := Vector3(PIER, 4.57, 0.315)
	hoop(hub, 0.138, 0.034, GILT, Basis(R, PI * 0.5))
	var h := Vector3(PIER - 0.133, 1.48, 0.331)
	for side: float in [-1.0, 1.0]:
		var cordage := PackedVector3Array()
		for i in 31:
			var t := i / 30.0
			var phase := TAU * 7.0 * t
			cordage.append(h.lerp(hub - R * 0.135, t) + Vector3(cos(phase), 0.0, sin(phase)) * (0.012 * side))
		cord(cordage, 0.018, CORD if side > 0 else CREAM, BASE)
	hoop(h - U * 0.13, 0.13, 0.025, GILT, Basis(R, PI * 0.5), 18)
	lathe(h, PackedVector2Array([Vector2(0.05, -0.06), Vector2(0.072, 0.02), Vector2(0.043, 0.09)]), LIP, 10, BRASS)
	lathe(h - U * 0.26, PackedVector2Array([Vector2(0.085, -0.24), Vector2(0.037, -0.061),
		Vector2(0.06, -0.036), Vector2(0.041, 0.02)]), CORD, 8)
	cord(PackedVector3Array([hub - R * 0.135, hub + Vector3(-0.109, 0.118, 0),
		hub + U * 0.14, hub + Vector3(0.133, 0.074, 0), hub + Vector3(0.144, -0.04, 0),
		hub + Vector3(0.1, -0.138, 0), Vector3(1.405, 4.24, 0.296), Vector3(0.29, 4.51, 0)]), 0.024, ROPE)


## Curved, clipped corners. The last shingle of a course meets the
## first one. Ridge rolls and the folded rim share the same profiles.
static func _cap(t: float, phase: float) -> Vector3:
	var d := Vector3(sin(phase), 0.0, cos(phase))
	d /= pow(pow(absf(d.x), 5.0) + pow(absf(d.z), 5.0), 0.2)
	return Vector3(d.x * lerpf(2.785, 0.25, t), SILL + 0.042 * cos(4.0 * phase) * (t - 1.0)
		+ 0.37 * t + 0.846 * t * t, d.z * lerpf(1.45, 0.206, t))


func _canopy() -> void:
	const COUNT := 56
	for i in COUNT:
		var a := TAU * i / COUNT
		var b := TAU * (i + 1) / COUNT
		var m := _cap(0, a)
		var n := _cap(0, b)
		face(m, m - U * 0.13, n - U * 0.13, n, IRON)
		face(m - U * 0.13, Vector3(m.x * 0.11, SILL - 0.11, m.z * 0.11),
			Vector3(n.x * 0.11, SILL - 0.11, n.z * 0.11), n - U * 0.13, OAK if i % 2 else BEAM)
		beam(m - U * 0.032, n - U * 0.032, 0.047, GILT, BRASS)
		for j in 7:
			var u := j / 7.0
			var v := (j + 1) / 7.0
			var low := U * (0.019)
			var c := _cap(u, a)
			var d := _cap(u, b)
			var paint: Color = TILES[(j * 13 + i * 7 + floori(i / 3.0)) % 4]
			gradient(c + low, d + low, _cap(v, b), _cap(v, a), paint, paint.darkened(0.21))
			face(c, d, d + low, c + low, OXIDE)
	for i in 12:
		var path := PackedVector3Array()
		for j in 8:
			path.append(_cap(j / 7.0, TAU * i / 12.0) + U * 0.016)
		cord(path, 0.037 if i % 3 else 0.044, PATINA if i % 3 else GILT, BRASS)
	var point := U * (SILL + 1.216)
	lathe(point, PackedVector2Array([Vector2(0.329, -0.07), Vector2(0.324, 0.071),
		Vector2(0.097, 0.158), Vector2(0.11, 0.24), Vector2(0.002, 0.45)]), GILT, 12, BRASS)


func porch(deck := false) -> ArrayMesh:
	var base := -0.07 if deck else -1.32
	_jamb(-1.0, base)
	_jamb(1.0, base)
	_pull()
	_canopy()
	block(U * 4.938, Vector3(5.35, 0.255, 0.38), BEAM)
	for i in range(-4, 5):
		block(Vector3(i * 0.477, 5.126, 0), Vector3(0.14, 0.121, 2.43), END)
	for s: float in [-1.0, 1.0]:
		block(U * 4.893 + F * s * 0.205, Vector3(4.93, 0.049, 0.037), GILT, Basis.IDENTITY, BRASS)
		# A pierced gilt compass rose on both sides of the yoke.
		var p := U * 4.962 + F * s * 0.263
		hoop(p, 0.21, 0.024, LIP, Basis(R, PI * 0.5))
		block(p, Vector3(0.30, 0.30, 0.064), OXIDE, Basis(F, PI * 0.25))
		for t in 4:
			var d := U.rotated(F, t * PI * 0.5)
			block(p + d * 0.068 + F * s * 0.04, Vector3(0.099, 0.099, 0.043), LIP, Basis(F, PI * 0.25), BRASS)
	return build()


func bell() -> ArrayMesh:
	# The inside and the clapper are visible when passing underneath on foot.
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, -0.41), Vector2(0.291, -0.5),
		Vector2(0.431, -1.02), Vector2(0.706, -1.37), Vector2(0.806, -1.358)]), DARK, 48)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.80, -1.36), Vector2(0.74, -1.23),
		Vector2(0.613, -1.114), Vector2(0.507, -0.92), Vector2(0.442, -0.57), Vector2(0.391, -0.42),
		Vector2(0.257, -0.316), Vector2(0.13, -0.278), Vector2(0.13, 0.0)]), BRONZE, 48, BRASS)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.70, -1.369), Vector2(0.81, -1.37),
		Vector2(0.84, -1.309), Vector2(0.80, -1.253), Vector2(0.718, -1.248)]), LIP, 48, BRASS)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, -1.675), Vector2(0.094, -1.594),
		Vector2(0.121, -1.52), Vector2(0.043, -1.41), Vector2(0.033, -0.38)]), COPPER, 14)
	for v in [Vector2(0.753, -1.23), Vector2(0.588, -1.055), Vector2(0.504, -0.849),
			Vector2(0.446, -0.54), Vector2(0.423, -0.485), Vector2(0.311, -0.33)]:
		hoop(U * v.y, v.x, 0.018, LIP, Basis.IDENTITY, 40)
	for i in 16:
		var angle := TAU * i / 16.0
		var d := radial(angle)
		var side := U.cross(d)
		var base := d * 0.553 - U * 0.952
		var boss := base + d * 0.035
		for x: float in [-1.0, 1.0]:
			face(d * 0.505 - U * 0.852, base + x * 0.091 * side, d * 0.61 - U * 1.071, boss,
				LIP if x > 0 else GILT, BRASS)
		# A second smaller relief following the shoulder of the casting.
		var cut := d * 0.488 - U * 0.696
		face(d * 0.453 - U * 0.572, cut - side * 0.039, d * 0.506 - U * 0.81, cut + side * 0.039, LIP, BRASS)
	return build()


## No collision on the rope, carved panels, individual tiles or the
## swinging rim. The smooth shell spans both sides of the roof.
func support(deck := false) -> Shape3D:
	for sign_x: float in [-1.0, 1.0]:
		var p := R * (sign_x * PIER)
		lathe(p, PackedVector2Array([Vector2(0.47, -0.07 if deck else -1.32), Vector2(0.47, 0.13),
			Vector2(0.408, 0.59), Vector2(0.01, 0.615)]), GRANITE, 8)
		block(p + U * 2.894, Vector3(0.429, 4.62, 0.435), BEAM)
	block(U * 4.94, Vector3(5.35, 0.286, 0.39), BEAM)
	lathe(U * BEARING, PackedVector2Array([Vector2(0.015, -1.348), Vector2(0.807, -1.348),
		Vector2(0.543, -0.934), Vector2(0.411, -0.466), Vector2(0.15, -0.117)]), GILT, 12)
	for i in 28:
		var a := TAU * i / 28.0
		var b := TAU * (i + 1) / 28.0
		var m := _cap(0.0, a)
		var n := _cap(0.0, b)
		face(m, m - U * 0.13, n - U * 0.13, n, IRON)
		var center := U * (SILL - 0.12)
		face(m - U * 0.13, center + m * 0.002, center + n * 0.002, n - U * 0.13, IRON)
		for j in 3:
			var u := j / 3.0
			var v := (j + 1) / 3.0
			face(_cap(u, a), _cap(u, b), _cap(v, b), _cap(v, a), PATINA)
	lathe(U * (SILL + 1.216), PackedVector2Array([Vector2(0.331, -0.09), Vector2(0.32, 0.061),
		Vector2(0.006, 0.369)]), GILT, 8)
	return build().create_trimesh_shape()
