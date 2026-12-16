extends "res://systems/world/atelier_mesh.gd"
## Tide Lantern. A whitewashed tower with rust-red daymarks, a copper
## gallery and a paraffin light under a catadioptric lens. The gallery
## accepts a flying approach from every bearing, including the lee side.
const DAYMARK := Color("bd4232")
const CHERRY := Color("9b3836")
const WHITE := Color("fff1d2")
const SALT := Color("d7cdb5")
const PLINTH := Color("818692")
const GRANITE := Color("a39c91")
const SEAM := Color("a39385")
const PATINA := Color("378688")
const DRAKE := Color("1b545f")
const NAVY := Color("21395a")
const FLASH := Color("ffe6a1")
const EMBER := Color("ffaa5c")
const DARK_GOLD := Color("af633b")
const LIMEWASH := 17
const WOOD := 9
const TOE := 0.188
const DECK := 14.32
const RAIL := 3.56
const LIGHT := 16.49
const NEAR := 193.0
const HINGE := Vector3(0, 1.815, -3.733)
const PLAQUE := Vector3(0, 2.163, -3.632)


static func _radius(h: float) -> float:
	return 3.12 - 0.074 * h


func _ring(y: float, inner: float, width: float, height: float, colour: Color, finish := BASE, count := 44) -> void:
	var r := inner + width
	lathe(U * y, PackedVector2Array([Vector2(inner, -height * 0.5), Vector2(r, -height * 0.39),
		Vector2(r, height * 0.38), Vector2(inner, height * 0.5)]), colour, count, finish)


## Courses are staggered and relieved by a shallow bevel. Only exposed
## edges are drawn. A continuous shell carries the dark mortar behind.
func _course(y: float, top: float, r: float, slope: float, count: int, start: float,
		colour: Color, rng: RandomNumberGenerator) -> void:
	var trim := 0.007 / r
	for i in count:
		var a := radial(start + TAU * i / count + trim)
		var b := radial(start + TAU * (i + 1) / count - trim)
		var lip := rng.randf_range(0.007, 0.03)
		var d := r + lip
		var hi := d - slope * (top - y)
		var x := a * d + U * (y + 0.014)
		var z := b * d + U * (y + 0.014)
		var v := b * hi + U * (top - 0.017)
		var w := a * hi + U * (top - 0.017)
		var tone := colour.lerp(GRANITE, rng.randf_range(0.037, 0.144))
		gradient(x, z, v, w, tone.darkened(0.04), tone, LIMEWASH)
		face(w, v, v - b * 0.09 + U * 0.019, w - a * 0.09 + U * 0.019, tone.lightened(0.17))
		face(x, x - a * 0.093 - U * 0.018, z - b * 0.093 - U * 0.018, z, tone.darkened(0.163))
		face(x, w, w - a * 0.087, x - a * 0.087, tone.darkened(0.081))
		face(z, z - b * 0.087, v - b * 0.087, v, tone.darkened(0.183))


