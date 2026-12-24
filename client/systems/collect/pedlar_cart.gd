extends "res://systems/world/atelier_mesh.gd"
## The travelling pedlar's covered wagon and what stands about it, one mesh: +z is the side that faces the road, the
## counter folds down there under a striped awning, the shafts rest on the grass at +x where the horse stands. What lies
## on the counter is what he sells that day. Real things it comes from: the bowed canvas of the Central European
## Planwagen, the fold-down counters of French fairground vans, the glass wind bells a furin seller hangs along his eaves
## in rows. A worker lays it out (some 17,000 triangles, 15 ms and more), the main thread only calls build().

const FLOOR := 0.80            # m above the grass: the wagon's boards
const RIM := 1.46              # top of the side boards
const HALF := Vector2(1.36, 0.74)   # half length, half width
const DECK := 1.03             # the counter
const EAVE := Vector2(1.60, 1.93)   # z, y of the awning's lip
const MADDER := Color("c5523f")
const LINEN := Color("fff0d2")
const BODY := Color("1f6f86")
const BODY2 := Color("2b8398")
const PANEL := Color("f4d9a0")
const TYRE := Color("4a3f4c")
const FLOWER := [Color("f7c14e"), Color("ef7f8c"), Color("fff2d0"), Color("a9c7f2")]
const STRAW := Color("dcae55")
const WOOD := Color("a8713f")
## What stands on the grass: [shape, place on the wagon's ground plan (y = on top of the one before), turn, its collider
## (radius or half extents, height)].
const YARD := [["sheaf", Vector3(2.30, 0, 1.25), 0.4, [0.27, 0.95]], ["bucket", Vector3(2.02, 0, 0.66), 1.2, [0.18, 0.28]],
	["barrel", Vector3(-1.86, 0, -0.62), 0.0, [0.32, 0.86]], ["carrots", Vector3(1.72, 0, 1.56), 0.35, [Vector2(0.33, 0.24), 0.30]],
	["crate", Vector3(-2.52, 0, -0.10), 0.5, [Vector2(0.27, 0.27), 0.50]], ["basket", Vector3(-2.52, 0.50, -0.10), 1.4, []],
	["stool", Vector3(-0.75, 0, 2.05), 0.8, [0.17, 0.48]]]


## The wagon with `wares` (item ids and "up_…" ids) on the counter; `spots`: where each row of YARD stands, in the wagon's
## frame (the wheels follow the slope, each thing stands on its own bit of grass).
func lay_out(wares: Array, spots: Array) -> void:
	_chassis()
	_box()
	_canvas()
	_counter()
	_inside()
	_eaves()
	_pennant()
	var n := mini(wares.size(), 5)
	for i in n:
		_lay(str(wares[i]), Vector3(lerpf(-0.92, 0.92, (i + 0.5) / n), DECK + 0.026, 0.985))
	for i in mini(YARD.size(), spots.size()):
		var from := _p.size()
		call("_" + str(YARD[i][0]))
		var at: Transform3D = spots[i]
		for j in range(from, _p.size()):
			_p[j] = at * _p[j]
			_n[j] = (at.basis * _n[j]).normalized()


# ---- the wagon --------------------------------------------------------------------------------------------------------

func _chassis() -> void:
	for z in [-0.42, 0.42]:
		beam(Vector3(-1.30, FLOOR - 0.13, z), Vector3(1.42, FLOOR - 0.13, z), 0.10, DARK, BASE, 0.12)
	for end in [[-0.86, 0.47], [0.90, 0.39]]:
		var x: float = end[0]
		var r: float = end[1]
		beam(Vector3(x, r, -0.94), Vector3(x, r, 0.94), 0.075, IRON)
		block(Vector3(x, (r + FLOOR - 0.13) * 0.5, 0), Vector3(0.15, FLOOR - 0.13 - r, 0.74), DARK)
		for s in [-1.0, 1.0]:
			_wheel(Vector3(x, r, 0.865 * s), r, s)
	# the shafts lie on the grass while the horse is out
	for s in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		for i in 8:
			var u := i / 7.0
			pts.append(Vector3(1.36 + 1.95 * u, lerpf(FLOOR - 0.16, 0.075, smoothstep(0.0, 1.0, u)) + 0.05 * sin(u * PI), s * (0.36 - 0.07 * sin(u * PI))))
		cord(pts, 0.036, OAK, BASE, 6)
		bead(pts[7], 0.05, 0.05, GILT, BRASS)
	beam(Vector3(1.86, 0.52, -0.33), Vector3(1.86, 0.52, 0.33), 0.05, OAK)


func _wheel(c: Vector3, r: float, side: float) -> void:
	var fr := Basis(R, F, -U) if side > 0.0 else Basis(R, -F, U)   # the lathe's axis along the axle
	lathe(c, PackedVector2Array([Vector2(r - 0.085, -0.036), Vector2(r - 0.012, -0.036), Vector2(r - 0.012, 0.036),
		Vector2(r - 0.085, 0.036), Vector2(r - 0.085, -0.036)]), MADDER, 18, BASE, fr)
	lathe(c, PackedVector2Array([Vector2(r - 0.012, -0.030), Vector2(r, -0.030), Vector2(r, 0.030), Vector2(r - 0.012, 0.030)]), TYRE, 18, BRASS, fr)
	for i in 10:
		var d := fr * radial(TAU * i / 10.0)
		beam(c + d * 0.055, c + d * (r - 0.07), 0.036, MADDER.lightened(0.10 if i % 2 else 0.02), BASE, 0.030)
		if i % 2 == 0:
			beam(c + d * (r * 0.42), c + d * (r * 0.62), 0.040, PANEL, BASE, 0.034)
	lathe(c, PackedVector2Array([Vector2(0.002, -0.07), Vector2(0.075, -0.07), Vector2(0.092, 0.0), Vector2(0.062, 0.055),
		Vector2(0.045, 0.10), Vector2(0.002, 0.11)]), GILT, 10, BRASS, fr)


