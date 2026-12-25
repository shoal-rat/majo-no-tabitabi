extends RefCounted
## Small shapes the regions share (docs/systems/regions.md): each writes into a kit (systems/world/wonder_mesh.gd) at a
## place in the world. at: the ground under its middle; yaw: turn round the vertical, 0 = its front looks to +z.
## They return what has to be solid as [Transform3D, size] boxes, to hand to place.solid_box().

const U := Vector3.UP
const WOOD := 9              # kit finishes (render/ornament.gdshader)
const FIELD_STONE := 30      # dry stone, as the paddies' walls (render/drystone.gdshaderinc)
const PAVING := 11
const TILES := 12
const COURSES := 13
const WORN := 17
const STRAW := 22
const PAINTED := 31           # a painted board under a roof, with a little light of its own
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
const DRIFT := Color("b7a996")          # wood the sea has had for years
const ROPE_PALE := Color("d9c39a")
const BRASS_KNOB := Color("dba955")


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
	roof_on(k, up + U * (y + 0.05), b, hx, hz, roof, tiles)
	var hang := minf(1.95, y - 0.62)                         # under the eaves of a low one too
	k.lamp(up + b * Vector3(dx + 0.95, hang, hz + 0.34), 0.62)
	k.beam(up + b * Vector3(dx + 0.95, hang + 0.25, hz), up + b * Vector3(dx + 0.95, hang + 0.25, hz + 0.4), 0.05, IRON)
	return [[Transform3D(b, at + U * (0.32 + y * 0.5)), Vector3(size.x, y + 0.6, size.z)],
		[Transform3D(b, at + U * (0.16 - down * 0.5)), Vector3(size.x + 0.7, down + 0.32, size.z + 0.7)]]


## A gabled roof over a frame of 2 hx by 2 hz, its eaves' line at top: two slopes with a thick edge, gables closed with
## boards or left open. Its height over top at the ridge comes back.
static func roof_on(k, top: Vector3, b: Basis, hx: float, hz: float, roof := THATCH, tiles := false, over := 0.75, gables := true) -> float:
	var rise := (hz + over) * (0.98 if not tiles else 0.78)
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
		if gables:
			k.face(a, c2, tip, tip, PLASTER.darkened(0.06))
		else:                                                # open to the wind: a tie and a strut
			k.beam(a, c2, 0.12, OAK, WOOD)
		k.beam(g + b * Vector3(s * 0.06, 0.02, 0), tip + b * Vector3(s * 0.06, 0, 0), 0.14, OAK, WOOD)
	var ridge := rise - over * rise / (hz + over) + thick
	k.beam(top + b * Vector3(-hx - over * 0.86, ridge, 0), top + b * Vector3(hx + over * 0.86, ridge, 0), 0.30, roof.darkened(0.28))
	if not tiles:
		var ties := maxi(3, roundi(hx * 2.0))
		for i in ties:
			var x := lerpf(-hx, hx, (i + 0.5) / ties)
			for s in [-1.0, 1.0]:
				k.beam(top + b * Vector3(x, ridge + 0.17, -s * 0.1), top + b * Vector3(x, ridge - 0.46, s * 0.62), 0.09, OAK, WOOD)
	return ridge


## A petal or a small blade of two triangles from `from` out to `tip`, `wide` across at its widest, its face towards `up`.
static func petal(k, from: Vector3, tip: Vector3, wide: float, col: Color, up := U) -> void:
	var d := tip - from
	var side := d.cross(up).normalized() * wide * 0.5
	var mid := from + d * 0.58 + up * wide * 0.16
	k.face(from, mid - side, tip, mid + side, col, k.GREEN)


## A blade of grass, rice or rush: two triangles from its foot along d, bent a little, dark at the foot and light at the tip.
## For what is sown by the thousand (a leaf of the kit has six).
static func blade(k, foot: Vector3, d: Vector3, wide: float, col: Color, facing := Vector3.BACK) -> void:
	var across := d.cross(facing).normalized()
	var n := across.cross(d).normalized()
	var i: int = k._p.size()
	var knee := foot + d * 0.45 + U * d.length() * 0.05
	k.point(foot, n, col.darkened(0.24), k.GREEN, 0.0)
	for s: float in [-1.0, 1.0]:
		k.point(knee + across * wide * s, (n + across * s * 0.5).normalized(), col.lightened(0.02), k.GREEN, 0.45)
	k.point(foot + d, n, col.lightened(0.17), k.GREEN, 0.82)
	k._tri.append_array(PackedInt32Array([i, i + 1, i + 2, i + 1, i + 3, i + 2]))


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


## Water led through split bamboo from one end to the other; off the lower end a thread of it falls. ground: where it is
## high, a forked stick holds it up.
static func flume(k, from: Vector3, to: Vector3, bamboo := Color("b9b65a"), fall := 0.6, ground := Callable()) -> void:
	var n := (to - from).normalized()
	var side := n.cross(U).normalized()
	var long := from.distance_to(to)
	for q in 7:                                              # the half pipe
		var a0 := lerpf(-1.25, 1.25, q / 7.0)
		var a1 := lerpf(-1.25, 1.25, (q + 1) / 7.0)
		var u0 := (side * sin(a0) - U * cos(a0)) * 0.075 + U * 0.02
		var u1 := (side * sin(a1) - U * cos(a1)) * 0.075 + U * 0.02
		for s in [0, 1]:
			var r0 := u0 * (1.16 if s else 1.0)
			var r1 := u1 * (1.16 if s else 1.0)
			var col := bamboo.darkened(0.04 * (q % 2)) if s else Color("e4dfa6")
			var c: Array = [from + r0, from + r1, to + r1, to + r0]
			var out := (u0 + u1 - U * 0.04) * (1.0 if s else -1.0)
			if ((c[1] - c[0]) as Vector3).cross(c[3] - c[0]).dot(out) > 0.0:
				k.face(c[0], c[1], c[2], c[3], col, WOOD)
			else:
				k.face(c[1], c[0], c[3], c[2], col, WOOD)
	for q in int(long / 0.9):
		k.hoop(from.lerp(to, (q + 0.5) / maxf(1.0, floorf(long / 0.9))), 0.084, 0.010, bamboo.darkened(0.22), k.axis_basis(n), 10, 0)
	k.beam(from + n * 0.02 - U * 0.005, to - n * 0.01 - U * 0.012, 0.012, Color("bfe9ea"), 0, 0.085)
	tube(k, PackedVector3Array([to - U * 0.02, to + n * 0.07 - U * 0.10, to + n * 0.11 - U * minf(0.26, fall * 0.5), to + n * 0.13 - U * fall]),
		PackedVector2Array([Vector2(0.040, 0.020), Vector2(0.032, 0.022), Vector2(0.026, 0.022), Vector2(0.024, 0.024)]), [Color("dff6f4")], 0, 7)
	if not ground.is_valid():
		return
	var prop := from.lerp(to, 0.72)
	var foot := Vector3(prop.x, float(ground.call(prop.x, prop.z)), prop.z)
	if prop.y - foot.y > 0.25:
		for s in [-1.0, 1.0]:
			k.beam(foot + side * s * 0.16 - U * 0.1, prop - U * 0.05 - side * s * 0.10 + U * 0.16, 0.035, OAK, WOOD)


