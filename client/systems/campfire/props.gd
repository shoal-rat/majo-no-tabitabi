extends RefCounted
## What stands round a fire one can sit down at, drawn into any kit (systems/world/wonder_mesh.gd). Metres; the fire is the
## origin, +z the view over it, +x (the left of the picture) the side of the shelter and of her mat, y 0 the ground. put()
## sets what was drawn into the world.
## Learnt from the Finnish laavu beside the hiking paths (a shelter open to its fire, a rack of split wood that whoever used
## some fills again), the tripod kettles of herdsmen and the round rush mats of tea huts.

const Kit := preload("res://systems/world/wonder_mesh.gd")
const U := Vector3.UP
const SEAT := Vector3(0.95, 0.0, -1.30)       # where she sits, her face to the fire and the view
const SPOUT := Vector3(0.25, 0.70, 0.0)       # where the kettle steams
const FOOT := Vector3(1.05, -0.05, 1.42)      # where the long pole of the wayside kettles stands
const BRUSH := 28                             # ornament.gdshader: joinery under a brush
const BRASS := 4
const SILK := 1
const WOOD := [Color("7d5942"), Color("946c4d"), Color("674738"), Color("a67c58")]
const CUT := Color("dcb585")
const ROCK := Color("a79f95")
const CHAR := Color("2c2629")
const IRON := Color("393445")
const TURF := [Color("6f8d45"), Color("84a14e"), Color("5b7a40")]
const RUSH := [Color("cfae6a"), Color("b98f4f"), Color("dcc286")]
const POTS := [Color("b8483e"), Color("3f7391"), Color("d9a441"), Color("5e8a5b"), Color("efe2c6"), Color("7a5a86"), Color("c9713f"), Color("4d5b72")]

static var _made := {}


## A mesh of its own, foot at the origin, made once: for a fire that is not part of a place.
static func piece(id: String) -> ArrayMesh:
	if not _made.has(id):
		var k = Kit.new()
		k.rng.seed = 4107
		match id:
			"ring": ring(k)
			"tripod": tripod(k, POTS[4])
			"mat": mat(k, Vector3.ZERO)
		_made[id] = k.build()
	return _made[id]


## Everything the kit has got since `from` goes to xf.
static func put(k, from: int, xf: Transform3D) -> void:
	for i in range(from, k._p.size()):
		k._p[i] = xf * k._p[i]
		k._n[i] = (xf.basis * k._n[i]).normalized()
	for i in k._lamps.size():
		if k._lamps[i].length_squared() < 900.0:       # (drawn before it was put)
			k._lamps[i] = xf * k._lamps[i]


## Earth that feet have trodden bare round a place: rings that lie on the ground, frayed at the rim, where the meadow takes over.
## at: its middle; b: its frame; long: how far it reaches along b.x and b.z; ground: height at x, z.
static func earth(k, at: Vector3, b: Basis, long: Vector2, ground: Callable) -> void:
	const N := 44
	const RINGS := [[0.02, 0.022, Color("7b6a50")], [0.42, 0.022, Color("8b7857")], [0.76, 0.018, Color("93815a")], [1.0, -0.05, Color("77803f")]]
	var rows := []
	for q: Array in RINGS:
		var row := PackedVector3Array()
		for i in N + 1:
			var a := TAU * (i % N) / N
			var fray: float = 0.10 * sin(a * 3.0 + 1.0) + 0.07 * sin(a * 7.0 + 2.0) + 0.05 * sin(a * 15.0 + 0.6)
			var r: float = q[0] * (1.0 + (fray * smoothstep(0.3, 1.0, q[0])))
			var p := at + b * Vector3(cos(a) * r * long.x, 0.0, sin(a) * r * long.y)
			row.append(Vector3(p.x, ground.call(p.x, p.z) + q[1], p.z))
		rows.append(row)
	for j in range(1, RINGS.size()):
		for i in N:
			k.gradient(rows[j - 1][i + 1], rows[j - 1][i], rows[j][i], rows[j][i + 1], RINGS[j - 1][2], RINGS[j][2])
	for i in N:                                       # the meadow leans over the rim
		var p: Vector3 = rows[2][i].lerp(rows[3][i], k.jitter(0.25, 0.95))
		p.y = ground.call(p.x, p.z) - 0.02
		for q in 5:
			var d: Vector3 = Vector3(k.jitter(-0.5, 0.5), 1.0, k.jitter(-0.5, 0.5)) * k.jitter(0.12, 0.30)
			k.leaf(p, d, 0.035, TURF[(i + q) % 3].lightened(k.jitter(0.0, 0.22)), b.z if q % 2 else b.x)


