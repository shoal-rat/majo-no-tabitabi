extends "res://systems/world/atelier_mesh.gd"
## What hangs, stands and grows on a house: balconies somebody lives on, washing, signs, window boxes, chimneys, dormers,
## vanes, roof gardens, corner turrets, and what is left standing by a street wall.
## Local metres: the origin touches the wall, roof or floor, +Z looks away from the house. systems/world/house_parts.gd
## lays the pieces out and joins them into a few meshes; render/ornament.gdshader paints the finishes.
const PANE := 10
const BLOOM := 19
const TILES := 21          # roof tiles in the pigment given, v = the eave's height
const BRICKS := 23
const ASHLAR := 13
const LIMED := 20          # a plastered wall, v = the eave over it
const AROUND := 900.0      # v of an eight-sided LIMED wall: from here on the metres round it, so that its coat runs over the edges
const HEWN := 28           # dressed stone and joinery under a brush
const OUTER := 1.0          # v of HEWN and ASHLAR: gone from behind, as the houses are hollow and a camera may stand in one
const PRINT := 29          # a cell of render/tex/signs.png: colour = (u, v, cell / 64)
const SHADE := 0.02          # square metres: smaller triangles throw no shadow
const SHADE_OF := {"posters": INF, "stair": 0.1}      # flat ones none at all, a tower only its large faces
const CREST := Vector2(0.02, 0.07)      # square metres and least height of a triangle that is more than a dot from over the way
## Pieces whose back is a wall. What lies in it is dropped.
const WALLED := ["stair", "buttress", "awning", "sign", "box", "footing", "front", "inn", "logs", "bench",
	"crates", "barrels", "tubs", "posters"]
const TERRA := Color("c9683f")
const LEAD := Color("5f7470")
const STRAW := Color("cf9a45")
const PETALS := [[Color("e5394a"), Color("f7869c")], [Color("8a5fd3"), Color("c9a6f4")], [Color("f39a24"), Color("ffd765")],
	[Color("f06fa0"), Color("ffd0dc")], [Color("f4f1e6"), Color("ffe39a")]]
const LEAVES := [Color("3f7d46"), Color("5c9a43"), Color("2f6a4c"), Color("86ad48")]
const TIMBERS := [Color("2f6f73"), Color("8a4b34"), Color("3b527e"), Color("a83f45"), Color("5b7a4a")]
const LINEN := [Color("f7efdc"), Color("9cc7e4"), Color("f0a5a0"), Color("f6d27c"), Color("a9d8b4"), Color("fbf8ef"),
	Color("d2454f"), Color("3b5a94"), Color("7a5aa8")]
const LIGHTS := [Color("ffbf64"), Color("ffa24a"), Color("ff8f5c"), Color("9fd4ff"), Color("c9a4ff")]
const WASHES := [Color("f0ddb4"), Color("e7bda6"), Color("cddbe2"), Color("dfe0b8")]
const BRICK := [Color("b0603f"), Color("8f4a3c"), Color("c2a88a")]
## Weathercocks, metres, looking right.
const PLATES := [
	[[-0.42, 0.0, -0.36, 0.0, -0.32, 0.20, -0.24, 0.27, 0.02, 0.30, 0.12, 0.20, 0.14, 0.0, 0.20, 0.0, 0.22, 0.22, 0.30, 0.34, 0.40, 0.36,
		0.44, 0.44, 0.40, 0.54, 0.41, 0.64, 0.34, 0.58, 0.27, 0.58, 0.21, 0.64, 0.21, 0.52, 0.12, 0.44, -0.02, 0.50, -0.20, 0.46,
		-0.32, 0.36, -0.40, 0.50, -0.38, 0.68, -0.46, 0.70, -0.49, 0.50, -0.42, 0.28]],
	[[-0.66, -0.02, -0.36, 0.06, 0.56, 0.17, 0.56, 0.21, -0.36, 0.13, -0.66, 0.16],
		[-0.20, 0.12, 0.14, 0.15, 0.26, 0.02, 0.32, 0.05, 0.20, 0.24, 0.08, 0.28, 0.12, 0.44, 0.30, 0.36, 0.31, 0.41, 0.12, 0.56,
		0.17, 0.62, 0.32, 0.63, 0.14, 0.70, 0.02, 0.98, -0.02, 0.72, -0.17, 0.67, -0.03, 0.62, -0.04, 0.50, -0.34, 0.36, -0.46, 0.40,
		-0.24, 0.22]],
	[[-0.10, 0.0, 0.02, 0.0, 0.04, 0.14, 0.20, 0.22, 0.30, 0.40, 0.30, 0.56, 0.42, 0.60, 0.30, 0.66, 0.32, 0.76, 0.22, 0.72, 0.16, 0.78,
		0.12, 0.66, 0.10, 0.50, -0.04, 0.36, -0.20, 0.42, -0.26, 0.62, -0.42, 0.70, -0.36, 0.58, -0.52, 0.54, -0.40, 0.46, -0.50, 0.34,
		-0.34, 0.34, -0.22, 0.18, -0.08, 0.12]],
	[[0.30, 0.62, 0.24, 0.42, 0.04, 0.40, 0.20, 0.28, 0.14, 0.08, 0.31, 0.20, 0.48, 0.08, 0.42, 0.28, 0.58, 0.40, 0.37, 0.42],
		[0.02, 0.36, -0.30, 0.44, -0.62, 0.60, -0.36, 0.38, -0.52, 0.34, -0.22, 0.32, -0.42, 0.16, 0.08, 0.26]]]


var _fine := false          # what is built now is lost at 50 m


## One piece by its name in the parts files: v its variant, m its measure (height, slope, length) where it has one.
func make(piece: String, v: int, m := 0.0) -> Array:
	match piece:
		"bal_garden": _garden(v)
		"bal_linen": _linen(v)
		"bal_parlour": _parlour(v)
		"bal_herbs": _herbs(v)
		"bal_witch": _witch(v)
		"awning": _awning(v)
		"wash": _wash(v, m)
		"flags": _flags(v, m)
		"sign": _sign(v)
		"board": _board(v)
		"box": _window_box(v)
		"stack": _stack(v, m)
		"dormer": _dormer(v, m)
		"finial": _finial(v)
		"vane": _vane(v)
		"mast": _mast(v)
		"arbour": _arbour(v)
		"loft": _loft(v)
		"scope": _scope()
		"turret": _turret(v)
		"stair": _stair(v, m)
		"pipe": _pipe(v, m)
		"crates": _crates(v)
		"barrels": _barrels(v)
		"tubs": _tubs(v)
		"posters": _posters(v)
		"buttress": _buttress(v)
		"logs": _logs(v)
		"bench": _bench(v)
		"bed": _bed(v)
		"creeper": _creeper(v, m)
		"footing": _footing(v, m)
		"torch": _torch()
		"pennon": _pennon(v, m)
		"crown_gate": _crown_gate(v)
		"front": _front(v)
		"inn": _inn(v)
		"cradle": _cradle()
		"border": _border(v)
	return take(piece in WALLED, m + 0.35 if piece == "stair" else INF, SHADE_OF.get(piece, SHADE))


func point(p: Vector3, n: Vector3, color: Color, kind: int, v: float) -> void:
	if kind == PRINT:                 # numbers, not a pigment
		_p.append(p)
		_n.append(n)
		_colors.append(color)
		_uvs.append(Vector2(kind, v))
	else:
		super(p, n, Color(color, 0.0 if _fine else 1.0), kind, v)


## All since the last take in four parts: what is seen across a square, what only from near by, what throws a shadow worth
## drawing and what still counts from over the way (both the large triangles of the first). Each: points, normals, colours,
## finishes, triangles, which points are roof tiles, which are panes. After them the lanterns and how large each is. walled:
## leave out what lies in the wall behind, which ends high metres up. least: square metres of the smallest triangle that
## throws a shadow.
func take(walled := false, high := INF, least := SHADE) -> Array:
	if walled:
		var seen := PackedInt32Array()
		for t in range(0, _tri.size(), 3):
			var a := _p[_tri[t]]
			var b := _p[_tri[t + 1]]
			var c := _p[_tri[t + 2]]
			if maxf(a.z, maxf(b.z, c.z)) > 0.004 or maxf(a.y, maxf(b.y, c.y)) > high:
				seen.append_array([_tri[t], _tri[t + 1], _tri[t + 2]])
		_tri = seen
	var out := []
	for part in 4:
		var a := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedInt32Array(),
			PackedInt32Array(), PackedInt32Array()]
		var to := PackedInt32Array()
		to.resize(_p.size())
		to.fill(-1)
		for t in range(0, _tri.size(), 3):
			var i := _tri[t]
			if (_colors[i].a < 0.5) != (part == 1):
				continue
			if part > 1:
				var e := _p[_tri[t + 1]] - _p[i]
				var f := _p[_tri[t + 2]] - _p[i]
				var twice := e.cross(f).length()
				if part == 2 and twice < least * 2.0 or part == 3 and (twice < CREST.x * 2.0
						or twice < CREST.y * maxf(maxf(e.length(), f.length()), e.distance_to(f))):
					continue
			for k in 3:
				i = _tri[t + k]
				if to[i] < 0:
					to[i] = a[0].size()
					if _uvs[i].x == TILES:
						a[5].append(to[i])
					elif _uvs[i].x == PANE:
						a[6].append(to[i])
					a[0].append(_p[i])
					a[1].append(_n[i])
					a[2].append(Color(_colors[i], 1.0))
					a[3].append(_uvs[i])
				a[4].append(to[i])
		out.append(a)
	out.append_array([_lamps, _sizes])
	_lamps = PackedVector3Array()
	_sizes = PackedFloat32Array()
	_p = PackedVector3Array()
	_n = PackedVector3Array()
	_colors = PackedColorArray()
	_uvs = PackedVector2Array()
	_tri = PackedInt32Array()
	return out


# ---- shapes

## Six points for a bead: the town has hundreds.
func bead(p: Vector3, r: float, h: float, col: Color, kind := BASE, v := 0.0) -> void:
	var at := _p.size()
	for d: Vector3 in [U, R, F, -R, -F, -U]:
		point(p + d * Vector3(r, h, r), d, col, kind, v)
	for i in 4:
		var k := 1 + (i + 1) % 4
		_tri.append_array(PackedInt32Array([at, at + 1 + i, at + k, at + 5, at + k, at + 1 + i]))


## A turned piece from pairs of radius and height.
func turned(p: Vector3, pairs: Array, col: Color, n := 6, kind := BASE, frame := Basis.IDENTITY) -> void:
	var profile := PackedVector2Array()
	for i in range(0, pairs.size(), 2):
		profile.append(Vector2(pairs[i], pairs[i + 1]))
	lathe(p, profile, col, n, kind, frame)


## The same with eight flat sides, one of them to +Z.
func prism(p: Vector3, pairs: Array, col: Color, kind := HEWN, v := 0.0) -> void:
	for j in range(2, pairs.size(), 2):
		for i in 8:
			var a := radial((i - 0.5) * PI * 0.25)
			var b := radial((i + 0.5) * PI * 0.25)
			face(p + a * pairs[j - 2] + U * pairs[j - 1], p + b * pairs[j - 2] + U * pairs[j - 1],
				p + b * pairs[j] + U * pairs[j + 1], p + a * pairs[j] + U * pairs[j + 1], col, kind, v, v)
			if v == AROUND:                                 # the seam lies at the back, in the house's wall
				for k in 4:
					_uvs[_uvs.size() - 4 + k].y += ((i + 4) % 8 + int(k in [1, 2])) * 0.765 * pairs[j - 2]


## A stave or a frame stone let into its neighbours: only its front (+Z) and its two long sides.
func stave(p: Vector3, size: Vector3, col: Color, b := Basis.IDENTITY, kind := HEWN) -> void:
	var x := b.x * size.x * 0.5
	var y := b.y * size.y * 0.5
	var z := b.z * size.z * 0.5
	face(p - x - y + z, p + x - y + z, p + x + y + z, p - x + y + z, col, kind)
	face(p + x - y + z, p + x - y - z, p + x + y - z, p + x + y + z, col, kind)
	face(p - x - y - z, p - x - y + z, p - x + y + z, p - x + y - z, col, kind)


## A flat plate from an outline of x, y pairs, standing in the plane of frame's x and y.
func plate(outline: Array, frame: Transform3D, col: Color, kind := BASE, v := 0.0) -> void:
	var pts := PackedVector2Array()
	for i in range(0, outline.size(), 2):
		pts.append(Vector2(outline[i], outline[i + 1]))
	var start := _p.size()
	for q in pts:
		point(frame * Vector3(q.x, q.y, 0.0), frame.basis.z.normalized(), col, kind, v)
	for i in Geometry2D.triangulate_polygon(pts):
		_tri.append(start + i)


## A slack line of three-sided cord.
func line(a: Vector3, b: Vector3, sag: float, col := ROPE, n := 6) -> void:
	var path := PackedVector3Array()
	for j in n + 1:
		var t := float(j) / n
		path.append(a.lerp(b, t) - U * (4.0 * sag * t * (1.0 - t)))
	cord(path, 0.011, col, BASE, 3)


## A leaf of two triangles, folded along its rib.
func blade(p: Vector3, d: Vector3, w: float, col: Color) -> void:
	var was := _fine
	_fine = true
	var across := d.cross(F if absf(d.z) < 0.7 * d.length() else U).normalized()
	var n := across.cross(d).normalized()
	if n.y + 0.4 * n.z < 0.0:
		n = -n
	var i := _p.size()
	var mid := p + d * 0.48 - n * w * 0.35
	point(p, n, col.darkened(0.34), GREEN, 0.1)
	point(mid + across * w, (n + across * 0.55).normalized(), col, GREEN, 0.35)
	point(p + d, n, col.lightened(0.16), GREEN, 0.7)
	point(mid - across * w, (n - across * 0.55).normalized(), col.darkened(0.10), GREEN, 0.35)
	_tri.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))
	_fine = was


## A flower: a shallow cup of five triangles.
func bloom(p: Vector3, axis: Vector3, r: float, col: Color) -> void:
	var was := _fine
	_fine = true
	var frame := axis_basis(axis)
	var i := _p.size()
	point(p + axis * r * 0.1, axis, col.lightened(0.30), BLOOM, 0.4)
	for k in 5:
		var d := frame * radial(TAU * k / 5.0)
		point(p + d * r + axis * r * 0.4, (axis + d * 0.9).normalized(), col.darkened(0.06 * (k % 3)), BLOOM, 0.4)
	for k in 5:
		_tri.append_array(PackedInt32Array([i, i + 1 + k, i + 1 + (k + 1) % 5]))
	_fine = was


