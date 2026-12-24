extends "res://systems/world/outcrop.gd"
## Rural places. Everything here is small set dressing on the dimensions of
## the project's existing buildings and props. Keep the door and gap axes free.
const POTTERY := Color("bc6351")
const CLOVER := Color("428158")
const BLUE := Color("509bc3")
const FLAX := Color("dcb55b")
const MILK := Color("fff3d4")
const BOARD := Color("9d654a")
const WHEEL := Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP)
var variant := 0
var trunk := Transform3D.IDENTITY


func _patch(x: float, z: float, size: float, tint: Color) -> void:
	var p := foot(x, z)
	tuft(p - U * 0.06, size * 1.43, int(x * z) + variant, CLOVER)
	flowers(p + U * 0.15 * size, size, variant, tint)


func _basket(p: Vector3, s: float, hue: Color) -> void:
	lathe(p, PackedVector2Array([Vector2(0.19, 0) * s, Vector2(0.29, 0.34) * s,
		Vector2(0.01, 0.34) * s]), BOARD, 10)
	for k in 5:
		hoop(p + U * s * (0.055 + 0.071 * k), s * (0.205 + 0.02 * k), 0.023 * s, ROPE, Basis.IDENTITY, 10, BASE)
	for j in 9:
		var q := p + s * (U * (0.35 + 0.07 * float(j == 0)) + radial(j * 2.4) * (0.19 if j > 0 else 0.0))
		bead(q, 0.088 * s, 0.088 * s, hue if j % 3 else HONEY)
		if j % 2 == 0:
			leaf(q + U * 0.067, radial(j) * 0.103 + U * 0.068, 0.055, LEAF, U)


func _canopy(p: Vector3, width: float, tint: Color) -> void:
	var step := width / 9.0
	for i in 9:
		var a := p + R * (i - 4.5) * step
		var m := a + F * 0.61 - U * 0.31
		var b := m + F * 0.52 - U * 0.16
		var d := R * step
		var color := tint if i % 2 == 0 else CREAM
		face(a, m, m + d, a + d, color)
		face(m, b, b + d, m + d, color)
		face(b, b + d, b + d * 0.86 - U * 0.19, b + d * 0.14 - U * 0.19, color, SILK, 0.0, 0.093)
	for side in [-1.0, 1.0]:
		var a: Vector3 = p + R * (width * 0.48 * side)
		beam(a - U * 1.04, a + F * 1.11 - U * 0.49, 0.081, OAK)
		beam(a, a + F * 1.1 - U * 0.49, 0.044, IRON)
	beam(p - R * width * 0.53 + Vector3(0,-0.47,1.12), p + R * width * 0.53 + Vector3(0,-0.47,1.12), 0.073, OAK)


func _curtain(p: Vector3, width: float, depth: float, tint: Color) -> void:
	for i in 7:
		var q := p + R * (i - 3.5) * width / 7.0
		var a := q + F * sin(2.46 * i) * 0.047
		var b := q + R * width / 7.0 + F * sin(2.46 * (i + 1)) * 0.047
		for j in 4:
			var low_v := j / 4.0
			var high_v := (j + 1) / 4.0
			var d := Vector3(0, -depth, 0.12)
			face(a + d * low_v, b + d * low_v, b + d * high_v, a + d * high_v,
				tint if j != 2 else CREAM, SILK, low_v * 0.23, high_v * 0.23)


func _washing(a: Vector3, b: Vector3) -> void:
	for p in [a, b]:
		beam(p - U * 0.21, p + U * 2.73, 0.115, BOARD)
		hoop(p + U * 2.6, 0.083, 0.03, ROPE)
		bead(p + U * 2.79, 0.108, 0.13, OAK)
		_patch(p.x, p.z, 1.47, PINK)
	swag(a + U * 2.61, b + U * 2.61, 0.31, 0.023, DARK)
	for j in 6:
		var t := (j + 0.5) / 6.0
		var top := a.lerp(b, t) + U * (2.61 - t * (1.0 - t) * 1.24)
		_curtain(top, 0.81, 0.64 + 0.45 * (j % 3), [BLUE, MILK, POTTERY, ROPE][(j + variant) % 4])
		for s in [-1, 1]:
			beam(top + R * s * 0.287 + U * 0.044, top + R * s * 0.287 - U * 0.14, 0.043, ROPE)


