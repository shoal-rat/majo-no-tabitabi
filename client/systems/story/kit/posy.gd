extends "res://systems/story/kit/handwork.gd"
## Flowers in the hand: what is picked in the flower sea (render/flower.gdshaderinc has its species: field poppy, cornflower,
## buttercup, and the corn marigold among them) and what is made of it: the bunch in the girl's shawl, the bunch the walker
## carries, the crown and the wreath, cut flowers in a basket; and the flowers that are none: the town's folded paper ones,
## the one of ice. Every head has its own turn, age and shade; what lies deep in a bunch is painted dark.
##   Posy.bouquet() | bunch() | ring(…) → ArrayMesh, built once and shared

const POPPY := [Color("4a0b18"), Color("c81f22"), Color("f2583c")]          # foot, middle, lip
const POPPY_DEEP := [Color("3c0a18"), Color("a81526"), Color("e03a34")]
const CORN := [Color("1c2a86"), Color("3558d6"), Color("86a4fa")]
const CORN_HEART := Color("5a2a9c")
const SUN := [Color("b9660c"), Color("ef9d12"), Color("ffc52c")]
const CUP := [Color("b87c0c"), Color("f2b310"), Color("ffcf28")]
const DAISY := [Color("d9d2bc"), Color("fbf7ea"), Color("ffffff")]
const STEM := Color("5c8a3a")
const STALK := Color("7ea04a")
const BLADE := Color("4f8a3c")
const HOLLOW := Color("20401f")
const SHAWL := [Color("6a88ac"), Color("9dbfd6"), Color("cbe0ea")]          # the pale cloth of the notice at the belfry
const THREAD := Color("fffdf4")
## the bunch in the shawl: [flower, bearing from the front, lean from the upright (degrees)]; P poppy, C cornflower, M corn
## marigold, B buttercup
const HEADS := [["P", 12, 40], ["M", -59, 13], ["C", 56, 17], ["P", 140, 30], ["M", -139, 36], ["C", -37, 37], ["P", -92, 40],
	["M", 63, 43], ["C", -176, 45], ["B", 108, 46], ["B", -58, 54], ["B", -17, 55], ["C", -121, 60], ["B", 11, 65], ["C", 119, 70],
	["P", 66, 72], ["P", -38, 74], ["M", -101, 77], ["C", 33, 78], ["B", -68, 79], ["C", -7, 80], ["M", 95, 80]]

static var _made := {}
var _plain := false                     # heads nobody looks at: half the points


static func _once(id: String, make: Callable) -> ArrayMesh:
	if not _made.has(id):
		_made[id] = make.call()
	return _made[id]


# ---- petals and heads --------------------------------------------------------------------------------------------------

## One petal from c on its way `go`, open to `to`. long and half wide in m; rise and fall: the angle (radians) it stands up
## at its foot and at its lip; belly: how hollow it is across; frill: waves along the lip; shoulder: where it is widest.
func petal(c: Vector3, go: Vector3, to: Vector3, long: float, wide: float, rise: float, fall: float, tones: Array,
		seed := 0.0, belly := 0.25, frill := 0.0, nu := 4, nv := 3, blunt := 0.80) -> void:
	var side := go.cross(to).normalized()
	var rows := []
	var cols := []
	var spine := c
	for j in nv + 1:
		var t := float(j) / nv
		var a := lerpf(rise, fall, t)
		var d := go * cos(a) + to * sin(a)
		var n := to * cos(a) - go * sin(a)
		if j:
			spine += d * (long / nv)
		var w := wide * pow(sin(PI * lerpf(0.07, blunt, t)), 0.8)
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		var base: Color = (tones[0] as Color).lerp(tones[1], smoothstep(0.05, 0.42, t)).lerp(tones[2], smoothstep(0.55, 1.0, t))
		for i in nu + 1:
			var s := 2.0 * i / nu - 1.0
			var lip := t * t
			row.append(spine + side * (s * w) + n * (belly * w * s * s + frill * wide * lip * sin(s * 5.3 + seed * 3.1))
				- d * (long * 0.20 * lip * s * s) + d * (frill * long * 0.35 * lip * cos(s * 6.1 + seed)))
			tone.append(base.darkened(0.16 * (1.0 - absf(s)) * (1.0 - t)).lightened(0.05 * sin(seed * 5.0 + s * 9.0) + 0.05))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)