## A bunch of flowers. mass: also the dark heart of it, all that is left from far off.
func tuft(p: Vector3, s: float, seed: int, petal: Array, leaves := 5, heads := 3, mass := false) -> void:
	if mass:
		bead(p + U * 0.10 * s, 0.13 * s, 0.13 * s, LEAVES[seed % 4].darkened(0.25), GREEN, 0.3)
		if heads:
			bead(p + U * 0.20 * s, 0.08 * s, 0.05 * s, petal[0].darkened(0.1), GREEN, 0.4)
	for j in leaves:
		var d := radial(2.4 * j + seed * 1.7)
		blade(p + d * 0.02, (d * 0.17 + F * 0.05 + U * (0.16 + 0.07 * sin(j * 3.1 + seed))) * s, 0.060 * s, LEAVES[(j + seed) % 4])
	for j in heads:
		var d := radial(2.1 * j + seed)
		bloom(p + (d * 0.11 + F * 0.05 + U * (0.22 + 0.05 * sin(seed + 5.0 * j))) * s, (U + d * 0.7 + F * 0.6).normalized(),
			0.058 * s, petal[0] if (j + seed) % 3 else petal[1])


## A plant hanging over an edge.
func trail(p: Vector3, long: float, seed: int, petal: Array) -> void:
	var n := maxi(3, int(long * 8.0))
	for i in n:
		var t := (i + 0.5) / n
		var q := p + Vector3(0.05 * sin(t * 6.0 + seed), -long * t, 0.03 + 0.03 * sin(t * 4.0 + seed * 2.0))
		blade(q, Vector3(0.11 if i % 2 else -0.11, -0.08, 0.07) * (1.25 - 0.6 * t), 0.045, LEAVES[(i + seed) % 4])
		if (i + seed) % 2:
			bloom(q + F * 0.06, (F + U * 0.3).normalized(), 0.040, petal[i % 2])


func jar(p: Vector3, r: float, h: float, col := TERRA) -> void:
	if r < 0.12:
		turned(p, [r * 0.70, 0.0, r * 1.05, h, 0.01, h * 0.94], col, 5)
	else:
		turned(p, [r * 0.66, 0.0, r * 0.97, h * 0.82, r * 1.10, h * 0.84, r * 1.06, h, 0.01, h * 0.96], col, 7)


func shrub(p: Vector3, r: float, h: float, seed: int, petal := [], n := 16) -> void:
	turned(p, [0.01, 0.0, r * 0.72, h * 0.30, r * 0.78, h * 0.66, 0.01, h * 1.02], LEAVES[(seed + 2) % 4].darkened(0.28), 6, GREEN)
	for j in n:
		var up := 0.95 * sin(j * 1.31 + seed)
		var d := (radial(2.4 * j + seed) * (1.0 - 0.45 * absf(up)) + U * up * h / r * 0.72)
		blade(p + U * h * 0.5 + d * r * 0.42, d * r * 0.62 + U * r * 0.12, r * 0.25, LEAVES[(j + seed) % 4])
	if not petal.is_empty():
		for j in 7:
			var up := sin(j * 2.3 + seed) * 0.8
			var d := (radial(1.9 * j + seed) + U * up * h / r * 0.6)
			bloom(p + U * h * 0.52 + d * r * 0.92, d.normalized(), r * 0.19, petal[j % 2])


## A small tree in its tub.
func tubbed(p: Vector3, seed: int, fruit: Array) -> void:
	jar(p, 0.24, 0.40, TIMBERS[seed % 5])
	beam(p + U * 0.36, p + U * 1.0, 0.055, OAK)
	shrub(p + U * 0.86, 0.36, 0.72, seed, fruit)


## A trough of flowers, its rim at p, hung on the outer side of a rail.
func trough(p: Vector3, w: float, seed: int, wood: Color, petal: Array) -> void:
	block(p - U * 0.11, Vector3(w, 0.21, 0.23), wood, Basis.IDENTITY, HEWN)
	block(p - U * 0.012, Vector3(w + 0.04, 0.034, 0.27), wood.lightened(0.20), Basis.IDENTITY, HEWN)
	_fine = true
	for s: float in [-1.0, 1.0]:
		block(p + Vector3(s * w * 0.34, 0.03, -0.16), Vector3(0.03, 0.04, 0.24), IRON)
	_fine = false
	var n := int(w / 0.20)
	bank(p, w * 0.96, 0.24, seed, petal)
	for i in n:
		tuft(p + Vector3((i + 0.5) * w / n - w * 0.5, 0.0, 0.04 if i % 2 else -0.04), 1.05 + 0.25 * sin(i * 2.1 + seed), i * 3 + seed, petal, 4, 3)
	for i in maxi(1, int(w / 0.36)):
		trail(p + Vector3((i + 0.5) * 0.36 - w * 0.5, -0.02, 0.12), 0.34 + 0.34 * absf(sin(i * 1.7 + seed)), i + seed, petal)


## The body of a flower bed as it looks from over the way: a green bank with a restless crest, petals along the top.
func bank(p: Vector3, w: float, h: float, seed: int, petal: Array) -> void:
	var n := maxi(2, int(w / 0.24))
	var green: Color = LEAVES[seed % 4].darkened(0.18)
	for i in n:
		var l := R * w * (float(i) / n - 0.5)
		var r := l + R * w / n
		var a := U * h * (0.62 + 0.38 * sin(i * 2.4 + seed))
		var b := U * h * (0.62 + 0.38 * sin((i + 1) * 2.4 + seed))
		if i == n - 1:
			b = U * h * 0.5
		face(p + l + F * 0.11, p + r + F * 0.11, p + r + b + F * 0.02, p + l + a + F * 0.02, green, GREEN, 0.0, 0.4)
		face(p + r - F * 0.11, p + l - F * 0.11, p + l + a - F * 0.02, p + r + b - F * 0.02, green, GREEN, 0.0, 0.4)
		face(p + l + a * 0.72 + F * 0.075, p + r + b * 0.72 + F * 0.075, p + r + b * 1.12 - F * 0.03, p + l + a * 1.12 - F * 0.03, petal[i % 2], GREEN, 0.3, 0.5)


## Cloth pegged along its upper edge a b; the lower edge d c blows about.
func drape(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, sway: float) -> void:
	var m := a.lerp(d, 0.5)
	var q := b.lerp(c, 0.5)
	face(m, q, b, a, col, SILK, sway * 0.35, 0.0)
	face(d, c, q, m, col.darkened(0.05), SILK, sway, sway * 0.35)


func glow(p: Vector3, s: float, col: Color) -> void:
	if s >= 0.9:
		_lamps.append(p)
		_sizes.append(s)
	turned(p, [0.03 * s, -0.17 * s, 0.11 * s, -0.02 * s, 0.07 * s, 0.13 * s], col, 6, LAMP)
	turned(p, [0.145 * s, 0.09 * s, 0.02 * s, 0.24 * s], IRON, 6)
	bead(p - U * 0.18 * s, 0.05 * s, 0.05 * s, GILT, BRASS)


## A paper lantern: six folds, darker towards its two rims.
func paper(p: Vector3, s: float, col: Color) -> void:
	_lamps.append(p)
	_sizes.append(s)
	var rim := [[0.055, -0.20, 0.62], [0.150, -0.09, 0.96], [0.150, 0.09, 1.0], [0.055, 0.20, 0.70]]
	for i in 6:
		var fold := 0.86 if i % 2 else 1.0
		for j in 3:
			var at := _p.size()
			for q in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var d := radial(TAU * q[0] / 6.0)
				var r: Array = rim[q[1]]
				var c := col.darkened(1.0 - float(r[2]) * fold)
				point(p + (d * r[0] + U * r[1]) * s, d, c, LAMP, 0.0)
			_tri.append_array(PackedInt32Array([at, at + 2, at + 1, at, at + 3, at + 2]))
	_fine = true
	for e: float in [-0.21, 0.21]:
		turned(p + U * e * s, [0.062 * s, -0.012, 0.062 * s, 0.012], DARK, 5)
	_fine = false


## A lantern on an iron crook clamped to the hand rail.
func crook(x: float, col: Color) -> void:
	cord(PackedVector3Array([Vector3(x, 0.72, 1.60), Vector3(x, 1.70, 1.60), Vector3(x, 1.88, 1.66), Vector3(x, 1.90, 1.78), Vector3(x, 1.80, 1.86)]),
		0.016, IRON, BASE, 4)
	glow(Vector3(x, 1.58, 1.86), 1.0, col)


## Bedding thrown over the hand rail to air.
func quilt(x: float, w: float, drop: float, a: Color, b: Color, checked: bool) -> void:
	var path := [Vector3(0, 0.50, 1.42), Vector3(0, 0.98, 1.44), Vector3(0, 1.00, 1.58), Vector3(0, 0.99 - drop * 0.5, 1.655), Vector3(0, 0.99 - drop, 1.66)]
	var sway := [0.02, 0.0, 0.0, 0.03, 0.08]
	for i in 6:
		var l := R * (x + w * (i / 6.0 - 0.5))
		var r := l + R * (w / 6.0)
		for k in 4:
			face(path[k + 1] + l, path[k + 1] + r, path[k] + r, path[k] + l, a if (i + (k if checked else 0)) % 2 else b, SILK, sway[k + 1], sway[k])


func shirt(p: Vector3, s: float, col: Color) -> void:
	var w := R * 0.25 * s
	drape(p - w, p + w, p + w * 1.05 - U * 0.66 * s, p - w * 1.05 - U * 0.66 * s, col, 0.16)
	for e: float in [-1.0, 1.0]:
		var a := p + w * e
		var cuff: Vector3 = a + (R * e * 0.17 - U * 0.44) * s
		if e < 0.0:
			drape(a, a + R * 0.02, cuff + R * 0.15 * s, cuff, col.darkened(0.08), 0.13)
		else:
			drape(a - R * 0.02, a, cuff, cuff - R * 0.15 * s, col.darkened(0.08), 0.13)


func trousers(p: Vector3, s: float, col: Color) -> void:
	for e: float in [-1.0, 1.0]:
		drape(p + R * (0.10 * e - 0.10) * s, p + R * (0.10 * e + 0.10) * s, p + (R * (0.14 * e + 0.085) - U * 0.86) * s, p + (R * (0.14 * e - 0.085) - U * 0.86) * s, col, 0.15)


## A witch's ringed stockings.
func stockings(p: Vector3, a: Color, b: Color) -> void:
	for e: float in [-1.0, 1.0]:
		for k in 5:
			var top := p + Vector3(0.085 * e, -0.13 * k, 0.0)
			face(top - R * 0.05 - U * 0.13, top + R * 0.05 - U * 0.13, top + R * 0.05, top - R * 0.05, a if k % 2 else b, SILK, 0.028 * (k + 1), 0.028 * k)
		var toe := p + Vector3(0.085 * e, -0.65, 0.0)
		face(toe - Vector3(0.05, 0.09, 0.0), toe + Vector3(0.13, -0.10, 0.0), toe + Vector3(0.12, -0.03, 0.0), toe - R * 0.05, b, SILK, 0.16, 0.14)


func robe(p: Vector3, s: float, col: Color, trim_: Color) -> void:
	drape(p - R * 0.20 * s, p + R * 0.20 * s, p + (R * 0.40 - U * 1.02) * s, p - (R * 0.40 + U * 1.02) * s, col, 0.20)
	face(p - (R * 0.41 + U * 1.09) * s, p + (R * 0.41 - U * 1.09) * s, p + (R * 0.40 - U * 1.02) * s, p - (R * 0.40 + U * 1.02) * s, trim_, SILK, 0.21, 0.20)
	for e: float in [-1.0, 1.0]:
		var a: Vector3 = p + R * 0.18 * e * s
		drape(a - R * 0.03, a + R * 0.03, a + (R * (0.30 * e + 0.12) - U * 0.46) * s, a + (R * (0.30 * e - 0.12) - U * 0.46) * s, col.darkened(0.12), 0.13)


func parasol(p: Vector3, r: float, h: float, a: Color, b: Color) -> void:
	beam(p, p + U * h, 0.036, CREAM)
	for i in 8:
		var l := p + U * (h - 0.36) + radial(TAU * i / 8.0) * r
		var m := p + U * (h - 0.36) + radial(TAU * (i + 1) / 8.0) * r
		var col := a if i % 2 else b
		face(l, m, p + U * h, p + U * h, col, SILK, 0.03, 0.0)
		face(l - U * 0.14, m - U * 0.14, m, l, col.darkened(0.06), SILK, 0.07, 0.03)
	bead(p + U * (h + 0.05), 0.05, 0.09, GILT, BRASS)


func chair(p: Vector3, yaw: float, col: Color) -> void:
	var b := Basis(U, yaw)
	block(p + U * 0.44, Vector3(0.42, 0.045, 0.40), col, b)
	block(p + b * Vector3(0, 0.74, -0.19), Vector3(0.40, 0.30, 0.035), col, b * Basis(R, -0.14))
	_fine = true
	for x: float in [-0.17, 0.17]:
		for z: float in [-0.17, 0.17]:
			beam(p + b * Vector3(x, 0.0, z), p + b * Vector3(x * 0.9, 0.44, z * 0.9), 0.036, col.darkened(0.2))
	_fine = false


func cat(p: Vector3, yaw: float, fur: Color) -> void:
	var b := Basis(U, yaw)
	turned(p, [0.01, 0.0, 0.10, 0.02, 0.105, 0.12, 0.06, 0.26], fur)
	var h := p + U * 0.33 + b * F * 0.03
	bead(h, 0.080, 0.075, fur)
	for s: float in [-1.0, 1.0]:
		face(h + b * Vector3(s * 0.050 - 0.026, 0.035, 0.0), h + b * Vector3(s * 0.050 + 0.026, 0.035, 0.0), h + b * Vector3(s * 0.062, 0.125, 0.0), h + b * Vector3(s * 0.062, 0.125, 0.0), fur)
		block(h + b * Vector3(s * 0.030, 0.010, 0.066), Vector3(0.018, 0.022, 0.012), Color("b9e07a"), b, LAMP)
	cord(PackedVector3Array([p + b * Vector3(0.05, 0.03, -0.07), p + b * Vector3(0.10, -0.06, -0.12), p + b * Vector3(0.07, -0.22, -0.13), p + b * Vector3(0.12, -0.34, -0.12)]), 0.022, fur, BASE, 4)


