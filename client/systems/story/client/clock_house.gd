extends "res://systems/story/client/cottage_joinery.gd"
## The dial is local +Z, then turned as a unit to face the north street.
## The cockerel is beaten copper: a full body, raised wings on both faces,
## separate curved sickle feathers and the fixed gilt star under its beak.
const VERTICAL := Basis(Vector3.RIGHT, PI / 2.0)
const GOLD := Color("ffc954")
const RUSSET := Color("ab5232")
const OLD := Color("915531")
const SHINE := Color("fff3b4")
const OXIDE := Color("267777")
const PATINA := Color("50bab0")
const DEEP := Color("18435a")
const SKY := Color("376f90")
const VERMILION := Color("ed5334")
const MINUTE := 14
const HOUR := 15
const BAR := 1.45


## Street inlay on the same meridian as the fixed star on the mast.
## A slightly domed brass edge keeps the brass legible at grazing angles.
func pavement(parent: Node3D, centre: Vector3) -> MeshInstance3D:
	lathe(Vector3.ZERO, [Vector2(0.94, -0.02), Vector2(0.92, 0.006),
		Vector2(0.90, 0.014), Vector2(0.002, 0.014)], DEEP, 48)
	for r: float in [0.815, 0.898]:
		lathe(Vector3.ZERO, [Vector2(r + 0.013, 0.014), Vector2(r, 0.020),
			Vector2(r - 0.013, 0.014)], GOLD, 48, BRASS)
	var hub := Vector3.UP * 0.026
	for i in 16:
		var axis := radial(i * PI / 8.0)
		var crosswise := axis.cross(U)
		var edge := axis * 0.852 + U * 0.018
		var mark := 0.032 if i % 4 == 0 else 0.015
		face(edge - axis * mark, edge + crosswise * mark, edge + axis * mark, edge - crosswise * mark, SHINE)
		if i % 2:
			continue
		var tip := axis * (0.76 if i % 4 == 0 else 0.53) + U * 0.022
		var root := hub + axis * 0.234
		var ridge := root + U * 0.012
		var half := crosswise * 0.114
		var foot := hub + axis * 0.090
		var brass := i % 4 == 0
		face(foot, root - half, tip, ridge, OLD if brass else OXIDE, BRASS)
		face(foot, ridge, tip, root + half, SHINE if brass else PATINA, BRASS)
	lathe(Vector3.ZERO, [Vector2(0.153, 0.018), Vector2(0.135, 0.034),
		Vector2(0.001, 0.04)], GOLD, 24, BRASS)
	var point := put(parent, "ClockMeridian")
	point.position = centre
	point.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return point