func poppy(c: Vector3, axis: Vector3, r: float, seed: float, open := 1.0, tones := POPPY) -> void:
	var f := axis_basis(axis) * Basis(U, seed * 2.3)
	for k in 4:
		var outer := k < 2
		var go := f * radial(k * PI + (0.0 if outer else PI * 0.5) + 0.12 * sin(seed + k))
		var size := r * (1.06 if outer else 0.96)
		petal(c + axis * (0.0 if outer else r * 0.05), go, axis, size, size * 0.86, lerpf(1.25, 0.72, open), lerpf(1.0, 0.02 if outer else 0.22, open),
			tones, seed + k * 1.7, 0.30, 0.10, 4 if _plain else 6, 2 if _plain else 4, 0.72)
	# the seed box with its rayed lid, and the ring of dark anthers round it
	turn(c + axis * r * 0.03, PackedVector2Array([Vector2(0.10, 0.0) * r, Vector2(0.17, 0.16) * r, Vector2(0.19, 0.27) * r, Vector2(0.05, 0.33) * r,
		Vector2(0.001, 0.32) * r]), [Color("4c6b34"), Color("7f9a4c"), Color("a9b964"), Color("4a3448"), Color("4a3448")], 7, f)
	for k in 0 if _plain else 9:
		var d := f * radial(TAU * k / 9.0 + seed)
		var foot := c + d * r * 0.17 + axis * r * 0.06
		var tip := c + d * r * (0.33 + 0.05 * (k % 2)) + axis * r * (0.27 + 0.06 * (k % 3))
		var x := d.cross(axis) * r * 0.045
		face(foot - x * 0.4, foot + x * 0.4, tip + x, tip - x, Color("2a1430"))


func cornflower(c: Vector3, axis: Vector3, r: float, seed: float, open := 1.0) -> void:
	var f := axis_basis(axis) * Basis(U, seed)
	turn(c - axis * r * 0.52, PackedVector2Array([Vector2(0.05, -0.10) * r, Vector2(0.24, 0.10) * r, Vector2(0.27, 0.30) * r, Vector2(0.17, 0.60) * r]),
		[STEM, Color("4b6e38"), Color("6f8c46"), Color("39352f")], 7, f)
	for k in 9:
		var go := f * radial(TAU * k / 9.0 + 0.10 * sin(k * 5.1 + seed))
		var rise := lerpf(1.2, 0.62 + 0.12 * (k % 2), open)
		_floret(c + go * r * 0.08, go, axis, r * (0.98 + 0.10 * sin(k * 2.7 + seed)), rise, seed + k)
	for k in 5 if _plain else 11:
		var d := f * radial(2.4 * k)
		var k1 := sqrt((k + 0.5) / 11.0)
		var foot := c + d * r * 0.10 * k1
		var tip := c + (d * 0.36 * k1 + axis * (0.52 - 0.16 * k1)) * r
		var x := d.cross(axis) * r * 0.045
		gradient(foot - x, foot + x, tip + x * 0.6, tip - x * 0.6, Color("2c1660"), CORN_HEART.lightened(0.30 * (k % 2)))


## One ray of a cornflower: a trumpet cut into five teeth.
func _floret(c: Vector3, go: Vector3, to: Vector3, long: float, rise: float, seed: float) -> void:
	var side := go.cross(to).normalized()
	var rows := []
	var cols := []
	for j in 3:
		var t: float = [0.0, 0.52, 1.0][j]
		var a := lerpf(rise, rise - 0.75, t)
		var d := go * cos(a) + to * sin(a)
		var n := to * cos(a) - go * sin(a)
		var w: float = long * [0.05, 0.15, 0.40][j]
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 5:
			var s := i * 0.5 - 1.0
			var tooth := (0.13 if i % 2 else -0.10) if j == 2 else 0.0
			row.append(c + d * long * (t + tooth - 0.10 * s * s * t) + side * s * w + n * long * 0.13 * s * s * t)
			tone.append([CORN[0], CORN[1], (CORN[2] as Color).lerp(CORN[1], 0.0 if i % 2 else 0.45)][j].lightened(0.06 * sin(seed * 2.0) + 0.06))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)