## A broom standing on its bristles at a, leaning to b.
func broom(a: Vector3, b: Vector3) -> void:
	var d := (b - a).normalized()
	beam(a + d * 0.36, b, 0.034, OAK)
	turned(a, [0.075, 0.0, 0.115, 0.17, 0.05, 0.42, 0.02, 0.46], STRAW, 7, BASE, axis_basis(d))
	turned(a, [0.064, 0.36, 0.064, 0.42], RED, 7, BASE, axis_basis(d))


func hat(p: Vector3, col: Color, band: Color) -> void:
	turned(p, [0.25, 0.0, 0.24, 0.02, 0.125, 0.045], col, 8)
	turned(p, [0.130, 0.04, 0.115, 0.10], band, 7)
	turned(p, [0.115, 0.10, 0.060, 0.26], col, 7)
	turned(p + U * 0.26, [0.060, 0.0, 0.030, 0.11, 0.004, 0.20], col, 7, BASE, Basis(F, -0.55))


# ---- balconies: 3.8 x 1.5 m, the hand rail 1.46 .. 1.6 m out at 0.95 m, the baked planters in the outer corners. People of
# the city step out and land on the garden ones (house_parts.gd lived_in): theirs keep the inner half of the floor free

func _garden(v: int) -> void:
	var petal: Array = PETALS[v % 5]
	for i in 3:
		trough(Vector3((i - 1) * 1.11, 0.93, 1.76), 1.03, v * 7 + i * 5, TIMBERS[v % 5], petal if i != 1 else PETALS[(v + 3) % 5])
	jar(Vector3(-1.10, 0, 1.12), 0.21, 0.40)
	shrub(Vector3(-1.10, 0.34, 1.12), 0.32, 0.85, v, petal)
	tubbed(Vector3(1.10, 0, 1.14), v + 1, PETALS[2] if v % 2 else PETALS[0])
	crook(0.60 if v % 2 else -0.62, LIGHTS[v % 3])


func _linen(v: int) -> void:
	quilt(-0.82, 1.28, 0.86, LINEN[[1, 6, 4][v % 3]], LINEN[0], v % 2 == 0)
	quilt(0.62, 0.86, 0.60, LINEN[[3, 2, 7][v % 3]], LINEN[5], v % 2 == 1)
	for s: float in [-1.0, 1.0]:
		beam(Vector3(s * 1.40, 0, 0.92), Vector3(s * 1.40, 1.95, 0.92), 0.042, OAK)
	line(Vector3(-1.40, 1.92, 0.92), Vector3(1.40, 1.92, 0.92), 0.05)
	shirt(Vector3(-0.92, 1.88, 0.92), 0.95, LINEN[[5, 1, 3][v % 3]])
	trousers(Vector3(-0.32, 1.87, 0.92), 0.92, LINEN[[7, 6, 8][v % 3]])
	stockings(Vector3(0.12, 1.87, 0.92), LINEN[5], LINEN[[8, 7, 6][v % 3]])
	var a := Vector3(0.46, 1.87, 0.92)
	drape(a, a + R * 0.62, a + R * 0.62 - U * 0.74, a - U * 0.74, LINEN[[2, 4, 1][v % 3]], 0.15)
	turned(Vector3(1.05, 0, 0.50), [0.17, 0.0, 0.25, 0.30, 0.26, 0.33, 0.22, 0.31, 0.02, 0.24], ROPE, 9)
	trough(Vector3(1.38, 0.93, 1.76), 0.60, v, TIMBERS[(v + 1) % 5], PETALS[(v + 1) % 5])


func _parlour(v: int) -> void:
	var a: Color = [RED, TEAL, Color("e0a23a")][v % 3]
	var c := Vector3(0.44, 0, 0.98)
	parasol(c, 0.86, 2.24, a, CREAM)
	turned(c, [0.03, 0.68, 0.38, 0.70, 0.38, 0.735, 0.01, 0.74], CREAM, 9)
	_fine = true
	turned(c, [0.20, 0.0, 0.03, 0.05, 0.03, 0.68], CREAM, 6)
	turned(c + Vector3(0.12, 0.74, 0.10), [0.02, 0.0, 0.075, 0.03, 0.07, 0.11, 0.02, 0.15], LINEN[1], 7)      # the teapot
	bead(c + Vector3(-0.16, 0.77, 0.05), 0.035, 0.035, CREAM)
	_fine = false
	glow(c + Vector3(-0.04, 0.88, -0.14), 0.62, LIGHTS[v % 3])
	chair(Vector3(-0.28, 0, 0.92), 1.3, a.darkened(0.15))
	chair(Vector3(1.14, 0, 0.94), -1.5, a.darkened(0.15))
	trough(Vector3(-0.95, 0.93, 1.76), 1.35, v * 3 + 1, TIMBERS[(v + 2) % 5], PETALS[(v + 3) % 5])
	trough(Vector3(1.10, 0.93, 1.76), 1.05, v * 3 + 4, TIMBERS[(v + 2) % 5], PETALS[(v + 4) % 5])


func _herbs(v: int) -> void:
	for k in 3:                                    # a stair of pots
		block(Vector3(-0.98, 0.22 + 0.26 * k, 0.72 - 0.20 * k), Vector3(1.02, 0.035, 0.20), OAK)
		for i in 3:
			var p := Vector3(-1.32 + 0.33 * i, 0.238 + 0.26 * k, 0.72 - 0.20 * k)
			jar(p, 0.10, 0.15, TERRA.darkened(0.07 * i))
			tuft(p + U * 0.13, 0.86 + 0.2 * sin(i * 3.0 + k), i + k * 4 + v, PETALS[(i + k + v) % 5], 5, 1 if (i + k) % 2 else 0, true)
	for s: float in [-0.47, 0.47]:
		beam(Vector3(-0.98 + s, 0, 0.80), Vector3(-0.98 + s, 0.78, 0.24), 0.045, OAK)
	line(Vector3(0.62, 1.97, 0.10), Vector3(1.44, 1.97, 0.10), 0.02, OAK, 2)
	for i in 5:                                    # bundles hung up to dry
		var p := Vector3(0.68 + 0.17 * i, 1.95, 0.13)
		for j in 4:
			blade(p, radial(1.6 * j + i) * 0.055 - U * (0.30 + 0.04 * (i % 3)), 0.055, [Color("8b7ac0"), Color("9aa75a"), Color("c78b4a")][(i + v) % 3])
	trough(Vector3(0.10, 0.93, 1.76), 1.55, v + 2, TIMBERS[(v + 4) % 5], PETALS[4 if v % 2 else 1])
	turned(Vector3(1.10, 0, 0.62), [0.20, 0.0, 0.26, 0.20, 0.27, 0.46, 0.22, 0.66, 0.01, 0.64], OAK, 9)            # the rain butt
	turned(Vector3(1.10, 0, 0.62), [0.275, 0.15, 0.275, 0.19], IRON, 9)
	crook(1.15, LIGHTS[1])


func _witch(v: int) -> void:
	broom(Vector3(-1.18, 0, 1.02), Vector3(-1.05, 1.62, 1.40))
	hat(Vector3(-0.42, 0.96, 1.50), [Color("3a2f58"), Color("23304f"), Color("6a2a44")][v % 3], [GILT, RED, WASHES[2]][v % 3])
	cat(Vector3(0.30, 0.96, 1.50), 0.5 - v, [Color("2a2530"), Color("d98f45"), Color("e9e2d5")][v % 3])
	var c := Vector3(0.92, 0, 0.72)
	turned(c, [0.05, 0.14, 0.24, 0.20, 0.31, 0.38, 0.27, 0.54, 0.31, 0.58, 0.25, 0.50], Color("3b3744"), 8)
	turned(c, [0.26, 0.505, 0.005, 0.515], [Color("7de06a"), Color("b478ff"), Color("66d8e8")][v % 3], 8, LAMP)
	for i in 3:
		beam(c + radial(TAU * i / 3.0) * 0.20 + U * 0.22, c + radial(TAU * i / 3.0) * 0.27, 0.04, IRON)
	var t := Vector3(-0.72, 0, 0.62)               # a telescope on its three legs
	for i in 3:
		beam(t + U * 1.02, t + radial(TAU * i / 3.0 + 0.4) * 0.30, 0.03, OAK)
	var aim := Vector3(0.10, 0.62, 0.78).normalized()
	turned(t + U * 1.06 - aim * 0.30, [0.035, 0.0, 0.040, 0.34, 0.052, 0.35, 0.056, 0.72, 0.07, 0.74, 0.07, 0.80, 0.01, 0.78], GILT, 7, BRASS, axis_basis(aim))
	trough(Vector3(1.15, 0.93, 1.76), 0.95, v + 3, TIMBERS[2], PETALS[1])
	for s: float in [-1.36, 1.0]:
		crook(s, LIGHTS[3 + (v + int(s)) % 2])


func _awning(v: int) -> void:
	var a: Color = [RED, TEAL, Color("d9952f"), Color("5a7f4c")][v % 4]
	for i in 10:
		var x := R * (i * 0.32 - 1.6)
		var col := a if i % 2 else CREAM
		var prev := x + Vector3(0, 2.80, 0.05)
		for k in 3:
			var t := (k + 1) / 3.0
			var q := x + Vector3(0, 2.80 - 0.62 * t + 0.14 * t * t, 0.05 + 1.24 * t)
			face(q, q + R * 0.32, prev + R * 0.32, prev, col)
			prev = q
		face(prev - U * 0.13, prev + R * 0.32 - U * 0.13, prev + R * 0.32, prev, col, SILK, 0.05, 0.0)
		face(prev + R * 0.07 - U * 0.20, prev + R * 0.25 - U * 0.20, prev + R * 0.32 - U * 0.13, prev - U * 0.13, col, SILK, 0.07, 0.05)
	for s: float in [-1.50, 1.50]:
		beam(Vector3(s, 2.10, 0.03), Vector3(s, 2.33, 1.26), 0.030, IRON)


# ---- between and on the fronts

## A washing line from house to house along X; long = its length, the pieces keep their size.
func _wash(v: int, long: float) -> void:
	var sag := 0.045 * long
	line(R * -0.5 * long, R * 0.5 * long, sag, ROPE, 10)
	for s: float in [-1.0, 1.0]:
		block(R * s * (0.5 * long - 0.06), Vector3(0.10, 0.16, 0.10), IRON)
	var x := -0.5 * long + 0.52
	var k := v * 2
	while x < 0.5 * long - 0.62:
		var c: Color = LINEN[(k * 5 + v) % 9]
		var p := Vector3(x, -4.0 * sag * (0.25 - x * x / (long * long)) - 0.01, 0.0)
		match (k * 3 + v) % 7:
			0:
				shirt(p + R * 0.16, 1.0, c)
				x += 0.78
			1:
				var wide := 1.12
				for i in 4:                        # a sheet with woven ends
					var a := p + R * (i * wide * 0.25 - 0.12) - U * 0.02 * (1 - absi(i - 2))
					drape(a, a + R * wide * 0.25, a + R * wide * 0.25 - U * 1.10, a - U * 1.10, LINEN[0] if i % 3 else c, 0.18)
				x += wide + 0.10
			2:
				trousers(p + R * 0.08, 1.0, c)
				x += 0.56
			3:
				stockings(p, LINEN[5], c)
				x += 0.42
			4:
				robe(p + R * 0.24, 1.0, [Color("3d3260"), Color("284a5c"), Color("6d2c46")][(k + v) % 3], GILT)
				x += 1.00
			5:
				drape(p - R * 0.10, p + R * 0.46, p + R * 0.46 - U * 0.66, p - R * 0.10 - U * 0.66, c, 0.13)
				x += 0.66
			6:
				shirt(p + R * 0.06, 0.62, c)
				stockings(p + R * 0.44, c, LINEN[5])
				x += 0.82
		k += 1


## Bunting with paper lanterns.
func _flags(v: int, long: float) -> void:
	var sag := 0.07 * long
	line(R * -0.5 * long, R * 0.5 * long, sag, DARK, 10)
	var n := int(long / 0.36)
	for i in range(1, n):
		var x := (float(i) / n - 0.5) * long
		var p := Vector3(x, -4.0 * sag * (0.25 - x * x / (long * long)), 0.0)
		if i % 4 == 2:
			beam(p, p - U * 0.12, 0.012, IRON)
			paper(p - U * 0.33, 1.0, LIGHTS[(i / 4 + v) % 5])
			continue
		var col: Color = [RED, GILT, TEAL, CREAM, Color("7a5aa8")][(i + v) % 5]
		var tip := p + Vector3(0.0, -0.30, 0.03)
		face(tip - R * 0.003, tip + R * 0.003, p + R * 0.14, p - R * 0.14, col, SILK, 0.12, 0.0)


## A house sign on its bracket: cell of render/tex/signs.png.
func _sign(cell: int) -> void:
	block(Vector3(0, -0.12, 0.02), Vector3(0.11, 0.62, 0.04), IRON)
	beam(Vector3.ZERO, F * 1.04, 0.045, IRON)
	_fine = true
	cord(PackedVector3Array([Vector3(0, -0.40, 0.03), Vector3(0, -0.29, 0.20), Vector3(0, -0.14, 0.27), Vector3(0, -0.02, 0.36)]), 0.018, IRON, BASE, 4)
	var c := Vector3(0, -0.45, 0.64)
	for s: float in [-0.2, 0.2]:
		beam(Vector3(0, -0.02, c.z + s), c + Vector3(0, 0.29, s), 0.013, IRON)
	_fine = false
	bead(F * 1.07, 0.045, 0.06, GILT, BRASS)
	for i in 14:
		var a := Vector3(0, cos(TAU * i / 14.0), sin(TAU * i / 14.0)) * 0.355
		var b := Vector3(0, cos(TAU * (i + 1) / 14.0), sin(TAU * (i + 1) / 14.0)) * 0.355
		face(c + a - R * 0.03, c + b - R * 0.03, c + b + R * 0.03, c + a + R * 0.03, OAK)
	for s: float in [-1.0, 1.0]:
		var at := _p.size()
		point(c + R * s * 0.031, R * s, Color(0.5, 0.5, cell / 64.0), PRINT, 0.0)
		for i in 14:
			var y := cos(TAU * i / 14.0)
			var z := sin(TAU * i / 14.0)
			point(c + Vector3(s * 0.031, y * 0.355, z * 0.355), R * s, Color(0.5 - 0.5 * s * z, 0.5 - 0.5 * y, cell / 64.0), PRINT, 0.0)
		for i in 14:
			_tri.append_array(PackedInt32Array([at, at + 1 + i, at + 1 + (i + 1) % 14]))