func _box() -> void:
	block(Vector3(0, FLOOR - 0.03, 0), Vector3(HALF.x * 2.0, 0.07, HALF.y * 2.0), OAK)
	# back and ends: upright boards, each a little its own shade
	var n := 15
	for i in n:
		var x := lerpf(-HALF.x + 0.09, HALF.x - 0.09, i / float(n - 1))
		block(Vector3(x, (FLOOR + RIM) * 0.5, -HALF.y), Vector3(0.176, RIM - FLOOR, 0.045), BODY if i % 2 else BODY2)
	for s in [-1.0, 1.0]:
		for i in 8:
			var z := lerpf(-HALF.y + 0.09, HALF.y - 0.09, i / 7.0)
			block(Vector3(HALF.x * s, (FLOOR + RIM) * 0.5, z), Vector3(0.045, RIM - FLOOR, 0.176), BODY2 if i % 2 else BODY)
		_rail(Vector3(HALF.x * s, RIM, -HALF.y), Vector3(HALF.x * s, RIM, HALF.y), 0.075)
		_rail(Vector3(HALF.x * s * 1.012, FLOOR + 0.02, -HALF.y), Vector3(HALF.x * s * 1.012, FLOOR + 0.02, HALF.y), 0.06)
		_daisy(Vector3((HALF.x + 0.026) * s, (FLOOR + RIM) * 0.5, 0.0), R * s, 0.21, 0)
		for z in [-0.42, 0.42]:
			_daisy(Vector3((HALF.x + 0.026) * s, (FLOOR + RIM) * 0.5, z), R * s, 0.12, 1 if z > 0.0 else 3)
	_rail(Vector3(-HALF.x, RIM, -HALF.y), Vector3(HALF.x, RIM, -HALF.y), 0.075)
	_rail(Vector3(-HALF.x, FLOOR + 0.02, -HALF.y - 0.01), Vector3(HALF.x, FLOOR + 0.02, -HALF.y - 0.01), 0.06)
	# the road side is low; painted panels under the counter
	block(Vector3(0, (FLOOR + DECK) * 0.5, HALF.y - 0.02), Vector3(HALF.x * 2.0 - 0.04, DECK - FLOOR, 0.05), BODY)
	for i in 5:
		var x := (i - 2) * 0.53
		block(Vector3(x, (FLOOR + DECK) * 0.5 - 0.005, HALF.y + 0.008), Vector3(0.46, 0.155, 0.014), PANEL)
		_daisy(Vector3(x, (FLOOR + DECK) * 0.5 - 0.005, HALF.y + 0.018), F, 0.082, i)
	_rail(Vector3(-HALF.x, FLOOR + 0.02, HALF.y + 0.012), Vector3(HALF.x, FLOOR + 0.02, HALF.y + 0.012), 0.06)
	for s in [-1.0, 1.0]:
		beam(Vector3(1.32 * s, FLOOR, HALF.y - 0.02), Vector3(1.32 * s, 2.14, HALF.y - 0.02), 0.07, OAK)
		beam(Vector3(1.32 * s, FLOOR, -HALF.y + 0.03), Vector3(1.32 * s, 1.72, -HALF.y + 0.03), 0.06, OAK)
	beam(Vector3(-1.42, 2.14, HALF.y - 0.02), Vector3(1.42, 2.14, HALF.y - 0.02), 0.055, OAK)
	# a small step to climb in by, at the pedlar's end
	block(Vector3(-HALF.x - 0.17, 0.44, 0.0), Vector3(0.26, 0.045, 0.56), OAK)
	for z in [-0.24, 0.24]:
		beam(Vector3(-HALF.x - 0.02, FLOOR - 0.05, z), Vector3(-HALF.x - 0.22, 0.44, z), 0.03, IRON)


func _rail(a: Vector3, b: Vector3, w: float) -> void:
	beam(a, b, w, GILT.darkened(0.06), BASE, w * 0.8)


## A painted flower: petals, a heart, two leaves, flat on a board that faces `n`.
func _daisy(p: Vector3, n: Vector3, r: float, seed: int) -> void:
	var x := U.cross(n).normalized()
	var tint: Color = FLOWER[posmod(seed, 4)]
	for s in [-1.0, 1.0]:
		var d: Vector3 = (x * s - U * 0.42).normalized()
		face(p + d * r * 0.45, p + d * r * 1.0 - U * r * 0.24, p + d * r * 1.55, p + d * r * 1.0 + U * r * 0.24, LEAF)
	for i in 8:
		var a := i * TAU / 8.0 + seed * 0.3
		var d := x * sin(a) + U * cos(a)
		var e := x * cos(a) - U * sin(a)
		var q := p + n * 0.003
		face(q + d * r * 0.14 - e * r * 0.10, q + d * r * 0.66 - e * r * 0.21, q + d * r * 0.95, q + d * r * 0.66 + e * r * 0.21, tint)
	var c := p + n * 0.006
	for i in 6:
		var a := i * TAU / 6.0
		var b := (i + 1) * TAU / 6.0
		face(c, c + (x * sin(a) + U * cos(a)) * r * 0.22, c + (x * sin((a + b) * 0.5) + U * cos((a + b) * 0.5)) * r * 0.235,
			c + (x * sin(b) + U * cos(b)) * r * 0.22, GILT if seed % 4 else MADDER)