func _house(w: float, d: float, h: float, tone: Color) -> void:
	var floor_y := -INF
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			floor_y = maxf(floor_y, foot(sx * w * 0.5, sz * d * 0.5).y + 0.25)
	var door := Vector3(-w * 0.18, floor_y, 0.5 * d + 0.092)
	_canopy(door + U * 2.62, 2.52, tone)
	for sd in [-1, 1]:
		var q: Vector3 = door + R * sd * 1.17
		beam(q - U * 0.11, q + U * 2.58, 0.106, DARK)
		beam(q + U * 2.37, q + F * 0.57 + U * 2.37, 0.07, OAK)
		lamp(q + F * 0.47 + U * 2.01, 1.26)
		var p := foot(q.x, q.z + 0.58)
		pot(p, 1.56, sd + variant, MAUVE if sd > 0 else PINK)
		var corner := Vector3(sd * (w * 0.5 - 0.25), floor_y + h - 0.047, 0.5 * d + 0.087)
		ivy(corner, h * 0.91, sd)
		ivy(corner - R * sd * 0.32, h * 0.59, sd + 1)
		for sign_z in [-1, 1]:
			var end := Vector3((w * 0.5 + 0.12) * sd, floor_y + h, sign_z * (d * 0.5 - 0.33))
			ivy(end, h + 0.11, variant + sd, R * sd)
			_patch(end.x + sd * 0.32, end.z, 1.91, HONEY)
		var mid := Vector3(sd * w * 0.25, floor_y + h * 0.58, -0.5 * d - 0.185)
		block(mid - U * 0.62, Vector3(1.17, 0.26, 0.29), tone)
		flowers(mid - U * 0.54, 1.5, sd, HONEY)
	# steps she can walk, from the sill down to where they meet the ground; a door as high as the cove's opens on a deck
	var rise := door.y - foot(door.x, door.z + 0.34).y
	var run := 0.44 if rise < 1.6 else 0.32
	for j in ceili(rise / 0.36) + 2 if rise < 3.2 else 0:
		var q := foot(door.x, door.z + 0.34 + run * j)
		var top := door.y - rise / ceilf(rise / 0.36) * (j + 0.3)
		if top < q.y + 0.03:
			break
		block(q + U * ((top - q.y) * 0.5 - 0.05), Vector3(1.73 + 0.06 * j, top - q.y + 0.1, run + 0.04), FELSIC)
	for j in 2:
		_basket(foot(w * 0.34 + j * 0.83, d * 0.5 + 0.79), 1.24, PINK if j else HONEY)


func farm() -> void:
	var tone: Color = [CLOVER, POTTERY, BLUE, TEAL][variant % 4]
	_house(9.0, 6.0, 4.6, tone)
	_washing(foot(-10.84, 4.15), foot(-4.03, 4.15))
	# Climbing beans on two staggered rows of tied poles.
	for i in 4:
		var p := foot(1.94 + i * 1.26, 7.92)
		for sd in [-1, 1]:
			var q := foot(p.x, p.z + 0.53 * sd)
			beam(q - U * 0.13, p + U * 1.93, 0.05, OAK)
			_patch(q.x, q.z, 1.38, MAUVE)
		ivy(p + U * 1.79, 1.38 + 0.23 * sin(i * 3.8), i)
		hoop(p + U * 1.81, 0.07, 0.022, ROPE)
		if i:
			beam(foot(p.x - 1.26, p.z) + U * 1.83, p + U * 1.83, 0.081, BOARD)
	sunflowers(-8.9, 8.31, 8)
	# A spare wheel leaning at the barn door.
	var axle := foot(9.54, -3.64) + U * 0.74
	var frame := Basis(F, -0.22) * WHEEL
	hoop(axle, 0.73, 0.074, OAK, frame, 14, BASE)
	hoop(axle, 0.784, 0.034, IRON, frame, 14)
	bead(axle, 0.116, 0.125, GILT)
	for j in 10:
		beam(axle, axle + frame * radial(j * TAU / 10) * 0.71, 0.057, BOARD)


func hermit() -> void:
	_house(5.4, 4.2, 2.5, CLOVER)
	for k in 6:
		var p := foot(-3 + k * 1.3, 5.2)
		flowers(p + U * 0.36, 1.89, k, HONEY if k % 2 else PINK)
	sunflowers(3.5, -2.73, 5)


func sunflowers(x: float, z: float, count: int) -> void:
	for k in count:
		var p := foot(x + k * 0.63, z + 0.53 * sin(k * 2.3))
		var h := 1.48 + 0.35 * sin(k * 2.71 + variant)
		var c := p + U * h + F * 0.18
		beam(p - U * 0.17, c, 0.044, LEAF)
		var normal := Vector3(0.54 * sin(k * 4.79), 0.67, 1.0).normalized()
		var b := axis_basis(normal)
		for j in 17:
			var d := b * radial(j * TAU / 17)
			leaf(c, d * (0.27 + 0.034 * sin(3.2 * j)) + normal * (0.051 + 0.042 * sin(j * 2.41)), 0.057, HONEY if j % 2 else Color("ffe459"), normal)
		lathe(c, PackedVector2Array([Vector2(0.081, -0.051), Vector2(0.127, 0.032),
			Vector2(0.103, 0.069), Vector2(0.001, 0.086)]), OAK, 12, GREEN, b)
		for j in 21:
			var u := b * radial(j * 2.39996)
			var t := sqrt((j + 0.3) / 21.0)
			var seed := c + normal * (0.086 - 0.019 * t * t) + u * 0.102 * t
			leaf(seed, u * 0.017 + normal * 0.018, 0.013, HONEY if j % 3 else CREAM, normal)
		for j in 6:
			var d := radial(j * 2.4)
			leaf(p.lerp(c, 0.19 + 0.117 * j), d * 0.33 + U * 0.176, 0.131, LEAF if j % 2 else LIME, d)