## Stones in a ring, ash, four logs that lean on each other.
static func ring(k) -> void:
	for i in 11:
		var a: float = TAU * i / 11.0 + k.jitter(-0.08, 0.08)
		var d := Vector3(sin(a), 0, cos(a))
		var r: float = k.jitter(0.085, 0.125)
		k.lathe(d * k.jitter(0.50, 0.55) - U * 0.05, PackedVector2Array([Vector2(r * 0.9, 0.0), Vector2(r * 1.08, 0.08), Vector2(r * 0.86, 0.15), Vector2(r * 0.4, 0.185), Vector2(0.002, 0.19)]),
			ROCK.lerp(Color("8b8794"), k.jitter(0.0, 0.9)).darkened(k.jitter(0.0, 0.16)), 7, 0, Basis(U, i * 1.9) * Basis(Vector3.RIGHT, k.jitter(-0.22, 0.22)))
	k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.47, 0.005), Vector2(0.30, 0.040), Vector2(0.002, 0.055)]), CHAR.lightened(0.10), 14)
	for i in 5:
		var a := i * TAU / 5.0 + 0.5
		var foot := Vector3(sin(a), 0, cos(a)) * 0.38 + U * 0.045
		var to := Vector3(sin(a + PI + 0.35), 0, cos(a + PI + 0.35)) * 0.06 + U * 0.25
		_log(k, foot, to, 0.052, WOOD[i % 4].darkened(0.25))


## A round of wood from a to b with its bark and two cut ends.
static func _log(k, a: Vector3, b: Vector3, r: float, bark: Color, sides := 7) -> void:
	var d := b - a
	var h := d.length()
	var f: Basis = k.axis_basis(d / h)
	k.lathe(a, PackedVector2Array([Vector2(r, 0.0), Vector2(r * 1.03, h * 0.5), Vector2(r * 0.95, h)]), bark, sides, BRUSH, f)
	k.lathe(a, PackedVector2Array([Vector2(0.002, -0.002), Vector2(r * 0.62, -0.002), Vector2(r, 0.0)]), CUT.darkened(0.10), sides, 0, f)
	k.lathe(a, PackedVector2Array([Vector2(r * 0.95, h), Vector2(r * 0.60, h + 0.002), Vector2(0.002, h + 0.002)]), CUT, sides, 0, f)


static func _kettle(k, at: Vector3, tint: Color) -> void:
	k.lathe(at, PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.10, 0.004), Vector2(0.142, 0.045), Vector2(0.148, 0.095), Vector2(0.118, 0.165), Vector2(0.072, 0.190)]), tint, 14, BRASS)
	k.lathe(at, PackedVector2Array([Vector2(0.10, 0.004), Vector2(0.143, 0.046), Vector2(0.149, 0.062)]), CHAR, 14)      # the soot
	k.lathe(at + U * 0.188, PackedVector2Array([Vector2(0.080, 0.0), Vector2(0.074, 0.014), Vector2(0.030, 0.030), Vector2(0.002, 0.032)]), tint.darkened(0.18), 12, BRASS)
	k.bead(at + U * 0.232, 0.018, 0.018, IRON, BRASS)
	k.cord(PackedVector3Array([at + Vector3(0.125, 0.075, 0), at + Vector3(0.185, 0.105, 0), at + Vector3(0.215, 0.165, 0), at + Vector3(0.245, 0.182, 0)]), 0.019, tint, BRASS, 6)
	k.cord(PackedVector3Array([at + Vector3(0, 0.155, -0.125), at + Vector3(0, 0.245, -0.110), at + Vector3(0, 0.305, 0), at + Vector3(0, 0.245, 0.110), at + Vector3(0, 0.155, 0.125)]), 0.009, IRON, BRASS, 5)