## Where the canvas lies at `u` along the wagon and `v` across it (0 the road side's eave, 1 the back board).
func _bow(u: float, v: float, lift := 0.0) -> Vector3:
	var a := lerpf(0.36, PI + 0.02, v)
	var sag := 0.035 * pow(sin(PI * fposmod(u * 4.0, 1.0)), 2.0) * sin(PI * clampf(v * 1.05, 0.0, 1.0))
	var r := 1.0 + lift
	return Vector3(lerpf(-1.50, 1.50, u), 1.60 + (1.06 - sag) * sin(a) * r, (0.79 - sag * 0.4) * cos(a) * r)


func _canvas() -> void:
	var stripes := 12
	var cuts := 2
	var n := 12
	for i in stripes * cuts:
		var u0 := float(i) / (stripes * cuts)
		var u1 := float(i + 1) / (stripes * cuts)
		var col := MADDER if (i / cuts) % 2 else LINEN
		for j in n:
			var v0 := float(j) / n
			var v1 := float(j + 1) / n
			_quad(_bow(u0, v0), _bow(u0, v1), _bow(u1, v1), _bow(u1, v0), col.darkened(0.10 * (1.0 - sin(PI * v0))))
	# the ends stay open but for a curtain gathered to each side
	for s in [0.0, 1.0]:
		var rim := PackedVector3Array()
		for j in 13:
			rim.append(_bow(s, j / 12.0, 0.004))
		cord(rim, 0.026, LINEN.darkened(0.12), BASE, 5)
		for j in range(6, 12):
			var a := _bow(s, j / 12.0)
			var b := _bow(s, (j + 1) / 12.0)
			_quad(a, Vector3(a.x, RIM, lerpf(a.z, -0.60, 0.72)), Vector3(b.x, RIM, lerpf(b.z, -0.60, 0.72)), b,
				LINEN.darkened(0.06 if j % 2 else 0.16), R * (1.0 if s > 0.5 else -1.0))
	for k in 4:
		var u := 0.02 + k * 0.32
		var hoop_pts := PackedVector3Array()
		for j in 13:
			hoop_pts.append(_bow(u, j / 12.0, -0.035))
		cord(hoop_pts, 0.020, OAK, BASE, 5)
	# the awning, its lip carried by two poles that stand on the counter
	for i in stripes * cuts:
		var u0 := float(i) / (stripes * cuts)
		var u1 := float(i + 1) / (stripes * cuts)
		var col := MADDER if (i / cuts) % 2 else LINEN
		var x0 := lerpf(-1.50, 1.50, u0)
		var x1 := lerpf(-1.50, 1.50, u1)
		var top := _bow(u0, 0.0)
		var top1 := _bow(u1, 0.0)
		var dip := 0.045
		var m0 := Vector3(x0, (top.y + EAVE.y) * 0.5 - dip, (top.z + EAVE.x) * 0.5)
		var m1 := Vector3(x1, (top.y + EAVE.y) * 0.5 - dip, (top.z + EAVE.x) * 0.5)
		var e0 := Vector3(x0, EAVE.y, EAVE.x)
		var e1 := Vector3(x1, EAVE.y, EAVE.x)
		_quad(top, top1, m1, m0, col, Vector3(0, 0.93, 0.36))
		_quad(m0, m1, e1, e0, col, Vector3(0, 0.97, 0.22))
		# the valance: one tongue a stripe, loose in the wind
		var in0 := 0.09 if i % 2 == 0 else 0.17
		var in1 := 0.17 if i % 2 == 0 else 0.09
		var j0 := _p.size()
		point(e0, F, col, SILK, 0.0)
		point(e1, F, col, SILK, 0.0)
		point(e1 - U * in1, F, col.darkened(0.08), SILK, 0.10)
		point(e0 - U * in0, F, col.darkened(0.08), SILK, 0.10)
		_tri.append_array(PackedInt32Array([j0, j0 + 1, j0 + 2, j0, j0 + 2, j0 + 3]))
	beam(Vector3(-1.50, EAVE.y, EAVE.x), Vector3(1.50, EAVE.y, EAVE.x), 0.034, OAK)
	for s in [-1.0, 1.0]:
		beam(Vector3(1.16 * s, DECK, 1.24), Vector3(1.38 * s, EAVE.y, EAVE.x), 0.036, OAK)
		bead(Vector3(1.50 * s, EAVE.y, EAVE.x), 0.05, 0.05, GILT, BRASS)


## A sheet of cloth. Without a normal of its own it belongs to the bow, whose corners share the round's.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, n := Vector3.ZERO) -> void:
	var i := _p.size()
	for q: Vector3 in [a, b, c, d]:
		point(q, n if n != Vector3.ZERO else (q - Vector3(q.x, 1.45, 0.0)).normalized(), col, BASE, 0.0)
	var front := (b - a).cross(c - a).dot(n if n != Vector3.ZERO else (a + c) * 0.5 - Vector3((a.x + c.x) * 0.5, 1.45, 0.0)) < 0.0
	_tri.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3] if front else [i, i + 2, i + 1, i, i + 3, i + 2]))


