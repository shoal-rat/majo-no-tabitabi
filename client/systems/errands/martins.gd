extends "res://systems/errands/bulletin.gd"
## Small neighbours under the eaves. A white rump, short fork and pointed
## hands of the wing separate a house martin from the long-tailed swallows.
const BACK := Color("18284a")
const SKY := Color("365487")
const INK := Color("131628")
const IVORY := Color("fff8e5")
const MUD := Color("987363")
const CLAY := Color("dcc098")
const LANDING := Vector3(0, 2.02497, 0.571)

var pair: Array[Node3D] = []
var _t := 0.0
var _home := false


func cups() -> void:
	var shelf := Vector3(0, 1.983, 0.368)
	block(shelf, Vector3(0.933, 0.052, 0.421), ASH, Basis.IDENTITY, FIR)
	block(shelf + F * 0.211, Vector3(0.953, 0.081, 0.022), SEA)
	block(shelf + F * 0.224 - U * 0.033, Vector3(0.957, 0.009, 0.011), EDGING, Basis.IDENTITY, BRASS)
	star(shelf + F * 0.229, 0.035, EDGING)
	# The clay is bonded to the cedar back and the little ceiling.
	# There is room for a visitor to sit below each entrance.
	for i in 5:
		block(Vector3(0.115 * (i - 2), 2.244, 0.213), Vector3(0.114, 0.479, 0.05),
			ASH.lerp(ROPE, 0.12 * (i % 3)), Basis.IDENTITY, FIR)
	block(Vector3(0, 2.481, 0.356), Vector3(0.689, 0.032, 0.297), OAK, Basis.IDENTITY, FIR)
	block(Vector3(0, 2.482, 0.506), Vector3(0.697, 0.03, 0.014), SEA)
	block(Vector3(0, 2.475, 0.515), Vector3(0.675, 0.006, 0.006), EDGING, Basis.IDENTITY, BRASS)
	for s: float in [-1.0, 1.0]:
		var p := Vector3(0.324 * s, 2.418, 0.291)
		hoop(p, 0.041, 0.008, BLUE, Basis(R, PI / 2.0), 12, BASE)
		for i in 2:
			var end := Vector3(0.375 * s, 1.971, 0.197 if i == 0 else 0.573)
			cord(PackedVector3Array([p - U * 0.039, end, end - U * 0.013 + R * 0.04 * s]), 0.011, BLUE, BASE, 6)
		button(shelf + Vector3(s * 0.381, 0, 0.231), 0.021, EDGING)
		beam(Vector3(0.28 * s, 2.029, 0.427), Vector3(0.28 * s, 2.164, 0.219), 0.037, OAK, FIR)
		button(Vector3(0.22 * s, 2.072, 0.241), 0.013, GILT)
		_nest(Vector3(0.156 * s, 2.465, 0.236), s)


func _shell(i: int, j: int, s: float) -> Vector3:
	# A half bowl with an almost flat back, flaring to meet the eave.
	# Offsetting alternate courses breaks the vertical seams.
	var top := 1.0 - clampf(absf(i - 10.0) * 0.5, 0.0, 1.0)
	var t := float(j) / 11.0
	var h := t
	if j != 0 and j != 11:
		h += 0.015 * sin(i * 13.61 + j * 2.1 + s * 4.28)
	if j == 7:
		h -= 0.048 * top
	elif j == 10:
		h += 0.058 * top
	var angle := (i - 10.0) * PI / 20.0
	var lip := j >= 7 and absi(i - 10) <= 2
	if i > 0 and i < 20:
		angle += (1.0 - absf(angle) / (0.5 * PI)) * (s * 0.152 + (0.0 if lip else
				0.061 * (1 - 2 * (j % 2)) + 0.033 * sin(j + 44.878 * i)))
	if lip and (j == 7 or j == 10):
		angle -= float(i - 10) * 0.048
	var roundness := sqrt(maxf(0.0, h * (2.0 - h)))
	var r := roundness * (0.131 + 0.014 * sin(t * PI)) * (1.0 + 0.021 * sin(17.7 * i + s * 1.32 + j))
	return Vector3(r * sin(angle) + 0.008 * sin(t * TAU + s), (h - 1.0) * (0.243 + 0.017 * s),
			r * cos(angle) * (1.418 + 0.062 * s) + 0.004 * sin(t * PI))