func apiary() -> void:
	for j in 7:
		var p := radial(j / 7.0 * 2.8 - 1.4) * 6.14 - F * 2.0
		_patch(p.x, p.z, 2.51, PINK if j % 2 else MAUVE)
		_patch(p.x - 0.78, p.z + 0.41, 1.94, CREAM)
	sunflowers(-3.1, -3.73, 11)
	for i in 3:
		_basket(foot(2.3 + i * 0.94, -1.23), 1.26, HONEY)


func shepherd() -> void:
	# Split thatch bundles and a twisted line binding the eaves.
	for k in 58:
		var d := radial(k * TAU / 58.0)
		var a := U * (1.82 + 0.048 * cos(k * 1.7)) + d * 3.117
		var b := U * 2.57 + d * 2.5
		var s := U.cross(d) * 0.146
		face(a - s, a + s, b + s * 0.68, b - s * 0.68, FLAX if k % 3 else ROPE)
		if k % 2 == 0:
			beam(a - U * 0.065, b, 0.044, ROPE)
	for h in [1.91, 2.03]:
		hoop(U * h, 3.156, 0.043, ROPE, Basis.IDENTITY, 40, BASE)
	for sd in [-1, 1]:
		var p := Vector3(0.83 * sd, 1.86, 2.49)
		beam(p, p + F * 0.42, 0.071, OAK)
		lamp(p + F * 0.39 - U * 0.35, 1.11)
		pot(foot(sd * 1.16, 2.79), 1.57, sd, HONEY)
		ivy(Vector3(sd * 1.81, 1.94, 2.04), 1.57, sd)
	# Washed fleece hanging off a rail, skeins piled at its foot.
	var a := foot(-4.76, 1.4)
	var b := foot(-2.52, 1.4)
	for p in [a, b]:
		beam(p - U * 0.23, p + U * 1.52, 0.12, BOARD)
	beam(a + U * 1.43, b + U * 1.43, 0.14, OAK)
	_curtain(a.lerp(b, 0.45) + U * 1.46, 1.33, 1.04, TEAL)
	for k in 3:
		var p := foot(-3.05 - k * 0.56, 2.04)
		bead(p + U * 0.28, 0.35, 0.29, MILK)
		hoop(p + U * 0.23, 0.345, 0.041, ROPE)


func charcoal() -> void:
	# Log rings and tied bundles, a suspended kettle at the lean-to.
	var a := foot(-5.0, 4.3)
	var b := foot(-0.9, 4.3)
	for q in [a, b]:
		beam(q - U * 0.19, q + U * 2.146, 0.096, DARK)
		beam(q + U * 2.04, q + U * 1.89 + F * 1.31, 0.088, OAK)
	beam(a + U * 2.09, b + U * 2.09, 0.078, OAK)
	lamp(a + Vector3(0.41, 1.72, 0), 1.27)
	for k in 6:
		var p := a.lerp(b, 0.29 + 0.11 * k) + U * 2.09
		beam(p, p - U * 0.46, 0.025, ROPE)
		for j in 5:
			leaf(p - U * 0.38, radial(j * 2.4) * 0.18 - U * 0.26, 0.073, ROPE if j % 3 == 0 else MOSS)
	var c := foot(-1.32, 2.07)
	for j in 3:
		beam(c + radial(TAU * j / 3) * 0.89 - U * 0.23, c + U * 1.65, 0.085, OAK)
	beam(c + U * 1.69, c + U * 0.91, 0.039, IRON)
	lathe(c, PackedVector2Array([Vector2(0.02,0.34),Vector2(0.36,0.41),
		Vector2(0.43,0.69),Vector2(0.34,0.8),Vector2(0.01,0.8)]), SLATE, 10)
	hoop(c + U * 0.791, 0.35, 0.025, ROPE)
	bead(c + U * 0.853, 0.117, 0.078, IRON)
	for j in 10:
		rock(c + radial(j * TAU / 10) * 0.51, Vector3(0.19, 0.17, 0.21), SHALE, j)
	for j in 4:
		var p := foot(4.8 + j * 0.56, 4.47)
		var frame := axis_basis(F)
		lathe(p + U * 0.24, PackedVector2Array([Vector2(0.02, -0.78), Vector2(0.23, -0.78), Vector2(0.25, 0.78)]), BOARD, 8, BASE, frame)
		lathe(p + U * 0.24, PackedVector2Array([Vector2(0.25, 0.78), Vector2(0.01, 0.785)]), FLAX, 8, BASE, frame)
		for end in [-1, 1]:
			hoop(p + U * 0.24 + F * end * 0.55, 0.24, 0.026, ROPE, frame, 9, BASE)