## Three poles tied at the top, a chain, the kettle over the flames.
static func tripod(k, tint: Color) -> void:
	var top := U * 1.36
	for i in 3:
		var a := TAU * i / 3.0 + 0.62
		var foot := Vector3(sin(a), 0, cos(a)) * 0.74 - U * 0.06
		_log(k, foot, top + (top - foot).normalized() * 0.20 + Vector3(sin(a + 1.9), 0, cos(a + 1.9)) * 0.035, 0.022, WOOD[i].darkened(0.62), 6)
	for j in 3:
		k.hoop(top + U * (0.028 * j - 0.03), 0.052, 0.012, RUSH[1], Basis.IDENTITY, 9, 0)
	k.cord(PackedVector3Array([top, U * 1.10, U * 0.82]), 0.008, IRON, BRASS, 4)
	_kettle(k, U * 0.515, tint)


## The same kettle on a long pole over a forked stick, from beyond the fire: at the waysides.
static func crane(k, tint: Color) -> void:
	var way := (FOOT * Vector3(1, 0, 1)).normalized()
	var at := func(r: float, y: float) -> Vector3: return way * r + U * y
	k.cord(PackedVector3Array([FOOT, at.call(1.02, 0.62), at.call(0.44, 1.03), at.call(-0.12, 1.30)]), 0.030, WOOD[1].darkened(0.35), BRUSH, 6)
	var over := way.cross(U)
	_log(k, at.call(0.92, -0.08), at.call(0.90, 0.62), 0.030, WOOD[0].darkened(0.35), 6)
	k.cord(PackedVector3Array([at.call(0.90, 0.58), at.call(0.88, 0.70) + over * 0.09]), 0.018, WOOD[0].darkened(0.35), BRUSH, 5)
	for s in [-1.0, 1.0]:
		k.lathe(FOOT + over * 0.13 * s + U * 0.02, PackedVector2Array([Vector2(0.12, 0.0), Vector2(0.13, 0.07), Vector2(0.06, 0.14), Vector2(0.002, 0.145)]), ROCK, 7)
	k.cord(PackedVector3Array([Vector3(0.0, 1.265, 0.0), Vector3(0, 1.0, 0), Vector3(0, 0.82, 0)]), 0.008, IRON, BRASS, 4)
	_kettle(k, U * 0.515, tint)


## A round rush mat, plaited from the middle outwards, where she sits.
static func mat(k, at := SEAT) -> void:
	for j in 6:
		var r0 := 0.075 * j
		k.lathe(at, PackedVector2Array([Vector2(r0 + 0.078, 0.012), Vector2(r0 + 0.040, 0.034), Vector2(maxf(0.002, r0), 0.020)]), RUSH[j % 3], 22)