## A low stone or timber post with a lamp on it, for paths.
static func path_lamp(k, at: Vector3, h := 1.05, stone := true) -> void:
	if stone:
		k.lathe(at, PackedVector2Array([Vector2(0.21, -0.4), Vector2(0.19, 0.12), Vector2(0.12, 0.17), Vector2(0.10, h - 0.12), Vector2(0.21, h), Vector2(0.21, h + 0.07), Vector2(0.01, h + 0.075)]), SLATE_STONE, 8, WORN)
		k.lamp(at + U * (h + 0.29), 0.92)
	else:
		k.beam(at - U * 0.4, at + U * (h + 0.6), 0.12, OAK, WOOD)
		k.beam(at + U * (h + 0.5), at + U * (h + 0.5) + Vector3(0.42, 0, 0), 0.07, OAK, WOOD)
		k.lamp(at + U * (h + 0.18) + Vector3(0.36, 0, 0), 0.8)


## A round floor of n planks along x, sawn off along its edge, over boards laid close: no water shines up through the joints.
## at: the middle of its top.
static func round_floor(k, at: Vector3, r: float, n: int, col: Color) -> void:
	k.lathe(at - U * 0.045, PackedVector2Array([Vector2(r - 0.03, 0.0), Vector2(0.01, 0.0)]), col.darkened(0.72), 28)
	var wide := 2.0 * r / n
	for i in n:
		var z0 := -r + wide * i + 0.009
		var z1 := z0 + wide - 0.018
		var x0 := sqrt(maxf(0.0, r * r - z0 * z0))
		var x1 := sqrt(maxf(0.0, r * r - z1 * z1))
		var p: Vector3 = at + U * k.jitter(-0.006, 0.006)
		var tone := col.darkened(k.jitter(0.0, 0.20))
		var first: int = k._p.size()
		k.face(p + Vector3(-x1, 0, z1), p + Vector3(x1, 0, z1), p + Vector3(x0, 0, z0), p + Vector3(-x0, 0, z0), tone, WOOD)
		for s in [-1.0, 1.0]:
			var z := z1 if s > 0.0 else z0
			var x := x1 if s > 0.0 else x0
			k.face(p + Vector3(-x * s, -0.04, z), p + Vector3(x * s, -0.04, z), p + Vector3(x * s, 0, z), p + Vector3(-x * s, 0, z), tone.darkened(0.2), WOOD)
		k.grain(first, p + Vector3(0, 0, (z0 + z1) * 0.5), Vector3.RIGHT)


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


## A small seagoing boat, bow along +z: a planked hull with a painted top strake, thwarts, a mast. sail: its colour (alpha 0:
## the mast alone, the sail rolled up along the yard). Everything is drawn round `at`, the middle of its keel.
static func skiff(k, at: Vector3, b: Basis, long := 5.4, wide := 1.75, col := CREAM, band := INDIGO, sail := Color(0, 0, 0, 0)) -> void:
	var n := 11
	var m := 5
	var high := wide * 0.46
	var last_out: Array = []
	var last_in: Array = []
	var rail := [PackedVector3Array(), PackedVector3Array()]
	for i in n + 1:
		var s := float(i) / n
		var half := wide * 0.5 * maxf(0.012, 1.0 - pow(absf(2.0 * s - 0.84) / 1.16, 2.5))
		var top := high * (0.86 + 0.62 * pow(absf(s - 0.40) / 0.60, 2.0))
		var keel := 0.34 * high * pow(clampf((s - 0.70) / 0.30, 0.0, 1.0), 2.0)
		var z := lerpf(-long * 0.5, long * 0.5, s) + 0.10 * long * pow(s, 6.0) * 0.4
		var out := []
		var inner := []
		for j in m + 1:
			var t := float(j) / m
			var x := half * pow(sin(t * PI * 0.5), 0.66)
			var y := lerpf(keel, top, pow(t, 1.25))
			out.append(Vector3(x, y, z))
			inner.append(Vector3(maxf(0.0, x - 0.045), y + 0.035 * (1.0 - t), z))
		for side in 2:
			rail[side].append(at + b * Vector3(out[m].x * (1.0 if side else -1.0), out[m].y + 0.02, out[m].z))
		if i:
			for j in m:
				var c := band if j == m - 1 else col.darkened(0.05 * (j % 2) + 0.05 * float(m - 1 - j) / m)
				for sx in [-1.0, 1.0]:
					var f := Vector3(sx, 1, 1)
					var a0: Vector3 = at + b * (last_out[j] * f)
					var a1: Vector3 = at + b * (last_out[j + 1] * f)
					var b0: Vector3 = at + b * (out[j] * f)
					var b1: Vector3 = at + b * (out[j + 1] * f)
					if sx > 0.0:
						k.face(b0, a0, a1, b1, c, WOOD)
					else:
						k.face(a0, b0, b1, a1, c, WOOD)
					a0 = at + b * (last_in[j] * f)
					a1 = at + b * (last_in[j + 1] * f)
					b0 = at + b * (inner[j] * f)
					b1 = at + b * (inner[j + 1] * f)
					if sx > 0.0:
						k.face(a0, b0, b1, a1, PALE_WOOD.darkened(0.04 * (j % 2)), WOOD)
					else:
						k.face(b0, a0, a1, b1, PALE_WOOD.darkened(0.04 * (j % 2)), WOOD)
		else:
			for j in m:                                       # the transom
				var y0: Vector3 = out[j]
				var y1: Vector3 = out[j + 1]
				k.face(at + b * Vector3(y0.x, y0.y, y0.z), at + b * Vector3(-y0.x, y0.y, y0.z), at + b * Vector3(-y1.x, y1.y, y1.z), at + b * Vector3(y1.x, y1.y, y1.z), band if j == m - 1 else col, WOOD)
		last_out = out
		last_in = inner
	for side in 2:
		k.cord(rail[side], 0.045, OAK, WOOD, 6)
	k.beam(at + b * Vector3(0, high * 0.30, long * 0.505), at + b * Vector3(0, high * 1.66, long * 0.545), 0.085, OAK, WOOD)       # the stem
	k.face(at + b * Vector3(-wide * 0.30, high * 0.26, -long * 0.40), at + b * Vector3(-wide * 0.24, high * 0.26, long * 0.24), at + b * Vector3(wide * 0.24, high * 0.26, long * 0.24), at + b * Vector3(wide * 0.30, high * 0.26, -long * 0.40), OAK, WOOD)
	for z in [-0.28, 0.0, 0.24]:
		k.block(at + b * Vector3(0, high * 0.70, long * z), Vector3(wide * (0.86 - absf(z) * 0.5), 0.05, 0.25), PALE_WOOD, b, WOOD)
	for x in [-1.0, 1.0]:                                     # the oars, shipped
		k.beam(at + b * Vector3(x * wide * 0.24, high * 0.80, -long * 0.36), at + b * Vector3(x * wide * 0.20, high * 0.86, long * 0.22), 0.05, PALE_WOOD, WOOD)
	var foot := Vector3(0, high * 0.3, long * 0.13)
	var head := Vector3(0, long * 0.80, long * 0.09)
	k.limb(at + b * foot, at + b * foot.lerp(head, 0.5), at + b * head, 0.060, 0.034, 7, OAK)
	k.bead(at + b * (head + Vector3(0, 0.05, 0)), 0.06, 0.07, BRASS_KNOB, WOOD)
	var y0 := Vector3(0.05, long * 0.52, long * 0.36)
	var y1 := Vector3(-0.05, long * 0.86, -long * 0.20)
	if sail.a <= 0.0:
		y0 = Vector3(0.05, high * 1.5, long * 0.42)
		y1 = Vector3(-0.02, high * 1.9, -long * 0.30)
		k.cord(PackedVector3Array([at + b * y0, at + b * (y0.lerp(y1, 0.3) + Vector3(0, 0.02, 0)), at + b * (y0.lerp(y1, 0.7) - Vector3(0, 0.02, 0)), at + b * y1]), 0.095, CREAM.darkened(0.10), 0, 7)
		for u in [0.2, 0.5, 0.8]:
			k.hoop(at + b * y0.lerp(y1, u), 0.10, 0.014, k.ROPE, b * Basis(Vector3.RIGHT, PI * 0.5), 8, WOOD)
		return
	k.beam(at + b * y0, at + b * y1, 0.055, OAK, WOOD)
	var tack := Vector3(0.0, high * 1.35, long * 0.34)
	var clew := Vector3(0.0, high * 1.55, -long * 0.30)
	var cols := 6
	var rows := 6
	var grid := []
	for j in rows + 1:
		for i in cols + 1:
			var u := float(i) / cols
			var v := float(j) / rows
			var p := tack.lerp(clew, u).lerp(y0.lerp(y1, u), v)
			p.x += wide * 0.30 * sin(PI * u) * sin(PI * (0.18 + 0.72 * v))
			grid.append(at + b * p)
	for j in rows:
		for i in cols:
			var q := j * (cols + 1) + i
			var c := sail.lerp(CREAM, 0.16 if j % 3 == 1 else 0.0)
			k.face(grid[q], grid[q + 1], grid[q + cols + 2], grid[q + cols + 1], c)
			var e: Vector3 = b.x * -0.012
			k.face(grid[q + 1] + e, grid[q] + e, grid[q + cols + 1] + e, grid[q + cols + 2] + e, c.darkened(0.05))