func tower() -> void:
	for i in 4:
		var a := PI * (i + 0.5) / 2.0
		var d := radial(a)
		banner(d * 3.69 + U * 19.51, 1.81, 5.65, TEAL if i % 2 else RED, a)
		if not low:
			for j in 3:
				var axis := radial(a + 0.27 + j * 0.12)
				ivy(axis * 3.68 + U * 13.11, 3.73 + 0.85 * sin(j + i), j, axis)
			var p := d * 4.73
			spill(p, 1.55, 5, i)
			_patch(p.x, p.z, 2.08, MAUVE)
	for i in 2:
		var p := Vector3(2.61 * (1 if i else -1), 19.8, 2.49)
		beam(p, p + U * 4.45, 0.118, OAK)
		bead(p + U * 4.46, 0.163, 0.27, GILT, BRASS)
		banner(p + U * 4.33 + R * 0.87, 1.56, 2.69, RED if i else TEAL)


func aqueduct() -> void:
	var high := -INF
	for k in 30:
		high = maxf(high, foot(0, -135.0 + k * 9.2).y)
	for k in 29:
		var z := -135.0 + k * 9.2
		var top := high + 9.0 - k * 2.2 / 29.0
		if k in [10, 11, 21]:
			spill(Vector3(0, 0, z + 4.6), 4.17, 12, k)
			continue
		for s in [-1, 1]:
			var outward: Vector3 = R * s
			var base := foot(s * 1.23, z)
			var b := Basis(U, PI / 2)
			block(base + U * 0.23, Vector3(2.88, 0.84, 0.66), FELSIC, b, BED)
			block(base + U * 0.71, Vector3(2.98, 0.15, 0.73), STONE, b)
			if k % 2 == 0:
				_patch(base.x + s * 0.42, z, 2.04, MAUVE)
			if k % 3 == 0:
				spill(base + outward, 1.72, 5, k)
			# Broken bays keep the original opening. Ivy starts under the
			# lip only on surviving spans, away from the walking surface.
			var q := Vector3(1.19 * s, top - 0.17, z + 4.6)
			if (k + s) % 4 != 0:
				for j in 3:
					ivy(q + F * (j * 0.34 - 0.35), 1.64 + 0.88 * sin(k * 7 + j * 1.66), k + j, outward)
			var p := q + F * 2.35 + U * 0.54
			tuft(p, 1.84, k)
			# Carved projecting keystone with a turquoise diamond.
			block(q - U * 0.32, Vector3(0.58, 0.89, 0.21), STONE, b)
			block(q - U * 0.39 + outward * 0.121, Vector3(0.266, 0.266, 0.06), TEAL, b * Basis(F, 0.785))


func boat() -> void:
	_house(5, 7, 2.6, BLUE)
	# The storage floor sits far above the foreshore on this slope.
	# Add battered piers, a timber gallery and broken tide laths.
	var deck := 5.5 - frame_world.origin.y
	for k in 7:
		var x := (k - 3) * 0.89
		var p := foot(x, 3.87)
		beam(p - U * 0.47, Vector3(x, deck + 0.16, 3.87), 0.193, OAK)
		for y in [deck - 1.35, deck - 0.31]:
			block(Vector3(x, y, 3.87), Vector3(0.22, 0.119, 0.219), IRON)
		if k % 2 == 0 and k < 6:
			beam(p, Vector3(x + 1.78, deck - 0.24, 3.87), 0.164, BOARD)
			beam(foot(x + 1.78, 3.87), Vector3(x, deck - 0.24, 3.87), 0.164, BOARD)
		if k % 2 == 0:
			beam(Vector3(x, deck, 4.29), Vector3(x, deck + 0.95, 4.29), 0.114, OAK)
			hoop(Vector3(x, deck + 0.88, 4.29), 0.077, 0.032, ROPE)
		if k > 0 and k % 2 == 0:
			swag(Vector3(x - 1.78, deck + 0.84, 4.29), Vector3(x, deck + 0.84, 4.29), 0.27, 0.039, ROPE)
	for k in 5:
		block(Vector3(0, deck, 3.67 + k * 0.17), Vector3(5.74, 0.14, 0.158), BOARD if k % 2 else OAK)
	for s in [-1, 1]:
		lamp(Vector3(2.67 * s, deck + 1.29, 4.29), 1.54)
		for j in 6:
			var p := foot(s * 2.73, -1.6 + 0.92 * j)
			rock(p - U * 0.68, Vector3(1.06, 1.73, 1.27), SHALE, j)
	for k in 8:
		var q := Vector3(-3.9 + k * 0.58, -0.67 - frame_world.origin.y, 6.064)
		bead(q, 0.14, 0.12, CREAM if k % 2 == 0 else POTTERY)