func _counter() -> void:
	for k in 3:
		block(Vector3(0, DECK, 0.80 + 0.185 * k), Vector3(2.44, 0.045, 0.178), OAK.lightened(0.05 * k))
	_rail(Vector3(-1.23, DECK, 1.268), Vector3(1.23, DECK, 1.268), 0.055)
	for s in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		for j in 6:
			pts.append(Vector3(1.31 * s, 1.92, HALF.y).lerp(Vector3(1.20 * s, DECK + 0.02, 1.24), j / 5.0) - U * (0.10 * sin(PI * j / 5.0)))
		cord(pts, 0.013, ROPE, BASE, 5)
	# a runner of striped cloth hangs over the edge under the wares
	for i in 9:
		var x0 := (i - 4.5) * 0.085 - 0.72
		var col := LINEN if i % 2 else BODY2
		face(Vector3(x0, DECK + 0.026, 0.80), Vector3(x0, DECK + 0.026, 1.302), Vector3(x0 + 0.085, DECK + 0.026, 1.302), Vector3(x0 + 0.085, DECK + 0.026, 0.80), col)
		face(Vector3(x0, DECK + 0.026, 1.302), Vector3(x0, DECK - 0.20, 1.302), Vector3(x0 + 0.085, DECK - 0.20, 1.302), Vector3(x0 + 0.085, DECK + 0.026, 1.302), col, SILK, 0.0, 0.05)


## What can be seen inside: two shelves of jars and tins, a rolled blanket where he sleeps, sacks.
func _inside() -> void:
	var glaze := [Color("e9b04e"), Color("8fb7c9"), Color("b8543f"), Color("7f9a55"), Color("e8d6b0"), Color("6c5a86")]
	for row in 2:
		var y := 1.26 + 0.42 * row
		block(Vector3(0, y, -0.60), Vector3(2.52, 0.032, 0.24), OAK)
		for i in 11:
			var x := -1.10 + 0.22 * i
			var c: Color = glaze[(i * 5 + row * 3) % 6]
			var h := 0.17 + 0.05 * sin(i * 2.7 + row)
			var r := 0.062 + 0.014 * cos(i * 1.9 + row)
			if (i + row) % 4 == 3:
				block(Vector3(x, y + 0.016 + h * 0.5, -0.61), Vector3(0.13, h, 0.12), c)
				block(Vector3(x, y + 0.016 + h * 0.5, -0.548), Vector3(0.085, h * 0.5, 0.006), LINEN)
			else:
				lathe(Vector3(x, y + 0.016, -0.60), PackedVector2Array([Vector2(r * 0.8, 0.0), Vector2(r, h * 0.35), Vector2(r * 0.92, h * 0.72),
					Vector2(r * 0.55, h * 0.88), Vector2(r * 0.62, h), Vector2(0.002, h)]), c, 8)
				bead(Vector3(x, y + 0.016 + h, -0.60), r * 0.62, 0.03, LINEN if i % 2 else MADDER)
	lathe(Vector3(0.92, FLOOR + 0.16, -0.16), PackedVector2Array([Vector2(0.002, -0.34), Vector2(0.15, -0.34), Vector2(0.155, 0.34), Vector2(0.002, 0.34)]),
		Color("7b86b8"), 12, BASE, axis_basis(R))
	for z in [-0.34, 0.02]:
		hoop(Vector3(0.92 + z * 0.0, FLOOR + 0.16, -0.16) + R * (z + 0.16), 0.157, 0.012, LINEN, axis_basis(R), 12, BASE)
	# flour, oats, beans: tied at the neck, each leaning a little
	for i in 3:
		var foot := Vector3(-0.30 - 0.33 * i, FLOOR + 0.005, -0.20 + 0.08 * (i % 2))
		var fr := axis_basis((U + R * 0.10 * sin(i * 2.3 + 0.6) + F * 0.06 * cos(i * 1.7)).normalized())
		lathe(foot, PackedVector2Array([Vector2(0.120, 0.0), Vector2(0.158, 0.05), Vector2(0.162, 0.15), Vector2(0.122, 0.245), Vector2(0.042, 0.295),
			Vector2(0.078, 0.350), Vector2(0.002, 0.325)]), Color("e2c792").darkened(0.07 * i), 11, BASE, fr)
		hoop(foot + fr * (U * 0.293), 0.043, 0.010, [MADDER, BODY2, ROPE][i], fr, 9, BASE)


## Along the eave: pans, bunches of herbs, garlic, a row of glass bells with paper tails, and the lamp by his end.
func _eaves() -> void:
	var y := EAVE.y - 0.03
	for i in 9:
		var x := -1.16 + 0.27 * i
		var top := Vector3(x, 2.08, 0.80)
		match i % 3:
			0:
				# a glass bell: a dome, a brass lip, a tongue with a slip of paper that turns in the wind
				var c := Vector3(x, y - 0.10, EAVE.x - 0.04)
				beam(c + U * 0.10, c, 0.007, ROPE)
				lathe(c, PackedVector2Array([Vector2(0.066, -0.10), Vector2(0.078, -0.055), Vector2(0.058, -0.012), Vector2(0.002, 0.0)]),
					Color("8fdcec") if i % 2 else Color("f3b0bd"), 10, 25)
				beam(c - U * 0.05, c - U * 0.16, 0.006, ROPE)
				face(c - U * 0.15 - R * 0.022, c - U * 0.31 - R * 0.022, c - U * 0.31 + R * 0.022, c - U * 0.15 + R * 0.022,
					LINEN if i % 2 else FLOWER[1], SILK, 0.03, 0.15)
			1:
				# herbs, stalks up
				beam(top, top - U * 0.10, 0.008, ROPE)
				for j in 9:
					var d := radial(j * 2.4)
					leaf(top - U * 0.10, (d * 0.34 - U) * (0.24 + 0.05 * sin(j * 1.7 + i)), 0.040, MOSS if j % 3 else LEAF, d)
				for j in 4:
					bead(top - U * (0.30 + 0.02 * j) + radial(j * 1.9) * 0.075, 0.022, 0.03, Color("b79be0") if i % 2 else FLOWER[0])
			2:
				# a pan
				beam(top, top - U * 0.20, 0.020, IRON)
				lathe(top - U * 0.34, PackedVector2Array([Vector2(0.002, -0.012), Vector2(0.12, -0.010), Vector2(0.145, 0.035)]),
					Color("c9763f"), 14, BRASS, Basis(R, F, -U))
	var post := Vector3(-1.40, EAVE.y + 0.02, EAVE.x + 0.02)
	beam(post, post - R * 0.20 + U * 0.03, 0.026, IRON)
	lamp(post - R * 0.20 - U * 0.24, 1.0)
	beam(post - R * 0.20 + U * 0.03, post - R * 0.20 - U * 0.02, 0.012, IRON)