func dial(parent: Node3D, centre: Vector3) -> void:
	# The polished edges project far enough to read in raking light.
	lathe(Vector3.ZERO, [Vector2(0.65, -0.07), Vector2(0.671, -0.01),
		Vector2(0.664, 0.036), Vector2(0.586, 0.09), Vector2(0, 0.09)], UMBER, 48, BASE, VERTICAL)
	lathe(Vector3.ZERO, [Vector2(0.603, 0.061), Vector2(0.577, 0.101), Vector2(0.555, 0.126),
		Vector2(0.364, 0.126), Vector2(0.34, 0.125)], DEEP, 48, BASE, VERTICAL)
	lathe(Vector3.ZERO, [Vector2(0.365, 0.119), Vector2(0.349, 0.122),
		Vector2(0, 0.122)], SKY, 36, BASE, VERTICAL)
	hoop(F * 0.022, 0.666, 0.018, GILT, VERTICAL, 48)
	hoop(F * 0.11, 0.571, 0.033, GOLD, VERTICAL, 48)
	hoop(F * 0.129, 0.356, 0.012, GILT, VERTICAL, 36)
	hoop(F * 0.129, 0.532, 0.006, GILT, VERTICAL, 48)
	# Twelve lozenges, sixty minute divisions and a chased sun.
	for i in 60:
		var theta := TAU * i / 60.0
		var d := R * sin(theta) + U * cos(theta)
		var side := d.cross(F)
		var a := F * 0.134
		var long := i % 5 == 0
		var quarter := i % 15 == 0
		beam(a + d * (0.471 if long else 0.492), a + d * 0.519, 0.012, SHINE)
		if long:
			var width := side * (0.037 if quarter else 0.024)
			var mid := a + d * 0.44
			var h := d * (0.066 if quarter else 0.052)
			face(mid + width, mid + h, mid - width, mid - h, GOLD if quarter else LINEN, BRASS)
			var root := a + d * 0.095
			var tip := a + d * (0.343 if quarter else 0.252)
			var hip := a + d * 0.14
			gradient(hip + side * 0.029, root, hip - side * 0.029, tip, TEAL, PATINA)
			bead(d * 0.624 + F * 0.074, 0.019, 0.019, GILT, BRASS)
	for kind in [HOUR, MINUTE]:
		var origin := F * (0.162 if kind == HOUR else 0.203)
		var length := 0.31 if kind == HOUR else 0.461
		var edge := GOLD if kind == HOUR else SHINE
		var end := origin + U * length
		var base := end - U * 0.09
		beam(origin - U * 0.103, base, 0.028 if kind == HOUR else 0.019, edge, kind)
		face(base - R * 0.03, base - U * 0.032, base + R * 0.03, end, edge, kind)
		bead(origin - U * 0.105, 0.026, 0.026, edge, kind)
	lathe(Vector3.ZERO, [Vector2(0.069, 0.15), Vector2(0.072, 0.207), Vector2(0.05, 0.237),
		Vector2(0.001, 0.242)], GILT, 12, BRASS, VERTICAL)
	bead(F * 0.24, 0.026, 0.026, VERMILION)
	for x: float in [-1, 1]:
		var base := R * x * 0.51 - U * 0.332
		cord([base, base + R * x * 0.14, R * x * 0.767 - U * 0.172, R * x * 0.761 - U * 0.026,
			R * x * 0.698 - U * 0.023], 0.021, OLD, BRASS)
		bead(R * x * 0.739 - U * 0.025, 0.047, 0.069, GILT, BRASS)
	var clock := put(parent, "HourOfDeparture")
	clock.position = centre
	clock.rotation.y = PI


func _rose(d: Vector3, north: bool) -> void:
	var a := U * 0.975 + 0.78 * d
	var b := d.cross(U)
	var tint := GOLD if north else GILT
	beam(U * 0.975, a, 0.036, DEEP, BRASS)
	bead(a, 0.052, 0.062, tint, BRASS)
	var tip := a + d * 0.246
	face(a, tip, a + U * 0.102, a + U * 0.051 - 0.049 * d, GOLD, BRASS)
	face(a, tip, a - U * 0.102, a - U * 0.051 - 0.049 * d, OLD, BRASS)
	if north:
		# A fixed compass star in a gold ring, visible from the street.
		var hub := a + d * 0.065
		hoop(hub, 0.172, 0.019, GOLD, VERTICAL, 16)
		for j in 8:
			var v := b * sin(j * PI / 4) + U * cos(j * PI / 4)
			var q := v.cross(d)
			var peak := hub + v * (0.117 if j % 2 else 0.202)
			face(peak, hub - q * 0.05, hub + d * 0.022, hub + q * 0.05, SHINE, LAMP)
		bead(hub + d * 0.036, 0.046, 0.046, TEAL, BRASS)