func pond() -> void:
	# Freshwater iris and reed clumps around the existing lily pads.
	for k in 31:
		if k in [1, 2, 3, 10, 11, 24, 25]:
			continue
		var d := radial(k * TAU / 31)
		var p := d * (7.85 + 1.19 * sin(k * 1.3))
		var y := 35.894 - frame_world.origin.y
		var q := foot(p.x, p.z)
		if q.y < y - 0.47:
			continue
		tuft(q, 1.96, k, CLOVER)
		for j in 6:
			var a := radial(j * 2.4)
			var b := q + a * 0.34 + U * (0.82 + 0.43 * sin(k + j * 4.7))
			beam(q - U * 0.13, b, 0.02, LEAF)
			if j % 2 == 0:
				bead(b, 0.041, 0.16, OAK)
			else:
				for i in 4:
					leaf(b, radial(i * TAU / 4) * 0.146 + U * 0.13, 0.077, MAUVE if k % 2 else HONEY, U)
		if k % 3 == 1:
			rock(q, Vector3(0.72, 0.42, 0.55), SHALE, k)
	_motes(Vector3.ZERO, 11.4, 29)


func _shrooms(p: Vector3, n: int, variant_seed: int) -> void:
	for i in n:
		var d := radial(i * 2.4 + variant_seed) * (0.16 + 0.73 * i / n)
		var q := foot(p.x + d.x, p.z + d.z)
		var s := 0.76 + 0.37 * sin(i * 3.7 + variant_seed)
		lathe(q, PackedVector2Array([Vector2(0.068,-0.08) * s, Vector2(0.036,0.264) * s]), CREAM, 6)
		lathe(q, PackedVector2Array([Vector2(0.024,0.18) * s, Vector2(0.17,0.195) * s,
			Vector2(0.153,0.253) * s, Vector2(0.117,0.304) * s, Vector2(0.012,0.34) * s]), POTTERY if i % 3 else FLAX, 12)
		for j in 12:
			var rim := radial(j * TAU / 12)
			leaf(q + U * s * 0.171, (rim * 0.155 + U * 0.024) * s, 0.014 * s, CREAM, -U)
		for j in 3:
			var q1 := q + (U * 0.301 + radial(j * 2.1) * 0.113) * s
			bead(q1, 0.026 * s, 0.018 * s, CREAM)


func _motes(p: Vector3, width: float, n: int) -> void:
	for j in n:
		var d := radial(j * 2.4) * width * sqrt((j + 0.2) / n)
		var a := foot(p.x + d.x, p.z + d.z)
		bead(a + U * (1.47 + 0.67 * cos(j * 1.8)), 0.026, 0.032, HONEY, 8, j * 2.17)


func snag() -> void:
	for j in 8:
		var d := radial(j * 2.4) * (1.5 + 0.87 * j)
		var p := foot(d.x, d.z)
		_shrooms(p, 4, j)
		tuft(p, 2.07, j)
		if j % 2 == 0:
			rock(p - U * 0.076, Vector3(1.14,0.56,0.89), MOSS, j)
	_motes(Vector3.ZERO, 7.7, 29)