func _shell() -> void:
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(3.43, -1.7), Vector2(3.39, 0.12),
		Vector2(3.316, 0.83), Vector2(3.13, 1.08)]), PLINTH, 40, LIMEWASH)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(_radius(1.0), 0.96),
		Vector2(_radius(13.68), 13.68)]), SALT, 48, LIMEWASH)
	# Keep both daymarks in the silhouette when the dressings disappear.
	for y: float in [4.08, 10.36]:
		lathe(Vector3.ZERO, PackedVector2Array([Vector2(_radius(y) + 0.034, y),
			Vector2(_radius(y + 1.36) + 0.034, y + 1.36)]), DAYMARK, 48)
		_ring(y - 0.042, _radius(y) - 0.061, 0.141, 0.133, CHERRY)
		_ring(y + 1.397, _radius(y + 1.37) - 0.063, 0.147, 0.13, CHERRY)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(2.044, 13.021), Vector2(2.441, 13.15),
		Vector2(2.613, 13.57), Vector2(3.56, 13.938), Vector2(3.751, 14.14),
		Vector2(3.741, DECK), Vector2(0.01, DECK)]), WHITE, 48, LIMEWASH)
	_ring(DECK - 0.085, 3.49, 0.323, 0.156, DRAKE)
	_ring(DECK - 0.174, 3.49, 0.276, 0.071, GILT, BRASS)
	# Closed lantern base and roof. The space in between contains the optic.
	lathe(U * DECK, PackedVector2Array([Vector2(1.92, -0.02), Vector2(1.92, 0.18),
		Vector2(1.68, 0.22), Vector2(1.68, 0.731), Vector2(0.002, 0.731)]), PATINA, 16)
	_ring(DECK + 0.67, 1.55, 0.248, 0.113, GILT, BRASS, 32)
	for i in 12:
		var at := radial(TAU * i / 12.0) * 1.603
		beam(at + U * 15.0, at + U * 18.093, 0.109, DRAKE)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, 17.967), Vector2(2.23, 17.967),
		Vector2(2.247, 18.15), Vector2(2.073, 18.203), Vector2(1.739, 18.802),
		Vector2(1.26, 19.296), Vector2(0.43, 19.703), Vector2(0.08, 19.72)]), DRAKE, 24)
	_ring(18.065, 2.162, 0.126, 0.096, GILT, BRASS)
	lathe(U * 19.53, PackedVector2Array([Vector2(0.465, 0.0), Vector2(0.49, 0.23),
		Vector2(0.211, 0.34), Vector2(0.117, 0.57), Vector2(0.026, 1.57)]), GILT, 12, BRASS)
	bead(U * 20.171, 0.217, 0.215, GILT, BRASS)


func _dressing() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 28543
	for i in 4:
		var y := i * 0.241 - 0.033
		_course(y, y + 0.241, 3.483 - y * 0.093, 0.093, 21, (i % 2) * PI / 21.0, PLINTH.lerp(WHITE, i * 0.156), rng)
	_ring(0.988, 2.95, 0.451, 0.202, GRANITE)
	for i in 30:
		var y := 1.083 + i * 0.396
		if y > 3.848 and y < 5.341 or y > 10.101 and y < 11.648:
			continue
		_course(y, y + 0.396, _radius(y) + 0.039, 0.074, 20, (i % 2) * PI / 20.0, WHITE, rng)
	for i in 16:
		var b := Basis(U, i * TAU / 16.0)
		var inner := b.z * 2.11 + U * 12.714
		var outer := b.z * 3.54 + U * 13.99
		beam(inner, outer, 0.257, GRANITE)
		beam(inner + U * 0.228, outer - b.z * 0.29, 0.376, SALT)
		block(outer, Vector3(0.349, 0.217, 0.267), GILT, b, BRASS)
		var foot := b.z * RAIL + U * DECK
		beam(foot, foot + U * 1.146, 0.079, DRAKE)
		bead(foot + U * 1.157, 0.092, 0.084, GILT, BRASS)
		block(foot + U * 0.131, Vector3(0.147, 0.262, 0.167), NAVY, b)
		var brace := b.z * 1.736 + U * (DECK + 0.435)
		block(brace, Vector3(0.23, 0.49, 0.14), DRAKE, b)
		bead(brace + b.z * 0.087, 0.065, 0.068, GILT, BRASS)
	for y: float in [0.304, 0.78, 1.123]:
		_ring(DECK + y, RAIL - 0.052, 0.089, 0.069 if y < 1.0 else 0.113, DRAKE if y < 1.0 else GILT, BRASS, 48)

	# Twenty-four folds of standing-seam copper lead to the finial.
	for i in 24:
		var az := i * TAU / 24.0
		var d := radial(az)
		var b := radial(az + TAU / 24.0)
		var last := d * 2.118 + U * 18.154
		var other := b * 2.118 + U * 18.154
		for j in 8:
			var u := (j + 1) / 8.0
			var r := 2.118 - u * (1.064 + 0.616 * u)
			var y := 18.154 + u * (2.424 - 0.867 * u)
			var up := d * r + U * y
			var v := b * r + U * y
			var p := PATINA.lerp(DRAKE, 0.18 + 0.165 * sin(1.943 * i))
			gradient(last, other, v, up, p, p.lightened(0.104), BRASS)
			beam(last, up, 0.046, GILT if i % 6 == 0 else DRAKE, BRASS)
			last = up
			other = v
	var vane := U * 20.628
	beam(vane - R * 0.733, vane + R * 0.802, 0.064, GILT, BRASS)
	for s: float in [-1.0, 1.0]:
		beam(vane + R * 0.85, vane + R * 0.56 + U * s * 0.178, 0.064, GILT, BRASS)
		face(vane - R * 0.77, vane - R * 0.945 + U * s * 0.226,
			vane - R * 0.423 + U * s * 0.226, vane - R * 0.273, DAYMARK)
	hoop(vane, 0.308, 0.043, GILT, axis_basis(F), 24)