func mast(root: Node3D) -> void:
	# The shaft sits on a flared boot, fastened across the ridge cap.
	lathe(Vector3.ZERO, [Vector2(0.231, -0.512), Vector2(0.227, -0.32),
		Vector2(0.181, -0.221), Vector2(0.159, -0.177), Vector2(0.161, -0.036)], OLD, 12, BRASS)
	hoop(U * -0.297, 0.222, 0.014, GILT)
	hoop(U * -0.143, 0.166, 0.021, DEEP)
	var post := timber(root, "GablePost")
	post.set_meta("surface", "metal")
	shape(post, U * 0.525, Vector3(0.263, 1.91, 0.263))
	shape(post, U * 1.918, Vector3(0.412, 0.811, 0.445))
	lathe(Vector3.ZERO, [Vector2(0.164, -0.085), Vector2(0.165, 0.125), Vector2(0.133, 0.165),
		Vector2(0.098, 0.198), Vector2(0.064, 0.351), Vector2(0.038, 1.33)], DEEP, 12, BRASS)
	for a in [0.12, 0.18, 0.3, 0.81, 1.147, 1.335]:
		var radius: float = 0.073 if a >= 0.33 else 0.183 - a * 0.305
		hoop(U * a, radius, 0.022, GILT)
	lathe(Vector3.ZERO, [Vector2(0.055, 0.465), Vector2(0.106, 0.507), Vector2(0.142, 0.579),
		Vector2(0.145, 0.635), Vector2(0.097, 0.704), Vector2(0.048, 0.742)], OXIDE, 16, BRASS)
	hoop(U * 0.607, 0.144, 0.015, GOLD)
	bead(U * 1.389, 0.085, 0.083, GOLD, BRASS)
	for i in 4:
		_rose(radial(PI * 0.5 * i), i == 2)
	# Five little glass pendants hung below the compass.
	for i in 5:
		var c := lantern(i)
		var pin := R * c.x + U * 0.975
		beam(pin, pin - F * 0.251, 0.021, DEEP)
		beam(pin - F * 0.251, c + U * 0.078, 0.019, OLD)
		hoop(c, 0.104, 0.021, OLD, VERTICAL, 12)
		bead(c, 0.084, 0.091, SKY, BRASS)
		bead(c - U * 0.131, 0.031, 0.045, GILT, BRASS)
	put(root, "RoseAndWeights")


static func lantern(i: int) -> Vector3:
	return Vector3(0.34 * (i - 2), 0.534 + 0.09 * absi(i - 2), -0.251)


func light() -> ArrayMesh:
	lathe(Vector3.ZERO, [Vector2(0.001, -0.129), Vector2(0.104, -0.034), Vector2(0.105, 0.037),
		Vector2(0.001, 0.12)], GOLD, 10, LAMP)
	bead(-F * 0.093, 0.058, 0.076, SHINE, LAMP)
	return build()


# Offset elliptical sections. The two sides are hammered together along
# a tapering centre seam so the bird also reads end on.
func _shell(profile: Array, pigment: Color) -> void:
	for i in range(1, profile.size()):
		var p: Vector4 = profile[i - 1]
		var q: Vector4 = profile[i]
		var tint := pigment.lightened(0.035 * (i % 3))
		for j in 14:
			var a := radial(j * TAU / 14)
			var b := radial((j + 1) * TAU / 14)
			face(Vector3(p.w * a.x, p.y, p.x + p.z * a.z), Vector3(p.w * b.x, p.y, p.x + p.z * b.z),
				Vector3(q.w * b.x, q.y, q.x + q.z * b.z), Vector3(q.w * a.x, q.y, q.x + q.z * a.z),
				tint, BRASS)


func _plume(a: Vector3, b: Vector3, c: Vector3, d: Vector3, w: float, color: Color) -> void:
	var tip := a + U * 0.0007
	var seam := a
	var heel := a - U * 0.0007
	for i in range(1, 13):
		var t := i / 12.0
		var point := a.bezier_interpolate(b, c, d, t)
		var along := a.bezier_derivative(b, c, d, t).normalized()
		var width := w * sqrt(maxf(0.0001, sin(t * PI))) * (1.19 - 0.41 * t)
		var off := along.cross(R).normalized() * width
		var ridge := point + R * width * signf(a.x) * 0.39
		face(tip, seam, ridge, point + off, color, BRASS)
		face(seam, heel, point - off, ridge, color.darkened(0.18), BRASS)
		if w > 0.049:
			beam(tip, point + off, 0.008, GOLD, BRASS)
		tip = point + off
		heel = point - off
		seam = ridge