# The imported fallen oak is 22.6 m along local X. Its two twig tips
# meet the ground while the heartwood is suspended 2.4 m above it.
# Wrap the beam in fluted bark with a hollow, splintered root plate.
func _heartwood() -> void:
	var rings: Array[PackedVector3Array] = []
	for k in 17:
		var rim := PackedVector3Array()
		var t := k * 0.0625
		var x := lerpf(-10.24, 11.04, t)
		var y := 2.35 + 0.067 * sin(x * 0.88)
		for j in 16:
			var a := TAU * j / 16.0
			var r := 0.198 + 0.52 * t + 0.38 * t ** 8 + 0.037 * cos(j * 3.1 + k * 0.53)
			var split := 0.34 * sin(j * 7.93) if k == 16 else 0.0
			rim.append(trunk * Vector3(x + split, y + cos(a) * r, 0.16 + sin(a) * r))
		rings.append(rim)
	for j in 16:
		var b := (j + 1) % 16
		var col := Color("4c3839").lerp(Color("785140"), 0.46 + 0.36 * sin(j * 2.73))
		for k in 16:
			var q := rings[k]
			var m := rings[k + 1]
			var moss := (j < 3 or j > 13) and (sin(k * 0.92 + j) > -0.26)
			face(q[j], q[b], m[b], m[j], MOSS if moss else col, 9)
			if moss and k % 2 == 0:
				tuft(q[j], 0.82, k + j, CLOVER)
		var end := trunk * Vector3(11.04, 2.35, 0.16)
		var h := end.lerp(rings[16][j], 0.65)
		var i := end.lerp(rings[16][b], 0.65)
		face(rings[16][j], rings[16][b], i, h, ROPE if j % 3 else BOARD)
		face(h, i, i - R * 0.89, h - R * 0.89, DARK.darkened(0.36))
	# Taper the load-bearing roots down the actual hillside.
	for j in 9:
		var a := j * 2.4
		var p := trunk * Vector3(9.64 + 0.68 * sin(a), 2.51, 0.16 + 0.49 * cos(a))
		var q := foot(9.57 + 2.9 * sin(a), 3.41 * cos(a)) - U * 0.24
		var bend := p.lerp(q, 0.59) + U * (0.63 * sin(a + 0.7)) + R * 0.42
		var first := bend - p
		var last := q - bend
		lathe(p, PackedVector2Array([Vector2(0.49,0), Vector2(0.279,first.length())]), Color("644437"), 8, BASE, axis_basis(first.normalized()))
		bead(bend, 0.286, 0.286, OAK)
		lathe(bend, PackedVector2Array([Vector2(0.28,0), Vector2(0.081,last.length())]), Color("5a4034"), 7, BASE, axis_basis(last.normalized()))
		spill(q, 1.17, 4, j)
	var base := foot(-7.4, 0.06)
	rock(base, Vector3(1.83, maxf(0.7, (trunk * Vector3(-7.4, 2.21, 0)).y - base.y), 1.47), SHALE, 432)
	# Split the supporting rock into staggered shoulders on the uphill face.
	for j in 7:
		var d := radial(1.83 * j) * 1.41
		var q := foot(base.x + d.x, base.z + d.z)
		var h := maxf(0.48, (trunk * Vector3(-7.4, 1.19 + 0.56 * cos(j * 2.16), 0)).y - q.y)
		rock(q, Vector3(0.83, h, 0.71), SHALE.lerp(MOSS, 0.29 + 0.071 * j), j)
		tuft(q + U * (h - 0.16), 1.82, j)
		ivy(q + U * (h - 0.12) + d * 0.49, 1.14, j, d.normalized())
	spill(base, 2.68, 15, 421)
	for k in 6:
		var x := 1.5 + 1.26 * k
		if k != 3:
			ivy(trunk * Vector3(x, 2.49, 0.48 + x * 0.031), 1.07 + 0.66 * sin(k * 2.7), k)


func fallwood() -> void:
	_heartwood()
	for j in 12:
		var p := foot((j - 6) * 1.33, 0.93 * sin(j * 3.74))
		_shrooms(p, 5, j)
		tuft(p, 2.74, j)
		if j % 3 == 0:
			spill(p, 0.91, 3, j)
	_motes(Vector3.ZERO, 6.12, 27)


func rockfall() -> void:
	for j in 9:
		var d := radial(j * 2.4) * (2.49 + 0.54 * j)
		spill(d, 1.69, 7, 87 + j)
		var q := foot(d.x, d.z)
		if j % 3 == 0:
			_shrooms(q, 6, j)
		tuft(q, 1.93, j)


func cairn() -> void:
	# A flaking path marker and alpine flowers; keep the summit free.
	spill(Vector3.ZERO, 2.07, 13, variant)
	for k in 4:
		var d := radial(variant + k * 1.51) * (0.86 + 0.27 * k)
		_patch(d.x, d.z, 1.68, PINK if (variant + k) % 2 else HONEY)
	var p := foot(1.12, -0.46)
	beam(p - U * 0.15, p + U * 1.54, 0.079, BOARD)
	for i in 3:
		hoop(p + U * (1.3 + i * 0.067), 0.064, 0.026, ROPE, Basis.IDENTITY, 6, BASE)
	var tint := BLUE if variant % 2 else RED
	face(p + U * 1.26, p + U * 1.39, p + Vector3(0.58, 1.32, 0.02), p + Vector3(0.61, 1.19, 0.02), tint, SILK, 0.0, 0.19)
	bead(p + U * 1.56, 0.067, 0.089, GILT, BRASS)


func dolmen() -> void:
	for j in 3:
		var p := Vector3(-1.4 + j * 1.32, 2.55, 1.68 - absi(j - 1) * 0.28)
		ivy(p, 1.09 + j * 0.23, j)
	for j in 8:
		var d := radial(2.4 * j) * 2.44
		_patch(d.x, d.z, 2.31, MAUVE if j % 2 else CREAM)
		spill(d * 1.48, 1.68, 5, j)
	_motes(Vector3.ZERO, 4.3, 21)


func bench() -> void:
	# A forgotten travel journal, pencil and a basket. Leave most of
	# the seat and the approach to the view unobstructed.
	var p := Vector3(-0.56, 0.529, 0.015)
	var b := Basis(U, 0.22)
	block(p, Vector3(0.41,0.048,0.296), RED, b)
	block(p + U * 0.03, Vector3(0.388,0.027,0.27), CREAM, b)
	block(p + U * 0.051, Vector3(0.41,0.014,0.296), TEAL, b)
	block(p + U * 0.062, Vector3(0.092,0.006,0.094), GILT, Basis(U, 1.0), BRASS)
	beam(p + Vector3(0.24,0.002,-0.11), p + Vector3(0.27,0.003,0.14), 0.021, HONEY)
	_basket(foot(1.31, 0.26), 1.24, PINK)
	for side in [-1, 1]:
		for j in 3:
			_patch(side * (1.42 + 0.61 * j), -0.43 + j * 0.39, 1.71, CREAM if j % 2 else MAUVE)