## Paint and gilding over a blank shop board of the bake, 0.52 x 0.33 x 0.08 m: the origin in its middle, +Z to one side.
func _board(cell: int) -> void:
	block(Vector3.ZERO, Vector3(0.535, 0.345, 0.10), TIMBERS[cell * 3 % 5].darkened(0.12), Basis.IDENTITY, HEWN)
	for e: float in [-1.0, 1.0]:
		block(U * 0.165 * e, Vector3(0.57, 0.030, 0.125), GILT, Basis.IDENTITY, BRASS)
		block(R * 0.265 * e, Vector3(0.030, 0.33, 0.125), GILT, Basis.IDENTITY, BRASS)
		var at := _p.size()
		var side := Basis(U, 0.0 if e > 0.0 else PI)
		point(side * Vector3(0, 0, 0.054), F * e, Color(0.5, 0.5, cell / 64.0), PRINT, 0.0)
		for i in 12:
			var d := Vector3(sin(TAU * i / 12.0), cos(TAU * i / 12.0), 0.0)
			point(side * (d * 0.128 + F * 0.054), F * e, Color(0.5 + 0.47 * d.x, 0.5 - 0.47 * d.y, cell / 64.0), PRINT, 0.0)
			_tri.append_array(PackedInt32Array([at, at + 1 + (i + 1) % 12, at + 1 + i]) if e < 0.0 else PackedInt32Array([at, at + 1 + i, at + 1 + (i + 1) % 12]))
		for x: float in [-0.185, 0.185]:                      # a painted star on both sides of the picture
			var star := []
			for k in 8:
				var d := 0.052 if k % 2 == 0 else 0.018
				star.append_array([d * sin(TAU * k / 8.0), d * cos(TAU * k / 8.0)])
			_fine = true
			plate(star, Transform3D(side, side * Vector3(x, 0, 0.054)), GILT, BRASS)
			_fine = false


## Flowers under a window, a metre long, hung from the sill at y 0.
func _window_box(v: int) -> void:
	block(Vector3(0, -0.24, 0.125), Vector3(1.0, 0.21, 0.23), TIMBERS[v % 5], Basis.IDENTITY, HEWN)
	block(Vector3(0, -0.128, 0.13), Vector3(1.04, 0.032, 0.27), TIMBERS[v % 5].lightened(0.2), Basis.IDENTITY, HEWN)
	bank(Vector3(0, -0.13, 0.13), 0.96, 0.20, v, PETALS[v % 5])
	for i in 4:
		tuft(Vector3((i - 1.5) * 0.25, -0.12, 0.12 + 0.03 * (i % 2)), 1.0 + 0.2 * sin(i * 2.3 + v), i * 3 + v, PETALS[v % 5], 3, 3)
	for i in 2:
		trail(Vector3(-0.30 + 0.55 * i, -0.14, 0.24), 0.30 + 0.16 * absf(sin(i * 2.0 + v)), i + v, PETALS[v % 5])


func _pipe(v: int, high: float) -> void:
	var metal: Color = [Color("4f6b5f"), Color("3d4149"), Color("7a4b33")][v % 3]
	turned(Vector3.ZERO, [0.048, 0.0, 0.048, high - 0.28], metal, 6, HEWN)
	turned(U * (high - 0.34), [0.050, 0.0, 0.070, 0.10, 0.155, 0.13, 0.165, 0.31, 0.13, 0.32, 0.04, 0.25], metal.lightened(0.12), 6, HEWN)
	beam(U * 0.02, Vector3(0, -0.17, -0.12), 0.088, metal, HEWN)
	var y := 0.75
	_fine = true
	while y < high - 0.7:
		turned(U * y, [0.050, 0.0, 0.066, 0.015, 0.066, 0.075, 0.050, 0.09], metal.lightened(0.20), 6, HEWN)
		block(Vector3(0, y + 0.045, -0.09), Vector3(0.05, 0.05, 0.16), metal.darkened(0.35), Basis.IDENTITY, HEWN)
		y += 1.575
	_fine = false


# ---- on the roofs: the origin lies on the tiles

## A chimney beside the ridge; lift = how far the ridge is over its foot.
func _stack(v: int, lift: float) -> void:
	var top := 1.22 + lift
	block(U * (top - 0.9) * 0.5, Vector3(0.92, top + 0.9, 0.60), BRICK[v % 3], Basis.IDENTITY, BRICKS)
	block(U * (top + 0.045), Vector3(1.02, 0.09, 0.70), STONE, Basis.IDENTITY, HEWN)
	block(U * (top + 0.125), Vector3(1.10, 0.07, 0.78), STONE, Basis.IDENTITY, HEWN)
	var p := U * (top + 0.16)
	match v % 3:
		0:
			for i in 3:
				turned(p + R * (i - 1) * 0.29, [0.105, 0.0, 0.080, 0.34 + 0.06 * (i % 2), 0.110, 0.38 + 0.06 * (i % 2), 0.05, 0.41 + 0.06 * (i % 2)], TERRA, 5)
		1:
			for s: float in [-0.32, 0.32]:
				block(p + Vector3(s, 0.15, 0), Vector3(0.13, 0.30, 0.48), BRICK[1], Basis.IDENTITY, BRICKS)
			for s: float in [-1.0, 1.0]:
				block(p + Vector3(0, 0.40, s * 0.18), Vector3(1.0, 0.055, 0.46), STONE, Basis(R, s * 0.62), HEWN)
		2:
			turned(p, [0.17, 0.0, 0.13, 0.40, 0.16, 0.43, 0.05, 0.44], TERRA, 7)
			for i in 3:
				beam(p + radial(TAU * i / 3.0) * 0.13 + U * 0.40, p + radial(TAU * i / 3.0) * 0.13 + U * 0.60, 0.024, IRON)
			turned(p + U * 0.56, [0.27, 0.0, 0.10, 0.24, 0.005, 0.56], IRON, 8, BASE, Basis(F, 0.10))


## A dormer on a roof that falls `slope` metres per metre towards +Z.
func _dormer(v: int, slope: float) -> void:
	var w: float = [1.30, 1.42, 0.98][v % 3]
	var rise: float = [0.58, 0.0, 1.20][v % 3]
	var foot := -slope * 0.25
	var eave := foot + float([1.24, 1.16, 1.34][v % 3])
	var lime: Color = WASHES[(v / 3) % 4]
	var wood: Color = TIMBERS[(v / 3 + v) % 5]
	var l := Vector3(-0.5 * w, 0, 0.25)
	var r := Vector3(0.5 * w, 0, 0.25)
	face(l + U * (foot - 0.1), r + U * (foot - 0.1), r + U * eave, l + U * eave, lime, HEWN)
	var top := eave + rise
	var tie := Vector3(0.0, eave, -eave / slope)                         # the cheeks die into the tiles
	if v % 3 == 1:                                                        # a cat slide: one flat fall of tiles
		var fall := 0.42 * slope
		var z := -(eave + fall * 0.25) / (slope - fall)
		tie = Vector3(0.0, eave + fall * (0.25 - z), z)
		var x := R * (0.5 * w + 0.12)
		var a := Vector3(0, eave - fall * 0.17 + 0.02, 0.42)
		face(a - x, a + x, tie + x + U * 0.04, tie - x + U * 0.04, TERRA, TILES, a.y, a.y)
		block(a - U * 0.05 - F * 0.01, Vector3(2.0 * x.x, 0.09, 0.05), wood, Basis.IDENTITY, HEWN)
	else:
		var out := 0.5 * w + 0.13
		var low := eave - 0.13 * rise / (0.5 * w)
		var peak := Vector3(0, top, 0.40)
		var end := Vector3(0, top, -top / slope)
		for s: float in [-1.0, 1.0]:
			var a := Vector3(s * out, low, 0.40)
			var b := Vector3(s * out, low, -low / slope)
			if s > 0.0:
				face(a, b, end, peak, TERRA, TILES, low, low)
			else:
				face(b, a, peak, end, TERRA, TILES, low, low)
			beam(a - U * 0.05, peak - U * 0.05, 0.075, wood, HEWN)
		beam(peak, end, 0.10, TERRA, TILES)
		face(l + U * eave, r + U * eave, Vector3(0, top - 0.04, 0.25), Vector3(0, top - 0.04, 0.25), lime, HEWN)
		bead(peak + U * 0.10, 0.06, 0.16, GILT, BRASS)
	face(l + U * foot, tie - R * 0.5 * w, tie - R * 0.5 * w, l + U * eave, lime.darkened(0.12), HEWN)
	face(r + U * foot, r + U * eave, r + U * eave, tie + R * 0.5 * w, lime.darkened(0.12), HEWN)
	var h := 0.62 if v % 3 != 2 else 0.80
	var g := w * 0.29
	var c := Vector3(0, foot + 0.30 + h * 0.5, 0.27)
	face(c + Vector3(-g, -0.5 * h, 0), c + Vector3(g, -0.5 * h, 0), c + Vector3(g, 0.5 * h, 0), c + Vector3(-g, 0.5 * h, 0), Color("6f93ad"), PANE)
	for s: float in [-1.0, 1.0]:
		block(c + Vector3(s * (g + 0.035), 0, 0.02), Vector3(0.08, h + 0.10, 0.08), wood, Basis.IDENTITY, HEWN)
		block(c + Vector3(0, s * (0.5 * h + 0.035), 0.02 + 0.02 * -s), Vector3(2.0 * g + 0.24, 0.075, 0.10 - 0.05 * s), wood, Basis.IDENTITY, HEWN)
	var bar := c + F * 0.02
	face(bar - R * 0.018 - U * h * 0.5, bar + R * 0.018 - U * h * 0.5, bar + R * 0.018 + U * h * 0.5, bar - R * 0.018 + U * h * 0.5, CREAM)
	face(bar - R * g - U * 0.015, bar + R * g - U * 0.015, bar + R * g + U * 0.015, bar - R * g + U * 0.015, CREAM)
	if v % 3 == 0:
		for i in 3:
			tuft(c + Vector3((i - 1) * 0.24, -0.5 * h, 0.10), 0.80, i + v, PETALS[v % 5], 4, 3)


func _finial(v: int) -> void:
	turned(-U * 0.10, [0.15, 0.0, 0.11, 0.16, 0.05, 0.24, 0.06, 0.38, 0.13, 0.50, 0.05, 0.62], TERRA if v % 2 else LEAD, 7, HEWN)
	turned(U * 0.50, [0.03, 0.0, 0.018, 0.42], GILT, 5, BRASS)
	match v % 3:
		0:
			bead(U * 0.98, 0.075, 0.13, GILT, BRASS)
		1:
			var moon := []
			for i in 11:
				var a := lerpf(-2.2, 2.2, i / 10.0)
				moon.append_array([0.21 * cos(a) - 0.05, 0.21 * sin(a)])
			for i in 11:
				var a := lerpf(1.75, -1.75, i / 10.0)
				moon.append_array([0.15 * cos(a) - 0.075, 0.15 * sin(a)])
			plate(moon, Transform3D(Basis.IDENTITY, U * 1.12), GILT, BRASS)
		2:
			var star := []
			for i in 10:
				var q := (0.21 if i % 2 == 0 else 0.09)
				star.append_array([q * sin(TAU * i / 10.0), q * cos(TAU * i / 10.0)])
			plate(star, Transform3D(Basis.IDENTITY, U * 1.10), GILT, BRASS)


func _vane(v: int) -> void:
	turned(-U * 0.10, [0.13, 0.0, 0.10, 0.18, 0.03, 0.26], LEAD, 6, HEWN)
	turned(Vector3.ZERO, [0.024, 0.0, 0.018, 1.36], IRON, 5)
	bead(U * 0.62, 0.075, 0.10, GILT, BRASS)
	for d in [R, F]:
		beam(U * 0.86 - d * 0.34, U * 0.86 + d * 0.34, 0.020, IRON)
	beam(U * 1.24 - R * 0.62, U * 1.24 + R * 0.62, 0.022, IRON)
	var tip := U * 1.24 + R * 0.80
	face(tip - Vector3(0.18, 0.08, 0), tip, tip - Vector3(0.18, -0.08, 0), tip - Vector3(0.18, -0.08, 0), GILT, BRASS)
	for outline in PLATES[v % 4]:
		plate(outline, Transform3D(Basis.from_scale(Vector3(1.12, 1.12, 1.0)), U * 1.25), Color("2f2c3a") if v % 3 else GILT, BASE if v % 3 else BRASS)


func _mast(v: int) -> void:
	turned(-U * 0.1, [0.14, 0.0, 0.10, 0.22, 0.045, 0.30, 0.030, 3.1], OAK, 6)
	bead(U * 3.08, 0.085, 0.12, GILT, BRASS)
	var cloth: Color = [RED, Color("2d4f8f"), Color("6b3f86"), Color("2f7a66")][v % 4]
	var prev := 0.0
	for k in 6:                                        # a long pennant with a gilded hem
		var t := (k + 1) / 6.0
		var a := U * (2.86 - 0.05 * prev) + R * (0.04 + 1.7 * prev)
		var b := U * (2.86 - 0.05 * t) + R * (0.04 + 1.7 * t)
		var ha := 0.56 * (1.0 - 0.72 * prev)
		var hb := 0.56 * (1.0 - 0.72 * t)
		var i := _p.size()
		for q in [[a, prev], [a - U * ha, prev], [b, t], [b - U * hb, t]]:
			point(q[0], F, cloth if k < 5 else GILT, SILK, 0.34 * float(q[1]))
		_tri.append_array(PackedInt32Array([i, i + 1, i + 3, i, i + 3, i + 2]))
		prev = t