func marigold(c: Vector3, axis: Vector3, r: float, seed: float, tones := SUN) -> void:
	var f := axis_basis(axis) * Basis(U, seed)
	turn(c - axis * r * 0.34, PackedVector2Array([Vector2(0.05, -0.10) * r, Vector2(0.30, 0.14) * r, Vector2(0.34, 0.32) * r]), [STEM, Color("4f7536"), Color("6f8f42")], 7, f)
	for k in 12:
		var go := f * radial(TAU * k / 12.0 + 0.06 * sin(k * 3.7 + seed))
		petal(c + go * r * 0.20, go, axis, r * (0.80 + 0.06 * sin(k * 2.3 + seed)), r * 0.225, 0.34 + 0.10 * (k % 2), -0.10 - 0.12 * sin(k * 1.9 + seed), tones, seed + k, 0.35, 0.0, 2, 2, 0.84)
	turn(c, PackedVector2Array([Vector2(0.31, -0.02) * r, Vector2(0.30, 0.10) * r, Vector2(0.18, 0.20) * r, Vector2(0.001, 0.22) * r]),
		[Color("a85d0c"), Color("d88a16"), Color("eeb02c"), Color("c27a18")], 8, f)


func buttercup(c: Vector3, axis: Vector3, r: float, seed: float) -> void:
	var f := axis_basis(axis) * Basis(U, seed)
	for k in 5:
		var go := f * radial(TAU * k / 5.0)
		petal(c, go, axis, r * 1.12, r * 0.62, 0.80, 0.30, CUP, seed + k, 0.45, 0.0, 3, 3, 0.70)
	turn(c, PackedVector2Array([Vector2(0.20, 0.02) * r, Vector2(0.17, 0.24) * r, Vector2(0.001, 0.30) * r]), [Color("8c9428"), Color("b4b23a"), Color("a3a634")], 6, f)
	for k in 0 if _plain else 7:
		var d := f * radial(TAU * k / 7.0 + 0.3)
		var tip := c + (d * 0.36 + axis * 0.42) * r
		var x := d.cross(axis) * r * 0.05
		face(c + d * r * 0.12 - x, c + d * r * 0.12 + x, tip + x, tip - x, Color("e8a21c"))


## A bud on its bent neck: two green halves and the colour that comes out between them.
func bud(c: Vector3, axis: Vector3, r: float, tint: Color) -> void:
	var f := axis_basis(axis)
	turn(c, PackedVector2Array([Vector2(0.16, -1.0) * r, Vector2(0.60, -0.62) * r, Vector2(0.72, -0.05) * r, Vector2(0.52, 0.46) * r]),
		[Color("4f7a34"), Color("6d9240"), Color("88a850"), Color("5a7d3a")], 7, f)
	turn(c, PackedVector2Array([Vector2(0.48, 0.34) * r, Vector2(0.44, 0.72) * r, Vector2(0.20, 1.02) * r, Vector2(0.001, 1.06) * r]),
		[tint.darkened(0.45), tint, tint.lightened(0.14), tint.lightened(0.1)], 7, f)


## A long leaf folded along its middle: from c along d, falling over by `droop`.
func frond(c: Vector3, d: Vector3, wide: float, col: Color, droop := 0.25, facing := U) -> void:
	var side := d.cross(facing)
	side = side.normalized() if side.length_squared() > 1e-10 else d.cross(R).normalized()
	var n := side.cross(d).normalized()
	var rows := []
	var cols := []
	for t: float in [0.0, 0.3, 0.66, 1.0]:
		var at := c + d * t - U * d.length() * droop * t * t
		var w := wide * sin(PI * lerpf(0.10, 0.985, pow(t, 0.8)))
		rows.append(PackedVector3Array([at - side * w + n * w * 0.35, at, at + side * w + n * w * 0.35]))
		var tone := col.darkened(0.30 * (1.0 - t)).lightened(0.10 * t)
		cols.append(PackedColorArray([tone.lightened(0.07), tone.darkened(0.16), tone]))
	sheet(rows, cols)