## A pole at the back corner; the pennant streams along the road.
func _pennant() -> void:
	var foot := Vector3(-HALF.x - 0.02, FLOOR, -HALF.y - 0.03)
	beam(foot, foot + U * 2.95, 0.045, OAK)
	bead(foot + U * 3.0, 0.055, 0.07, GILT, BRASS)
	var a := foot + U * 2.86
	for k in 7:
		var t0 := k / 7.0
		var t1 := (k + 1) / 7.0
		var h0 := lerpf(0.44, 0.03, t0)
		var h1 := lerpf(0.44, 0.03, t1)
		var p0 := a - R * (1.15 * t0) - U * (0.22 + 0.10 * t0 * t0)
		var p1 := a - R * (1.15 * t1) - U * (0.22 + 0.10 * t1 * t1)
		var col := MADDER if k % 2 else MADDER.lightened(0.08)
		var i := _p.size()
		point(p0 + U * h0 * 0.5, F, col, SILK, 0.30 * t0)
		point(p0 - U * h0 * 0.5, F, col, SILK, 0.30 * t0)
		point(p1 - U * h1 * 0.5, F, col, SILK, 0.30 * t1)
		point(p1 + U * h1 * 0.5, F, col, SILK, 0.30 * t1)
		_tri.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))
	var c := a - R * 0.24 - U * 0.225
	for side in [-1.0, 1.0]:
		var q: Vector3 = c + F * 0.012 * side
		for i in 4:
			var d := (R * cos(i * PI * 0.5) + U * sin(i * PI * 0.5))
			var e := (R * cos((i + 0.5) * PI * 0.5) + U * sin((i + 0.5) * PI * 0.5))
			var f := (R * cos((i - 0.5) * PI * 0.5) + U * sin((i - 0.5) * PI * 0.5))
			face(q, q + f * 0.045, q + d * 0.135, q + e * 0.045, GILT.lightened(0.25), SILK, 0.06, 0.06)


# ---- what stands about ------------------------------------------------------------------------------------------------

## Boards set round a middle, every other one a little darker; `woven`: the rows change places, like wickerwork.
func _staves(profile: PackedVector2Array, n: int, a: Color, b: Color, woven := false) -> void:
	for i in n:
		var d0 := radial(TAU * i / n)
		var d1 := radial(TAU * (i + 1) / n)
		for j in range(1, profile.size()):
			var p := profile[j - 1]
			var q := profile[j]
			face(d0 * p.x + U * p.y, d1 * p.x + U * p.y, d1 * q.x + U * q.y, d0 * q.x + U * q.y, b if (i + (j if woven else 0)) % 2 else a)


## The horse's oats, tied at the waist with a twist of their own straw.
func _sheaf() -> void:
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.17, 0.24), Vector2(0.105, 0.44), Vector2(0.17, 0.64), Vector2(0.25, 0.84), Vector2(0.002, 0.90)]),
		STRAW.darkened(0.30), 12)
	for i in 78:
		var r := sqrt((i % 39 + 0.5) / 39.0)
		var d := radial(i * 2.39996)
		var e := radial(i * 2.39996 + 0.35 * sin(i * 1.7))
		var w := U.cross(e).normalized()
		var col := STRAW.lightened(0.20 * r * absf(sin(i * 2.7))).darkened(0.16 * (1.0 - r))
		var foot := d * (0.12 + 0.18 * r)
		var waist := e * (0.055 + 0.075 * r) + U * 0.45
		var neck := e * (0.12 + 0.17 * r) + U * (0.84 + 0.05 * sin(i * 4.1))
		var tip := neck + e * (0.05 + 0.09 * r) + U * (0.17 - 0.13 * r)
		face(foot - w * 0.016, foot + w * 0.016, waist + w * 0.012, waist - w * 0.012, col.darkened(0.08))
		face(waist - w * 0.012, waist + w * 0.012, neck + w * 0.010, neck - w * 0.010, col)
		# the ear: a slim lozenge, bowed outward
		var belly := neck.lerp(tip, 0.45) + e * 0.012
		face(neck, belly + w * 0.021, tip, belly - w * 0.021, col.lightened(0.16))
	for y in [0.425, 0.465]:
		hoop(U * y, 0.142, 0.017, STRAW.darkened(0.14), Basis(R, 0.09 if y > 0.45 else -0.06), 14, BASE)


## Well water, a rope for a handle.
func _bucket() -> void:
	_staves(PackedVector2Array([Vector2(0.135, 0.0), Vector2(0.175, 0.27), Vector2(0.155, 0.27), Vector2(0.148, 0.20)]), 13, WOOD, WOOD.darkened(0.13))
	lathe(U * 0.215, PackedVector2Array([Vector2(0.150, 0.0), Vector2(0.002, 0.0)]), Color("6fb9d2"), 13, 25)
	for row in [[0.144, 0.05], [0.164, 0.19]]:
		lathe(U * row[1], PackedVector2Array([Vector2(row[0], 0.0), Vector2(row[0] + 0.006, 0.035)]), IRON.lightened(0.16), 13, BRASS)
	var pts := PackedVector3Array()
	for i in 9:
		var a := PI * i / 8.0
		pts.append(Vector3(cos(a) * 0.172, 0.262 + 0.055 * sin(a), 0.195 * sin(a)))
	cord(pts, 0.010, ROPE)