## A pergola with a table under it on a flat roof, 3.2 x 2.6 m.
func _arbour(v: int) -> void:
	for i in 6:
		block(Vector3(0, 0.05, (i - 2.5) * 0.42), Vector3(3.1, 0.05, 0.39), OAK.lightened(0.05 * (i % 2)), Basis.IDENTITY, HEWN)
	for x: float in [-1.36, 1.36]:
		for z: float in [-1.05, 1.05]:
			beam(Vector3(x, 0, z), Vector3(x, 2.16, z), 0.10, CREAM, HEWN)
			beam(Vector3(x, 1.75, z), Vector3(x - signf(x) * 0.40, 2.14, z), 0.06, CREAM, HEWN)
	for z: float in [-1.05, 1.05]:
		block(Vector3(0, 2.20, z), Vector3(3.2, 0.10, 0.09), CREAM, Basis.IDENTITY, HEWN)
	for i in 7:
		block(Vector3((i - 3) * 0.48, 2.29, 0), Vector3(0.06, 0.08, 2.5), CREAM, Basis.IDENTITY, HEWN)
	var petal: Array = PETALS[[1, 3, 0][v % 3]]
	for i in 26:                                       # wisteria or roses over the beams
		var p := Vector3(1.5 * sin(i * 2.4), 2.33, 1.15 * sin(i * 1.37 + v))
		blade(p, radial(i * 1.9) * 0.30 + U * 0.08, 0.10, LEAVES[i % 4])
		blade(p, radial(i * 1.9 + 2.2) * 0.26 - U * 0.05, 0.09, LEAVES[(i + 1) % 4])
		if i % 2 == 0:
			for k in 3:
				bloom(p - U * (0.10 + 0.13 * k), (radial(i + k * 2.0) - U * 0.4).normalized(), 0.085 - 0.018 * k, petal[(i / 2 + k) % 2])
	for s: float in [-1.36, 1.36]:
		trail(Vector3(s, 2.1, 1.10), 1.5, v + int(s), petal)
	turned(Vector3(0.35, 0.07, 0.1), [0.22, 0.0, 0.04, 0.05, 0.04, 0.66, 0.46, 0.68, 0.46, 0.72, 0.01, 0.72], OAK, 9)
	for s: float in [-0.42, 1.12]:
		turned(Vector3(s, 0.07, 0.12), [0.15, 0.0, 0.13, 0.42, 0.18, 0.44, 0.01, 0.47], TIMBERS[v % 5], 7)
	glow(Vector3(0.35, 1.86, 0.1), 1.25, LIGHTS[v % 3])
	beam(Vector3(0.35, 2.10, 0.1), Vector3(0.35, 2.24, 0.1), 0.016, IRON)
	tubbed(Vector3(-1.05, 0.07, -0.62), v, PETALS[2])
	jar(Vector3(-1.05, 0.07, 0.55), 0.22, 0.36)
	shrub(Vector3(-1.05, 0.38, 0.55), 0.32, 0.62, v, petal)


## A glasshouse, 1.6 m square.
func _loft(v: int) -> void:
	var wood: Color = [CREAM, TIMBERS[0]][v % 2]
	block(U * 0.22, Vector3(1.60, 0.44, 1.60), BRICK[v % 3], Basis.IDENTITY, BRICKS)
	shrub(Vector3(0.1, 0.50, 0.0), 0.52, 1.15, v, PETALS[v % 5], 22)
	for i in 4:
		var b := Basis(U, i * PI * 0.5)
		for x: float in [-0.76, -0.25, 0.25, 0.76]:
			beam(b * Vector3(x, 0.44, 0.76), b * Vector3(x, 1.70, 0.76), 0.055, wood, HEWN)
		for y: float in [0.48, 1.12, 1.70]:
			beam(b * Vector3(-0.78, y, 0.76), b * Vector3(0.78, y, 0.76), 0.055, wood, HEWN)
	for s: float in [-1.0, 1.0]:
		for x: float in [-0.78, 0.0, 0.78]:
			beam(Vector3(x, 1.72, s * 0.80), Vector3(x, 2.40, 0), 0.05, wood, HEWN)
	beam(Vector3(-0.84, 2.42, 0), Vector3(0.84, 2.42, 0), 0.07, wood, HEWN)
	bead(Vector3(-0.84, 2.52, 0), 0.05, 0.12, GILT, BRASS)
	glow(Vector3(0.0, 1.62, 0.55), 0.9, LIGHTS[0])


## A star gazer's stand.
func _scope() -> void:
	prism(Vector3.ZERO, [0.80, 0.0, 0.80, 0.16, 0.01, 0.17], OAK)
	for i in 3:
		beam(Vector3(0, 1.24, 0), radial(TAU * i / 3.0) * 0.52 + U * 0.16, 0.05, OAK)
	var aim := Vector3(0.12, 0.74, 0.66).normalized()
	turned(U * 1.30 - aim * 0.62, [0.05, 0.0, 0.07, 0.03, 0.065, 0.62, 0.085, 0.64, 0.095, 1.28, 0.125, 1.32, 0.125, 1.42, 0.01, 1.38], GILT, 8, BRASS, axis_basis(aim))
	for f in [Basis(R, 0.4), Basis(F, 0.9), Basis(F, -0.7)]:
		hoop(Vector3(-0.44, 0.88, 0.20), 0.26, 0.014, GILT, f, 14)
	bead(Vector3(-0.44, 0.88, 0.20), 0.09, 0.09, Color("6fb4e8"), LAMP)
	turned(Vector3(-0.44, 0.16, 0.20), [0.15, 0.0, 0.03, 0.05, 0.03, 0.46], IRON, 6)


## A corner turret of the top floor on its corbel: +Z along the diagonal, the origin at the floor in the corner.
func _turret(v: int) -> void:
	var c := Vector3(0, 0, 0.18)
	var lime: Color = WASHES[v % 4]
	prism(c, [0.10, -1.55, 0.42, -1.12, 0.50, -1.04, 0.76, -0.46, 0.86, -0.38, 0.98, 0.0, 1.05, 0.02, 1.05, 0.16, 0.98, 0.18], STONE)
	prism(c, [0.98, 0.18, 0.98, 2.86], lime)
	prism(c, [0.98, 2.62, 1.06, 2.68, 1.10, 2.86], STONE)
	prism(c, [1.34, 2.80, 0.62, 4.05, 0.03, 5.75], TERRA, TILES, 2.80)
	prism(c, [0.98, 2.86, 1.34, 2.80], OAK.darkened(0.3))
	for i in 5:
		var b := Basis(U, (i - 2) * PI * 0.25)
		var q := c + b * F * (0.98 * cos(PI / 8.0) + 0.015) + U * 1.42
		if i % 2 == 0:
			var x := b * R * 0.24
			face(q - x - U * 0.55, q + x - U * 0.55, q + x + U * 0.45, q - x + U * 0.45, Color("6f93ad"), PANE)
			for s: float in [-1.0, 1.0]:
				block(q + x * s * 1.12, Vector3(0.07, 1.14, 0.08), STONE, b, HEWN)
			block(q + U * 0.51, Vector3(0.68, 0.12, 0.12), STONE, b, HEWN)
			block(q - U * 0.60, Vector3(0.72, 0.09, 0.17), STONE, b, HEWN)
			block(q + b * F * 0.01, Vector3(0.03, 1.0, 0.03), CREAM, b)
			block(q + b * F * 0.01 + U * 0.08, Vector3(0.48, 0.03, 0.03), CREAM, b)
		else:                                          # a star in a blind field
			var star := []
			for k in 16:
				var d := 0.19 if k % 2 == 0 else 0.09
				star.append_array([d * sin(TAU * k / 16.0), d * cos(TAU * k / 16.0)])
			plate(star, Transform3D(b, q), GILT, BRASS)
	turned(c + U * 5.70, [0.05, 0.0, 0.10, 0.10, 0.03, 0.22, 0.016, 0.75], GILT, 6, BRASS)
	bead(c + U * 6.48, 0.06, 0.09, GILT, BRASS)


## A stair tower against the back of a tall house, m metres from the paving to the house's eave: a stone foot, a limewashed
## shaft whose slits and string course climb with the steps inside, a lantern room, a steep roof.
func _stair(v: int, m: float) -> void:
	var c := F * 0.20
	var lime: Color = WASHES[v % 4]
	var stone := STONE.darkened(0.04 * (v % 3))
	var top := m + 0.30
	prism(c, [1.26, -0.10, 1.26, 0.70, 1.20, 0.80, 1.20, 1.42], stone, ASHLAR)
	prism(c, [1.20, 1.42, 1.05, 1.62], stone.lightened(0.08))
	prism(c, [1.05, 1.62, 1.05, top], lime, LIMED, AROUND)
	var rise := 0.52                                     # an eighth of a turn
	var turn := 0
	while 2.2 + rise * 8.0 * turn < top - 1.0:
		var foot := 2.2 + rise * 8.0 * turn
		for i in 7:                                      # what one sees of the band; behind it runs through the house
			var h := foot + rise * i
			if h + rise < top:
				var a := c + radial((i - 3.5) * PI * 0.25) * 1.05 + U * h
				var b := c + radial((i - 2.5) * PI * 0.25) * 1.05 + U * (h + rise)
				var out := radial((i - 3.5) * PI * 0.25) * 0.07
				var out2 := radial((i - 2.5) * PI * 0.25) * 0.07
				face(a + out, b + out2, b + out2 + U * 0.13, a + out + U * 0.13, stone, HEWN)
				face(a + out + U * 0.13, b + out2 + U * 0.13, b + U * 0.16, a + U * 0.16, stone.lightened(0.10), HEWN)
				face(a, b, b + out2, a + out, stone.darkened(0.22), HEWN)
		for i: int in [2, 4]:
			var h := foot + rise * (i + 0.5) + 0.42
			if h + 1.4 < top:
				_slit(c + U * h, Basis(U, (i - 3) * PI * 0.25), 1.05, 0.17, 0.92, stone)
		turn += 1
	prism(c, [1.05, top - 0.12, 1.13, top, 1.30, top + 0.34, 1.30, top + 0.46], stone)
	prism(c, [1.18, top + 0.46, 1.18, top + 2.34], lime, LIMED, AROUND)
	for i in 8:
		var b := Basis(U, i * PI * 0.25)
		if v < 4:                                        # framed in oak
			var a := c + b * radial(PI * 0.125) * 1.17
			beam(a + U * (top + 0.46), a + U * (top + 2.34), 0.15, OAK, HEWN)
			for y: float in [0.54, 2.24]:
				stave(c + b * F * 1.11 + U * (top + y), Vector3(0.15, 0.88, 0.10), OAK, b * Basis(F, PI * 0.5))
		if i % 2 == 0 and i != 4 or v >= 4:
			_slit(c + U * (top + 0.92), b, 1.18, 0.25, 0.80, OAK if v < 4 else stone)
	var eave := top + 2.30
	prism(c, [1.16, eave + 0.04, 1.62, eave - 0.06], OAK.darkened(0.3))
	prism(c, [1.62, eave - 0.06, 1.10, eave + 0.95, 0.62, eave + 2.50, 0.05, eave + 4.55] if v % 2 == 0 else
		[1.62, eave - 0.06, 1.24, eave + 0.62, 1.12, eave + 1.30, 0.46, eave + 2.30, 0.20, eave + 3.30, 0.04, eave + 4.40], TERRA, TILES, eave)
	turned(c + U * (eave + 4.32), [0.05, 0.0, 0.10, 0.10, 0.03, 0.22, 0.016, 0.72], GILT, 6, BRASS)
	bead(c + U * (eave + 5.08), 0.06, 0.09, GILT, BRASS)


## A narrow window in one side of an eight-sided wall, r out from the axis: half wide, tall to where its round head springs.
func _slit(p: Vector3, b: Basis, r: float, half: float, tall: float, frame: Color) -> void:
	var q := p + b * F * (r * cos(PI / 8.0) + 0.012)
	var hole := [-half, 0.0, half, 0.0, half, tall]
	for i in range(1, 6):
		hole.append_array([half * cos(PI * i / 6.0), tall + half * sin(PI * i / 6.0)])
	hole.append_array([-half, tall])
	plate(hole, Transform3D(b, q), Color("6f93ad"), PANE)
	for s: float in [-1.0, 1.0]:
		stave(q + b * R * s * (half + 0.055) + U * tall * 0.5, Vector3(0.11, tall, 0.10), frame, b)
	for i in 3:
		var a := PI * (i + 0.5) / 3.0
		stave(q + b * (Vector3(cos(a), sin(a), 0) * (half + 0.055)) + U * tall, Vector3(0.11, (half + 0.11) * PI / 3.0, 0.10), frame, b * Basis(F, a))
	block(q - U * 0.05 + b * F * 0.03, Vector3(half * 2.0 + 0.34, 0.10, 0.17), frame.lightened(0.06), b, HEWN)
	_fine = true
	block(q + U * tall * 0.55, Vector3(half * 2.0, 0.03, 0.03), IRON, b)
	block(q + U * (tall + half * 0.4) * 0.5, Vector3(0.03, tall + half, 0.03), IRON, b)
	_fine = false


# ---- by a street wall: 1.3 m wide, 0.75 m deep

func crate(p: Vector3, size: Vector3, yaw: float, col: Color) -> void:
	var b := Basis(U, yaw)
	block(p + U * size.y * 0.5, size * Vector3(0.95, 0.94, 0.95), col.darkened(0.22), b, HEWN)
	_fine = true
	for y: float in [0.09, 0.50, 0.91]:
		for s: float in [-1.0, 1.0]:
			block(p + b * Vector3(0, size.y * y, s * size.z * 0.49), Vector3(size.x, size.y * 0.17, 0.022), col, b, HEWN)
			block(p + b * Vector3(s * size.x * 0.49, size.y * y, 0), Vector3(0.022, size.y * 0.17, size.z), col.lightened(0.05), b, HEWN)
	_fine = false


func _crates(v: int) -> void:
	crate(Vector3(-0.32, 0, 0.36), Vector3(0.62, 0.46, 0.50), 0.06, Color("b07a4a"))
	crate(Vector3(0.36, 0, 0.36), Vector3(0.60, 0.42, 0.48), -0.10, Color("a06a42"))
	crate(Vector3(-0.22, 0.46, 0.35), Vector3(0.56, 0.40, 0.44), 0.22, Color("bd8a55"))
	var c := Vector3(0.36, 0.42, 0.36)
	for i in 11:                                       # apples, cabbages or lemons in the open one
		var d := radial(2.4 * i) * (0.06 + 0.018 * i)
		bead(c + Vector3(d.x, 0.02 + 0.03 * ((i + 1) % 3), d.z * 0.7), 0.062, 0.062, [Color("cf3b35"), Color("8fbf52"), Color("f0c53a")][v % 3].darkened(0.08 * (i % 3)))
	if v % 2:
		for i in 4:
			tuft(Vector3(-0.22 + 0.13 * (i - 1.5), 0.86, 0.35 + 0.05 * (i % 2)), 1.05, v + i, PETALS[v % 5], 5, 3, i == 1)
	else:
		turned(Vector3(-0.24, 0.86, 0.35), [0.15, 0.0, 0.18, 0.12, 0.10, 0.26, 0.05, 0.28, 0.07, 0.33, 0.01, 0.33], Color("c8b088"), 7)


