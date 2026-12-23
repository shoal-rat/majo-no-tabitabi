extends RefCounted
## Small shapes the regions share (docs/systems/regions.md): each writes into a kit (systems/world/wonder_mesh.gd) at a
## place in the world. at: the ground under its middle; yaw: turn round the vertical, 0 = its front looks to +z.
## They return what has to be solid as [Transform3D, size] boxes, to hand to place.solid_box().

const U := Vector3.UP
const WOOD := 9              # kit finishes (render/ornament.gdshader)
const FIELD_STONE := 21      # dry stone, as the paddies' walls (render/drystone.gdshaderinc)
const PAVING := 11
const TILES := 12
const COURSES := 13
const WORN := 17
const STRAW := 22
const OAK := Color("80503b")
const DARK_OAK := Color("5a3a34")
const PALE_WOOD := Color("b98a5c")
const PLASTER := Color("f2dfbc")
const SLATE_STONE := Color("a99c8c")
const THATCH := Color("c79a56")
const RED := Color("c8424a")
const CREAM := Color("fff0c8")
const INDIGO := Color("39507e")
const IRON := Color("393445")


static func basis(yaw: float) -> Basis:
	return Basis(U, yaw)


## A house of one room: stone footing down to `down` metres under the floor, timber frame with plaster, a door and
## windows on the front, a gabled roof (thatch or tiles) with deep eaves. size: x width, y wall height, z depth.
static func hut(k, at: Vector3, yaw: float, size := Vector3(6.0, 2.7, 4.6), roof := THATCH, tiles := false, down := 3.0) -> Array:
	var b := basis(yaw)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var y := size.y
	k.block(at + U * (0.16 - down * 0.5), Vector3(size.x + 0.7, down + 0.32, size.z + 0.7), SLATE_STONE, b, FIELD_STONE)
	k.block(at + U * (0.32 + y * 0.5), Vector3(size.x - 0.16, y, size.z - 0.16), PLASTER, b)
	var up := at + U * 0.32
	var n := maxi(2, roundi(size.x / 1.5))
	for s in [-1.0, 1.0]:
		for i in n + 1:
			var p := up + b * Vector3(lerpf(-hx, hx, float(i) / n), 0, s * hz)
			k.beam(p, p + U * y, 0.17, OAK, WOOD)
		for h in [0.09, y * 0.52, y]:
			k.beam(up + b * Vector3(-hx, h, s * hz), up + b * Vector3(hx, h, s * hz), 0.15, OAK, WOOD)
			k.beam(up + b * Vector3(s * hx, h, -hz), up + b * Vector3(s * hx, h, hz), 0.15, OAK, WOOD)
		k.beam(up + b * Vector3(s * hx, 0.1, -hz), up + b * Vector3(s * hx, y * 0.52, 0), 0.13, OAK, WOOD)
	# door and windows: dark reveals, panes that light up at dusk
	var dx := -hx + size.x * 0.27
	k.block(up + b * Vector3(dx, 1.0, hz + 0.02), Vector3(1.06, 2.0, 0.10), DARK_OAK, b, WOOD)
	k.block(up + b * Vector3(dx, 0.98, hz + 0.08), Vector3(0.90, 1.88, 0.05), INDIGO.lightened(0.08), b, WOOD)
	k.bead(up + b * Vector3(dx + 0.33, 0.95, hz + 0.14), 0.045, 0.05, Color("dfa855"), 4)
	for w in [[size.x * 0.22, hz, 0.0], [size.x * 0.22, -hz, PI], [0.0, hx, PI * 0.5], [0.0, -hx, -PI * 0.5]]:
		var f := b * basis(w[2])
		var c := up + b * (Vector3(w[0], y * 0.56, w[1]) if absf(w[2]) < 0.1 or absf(w[2]) > 3.0 else Vector3(w[1], y * 0.56, w[0]))
		k.block(c + f * Vector3(0, 0, 0.02), Vector3(1.24, 1.0, 0.10), DARK_OAK, f, WOOD)
		for i in 2:
			for j in 2:
				k.block(c + f * Vector3(-0.28 + 0.56 * i, -0.22 + 0.44 * j, 0.075), Vector3(0.49, 0.38, 0.02), Color("9fc3cf"), f, 10, 0.31)
		k.block(c + f * Vector3(0, -0.56, 0.12), Vector3(1.34, 0.08, 0.26), PALE_WOOD, f, WOOD)
	# the roof: two slopes with a thick edge, gables closed with boards
	var over := 0.75
	var rise := (hz + over) * (0.98 if not tiles else 0.78)
	var top := up + U * (y + 0.05)
	var thick := 0.34 if not tiles else 0.14
	for s in [-1.0, 1.0]:
		var e0 := top + b * Vector3(-hx - over, -over * rise / (hz + over), s * (hz + over))
		var e1 := top + b * Vector3(hx + over, -over * rise / (hz + over), s * (hz + over))
		var r0 := top + b * Vector3(-hx - over * 0.8, rise - over * rise / (hz + over), 0)
		var r1 := top + b * Vector3(hx + over * 0.8, rise - over * rise / (hz + over), 0)
		var t: Vector3 = U * thick
		if s > 0.0:
			k.face(e0 + t, e1 + t, r1 + t, r0 + t, roof, TILES if tiles else STRAW)
			k.face(e1, e0, r0, r1, roof.darkened(0.45))
			k.face(e0, e1, e1 + t, e0 + t, roof.darkened(0.18))
		else:
			k.face(e1 + t, e0 + t, r0 + t, r1 + t, roof, TILES if tiles else STRAW)
			k.face(e0, e1, r1, r0, roof.darkened(0.45))
			k.face(e1, e0, e0 + t, e1 + t, roof.darkened(0.18))
		var side := b * Vector3(s, 0, 0)
		for q in [-1.0, 1.0]:
			var lo := top + b * Vector3(s * (hx + over), -over * rise / (hz + over), q * (hz + over))
			var hi := top + b * Vector3(s * (hx + over * 0.8), rise - over * rise / (hz + over), 0)
			if q * s > 0.0:
				k.face(lo + t, lo, hi, hi + t, roof.darkened(0.22))
			else:
				k.face(lo, lo + t, hi + t, hi, roof.darkened(0.22))
		var g := top + side * (hx - 0.05)
		var a := g + b * Vector3(0, 0, hz * s)
		var c2 := g - b * Vector3(0, 0, hz * s)
		var tip := g + U * (hz * rise / (hz + over))
		k.face(a, c2, tip, tip, PLASTER.darkened(0.06))
		k.beam(g + b * Vector3(s * 0.06, 0.02, 0), tip + b * Vector3(s * 0.06, 0, 0), 0.14, OAK, WOOD)
	var ridge := rise - over * rise / (hz + over) + thick
	k.beam(top + b * Vector3(-hx - over * 0.86, ridge, 0), top + b * Vector3(hx + over * 0.86, ridge, 0), 0.30, roof.darkened(0.28))
	if not tiles:
		var ties := maxi(3, roundi(size.x))
		for i in ties:
			var x := lerpf(-hx, hx, (i + 0.5) / ties)
			for s in [-1.0, 1.0]:
				k.beam(top + b * Vector3(x, ridge + 0.17, -s * 0.1), top + b * Vector3(x, ridge - 0.46, s * 0.62), 0.09, OAK, WOOD)
	k.lamp(up + b * Vector3(dx + 0.95, 1.95, hz + 0.34), 0.62)
	k.beam(up + b * Vector3(dx + 0.95, 2.2, hz), up + b * Vector3(dx + 0.95, 2.2, hz + 0.4), 0.05, IRON)
	return [[Transform3D(b, at + U * (0.32 + y * 0.5)), Vector3(size.x, y + 0.6, size.z)],
		[Transform3D(b, at + U * (0.16 - down * 0.5)), Vector3(size.x + 0.7, down + 0.32, size.z + 0.7)]]