func _apple(p: Vector3, r: float, i: int) -> void:
	var up := (U + radial(i * 2.4) * 0.45).normalized()
	var fr := axis_basis(up)
	lathe(p, PackedVector2Array([Vector2(0.002, -r * 0.86), Vector2(r * 0.80, -r * 0.60), Vector2(r, r * 0.14), Vector2(r * 0.66, r * 0.82), Vector2(0.002, r * 0.62)]),
		Color("d4412f").lerp(Color("eaa23c"), 0.5 * maxf(0.0, sin(i * 1.9))), 8, BASE, fr)
	beam(p + up * r * 0.60, p + up * r * 1.12, 0.009, DARK)
	if i % 4 == 0:
		leaf(p + up * r * 0.9, (radial(i * 1.3) + U * 0.3) * r * 1.1, r * 0.36, LEAF, U)


func _barrel() -> void:
	_staves(PackedVector2Array([Vector2(0.258, 0.0), Vector2(0.302, 0.20), Vector2(0.318, 0.40), Vector2(0.302, 0.60), Vector2(0.260, 0.80), Vector2(0.236, 0.80), Vector2(0.236, 0.68)]),
		14, WOOD.lightened(0.05), WOOD.darkened(0.10))
	for row in [[0.268, 0.03, 0.281, 0.09], [0.303, 0.19, 0.311, 0.25], [0.311, 0.55, 0.303, 0.61], [0.281, 0.71, 0.268, 0.77]]:
		lathe(Vector3.ZERO, PackedVector2Array([Vector2(row[0] + 0.005, row[1]), Vector2(row[2] + 0.005, row[3])]), IRON.lightened(0.16), 14, BRASS)
	lathe(U * 0.70, PackedVector2Array([Vector2(0.238, 0.0), Vector2(0.002, 0.06)]), DARK, 14)
	for i in 14:
		var ring := 0.0 if i == 0 else 0.105 if i < 6 else 0.175
		var a := TAU * (i - 1) / 5.0 if i < 6 else TAU * (i - 6) / 8.0
		_apple(radial(a) * ring + U * (0.895 if i == 0 else 0.855 if i < 6 else 0.795), 0.060, i)


## Slats on four posts, open on top.
func _slats(w: float, h: float, d: float, n: int) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			block(Vector3(sx * (w * 0.5 - 0.022), h * 0.5, sz * (d * 0.5 - 0.022)), Vector3(0.042, h, 0.042), WOOD.darkened(0.16))
	for k in n:
		var y := h * (k + 0.5) / n
		var col := WOOD.lightened(0.14 if k % 2 else 0.05)
		for s in [-1.0, 1.0]:
			block(Vector3(0, y, s * d * 0.5), Vector3(w + 0.022, h / n * 0.84, 0.020), col)
			block(Vector3(s * w * 0.5, y, 0), Vector3(0.020, h / n * 0.84, d - 0.02), col.darkened(0.05))
	block(U * 0.03, Vector3(w - 0.03, 0.03, d - 0.03), DARK)


## Carrots with their greens on, laid head to tail on straw.
func _carrots() -> void:
	_slats(0.66, 0.24, 0.46, 2)
	block(U * 0.13, Vector3(0.62, 0.05, 0.42), STRAW.darkened(0.12))
	for i in 15:
		var row := i / 8
		var s := 1.0 if i % 2 else -1.0
		var x := (i % 8 - (3.5 if row == 0 else 3.0)) * 0.078
		var a := Vector3(x, 0.185 + 0.048 * row, 0.115 * s)
		var fr := axis_basis((-F * s + R * 0.16 * sin(i * 3.0) + U * 0.04).normalized())
		lathe(a, PackedVector2Array([Vector2(0.006, -0.012), Vector2(0.031, 0.004), Vector2(0.030, 0.06), Vector2(0.018, 0.17), Vector2(0.002, 0.27)]),
			Color("ee7d2a").lightened(0.08 * sin(i * 2.1)), 7, BASE, fr)
		for j in 3:
			leaf(a, (F * s + U * (0.35 + 0.25 * j) + R * (j - 1) * 0.55) * 0.135, 0.024, LEAF if j else LIME, U)


func _crate() -> void:
	_slats(0.52, 0.48, 0.52, 4)
	for i in 4:
		block(Vector3((i - 1.5) * 0.134, 0.492, 0), Vector3(0.126, 0.022, 0.55), WOOD.lightened(0.10 if i % 2 else 0.18))


## Bramble berries on a leaf or two.
func _basket() -> void:
	_staves(PackedVector2Array([Vector2(0.115, 0.0), Vector2(0.160, 0.035), Vector2(0.180, 0.075), Vector2(0.186, 0.115), Vector2(0.196, 0.155), Vector2(0.176, 0.160), Vector2(0.170, 0.12)]),
		16, STRAW.darkened(0.06), STRAW.darkened(0.30), true)
	lathe(U * 0.125, PackedVector2Array([Vector2(0.172, 0.0), Vector2(0.002, 0.045)]), Color("5a2440"), 12)
	for i in 24:
		var r := sqrt((i + 0.4) / 24.0)
		bead(radial(i * 2.39996) * 0.148 * r + U * (0.182 - 0.030 * r * r), 0.027, 0.028, Color("8c2a4d") if i % 3 else Color("4c3a78"))
	for i in 4:
		leaf(radial(i * 1.6 + 0.4) * 0.12 + U * 0.16, (radial(i * 1.6 + 0.4) + U * 0.1) * 0.13, 0.042, LEAF if i % 2 else MOSS, U)
	var pts := PackedVector3Array()
	for i in 11:
		var a := PI * i / 10.0
		pts.append(Vector3(cos(a) * 0.186, 0.15 + 0.23 * sin(a), 0.0))
	cord(pts, 0.012, STRAW.darkened(0.20))