## A cask: every stave its own wood, two hoops.
func cask(p: Vector3, s: float, col: Color, seed: int) -> void:
	var side := [[0.235, 0.0], [0.298, 0.32], [0.298, 0.52], [0.240, 0.84]]
	for i in 10:
		var tone := col.darkened(0.16 * absf(sin(i * 2.3 + seed)))
		var a := radial(TAU * i / 10.0) * s
		var b := radial(TAU * (i + 1) / 10.0) * s
		for k in 3:
			var lo: Array = side[k]
			var hi: Array = side[k + 1]
			face(p + b * lo[0] + U * lo[1] * s, p + a * lo[0] + U * lo[1] * s, p + a * hi[0] + U * hi[1] * s, p + b * hi[0] + U * hi[1] * s, tone, HEWN)
	turned(p, [0.215 * s, 0.84 * s, 0.215 * s, 0.79 * s, 0.01, 0.79 * s], col.darkened(0.25), 7, HEWN)
	for y: float in [0.17, 0.665]:
		turned(p, [(0.278 if y < 0.5 else 0.281) * s, (y - 0.03) * s, (0.290 if y < 0.5 else 0.270) * s, (y + 0.03) * s], IRON, 10)


func _barrels(v: int) -> void:
	cask(Vector3(-0.30, 0, 0.36), 1.0, Color("a0713f"), v)
	cask(Vector3(0.32, 0, 0.38), 0.86, Color("8f5f3a"), v + 3)
	if v % 2:
		for i in 5:
			tuft(Vector3(0.32, 0.68, 0.38) + radial(TAU * i / 5.0) * 0.10, 1.05, v + i, PETALS[v % 5], 5, 3, i == 0)
	else:
		turned(Vector3(-0.30, 0.80, 0.36), [0.06, 0.0, 0.11, 0.06, 0.10, 0.18, 0.04, 0.24, 0.05, 0.30], TIMBERS[v % 5], 7)
		glow(Vector3(0.32, 0.86, 0.38), 0.9, LIGHTS[1])


func _tubs(v: int) -> void:
	jar(Vector3(-0.36, 0, 0.34), 0.25, 0.42, TERRA)
	shrub(Vector3(-0.36, 0.38, 0.34), 0.34, 0.72, v, PETALS[v % 5], 18)
	jar(Vector3(0.18, 0, 0.42), 0.18, 0.28, TIMBERS[v % 5])
	for i in 4:
		tuft(Vector3(0.18, 0.25, 0.42) + radial(TAU * i / 4.0) * 0.07, 1.05, v + 2 + i, PETALS[(v + 2) % 5], 5, 3, i == 0)
	jar(Vector3(0.50, 0, 0.26), 0.15, 0.34, WASHES[v % 4])
	shrub(Vector3(0.50, 0.31, 0.26), 0.21, 0.55, v + 1, [], 12)


## Paper pasted on a wall, round a middle 1.7 m over the street.
func _posters(v: int) -> void:
	var places := [[-0.46, 0.10, 0.34, 0.46], [0.28, 0.16, 0.40, 0.52], [0.86, -0.12, 0.24, 0.34], [-0.10, -0.52, 0.22, 0.30], [0.62, -0.62, 0.26, 0.32]]
	for i in 3 + v % 3:
		var q: Array = places[i]
		var b := Basis(F, 0.06 * sin(i * 3.7 + v * 1.9))
		var c := Vector3(q[0], 1.72 + q[1], 0.014 + 0.004 * i)
		var cell := (16 + (v * 3 + i * 5) % 8 if i < 2 else 24 + (v + i * 3) % 8) / 64.0
		var x: Vector3 = b * R * q[2]
		var y: Vector3 = b * U * q[3]
		var at := _p.size()
		point(c - x - y, F, Color(0, 1, cell), PRINT, 0.0)
		point(c + x - y, F, Color(1, 1, cell), PRINT, 0.0)
		point(c + x + y, F, Color(1, 0, cell), PRINT, 0.0)
		point(c - x + y, F, Color(0, 0, cell), PRINT, 0.0)
		_tri.append_array(PackedInt32Array([at, at + 2, at + 1, at, at + 3, at + 2]))


# ---- villages: the crown country, the hometown square, the cottage, the farms

## Split logs under a lean-to, 1.9 m wide.
func _logs(v: int) -> void:
	for s: float in [-0.92, 0.92]:
		beam(Vector3(s, 0, 0.60), Vector3(s, 1.30, 0.60), 0.085, OAK, HEWN)
		beam(Vector3(s, 0, 0.07), Vector3(s, 1.56, 0.07), 0.085, OAK, HEWN)
		beam(Vector3(s, 1.22, 0.64), Vector3(s, 1.50, 0.02), 0.07, OAK, HEWN)
	block(Vector3(0, 0.52, 0.21), Vector3(1.75, 0.96, 0.36), Color("5b4030"), Basis.IDENTITY, HEWN)
	var at := _p.size()
	for j in 6:
		for i in 9:
			var out := 0.51 + 0.035 * sin(i * 2.7 + j * 1.9 + v * 2.0) - (0.05 if j == 5 else 0.0)
			var up := 0.03 + 0.202 * j + (0.045 * sin(i * 1.7 + v) if j == 5 else 0.0)
			point(Vector3((i - 4) * 0.2185, up, out), F, Color(0, 0, 36.0 / 64.0), PRINT, 0.0)
	for j in 5:
		for i in 8:
			var k := at + j * 9 + i
			_tri.append_array(PackedInt32Array([k, k + 10, k + 1, k, k + 9, k + 10]))
	for i in 5:
		var c := Vector3(-0.72 + 0.36 * i + 0.07 * sin(i * 3.0 + v), 0.20 + 0.70 * absf(sin(i * 1.9 + v * 1.3)), 0.50)
		var r := 0.062 + 0.012 * sin(i * 2.0 + v)
		turned(c, [r, 0.0, r, 0.10, r * 0.93, 0.105, 0.001, 0.106], Color("6a4a33"), 8, HEWN, Basis(R, -F, U))
		turned(c + F * 0.104, [r * 0.86, 0.0, r * 0.52, 0.003], Color("cf9d5f"), 8, HEWN, Basis(R, -F, U))
		turned(c + F * 0.107, [r * 0.52, 0.0, 0.001, 0.003], Color("b0793f"), 8, HEWN, Basis(R, -F, U))
	for i in 6:                                          # boards against the rain, no two of one length
		var x := R * ((i - 3) * 0.345)
		var low := 0.82 + 0.05 * sin(i * 2.3 + v)
		var wood := Color("8a6a4a").lerp(Color("77806a"), 0.5 * absf(sin(i * 1.7 + v)))
		face(x + Vector3(0.01, 1.24, low), x + Vector3(0.34, 1.24, low), x + Vector3(0.34, 1.60, 0), x + Vector3(0.01, 1.60, 0), wood, HEWN)
		face(x + Vector3(0.34, 1.24, low), x + Vector3(0.01, 1.24, low), x + Vector3(0.01, 1.205, low - 0.01), x + Vector3(0.34, 1.205, low - 0.01), wood.darkened(0.3), HEWN)
	if v % 2:                                          # the block and the axe
		turned(Vector3(1.28, 0, 0.62), [0.23, 0.0, 0.21, 0.42, 0.01, 0.43], Color("a87a4c"), 9, HEWN)
		beam(Vector3(1.26, 0.45, 0.66), Vector3(1.58, 0.98, 0.70), 0.035, OAK)
		block(Vector3(1.27, 0.48, 0.66), Vector3(0.17, 0.11, 0.03), Color("9aa4b0"), Basis(F, -0.55))


func _bench(v: int) -> void:
	var wood: Color = TIMBERS[(v * 3 + 1) % 5]
	block(Vector3(0, 0.44, 0.36), Vector3(1.55, 0.05, 0.36), wood, Basis.IDENTITY, HEWN)
	block(Vector3(0, 0.80, 0.13), Vector3(1.55, 0.26, 0.04), wood, Basis(R, -0.12), HEWN)
	for s: float in [-0.64, 0.64]:
		block(Vector3(s, 0.21, 0.34), Vector3(0.07, 0.42, 0.34), wood.darkened(0.2), Basis.IDENTITY, HEWN)
	block(Vector3(-0.40, 0.505, 0.36), Vector3(0.46, 0.08, 0.32), LINEN[(v * 2 + 1) % 9], Basis(U, 0.06))
	if v % 2:
		cat(Vector3(0.36, 0.465, 0.34), 0.5, [Color("d98f45"), Color("e9e2d5"), Color("2a2530")][v / 2 % 3])
	else:                                              # a basket from the garden
		turned(Vector3(0.36, 0.465, 0.36), [0.15, 0.0, 0.20, 0.19, 0.17, 0.18, 0.01, 0.13], ROPE, 8)
		for i in 5:
			tuft(Vector3(0.36, 0.60, 0.36) + radial(TAU * i / 5.0) * 0.08, 0.9, v + i, PETALS[(v + 1) % 5], 3, 3, i == 0)


## Tall flowers at the foot of a wall inside a ring of field stones, 2 m wide.
func _bed(v: int) -> void:
	if v % 2:                                          # low palings, no two of one height
		var paint: Color = [CREAM, Color("8fb3a6")][v / 2]
		var last := Vector3.ZERO
		for i in 13:
			var a := lerpf(-1.55, 1.55, i / 12.0)
			var c := Vector3(sin(a) * 1.0, 0.0, 0.03 + cos(a) * 0.57)
			var b := Basis(U, atan2(sin(a) * 0.57, cos(a)))
			var h := 0.40 + 0.035 * sin(i * 2.7 + v)
			block(c + U * h * 0.5, Vector3(0.085, h, 0.022), paint, b, HEWN)
			face(c - b * R * 0.0425 + U * h, c + b * R * 0.0425 + U * h, c + U * (h + 0.07), c + U * (h + 0.07), paint, HEWN)
			if i:
				beam(last + U * 0.27, c + U * 0.27, 0.035, paint.darkened(0.12), HEWN)
			last = c - b * F * 0.022
	else:
		for i in 9:
			var a := lerpf(-1.52, 1.52, i / 8.0)
			var c := Vector3(sin(a) * 0.98, 0.03, 0.05 + cos(a) * 0.52)
			turned(c, [0.13 + 0.03 * sin(i * 3.1 + v), 0.0, 0.10 + 0.02 * sin(i * 2.0), 0.11, 0.01, 0.15 + 0.02 * sin(i * 1.7)],
				STONE.darkened(0.18 * absf(sin(i * 1.9 + v))), 5, HEWN)
	bank(Vector3(0, 0.04, 0.38), 1.70, 0.42, v, PETALS[(v + 1) % 5])
	bank(Vector3(0, 0.04, 0.16), 1.55, 0.62, v + 2, PETALS[v % 5])
	for i in 7:                                        # hollyhocks and foxgloves: a spire of flowers each
		var p := Vector3((i - 3) * 0.24 + 0.05 * sin(i * 3.0), 0.0, 0.15 + 0.10 * (i % 2))
		var h := 1.15 + 0.38 * sin(i * 2.3 + v)
		var petal: Array = PETALS[(v + i / 3) % 5]
		for d: Vector3 in [R, F]:
			face(p + U * h * 0.45 - d * 0.065, p + U * h * 0.45 + d * 0.065, p + U * h, p + U * h, petal[0].darkened(0.12), GREEN, 0.5, 1.0)
			face(p - d * 0.05, p + d * 0.05, p + U * h * 0.5 + d * 0.02, p + U * h * 0.5 - d * 0.02, LEAVES[i % 4], GREEN, 0.0, 0.5)
		for k in 6:
			var a := k * 2.4 + i
			bloom(p + U * h * (0.48 + 0.085 * k) + radial(a) * 0.06, (radial(a) + U * 0.3).normalized(), 0.075 - 0.006 * k, petal[k % 2])
		for k in 3:
			blade(p + U * 0.05, radial(k * 2.1 + i) * 0.26 + U * 0.22, 0.09, LEAVES[(i + k) % 4])


## A narrow bed by a door, behind the edging the bake laid there.
func _border(v: int) -> void:
	bank(Vector3(0, 0.0, 0.20), 1.15, 0.34, v, PETALS[2 * v])
	bank(Vector3(0.04, 0.0, 0.32), 1.10, 0.20, v + 1, PETALS[2 * v + 1])
	for i in 4:
		tuft(Vector3((i - 1.5) * 0.28, 0.06, 0.27 + 0.05 * sin(i * 4.0)), 1.05, i + v, PETALS[(2 * v + i % 2) % 5], 5, 3)


## A climbing plant, high metres up a wall: ivy, a rose, creeper turning red, wisteria. The sheet's leaves are painted by
## render/wall.gdshaderinc mv_leaves, its colour says how deep inside the plant a point lies.
func _creeper(v: int, high: float) -> void:
	var rows := int(high / 0.5) + 1
	var at := _p.size()
	for j in rows + 1:
		var t := float(j) / rows
		var half := lerpf(0.50, 1.30, smoothstep(0.0, 0.7, t))
		var lean := 0.22 * sin(t * 4.0 + v * 2.0)
		for i in 7:
			var x := (i - 3) / 3.0 * 1.35
			var m := 1.0 - absf(x - lean) / half - 1.05 * t * t
			point(Vector3(x, high * 1.04 * t, 0.03 + 0.11 * clampf(m, 0.0, 1.0)), F, Color(clampf((m + 0.6) / 1.6, 0.0, 1.0), 0, (32 + [0, 3, 1, 2][v % 4]) / 64.0), PRINT, 0.0)
	for j in rows:
		for i in 6:
			var k := at + j * 7 + i
			_tri.append_array(PackedInt32Array([k, k + 8, k + 1, k, k + 7, k + 8]))
	for k in 3:
		var path := PackedVector3Array()
		for j in 5:
			path.append(Vector3((k - 1) * (0.10 + 0.10 * j) + 0.06 * sin(j * 2.0 + k + v), 0.34 * j, 0.035 + 0.02 * sin(j * 1.7 + k)))
		cord(path, 0.024 - 0.004 * k, Color("6b4a34"), BASE, 4)
	for i in 26:
		var t := fposmod(i * 0.618 + v * 0.37, 1.0) * 0.86
		var half := lerpf(0.50, 1.30, smoothstep(0.0, 0.7, t)) * (0.96 - 1.0 * t * t)
		var side := 1.0 if i % 2 else -1.0
		var p := Vector3(side * half + 0.22 * sin(t * 4.0 + v * 2.0), high * 1.04 * t + 0.05, 0.07)
		blade(p, Vector3(side * 0.10, 0.05 * sin(i * 2.0) - 0.04, 0.09), 0.055, LEAVES[(i + v) % 4])
		if v % 4 == 1 and i % 3 == 0:
			bloom(p + Vector3(-0.2 * side, 0.1, 0.09), (F + U * 0.3).normalized(), 0.07, PETALS[0][i / 3 % 2])