## A petal or a small blade of two triangles from `from` out to `tip`, `wide` across at its widest, its face towards `up`.
static func petal(k, from: Vector3, tip: Vector3, wide: float, col: Color, up := U) -> void:
	var d := tip - from
	var side := d.cross(up).normalized() * wide * 0.5
	var mid := from + d * 0.58 + up * wide * 0.16
	k.face(from, mid - side, tip, mid + side, col, k.GREEN)


## Four or five stone steps up to a door or a platform. out: the way they come down.
static func steps(k, top: Vector3, yaw: float, width: float, count: int, rise := 0.17, tread := 0.34) -> void:
	var b := basis(yaw)
	for i in count:
		k.block(top + b * Vector3(0, -rise * (i + 0.5) - 0.3, tread * (i + 0.5)), Vector3(width, rise + 0.6, tread), SLATE_STONE.lightened(0.05), b, WORN)


## A plain bench, long side along x, with a cushion or without.
static func bench(k, at: Vector3, yaw: float, long := 1.9, cushion := Color(0, 0, 0, 0)) -> Array:
	var b := basis(yaw)
	k.block(at + U * 0.43, Vector3(long, 0.07, 0.46), PALE_WOOD, b, WOOD)
	for s in [-1.0, 1.0]:
		for q in [-1.0, 1.0]:
			k.beam(at + b * Vector3(s * (long * 0.5 - 0.16), 0, q * 0.16), at + b * Vector3(s * (long * 0.5 - 0.20), 0.41, q * 0.14), 0.075, OAK, WOOD)
	k.beam(at + b * Vector3(-long * 0.5 + 0.18, 0.17, 0), at + b * Vector3(long * 0.5 - 0.18, 0.17, 0), 0.055, OAK, WOOD)
	if cushion.a > 0.0:
		k.block(at + U * 0.485, Vector3(long * 0.94, 0.045, 0.50), cushion, b)
		for q in [-1.0, 1.0]:
			k.block(at + b * Vector3(0, 0.40, q * 0.255), Vector3(long * 0.94, 0.15, 0.012), cushion.darkened(0.08), b)
	return [[Transform3D(b, at + U * 0.24), Vector3(long, 0.48, 0.48)]]