func swing() -> void:
	# A supporting limb runs through both existing rope anchors. Only
	# the branch gets decoration. The hanging seat remains a moving part.
	var p := foot(2.6, 0) + U * 5.0
	var axis := Basis(U, 0.4) * R
	cord(PackedVector3Array([U * 3.59, Vector3(0.86, 4.57, 0.28), p - axis * 0.96,
		p, p + axis * 1.12, p + axis * 1.97 + U * 0.58]), 0.16, DARK, BASE, 7)
	for side in [-1.0, 1.0]:
		for j in 3:
			hoop(p + axis * (0.42 * side + 0.054 * (j - 1)), 0.178, 0.028, ROPE, axis_basis(axis), 9, BASE)
		ivy(p + axis * 1.07 * side, 1.24, 3)
		_patch(2.6 + side * 1.33, 0.39, 1.92, MAUVE)
	for k in 7:
		var d := radial(k * 2.4) * 1.26
		_patch(d.x, d.z, 1.78, CREAM if k % 2 else PINK)
	_motes(Vector3.ZERO, 4.89, 16)


func grove() -> void:
	for i in 13:
		var d := radial(i * 2.4) * (7.12 + 0.79 * cos(i * 1.8))
		_shrooms(d, 4, i)
		tuft(foot(d.x, d.z), 3.46, i)
		_patch(d.x + 0.5, d.z, 2.34, MAUVE if i % 2 else CREAM)
	_motes(Vector3.ZERO, 12.4, 44)


func roadside() -> void:
	for sd in [-1, 1]:
		var q := foot(0.91 * sd, -0.21)
		var a := q + U * 1.29
		beam(q - U * 0.18, a, 0.071, BOARD)
		beam(a, a + F * 0.36, 0.055, DARK)
		lamp(a + F * 0.29 - U * 0.31, 1.04)
		spill(q, 0.84, 4, sd)
		_patch(q.x + 0.49 * sd, -0.17, 1.59, PINK if variant % 2 else MAUVE)
	_motes(Vector3.ZERO, 2.7, 7)


# Dress the ground around the existing ornaments in place_detail.gd.
func mills() -> void:
	# The cottage sits on the hillside with its own yaw. Use the rotated
	# footprint for the plinth height and the steps below the high door.
	var house := Transform3D(Basis(U, 0.5), Vector3(-4, 0, 17))
	var start := _p.size()
	var site := frame_world
	frame_world = site * house
	_house(6.0, 4.4, 2.8, TEAL)
	frame_world = site
	for i in range(start, _p.size()):
		_p[i] = house * _p[i]
		_n[i] = house.basis * _n[i]
	# The sculpt's short tail beams end in mid-air. Run a winding pole
	# from the cap to a wheel on the measured uphill side, behind the sails.
	for mill in [[0, 0, 0.6, 1.15], [-17, 9, 0.3, 0.92], [14, 13, 0.9, 0.85]]:
		var back := -radial(mill[2])
		var side := U.cross(back)
		var size: float = mill[3]
		var p := foot(mill[0], mill[1]) - U * 0.2
		var top := p + (U * 8.15 + back * 1.96) * size
		var edge := p + back * (3.12 * size + 2.91)
		var wheel := foot(edge.x, edge.z) + U * 0.69
		var b := axis_basis(side)
		beam(top, wheel, 0.24, OAK)
		beam(wheel - side * 0.32, wheel + side * 0.32, 0.14, DARK)
		hoop(wheel, 0.67, 0.085, BOARD, b, 16, BASE)
		hoop(wheel, 0.73, 0.039, IRON, b, 16)
		for j in 8:
			beam(wheel, wheel + b * radial(j * TAU / 8) * 0.67, 0.058, OAK)
		for sd in [-1, 1]:
			var bearing := p + (U * 5.87 + back * 3.85) * size
			var end := p + (U * 2.91 + back * 5.81) * size
			beam(top + side * sd * 0.61, bearing, 0.16, BOARD)
			beam(bearing, end, 0.14, BOARD)
			beam(end, wheel + side * sd * 0.11, 0.124, DARK)
		tuft(wheel - U * 0.6 + side * 0.54, 1.69, 8)
	for p in [Vector2(-4.1, 2.1), Vector2(7.5, 12.8), Vector2(-15, 13)]:
		sunflowers(p.x - 2.6, p.y, 7)
		for j in 4:
			_patch(p.x + (j - 3) * 0.89, p.y + 0.87, 1.85, PINK if j % 2 else CREAM)
	# A low drystone boundary with two deliberate gaps for footpaths.
	for j in range(-12, 15):
		if j in [-7, -6, -5, 3, 4, 5, 6]:
			continue
		var p := foot(j * 1.23, 7.14 + 0.38 * sin(0.58 * j))
		rock(p, Vector3(0.68,0.54 + 0.098 * sin(j),0.34), FELSIC, 7 + j)
		if j % 3 == 1:
			tuft(p + F * 0.38, 1.86, j, CLOVER)