func _optic() -> void:
	# Two opposed bull's-eyes. Each cylindrical prism has a dark heel
	# and a polished outer bevel. The light phase follows its azimuth.
	var o := U * LIGHT
	lathe(o, PackedVector2Array([Vector2(0.522, -1.501), Vector2(0.708, -1.33),
		Vector2(0.976, -0.417), Vector2(0.976, 0.417), Vector2(0.708, 1.33),
		Vector2(0.521, 1.5)]), EMBER, 24, LAMP)
	for i in 16:
		var t := TAU * i / 16.0
		var p := radial(t)
		var q := radial(t + TAU / 16.0)
		var last := -1.274
		var r := 0.93
		for j in range(1, 13):
			var y := -1.274 + 2.548 * j / 12.0
			var rad := 1.373 - 0.279 * y * y
			var a := o + p * r + U * last
			var b := o + q * r + U * last
			var c := o + q * rad + U * y
			var d := o + p * rad + U * y
			var x := a.lerp(d, 0.36) + p * 0.092
			var z := b.lerp(c, 0.36) + q * 0.092
			var front := FLASH if absf(y) < 0.56 else Color("ffc477")
			face(a, b, z, x, EMBER, LENS, t, t)
			face(x, z, c, d, front, LENS, t, t)
			last = y
			r = rad
		beam(o + p * 1.273 - U * 0.817, o + p * 1.273 + U * 0.817, 0.048, DARK_GOLD, BRASS)
	for i: float in [-1.0, 1.0]:
		_ring(LIGHT + 1.253 * i, 0.764, 0.293, 0.118, GILT, BRASS)
		_ring(LIGHT + 0.727 * i, 1.195, 0.173, 0.079, DARK_GOLD, BRASS)


## A fan of cut stones around a semicircular light, including the
## keystone and the return down to the curved face of the tower.
func _arch(o: Vector3, basis: Basis, r: float, width: float, glass: Color, frame: Color) -> void:
	var z := basis.z
	var x := basis.x
	var last := x
	var depth := z * (0.33 + width)
	for j in 11:
		var theta := (j + 1) * PI / 11.0
		var d := x * cos(theta) + U * sin(theta)
		var back := o - z * 0.027
		face(back + last * 0.003, back + last * (r + 0.062),
			back + d * (r + 0.062), back + d * 0.003, glass, LAMP)
		var b := last.lerp(d, 0.025)
		var e := d.lerp(last, 0.025)
		var reach := r + width * (1.35 if j == 5 else 1.0)
		var a := o + z * (0.072 if j == 5 else 0.034)
		var tint := frame.lerp(GILT if j == 5 else SEAM, 0.33 if j == 5 else 0.12 * absf(cos(j * 2.667)))
		var top := a + b * reach
		var end := a + e * reach
		var low := a + b * r
		var toe := a + e * r
		face(low, top, end, toe, tint, LIMEWASH)
		face(top, top - depth, end - depth, end, tint.darkened(0.06))
		face(low, toe, toe - depth, low - depth, tint.darkened(0.32))
		face(end, end - depth, toe - depth, toe, GRANITE)
		face(low, low - depth, top - depth, top, GRANITE)
		last = d
	for i in range(-1, 2):
		var theta := PI * 0.5 + i * 0.731
		beam(o, o + (x * cos(theta) + U * sin(theta)) * r, 0.04, frame)
	beam(o + x * r, o - x * r, 0.049, frame)