func rooster(parent: Node3D) -> MeshInstance3D:
	# The pivot is at bar level. The tail rides above the fletching and
	# the beak and head both look in the arrow's +Z direction.
	beam(-F * 0.974, F * 0.958, 0.049, DEEP, BRASS)
	var point := F * 1.095
	for s: float in [-1, 1]:
		var up := U * s
		var point_base := F * 0.745 + up * 0.153
		face(point, point_base, F * 0.808, F * 0.874 + R * 0.037, GOLD if s > 0 else OLD, BRASS)
		beam(point_base, point, 0.019, GOLD, BRASS)
		for j in 3:
			var start := F * (-0.56 - 0.117 * j)
			var end := start - F * 0.126 + up * 0.119
			face(start, end, end - 0.099 * F, start - 0.106 * F, OXIDE if j != 2 else GOLD, BRASS)
		var base := F * s * 0.073
		var knee := base + U * 0.105 - F * 0.052
		var foot := base + F * 0.063
		cord([foot + U * 0.016, knee, base + U * 0.239], 0.019, OLD, BRASS, 6)
		beam(foot - F * 0.04, foot + F * 0.079, 0.028, GILT)
		cord([F * s * 0.475, F * s * 0.326 - U * 0.027, F * s * 0.193 - U * 0.096,
			F * s * 0.146 - U * 0.15, F * s * 0.17 - U * 0.199,
			F * s * 0.234 - U * 0.196, F * s * 0.244 - U * 0.15], 0.014, OLD, BRASS)
	_shell([Vector4(0.054, 0.157, 0.01, 0.004), Vector4(0.054, 0.184, 0.125, 0.079),
		Vector4(0.023, 0.299, 0.264, 0.137), Vector4(0.004, 0.424, 0.361, 0.158),
		Vector4(0.016, 0.501, 0.346, 0.145), Vector4(0.087, 0.59, 0.244, 0.117),
		Vector4(0.162, 0.641, 0.142, 0.073), Vector4(0.212, 0.69, 0.02, 0.015)], RUSSET)
	_shell([Vector4(0.143, 0.358, 0.162, 0.112), Vector4(0.167, 0.471, 0.22, 0.147),
		Vector4(0.214, 0.615, 0.147, 0.141), Vector4(0.243, 0.731, 0.097, 0.111),
		Vector4(0.314, 0.845, 0.13, 0.106), Vector4(0.332, 0.92, 0.079, 0.076),
		Vector4(0.341, 0.942, 0.002, 0.002)], GILT)
	# Curved, slim, graduated patinated tail feathers.
	for k in 5:
		var u := k / 4.0
		_plume(Vector3(0.015, 0.391 + u * 0.063, -0.224), Vector3(0.024, 1.24 - u * 0.63, -0.473),
			Vector3(0.023, 1.024 - u * 0.47, -0.961), Vector3(0.004, 0.527 - 0.3 * u, -0.941 + 0.342 * u),
			0.056 + 0.008 * u, [DEEP, PATINA, OXIDE, TEAL, GILT][k])
	for s: float in [-1, 1]:
		var side := R * s
		for j in 5:
			var start := side * 0.119 + F * 0.098 + U * 0.487
			var end := side * 0.139 - F * (0.434 - 0.076 * j) + U * (0.525 - 0.074 * j)
			_plume(start, start + side * 0.119 + U * 0.135, end + F * 0.137 + side * 0.042, end,
				0.071, [DEEP, PATINA, OXIDE, TEAL, OLD][j])
		for j in 5:
			var z := 0.161 + 0.045 * j
			var x := 0.158 - 0.004 * j * j
			_plume(Vector3(s * 0.081, 0.834, 0.299), Vector3(s * 0.105, 0.738, z + 0.04),
				Vector3(s * x, 0.592, z), Vector3(s * (x + 0.01), 0.435, z - 0.011),
				0.024, GOLD if j % 2 else Color("e57d37"))
		var eye := side * 0.094 + F * 0.345 + U * 0.853
		bead(eye, 0.031, 0.036, SHINE)
		bead(eye + side * 0.025, 0.021, 0.023, DARK)
		bead(side * 0.035 + U * 0.737 + F * 0.373, 0.047, 0.072, VERMILION)
		face(side * 0.058 + F * 0.401 + U * 0.798, F * 0.599 + U * 0.806, F * 0.399 + U * 0.876,
			side * 0.057 + F * 0.381 + U * 0.853, GOLD, BRASS)
	beam(F * 0.371 + U * 0.807, F * 0.584 + U * 0.806, 0.03, GOLD, BRASS)
	for i in 4:
		var q := U * (0.938 + 0.014 * sin(1.47 * i)) + F * (0.383 - 0.058 * i)
		bead(q, 0.049, 0.081 + i * 0.007, VERMILION, BRASS)
		_plume(q + R * 0.009, q + F * 0.009, q + U * 0.064, q - F * 0.072 + U * (0.111 + i * 0.008),
			0.044, VERMILION)
	var piece := put(parent, "IntoTheWind")
	piece.position.y = BAR
	return piece