## A wide paper parasol on a pole: ribs, a pale ring, a scalloped hem.
static func parasol(k, at: Vector3, r := 1.7, h := 2.55, col := RED) -> Array:
	k.lathe(at, PackedVector2Array([Vector2(0.24, 0), Vector2(0.22, 0.14), Vector2(0.05, 0.2)]), SLATE_STONE, 10, WORN)
	k.beam(at, at + U * (h + 0.42), 0.065, DARK_OAK, WOOD)
	var n := 20
	var rings := [[0.03, 0.46], [0.42, 0.30], [0.66, 0.17], [0.76, 0.11], [1.0, -0.06]]
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		for j in rings.size() - 1:
			var c := CREAM if j == 2 else (col if i % 2 else col.lightened(0.06))
			var p0: Vector3 = at + U * (h + rings[j][1]) + k.radial(a0) * rings[j][0] * r
			var p1: Vector3 = at + U * (h + rings[j][1]) + k.radial(a1) * rings[j][0] * r
			var q0: Vector3 = at + U * (h + rings[j + 1][1]) + k.radial(a0) * rings[j + 1][0] * r
			var q1: Vector3 = at + U * (h + rings[j + 1][1]) + k.radial(a1) * rings[j + 1][0] * r
			k.face(q0, q1, p1, p0, c, 1, 0.0, 0.0)
		k.beam(at + U * (h - 0.32), at + U * (h + 0.10) + k.radial(a0) * r * 0.72, 0.018, PALE_WOOD)
	k.bead(at + U * (h + 0.5), 0.06, 0.10, Color("dfa855"), 4)
	return [[Transform3D(Basis(), at + U * h * 0.5), Vector3(0.2, h, 0.2)]]


## A low stone or timber post with a lamp on it, for paths.
static func path_lamp(k, at: Vector3, h := 1.05, stone := true) -> void:
	if stone:
		k.lathe(at, PackedVector2Array([Vector2(0.21, -0.4), Vector2(0.19, 0.12), Vector2(0.12, 0.17), Vector2(0.10, h - 0.12), Vector2(0.21, h), Vector2(0.21, h + 0.07), Vector2(0.01, h + 0.075)]), SLATE_STONE, 8, WORN)
		k.lamp(at + U * (h + 0.29), 0.92)
	else:
		k.beam(at - U * 0.4, at + U * (h + 0.6), 0.12, OAK, WOOD)
		k.beam(at + U * (h + 0.5), at + U * (h + 0.5) + Vector3(0.42, 0, 0), 0.07, OAK, WOOD)
		k.lamp(at + U * (h + 0.18) + Vector3(0.36, 0, 0), 0.8)