func _window(y: float, angle: float) -> void:
	var b := Basis(U, angle)
	var z := b.z
	var p := U * y + z * (_radius(y) + 0.226)
	var head := p + U * 0.477
	_arch(head, b, 0.35, 0.151, Color("f6ae66"), WHITE)
	block(p - z * 0.149, Vector3(0.872, 1.118, 0.244), NAVY, b)
	for side: int in [-1, 1]:
		var x := b.x * side
		var jamb := p + x * 0.431
		block(jamb - z * 0.181, Vector3(0.156, 0.96, 0.436), SALT, b)
		for j in 3:
			block(jamb + U * (j * 0.302 - 0.319) - z * 0.023, Vector3(0.148, 0.286, 0.14), WHITE, b, LIMEWASH)
		# Open, louvred shutter, tangent to the circular wall.
		var leaf := jamb + x * 0.257 - z * 0.116
		var hinge := b.rotated(U, side * 0.29)
		block(leaf, Vector3(0.331, 1.074, 0.086), DRAKE, hinge)
		for j in 6:
			block(leaf + z * 0.048 + U * ((j - 2.5) * 0.147), Vector3(0.271, 0.082, 0.077),
				PATINA, hinge.rotated(hinge.x, 0.255))
		for y0: float in [-0.38, 0.38]:
			block(leaf - x * 0.134 + U * y0 + z * 0.064, Vector3(0.181, 0.045, 0.096), IRON, b)
		for y0: float in [-0.215, 0.216]:
			block(p + x * 0.162 + U * y0 - z * 0.018, Vector3(0.263, 0.363, 0.022), Color("bf9964"), b, LAMP)
	block(p - U * 0.55 - z * 0.13, Vector3(1.194, 0.153, 0.501), SALT, b, LIMEWASH)
	block(p - U * 0.668 - z * 0.153, Vector3(1.059, 0.088, 0.308), PLINTH, b)