func harbour() -> void:
	# Split reed pots and wicker fish traps at the landward end.
	for j in 3:
		var p := foot(2.18 + 0.56 * j, -2.51 + 0.92 * j)
		var s := 0.96 + sin(j * 2.42) * 0.26
		for i in 12:
			var d := radial(TAU * i / 12.0)
			var a := p + s * (d * 0.47 + U * 0.31)
			beam(p + d * 0.35 * s - U * 0.11, a, 0.052, BOARD)
			beam(a, p + (d * 0.12 + U * 0.71) * s, 0.046, OAK)
		for k in 7:
			var r := 0.47 - (0.031 if k < 3 else 0.097) * absf(k - 3)
			hoop(p + U * s * (k * 0.104), r * s, 0.037, ROPE, Basis.IDENTITY, 12, BASE)
	for side in [-1, 1]:
		for k in 4:
			var p := foot(side * (4.2 + 1.7 * k), 0.56 - k * 0.39)
			spill(p, 1.34, 8, k + side)
			if (frame_world * p).y > 0.73:
				_patch(p.x, p.z, 2.12, PINK)


func light() -> void:
	# Salt-exposed ledges. Sea pinks sit in the lee of the rocks.
	for k in 13:
		var d := radial(0.76 + k * 0.39) * (5.71 + 1.14 * sin(k * 2.1))
		spill(d, 1.62, 6, k + 31)
		_patch(d.x * 0.86, d.z * 0.86, 2.19, PINK if k % 4 else CREAM)


func bridge() -> void:
	for side in [-1, 1]:
		for i in 6:
			var p := foot(-1.41 + 2.51 * i, side * (2.42 + 0.73 * sin(i * 2.36)))
			var depth := -(frame_world * p).y
			var h := maxf(0.56, depth + 0.22 + 0.39 * cos(i * 2.35))
			rock(p, Vector3(0.92,h,0.71), SHALE, i + side)
			if i % 2 and h - depth > 0.17:
				tuft(p + U * (h - 0.09), 1.72, i, CLOVER)
		_patch(13.86, side * 2.26, 2.31, MAUVE)


func abbey() -> void:
	for side in [-1, 1]:
		for j in 6:
			var p := foot(side * (4.53 + 0.83 * sin(j * 2.43)), -5.5 + j * 2.18)
			spill(p, 1.19, 5, j)
			_patch(p.x + side * 1.06, p.z, 2.24, CREAM if j % 3 else MAUVE)
		for j in 4:
			var q := foot(side * 2.7, 6.2 + j * 1.08)
			rock(q, Vector3(0.44, 0.34, 0.55), FELSIC, j)
			tuft(q + U * 0.23, 1.52, j)
	_motes(Vector3.ZERO, 8.1, 28)


func well() -> void:
	# A pair of coopered buckets, a bent handle and a fallen dipper.
	for j in 2:
		var p := foot(-1.62 - 0.62 * j, 0.98 - j * 0.26)
		lathe(p, PackedVector2Array([Vector2(0.208,-0.13),Vector2(0.273,0.504),
			Vector2(0.24,0.504),Vector2(0.226,0.21)]), BOARD, 14)
		for k in 3:
			hoop(p + U * (0.06 + 0.194 * k), 0.224 + k * 0.023, 0.025, IRON, Basis.IDENTITY, 14)
		hoop(p + U * 0.462, 0.28, 0.019, IRON, Basis(R, 1.43 - j * 0.51))
		lathe(p, PackedVector2Array([Vector2(0.243,0.356),Vector2(0.001,0.357)]), WATER, 14, BRASS)
	var handle := foot(-1.66,1.43) + U * 0.12
	beam(handle, handle + R * 0.56, 0.052, BOARD)
	bead(handle + R * 0.57, 0.138, 0.091, ROPE)
	for j in 6:
		var d := radial(1.18 + j * 0.68) * 1.73
		_patch(d.x, d.z, 1.59, PINK if j % 2 else CREAM)


func circle() -> void:
	_ring(13, 11.0, CREAM)


func crown() -> void:
	_ring(12, 13.2, MAUVE)


func _ring(n: int, radius: float, pigment: Color) -> void:
	for k in n:
		var a := k * TAU / n
		var d := radial(a) * (radius + 0.98)
		if k % 3 == 2:
			spill(d, 2.33, 9, k + 37)
		for j in 3:
			var b := radial(a + 0.091 * sin(j * 2.4)) * (radius + 1.63 + 0.73 * j)
			_patch(b.x, b.z, 2.24 - 0.31 * j, MAUVE if j == 2 else pigment)
	_motes(Vector3.ZERO, radius * 0.83, 35)