## A shelter open towards the fire (−x): two forked posts, a roof of boards under turf down to the back, log walls, a floor of
## planks one can sit on, a lantern under the ridge pole, a rolled blanket and a jar.
static func shelter(k, cloth: Color) -> void:
	const X0 := 2.35
	const X1 := 4.35
	const Z := 1.55
	const H0 := 2.02
	const H1 := 0.72
	for z in [-Z, Z]:
		_log(k, Vector3(X0, -0.25, z), Vector3(X0, H0 + 0.02, z), 0.075, WOOD[0], 8)
		_log(k, Vector3(X1, -0.25, z), Vector3(X1, H1, z), 0.075, WOOD[2], 8)
		k.cord(PackedVector3Array([Vector3(X0, H0 - 0.22, z), Vector3(X0 - 0.13, H0 + 0.02, z), Vector3(X0 - 0.15, H0 + 0.22, z)]), 0.040, WOOD[0], BRUSH, 6)
		for j in 7:                                   # the side walls: logs as long as the roof leaves room
			var y := 0.18 + j * 0.205
			var reach := clampf((H0 - 0.10 - y) / (H0 - H1), 0.0, 1.0)
			var x1 := lerpf(X0 + 0.02, X1, reach)
			if x1 - X0 > 0.35:
				_log(k, Vector3(X0 - 0.05, y, z), Vector3(x1, y, z), 0.098, WOOD[(j + int(z > 0)) % 4].lightened(k.jitter(0.0, 0.10)), 7)
	_log(k, Vector3(X0, H0 + 0.08, -Z - 0.32), Vector3(X0, H0 + 0.08, Z + 0.32), 0.070, WOOD[1], 8)
	_log(k, Vector3(X1, H1 + 0.06, -Z - 0.24), Vector3(X1, H1 + 0.06, Z + 0.24), 0.065, WOOD[2], 8)
	for j in 3:
		_log(k, Vector3(X1 + 0.02, 0.18 + j * 0.205, -Z), Vector3(X1 + 0.02, 0.18 + j * 0.205, Z), 0.096, WOOD[(j + 2) % 4], 7)
	var a := Vector3(X0 - 0.48, H0 + 0.08 + 0.48 * (H0 - H1) / (X1 - X0) + 0.075, 0)
	var b := Vector3(X1 + 0.30, H1 + 0.06 - 0.30 * (H0 - H1) / (X1 - X0) + 0.075, 0)
	var run := (b - a).normalized()
	var up := Vector3(0, 0, 1).cross(run).normalized()
	var f := Basis(run, up, run.cross(up))
	for i in 10:
		var z := lerpf(-Z - 0.20, Z + 0.20, i / 9.0)
		k.block((a + b) * 0.5 + Vector3(0, 0, z) + up * (0.012 * (i % 2)), Vector3((b - a).length() + k.jitter(-0.10, 0.12), 0.034, 0.385),
			WOOD[(i * 3) % 4].lightened(k.jitter(0.04, 0.16)), f, BRUSH)
	for i in 6:                                       # turf in strips, its lower edge frayed, grass standing on it
		for j in 5:
			var z: float = lerpf(-Z - 0.12, Z + 0.12, (j + 0.5) / 5.0) + k.jitter(-0.05, 0.05)
			var p := a.lerp(b, 0.065 + i * 0.165) + Vector3(0, 0, z) + up * (0.06 + 0.012 * (i % 2))
			# one meadow, not a board of squares: it is looked down on from the broom
			var green: Color = TURF[1].lerp(TURF[(i * 5 + j * 7) % 3], 0.22).darkened(k.jitter(0.0, 0.05))
			k.block(p, Vector3(0.50, 0.095, 0.74), green, f * Basis(U, k.jitter(-0.12, 0.12)))
			for q in 1 + (i + j) % 2:
				k.tuft(p + up * 0.04 + f * Vector3(k.jitter(-0.16, 0.16), 0, (q - 0.5) * 0.36 + k.jitter(-0.08, 0.08)), k.jitter(0.13, 0.25), green.lightened(k.jitter(0.02, 0.14)))
	for i in 17:                                      # .. and over the front edge
		var root := a + Vector3(k.jitter(-0.02, 0.10), 0.05, lerpf(-Z - 0.36, Z + 0.36, i / 16.0) + k.jitter(-0.05, 0.05))
		for q in 3:
			k.leaf(root, Vector3(-k.jitter(0.10, 0.22), k.jitter(-0.16, 0.12), k.jitter(-0.10, 0.10)), 0.045, TURF[(i + q) % 3].lightened(k.jitter(0.0, 0.18)), U)
	for i in 9:                                       # the floor
		var x := lerpf(X0 + 0.02, X1 - 0.12, i / 8.0)
		k.block(Vector3(x, 0.335, 0), Vector3(0.225, 0.036, Z * 2.0 - 0.14), WOOD[(i + 1) % 4].lightened(0.18), Basis.IDENTITY, BRUSH)
	_log(k, Vector3(X0 - 0.10, 0.20, -Z + 0.12), Vector3(X0 - 0.10, 0.20, Z - 0.12), 0.130, WOOD[3], 9)
	k.lathe(Vector3(X0 + 1.42, 0.355 + 0.13, -0.92), PackedVector2Array([Vector2(0.002, -0.40), Vector2(0.125, -0.39), Vector2(0.135, 0.0), Vector2(0.125, 0.39), Vector2(0.002, 0.40)]), cloth, 11, 0,
		Basis(Vector3.RIGHT, PI * 0.5))
	for s in [-0.20, 0.20]:
		k.hoop(Vector3(X0 + 1.42, 0.485, -0.92 + s), 0.138, 0.014, Color("6b3f35"), Basis(Vector3.RIGHT, PI * 0.5), 12, 0)
	k.lathe(Vector3(X0 + 1.55, 0.353, 0.62), PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.115, 0.10), Vector2(0.105, 0.21), Vector2(0.075, 0.235), Vector2(0.078, 0.262), Vector2(0.002, 0.268)]), Color("8fb0ad"), 11, BRUSH)
	k.lathe(Vector3(X0 + 1.62, 0.353, 0.92), PackedVector2Array([Vector2(0.075, 0.0), Vector2(0.085, 0.09), Vector2(0.060, 0.15), Vector2(0.002, 0.155)]), Color("c68e5c"), 9, BRUSH)
	k.cord(PackedVector3Array([Vector3(X0 - 0.02, H0 + 0.02, 0.95), Vector3(X0 - 0.02, H0 - 0.14, 0.95)]), 0.008, IRON, BRASS, 4)
	k.lamp(Vector3(X0 - 0.02, H0 - 0.33, 0.95), 0.62)
	for i in 5:                                       # herbs hung up to dry
		var d := Vector3(0.05 * sin(i * 2.4), -k.jitter(0.22, 0.34), 0.06 * cos(i * 2.4))
		k.leaf(Vector3(X0 + 0.06, H0 - 0.03, -0.85), d, 0.045, Color("93a05a") if i % 2 else Color("b78a9a"), Vector3(-1, 0, 0))