func _door() -> void:
	var p := -F * 3.557
	var head := p + U * 2.304
	var b := Basis(U, PI)
	_arch(head, b, 0.874, 0.246, Color("cf793c"), WHITE)
	block(p + U * 1.279 + F * 0.318, Vector3(1.878, 2.095, 0.558), DARK, b)
	for j in 11:
		var at := p + U * 1.268 + R * ((j - 5) * 0.156)
		var tint := DRAKE.lerp(PATINA, 0.19 + 0.096 * cos(1.64 * j))
		block(at + F * 0.019, Vector3(0.147, 2.061, 0.079), tint, b, WOOD)
	for side: float in [-1.0, 1.0]:
		var jamb := p + R * side * 0.998
		block(jamb + F * 0.31 + U * 1.228, Vector3(0.233, 2.181, 0.67), SEAM)
		for i in 7:
			var o := jamb + U * (0.343 + i * 0.3)
			block(o + F * 0.276, Vector3(0.243 + 0.021 * cos(1.3 * i), 0.287, 0.687),
				SALT if i % 3 == 0 else WHITE, b, LIMEWASH)
		block(jamb + U * 0.361, Vector3(0.395, 0.308, 0.317), GRANITE)
		block(jamb + U * 2.252, Vector3(0.312, 0.134, 0.241), WHITE)
		block(jamb + U * 2.323, Vector3(0.358, 0.062, 0.268), GILT, b, BRASS)
	# Straps and a little post flap, beneath a ring shaped like a sun.
	for y: float in [0.632, 1.918]:
		var pivot := p + U * y + R * 0.873
		beam(pivot - F * 0.055, pivot - R * 0.527 - F * 0.055, 0.087, IRON)
		for j in 3:
			bead(pivot - R * (0.113 + j * 0.172) - F * 0.102, 0.025, 0.028, GILT, BRASS)
		block(pivot - F * 0.05, Vector3(0.118, 0.208, 0.143), IRON)
	var flap := p - F * 0.058 + U * 1.074
	block(flap, Vector3(0.753, 0.226, 0.07), GILT, b, BRASS)
	block(flap - F * 0.04, Vector3(0.638, 0.129, 0.025), IRON)
	block(flap - F * 0.086 + U * 0.035, Vector3(0.611, 0.111, 0.035), DARK_GOLD, Basis(R, -0.616), BRASS)
	var pin := p + U * 1.815 - F * 0.099
	var along := axis_basis(-F)
	lathe(pin, PackedVector2Array([Vector2(0.023, -0.07), Vector2(0.124, -0.061),
		Vector2(0.146, -0.048), Vector2(0.142, -0.027), Vector2(0.116, -0.018),
		Vector2(0.071, 0.03), Vector2(0.022, 0.04)]), DARK_GOLD, 24, BRASS, along)
	hoop(pin - F * 0.004, 0.119, 0.009, FLASH, along, 24)
	hoop(pin - F * 0.023, 0.086, 0.008, GILT, along, 22)
	lathe(pin - F * 0.041, PackedVector2Array([Vector2(0.081, -0.024),
		Vector2(0.07, 0.005), Vector2(0.026, 0.036), Vector2(0.001, 0.039)]), PATINA, 20, BRASS, along)
	# A line of rivets in the blackened return of the escutcheon.
	for i in 12:
		var theta := TAU * i / 12.0
		bead(pin + (R * sin(theta) + U * cos(theta)) * 0.1 - F * 0.013, 0.009, 0.01, GILT, BRASS)
	# One little light for each tap. The ring turns independently.
	block(PLAQUE + F * 0.029, Vector3(0.674, 0.216, 0.076), DARK_GOLD, b, BRASS)
	block(PLAQUE, Vector3(0.63, 0.177, 0.049), GILT, b, BRASS)
	for s: float in [-1, 1]:
		var glass := PLAQUE + R * 0.104 * s - F * 0.039
		hoop(glass, 0.064, 0.011, DARK_GOLD, axis_basis(F), 16)
		lathe(glass, PackedVector2Array([Vector2(0.056, -0.012), Vector2(0.053, 0.014),
			Vector2(0.027, 0.031), Vector2(0.001, 0.035)]), NAVY, 18, BRASS, along)
		hoop(glass - F * 0.009, 0.058, 0.004, FLASH, along, 19)
		bead(PLAQUE - F * 0.033 + R * s * 0.264, 0.018, 0.018, DARK_GOLD, BRASS)
		for j in 3:
			var at := PLAQUE + R * 0.216 * s + U * (j - 1) * 0.037
			block(at - F * 0.025, Vector3(0.025, 0.013, 0.008), IRON)
	for j in 12:
		var d := R * cos(j * PI / 6.0) + U * sin(j * PI / 6.0)
		var x := d.cross(F)
		var o := pin + d * 0.109 + F * 0.052
		var fin := 0.104 if j % 3 == 0 else 0.072
		var tip := o + d * fin
		var neck := o + d * 0.026 - F * 0.021
		for s: float in [-1.0, 1.0]:
			face(o + x * 0.035 * s, neck, tip, tip + x * s * 0.004, GILT if s > 0 else DARK_GOLD, BRASS)
	block(p - R * 0.652 - F * 0.039 + U * 1.259, Vector3(0.134, 0.347, 0.108), IRON)
	bead(p - R * 0.652 - F * 0.165 + U * 1.291, 0.101, 0.099, GILT, BRASS)
	# Salt-worn threshold and a pair of small lanterns at either shoulder.
	for i in 2:
		var y := (2 - i) * TOE
		block(p + U * (y - 0.306) - F * (0.228 + 0.577 * i), Vector3(2.94 + 0.42 * i, 0.562, 0.622), SEAM)
		for j in 4:
			var width := 0.774 + 0.109 * i
			var slab := p + U * (y - 0.038) - F * (0.226 + 0.577 * i) + R * (j - 1.5) * width
			block(slab, Vector3(width - 0.012, 0.076, 0.638), GRANITE if (j + i) % 3 else SALT, b, LIMEWASH)
	for side: float in [-1.0, 1.0]:
		var mount := R * side * 1.504 + U * 2.542 - F * 2.44
		var end := mount - F * 0.801
		beam(mount, end, 0.096, DRAKE)
		beam(mount - U * 0.39, end + F * 0.185, 0.072, DRAKE)
		beam(end, end - U * 0.227, 0.047, IRON)
		lamp(end - U * 0.546, 1.24)