## An ear of meadow grass on its stalk.
func ear(c: Vector3, tip: Vector3, col: Color) -> void:
	var d := tip - c
	cord(PackedVector3Array([c, c + d * 0.5 + U * d.length() * 0.05, tip]), 0.0012, col.darkened(0.12), BASE, 3)
	var x := axis_basis(d.normalized())
	for k in 9:
		var at := c.lerp(tip, 0.58 + 0.05 * k)
		var go := (d.normalized() * 0.9 + x * radial(k * 2.4) * 0.55).normalized() * 0.017
		var s := go.cross(x.x).normalized() * 0.0036
		face(at, at + go * 0.5 - s, at + go, at + go * 0.5 + s, col.lightened(0.14 * (k % 2)))


func head(kind: String, c: Vector3, axis: Vector3, seed: float, size := 1.0) -> void:
	match kind:
		"P":
			poppy(c, axis, 0.052 * size, seed, 0.8 + 0.3 * sin(seed * 7.0), POPPY if int(seed) % 3 else POPPY_DEEP)
		"C":
			cornflower(c, axis, 0.041 * size, seed)
		"M":
			marigold(c, axis, 0.039 * size, seed)
		"B":
			buttercup(c, axis, 0.026 * size, seed)


# ---- the bunch in the shawl -------------------------------------------------------------------------------------------

## Three colours out of the flower sea in the girl's shawl, knotted at the stems. Its own upright is +y, the knot at -0.16 m,
## the shawl's hem at 0.09 m in front and 0.15 m behind, the highest heads at 0.30 m; +z is the side where the cloth crosses
## over and the largest poppy looks out.
static func bouquet() -> ArrayMesh:
	return _once("bouquet", func(): return new()._bouquet())


func _bouquet() -> ArrayMesh:
	_heads(U * 0.104, 0.158)
	_shawl()
	_cut_stems(-0.165, 0.10, 15)
	return build()


## The heads on their dome (HEADS) with leaves between them; three kinds of buds and some meadow grass over all of it.
func _heads(mid: Vector3, r: float) -> void:
	turn(mid, PackedVector2Array([Vector2(0.62, -0.50) * r, Vector2(0.66, 0.10) * r, Vector2(0.46, 0.48) * r, Vector2(0.001, 0.66) * r]), HOLLOW, 8)
	var first := _p.size()
	for i in 26:                                                                    # leaves: a bed under the heads, a ruff over the hem
		var low := i % 2 == 0
		var a := 2.39996 * i + 0.5
		var d := Basis(U, a) * Basis(R, deg_to_rad(97.0 if low else 18.0 + 2.6 * i)) * U
		var go := (d + U * 0.34).normalized() if low else (d * 0.45 + Basis(U, a + 1.4) * F).normalized()
		frond(mid + d * r * (0.58 if low else 0.76), go * (0.108 if low else 0.080) * (1.0 + 0.16 * sin(i * 3.3)), 0.019 if low else 0.016,
			BLADE if i % 4 < 2 else STALK, 0.42 if low else 0.1, U if low else d)
	for i in HEADS.size():
		var h: Array = HEADS[i]
		var d := Basis(U, deg_to_rad(h[1])) * Basis(R, deg_to_rad(h[2])) * U
		var over := 1.0 + 0.05 * sin(i * 2.9) + (0.05 if h[0] == "B" else 0.0)
		var axis := (d + Vector3(sin(i * 4.1), 0.35, cos(i * 5.3)) * 0.22).normalized()
		_plain = absf(h[1]) > 105.0                                                 # these look at her who carries it
		head(h[0], mid + d * r * over, axis, i + 0.37, 1.0 + 0.10 * sin(i * 1.7))
		if h[0] == "B":
			cord(PackedVector3Array([mid + d * r * 0.7, mid + d * r * over]), 0.0014, STALK, BASE, 3)
	_plain = false
	for q: Array in [[-24.0, 20.0, 0.250, CORN[1]], [84.0, 24.0, 0.255, POPPY[1]], [-100.0, 12.0, 0.262, POPPY[1]], [30.0, 58.0, 0.232, POPPY[1]]]:
		var d := Basis(U, deg_to_rad(q[0])) * Basis(R, deg_to_rad(q[1])) * U
		var top: Vector3 = mid + d * float(q[2])
		var bent := (d * Vector3(1, 0, 1)).normalized()
		cord(PackedVector3Array([mid + d * r * 0.6, mid + d * float(q[2]) * 0.86, top - bent * 0.006, top + bent * 0.006 - U * 0.004]), 0.0017, STALK, BASE, 3)
		bud(top + bent * 0.012 - U * 0.010, (bent * 0.8 - U * 0.45).normalized(), 0.0135, q[3])
	for i in 6:
		var d := Basis(U, 1.1 * i + 0.4) * Basis(R, deg_to_rad(24.0 + 9.0 * (i % 3))) * U
		ear(mid + d * r * 0.7, mid + d * (0.268 + 0.022 * sin(i * 2.2)), Color("b8b768") if i % 2 else Color("8fa356"))
	shade(first, func(p: Vector3): return smoothstep(0.70, 1.02, p.distance_to(mid) / r))