## A soft body along a line: at each point an oval ring (radii: across, upright). cols: one colour a ring or a single one.
## streak: how much its tone changes from side to side, all along (the fibres of old wood).
static func tube(k, path: PackedVector3Array, radii: PackedVector2Array, cols: Array, kind := WORN, sides := 10, streak := 0.0) -> void:
	var last := PackedVector3Array()
	var last_n := PackedVector3Array()
	for i in path.size():
		var d := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var x := U.cross(d)
		x = Vector3.RIGHT if x.length_squared() < 1e-4 else x.normalized()
		var y := d.cross(x)
		var ring := PackedVector3Array()
		var norm := PackedVector3Array()
		for q in sides:
			var a := TAU * q / sides
			ring.append(path[i] + x * cos(a) * radii[i].x + y * sin(a) * radii[i].y)
			norm.append((x * cos(a) / maxf(radii[i].x, 0.01) + y * sin(a) / maxf(radii[i].y, 0.01)).normalized())
		if i:
			var c0: Color = cols[mini(i - 1, cols.size() - 1)]
			var c1: Color = cols[mini(i, cols.size() - 1)]
			for q in sides:
				var r := (q + 1) % sides
				var f: int = k._p.size()
				var s0 := 1.0 - streak * (0.5 + 0.5 * sin(q * 2.4 + i * 0.21))
				var s1 := 1.0 - streak * (0.5 + 0.5 * sin(r * 2.4 + i * 0.21))
				k.point(last[q], last_n[q], Color(c0.r * s0, c0.g * s0, c0.b * s0), kind, 0.0)
				k.point(last[r], last_n[r], Color(c0.r * s1, c0.g * s1, c0.b * s1), kind, 0.0)
				k.point(ring[r], norm[r], Color(c1.r * s1, c1.g * s1, c1.b * s1), kind, 0.0)
				k.point(ring[q], norm[q], Color(c1.r * s0, c1.g * s0, c1.b * s0), kind, 0.0)
				k._tri.append_array(PackedInt32Array([f, f + 2, f + 1, f, f + 3, f + 2]))
		last = ring
		last_n = norm


## A net hung out to dry between two posts, `long` along x of b.
static func net(k, at: Vector3, b: Basis, long := 4.0, high := 1.9, col := Color("5f7f7c")) -> void:
	for x in [-0.5, 0.5]:
		k.beam(at + b * Vector3(long * x, -0.4, 0), at + b * Vector3(long * x, high + 0.12, 0), 0.10, DRIFT, WOOD)
	var cols := 13
	var rows := 7
	var at_ := func(i: int, j: int) -> Vector3:
		var u := float(i) / cols
		var v := float(j) / rows
		var sag := 4.0 * u * (1.0 - u)
		return at + b * Vector3(long * (u - 0.5), high - 0.22 * sag - v * (high - 0.42) * (0.90 + 0.10 * sag), 0.16 * sin(v * 2.6 + u * 5.0) * v)
	for i in cols + 1:
		for j in rows:
			var down: Vector3 = at_.call(i, j + 1)
			k.beam(at_.call(i, j), down, 0.018, col, 0)
			if i < cols and j > 0:
				k.beam(at_.call(i, j), at_.call(i + 1, j), 0.018, col, 0)
	var line := PackedVector3Array()
	for i in cols + 1:
		line.append(at_.call(i, 0))
	k.cord(line, 0.030, ROPE_PALE, WOOD, 5)
	for i in range(1, cols, 2):                               # cork floats along the head line
		k.bead(line[i], 0.075, 0.075, Color("d6803f") if i % 4 == 1 else CREAM, WORN)


## A trap for lobsters: a wicker drum on its side.
static func pot(k, at: Vector3, yaw: float, size := 1.0) -> void:
	var b := basis(yaw)
	for i in 7:
		var a := PI * i / 6.0
		var p := Vector3(cos(a) * 0.30, sin(a) * 0.34, 0) * size
		k.beam(at + b * (p + Vector3(0, 0.02, -0.40 * size)), at + b * (p + Vector3(0, 0.02, 0.40 * size)), 0.022, PALE_WOOD, STRAW)
	for z in [-0.40, -0.14, 0.14, 0.40]:
		var bow := PackedVector3Array()
		for i in 9:
			var a := PI * i / 8.0
			bow.append(at + b * Vector3(cos(a) * 0.31 * size, sin(a) * 0.35 * size + 0.02, z * size))
		k.cord(bow, 0.020, OAK, STRAW, 4)
	k.block(at + b * Vector3(0, 0.02, 0), Vector3(0.66, 0.035, 0.84) * size, OAK, b, WOOD)