## Field stones in lime along the foot of a wall, long metres: one face whose top runs up and down with them. The stones are
## painted by render/wall.gdshaderinc mv_rubble, which reads their height over the ground from the red.
func _footing(v: int, long: float) -> void:
	var n := maxi(2, int(long / 0.42))
	var slope := (U + F * 0.45).normalized()
	var at := _p.size()
	for i in n + 1:
		var x := (float(i) / n - 0.5) * long
		var top := 0.58 + 0.055 * sin(i * 2.3 + v * 1.7) + 0.035 * sin(i * 5.1)
		var out := 0.16 + 0.025 * sin(i * 3.7 + v)
		for q in [[-0.06, out + 0.03, F], [top, out, F], [top, out, slope], [top + 0.08, 0.0, slope]]:
			point(Vector3(x, q[0], q[1]), q[2], Color(maxf(q[0], 0.0) * 0.5, 0, 37.0 / 64.0), PRINT, 0.0)
	for i in n:
		for k in [at + i * 4, at + i * 4 + 2]:
			_tri.append_array(PackedInt32Array([k, k + 5, k + 4, k, k + 1, k + 5]))
	for s: float in [-0.5, 0.5]:
		var e := _p.size()
		for q in [Vector3(0, -0.06, 0), Vector3(0, -0.06, 0.17), Vector3(0, 0.58, 0.16), Vector3(0, 0.66, 0)]:
			point(q + R * s * long, R * signf(s), Color(maxf(q.y, 0.0) * 0.5, 0, 37.0 / 64.0), PRINT, 0.0)
		_tri.append_array(PackedInt32Array([e, e + 1, e + 2, e, e + 2, e + 3]))


## A timber let into the wall from a to b, its face out metres before the plaster.
func timber(a: Vector2, b: Vector2, w: float, out: float, col: Color) -> void:
	beam(Vector3(a.x, a.y, out - 0.08), Vector3(b.x, b.y, out - 0.08), w, col, HEWN, 0.16)


## A brace grown crooked: it swings bow metres to the right of the line from a up to b.
func brace(a: Vector2, b: Vector2, bow: float, w: float, out: float, col: Color) -> void:
	var was := []
	for i in 7:
		var t := i / 6.0
		var p := a.lerp(b, t) + (b - a).normalized().orthogonal() * bow * 4.0 * t * (1.0 - t)
		var along := (b - a + (b - a).normalized().orthogonal() * bow * 4.0 * (1.0 - 2.0 * t)).normalized()
		var side := along.orthogonal() * w * (0.5 + 0.10 * absf(2.0 * t - 1.0))
		var now := [Vector3(p.x - side.x, p.y - side.y, out), Vector3(p.x + side.x, p.y + side.y, out)]
		if i:
			var l: Vector3 = was[0]
			var r: Vector3 = was[1]
			var back := F * (out + 0.03)
			face(l, r, now[1], now[0], col, HEWN)
			face(l - back, l, now[0], now[0] - back, col.darkened(0.15), HEWN)
			face(r, r - back, now[1] - back, now[1], col.darkened(0.15), HEWN)
		was = now


## A round light in a timber ring, r metres wide each way.
func bullseye(p: Vector3, r: float, wood: Color) -> void:
	var rim := []
	for i in 16:
		rim.append_array([r * sin(TAU * i / 16.0), r * cos(TAU * i / 16.0)])
	plate(rim, Transform3D(Basis.IDENTITY, p + F * 0.03), Color("6f93ad"), PANE)
	hoop(p + F * 0.05, r + 0.04, 0.085, wood, Basis(R, -F, U), 16, HEWN)
	for a: float in [0.0, PI * 0.5]:
		block(p + F * 0.05, Vector3(0.05, 2.0 * r, 0.03), CREAM, Basis(F, a))
	turned(p + F * 0.04, [0.13, 0.0, 0.13, 0.05, 0.001, 0.055], wood, 8, HEWN, Basis(R, -F, U))


## The street front of the two gabled houses the story lives in, 15 m wide: 0 the teacher's cottage in the forest, 1 her
## own home. The bake has the wall, the way in and the windows; this is the timber round them, the hood over the door, the
## barge boards and, on the cottage, the window of the loft.
const FRONTS := [
	{"tie": 7.62, "ridge": 11.66, "fall": 0.500, "eye": 8.92, "light": 0.60, "collar": 10.04, "studs": [1.34, 3.05, 4.95],
		"rails": [3.62, 5.99], "posts": [3.92, 6.02]},
	{"tie": 5.34, "ridge": 8.40, "fall": 0.375, "eye": 6.55, "light": 0.44, "collar": 7.36, "studs": [1.06, 2.62, 4.45],
		"rails": [1.92, 4.50], "posts": [3.36, 6.68]}]


func _front(v: int) -> void:
	var d: Dictionary = FRONTS[v]
	var wood := Color("6e3f2a")
	var old := wood.darkened(0.16)
	var tie: float = d.tie
	var under := func(x: float) -> float: return float(d.ridge) - float(d.fall) * absf(x)
	timber(Vector2(-7.74, tie), Vector2(7.74, tie), 0.38, 0.17, wood)
	for i in 29:
		block(Vector3((i - 14) * 0.53, tie - 0.26, 0.07), Vector3(0.20, 0.15, 0.14), old, Basis.IDENTITY, HEWN)
	timber(Vector2(-float(d.ridge - d.collar - 0.16) / d.fall, d.collar), Vector2(float(d.ridge - d.collar - 0.16) / d.fall, d.collar), 0.26, 0.13, wood)
	timber(Vector2(0, d.collar), Vector2(0, under.call(0.0) - 0.2), 0.24, 0.10, old)
	timber(Vector2(-2.62, 3.87), Vector2(2.62, 3.87), 0.40, 0.17, wood)
	bullseye(Vector3(0, d.eye, 0.0), d.light, wood)
	for s: float in [-1.0, 1.0]:
		timber(Vector2(s * 7.52, 0.5), Vector2(s * 7.52, under.call(7.52) - 0.02), 0.36, 0.15, wood)
		timber(Vector2(s * 2.46, 0.5), Vector2(s * 2.46, tie), 0.32, 0.15, wood)
		timber(Vector2(s * 2.32, 0.76), Vector2(s * 7.62, 0.76), 0.26, 0.13, wood)
		timber(Vector2(s * 7.62, under.call(7.62) - 0.13), Vector2(s * 0.02, under.call(0.0) - 0.13), 0.24, 0.11, wood)
		for y: float in d.rails:
			timber(Vector2(s * 2.5, y), Vector2(s * 7.5, y), 0.22, 0.10, wood)
		for x: float in d.posts:
			timber(Vector2(s * x, 0.8), Vector2(s * x, tie), 0.22, 0.09, old)
		var was := 0.0
		for x: float in d.studs:                            # the gable: posts, and braces that lean in to the light
			var high := minf(d.collar, under.call(x) - 0.2)
			timber(Vector2(s * x, tie), Vector2(s * x, high), 0.22, 0.10, old)
			if was > 0.0:
				brace(Vector2(s * (x - 0.10), tie + 0.18), Vector2(s * (was + 0.12), high - 0.05), s * 0.16, 0.20, 0.08, wood)
			was = x
		brace(Vector2(s * 2.62, 0.95), Vector2(s * (d.posts[0] - 0.08), d.rails[0] - 0.12), -s * 0.14, 0.20, 0.08, wood)
		brace(Vector2(s * 7.36, 0.95), Vector2(s * (d.posts[1] + 0.08), d.rails[0] - 0.12), s * 0.14, 0.20, 0.08, wood)
		if v == 0:
			brace(Vector2(s * 2.62, d.rails[1] + 0.1), Vector2(s * (d.posts[0] - 0.08), tie - 0.3), -s * 0.10, 0.19, 0.08, wood)
			brace(Vector2(s * 7.36, d.rails[1] + 0.1), Vector2(s * (d.posts[1] + 0.08), tie - 0.3), s * 0.10, 0.19, 0.08, wood)
			var a := Vector3(s * d.posts[0], 0.88, 0.0)     # bricks under the window
			var b := Vector3(s * d.posts[1], 0.88, 0.0)
			face(a if s > 0.0 else b, b if s > 0.0 else a, (b if s > 0.0 else a) + U * 2.66, (a if s > 0.0 else b) + U * 2.66, BRICK[0], BRICKS)
		# the barge board's lace
		var n := 23
		for i in n:
			var at := _p.size()
			for k in 5:
				var x := s * (0.06 + (i + k * 0.25) * (7.9 / n))
				var y: float = under.call(x)
				point(Vector3(x, y + 0.10, 0.62), F, CREAM.darkened(0.10), HEWN, 0.0)
				point(Vector3(x, y - 0.05 - 0.13 * sin(PI * k * 0.25), 0.62), F, CREAM.darkened(0.10), HEWN, 0.0)
			for k in 4:
				var q := at + k * 2
				_tri.append_array(PackedInt32Array([q, q + 1, q + 3, q, q + 3, q + 2]))
	var top := Vector3(0, d.ridge, 0.62)
	beam(top - U * 0.55, top + U * 0.95, 0.13, wood, HEWN)
	turned(top - U * 0.55, [0.01, -0.16, 0.09, -0.06, 0.05, 0.0], wood, 6, HEWN)
	turned(top + U * 0.90, [0.06, 0.0, 0.12, 0.07, 0.05, 0.16, 0.03, 0.30], GILT, 7, BRASS)
	if v == 0:
		plate([0.13, 0.42, 0.02, 0.33, -0.12, 0.33, -0.22, 0.42, -0.25, 0.55, -0.20, 0.68, -0.08, 0.76, 0.06, 0.75, 0.13, 0.69, 0.01, 0.68,
			-0.08, 0.61, -0.10, 0.52, -0.04, 0.44, 0.05, 0.41], Transform3D(Basis.IDENTITY, top + U * 0.86), GILT, BRASS)
	else:
		var star := []
		for k in 10:
			var l := 0.20 if k % 2 == 0 else 0.085
			star.append_array([l * sin(TAU * k / 10.0), 0.42 + l * cos(TAU * k / 10.0)])
		plate(star, Transform3D(Basis.IDENTITY, top + U * 0.90), GILT, BRASS)
	_hood(4.28, 2.80, wood)
	if v == 0:
		_loft_window(Vector3(0, 6.02, 0.0), wood)
		for s: float in [-1.0, 1.0]:
			timber(Vector2(s * 1.60, 4.95), Vector2(s * 1.60, tie), 0.20, 0.10, old)
			timber(Vector2(s * 0.62, 6.78), Vector2(s * 0.62, tie), 0.18, 0.09, old)
		timber(Vector2(-2.4, 6.80), Vector2(2.4, 6.80), 0.20, 0.10, wood)
	else:
		for x: float in [-1.5, -0.5, 0.5, 1.5]:
			timber(Vector2(x, 4.8), Vector2(x, tie), 0.18, 0.09, old)


## A pier against the foot of a tall wall: a broad foot and two stages, each drawn in under a slope of weathered stone.
func _buttress(v: int) -> void:
	var stone: Color = [STONE, STONE.darkened(0.07), Color("b9a684")][v]
	var half := 0.33
	for part: Array in [[0.41, [0.68, 0.0, 0.68, 0.46, 0.50, 0.64]], [half, [0.50, 0.46, 0.50, 2.02, 0.27, 2.58, 0.27, 3.16, 0.03, 3.66]]]:
		var w: float = part[0]
		var line: Array = part[1]                         # how far it stands out, how high
		var side := PackedFloat64Array([0.0, line[1]])
		for i in range(0, line.size(), 2):
			side.append_array([line[i], line[i + 1]])
			if i:
				var a := Vector3(-w, line[i - 1], line[i - 2])
				var b := Vector3(-w, line[i + 1], line[i])
				var slope: bool = line[i] < line[i - 2]
				face(a, a + R * 2.0 * w, b + R * 2.0 * w, b, stone.lightened(0.10) if slope else stone, HEWN if slope else ASHLAR, OUTER, OUTER)
		side.append_array([0.0, line[-1]])
		var other := []
		for i in range(side.size() - 2, -1, -2):
			other.append_array([-side[i], side[i + 1]])
		plate(other, Transform3D(Basis(-F, U, R), R * w), stone, ASHLAR, OUTER)
		plate(Array(side), Transform3D(Basis(F, U, -R), -R * w), stone, ASHLAR, OUTER)
	for lip: Vector2 in [Vector2(0.50, 2.02), Vector2(0.27, 3.16)]:
		block(Vector3(0, lip.y - 0.015, lip.x * 0.5 + 0.02), Vector3(2.0 * half + 0.07, 0.06, lip.x + 0.04), stone.lightened(0.05), Basis.IDENTITY, HEWN, OUTER)