## A finger post; boards point along the given yaws.
static func signpost(k, at: Vector3, yaws: Array, h := 2.2) -> Array:
	k.beam(at - U * 0.4, at + U * h, 0.14, OAK, WOOD)
	k.bead(at + U * (h + 0.05), 0.11, 0.12, OAK.darkened(0.2))
	for i in yaws.size():
		var b := basis(yaws[i])
		var c: Vector3 = at + U * (h - 0.32 - 0.36 * i) + b * Vector3(0.08, 0, 0.42)
		k.block(c, Vector3(0.05, 0.25, 0.86), PALE_WOOD.lightened(0.1 if i % 2 else 0.0), b, WOOD)
		k.block(c + b * Vector3(0, 0, 0.50), Vector3(0.05, 0.176, 0.176), PALE_WOOD.lightened(0.1 if i % 2 else 0.0), b * Basis(Vector3.RIGHT, PI * 0.25), WOOD)
	return [[Transform3D(Basis(), at + U * h * 0.5), Vector3(0.2, h, 0.2)]]


## A flat boat, bow along +z.
static func punt(k, at: Vector3, yaw: float, long := 4.6, wide := 1.15, col := DARK_OAK) -> Array:
	var b := basis(yaw)
	var n := 7
	var last: Array = []
	for i in n + 1:
		var u := float(i) / n
		var z := lerpf(-long * 0.5, long * 0.5, u)
		var end := pow(absf(u * 2.0 - 1.0), 2.4)
		var hw := wide * 0.5 * (1.0 - 0.62 * end)
		var y0 := 0.02 + 0.34 * end
		var y1 := 0.40 + 0.26 * end
		var ring := [b * Vector3(-hw, y1, z), b * Vector3(-hw * 0.82, y0, z), b * Vector3(hw * 0.82, y0, z), b * Vector3(hw, y1, z)]
		if not last.is_empty():
			for q in 3:
				k.face(at + last[q], at + last[q + 1], at + ring[q + 1], at + ring[q], col.lightened(0.06 if q == 1 else 0.0), WOOD)
				var o := U * 0.05
				k.face(at + ring[q] + o, at + ring[q + 1] + o, at + last[q + 1] + o, at + last[q] + o, col.lightened(0.16), WOOD)
			for q in [0, 3]:
				k.beam(at + last[q], at + ring[q], 0.075, PALE_WOOD, WOOD)
		last = ring
	for u in [-0.22, 0.2]:
		k.block(at + b * Vector3(0, 0.36, long * u), Vector3(wide * 0.86, 0.05, 0.26), PALE_WOOD, b, WOOD)
	return [[Transform3D(b, at + U * 0.2), Vector3(wide * 0.9, 0.44, long * 0.86)]]


## A path of flat stones on the ground from point to point (xz), `ground` a Callable (x, z) -> y.
static func stones(k, way: Array, ground: Callable, gap := 1.15, size := 0.52) -> void:
	var i := 0
	for q in way.size() - 1:
		var a: Vector2 = way[q]
		var c: Vector2 = way[q + 1]
		var n := maxi(1, int(a.distance_to(c) / gap))
		for s in n:
			var p := a.lerp(c, float(s) / n)
			var side := (c - a).normalized().orthogonal() * (0.16 if i % 2 else -0.16)
			p += side + Vector2(k.jitter(-0.08, 0.08), k.jitter(-0.08, 0.08))
			var y: float = ground.call(p.x, p.y)
			var r: float = size * k.jitter(0.82, 1.14)
			k.lathe(Vector3(p.x, y - 0.12, p.y), PackedVector2Array([Vector2(r * 1.06, 0), Vector2(r, 0.155), Vector2(r * 0.86, 0.185), Vector2(0.01, 0.19)]),
				SLATE_STONE.lightened(k.jitter(-0.06, 0.10)), 7, WORN, Basis(U, k.jitter(0, TAU)).scaled(Vector3(1.0, 1.0, 0.78)))
			i += 1