## For whoever has to wait: three legs and a cushion.
func _stool() -> void:
	lathe(U * 0.38, PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.150, 0.0), Vector2(0.166, 0.014), Vector2(0.166, 0.038), Vector2(0.002, 0.040)]), WOOD.lightened(0.08), 14)
	lathe(U * 0.42, PackedVector2Array([Vector2(0.135, 0.0), Vector2(0.156, 0.020), Vector2(0.128, 0.044), Vector2(0.002, 0.050)]), MADDER, 14)
	bead(U * 0.474, 0.017, 0.012, GILT)
	for i in 3:
		var d := radial(TAU * i / 3.0)
		var e := radial(TAU * (i + 1) / 3.0)
		beam(d * 0.105 + U * 0.385, d * 0.175, 0.034, WOOD.darkened(0.08))
		beam(d * 0.147 + U * 0.16, e * 0.147 + U * 0.16, 0.018, WOOD.darkened(0.16))


# ---- the wares --------------------------------------------------------------------------------------------------------

## A flat tray with a rim, 35 × 29 cm: five of them stand side by side.
func _tray(p: Vector3, col := OAK) -> void:
	block(p + U * 0.008, Vector3(0.335, 0.016, 0.27), col.lightened(0.10))
	for s in [-1.0, 1.0]:
		block(p + Vector3(0.167 * s, 0.022, 0), Vector3(0.018, 0.044, 0.29), col)
		block(p + Vector3(0, 0.022, 0.135 * s), Vector3(0.335, 0.044, 0.018), col)


func _heap(p: Vector3, n: int, r: float, h: float, col: Color, kind := BASE) -> void:
	for i in n:
		var d := Vector3(((i % 3) - 1) * r * 1.9, 0, (float(i / 3) - 0.5) * r * 1.9) if i < 6 else Vector3((i - 6.5) * r * 1.8, h * 1.05, 0)
		var c := p + d + U * (0.016 + h * 0.6)
		lathe(c, PackedVector2Array([Vector2(0.002, -h * 0.55), Vector2(r * 0.72, -h * 0.5), Vector2(r, -h * 0.05), Vector2(r * 0.74, h * 0.42), Vector2(0.002, h * 0.55)]),
			col.lightened(0.07 * sin(i * 2.1)), 9, kind)