## The shop floor of an inn, whose walls the bake left as bare plaster between its corner posts: 0 the street front, 16 m wide
## and open in the middle, 1 a side wall of 21 m. Posts beside every window, a rail under the sills, braces grown crooked.
func _inn(v: int) -> void:
	var wood := Color("5b3526")
	var old := wood.lightened(0.07)
	var posts: Array = [[2.66, 4.14, 6.10, 7.86], [0.0, 1.92, 3.84, 5.74, 7.70, 10.40]][v]
	timber(Vector2(-8.0 - 2.5 * v, 5.78), Vector2(8.0 + 2.5 * v, 5.78), 0.10, 0.125, wood)      # no plaster shows over the bake's head beam
	for s: float in [-1.0, 1.0]:
		if v:                                              # the front and the sides stand 24 cm before the corner between them
			block(Vector3(s * 10.63, 2.86, -0.11), Vector3(0.27, 5.92, 0.27), old, Basis.IDENTITY, HEWN)
		timber(Vector2(s * posts[0], 2.34), Vector2(s * posts[-1], 2.34), 0.20, 0.065, wood)
		for i in posts.size() - 1:
			var a: float = posts[i]
			var b: float = posts[i + 1]
			if a > 0.0 or s > 0.0:
				timber(Vector2(s * a, 0.5), Vector2(s * a, 5.52), 0.22, 0.08, wood)
			var l := s * (a + 0.13)
			var r := s * (b - 0.13)
			if i == 1 + 2 * v:                             # a cross under the window
				brace(Vector2(l, 0.72), Vector2(r, 2.24), s * 0.05, 0.16, 0.045, old)
				brace(Vector2(r, 0.72), Vector2(l, 2.24), s * 0.05, 0.16, 0.055, old)
			else:
				var out := (i + v) % 2 == 0
				brace(Vector2(r if out else l, 0.72), Vector2(l if out else r, 2.24), (s if out else -s) * 0.12, 0.18, 0.05, old)
				brace(Vector2(l if out else r, 2.46), Vector2(r if out else l, 5.36), (-s if out else s) * 0.22, 0.18, 0.05, old)
		if v == 0:                                         # knees under the beam of the wide door
			for k in 4:
				var g := PI * 0.5 * k / 4.0
				var h := PI * 0.5 * (k + 1) / 4.0
				beam(Vector3(s * (1.42 + 1.0 * cos(g)), 2.78 + 1.0 * sin(g), -0.05), Vector3(s * (1.42 + 1.0 * cos(h)), 2.78 + 1.0 * sin(h), -0.05), 0.17, wood, HEWN, 0.20)


## A tiled hood over a door on two braces, its eave high metres up and half its width to each side.
func _hood(high: float, half: float, wood: Color) -> void:
	var a := Vector3(half, high, 1.02)
	var b := Vector3(half, high + 0.68, 0.0)
	var over := Vector3(-1, 1, 1)
	face(a * over, a, b, b * over, TERRA, TILES, high, high)
	face(a - U * 0.10, a * over - U * 0.10, Vector3(-half, high - 0.02, 0), Vector3(half, high - 0.02, 0), wood.lightened(0.10), HEWN)
	block(Vector3(0, high - 0.055, 1.0), Vector3(2.0 * half + 0.06, 0.13, 0.06), wood, Basis.IDENTITY, HEWN)
	for s: float in [-1.0, 1.0]:
		var side := Vector3(s, 1, 1)
		var e := R * s * 0.012
		face(a * side - U * 0.1 + e, Vector3(s * half, high - 0.1, 0) + e, b * side + e, b * side + e, wood.lightened(0.05), HEWN)
		beam(Vector3(s * (half - 0.36), high - 0.17, 0.0), Vector3(s * (half - 0.36), high - 0.17, 0.98), 0.13, wood, HEWN)
		var foot := Vector3(s * (half - 0.36), high - 1.0, 0.10)
		var knee := foot + Vector3(0, 0.52, 0.22)
		beam(foot, knee, 0.12, wood, HEWN)
		beam(knee, foot + Vector3(0, 0.80, 0.72), 0.12, wood, HEWN)
	for spot: Vector3 in [Vector3(-0.80, 0.85, 0.36), Vector3(-0.68, 0.55, 0.60), Vector3(0.50, 0.95, 0.24), Vector3(0.61, 0.60, 0.48)]:   # houseleek
		tuft(Vector3(spot.x * half, high + 0.66 - 0.66 * spot.z, spot.z), spot.y, int(spot.y * 40.0), PETALS[4], 4, 1, true)


## The window of a loft: leaded panes, shutters folded back, a trough of flowers.
func _loft_window(p: Vector3, wood: Color) -> void:
	var paint := Color("2f6f8a")
	face(p + Vector3(-0.66, -0.56, 0.035), p + Vector3(0.66, -0.56, 0.035), p + Vector3(0.66, 0.56, 0.035), p + Vector3(-0.66, 0.56, 0.035), Color("6f93ad"), PANE)
	for s: float in [-1.0, 1.0]:
		block(p + Vector3(s * 0.70, 0, 0.06), Vector3(0.11, 1.30, 0.14), wood, Basis.IDENTITY, HEWN)
		block(p + Vector3(0, s * 0.60, 0.07 - 0.03 * s), Vector3(1.62, 0.11, 0.16 - 0.06 * s), wood, Basis.IDENTITY, HEWN)
		block(p + Vector3(s * 1.07, 0, 0.06), Vector3(0.58, 1.14, 0.05), paint, Basis.IDENTITY, HEWN)
		for y: float in [-0.36, 0.36]:
			block(p + Vector3(s * 1.07, y, 0.095), Vector3(0.50, 0.09, 0.03), paint.lightened(0.22), Basis.IDENTITY, HEWN)
		plate([0.0, 0.10, 0.075, 0.0, 0.0, -0.12, -0.075, 0.0], Transform3D(Basis.IDENTITY, p + Vector3(s * 1.07, 0, 0.09)), wood.darkened(0.5))
		block(p + Vector3(s * 0.33, 0, 0.05), Vector3(0.028, 1.10, 0.03), CREAM)
	block(p + F * 0.055, Vector3(0.06, 1.10, 0.04), CREAM)
	block(p + F * 0.055 + U * 0.16, Vector3(1.30, 0.045, 0.04), CREAM)
	trough(p + Vector3(0, -0.66, 0.24), 1.62, 3, paint, PETALS[0])


## What holds the great orbs by the steps, about the orb's middle.
func _cradle() -> void:
	turned(-U * 0.70, [0.50, 0.0, 0.52, 0.05, 0.40, 0.09, 0.37, 0.16, 0.44, 0.24, 0.40, 0.25], GILT, 12, BRASS)
	hoop(Vector3.ZERO, 0.735, 0.030, GILT, Basis.IDENTITY, 24)
	hoop(Vector3.ZERO, 0.745, 0.022, GILT, Basis(R, 1.12) * Basis(F, 0.3), 24)
	for k in 3:
		var d := radial(TAU * k / 3.0 + 0.5)
		var path := PackedVector3Array()
		for i in 6:
			var a := lerpf(-1.05, 0.05, i / 5.0)
			path.append((d * cos(a) + U * sin(a)) * 0.725)
		cord(path, 0.032, GILT, BRASS)
	turned(U * 0.69, [0.16, 0.0, 0.13, 0.05, 0.04, 0.09, 0.075, 0.17, 0.02, 0.24, 0.001, 0.36], GILT, 8, BRASS)


## A basket of fire on its iron arm.
func _torch() -> void:
	_lamps.append(Vector3(0, 0.3, 0.5))
	_sizes.append(1.5)
	block(F * 0.03, Vector3(0.12, 0.52, 0.05), IRON)
	beam(Vector3(0, -0.17, 0.05), Vector3(0, 0.02, 0.44), 0.05, IRON)
	turned(F * 0.44, [0.05, -0.04, 0.15, 0.08, 0.18, 0.26, 0.16, 0.25, 0.02, 0.10], IRON, 7)
	turned(Vector3(0, 0.12, 0.44), [0.06, 0.0, 0.14, 0.12, 0.08, 0.30, 0.01, 0.50], Color("ff8a2e"), 6, LAMP)
	turned(Vector3(0.02, 0.12, 0.45), [0.04, 0.0, 0.09, 0.14, 0.01, 0.62], Color("ffd884"), 5, LAMP)


const CROWN := [-0.50, -0.30, 0.50, -0.30, 0.62, 0.26, 0.30, 0.02, 0.20, 0.30, 0.0, 0.06, -0.20, 0.30, -0.30, 0.02, -0.62, 0.26]


## The country's cloth on a tower, long metres down from its rod: a gilt crown over a bar.
func _pennon(v: int, long: float) -> void:
	var w := 1.25
	var cloth: Color = [Color("b8283a"), Color("2b4a86")][v % 2]
	beam(Vector3(-w - 0.2, 0, 0.30), Vector3(w + 0.2, 0, 0.30), 0.09, IRON)
	for s: float in [-1.0, 1.0]:
		bead(Vector3(s * (w + 0.24), 0, 0.30), 0.11, 0.14, GILT, BRASS)
		beam(Vector3(s * w * 0.8, 0.0, 0.0), Vector3(s * w * 0.8, 0.0, 0.30), 0.06, IRON)
	for i in 6:
		for k in 8:
			var q := []
			for c in [[i, k + 1], [i + 1, k + 1], [i + 1, k], [i, k]]:
				var x: float = -w + 2.0 * w * c[0] / 6.0
				var y := long * float(c[1]) / 8.0
				if c[1] == 8:
					y -= 0.9 * (1.0 - absf(x) / w)      # a swallow tail
				q.append(Vector3(x, -y, 0.31 + 0.05 * sin(x * 5.0) * y / long))
			face(q[0], q[1], q[2], q[3], GILT if i in [0, 5] and k % 2 else cloth.darkened(0.04 * (i % 2)), SILK, 0.30 * (k + 1) / 8.0, 0.30 * k / 8.0)
	var m := Transform3D(Basis.from_scale(Vector3(1.25, 1.25, 1.0)), Vector3(0, -long * 0.34, 0.40))
	plate(CROWN, m, GILT, BRASS)
	plate([-0.55, -0.52, 0.55, -0.52, 0.55, -0.40, -0.55, -0.40], m, GILT, BRASS)


## One face of the crown country's gate, on the wall over its 4.2 x 5.4 m passage: dressed jambs, brackets that round the
## head of the opening, a watch box on corbels over it with the arms on its front; outside (v 0) the raised grille too. The
## origin on the ground in the middle of the face.
func _crown_gate(v: int) -> void:
	for s: float in [-1.0, 1.0]:
		for k in 10:
			var w := 0.78 if k % 2 else 0.54
			block(Vector3(s * (2.12 + w * 0.5), 0.26 + 0.51 * k, 0.06), Vector3(w, 0.49, 0.34), STONE.lightened(0.10 * (k % 2)), Basis.IDENTITY, HEWN)
		block(Vector3(s * 2.62, 5.26, 0.10), Vector3(1.10, 0.24, 0.46), STONE.lightened(0.12), Basis.IDENTITY, HEWN)
		var corner := Vector3(s * 2.14, 5.42, 0.0)
		for j in 7:                                    # the brackets
			var a := PI * 0.5 * j / 7.0
			var b := PI * 0.5 * (j + 1) / 7.0
			var p := Vector3(s * (0.42 + 1.72 * cos(a)), 3.86 + 1.56 * sin(a), 0.0)
			var q := Vector3(s * (0.42 + 1.72 * cos(b)), 3.86 + 1.56 * sin(b), 0.0)
			var tone := STONE.lightened(0.07 * (j % 2))
			if s > 0.0:
				face(p + F * 0.20, corner + F * 0.20, corner + F * 0.20, q + F * 0.20, tone, HEWN)
				face(p - F * 1.2, p + F * 0.20, q + F * 0.20, q - F * 1.2, tone.darkened(0.22), HEWN)
			else:
				face(q + F * 0.20, corner + F * 0.20, corner + F * 0.20, p + F * 0.20, tone, HEWN)
				face(p + F * 0.20, p - F * 1.2, q - F * 1.2, q + F * 0.20, tone.darkened(0.22), HEWN)
	for i in 5:                                        # corbels, the box, its battlements
		var x := (i - 2) * 1.12
		block(Vector3(x, 5.52, 0.22), Vector3(0.36, 0.28, 0.50), STONE.darkened(0.10), Basis.IDENTITY, HEWN)
		block(Vector3(x, 5.76, 0.46), Vector3(0.40, 0.24, 0.98), STONE, Basis.IDENTITY, HEWN)
		block(Vector3(x * 0.94, 7.88, 1.00), Vector3(0.62, 0.64, 0.30), STONE.lightened(0.06 * (i % 2)), Basis.IDENTITY, HEWN)
	block(Vector3(0, 5.95, 0.55), Vector3(5.20, 0.16, 1.28), STONE.lightened(0.12), Basis.IDENTITY, HEWN)
	block(Vector3(0, 6.72, 0.52), Vector3(4.90, 1.42, 1.10), STONE, Basis.IDENTITY, ASHLAR)
	block(Vector3(0, 7.49, 0.56), Vector3(5.24, 0.16, 1.30), STONE.lightened(0.12), Basis.IDENTITY, HEWN)
	for s: float in [-1.0, 1.0]:
		block(Vector3(s * 2.36, 7.88, 0.34), Vector3(0.28, 0.64, 0.62), STONE, Basis.IDENTITY, HEWN)
		block(Vector3(s * 1.72, 6.70, 1.065), Vector3(0.38, 1.02, 0.05), STONE.lightened(0.14), Basis.IDENTITY, HEWN)
		block(Vector3(s * 1.72, 6.70, 1.085), Vector3(0.11, 0.78, 0.05), Color("141018"))
	if v == 0:
		for i in 11:                                   # the grille
			var x := (i - 5) * 0.41
			beam(Vector3(x, 4.52, -1.25), Vector3(x, 5.45, -1.25), 0.065, IRON)
			turned(Vector3(x, 4.36, -1.25), [0.005, 0.0, 0.05, 0.17], IRON, 4)
		for y: float in [4.74, 5.16]:
			block(Vector3(0, y, -1.25), Vector3(4.3, 0.075, 0.09), IRON)
	var c := Vector3(0, 6.76, 1.09)                    # the arms in a wreath
	var m := Basis.from_scale(Vector3(0.70, 0.70, 1.0))
	plate([-0.78, 0.72, -0.78, -0.10, -0.52, -0.62, 0.0, -0.98, 0.52, -0.62, 0.78, -0.10, 0.78, 0.72], Transform3D(m, c), GILT, BRASS)
	plate([-0.68, 0.63, -0.68, -0.07, -0.45, -0.54, 0.0, -0.85, 0.45, -0.54, 0.68, -0.07, 0.68, 0.63], Transform3D(m, c + F * 0.05), Color("a8263a"))
	plate(CROWN, Transform3D(Basis.from_scale(Vector3(0.66, 0.66, 1.0)), c + F * 0.10), GILT, BRASS)
	for i in 34:
		var a := lerpf(0.30, TAU - 0.30, i / 33.0)
		var out := Vector3(sin(a), cos(a), 0.0)
		var on := Vector3(-out.y, out.x, 0.0) * (1.0 if a > PI else -1.0)
		blade(c + out * 0.80 + F * 0.02, on * 0.20 + out * (0.11 if i % 2 else -0.09) + F * 0.06, 0.085, LEAVES[i % 4])