## The rack of split wood with its own small roof.
static func rack(k, at: Vector3, yaw: float) -> void:
	var from: int = k._p.size()
	for z in [-0.62, 0.62]:
		_log(k, Vector3(0, -0.15, z), Vector3(0, 1.02, z), 0.045, WOOD[2], 6)
	for j in 5:
		for i in 7 - (1 if j == 4 else 0):
			var p := Vector3(-0.22, 0.10 + j * 0.165, -0.50 + i * 0.166 + 0.08 * (j % 2))
			if p.z < 0.56:
				_log(k, p, p + Vector3(0.44 + k.jitter(-0.03, 0.05), 0, 0), k.jitter(0.070, 0.084), WOOD[(i + j * 2) % 4].lightened(0.08), 6)
	k.block(Vector3(0, 1.10, 0), Vector3(0.74, 0.035, 1.56), WOOD[3], Basis(Vector3.BACK, 0.22), BRUSH)
	put(k, from, Transform3D(Basis(U, yaw), at))


## A pole with a long tail of cloth: seen over the hedges, and the wind's way to show itself.
static func pennant(k, at: Vector3, high: float, cloth: Color, wind: Vector3) -> void:
	_log(k, at - U * 0.3, at + U * high, 0.045, WOOD[3], 7)
	k.bead(at + U * (high + 0.07), 0.075, 0.085, Color("dfa855"), BRASS)
	var way := (wind - U * 0.10).normalized()
	const N := 9
	for i in N:
		var a := float(i) / N
		var b := float(i + 1) / N
		var p := at + U * (high - 0.16) + way * (2.3 * a)
		var q := at + U * (high - 0.16) + way * (2.3 * b)
		var ha := 0.25 * (1.0 - a * 0.92)
		var hb := 0.25 * (1.0 - b * 0.92)
		var col := cloth if (i / 2) % 2 == 0 else Color("fff0d2")
		k.face(p + U * ha, q + U * hb, q - U * hb, p - U * ha, col, SILK, a * 0.42, b * 0.42)