## Planks on short piles from point to point (each at the height of the walk). Returns the boxes she walks on.
static func walkway(k, way: PackedVector3Array, wide := 1.3, rope := false, foot := 1.6) -> Array:
	var out := []
	for q in way.size() - 1:
		var a := way[q]
		var c := way[q + 1]
		var d := (c - a).normalized()
		var x := U.cross(d).normalized()
		var b := Basis(x, d.cross(x), d)
		var long := a.distance_to(c)
		var n := maxi(1, int(long / 0.27))
		for i in n:
			var p := a.lerp(c, (i + 0.5) / n)
			k.block(p + U * k.jitter(-0.008, 0.008), Vector3(wide + k.jitter(-0.05, 0.12), 0.045, 0.235), DRIFT.darkened(k.jitter(0.0, 0.22)), b.rotated(U, k.jitter(-0.02, 0.02)), WOOD)
		for s in [-0.36, 0.36]:
			k.beam(a + x * wide * s - U * 0.09, c + x * wide * s - U * 0.09, 0.11, DRIFT.darkened(0.28), WOOD)
		var piles := maxi(1, int(long / 2.2))
		for i in piles + 1:
			var p := a.lerp(c, float(i) / piles)
			for s in [-0.5, 0.5]:
				var up: float = 0.62 if rope else 0.10
				k.beam(p + x * wide * s - U * foot, p + x * wide * s + U * (up + k.jitter(-0.05, 0.08)), 0.115, DRIFT.darkened(0.20), WOOD)
			if rope and i < piles:
				var e := a.lerp(c, float(i + 1) / piles)
				for s in [-0.5, 0.5]:
					k.swag(p + x * wide * s + U * 0.56, e + x * wide * s + U * 0.56, 0.10, 0.022, ROPE_PALE)
		out.append([Transform3D(b, (a + c) * 0.5 - U * 0.05), Vector3(wide, 0.14, long + 0.1)])
	return out


## Creatures of the tide line, each a hand's breadth or two; s scales.
static func anemone(k, p: Vector3, s: float, col: Color) -> void:
	k.lathe(p, PackedVector2Array([Vector2(0.070, -0.02), Vector2(0.052, 0.03), Vector2(0.060, 0.075), Vector2(0.004, 0.080)]) if s == 1.0 else _scaled([Vector2(0.070, -0.02), Vector2(0.052, 0.03), Vector2(0.060, 0.075), Vector2(0.004, 0.080)], s), col.darkened(0.22), 9, WORN)
	for i in 16:
		var a := TAU * i / 16.0
		var d := Vector3(cos(a), 0, sin(a))
		var long := (0.105 if i % 2 else 0.080) * s
		var foot := p + d * 0.038 * s + U * 0.076 * s
		k.cord(PackedVector3Array([foot, foot + d * long * 0.45 + U * long * 0.62, foot + d * long + U * long * (0.55 if i % 2 else 0.85)]), 0.0085 * s, col.lightened(0.10 * (i % 2)), 1, 4)