func _triangle(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	var start := _p.size()
	point(a, n, tint, BASE, 0.0)
	point(b, n, tint, BASE, 0.0)
	point(c, n, tint, BASE, 0.0)
	_tri.append_array(PackedInt32Array([start, start + 2, start + 1]))


func _nest(p: Vector3, s: float) -> void:
	# Reuse the exact same boundary on adjacent patches. Each pinch of
	# clay has a rounded crest, with a real recessed mouth near the top.
	var rows: Array[PackedVector3Array] = []
	for j in 12:
		var row := PackedVector3Array()
		for i in 21:
			row.append(p + _shell(i, j, s))
		rows.append(row)
	for j in 11:
		for i in 20:
			if i >= 8 and i < 12 and j >= 7 and j < 10:
				continue
			var a := rows[j][i]
			var b := rows[j][i + 1]
			var c := rows[j + 1][i + 1]
			var d := rows[j + 1][i]
			var first := sin(i * 17.31 + j * 32.742 + s)
			var second := sin(i * 133.91 - j * 43.157 + s)
			var color := MUD.lerp(CLAY, 0.33 + 0.125 * first + 0.126 * second + 0.02 * j)
			if j == 0:
				_triangle(c, d, a, color)
				continue
			var normal := (c - a).cross(d - b).normalized()
			var mid := (a + b + c + d) * 0.25 + normal * (0.0029 + 0.0014 * first)
			var left := mid + (a - b + d - c) * 0.095
			var right := mid + (b - a + c - d) * 0.095
			face(a, b, right, left, color.darkened(0.021))
			face(c, d, left, right, color)
			_triangle(d, a, left, color)
			_triangle(b, c, right, color)
	var mouth := PackedVector3Array()
	for i in range(8, 12):
		mouth.append(rows[7][i])
	for j in range(7, 10):
		mouth.append(rows[j][12])
	for i in range(12, 8, -1):
		mouth.append(rows[10][i])
	for j in range(10, 7, -1):
		mouth.append(rows[j][8])
	var centre := (rows[8][10] + rows[9][10]) * 0.5 - F * 0.061
	for i in mouth.size():
		var a := mouth[i]
		var b := mouth[(i + 1) % mouth.size()]
		var x := a.lerp(centre, 0.283)
		var y := b.lerp(centre, 0.283)
		face(a, b, y, x, MUD.darkened(0.144))
		_triangle(x, y, centre, INK)


func _body() -> void:
	# Individually shaded rings for the dark back, white rump and belly.
	var rings := PackedVector3Array([Vector3(-0.088, 0.069, 0.006), Vector3(-0.047, 0.062, 0.025),
		Vector3(-0.031, 0.06, 0.033), Vector3(-0.012, 0.059, 0.038), Vector3(0.02, 0.059, 0.043),
		Vector3(0.042, 0.065, 0.034), Vector3(0.059, 0.079, 0.022), Vector3(0.061, 0.09, 0.009)])
	for j in range(1, rings.size()):
		for i in 12:
			var a := float(i) * TAU / 12.0
			var b := float(i + 1) * TAU / 12.0
			var color := IVORY if (i >= 3 and i <= 8) or j == 2 else (SKY if i == 1 or i == 10 else BACK)
			face(_at(rings[j - 1], a), _at(rings[j], a), _at(rings[j], b), _at(rings[j - 1], b), color)
	for s: float in [-1.0, 1.0]:
		var rump := Vector3(0, 0.062, -0.061)
		face(rump, rump + Vector3(s * 0.024, 0, -0.014), rump + Vector3(s * 0.043, 0.013, -0.091),
			rump + Vector3(0, 0.004, -0.071), BACK)
		var toe := Vector3(0.013 * s, 0.003, 0.008)
		beam(toe, toe + Vector3(0, 0.022, -0.014), 0.005, OAK)
		beam(toe, toe + Vector3(0.004 * s, -0.002, 0.016), 0.004, OAK)


static func _at(ring: Vector3, angle: float) -> Vector3:
	return Vector3(ring.z * sin(angle), ring.y + ring.z * cos(angle), ring.x)


func _head() -> void:
	var h := Vector3(0, 0.016, 0)
	lathe(h, PackedVector2Array([Vector2(0.001, -0.026), Vector2(0.027, -0.019), Vector2(0.034, -0.007)]), IVORY, 12)
	lathe(h, PackedVector2Array([Vector2(0.034, -0.007), Vector2(0.035, 0.007), Vector2(0.029, 0.021),
		Vector2(0.016, 0.029), Vector2(0.001, 0.031)]), BACK, 12)
	lathe(h + F * 0.03 - U * 0.004, PackedVector2Array([Vector2(0.013, 0.0), Vector2(0.001, 0.027)]),
		INK, 6, BASE, Basis(R, PI / 2.0))
	for s: float in [-1.0, 1.0]:
		var eye := h + Vector3(0.026 * s, 0.004, 0.021)
		bead(eye, 0.008, 0.008, INK)
		bead(eye + Vector3(0.0039 * s, 0.003, 0.0047), 0.0026, 0.0026, IVORY, LAMP)


func _wing(s: float) -> void:
	var root := Vector3.ZERO
	var bow := Vector3(0.077 * s, 0.023, 0.01)
	var tip := Vector3(0.184 * s, 0.011, -0.051)
	var elbow := Vector3(0.092 * s, 0.016, -0.041)
	face(root, bow, elbow, Vector3(0.005 * s, -0.001, -0.04), BACK)
	face(bow, tip, elbow + Vector3(0.006 * s, 0, -0.011), elbow, SKY)
	for i in 7:
		var t := float(i) / 7.0
		var base := root.lerp(bow, t)
		var feather := Vector3(s * (0.011 + 0.163 * t), 0.011 * sin(t * 2.02), -0.069 - 0.005 * sin(t * 3.1))
		face(base, base + bow * 0.14, feather + R * s * 0.021, feather, BACK if i % 2 else SKY.darkened(0.21))


func _part(parent: Node3D, mat: Material, at: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = build()
	m.material_override = mat
	m.visibility_range_end = 27.0
	parent.add_child(m)
	m.position = at
	return m


func setup(on: Node3D, mat: Material) -> void:
	_body()
	var body := _part(on, mat, LANDING)
	var face_builder = get_script().new()
	face_builder._head()
	face_builder._part(body, mat, Vector3(0, 0.071, 0.042))
	for s: float in [-1.0, 1.0]:
		var builder = get_script().new()
		builder._wing(s)
		builder._part(body, mat, Vector3(0.032 * s, 0.075, 0.021))
	pair.append(body)
	var other := body.duplicate() as Node3D
	on.add_child(other)
	pair.append(other)
	# Dressing the street can span several frames. The loaded flag
	# alone will reveal the birds once their shelf is in the scene.
	settled(false, false)


func settled(done: bool, back: bool) -> void:
	_home = done
	_t = 4.0 if back else -0.908
	for member in pair:
		member.visible = done and back
	tick(0.0)


func tick(dt: float) -> void:
	if not _home or pair.is_empty():
		return
	_t += dt
	for i in 2:
		var body := pair[i]
		var side := -1.0 if i == 0 else 1.0
		var now := _t - 0.42 * i
		body.visible = now >= 0.0
		if now < 0.0:
			continue
		var perch := LANDING + R * side * 0.156
		var away := 1.0 - smoothstep(0.0, 1.058, now)
		var bank := -side * away * 0.36
		var x := side * (0.62 + away * 0.585) * away
		var direction := PI + side * (0.23 + 0.34 * away)
		# Once in a while the right-hand bird makes a single pass.
		# The loop is banked and follows its tangent in plan.
		if now > 8.5 and i == 1:
			var phase := fmod(now - 8.5, 19.76)
			if phase < 2.12:
				var a := phase * PI / 2.12
				away = sin(a)
				x = 0.74 * sin(a * 2.0)
				direction = atan2(1.48 * cos(a * 2.0), 2.47 * cos(a))
				bank = 0.527 * sin(a * 2.0)
		var air := smoothstep(0.0, 0.179, away)
		var nod := sin(3.34 * now + side * 1.3) * 0.084
		var lift := 0.42 * away + 0.43 * smoothstep(0.127, 0.564, away)
		body.position = perch + Vector3(x, lift + air * sin(14 * now) * 0.037, away * 2.47)
		# A perched martin nods from the neck. Keep both toes on the
		# thin rim as the bird looks down, with pitch reserved for flight.
		body.rotation = Vector3((0.053 + 0.098 * away) * air,
			lerp_angle(side * 0.624, direction, air), bank)
		var head: Node3D = body.get_child(0)
		head.rotation = Vector3(nod * 1.6, tanh(4.5 * sin(1.783 * now + side)) * 0.631 * (1.0 - air), 0)
		for j in 2:
			var hand: Node3D = body.get_child(j + 1)
			var s := -1.0 if j == 0 else 1.0
			var flap := 0.958 * sin(42.0 * now + side * 1.1)
			hand.basis = Basis(U, s * (1.292 - air * 1.213)) * Basis(F, s * lerpf(-0.174, flap, air))