## The cloth round them, drawn together at the stems: deep folds that run up from the knot and open to a loose rim, its two
## edges crossed over each other in front, small white flowers sewn all along the hem.
func _shawl() -> void:
	var first := _p.size()
	var wide := 52
	var high := 8
	var rows := []
	var cols := []
	for j in high:
		var t := float(j) / (high - 1)
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in wide + 1:
			var s := float(i) / wide
			var a := deg_to_rad(lerpf(lerpf(-46.0, 406.0, s), lerpf(13.0, 347.0, s), pow(t, 0.9)))       # crossed below, open above
			var front := 0.5 + 0.5 * cos(a)
			var ply := cos(s * 62.0 + 1.6 * sin(s * 19.0)) * 0.62 + cos(s * 37.0 + 2.0) * 0.38          # no two folds alike
			var deep := lerpf(0.0030, 0.0125, smoothstep(0.0, 0.7, t)) * (1.0 + 0.9 * smoothstep(0.75, 1.0, t))
			var fold := (1.0 - 2.0 * pow(0.5 - 0.5 * ply, 0.7)) * deep
			var top := lerpf(0.158, 0.082, front * front) + 0.010 * sin(s * 33.0) + 0.012 * sin(s * 12.0 + 1.0)
			var lip := smoothstep(0.78, 1.0, t)
			var r := lerpf(0.030, 0.146, pow(minf(t / 0.86, 1.0), 0.78)) + fold + 0.026 * lip + 0.007 * s
			row.append(radial(a) * r + U * (lerpf(-0.150, top, t) - 0.010 * lip * lip))
			var lit := clampf(0.5 + 0.55 * fold / deep, 0.0, 1.0)
			tone.append((SHAWL[0] as Color).lerp(SHAWL[1], smoothstep(0.10, 0.55, lit)).lerp(SHAWL[2], 0.85 * smoothstep(0.55, 1.0, lit) * smoothstep(0.1, 0.5, t)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	shade(first, func(p: Vector3): return smoothstep(-0.20, -0.04, p.y))
	var hem: PackedVector3Array = rows[high - 1]
	cord(hem, 0.0017, SHAWL[2].lightened(0.4), BASE, 3)
	for i in range(1, wide, 2):                                  # a thumb under the hem, on the side one sees
		var up: Vector3 = (hem[i] - rows[high - 2][i]).normalized()
		var along: Vector3 = (hem[i + 1] - hem[i - 1]).normalized()
		_stitch((rows[high - 2] as PackedVector3Array)[i].lerp(hem[i], 0.42), up, along, 0.0098, i)
	for j in range(3, high - 1):                                 # and down the edge that lies on top
		var row: PackedVector3Array = rows[j]
		var up: Vector3 = (rows[j + 1][wide] - row[wide]).normalized()
		_stitch(row[wide - 1].lerp(row[wide - 2], 0.4), up, (row[wide] - row[wide - 2]).normalized(), 0.0080, j)
	# the knot, its two ends hanging
	first = _p.size()
	hoop(U * -0.158, 0.029, 0.010, SHAWL[1], Basis(R, 0.10), 12, BASE)
	hoop(U * -0.146, 0.030, 0.007, SHAWL[2], Basis(R, -0.08), 12, BASE)
	turn(Vector3(0.004, -0.154, 0.038), PackedVector2Array([Vector2(0.001, -0.019), Vector2(0.014, -0.014), Vector2(0.020, 0.001), Vector2(0.013, 0.013),
		Vector2(0.001, 0.015)]), [SHAWL[0], SHAWL[1], SHAWL[2], SHAWL[1], SHAWL[0]], 8, Basis(F, 0.7) * Basis(U, 0.4))
	for s: float in [-1.0, 1.0]:
		_tail(Vector3(0.004 + 0.012 * s, -0.158, 0.041), s)
	shade(first, func(p: Vector3): return 0.40 + 0.6 * smoothstep(0.018, 0.050, Vector2(p.x, p.z).length()))


## One end of the knot: a tapering strip with a fold down its middle that falls out to the side, its own white flower on it.
func _tail(c: Vector3, s: float) -> void:
	var rows := []
	var cols := []
	for j in 7:
		var t := j / 6.0
		var at := c + Vector3(s * (0.046 * t + 0.014 * sin(t * PI)), 0.018 * sin(t * PI * 0.9) - (0.088 if s > 0.0 else 0.070) * t * t, 0.020 * sin(t * PI) + 0.006 * t)
		var w := lerpf(0.006, 0.027, pow(t, 0.6))
		var x := Vector3(0.80, 0.50 * s, 0.05).normalized() * w
		var tip := U * (-0.016 if j == 6 else 0.0)
		rows.append(PackedVector3Array([at - x - tip * s, at - x * 0.45 + F * 0.009 * t, at + tip * 0.3, at + x * 0.45 + F * 0.008 * t, at + x + tip * s]))
		cols.append(PackedColorArray([SHAWL[1], SHAWL[2], SHAWL[0], SHAWL[2], SHAWL[1]]))
	sheet(rows, cols)
	_stitch((rows[5] as PackedVector3Array)[1] + F * 0.0015, U, R, 0.0098, 3 + int(s))


## A small white flower sewn on cloth: five loops of thread round a yellow knot, a green stitch on either side of it.
func _stitch(c: Vector3, up: Vector3, side: Vector3, r: float, seed: int) -> void:
	var first := _p.size()
	var n := side.cross(up).normalized()
	if n.dot(Vector3(c.x, 0, c.z)) < 0.0:
		n = -n
	var at := c + n * 0.0032
	for k in 5:
		var a := TAU * k / 5.0 + seed
		var d := (side * cos(a) + up * sin(a)) * r
		var x := (up * cos(a) - side * sin(a)) * r * 0.46
		face(at + d * 0.10, at + d * 0.66 - x, at + d, at + d * 0.66 + x, THREAD)
	var q := r * 0.24
	face(at + n * 0.0008 - side * q, at + n * 0.0008 - up * q, at + n * 0.0008 + side * q, at + n * 0.0008 + up * q, Color("e0b04c"))
	for k: float in [-1.0, 1.0]:
		var d := side * k * r
		face(at + d * 1.05 - up * r * 0.35, at + d * 1.45 - up * r * 0.55, at + d * 1.75 - up * r * 0.10, at + d * 1.35, Color("6fa08c"))
	for i in range(first, _o.size()):                                              # thread lies flat: no ink of its own
		_o[i] = Vector3.ZERO


## The stems under the knot, cut at a slant, no two alike.
func _cut_stems(top: float, long: float, n: int) -> void:
	for i in n:
		var a := 2.39996 * i
		var k := sqrt((i + 0.5) / n)
		var d := radial(a) * 0.022 * k
		var low := d * 2.0 + U * (top - long * (0.72 + 0.28 * sin(i * 2.7)))
		var w := 0.0030 + 0.0008 * (i % 3)
		cord(PackedVector3Array([d + U * (top + 0.012), d * 1.35 + U * (top - long * 0.35), low]), w, [STEM, STALK, Color("4b6f36")][i % 3], BASE, 4)
		face(low - R * w * 1.1, low - F * w * 1.1 - U * 0.002, low + R * w * 1.1, low + F * w * 1.1, Color("cfdba6"))


# ---- woven rounds ------------------------------------------------------------------------------------------------------

## A round of flowers on its twisted stems, lying in the plane of x and z, r m from the middle to the stems: heads one letter
## a head (P, C, M, B, or D for an ox-eye daisy). grey: the same thing after a season in the withered sea.
static func ring(heads: String, r: float, head_r: float, grey := false) -> ArrayMesh:
	return _once("ring %s %s %s %s" % [heads, r, head_r, grey], func(): return new()._ring(heads, r, head_r, grey))


func _ring(heads := "PCB", r := 0.095, head_r := 0.034, grey := false) -> ArrayMesh:
	for k in 3:                                                                     # three stems wound round each other
		var path := PackedVector3Array()
		for i in 41:
			var a := TAU * i / 40.0
			var b := a * 7.0 + TAU * k / 3.0
			path.append(radial(a) * (r + 0.0062 * cos(b) + 0.003 * sin(a * 3.0 + k)) + U * (0.0062 * sin(b) + 0.003 * sin(a * 2.0)))
		cord(path, 0.0042 - 0.0006 * k, [STEM, STALK, Color("4b6f36")][k], BASE, 4)
	var n := heads.length()
	for i in n * 2:                                                                 # a leaf on either side of every head
		var a := TAU * (i + 0.5) / (n * 2)
		var out := radial(a)
		var along := Vector3(out.z, 0, -out.x)
		var s := 1.0 if i % 2 else -1.0
		var d := (along * 0.75 + out * 0.65 * s + U * (0.30 + 0.25 * sin(i * 2.1))).normalized()
		frond(out * r + U * 0.003, d * head_r * (1.25 + 0.25 * sin(i * 3.7)), head_r * 0.30, BLADE if i % 2 else STALK, 0.12, U)
	for i in n:
		var a := TAU * i / n + 0.05 * sin(i * 4.3)
		var out := radial(a)
		var axis := (U * 0.85 + out * (0.60 + 0.25 * sin(i * 2.6)) + Vector3(out.z, 0, -out.x) * 0.25 * sin(i * 5.1)).normalized()
		var c := out * (r + 0.004 * sin(i * 1.9)) + U * head_r * 0.42
		var size := head_r * (1.0 + 0.12 * sin(i * 3.1))
		match heads[i]:
			"P":
				poppy(c, axis, size * 1.10, i + 0.4, 0.85 + 0.2 * sin(i * 1.3))
			"C":
				cornflower(c, axis, size, i + 0.4)
			"M":
				marigold(c, axis, size, i + 0.4)
			"B":
				buttercup(c, axis, size * 0.92, i + 0.4)
			"D":
				marigold(c, axis, size * 1.04, i + 0.4, DAISY)
	shade(0, func(p: Vector3): return smoothstep(-0.012, 0.012, p.y) * 0.5 + 0.5 * smoothstep(-0.02, 0.012, Vector2(p.x, p.z).length() - r + 0.01 + p.y))
	if grey:                                                                        # the colour gone, the petals shrunk
		for i in _p.size():
			var c := _colors[i]
			var v := lerpf(c.r * 0.35 + c.g * 0.45 + c.b * 0.20, 0.30, 0.45)
			_colors[i] = Color(v * 1.03, v, v * 0.93)
	return build()