static func _scaled(list: Array, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v: Vector2 in list:
		out.append(v * s)
	return out


static func starfish(k, p: Vector3, b: Basis, s: float, col: Color) -> void:
	for i in 5:
		var a := TAU * i / 5.0 + 0.2
		var d := b * Vector3(cos(a), 0, sin(a))
		var across := b * Vector3(-sin(a), 0, cos(a))
		var bend := 0.18 * sin(i * 2.4)
		var path := PackedVector3Array()
		var wide := PackedVector2Array()
		for j in 5:
			var u := j / 4.0
			path.append(p + (d * u * 0.17 + across * bend * u * u * 0.10 + b.y * 0.018 * (1.0 - u * 0.5)) * s)
			wide.append(Vector2(lerpf(0.044, 0.010, u), lerpf(0.026, 0.007, u)) * s)
		tube(k, path, wide, [col, col.lightened(0.05), col, col.lightened(0.08), col.darkened(0.06)], WORN, 7)
		for j in 4:
			k.bead(p + (d * (0.035 + 0.032 * j) + b.y * (0.040 - 0.006 * j)) * s, 0.0065 * s, 0.006 * s, CREAM, WORN)


static func crab(k, p: Vector3, yaw: float, s: float, col: Color) -> void:
	var b := basis(yaw)
	k.lathe(p + U * 0.045 * s, _scaled([Vector2(0.004, -0.028), Vector2(0.062, -0.012), Vector2(0.074, 0.008), Vector2(0.050, 0.032), Vector2(0.004, 0.038)], s), col, 10, WORN, b.scaled_local(Vector3(1.12, 1.0, 0.84)))
	for x in [-1.0, 1.0]:
		for i in 4:
			var z := -0.045 + 0.028 * i
			k.cord(PackedVector3Array([p + b * Vector3(x * 0.06, 0.045, z) * s, p + b * Vector3(x * 0.125, 0.075, z * 1.7) * s, p + b * Vector3(x * 0.170, 0.002, z * 2.3) * s]), 0.0075 * s, col.darkened(0.10), WORN, 4)
		k.cord(PackedVector3Array([p + b * Vector3(x * 0.055, 0.05, 0.05) * s, p + b * Vector3(x * 0.095, 0.06, 0.10) * s, p + b * Vector3(x * 0.060, 0.062, 0.145) * s]), 0.012 * s, col, WORN, 5)
		k.lathe(p + b * Vector3(x * 0.052, 0.062, 0.150) * s, _scaled([Vector2(0.004, -0.024), Vector2(0.024, 0.0), Vector2(0.018, 0.026), Vector2(0.003, 0.052)], s), col.lightened(0.10), 7, WORN, b * Basis(Vector3.RIGHT, 1.35))
		k.beam(p + b * Vector3(x * 0.020, 0.06, 0.055) * s, p + b * Vector3(x * 0.024, 0.088, 0.066) * s, 0.006 * s, col.darkened(0.2), 0)
		k.bead(p + b * Vector3(x * 0.024, 0.092, 0.066) * s, 0.009 * s, 0.009 * s, Color("1d1a22"), 4)


## A turret shell standing on its lip, big enough to live in.
static func turret(k, p: Vector3, b: Basis, s: float, col: Color) -> void:
	var prof := []
	for i in 6:
		var u := i / 6.0
		var r := lerpf(0.075, 0.012, pow(u, 0.8))
		prof.append(Vector2(r * 0.86, u * 0.19))
		prof.append(Vector2(r, u * 0.19 + 0.012))
	prof.append(Vector2(0.002, 0.205))
	k.lathe(p, _scaled(prof, s), col, 12, WORN, b)
	k.lathe(p + b * Vector3(0.03, 0.01, 0.045) * s, _scaled([Vector2(0.052, 0.0), Vector2(0.040, 0.020), Vector2(0.004, 0.012)], s), col.lightened(0.25), 10, WORN, b * Basis(Vector3.RIGHT, 1.25))


static var _balls := {}


## What the pieces share is made once, before any worker builds with it (regions.gd).
static func warm() -> void:
	for level in 4:
		_ball(level)
	_lumps()


## A sphere of triangles: [unit points, indices].
static func _ball(level: int) -> Array:
	if _balls.has(level):
		return _balls[level]
	var g := (1.0 + sqrt(5.0)) * 0.5
	var v: Array[Vector3] = []
	for q in [[-1, g, 0], [1, g, 0], [-1, -g, 0], [1, -g, 0], [0, -1, g], [0, 1, g], [0, -1, -g], [0, 1, -g], [g, 0, -1], [g, 0, 1], [-g, 0, -1], [-g, 0, 1]]:
		v.append(Vector3(q[0], q[1], q[2]).normalized())
	var t := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for l in level:
		var mid := {}
		var next := PackedInt32Array()
		for i in range(0, t.size(), 3):
			var m := []
			for e in 3:
				var a := t[i + e]
				var b := t[i + (e + 1) % 3]
				var key := mini(a, b) * 100000 + maxi(a, b)
				if not mid.has(key):
					mid[key] = v.size()
					v.append((v[a] + v[b]).normalized())
				m.append(mid[key])
			next.append_array(PackedInt32Array([t[i], m[0], m[2], t[i + 1], m[1], m[0], t[i + 2], m[2], m[1], m[0], m[1], m[2]]))
		t = next
	var out := PackedVector3Array(v)
	_balls[level] = [out, t]
	return _balls[level]


## A slab laid for a step, hewn with few strokes: straight in front, blunt at both ends, its upper edge worn round by feet.
static func tread(k, half: Vector3, col: Color, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rings := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for q: Vector2 in [Vector2(-1.0, -0.62), Vector2(-0.88, -1.0), Vector2(-0.32, -0.93), Vector2(0.30, -1.0), Vector2(0.91, -0.92), Vector2(1.0, -0.40),
			Vector2(0.96, 0.60), Vector2(0.84, 1.0), Vector2(0.24, 0.94), Vector2(-0.40, 1.0), Vector2(-0.93, 0.90), Vector2(-0.98, 0.25)]:
		var r := Vector3(q.x * half.x, 0, q.y * half.z) * rng.randf_range(0.95, 1.05)
		rings[0].append(r * 1.03 + U * -half.y)
		rings[1].append(r + U * half.y * rng.randf_range(0.42, 0.62))
		rings[2].append(r * Vector3(0.955, 1.0, 0.87) + U * half.y * rng.randf_range(0.88, 1.0))
	var many: int = rings[0].size()
	for i in many:
		var j := (i + 1) % many
		var shade := rng.randf_range(0.94, 1.06)
		k.face(rings[0][j], rings[0][i], rings[1][i], rings[1][j], (col * shade).darkened(0.20), WORN)
		k.face(rings[1][j], rings[1][i], rings[2][i], rings[2][j], (col * shade).lightened(0.07), WORN)
		var f: int = k._p.size()
		for v: Vector3 in [U * half.y * 0.93, rings[2][i], rings[2][j]]:
			k.point(v, U, col.lightened(0.02), WORN, 0.0)
		k._tri.append_array(PackedInt32Array([f, f + 1, f + 2]))


## A boulder: a ball cut by a dozen planes, flat worn faces with crisp edges. half: its half axes. Below the height `wet`
## it is dark, with weed on it. Returns its triangles in world space, for a solid.
static func crag(k, at: Vector3, half: Vector3, yaw: float, col: Color, seed: int, wet := -1000.0, fine := 2) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7919 + 13
	var ball := _ball(fine)
	var v: PackedVector3Array = ball[0].duplicate()
	var cuts := []
	for i in 13:
		var a := i * 2.39996 + rng.randf() * 0.7
		var y := clampf(1.0 - 2.0 * (i + 0.5) / 13.0 + rng.randf_range(-0.12, 0.12), -1.0, 1.0)
		var r := sqrt(1.0 - y * y)
		cuts.append([Vector3(cos(a) * r, y, sin(a) * r), rng.randf_range(0.66, 0.86)])
	var b := Basis(U, yaw)
	for i in v.size():
		var p := v[i]
		for c: Array in cuts:
			var over: float = p.dot(c[0]) - float(c[1])
			if over > 0.0:
				p -= c[0] * over
		v[i] = at + b * (p * half)
	var t: PackedInt32Array = ball[1]
	var out := PackedVector3Array()
	for i in range(0, t.size(), 3):
		var p := v[t[i]]
		var q := v[t[i + 1]]
		var r := v[t[i + 2]]
		var n := (q - p).cross(r - p)
		if n.length_squared() < 1e-10:
			continue
		n = n.normalized()
		if n.dot((p + q + r) / 3.0 - at) < 0.0:
			n = -n
			var s := q
			q = r
			r = s
		var mid := (p + q + r) / 3.0
		var shade := 0.90 + 0.16 * n.y + 0.05 * sin(n.x * 17.0 + n.z * 11.0 + seed)
		var c := Color(col.r * shade, col.g * shade, col.b * shade)
		var damp := smoothstep(wet + 0.45, wet - 0.25, mid.y)
		if damp > 0.0:
			c = c.lerp(Color("4c5148") if n.y < 0.35 else Color("56663a"), damp * 0.78)
		var f: int = k._p.size()
		for w: Vector3 in [p, q, r]:
			k.point(w, n, c, WORN, 0.0)
		k._tri.append_array(PackedInt32Array([f, f + 2, f + 1]))
		out.append_array(PackedVector3Array([p, q, r]))
	return out


## A trunk the sea has thrown up, silver and smooth, from a to b; with its root plate at a, stubs of branches along it.
static func drift(k, a: Vector3, b: Vector3, r: float, seed: int, roots := true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var d := (b - a).normalized()
	var x := U.cross(d).normalized()
	var y := d.cross(x)
	var long := a.distance_to(b)
	var n := 11
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	var cols := []
	var s0 := rng.randf() * TAU
	for i in n:
		var u := float(i) / (n - 1)
		path.append(a.lerp(b, u) + x * sin(u * 3.1 + s0) * r * 0.45 + y * sin(u * 2.3 + s0 * 1.7) * r * 0.20)
		var w := r * lerpf(1.0, 0.52, pow(u, 1.3)) * rng.randf_range(0.95, 1.05)
		radii.append(Vector2(w, w * 0.96))
		cols.append(DRIFT.darkened(rng.randf_range(0.0, 0.08)).lerp(Color("cdc6bd"), 0.25 + rng.randf() * 0.35))
	tube(k, path, radii, cols, BASE_, 16, 0.17)
	for i in 7:                                              # long cracks the drying has opened
		var t := rng.randf() * TAU
		var u0 := rng.randf_range(0.02, 0.62)
		var u1 := u0 + rng.randf_range(0.14, 0.34)
		var last := Vector3.INF
		var was := 0.0
		for j in 7:
			var u := lerpf(u0, u1, j / 6.0) * (n - 1)
			var c := path[int(u)].lerp(path[mini(int(u) + 1, n - 1)], u - int(u))
			var w := radii[int(u)].lerp(radii[mini(int(u) + 1, n - 1)], u - int(u)).x * 1.004
			var o := x * cos(t + 0.05 * sin(j * 1.9)) + y * sin(t + 0.05 * sin(j * 1.9))
			var e := c + o * w
			var wide := r * 0.045 * sin(PI * j / 6.0)
			var f := d.cross(o)
			if last != Vector3.INF:
				var tint := DRIFT.darkened(0.52)
				k.face(last - f * was, last + f * was, e + f * wide, e - f * wide, tint, BASE_)
				k.face(e - f * wide, e + f * wide, last + f * was, last - f * was, tint, BASE_)
			last = e
			was = wide
	for e in 2:                                              # its two ends: rings of pale heartwood
		var c := path[0] if e == 0 else path[n - 1]
		var w := radii[0].x if e == 0 else radii[n - 1].x
		var out_ := -d if e == 0 else d
		var f := Basis(x, out_, x.cross(out_))
		k.lathe(c, PackedVector2Array([Vector2(w, -0.02), Vector2(w * 0.72, 0.05), Vector2(w * 0.34, 0.02), Vector2(0.004, 0.06)]), DRIFT.lightened(0.10), 14, BASE_, f)
	for i in 5:
		var u := rng.randf_range(0.30, 0.94)
		var at := a.lerp(b, u)
		var w := r * lerpf(1.0, 0.52, pow(u, 1.3))
		var t := rng.randf() * TAU
		var o := (x * cos(t) + y * absf(sin(t))).normalized()
		var reach := w * rng.randf_range(1.5, 3.6)
		k.limb(at + o * w * 0.7, at + o * reach * 0.8 + d * reach * 0.25, at + o * reach + d * reach * 0.7, w * 0.26, w * 0.09, 6, DRIFT.darkened(0.06))
	if roots:
		var m := 11
		for i in m:
			var t := TAU * i / m + rng.randf_range(-0.2, 0.2)
			var o := x * cos(t) + y * sin(t)
			var reach := r * rng.randf_range(1.9, 3.3)
			var foot := a + d * r * 0.5
			var knee := a - d * r * rng.randf_range(0.2, 0.5) + o * reach * 0.62
			var tip := a - d * r * rng.randf_range(-0.6, 0.5) + o * reach + U * rng.randf_range(-0.2, 0.3) * r
			k.limb(foot + o * r * 0.35, knee, tip, r * 0.34, r * 0.07, 7, DRIFT.darkened(rng.randf_range(0.0, 0.14)))
			if i % 2:
				k.limb(knee, knee + (o * 0.7 + x * 0.5) * reach * 0.28, knee + (o + x * 0.9 - d * 0.4) * reach * 0.42, r * 0.14, r * 0.04, 5, DRIFT.darkened(0.05))


## A rock basin with sea water left in it: a bowl of radius ~r in a rough rim. Returns [water level, its triangles, the
## radius a round sheet of water may have without coming out anywhere]. sinter: a warm spring has built it, pale, and outside it
## goes down in three scalloped steps.
static func basin(k, at: Vector3, r: float, seed: int, high := 0.36, ground := Callable(), sinter := false) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var ph := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var ts := [0.0, 0.16, 0.30, 0.42, 0.52, 0.60, 0.67, 0.74, 0.82, 0.90, 1.02, 1.22]
	var hs := [-0.46, -0.45, -0.38, -0.25, -0.09, 0.05, 0.13, 0.16, 0.12, 0.00, -0.26, -0.80]
	var cols := [Color("f0dcc0"), Color("eed6bc"), Color("ebc4b2"), Color("e3a6a4"), Color("cfa09c"), Color("b3aa9c"), Color("b7b0a2"), Color("c2bbab"), Color("beb6a5"), Color("b2a995"), Color("b5a98f"), Color("cbb893")]
	var steps := {}                                         # rings that stand over each other share their scallops
	if sinter:
		ts = [0.0, 0.16, 0.30, 0.42, 0.52, 0.60, 0.67, 0.73, 0.775, 0.79, 0.88, 0.90, 1.01, 1.03, 1.22]
		hs = [-0.46, -0.45, -0.38, -0.25, -0.09, 0.05, 0.13, 0.16, 0.13, -0.01, -0.03, -0.18, -0.20, -0.36, -0.80]
		cols = [Color("dfe9dd"), Color("e2e9da"), Color("e9e8d4"), Color("eee4cc"), Color("efe0c4"), Color("f3e8d2"), Color("f8f0de"), Color("fbf4e4"), Color("f6ecd6"), Color("dcc39c"), Color("f1e4c9"), Color("d6b98e"), Color("eaddc0"), Color("cbb189"), Color("b9a585")]
		steps = {8: 0, 9: 0, 10: 1, 11: 1, 12: 2, 13: 2}
	var n := 44 if not sinter else 66
	var deep := clampf(r / 1.7, 0.75, 1.3)
	var pts := []
	for j in ts.size():
		var ring := PackedVector3Array()
		var free := 1.0 if j < 8 else 2.4 if not sinter else 1.0 + 0.2 * (j - 8)      # the outer foot is more ragged than the rim
		for i in n:
			var a := TAU * i / n
			var out_: float = 1.0 + free * (0.050 * sin(a * 2.0 + ph[0]) + 0.030 * sin(a * 3.0 + ph[1])) + 0.022 * sin(a * 5.0 + ph[2]) * free
			var up: float = float(hs[j]) * (deep if j < 5 else 1.0)
			if steps.has(j):
				out_ += 0.030 * absf(sin(a * (5.5 + steps[j]) + ph[steps[j]])) - 0.012
				up += 0.030 * sin(a * 3.0 + ph[3] + steps[j])
			elif j >= 6 and j <= 10:
				up += (0.05 * sin(a * 4.0 + ph[3] + j * 0.5) + 0.035 * sin(a * 9.0 + ph[1] + j * 1.7)) * (0.4 if sinter else 1.0)
			ring.append(at + Vector3(cos(a), 0, sin(a)) * r * float(ts[j]) * out_ + U * (high + up))
			if j == ts.size() - 1 and ground.is_valid():     # on a slope its foot goes down to where the ground is
				ring[i].y = minf(ring[i].y, float(ground.call(ring[i].x, ring[i].z)) - 0.30)
		pts.append(ring)
	var faces := PackedVector3Array()
	var first: int = k._p.size()
	for j in ts.size():
		for i in n:
			var down: Vector3 = pts[maxi(j - 1, 0)][i]
			var next: Vector3 = pts[mini(j + 1, ts.size() - 1)][i]
			var nn := (pts[j][(i + 1) % n] - pts[j][(i + n - 1) % n] as Vector3).cross(next - down)
			nn = U if nn.length_squared() < 1e-9 else nn.normalized()
			if nn.y < 0.0:
				nn = -nn
			var ang := TAU * i / n
			var weed := smoothstep(0.35, 0.8, sin(ang * 3.0 + ph[0]) * 0.6 + sin(ang * 7.0 + ph[2]) * 0.4) if j >= 5 and j <= 10 else 0.0
			var c: Color = cols[j].lerp(Color("8a9a4a"), weed * 0.62) if not sinter else cols[j].lerp(Color("d99a55"), weed * 0.45)
			var tone := 0.96 + 0.07 * sin(ang * 6.0 + j * 2.1 + ph[1])
			k.point(pts[j][i], nn, Color(c.r * tone, c.g * tone, c.b * tone), WORN, 1.0 if sinter else 0.0)
			if j:
				var q := (i + 1) % n
				var a0 := first + (j - 1) * n + i
				var b0 := first + (j - 1) * n + q
				var c0 := first + j * n + q
				var d0 := first + j * n + i
				k._tri.append_array(PackedInt32Array([a0, c0, b0, a0, d0, c0]))
				faces.append_array(PackedVector3Array([pts[j - 1][i], pts[j - 1][q], pts[j][q], pts[j - 1][i], pts[j][q], pts[j][i]]))
	return [at.y + high + 0.005, faces, r * 0.665]


static func urchin(k, p: Vector3, s: float, col := Color("5b3a63")) -> void:
	k.bead(p + U * 0.03 * s, 0.05 * s, 0.05 * s, col.darkened(0.2), WORN)
	for i in 30:
		var y := 1.0 - 1.25 * (i + 0.5) / 30.0
		var a := i * 2.39996
		var d := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		k.beam(p + U * 0.03 * s + d * 0.035 * s, p + U * 0.03 * s + d * 0.115 * s, 0.006 * s, col.lightened(0.10 * (i % 2)), BASE_)


const BASE_ := 0


## A small fish, nose along +z.
static func fish(k, p: Vector3, b: Basis, s: float, col: Color, stripe: Color) -> void:
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	var cols := []
	for i in 7:
		var u := i / 6.0
		path.append(p + b * Vector3(0, 0, lerpf(0.09, -0.07, u)) * s)
		var w := sin(PI * clampf(u * 0.86 + 0.07, 0.0, 1.0))
		radii.append(Vector2(0.018 * w + 0.002, 0.034 * w + 0.003) * s)
		cols.append(stripe if i == 2 or i == 4 else col)
	tube(k, path, radii, cols, WORN, 8)
	k.face(p + b * Vector3(0, 0, -0.065) * s, p + b * Vector3(0, 0.040, -0.115) * s, p + b * Vector3(0, 0.0, -0.095) * s, p + b * Vector3(0, -0.040, -0.115) * s, col.lightened(0.1))
	k.face(p + b * Vector3(0, 0.030, 0.03) * s, p + b * Vector3(0, 0.055, -0.01) * s, p + b * Vector3(0, 0.040, -0.04) * s, p + b * Vector3(0, 0.022, -0.03) * s, col.lightened(0.14))


## A frog sitting up, looking along +z of its yaw; s 1 is a hand and a half high. Where its throat's sac hangs comes back.
static func frog(k, p: Vector3, yaw: float, s: float, col: Color) -> Vector3:
	var b := basis(yaw)
	var at := func(x: float, y: float, z: float) -> Vector3: return p + b * Vector3(x, y, z) * s
	var pale := col.lerp(Color("f2e7b8"), 0.62)
	var body := PackedVector3Array([at.call(0, 0.09, -0.21), at.call(0, 0.13, -0.15), at.call(0, 0.17, -0.05), at.call(0, 0.215, 0.05), at.call(0, 0.245, 0.13), at.call(0, 0.235, 0.20), at.call(0, 0.222, 0.235)])
	tube(k, body, PackedVector2Array([Vector2(0.02, 0.02) * s, Vector2(0.105, 0.075) * s, Vector2(0.150, 0.115) * s, Vector2(0.142, 0.110) * s, Vector2(0.122, 0.078) * s, Vector2(0.075, 0.045) * s, Vector2(0.01, 0.01) * s]),
		[col.darkened(0.12), col, col, col.lightened(0.05), col.lightened(0.08), col.lightened(0.05), col], 0, 10)
	k.bead(at.call(0, 0.135, 0.095), 0.105 * s, 0.10 * s, pale)
	for side in [-1.0, 1.0]:
		k.bead(at.call(side * 0.078, 0.315, 0.118), 0.047 * s, 0.050 * s, col.lightened(0.05))
		k.bead(at.call(side * 0.090, 0.322, 0.142), 0.036 * s, 0.037 * s, Color("e8b53c"))
		k.bead(at.call(side * 0.099, 0.322, 0.166), 0.019 * s, 0.014 * s, Color("1b1512"))
		tube(k, PackedVector3Array([at.call(side * 0.10, 0.12, -0.12), at.call(side * 0.19, 0.155, -0.02), at.call(side * 0.215, 0.165, 0.055)]),
			PackedVector2Array([Vector2(0.062, 0.055) * s, Vector2(0.052, 0.050) * s, Vector2(0.024, 0.024) * s]), [col.darkened(0.06)], 0, 7)
		tube(k, PackedVector3Array([at.call(side * 0.215, 0.155, 0.055), at.call(side * 0.185, 0.07, -0.06), at.call(side * 0.175, 0.025, -0.10)]),
			PackedVector2Array([Vector2(0.026, 0.026) * s, Vector2(0.027, 0.027) * s, Vector2(0.017, 0.017) * s]), [col.darkened(0.10)], 0, 6)
		k.limb(at.call(side * 0.112, 0.175, 0.085), at.call(side * 0.150, 0.085, 0.120), at.call(side * 0.128, 0.012, 0.150), 0.030 * s, 0.017 * s, 6, col.darkened(0.04))
		for q in 3:                                          # toes
			var a: float = side * (0.25 + 0.42 * (q - 1))
			k.beam(at.call(side * 0.175, 0.012, -0.09), at.call(side * 0.175 + sin(a) * 0.13, 0.008, -0.09 + cos(a) * 0.15), 0.018 * s, col.darkened(0.08))
			k.beam(at.call(side * 0.128, 0.012, 0.150), at.call(side * 0.128 + sin(a) * 0.055, 0.007, 0.150 + cos(a) * 0.06), 0.013 * s, col.darkened(0.08))
	var lip := PackedVector3Array()
	for q in 7:
		var x := lerpf(-0.098, 0.098, q / 6.0)
		lip.append(at.call(x, 0.226 - 0.5 * x * x, 0.226 - 6.2 * x * x))
	k.cord(lip, 0.0055 * s, col.darkened(0.42), 0, 4)
	return at.call(0, 0.150, 0.175)


## One triangle, seen from the side its corners run counter-clockwise on. v: UV.y of each corner (how far cloth swings).
static func tri(k, a: Vector3, b: Vector3, c: Vector3, col: Color, kind := BASE_, va := 0.0, vb := 0.0, vc := 0.0) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	var f: int = k._p.size()
	k.point(a, n, col, kind, va)
	k.point(b, n, col, kind, vb)
	k.point(c, n, col, kind, vc)
	k._tri.append_array(PackedInt32Array([f, f + 2, f + 1]))


## A flat piece of paper or cloth in a frame's x and y, seen from both sides. outline: star-shaped round its middle.
## bow: the wings bend back by bow × x².
static func sheet(k, outline: PackedVector2Array, xf: Transform3D, col: Color, kind := PAINTED, bow := 0.0) -> void:
	var c := Vector2.ZERO
	for p in outline:
		c += p / outline.size()
	var mid := xf * Vector3(c.x, c.y, -bow * c.x * c.x)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var pa := xf * Vector3(a.x, a.y, -bow * a.x * a.x)
		var pb := xf * Vector3(b.x, b.y, -bow * b.x * b.x)
		tri(k, mid, pa, pb, col, kind)
		tri(k, mid, pb, pa, col, kind)


static func oval(centre: Vector2, rx: float, ry: float, n := 16, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(centre + Vector2(cos(TAU * i / n) * rx, sin(TAU * i / n) * ry).rotated(turn))
	return out


static func mirrored(outline: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(outline.size() - 1, -1, -1):
		out.append(Vector2(-outline[i].x, outline[i].y))
	return out


## A ribbon hanging from a along down, seen from both sides, swinging more the farther it hangs (finish 1).
static func ribbon(k, a: Vector3, down: Vector3, across: Vector3, long: float, wide: float, col: Color, loose := 1.2) -> void:
	var n := 7
	for i in n:
		var t0 := float(i) / n
		var t1 := float(i + 1) / n
		var p0 := a + down * long * t0
		var p1 := a + down * long * t1
		var w0 := across * wide * 0.5 * (1.0 - 0.35 * t0)
		var w1 := across * wide * 0.5 * (1.0 - 0.35 * t1)
		var c := col.darkened(0.06 * (i % 2))
		k.face(p0 - w0, p0 + w0, p1 + w1, p1 - w1, c, 1, t0 * loose, t1 * loose)
		k.face(p0 + w0, p0 - w0, p1 - w1, p1 + w1, c, 1, t0 * loose, t1 * loose)


## A harvest basket with a hoop to carry it by.
static func basket(k, at: Vector3, yaw: float, size := 1.0) -> void:
	var b := basis(yaw)
	k.lathe(at, _scaled([Vector2(0.004, 0.02), Vector2(0.19, 0.0), Vector2(0.25, 0.13), Vector2(0.285, 0.27), Vector2(0.300, 0.285), Vector2(0.285, 0.30), Vector2(0.262, 0.27), Vector2(0.22, 0.12), Vector2(0.004, 0.09)], size),
			THATCH, 14, STRAW, b)
	var bow := PackedVector3Array()
	for i in 11:
		var a := PI * i / 10.0
		bow.append(at + b * Vector3(cos(a) * 0.285, 0.28 + sin(a) * 0.27, 0) * size)
	k.cord(bow, 0.017 * size, OAK, STRAW, 5)


## A woven fence along points on the ground, a stake at each; the rods pass before one stake and behind the next.
static func wattle(k, line: PackedVector3Array, tall := 0.70, seed := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n := line.size()
	var across := PackedVector3Array()
	for i in n:
		var d := line[mini(i + 1, n - 1)] - line[maxi(i - 1, 0)]
		across.append(Vector3(-d.z, 0, d.x).normalized())
		var t := tall + rng.randf_range(0.05, 0.20)
		k.limb(line[i] - U * 0.35, line[i] + U * t * 0.5, line[i] + U * t + across[i] * rng.randf_range(-0.03, 0.03), 0.031, 0.024, 6, OAK.lightened(rng.randf_range(0.04, 0.18)))
	var tones := [Color("b89a6c"), Color("8f7657"), Color("c9ae7c"), Color("a38460")]
	for j in int(tall / 0.058):
		var rod := PackedVector3Array()
		for i in n:
			rod.append(line[i] + U * (0.05 + 0.058 * j + rng.randf_range(-0.008, 0.008)) + across[i] * (0.042 if (i + j) % 2 == 0 else -0.042))
		k.cord(rod, 0.025, tones[rng.randi() % 4].darkened(rng.randf_range(0.0, 0.14)), BASE_, 5)


## A block of granite as weather leaves it: a cube with its corners gone, bellied, split a little along the level. half: half its
## size; edge: 2.4 an egg … 6 a box. Returns points of its hull (for a convex solid). For the finish render/field_stone.gdshader.
static func sack(k, at: Vector3, half: Vector3, b: Basis, col: Color, seed: int, n := 8, edge := 4.4, lumps := 1.0) -> PackedVector3Array:
	var noise := _lumps()
	var off := Vector3(seed * 13.7, seed * 7.1, seed * 3.3)
	var hull := PackedVector3Array()
	var tone := col.lightened(0.05 * sin(seed * 2.4)) if sin(seed * 2.4) > 0.0 else col.darkened(-0.08 * sin(seed * 2.4))
	for w in 6:
		var up := Vector3.ZERO
		up[w / 2] = 1.0 if w % 2 == 0 else -1.0
		var u := Vector3.ZERO
		u[(w / 2 + 1) % 3] = 1.0
		var v := up.cross(u)
		var f: int = k._p.size()
		for j in n + 1:
			for i in n + 1:
				var q := up + u * tan((2.0 * i / n - 1.0) * PI * 0.25) + v * tan((2.0 * j / n - 1.0) * PI * 0.25)
				var p := _sack(q, half, edge, noise, off, lumps)
				var nrm := (_sack(q + u * 0.04, half, edge, noise, off, lumps) - p).cross(_sack(q + v * 0.04, half, edge, noise, off, lumps) - p).normalized()
				k.point(at + b * p, (b * nrm).normalized(), tone, 0, 0.0)
				if (i == 0 or i == n / 2 or i == n) and (j == 0 or j == n / 2 or j == n):
					hull.append(at + b * p)
		for j in n:
			for i in n:
				var c := f + j * (n + 1) + i
				k._tri.append_array(PackedInt32Array([c, c + n + 2, c + 1, c, c + n + 1, c + n + 2]))
	return hull


static func _sack(q: Vector3, half: Vector3, edge: float, noise: FastNoiseLite, off: Vector3, lumps: float) -> Vector3:
	var s := pow(pow(absf(q.x), edge) + pow(absf(q.y), edge) + pow(absf(q.z), edge), -1.0 / edge)
	var m := q * s * half
	var least := minf(half.x, minf(half.y, half.z))
	var g := noise.get_noise_3dv(m + off) + 0.45 * noise.get_noise_3dv(m * 2.7 + off)
	var split := smoothstep(0.86, 1.0, cos(TAU * (m.y / 0.85 + 0.35 * noise.get_noise_3dv(m * 0.5 - off)) + off.x)) * 0.055 * least      # level cracks
	var flat_ := Vector3(m.x, 0, m.z).normalized() if absf(m.x) + absf(m.z) > 0.01 else Vector3.ZERO
	return m + m.normalized() * g * 0.13 * least * lumps - flat_ * split * lumps


static var _noise: FastNoiseLite


static func _lumps() -> FastNoiseLite:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 7
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.frequency = 0.42
		_noise = n
	return _noise


## A fern, a metre and a half across, for sowing: eight fronds, a triangle a leaflet (112).
static func fern() -> ArrayMesh:
	var k = preload("res://systems/world/wonder_mesh.gd").new()
	for i in 8:
		var a := TAU * i / 8.0 + 0.2 * (i % 2)
		var out: Vector3 = k.radial(a)
		var side: Vector3 = k.radial(a + PI * 0.5)
		var long: float = 0.62 + 0.16 * (i % 3)
		var last := U * 0.02
		for j in range(1, 8):
			var t := j / 7.0
			var p: Vector3 = out * long * t + U * (0.46 * sin(t * 2.3) * long)
			var w := 0.135 * long * sin(PI * minf(1.0, t * 0.92 + 0.10)) + 0.012
			for s in [-1.0, 1.0]:
				var tip: Vector3 = p + side * s * w + out * 0.035 - U * 0.02
				var n: Vector3 = (last.lerp(p, 0.62) - last).cross(tip - last).normalized()
				var first: int = k._p.size()
				for q: Array in [[last, 0.0], [last.lerp(p, 0.62), 0.05], [tip, 0.12]]:
					k.point(q[0], n if n.y > 0.0 else -n, Color("4d8a4a").lerp(Color("96c169"), t).lightened(q[1]), k.GREEN, 0.0)
				k._tri.append_array(PackedInt32Array([first, first + 1, first + 2]) if n.y < 0.0 else PackedInt32Array([first, first + 2, first + 1]))
			last = p
	return k.build()