## A smooth closed envelope for the player, camera and spell rays.
## A single solid gallery rail keeps a fast-moving broom out of the
## lantern without catching on spokes. Keep the deck flat and walkable.
func hull() -> Shape3D:
	block(Vector3(0, TOE * 2.0 - 0.33, -3.752), Vector3(3.09, 0.66, 0.691), SEAM)
	block(Vector3(0, TOE - 0.29, -4.362), Vector3(3.516, 0.58, 0.643), SEAM)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(3.469, -2.0), Vector2(3.392, 1.048),
		Vector2(3.167, 1.112), Vector2(2.243, 12.801), Vector2(2.657, 13.354),
		Vector2(3.791, 14.074), Vector2(3.791, DECK), Vector2(0.01, DECK)]), WHITE, 36)
	for i in 6:
		var b := Basis(U, i * TAU / 6.0)
		block(U * 7.916 + b.z * (_radius(7.88) + 0.112), Vector3(1.376, 1.86, 0.423), OAK, b)
	return build().create_trimesh_shape()


## Like a house roof, the smooth copper cap, glass and rail offer
## no climbing holds. The stone shaft below remains climbable.
func lantern() -> Shape3D:
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(RAIL + 0.058, DECK),
		Vector2(RAIL + 0.058, DECK + 1.194), Vector2(RAIL - 0.061, DECK + 1.194),
		Vector2(RAIL - 0.061, DECK)]), WHITE, 36)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(1.93, DECK), Vector2(1.747, DECK + 0.242),
		Vector2(1.747, 17.891), Vector2(2.248, 17.962), Vector2(2.25, 18.178),
		Vector2(1.72, 18.949), Vector2(1.252, 19.313), Vector2(0.473, 19.76),
		Vector2(0.102, 20.293), Vector2(0.008, 21.129)]), WHITE, 36)
	return build().create_trimesh_shape()


## Keep the stairs and jambs solid. A traveller holding forward to
## knock should not end up clinging to the door instead.
func lintel() -> Shape3D:
	block(Vector3(0, 1.38, -3.258), Vector3(2.265, 2.56, 0.824), OAK)
	block(Vector3(0, 2.695, -3.285), Vector3(1.758, 0.889, 0.807), OAK)
	return build().create_trimesh_shape()


func knocker() -> ArrayMesh:
	hoop(-U * 0.174, 0.164, 0.027, GILT, axis_basis(F), 28)
	var along := axis_basis(R)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.015, -0.078), Vector2(0.037, -0.068),
		Vector2(0.037, 0.068), Vector2(0.015, 0.078)]), DARK_GOLD, 16, BRASS, along)
	for s: float in [-1.0, 1.0]:
		hoop(R * s * 0.056, 0.036, 0.009, FLASH, along, 12)
	for t: float in [-0.48, 0.0, 0.48]:
		var d := R * sin(t) - U * cos(t)
		var tangent := d.cross(F)
		var o := d * 0.164 - U * 0.174
		lathe(o, PackedVector2Array([Vector2(0.025, -0.019), Vector2(0.035, -0.012),
			Vector2(0.035, 0.012), Vector2(0.025, 0.019)]), DARK_GOLD, 10, BRASS, axis_basis(tangent))
		bead(o - F * 0.031, 0.015, 0.015, FLASH, BRASS)
	return build()


func jewel() -> ArrayMesh:
	var along := axis_basis(-F)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.052, 0.004), Vector2(0.049, 0.021),
		Vector2(0.031, 0.031), Vector2(0.001, 0.038)]), FLASH, 16, LAMP, along)
	return build()


func mark() -> ArrayMesh:
	_shell()
	_optic()
	return build()


func finish() -> ArrayMesh:
	_dressing()
	for i in 6:
		_window(7.881, i * TAU / 6.0)
	_door()
	return build()