func _lay(id: String, p: Vector3) -> void:
	match id:
		"dango":
			_tray(p, ROPE)
			_heap(p, 8, 0.056, 0.075, Color("d98d45"))
			for i in 6:
				var c := p + Vector3(((i % 3) - 1) * 0.106, 0.098, (float(i / 3) - 0.5) * 0.106)
				block(c, Vector3(0.062, 0.006, 0.010), LINEN, Basis(U, 0.6))
		"apple", "roasted_apple":
			_tray(p)
			_heap(p, 8, 0.050, 0.092, Color("cf3a2c") if id == "apple" else Color("8f3d1f"))
			for i in 6:
				beam(p + Vector3(((i % 3) - 1) * 0.095, 0.105, (float(i / 3) - 0.5) * 0.095), p + Vector3(((i % 3) - 1) * 0.095 + 0.008, 0.135, (float(i / 3) - 0.5) * 0.095), 0.008, DARK)
		"carrot":
			_tray(p)
			for i in 9:
				var a := p + Vector3((i - 4) * 0.036, 0.040 + 0.030 * (i % 2), -0.11)
				var fr := axis_basis((F + R * 0.10 * sin(i * 3.0)).normalized())
				lathe(a, PackedVector2Array([Vector2(0.024, 0.0), Vector2(0.027, 0.03), Vector2(0.016, 0.15), Vector2(0.002, 0.23)]), Color("ea7a27"), 7, BASE, fr)
				for j in 3:
					leaf(a, (-F + U * 0.5 + R * (j - 1) * 0.4) * 0.12, 0.018, LEAF, U)
		"grilled_fish":
			_tray(p)
			for i in 4:
				var x := (i - 1.5) * 0.085
				beam(p + Vector3(x, 0.045, -0.16), p + Vector3(x, 0.045, 0.17), 0.010, ROPE)
				var q := p + Vector3(x, 0.048, 0.0)
				lathe(q - F * 0.10, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.032, 0.05), Vector2(0.034, 0.10), Vector2(0.013, 0.18), Vector2(0.03, 0.215), Vector2(0.002, 0.22)]),
					Color("b9712f"), 8, BASE, axis_basis(F))
				for j in 3:
					block(q + F * (-0.04 + 0.04 * j) + U * 0.034, Vector3(0.036, 0.004, 0.010), Color("6b3a18"))
		"rice":
			_tray(p, LEAF)
			for i in 5:
				var q := p + Vector3((i - 2) * 0.060, 0.018, 0.085 * (i % 2) - 0.035)
				for s in [0.0, PI]:
					var fr := Basis(U, s)
					var a := q + fr * Vector3(-0.045, 0.0, 0.022)
					var b := q + fr * Vector3(0.045, 0.0, 0.022)
					var c := q + fr * Vector3(0.0, 0.085, 0.018)
					face(a, b, c, c, Color("fffaf0"))
					face(q + fr * Vector3(-0.018, 0.0, 0.024), q + fr * Vector3(0.018, 0.0, 0.024), q + fr * Vector3(0.018, 0.034, 0.023), q + fr * Vector3(-0.018, 0.034, 0.023), Color("35472f"))
				face(q + Vector3(-0.045, 0, 0.022), q + Vector3(0, 0.085, 0.018), q + Vector3(0, 0.085, -0.018), q + Vector3(-0.045, 0, -0.022), Color("efe8d8"))
				face(q + Vector3(0.045, 0, -0.022), q + Vector3(0, 0.085, -0.018), q + Vector3(0, 0.085, 0.018), q + Vector3(0.045, 0, 0.022), Color("efe8d8"))
		"pumpkin":
			for i in 3:
				var s := 0.80 - 0.13 * i
				var q := p + Vector3([-0.10, 0.03, 0.13][i], 0.0, 0.05 * (i % 2))
				for j in 8:
					var d := radial(j * TAU / 8.0)
					lathe(q + d * 0.042 * s, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.046, 0.02), Vector2(0.056, 0.07), Vector2(0.040, 0.125), Vector2(0.004, 0.135)]) ,
						Color("e8842a") if j % 2 else Color("f19a3c"), 6, BASE, Basis.IDENTITY.scaled(Vector3.ONE * s))
				beam(q + U * 0.125 * s, q + U * 0.18 * s + R * 0.02, 0.022 * s, MOSS)
		"sun_tea":
			for i in 5:
				var q := p + Vector3((i - 2) * 0.074, 0.0, 0.055 * (i % 2) - 0.02)
				lathe(q, PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.034, 0.0), Vector2(0.036, 0.11), Vector2(0.015, 0.15), Vector2(0.016, 0.185), Vector2(0.002, 0.185)]),
					Color("f0a73c"), 9, 25)
				bead(q + U * 0.19, 0.019, 0.022, OAK)
				block(q + Vector3(0, 0.06, 0.036), Vector3(0.036, 0.045, 0.004), LINEN)
		"moon_mochi":
			for i in 4:
				var q := p + Vector3((i - 1.5) * 0.09, 0.0, 0.06 * (i % 2) - 0.03)
				lathe(q, PackedVector2Array([Vector2(0.018, 0.0), Vector2(0.046, 0.018), Vector2(0.049, 0.024), Vector2(0.002, 0.020)]), Color("8fb0c9"), 10)
				lathe(q + U * 0.02, PackedVector2Array([Vector2(0.036, 0.0), Vector2(0.031, 0.035), Vector2(0.016, 0.052), Vector2(0.002, 0.055)]), Color("fff4d8"), 10)
				bead(q + U * 0.075, 0.009, 0.012, Color("f0c050"))
		"news":
			# his map, half unrolled, a compass on its corner
			face(p + Vector3(-0.17, 0.006, -0.11), p + Vector3(-0.17, 0.006, 0.12), p + Vector3(0.14, 0.006, 0.12), p + Vector3(0.14, 0.006, -0.11), Color("f2dfb4"))
			cord(PackedVector3Array([p + Vector3(-0.12, 0.009, 0.06), p + Vector3(-0.04, 0.009, 0.01), p + Vector3(0.03, 0.009, 0.05), p + Vector3(0.10, 0.009, -0.05)]), 0.004, MADDER, BASE, 4)
			lathe(p + Vector3(0.155, 0.022, -0.115), PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.022, 0.0), Vector2(0.022, 0.235), Vector2(0.002, 0.235)]), Color("e6cd97"), 9, BASE, Basis(R, F, -U))
			lathe(p + Vector3(-0.13, 0.008, -0.07), PackedVector2Array([Vector2(0.036, 0.0), Vector2(0.036, 0.016), Vector2(0.026, 0.02), Vector2(0.002, 0.018)]), GILT, 12, BRASS)
		_:
			_trinket(id, p)


## The one fine thing of the day, on a dark cushion.
func _trinket(id: String, p: Vector3) -> void:
	lathe(p, PackedVector2Array([Vector2(0.115, 0.0), Vector2(0.13, 0.025), Vector2(0.10, 0.05), Vector2(0.002, 0.056)]), Color("533a6e"), 12)
	var q := p + U * 0.056
	match id:
		"up_hp":
			hoop(q + U * 0.012, 0.062, 0.008, GILT, Basis.IDENTITY, 14)
			bead(q + Vector3(0, 0.024, 0.062), 0.026, 0.036, Color("e2455c"), 25)
		"up_mana":
			for i in 3:
				var d := radial(i * 2.2) * 0.028
				var h := 0.15 - 0.035 * i
				lathe(q + d, PackedVector2Array([Vector2(0.018, 0.0), Vector2(0.024, h * 0.62), Vector2(0.002, h)]), Color("79c9ff"), 6, 25,
					Basis(radial(i * 2.2 + 1.5), 0.16 * i))
		"up_broom":
			lathe(q + U * 0.03 - R * 0.10, PackedVector2Array([Vector2(0.012, 0.0), Vector2(0.026, 0.03), Vector2(0.058, 0.17), Vector2(0.044, 0.22), Vector2(0.002, 0.20)]), Color("e3b964"), 10, BASE, axis_basis(R))
			for x in [0.03, 0.055]:
				hoop(q + U * 0.03 + R * (x - 0.10), 0.030, 0.007, MADDER, axis_basis(R), 10, BASE)
		_:
			lathe(q, PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.040, 0.045), Vector2(0.028, 0.072), Vector2(0.002, 0.074)]), Color("f7a6cf"), 8, 25)
			hoop(q + U * 0.045, 0.043, 0.006, GILT, Basis.IDENTITY, 12)
