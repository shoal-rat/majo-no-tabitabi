extends "res://systems/story/kit/posy.gd"
## What stands about in the Crown (chapter three) and is looked at from close by: the gate's brazier with its basket of flowers
## taken off travellers and the table their bags are opened on, the child's window and stall, the belfry's notice, the inn's
## desk. Built on the main thread by systems/story/client/ep3_town.gd; one mesh a piece, in metres round the piece's own foot.

const IRON_LOW := Color("44434c")
const IRON_MID := Color("666671")
const IRON_LIT := Color("9c9da8")
const RUST := Color("9a6240")
const ASHES := [Color("5c5760"), Color("8a8486"), Color("b0aaa4")]
const FLAGS := [Color("8d877d"), Color("a49c8e"), Color("7c7a78"), Color("b0a692")]
const CHAR := Color("2b2428")
const WICKER := [Color("7d5a34"), Color("b58b54"), Color("d6b078")]
const PLANK := Color("94694a")
const PLANK_OLD := Color("7c5a40")
const LINEN := [Color("b9a27e"), Color("e0cfa9"), Color("f4e9cd")]
const HEM := Color("b8453a")
const LEATHER := [Color("5a3222"), Color("8a5232"), Color("b4763f")]
const WILT := Color("8d7b63")
const PAPERS := [Color("dc4338"), Color("f3b62a"), Color("3f74cf")]       # the three colours one may see in the town

const SOIL := Vector3(0, 1.017, 0.125)

static var _ice: StandardMaterial3D


static func brazier() -> ArrayMesh:
	return _once("brazier", func(): return new()._brazier())


static func basket() -> ArrayMesh:
	return _once("basket", func(): return new()._basket())


static func pyre() -> ArrayMesh:
	return _once("pyre", func(): return new()._pyre())


static func gate_table() -> ArrayMesh:
	return _once("gate_table", func(): return new()._gate_table())


## A number 0..1 that belongs to a place (the two halves of a seam get the same one).
static func _mark(p: Vector3, s := 0.0) -> float:
	return fposmod(sin(p.x * 127.1 + p.y * 311.7 + p.z * 74.7 + s) * 437.5, 1.0)


## Hammered: the light of every point turned a little its own way, its tone a little off.
func _hammer(first: int, deep: float) -> void:
	for i in range(first, _p.size()):
		var q := _p[i].snapped(Vector3.ONE * 0.002)
		_n[i] = (_n[i] + Vector3(_mark(q) - 0.5, _mark(q, 1.0) - 0.5, _mark(q, 2.0) - 0.5) * deep).normalized()
		var k := 0.86 + 0.28 * _mark(q, 3.0)
		_colors[i] = Color(_colors[i].r * k, _colors[i].g * k, _colors[i].b * k)


# ---- the gate ----------------------------------------------------------------------------------------------------------

## An iron bowl on three bent legs, 1.2 m across, with the grey ash of many evenings in it and what the fire left over.
func _brazier() -> ArrayMesh:
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.03, 0.655), Vector2(0.18, 0.668), Vector2(0.35, 0.735), Vector2(0.475, 0.855), Vector2(0.545, 0.985),
		Vector2(0.565, 1.045)]), [IRON_LOW, IRON_LOW, IRON_LOW.lerp(RUST, 0.25), IRON_MID.lerp(RUST, 0.18), IRON_MID, IRON_MID], 26)
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.545, 1.075), Vector2(0.505, 0.985), Vector2(0.42, 0.925)]), [IRON_MID, IRON_LOW, IRON_LOW], 26)
	_hammer(0, 0.34)
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.562, 1.036), Vector2(0.606, 1.044), Vector2(0.618, 1.066), Vector2(0.600, 1.088), Vector2(0.552, 1.086),
		Vector2(0.540, 1.064)]), [IRON_LOW, IRON_MID, IRON_LIT, IRON_LIT, IRON_MID, IRON_LOW], 36)
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.488, 0.846), Vector2(0.506, 0.850), Vector2(0.528, 0.898), Vector2(0.514, 0.902)]),
		[IRON_LOW, IRON_LIT, IRON_LIT, IRON_LOW], 26)                                   # the strap that holds the legs
	for i in 3:
		var out := radial(TAU * i / 3.0 + 0.5)
		var path := PackedVector3Array()
		for q: Vector2 in [Vector2(0.525, 0.905), Vector2(0.535, 0.80), Vector2(0.505, 0.60), Vector2(0.430, 0.40), Vector2(0.415, 0.26), Vector2(0.470, 0.09),
				Vector2(0.545, 0.022), Vector2(0.605, 0.050), Vector2(0.600, 0.105), Vector2(0.565, 0.100)]:
			path.append(out * q.x + U * q.y)
		cord(path, 0.024, IRON_MID, BASE, 6)
		bead(out * 0.545 + U * 0.875, 0.024, 0.020, IRON_LIT)
		for s: float in [-0.32, 0.32]:
			bead(radial(TAU * i / 3.0 + 0.5 + s) * 0.520 + U * 0.874, 0.013, 0.012, IRON_LIT)
	hoop(U * 0.33, 0.425, 0.013, IRON_LIT.lerp(RUST, 0.35), Basis.IDENTITY, 24, BASE)
	for s: float in [-1.0, 1.0]:                                                    # the rings it is carried by
		hoop(Vector3(s * 0.628, 0.985, 0), 0.058, 0.010, IRON_LIT, Basis(F, 0.35 * s) * Basis(R, PI * 0.5), 12, BASE)
		bead(Vector3(s * 0.612, 1.050, 0), 0.020, 0.018, IRON_MID)
	shade(0, func(p: Vector3): return 0.55 + 0.45 * smoothstep(0.0, 0.9, p.y))
	_ashes()
	var first := _p.size()
	for ring_: Array in [[0.0, 1, 0.52, 0.50], [0.545, 7, 0.44, 0.40], [0.985, 12, 0.47, 0.40]]:       # sooty flagstones, no grass near a fire
		for i in int(ring_[1]):
			var a := TAU * (i + 0.3 * float(ring_[0])) / int(ring_[1])
			var at := radial(a) * (float(ring_[0]) + 0.03 * sin(i * 3.7)) + U * (-0.055 + 0.012 * sin(i * 2.3))
			board(at, Vector3(float(ring_[2]) * (1.0 + 0.10 * sin(i * 1.9)), 0.17, float(ring_[3]) * (1.0 + 0.08 * sin(i * 2.9))),
				(FLAGS[(i * 3 + int(ring_[1])) % 4] as Color).darkened(0.05 * (i % 3)), Basis(U, a + 0.09 * sin(i * 5.0)) * Basis(R, 0.02 * sin(i * 4.0)), 0.022, BRUSH)
	shade(first, func(p: Vector3): return (0.45 + 0.55 * smoothstep(0.15, 1.0, Vector2(p.x, p.z).length())) * (0.6 + 0.4 * smoothstep(-0.02, 0.022, p.y)))
	return build()


func _ashes() -> void:
	var first := _p.size()
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.505, 0.985), Vector2(0.43, 0.995), Vector2(0.32, 1.012), Vector2(0.20, 1.030), Vector2(0.09, 1.040), Vector2(0.001, 1.045)]),
		[ASHES[0], ASHES[1], ASHES[2], ASHES[1], ASHES[2], ASHES[1]], 24)
	for i in range(first, _p.size()):                                               # raked, never level
		var q := _p[i].snapped(Vector3.ONE * 0.002)
		var in_ := 1.0 - pow(Vector2(q.x, q.z).length() / 0.505, 3.0)
		_p[i].y += (0.012 * sin(q.x * 13.0 + 1.0) * cos(q.z * 11.0) + 0.004 * _mark(q)) * in_
		_colors[i] = _colors[i] * (0.76 + 0.42 * _mark(q, 5.0))
	for i in 15:                                                                    # stalks burnt through
		var a := 2.39996 * i
		var c := radial(a) * 0.36 * sqrt((i + 0.5) / 15.0) + U * 1.035
		var d := radial(a * 1.7 + 0.6) * (0.07 + 0.05 * _mark(c)) + U * 0.02 * sin(i * 1.3)
		cord(PackedVector3Array([c - d, c + U * 0.012, c + d]), 0.0052, CHAR if i % 3 else Color("5c4a44"), BASE, 4)
	for i in 5:                                                                     # heads that are only black now
		var a := 1.9 * i + 0.4
		var c := radial(a) * (0.12 + 0.05 * i) + U * 1.046
		for k in 7:
			petal(c, Basis(U, TAU * k / 7.0 + i) * R, (U + radial(a + 1.0) * 0.4).normalized(), 0.036, 0.013, 0.7, 0.1 + 0.3 * sin(k * 2.0), [CHAR, Color("40363a"), Color("6a6064")], k, 0.4, 0.0, 2, 1)
	for i in 9:                                                                     # petals the fire has only singed
		var a := 2.39996 * i + 1.0
		var c := radial(a) * (0.10 + 0.034 * i) + U * 1.058
		petal(c, radial(a * 1.3), U, 0.034, 0.018, 0.5, -0.3, [CHAR, [Color("8f3a34"), Color("4b5c92"), Color("a8812f")][i % 3], Color("6d5a52")], i, 0.4, 0.1, 2, 2)


## Flowers taken off the day's travellers, hanging their heads over the edge of a woven basket.
func _basket() -> ArrayMesh:
	_wicker(0.200, 0.255, 0.33)
	var first := _p.size()
	turn(U * 0.26, PackedVector2Array([Vector2(0.235, -0.02), Vector2(0.10, 0.025), Vector2(0.001, 0.03)]), Color("3d4026"), 10)
	for i in 11:
		var a := 2.39996 * i
		var k := sqrt((i + 0.7) / 11.0)
		var out := radial(a)
		var low := out * 0.10 * k + U * 0.27
		var bend := out * (0.10 + 0.13 * k) + U * (0.43 - 0.06 * k + 0.03 * sin(i * 2.7))
		var top := out * (0.13 + 0.20 * k) + U * (0.415 - 0.115 * k * k + 0.02 * sin(i * 1.9))
		cord(PackedVector3Array([low, low.lerp(bend, 0.6) + U * 0.02, bend, top]), 0.0040, Color("7d8450") if i % 2 else Color("6b7a45"), BASE, 4)
		var kind: String = "PCMPCPMCPMC"[i]
		_plain = i % 3 != 0
		head(kind, top, ((top - bend).normalized() * 0.9 + out * 0.3 - U * 0.15).normalized(), i + 0.2, 1.10)
		frond(low.lerp(bend, 0.5), (out + radial(a + 1.2) * 0.8).normalized() * 0.12 + U * 0.02, 0.014, Color("77824a"), 0.7)
	_plain = false
	_wilt(first, 0.42)
	shade(first, func(p: Vector3): return smoothstep(0.25, 0.36, p.y + 0.5 * maxf(0.0, Vector2(p.x, p.z).length() - 0.2)))
	return build()


## A day without water: the colours go towards straw.
func _wilt(first: int, k: float) -> void:
	var dry := WILT.srgb_to_linear()
	for i in range(first, _p.size()):
		var c := _colors[i]
		var v := (c.r + c.g + c.b) / (dry.r + dry.g + dry.b)
		_colors[i] = c.lerp(Color(dry.r * v, dry.g * v, dry.b * v), k)


## A woven basket, r0 at its foot and r1 at its rim: rods over and under the stakes, a plaited rim, a bow to carry it by.
func _wicker(r0: float, r1: float, h: float) -> void:
	var first := _p.size()
	var stakes := 22
	var rows := []
	var cols := []
	for j in 12:
		var t := j / 11.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in stakes + 1:
			var over := (i + j) % 2 == 0
			row.append(radial(TAU * (i % stakes) / stakes) * (lerpf(r0, r1, sin(t * PI * 0.5)) + (0.007 if over else -0.006)) + U * h * t)
			tone.append(WICKER[2 if over and j % 3 else (1 if over else 0)])
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, BASE, true)
	turn(U * h * 0.85, PackedVector2Array([Vector2(r1 - 0.012, 0.045), Vector2(r1 - 0.016, 0.0), Vector2(0.001, -0.04)]), Color("4a3622"), 14)
	for k in 2:
		var path := PackedVector3Array()
		for i in 34:
			var a := TAU * i / 33.0
			path.append(radial(a) * (r1 + 0.009 * cos(a * 11.0 + PI * k)) + U * (h + 0.009 * sin(a * 11.0 + PI * k)))
		cord(path, 0.0095, WICKER[1 + k], BASE, 4)
		path = PackedVector3Array()
		for i in 19:
			var a := PI * i / 18.0
			path.append(Vector3(cos(a) * r1, h + sin(a) * 0.27, 0.0) + Vector3(0, 0.4, 1).normalized() * 0.008 * cos(a * 9.0 + PI * k) + Vector3(cos(a), sin(a), 0) * 0.007 * sin(a * 9.0 + PI * k))
		cord(path, 0.0085, WICKER[1 + k], BASE, 4)
	shade(first, func(p: Vector3): return 0.35 + 0.65 * smoothstep(-0.02, h * 0.6, p.y))


## What lies in the bowl at dusk before it is lit: the day's flowers, heaped.
func _pyre() -> ArrayMesh:
	turn(U * 1.02, PackedVector2Array([Vector2(0.45, 0.0), Vector2(0.30, 0.055), Vector2(0.12, 0.09), Vector2(0.001, 0.10)]), Color("4b5130"), 12)
	var first := _p.size()
	for i in 34:                                                                    # stalks and leaves, every way
		var a := 2.39996 * i + 0.8
		var c := radial(a) * 0.40 * sqrt((i + 0.5) / 34.0)
		c.y = 1.135 - 0.45 * c.length_squared()
		var d := radial(a * 1.9) * (0.10 + 0.05 * sin(i * 1.7))
		if i % 2:
			frond(c - d * 0.5, d * 1.5 + U * 0.012, 0.019, Color("7c8a4c") if i % 4 == 1 else Color("65763f"), 0.2)
		else:
			cord(PackedVector3Array([c - d, c + U * 0.014, c + d]), 0.0042, Color("8a9458"), BASE, 3)
	for i in 24:
		var a := 2.39996 * i
		var k := sqrt((i + 0.6) / 24.0)
		var c := radial(a) * 0.44 * k + U * (1.165 - 0.11 * k * k + 0.02 * sin(i * 2.1))
		var out := radial(a + 0.7 * sin(i * 1.7))
		_plain = i % 4 != 0
		head("PCMPCMPCPMC"[i % 11], c, (out * 0.75 + U * (0.6 + 0.4 * sin(i * 1.3))).normalized(), i + 0.6, 1.16)
	_plain = false
	_wilt(first, 0.30)
	shade(first, func(p: Vector3): return smoothstep(1.02, 1.16, p.y + 0.25 * Vector2(p.x, p.z).length()))
	return build()


## The table a traveller's things are laid out on: planks on two trestles, somebody's bag standing open, a folded shirt, the
## gate's register.
func _gate_table() -> ArrayMesh:
	_planks(Vector3(0, 0.825, 0), Vector3(1.6, 0.05, 0.7), 4, PLANK)
	for sx: float in [-0.56, 0.56]:
		board(Vector3(sx, 0.755, 0), Vector3(0.09, 0.085, 0.62), PLANK_OLD)
		for sz: float in [-1.0, 1.0]:
			var a := Vector3(sx, 0.72, sz * 0.15)
			var b := Vector3(sx, 0.0, sz * 0.30)
			var y := (a - b).normalized()
			board((a + b) * 0.5, Vector3(0.07, a.distance_to(b) + 0.02, 0.06), PLANK_OLD, Basis(R, y, R.cross(y)))
		board(Vector3(sx, 0.26, 0), Vector3(0.035, 0.075, 0.48), PLANK)
	board(Vector3(0, 0.26, 0), Vector3(1.24, 0.07, 0.035), PLANK)
	shade(0, func(p: Vector3): return 0.40 + 0.60 * smoothstep(0.0, 0.55, p.y) if p.y < 0.79 else 1.0)
	var first := _p.size()
	_open_bag()
	place(first, Transform3D(Basis(U, 0.22), Vector3(-0.40, 0.851, -0.02)))
	first = _p.size()
	_folded(Vector3(0.36, 0.075, 0.28), [Color("a9b7c4"), Color("d5dde2"), Color("eef1ef")])
	place(first, Transform3D(Basis(U, -0.12), Vector3(0.22, 0.851, 0.05)))
	first = _p.size()
	_register()
	place(first, Transform3D(Basis(U, 0.10), Vector3(0.59, 0.851, 0.02)))
	return build()


## A table top of n planks with a dark joint between them, each its own tone.
func _planks(p: Vector3, size: Vector3, n: int, col: Color) -> void:
	var w := size.z / n
	face(p + Vector3(-size.x, 0, -size.z) * 0.496 + U * size.y * 0.1, p + Vector3(-size.x, 0, size.z) * 0.496 + U * size.y * 0.1,
		p + Vector3(size.x, 0, size.z) * 0.496 + U * size.y * 0.1, p + Vector3(size.x, 0, -size.z) * 0.496 + U * size.y * 0.1, Color("3a271c"))
	for i in n:
		var off := 0.012 * sin(i * 2.4 + size.x)
		board(p + Vector3(off, 0.0015 * sin(i * 1.7), (i + 0.5) * w - size.z * 0.5), Vector3(size.x - absf(off) * 1.2, size.y, w - 0.006),
			col.lightened(0.07 * sin(i * 2.9 + 1.0)).darkened(0.05 * (i % 2)), Basis.IDENTITY, 0.007)


## A leather travelling bag with its mouth open, 0.42 wide: soft sides, straps, a brass frame, some linen showing.
func _open_bag() -> void:
	var first := _p.size()
	var rows := []
	var cols := []
	for j in 7:
		var t := j / 6.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 25:
			var a := TAU * i / 24.0
			var c := Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.55), signf(sin(a)) * pow(absf(sin(a)), 0.55))
			var belly := 1.0 + 0.10 * sin(t * PI) - 0.05 * t
			var sag := 0.012 * sin(a * 3.0 + t * 4.0) * sin(t * PI)
			row.append(Vector3(c.x * (0.205 * belly + sag), t * 0.245 + 0.010 * absf(cos(a)) * t, c.y * (0.115 * belly + sag)))
			tone.append((LEATHER[0] as Color).lerp(LEATHER[1], smoothstep(0.0, 0.5, t)).lerp(LEATHER[2], 0.55 * smoothstep(0.6, 1.0, t) + 0.12 * sin(a * 2.0 + 1.0)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, BASE, true)
	var mouth: PackedVector3Array = rows[6]
	cord(mouth, 0.0085, GILT, BRASS, 5)
	turn(U * 0.17, PackedVector2Array([Vector2(1.0, 0.0), Vector2(0.001, 0.02)]), Color("2c1a14"), 12, Basis.from_scale(Vector3(0.185, 1, 0.105)))
	first = _p.size()                                                               # linen and a book's back in its mouth
	_folded(Vector3(0.26, 0.07, 0.15), LINEN)
	place(first, Transform3D(Basis(F, 0.10), Vector3(-0.03, 0.20, 0.0)))
	board(Vector3(0.10, 0.245, 0.0), Vector3(0.045, 0.13, 0.13), Color("41607e"), Basis(F, -0.22), 0.006, BASE)
	for s: float in [-0.105, 0.105]:                                                # two straps with buckles down the front, a handle
		var path := PackedVector3Array()
		for q: Vector2 in [Vector2(0.245, 0.112), Vector2(0.18, 0.128), Vector2(0.09, 0.132), Vector2(0.02, 0.124)]:
			path.append(Vector3(s, q.x, q.y))
		_strap(path, 0.017, LEATHER[0])
		board(Vector3(s, 0.120, 0.137), Vector3(0.044, 0.034, 0.008), GILT, Basis.IDENTITY, 0.003, BRASS)
	var grip := PackedVector3Array()
	for i in 9:
		var a := PI * i / 8.0
		grip.append(Vector3(cos(a) * 0.075, 0.248 - sin(a) * 0.085, 0.122 + 0.030 * sin(a)))
	cord(grip, 0.0085, LEATHER[0], BASE, 5)


## A flat strap along a path, w half wide, lying on what is behind it.
func _strap(path: PackedVector3Array, w: float, col: Color) -> void:
	var rows := []
	var cols := []
	for p in path:
		rows.append(PackedVector3Array([p - R * w, p + F * 0.004, p + R * w]))
		cols.append(PackedColorArray([col.lightened(0.14), col, col.lightened(0.14)]))
	sheet(rows, cols)


## Cloth folded into a pile: four soft layers, their folds to the front.
func _folded(size: Vector3, tones: Array) -> void:
	var n := 4
	var h := size.y / n
	for k in n:
		var w := size.x * (1.0 - 0.03 * k) * 0.5
		var d := size.z * (1.0 - 0.04 * ((k * 2) % 3)) * 0.5
		var off := Vector3(0.006 * sin(k * 2.2), 0, 0.005 * cos(k * 3.1))
		var rows := []
		var cols := []
		for q: Vector3 in [Vector3(-d, h * 0.9, 0.4), Vector3(d * 0.86, h * 1.02, 1.0), Vector3(d * 0.98, h * 0.82, 0.9), Vector3(d, h * 0.45, 0.55), Vector3(d * 0.95, h * 0.06, 0.0)]:
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			for i in 7:
				var x := i / 3.0 - 1.0
				row.append(off + Vector3(x * w, k * h + q.y + 0.003 * sin(x * 5.0 + k * 2.0), q.x + 0.004 * cos(x * 4.0 + k)))
				tone.append((tones[0] as Color).lerp(tones[1], minf(q.z * 2.0, 1.0)).lerp(tones[2], maxf(0.0, q.z - 0.5) * 1.6 * (0.8 + 0.2 * sin(x * 4.0 + k))))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
		for s: float in [-1.0, 1.0]:
			face(off + Vector3(s * w, k * h, -d), off + Vector3(s * w, k * h, d * 0.95), off + Vector3(s * w, k * h + h * 0.9, d * 0.95), off + Vector3(s * w, k * h + h * 0.9, -d), tones[1])


## An open register, a pen across it: two bellies of pages, ruled lines, a dark cover under them.
func _register() -> void:
	board(Vector3(0, 0.008, 0), Vector3(0.36, 0.014, 0.25), Color("6d2f34"), Basis.IDENTITY, 0.004, BASE)
	for s: float in [-1.0, 1.0]:
		var rows := []
		var cols := []
		for j in 2:
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			for i in 6:
				var t := i / 5.0
				row.append(Vector3(s * t * 0.170, 0.016 + 0.020 * sin(PI * minf(t * 1.25 + 0.12, 1.0)) * (1.0 - 0.35 * t), (j - 0.5) * 0.232 * (1.0 if s > 0 else -1.0)))
				tone.append(Color("c8b48c").lerp(Color("f6ecd2"), smoothstep(0.0, 0.35, t)))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
		for i in 8:
			var z := -0.090 + i * 0.024
			var to := 0.140 - 0.05 * _mark(Vector3(i, s, 0))
			face(Vector3(s * 0.035, 0.0378, z - 0.0016), Vector3(s * 0.035, 0.0378, z + 0.0016), Vector3(s * to, 0.0325, z + 0.0016), Vector3(s * to, 0.0325, z - 0.0016), Color("7a6a62"))
	cord(PackedVector3Array([Vector3(0.02, 0.046, 0.07), Vector3(0.10, 0.046, 0.0), Vector3(0.18, 0.052, -0.09)]), 0.0032, Color("e9e2d2"), BASE, 4)
	frond(Vector3(0.12, 0.050, -0.02), Vector3(0.10, 0.016, -0.12), 0.014, Color("f3eee2"), 0.0)


# ---- the child's window and stall --------------------------------------------------------------------------------------

static func stall() -> ArrayMesh:
	return _once("stall", func(): return new()._stall())


static func window() -> ArrayMesh:
	return _once("window", func(): return new()._window())


static func herbs(fresh: bool) -> ArrayMesh:
	return _once("herbs %s" % fresh, func(): return new()._herbs(fresh))


static func herb_bud() -> ArrayMesh:
	return _once("herb_bud", func(): return new()._herb_bud())


static func ice_flower() -> ArrayMesh:
	return _once("ice_flower", func(): return new()._ice_flower())


## A flower folded out of square paper: every petal two flat halves on either side of a crease, the inner ones standing
## steeper; on a peeled stick with one folded leaf.
func paper_flower(c: Vector3, axis: Vector3, r: float, ink: Color, seed: float, layers := 2, stick := 0.0) -> void:
	var f := axis_basis(axis) * Basis(U, seed)
	var pale := ink.lerp(Color("fff6e4"), 0.38)
	for l in layers:
		var n := 6 if l < 3 else 5
		var size := r * (1.0 - 0.15 * l)
		var rise := 0.16 + 0.30 * l
		for k in n:
			var go := f * radial(TAU * (k + 0.5 * (l % 2)) / n)
			var side := go.cross(axis).normalized()
			var foot := c + axis * r * 0.03 * l
			var d := go * cos(rise) + axis * sin(rise)
			var up := axis * cos(rise) - go * sin(rise)
			var tip := foot + d * size + up * size * 0.10
			var belly := foot + d * size * 0.56
			var crease := belly - up * size * 0.09
			for s: float in [-1.0, 1.0]:
				var edge := belly + side * s * size * 0.34 + up * size * 0.07
				var tone := (pale if s > 0.0 else ink).darkened(0.10 * (l % 2))
				if s > 0.0:
					gradient(foot, crease, tip, edge, tone.darkened(0.22), tone)
				else:
					gradient(crease, foot, edge, tip, tone.darkened(0.22), tone)
	var knob := c + axis * r * (0.10 + 0.05 * layers)
	for k in 4:
		var a := f * radial(TAU * k / 4.0) * r * 0.13
		var b := f * radial(TAU * (k + 1) / 4.0) * r * 0.13
		face(c + a, c + b, knob, knob, Color("f3d27a") if ink.b > ink.r or ink.g < 0.5 else Color("c9702c"))
	if stick > 0.0:
		var low := c - axis * stick
		cord(PackedVector3Array([low, c - axis * r * 0.02]), 0.0030, Color("a9c08a"), BASE, 4)
		var at := c - axis * stick * 0.42
		var go := (f * radial(1.0) + axis * 0.7).normalized()
		var side := go.cross(axis).normalized() * r * 0.24
		face(at, at + go * r * 0.5 - side, at + go * r * 1.05, at + go * r * 0.5 + axis * r * 0.05, Color("6fa35c"))
		face(at, at + go * r * 0.5 + axis * r * 0.05, at + go * r * 1.05, at + go * r * 0.5 + side, Color("8bbd70"))


## A cooper's bucket, h high, r0 at its foot and r1 at its rim: staves, two iron bands, a bow of rope.
func _bucket(c: Vector3, r0: float, r1: float, h: float) -> void:
	var first := _p.size()
	var n := 13
	for k in n:
		var a := TAU * (k + 0.03) / n
		var b := TAU * (k + 0.97) / n
		var tone := PLANK.lightened(0.10 + 0.10 * sin(k * 2.7)).darkened(0.06 * (k % 3))
		var top := h * (1.0 + 0.012 * sin(k * 4.1))
		var p0 := radial(a) * r0
		var p1 := radial(b) * r0
		var p2 := radial(b) * r1 + U * top
		var p3 := radial(a) * r1 + U * top
		var i := _p.size()
		face(p0, p1, p2, p3, tone, TIMBER)
		grain(i, p0, U)
		face(p3 * Vector3(0.87, 1, 0.87), p3, p2, p2 * Vector3(0.87, 1, 0.87), tone.lightened(0.16))
		face(p2 * Vector3(0.87, 1, 0.87), p1 * Vector3(0.87, 1, 0.87), p0 * Vector3(0.87, 1, 0.87), p3 * Vector3(0.87, 1, 0.87), tone.darkened(0.35))
	turn(Vector3.ZERO, PackedVector2Array([Vector2(r0 * 0.985, h * 0.03), Vector2(r1 * 0.98, h * 0.97)]), Color("3a261a"), n)
	for t: float in [0.20, 0.76]:
		var r := lerpf(r0, r1, t)
		turn(Vector3.ZERO, PackedVector2Array([Vector2(r * 0.99, h * (t - 0.055)), Vector2(r + 0.005, h * (t - 0.05)), Vector2(r + 0.007, h * (t + 0.05)), Vector2(r * 1.01, h * (t + 0.055))]),
			[IRON_LOW, IRON_LIT, IRON_LIT, IRON_LOW], n)
	turn(U * h * 0.82, PackedVector2Array([Vector2(r1 * 0.92, 0.0), Vector2(0.001, 0.006)]), Color("5b4630"), 10)
	var rope := PackedVector3Array()
	for i in 11:
		var a := PI * i / 10.0
		rope.append(Vector3(cos(a) * r1 * 1.03, h * 0.93 - sin(a) * h * 0.52, sin(a) * r1 * 1.05 + 0.004))
	cord(rope, 0.0062, ROPE, BASE, 4)
	place(first, Transform3D(Basis(U, c.x * 5.0), c))


## Under the window: a table in a linen cloth with a red hem, two wooden buckets full of folded flowers, and between them the
## square papers, three flowers just finished and the bowl for the coins.
func _stall() -> ArrayMesh:
	for sx: float in [-0.56, 0.56]:
		for sz: float in [-0.23, 0.23]:
			board(Vector3(sx, 0.365, sz), Vector3(0.055, 0.73, 0.055), PLANK_OLD)
		board(Vector3(sx, 0.18, 0), Vector3(0.035, 0.05, 0.42), PLANK_OLD)
	board(Vector3(0, 0.18, 0), Vector3(1.09, 0.05, 0.03), PLANK_OLD)
	board(Vector3(0, 0.742, 0), Vector3(1.30, 0.036, 0.60), PLANK)
	shade(0, func(p: Vector3): return 0.35 + 0.65 * smoothstep(0.75, 0.25, p.y) if absf(p.z) < 0.29 else 1.0)
	_cloth(Vector3(0.665, 0.768, 0.315), 0.33)
	var heads := 0
	for s: float in [-1.0, 1.0]:
		var c := Vector3(0.40 * s, 0.768, -0.05)
		_bucket(c, 0.100, 0.128, 0.215)
		for i in 10:
			var a := 2.39996 * i + s
			var k := sqrt((i + 0.4) / 10.0)
			var lean := (U + radial(a) * (0.10 + 0.62 * k) + F * 0.06).normalized()
			var top := c + U * 0.17 + lean * (0.235 - 0.055 * k + 0.02 * sin(i * 2.3))
			var big := i == 1 and s > 0.0                                               # the one that is hardest to fold
			paper_flower(top, (lean + F * 0.42 + radial(a) * 0.25 * k).normalized(), 0.066 if big else 0.048, PAPERS[heads % 3], i * 0.9, 5 if big else 2, 0.17)
			heads += 1
	var first := _p.size()
	var y := 0.770
	for q: Array in [[Vector3(-0.115, y, 0.10), 0.25, 0], [Vector3(-0.02, y, 0.115), -0.12, 2], [Vector3(0.075, y, 0.095), 0.32, 1]]:
		for k in 4:                                                                     # papers, one colour a pile, none lying straight
			var b := Basis(U, float(q[1]) + 0.10 * sin(k * 2.6))
			var at: Vector3 = q[0] + U * (0.0032 * (k + 1)) + b.x * 0.003 * sin(k * 4.0)
			var tone: Color = (PAPERS[q[2]] as Color).lightened(0.10 * (k % 2) + 0.05)
			face(at - b.x * 0.040 - b.z * 0.040, at - b.x * 0.040 + b.z * 0.040, at + b.x * 0.040 + b.z * 0.040, at + b.x * 0.040 - b.z * 0.040, tone)
	for q: Array in [[Vector3(-0.17, 0.792, 0.215), Vector3(-0.5, 0.75, 0.55), 1], [Vector3(-0.05, 0.792, 0.225), Vector3(0.25, 0.8, 0.6), 0], [Vector3(0.12, 0.795, 0.220), Vector3(0.5, 0.7, 0.5), 2]]:
		paper_flower(q[0], (q[1] as Vector3).normalized(), 0.044, PAPERS[q[2]], q[0].x * 30.0, 2)
	turn(Vector3(0.0, y, -0.12), PackedVector2Array([Vector2(0.030, 0.0), Vector2(0.050, 0.012), Vector2(0.060, 0.038), Vector2(0.054, 0.040), Vector2(0.040, 0.016), Vector2(0.001, 0.012)]),
		[PLANK_OLD, PLANK, PLANK.lightened(0.2), PLANK.lightened(0.1), PLANK_OLD, PLANK_OLD], 12)
	for i in 5:
		turn(Vector3(0.0, y + 0.014 + 0.003 * i, -0.12) + radial(i * 2.1) * 0.017, PackedVector2Array([Vector2(0.012, 0.0), Vector2(0.012, 0.0028), Vector2(0.001, 0.0032)]), GILT.lightened(0.1 * (i % 2)), 8, Basis(R, 0.2 * sin(i)), BRASS)
	shade(first, func(_p0: Vector3): return 0.94)
	return build()


## A cloth over a table (half its size, the top's height), hanging over the front and both sides: soft folds, a sewn hem.
func _cloth(half: Vector3, drop: float) -> void:
	var line := PackedVector3Array()                                                # round the table from the back left to the back right
	var out := PackedVector3Array()
	var run := func(a: Vector3, b: Vector3, n: Vector3, k: int) -> void:
		for i in k:
			line.append(a.lerp(b, float(i) / k))
			out.append(n)
	run.call(Vector3(-half.x, 0, -half.z), Vector3(-half.x, 0, half.z - 0.03), -R, 9)
	for i in 4:
		var a := PI * 0.5 * i / 4.0
		line.append(Vector3(-half.x + 0.03 - 0.03 * cos(a), 0, half.z - 0.03 + 0.03 * sin(a)))
		out.append(Vector3(-cos(a), 0, sin(a)))
	run.call(Vector3(-half.x + 0.03, 0, half.z), Vector3(half.x - 0.03, 0, half.z), F, 26)
	for i in 4:
		var a := PI * 0.5 * i / 4.0
		line.append(Vector3(half.x - 0.03 + 0.03 * sin(a), 0, half.z - 0.03 + 0.03 * cos(a)))
		out.append(Vector3(sin(a), 0, cos(a)))
	run.call(Vector3(half.x, 0, half.z - 0.03), Vector3(half.x, 0, -half.z - 0.03), R, 10)
	var n := line.size()
	var rows := []
	var cols := []
	var at := [[-0.10, 0.0], [-0.012, 0.0], [0.004, 0.006], [0.012, 0.02], [0.016, 0.42], [0.020, 0.80], [0.021, 0.815], [0.022, 0.93], [0.023, 0.945], [0.024, 1.0]]
	for j in at.size():
		var t: float = at[j][1]
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in n:
			var w := cos(i * 1.37 + 1.1 * sin(i * 0.41)) * 0.6 + cos(i * 0.83 + 2.0) * 0.4
			var corner := maxf(0.0, 1.0 - minf(absf(i - 11.0), absf(i - 41.0)) / 3.0)
			var deep := 0.020 * smoothstep(0.03, 0.75, t)
			var p := line[i] + out[i] * (float(at[j][0]) + deep * (w + 1.0) + 0.030 * corner * t) + U * (half.y - drop * t * (1.0 + 0.10 * corner + 0.03 * sin(i * 0.9)))
			row.append(p)
			var lit := clampf(0.5 + 0.5 * w, 0.0, 1.0) if t > 0.03 else 0.8
			var c := (LINEN[0] as Color).lerp(LINEN[1], smoothstep(0.0, 0.55, lit)).lerp(LINEN[2], smoothstep(0.5, 1.0, lit))
			if j == 6 or j == 7:
				c = HEM.darkened(0.30 * (1.0 - lit))
			tone.append(c)
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	var top := half.y
	face(Vector3(-half.x + 0.09, top, -half.z), Vector3(-half.x + 0.09, top, half.z - 0.09), Vector3(half.x - 0.09, top, half.z - 0.09), Vector3(half.x - 0.09, top, -half.z), LINEN[2])
	var low: PackedVector3Array = rows[9]
	for i in range(12, 41, 3):                                                      # sewn above the hem: a red blossom, a blue one
		var c: Vector3 = (rows[4] as PackedVector3Array)[i].lerp((rows[5] as PackedVector3Array)[i], 0.62)
		_sewn(c + out[i] * 0.004, out[i], 0.017, HEM if i % 2 else Color("3f6fb8"))
	cord(low, 0.0026, LINEN[2], BASE, 3)


## Needlework lying flat on cloth or paint on a board: five rounded petals, a heart, two leaves; no line of its own.
func _sewn(c: Vector3, n: Vector3, r: float, ink: Color, heart := Color("f3c64a"), leaf_ := Color("5f8f58")) -> void:
	var first := _p.size()
	var side := U.cross(n).normalized()
	var up := n.cross(side)
	for k: float in [-1.0, 1.0]:
		var d := (side * k - up * 0.75).normalized() * r
		var x := d.cross(n).normalized() * r * 0.30
		face(c + d * 0.7, c + d * 1.35 - x, c + d * 2.0, c + d * 1.35 + x, leaf_.lightened(0.10 * k))
	for k in 5:
		var a := TAU * k / 5.0 + PI * 0.5
		var d := (side * cos(a) + up * sin(a)) * r
		var x := (up * cos(a) - side * sin(a)) * r * 0.44
		var m := c + n * 0.0006
		face(m, m + d * 0.62 - x, m + d * 1.02 - x * 0.45, m + d * 1.02 + x * 0.45, ink)
		face(m, m + d * 1.02 + x * 0.45, m + d * 0.62 + x, m, ink.lightened(0.12))
	var q := r * 0.24
	face(c + n * 0.0012 - side * q, c + n * 0.0012 - up * q, c + n * 0.0012 + side * q, c + n * 0.0012 + up * q, heart)
	unlined(first)


## The child's window, foot at the street: a frame with two lights, half-drawn curtains behind the glass, a deep sill, two
## shutters painted with the flowers nobody may grow, a box of herbs and peppers under it.
func _window() -> ArrayMesh:
	var wood := Color("6d4c36")
	var z := 0.012
	for s: float in [-1.0, 1.0]:                                                    # glass: the sky in its upper half, the dark room below
		var x0 := 0.012 if s > 0.0 else -0.46
		var x1 := 0.46 if s > 0.0 else -0.012
		gradient(Vector3(x0, 1.25, z), Vector3(x1, 1.25, z), Vector3(x1, 1.78, z), Vector3(x0, 1.78, z), Color("1f2733"), Color("35475a"))
		gradient(Vector3(x0, 1.78, z), Vector3(x1, 1.78, z), Vector3(x1, 2.25, z), Vector3(x0, 2.25, z), Color("35475a"), Color("6d8ba0"))
		var rows := []
		var cols := []
		for j in 5:                                                                 # a curtain tied back to its side
			var t := j / 4.0
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			var wide := lerpf(0.30, 0.10, smoothstep(0.0, 0.72, t)) + 0.06 * smoothstep(0.72, 1.0, t)
			for i in 9:
				var u := i / 8.0
				row.append(Vector3(s * (0.46 - wide * u), lerpf(2.25, 1.26, t), z + 0.004 + 0.004 * cos(i * PI)))
				tone.append(Color("a8a08e") if i % 2 else Color("e2d9c4"))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
	unlined(0)
	for y: float in [1.225, 2.275]:
		board(Vector3(0, y, 0.040), Vector3(1.05, 0.075, 0.075), wood)
	for x: float in [-0.49, 0.0, 0.49]:
		board(Vector3(x, 1.75, 0.036), Vector3(0.065 if x else 0.05, 1.0, 0.066), wood)
	for s: float in [-1.0, 1.0]:
		board(Vector3(s * 0.245, 1.92, 0.030), Vector3(0.43, 0.030, 0.034), wood.lightened(0.05))
	board(Vector3(0, 1.172, 0.120), Vector3(1.22, 0.050, 0.255), wood.lightened(0.16))
	board(Vector3(0, 1.135, 0.09), Vector3(1.06, 0.030, 0.14), wood)
	for s: float in [-1.0, 1.0]:
		var first := _p.size()
		_shutter(s)
		place(first, Transform3D(Basis(U, 0.12 * s), Vector3(s * 0.745, 1.75, 0.052)))
	var box := _p.size()
	_herb_box()
	place(box, Transform3D(Basis.IDENTITY, Vector3(0, -0.075, 0.125)))              # clear of the sill, so that the leaves see the sky
	return build()


## One shutter, 0.44 by 1.06, round its own middle: three boards, two ledges, painted by a child's mother.
func _shutter(s: float) -> void:
	var paint_ := Color("3f7f86")
	for i in 3:
		board(Vector3((i - 1) * 0.146, 0, 0), Vector3(0.142, 1.06, 0.028), paint_.lightened(0.05 * sin(i * 2.2 + s)), Basis.IDENTITY, 0.006, BRUSH)
	for y: float in [-0.43, 0.43]:
		board(Vector3(0, y, 0.020), Vector3(0.42, 0.075, 0.018), paint_.lightened(0.14), Basis.IDENTITY, 0.005, BRUSH)
		for x: float in [-0.15, 0.15]:
			bead(Vector3(x, y, 0.031), 0.009, 0.007, IRON_LOW)
	var first := _p.size()
	var z := 0.0158
	var stem := PackedVector3Array()
	for i in 9:
		var t := i / 8.0
		stem.append(Vector3(0.045 * sin(t * 5.0 + 0.4) * s, lerpf(-0.36, 0.24, t), z))
	for i in 8:
		var a := stem[i]
		var b := stem[i + 1]
		face(a - R * 0.0055, a + R * 0.0055, b + R * 0.0045, b - R * 0.0045, Color("bcd08a"))
	for i in 7:                                                                     # leaves in pairs that shrink upwards
		var p := stem[i + 1]
		for k: float in [-1.0, 1.0]:
			var d := Vector3(k * 0.80, 0.55, 0).normalized() * (0.082 - 0.007 * i)
			var x := Vector3(-d.y, d.x, 0) * 0.30
			face(p, p + d * 0.5 - x, p + d, p + d * 0.5, Color("9fc27c"))
			face(p, p + d * 0.5, p + d, p + d * 0.5 + x, Color("7fae72"))
	unlined(first)
	var inks := [Color("e2523f"), Color("f4c23c"), Color("f6efe0"), Color("a57ed2")]
	var spots := [Vector3(0.02, 0.28, 0.066), Vector3(-0.115, 0.115, 0.052), Vector3(0.115, 0.03, 0.050), Vector3(-0.095, -0.135, 0.044), Vector3(0.105, -0.225, 0.040)]
	for i in spots.size():
		var q: Vector3 = spots[i]
		_sewn(Vector3(q.x * s, q.y, z + 0.001), F, q.z, inks[(i + int(s + 1.0)) % 4], Color("e0962c") if (i + int(s + 1.0)) % 4 != 1 else Color("a4552a"), Color("7fae72"))


func _herb_box() -> void:
	var wood := Color("8f6547")
	for k in 2:
		board(Vector3(0, 0.970 + 0.098 * k, 0.312), Vector3(1.0, 0.094, 0.020), wood.lightened(0.07 * k), Basis.IDENTITY, 0.005)
		for s: float in [-1.0, 1.0]:
			board(Vector3(s * 0.490, 0.970 + 0.098 * k, 0.205), Vector3(0.020, 0.094, 0.20), wood.darkened(0.05), Basis.IDENTITY, 0.005)
	board(Vector3(0, 1.122, 0.312), Vector3(1.03, 0.016, 0.034), wood.lightened(0.18), Basis.IDENTITY, 0.004)
	for s: float in [-0.36, 0.36]:                                                  # two brackets out of the wall carry it
		board(Vector3(s, 0.905, 0.10), Vector3(0.040, 0.034, 0.46), PLANK_OLD, Basis.IDENTITY, 0.005)
		board(Vector3(s, 0.79, 0.04), Vector3(0.034, 0.34, 0.034), PLANK_OLD, Basis(R, 0.78), 0.005)
	face(Vector3(-0.48, 1.095, 0.105), Vector3(-0.48, 1.095, 0.302), Vector3(0.48, 1.095, 0.302), Vector3(0.48, 1.095, 0.105), Color("4a3326"))
	for i in 9:
		_sewn(Vector3(-0.40 + i * 0.10, 1.018, 0.3235), F, 0.021, [Color("f4e8cc"), Color("e7b13c")][i % 2], Color("c4643a"), Color("c9d3a0"))


## The herbs in the box, round the middle of its soil (SOIL up from the window's foot): long soft leaves lying over its rim
## for want of water, and three peppers; fresh: the same bed after her rain, upright and full.
func _herbs(fresh: bool) -> ArrayMesh:
	for i in 13:
		var c := Vector3(-0.44 + i * 0.0735, 0.0, 0.205 + 0.045 * sin(i * 2.4))
		for k in 6:
			var a := TAU * k / 6.0 + i * 0.9
			var out := radial(a)
			var tall := (0.165 if fresh else 0.140) * (1.0 + 0.22 * sin(i * 3.1 + k * 1.7))
			var d := (out * (0.55 if fresh else 0.80) + U * (1.0 if fresh else 0.90) + F * 0.25).normalized() * tall
			frond(c + out * 0.008, d, 0.021 if fresh else 0.017, [Color("6fae4a"), Color("57933f"), Color("86b65a")][(i + k) % 3] if fresh else [Color("7a9a4c"), Color("668a45"), Color("94a35c")][(i + k) % 3],
				0.12 if fresh else 0.80, out)
	for i in _p.size():                                                              # what hangs over the box lies on its rim
		var over := maxf(smoothstep(0.25, 0.30, _p[i].z), smoothstep(0.43, 0.47, absf(_p[i].x)))
		_p[i].y = maxf(_p[i].y, 0.062 * over)
	for x: float in ([] if fresh else [-0.31, -0.02, 0.27]):                        # peppers, over the rim
		var c := Vector3(x, 0.038, 0.330)
		cord(PackedVector3Array([c + Vector3(0, 0.0, -0.05), c + Vector3(0, 0.025, -0.012), c]), 0.0034, Color("6b8a3e"), BASE, 4)
		turn(c, PackedVector2Array([Vector2(0.004, -0.092), Vector2(0.013, -0.066), Vector2(0.021, -0.028), Vector2(0.019, -0.006), Vector2(0.006, 0.003)]),
			[Color("f07a4c"), Color("d63a2c"), Color("cf2f2a"), Color("a8232a"), Color("6b8a3e")], 8, Basis(F, 0.14 * sin(x * 20.0)))
	shade(0, func(p: Vector3): return smoothstep(-0.017, 0.063, p.y + 0.4 * maxf(0.0, p.z - 0.26)))
	return build()


## The bud her water brought up: a stem, two leaves, one closed flower of a pale violet; round its own foot.
func _herb_bud() -> ArrayMesh:
	cord(PackedVector3Array([Vector3(0, -0.10, 0), Vector3(0.004, -0.02, 0.003), Vector3(0, 0.055, 0)]), 0.0042, Color("7fb055"), BASE, 5)
	for s: float in [-1.0, 1.0]:
		frond(Vector3(0, -0.015, 0), Vector3(s * 0.055, 0.040, 0.012), 0.013, Color("86b65a"), 0.2)
	turn(Vector3(0, 0.055, 0), PackedVector2Array([Vector2(0.006, -0.012), Vector2(0.018, 0.004), Vector2(0.021, 0.020), Vector2(0.015, 0.040)]), [Color("6f9f48"), Color("7fae52"), Color("9cc26a"), Color("a9cb7a")], 9)
	for k in 5:
		petal(Vector3(0, 0.066, 0) + radial(TAU * k / 5.0) * 0.007, radial(TAU * k / 5.0), U, 0.062, 0.019, 1.42, 1.72, [Color("b9a5d8"), Color("dccdf0"), Color("f6eefb")], k, 0.7, 0.0, 2, 3, 0.94)
	return build()


## The flower she makes of ice: clear petals in three rounds, each with its fine white veins and a white edge, two leaves,
## the foot frozen to the sill. COLOR.a says how much of it one sees (ice_paint).
func _ice_flower() -> ArrayMesh:
	var clear := Color(0.72, 0.90, 1.0, 0.30)
	var white := Color(0.97, 1.0, 1.0, 0.92)
	var c := U * 0.088
	for l in 3:
		var n: int = [7, 6, 4][l]
		for k in n:
			var go := radial(TAU * (k + 0.5 * l) / n)
			var long: float = [0.082, 0.064, 0.044][l]
			_ice_blade(c + U * 0.004 * l, go, U, long, long * 0.36, [0.30, 0.75, 1.15][l], [-0.10, 0.45, 1.0][l], clear, white)
	bead(c + U * 0.012, 0.011, 0.011, white)
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.030, 0.0), Vector2(0.018, 0.007), Vector2(0.0055, 0.016), Vector2(0.0045, 0.086)]), [white, Color(0.8, 0.94, 1.0, 0.7), Color(0.8, 0.94, 1.0, 0.6), white], 8)
	for s: float in [-1.0, 1.0]:
		_ice_blade(U * 0.026, Vector3(s, 0, 0.35).normalized(), U, 0.060, 0.013, 0.95, 0.15, clear, white)
	for i in 9:                                                                     # frost that has crept out on the wood
		var d := radial(TAU * i / 9.0 + 0.2) * (0.040 + 0.012 * sin(i * 2.6))
		var x := d.cross(U) * 0.16
		face(d * 0.45 + U * 0.0015, d * 0.75 - x + U * 0.0015, d + U * 0.001, d * 0.75 + x + U * 0.0015, Color(0.93, 0.98, 1.0, 0.55))
	return build()


## One blade of ice: a clear skin, a bright line down its middle, veins to either side, a white rim.
func _ice_blade(c: Vector3, go: Vector3, to: Vector3, long: float, wide: float, rise: float, fall: float, clear: Color, white: Color) -> void:
	var side := go.cross(to).normalized()
	var at := func(s: float, t: float, lift := 0.0) -> Vector3:
		var a := lerpf(rise, fall, t * 0.5)
		var d := go * cos(a) + to * sin(a)
		var n := to * cos(a) - go * sin(a)
		return c + d * long * t + side * s * wide * pow(sin(PI * lerpf(0.06, 0.97, t)), 0.8) + n * (lift + 0.18 * wide * s * s)
	var rows := []
	var cols := []
	for j in 6:
		var t := j / 5.0
		rows.append(PackedVector3Array([at.call(-1.0, t), at.call(-0.82, t), at.call(0.0, t), at.call(0.82, t), at.call(1.0, t)]))
		var in_ := clear.lerp(white, 0.35 * (1.0 - t) + 0.25 * smoothstep(0.7, 1.0, t))
		cols.append(PackedColorArray([white, in_, in_.lerp(white, 0.35), in_, white]))
	sheet(rows, cols)
	for i in 5:
		var t := 0.18 + 0.14 * i
		for s: float in [-1.0, 1.0]:
			var a: Vector3 = at.call(0.0, t, 0.0006)
			var b: Vector3 = at.call(0.80 * s, minf(t + 0.20, 0.98), 0.0006)
			var x := go * long * 0.010
			face(a - x, a + x, b + x * 0.4, b - x * 0.4, Color(white, 0.75))


static func ice_paint() -> StandardMaterial3D:
	if not _ice:
		_ice = _clear(false)
	return _ice


## What a lamp shows of its light: the pane's own colours (_pane) times this one.
static func pane_paint(light: Color) -> StandardMaterial3D:
	var m := _clear(true)
	m.albedo_color = light
	return m


static func _clear(solid: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not solid:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func puddle() -> ArrayMesh:
	return _once("puddle", func(): return new()._puddle())


static func lump() -> ArrayMesh:
	return _once("lump", func(): return new()._lump())


## What is left of it in the morning: a film of water on the wood, a drop beside it.
func _puddle() -> ArrayMesh:
	for q: Array in [[Vector3.ZERO, 0.118, 0.074, 0.0], [Vector3(0.150, 0, 0.040), 0.026, 0.020, 2.0]]:
		var rows := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		var cols := [PackedColorArray(), PackedColorArray(), PackedColorArray(), PackedColorArray()]
		for i in 25:
			var a := TAU * i / 24.0
			var w := 1.0 + 0.16 * sin(a * 2.0 + 0.7 + q[3]) + 0.09 * sin(a * 5.0 + 1.0)
			for j in 4:
				var k: float = [1.0, 0.90, 0.72, 0.0][j]
				rows[j].append(q[0] + Vector3(cos(a) * float(q[1]) * w * k, [0.0006, 0.0034, 0.0040, 0.0040][j], sin(a) * float(q[2]) * w * k))
				var sky := 0.5 + 0.5 * sin(a - 0.8)
				cols[j].append([Color(0.90, 0.97, 1.0, 0.75), Color(0.30, 0.42, 0.52, 0.55), Color(0.52, 0.68, 0.80, 0.34 + 0.25 * sky), Color(0.62, 0.78, 0.90, 0.36)][j])
		sheet(rows, cols, BASE, true)
	return build()


## What an ice cast on the wet sill leaves: a knobbly lump, white inside.
func _lump() -> ArrayMesh:
	for q: Array in [[Vector3(0, 0.0, 0), 0.088, 0.078], [Vector3(0.062, 0.0, 0.026), 0.045, 0.052], [Vector3(-0.058, 0.0, 0.030), 0.036, 0.036]]:
		var first := _p.size()
		var r: float = q[1]
		var h: float = q[2]
		turn(q[0], PackedVector2Array([Vector2(r, 0.0), Vector2(r * 1.02, h * 0.38), Vector2(r * 0.74, h * 0.80), Vector2(r * 0.30, h * 1.0), Vector2(0.001, h * 0.96)]),
			[Color(0.95, 0.99, 1.0, 0.85), Color(0.70, 0.88, 0.98, 0.55), Color(0.84, 0.95, 1.0, 0.70), Color(0.97, 1.0, 1.0, 0.90), Color(0.90, 0.97, 1.0, 0.85)], 9)
		for i in range(first, _p.size()):
			var s := _p[i].snapped(Vector3.ONE * 0.002)
			_p[i] += Vector3(_mark(s) - 0.5, 0.0, _mark(s, 1.0) - 0.5) * r * 0.34
			var c := _colors[i]
			_colors[i] = Color(c.r, c.g, c.b, clampf(c.a * (0.75 + 0.5 * _mark(s, 2.0)), 0.0, 1.0))
	return build()


# ---- the belfry's notice -----------------------------------------------------------------------------------------------

static func notice() -> ArrayMesh:
	return _once("notice", func(): return new()._notice())


## The board at the belfry's foot, and on it the sheet that asks for somebody: no face, only a shawl, pale, with a row of
## small white flowers along its edge. Its corners have curled.
func _notice() -> ArrayMesh:
	var wood := Color("745239")
	for s: float in [-1.0, 1.0]:
		board(Vector3(s * 0.705, 1.21, -0.012), Vector3(0.085, 2.42, 0.085), wood)
		board(Vector3(s * 0.705, 0.05, -0.012), Vector3(0.13, 0.10, 0.13), wood.darkened(0.15))
		board(Vector3(s * 0.46, 2.29, -0.012), Vector3(0.05, 0.42, 0.045), wood.darkened(0.1), Basis(F, s * 0.80), 0.006)
	for i in 5:
		board(Vector3((i - 2) * 0.266, 1.65 + 0.004 * sin(i * 2.0), 0.0), Vector3(0.262, 1.00, 0.034), Color("8d6a4c").lightened(0.06 * sin(i * 2.6)), Basis.IDENTITY, 0.006)
	for y: float in [2.165, 1.135]:
		board(Vector3(0, y, 0.012), Vector3(1.36, 0.075, 0.062), wood)
	for s: float in [-1.0, 1.0]:                                                    # a little roof against the rain
		for k in 3:
			board(Vector3(0, 2.50 - 0.052 * k, s * (0.045 + 0.082 * k)), Vector3(1.70, 0.022, 0.115), Color("6a4a3a").lightened(0.05 * sin(k * 3.0 + s)), Basis(R, s * 0.56), 0.005)
	board(Vector3(0, 2.535, 0), Vector3(1.74, 0.030, 0.055), wood.lightened(0.1))
	shade(0, func(p: Vector3): return 0.55 + 0.45 * smoothstep(0.0, 0.5, p.y) if p.y < 2.2 else 1.0)
	# somebody else's old notice, half under it
	var first := _p.size()
	_paper(0.30, 0.40, Color("d6c6a2"), 0.4)
	for i in 7:
		_stroke(-0.11, 0.135 - i * 0.040, 0.215 - 0.07 * _mark(Vector3(i, 1, 0)), 0.0042, Color("7b6a58"), i)
	turn(Vector3(0.085, -0.150, 0.010), PackedVector2Array([Vector2(0.026, 0.0), Vector2(0.024, 0.006), Vector2(0.014, 0.007), Vector2(0.001, 0.005)]), Color("a5342f"), 10, Basis(R, PI * 0.5))
	place(first, Transform3D(Basis(F, 0.09), Vector3(-0.40, 1.62, 0.022)))
	first = _p.size()
	_paper(0.48, 0.64, Color("f0e4c6"), 1.0)
	_drawn_shawl(Vector3(0, 0.075, 0.0065))
	_stroke(-0.145, 0.262, 0.29, 0.0095, Color("54463f"), 3)
	for i in 4:
		_stroke(-0.165, -0.135 - i * 0.036, 0.33 - 0.055 * i, 0.0050, Color("6b5a50"), i + 9)
	place(first, Transform3D(Basis(F, -0.025), Vector3(0.12, 1.675, 0.026)))
	return build()


## A sheet of paper w by h round its own middle, nailed at the top; curl: how far its corners have come off the wood.
func _paper(w: float, h: float, col: Color, curl: float) -> void:
	var rows := []
	var cols := []
	for j in 9:
		var v := j / 4.0 - 1.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 9:
			var u := i / 4.0 - 1.0
			var off := maxf(0.0, absf(u) + absf(v) - 1.35) / 0.65
			var lift := curl * (0.052 if v < 0.0 else 0.018) * off * off
			row.append(Vector3(u * w * 0.5 - signf(u) * lift * 0.55, v * h * 0.5 - signf(v) * lift * 0.55, 0.004 + 0.003 * sin(u * 3.0 + v * 2.0) * curl + lift))
			tone.append(col.darkened(0.16 * maxf(absf(u), absf(v)) ** 6.0).lightened(0.35 * off).darkened(0.04 * sin(u * 7.0) * sin(v * 5.0)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	for s: float in [-1.0, 1.0]:
		bead(Vector3(s * w * 0.40, h * 0.455, 0.010), 0.008, 0.006, IRON_LIT)


## A line of writing nobody has to read: brush words of uneven length from x on, `long` in all.
func _stroke(x: float, y: float, long: float, thick: float, ink: Color, seed: int) -> void:
	var first := _p.size()
	var at := x
	var k := 0
	while at < x + long:
		var w := lerpf(0.020, 0.052, _mark(Vector3(seed, k, 1)))
		var e := minf(at + w, x + long)
		var up := thick * lerpf(0.6, 1.0, _mark(Vector3(seed, k, 2)))
		face(Vector3(at, y - up * 0.7, 0.0085), Vector3(e, y - up * 0.35, 0.0085), Vector3(e, y + up * 0.35, 0.0085), Vector3(at, y + up, 0.0085), ink.lightened(0.25 * _mark(Vector3(seed, k, 3))))
		at = e + 0.012
		k += 1
	unlined(first)


## The drawing: the shawl hung up by two corners, coloured with thin blue, a white flower at every fold's foot.
func _drawn_shawl(c: Vector3) -> void:
	var first := _p.size()
	var n := 9
	var top := PackedVector3Array()
	var low := PackedVector3Array()
	for i in n + 1:
		var u := 2.0 * i / n - 1.0
		top.append(c + Vector3(u * 0.150, 0.100 - 0.030 * (1.0 - u * u), 0))
		low.append(c + Vector3(u * 0.178, -0.105 + 0.032 * u * u + (0.007 if i % 2 else -0.007), 0))
	var ink := Color("4a5a78")
	for i in n:
		var blue := Color("a9c9dd") if i % 2 else Color("cfe2ea")
		gradient(low[i], low[i + 1], top[i + 1], top[i], blue.lightened(0.15), blue.darkened(0.08))
	var line := func(a: Vector3, b: Vector3, w: float) -> void:
		var x := (b - a).cross(F).normalized() * w
		face(a - x + F * 0.0008, b - x * 0.6 + F * 0.0008, b + x * 0.6 + F * 0.0008, a + x + F * 0.0008, ink)
	for i in n:
		line.call(top[i], top[i + 1], 0.0026)
		line.call(low[i], low[i + 1], 0.0026)
	line.call(top[0], low[0], 0.0026)
	line.call(top[n], low[n], 0.0026)
	for i in range(1, n):
		line.call(low[i], low[i].lerp(top[i], 0.35 + 0.3 * _mark(Vector3(i, 2, 5))), 0.0018)
	unlined(first)
	for i in n:
		_sewn((low[i] + low[i + 1]) * 0.5 + U * 0.022 + F * 0.0014, F, 0.0125, Color("ffffff"), Color("e8b84c"), Color("6f9a86"))


# ---- the inn's room ----------------------------------------------------------------------------------------------------

static func desk() -> ArrayMesh:
	return _once("desk", func(): return new()._desk())


static func bag() -> ArrayMesh:
	return _once("bag", func(): return new()._bag())


## A small writing desk, 0.9 by 0.55, 0.77 high: turned legs, a drawer, a candle in a brass dish (its flame is a hearth
## node at 0.91), an inkwell with its pen.
func _desk() -> ArrayMesh:
	var wood := Color("8a5f40")
	for sx: float in [-0.385, 0.385]:
		for sz: float in [-0.215, 0.215]:
			board(Vector3(sx, 0.655, sz), Vector3(0.056, 0.19, 0.056), wood.darkened(0.06), Basis.IDENTITY, 0.005)
			turn(Vector3(sx, 0, sz), PackedVector2Array([Vector2(0.018, 0.0), Vector2(0.024, 0.03), Vector2(0.017, 0.07), Vector2(0.020, 0.13), Vector2(0.027, 0.17), Vector2(0.019, 0.21),
				Vector2(0.026, 0.40), Vector2(0.018, 0.50), Vector2(0.027, 0.53), Vector2(0.024, 0.565)]), wood, 9)
	for s: float in [-1.0, 1.0]:
		board(Vector3(0, 0.665, s * 0.222), Vector3(0.72, 0.13, 0.022), wood.darkened(0.10), Basis.IDENTITY, 0.004)
		board(Vector3(s * 0.392, 0.665, 0), Vector3(0.022, 0.13, 0.38), wood.darkened(0.10), Basis.IDENTITY, 0.004)
		board(Vector3(s * 0.385, 0.15, 0), Vector3(0.026, 0.034, 0.38), wood, Basis.IDENTITY, 0.005)
	board(Vector3(0, 0.15, 0), Vector3(0.76, 0.034, 0.026), wood, Basis.IDENTITY, 0.005)
	board(Vector3(0, 0.665, 0.236), Vector3(0.44, 0.098, 0.014), wood.lightened(0.10), Basis.IDENTITY, 0.005)
	turn(Vector3(0, 0.665, 0.242), PackedVector2Array([Vector2(0.007, 0.0), Vector2(0.007, 0.012), Vector2(0.016, 0.020), Vector2(0.015, 0.029), Vector2(0.001, 0.034)]), GILT, 9, Basis(R, PI * 0.5), BRASS)
	shade(0, func(p: Vector3): return 0.45 + 0.55 * smoothstep(0.75, 0.35, p.y) * smoothstep(-0.05, 0.25, p.y))
	_planks(Vector3(0, 0.747, 0), Vector3(0.92, 0.034, 0.57), 3, wood.lightened(0.08))
	var c := Vector3(0.30, 0.766, -0.12)
	turn(c, PackedVector2Array([Vector2(0.040, 0.0), Vector2(0.066, 0.006), Vector2(0.078, 0.020), Vector2(0.074, 0.021), Vector2(0.060, 0.010), Vector2(0.030, 0.009)]), GILT, 14, Basis.IDENTITY, BRASS)
	turn(c, PackedVector2Array([Vector2(0.030, 0.008), Vector2(0.031, 0.034), Vector2(0.027, 0.036)]), GILT, 12, Basis.IDENTITY, BRASS)
	hoop(c + Vector3(0.088, 0.024, 0), 0.017, 0.0036, GILT, Basis(R, PI * 0.5), 10)
	turn(c, PackedVector2Array([Vector2(0.034, 0.010), Vector2(0.029, 0.030), Vector2(0.0245, 0.060), Vector2(0.0245, 0.124), Vector2(0.021, 0.131), Vector2(0.010, 0.126), Vector2(0.001, 0.125)]),
		[Color("cdb88c"), Color("e6d6ae"), Color("f0e4c4"), Color("fff3d2"), Color("fff6dc"), Color("f6dca0"), Color("f0cf8c")], 11)
	for i in 4:                                                                     # wax that has run down
		var a := 1.7 * i + 0.3
		var y := 0.075 + 0.018 * sin(i * 2.2)
		cord(PackedVector3Array([c + radial(a) * 0.022 + U * 0.127, c + radial(a) * 0.0265 + U * 0.112, c + radial(a) * 0.0265 + U * y]), 0.0042, Color("fbeecb"), BASE, 4)
		bead(c + radial(a) * 0.0270 + U * y, 0.0062, 0.0080, Color("fbeecb"))
	cord(PackedVector3Array([c + U * 0.124, c + U * 0.142]), 0.0016, CHAR, BASE, 4)
	turn(Vector3(-0.27, 0.766, -0.13), PackedVector2Array([Vector2(0.030, 0.0), Vector2(0.034, 0.010), Vector2(0.032, 0.030), Vector2(0.016, 0.040), Vector2(0.017, 0.052), Vector2(0.013, 0.053), Vector2(0.001, 0.044)]),
		[Color("2c3d58"), Color("3d587c"), Color("4a6b92"), Color("3d587c"), Color("6f90b2"), Color("26344a"), Color("151c2a")], 11)
	cord(PackedVector3Array([Vector3(-0.27, 0.812, -0.13), Vector3(-0.292, 0.880, -0.146), Vector3(-0.335, 0.955, -0.170)]), 0.0022, Color("e8dcc4"), BASE, 4)
	frond(Vector3(-0.283, 0.850, -0.140), Vector3(-0.072, 0.135, -0.042), 0.018, Color("f1ebdf"), -0.10, F)
	return build()


## Her travelling bag set down, 0.42 wide, closed: a soft leather body, the flap with its two straps, a brass lock, the grip.
func _bag() -> ArrayMesh:
	var rows := []
	var cols := []
	for j in 8:
		var t := j / 7.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 25:
			var a := TAU * i / 24.0
			var c := Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.5), signf(sin(a)) * pow(absf(sin(a)), 0.5))
			var round_ := pow(maxf(0.0, 1.0 - pow(2.0 * t - 1.0, 6.0)), 0.5) if t > 0.5 else 1.0 - 0.10 * pow(1.0 - 2.0 * t, 4.0)
			var full := (1.0 + 0.07 * sin(t * PI)) * maxf(round_, 0.02)
			row.append(Vector3(c.x * 0.20 * full, t * 0.29 + 0.006 * sin(a * 2.0) * t, c.y * 0.100 * full))
			tone.append((LEATHER[0] as Color).lerp(LEATHER[1], smoothstep(0.0, 0.45, t)).lerp(LEATHER[2], 0.5 * smoothstep(0.55, 1.0, t) + 0.10 * sin(a * 3.0 + 1.0)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, BASE, true)
	var flap := []
	var tones := []
	for j in 7:                                                                     # over the top and down the front to a rounded edge
		var t := j / 6.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 11:
			var u := i / 5.0 - 1.0
			var down := lerpf(0.0, 0.145 - 0.050 * pow(absf(u), 3.0), maxf(0.0, (t - 0.34) / 0.66))
			var z := lerpf(-0.045, 0.098, smoothstep(0.0, 0.42, t)) + 0.014 * smoothstep(0.35, 0.8, t)
			row.append(Vector3(u * (0.198 - 0.012 * t), 0.297 - 0.034 * smoothstep(0.18, 0.40, t) - down, z + 0.004 * sin(u * 6.0) * t))
			tone.append((LEATHER[1] as Color).lerp(LEATHER[2], 0.55 * (1.0 - t)).darkened(0.05 * absf(u) + (0.22 if j == 6 else 0.0)))
		flap.append(row)
		tones.append(tone)
	sheet(flap, tones)
	cord(flap[6], 0.0030, LEATHER[2], BASE, 4)
	for s: float in [-0.105, 0.105]:
		_strap(PackedVector3Array([Vector3(s, 0.300, 0.02), Vector3(s, 0.272, 0.108), Vector3(s, 0.200, 0.120), Vector3(s, 0.120, 0.121), Vector3(s, 0.072, 0.116)]), 0.016, LEATHER[0])
		for q: Vector3 in [Vector3(0, 0.148, 0.125), Vector3(0, 0.114, 0.125)]:
			board(Vector3(s, q.y, q.z), Vector3(0.046, 0.008, 0.007), GILT, Basis.IDENTITY, 0.002, BRASS)
		for x: float in [-0.020, 0.020]:
			board(Vector3(s + x, 0.131, 0.125), Vector3(0.007, 0.040, 0.007), GILT, Basis.IDENTITY, 0.002, BRASS)
	turn(Vector3(0, 0.150, 0.113), PackedVector2Array([Vector2(0.021, 0.0), Vector2(0.021, 0.006), Vector2(0.010, 0.010), Vector2(0.001, 0.009)]), GILT, 12, Basis(R, PI * 0.5), BRASS)
	var grip := PackedVector3Array()
	for i in 9:
		var a := PI * i / 8.0
		grip.append(Vector3(cos(a) * 0.070, 0.292 + sin(a) * 0.052, 0.012))
	cord(grip, 0.0095, LEATHER[0], BASE, 6)
	for s: float in [-1.0, 1.0]:
		hoop(Vector3(s * 0.070, 0.292, 0.012), 0.013, 0.004, GILT, Basis(R, PI * 0.5), 9)
	shade(0, func(p: Vector3): return 0.55 + 0.45 * smoothstep(0.0, 0.10, p.y))
	return build()


# ---- lamps, the peg by the gate ----------------------------------------------------------------------------------------

static func wall_lamp() -> ArrayMesh:
	return _once("wall_lamp", func(): return new()._wall_lamp())


static func pane(size: Vector3) -> ArrayMesh:
	return _once("pane %s" % size, func(): return new()._pane(size))


static func hand_lantern() -> ArrayMesh:
	return _once("hand_lantern", func(): return new()._hand_lantern())


static func peg() -> ArrayMesh:
	return _once("peg", func(): return new()._peg())


static func helmet() -> ArrayMesh:
	return _once("helmet", func(): return new()._helmet())


static func chin_strap() -> ArrayMesh:
	return _once("chin_strap", func(): return new()._chin_strap())


## The glass of a lamp, brightest in its middle: a four-sided box a little narrower at its foot, in lights and darks only
## (pane_paint has the colour).
func _pane(size: Vector3) -> ArrayMesh:
	for s in 4:
		var b := Basis(U, PI * 0.5 * s)
		var rows := []
		var cols := []
		for j in 5:
			var t := j / 4.0
			var w := size.x * 0.5 * lerpf(0.80, 1.0, t)
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			for i in 5:
				var u := i / 2.0 - 1.0
				row.append(b * Vector3(u * w, (t - 0.5) * size.y, w))
				var k := clampf(1.15 - 0.55 * u * u - 1.6 * (t - 0.42) * (t - 0.42), 0.0, 1.0)
				tone.append(Color(1.0, lerpf(0.72, 1.0, k), lerpf(0.42, 1.0, k)) * lerpf(0.62, 1.0, k))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
	return build()


## A lamp on the wall walk, 2 m to its finial: an iron post with rings, a cage round the glass, a hipped lid with a vent.
func _wall_lamp() -> ArrayMesh:
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.150, 0.0), Vector2(0.150, 0.045), Vector2(0.095, 0.085), Vector2(0.060, 0.16), Vector2(0.074, 0.19), Vector2(0.050, 0.23), Vector2(0.040, 0.60),
		Vector2(0.056, 0.63), Vector2(0.056, 0.67), Vector2(0.038, 0.70), Vector2(0.034, 1.22), Vector2(0.058, 1.27), Vector2(0.105, 1.355), Vector2(0.150, 1.375)]), IRON_MID, 10)
	for i in 4:
		var d := radial(PI * 0.5 * i + PI * 0.25)
		cord(PackedVector3Array([d * 0.040 + U * 1.06, d * 0.115 + U * 1.12, d * 0.165 + U * 1.22, d * 0.150 + U * 1.36]), 0.011, IRON_MID, BASE, 5)
		board(d * 0.186 + U * 1.610, Vector3(0.026, 0.45, 0.026), IRON_MID, Basis(d.cross(U).normalized(), 0.085) * Basis(U, PI * 0.5 * i + PI * 0.25), 0.004, BASE)
	board(U * 1.386, Vector3(0.345, 0.030, 0.345), IRON_LIT, Basis.IDENTITY, 0.008, BASE)
	board(U * 1.842, Vector3(0.400, 0.028, 0.400), IRON_LIT, Basis.IDENTITY, 0.008, BASE)
	turn(U * 1.852, PackedVector2Array([Vector2(0.272, 0.0), Vector2(0.150, 0.082), Vector2(0.074, 0.112), Vector2(0.074, 0.140)]), [IRON_MID, IRON_MID, IRON_LIT, IRON_LIT], 4, Basis(U, PI * 0.25))
	turn(U * 1.985, PackedVector2Array([Vector2(0.092, 0.0), Vector2(0.088, 0.016), Vector2(0.024, 0.044), Vector2(0.030, 0.066), Vector2(0.018, 0.088), Vector2(0.001, 0.106)]), IRON_LIT, 8)
	for s in 4:                                                                     # one bar across every glass
		board(Basis(U, PI * 0.5 * s) * Vector3(0, 1.66, 0.158), Vector3(0.27, 0.013, 0.013), IRON_MID, Basis(U, PI * 0.5 * s), 0.003, BASE)
	shade(0, func(p: Vector3): return 0.6 + 0.4 * smoothstep(0.0, 0.5, p.y))
	return build()


## The lantern in the young guard's hand, its middle at the glass's.
func _hand_lantern() -> ArrayMesh:
	turn(U * -0.128, PackedVector2Array([Vector2(0.076, 0.0), Vector2(0.080, 0.010), Vector2(0.066, 0.024)]), IRON_MID, 10)
	turn(U * 0.100, PackedVector2Array([Vector2(0.086, 0.0), Vector2(0.078, 0.012), Vector2(0.030, 0.052), Vector2(0.030, 0.070), Vector2(0.036, 0.072), Vector2(0.001, 0.090)]), IRON_LIT, 10)
	for i in 4:
		var d := radial(PI * 0.5 * i + PI * 0.25)
		cord(PackedVector3Array([d * 0.080 - U * 0.120, d * 0.091 + U * 0.102]), 0.0055, IRON_MID, BASE, 4)
	var bow := PackedVector3Array()
	for i in 9:
		var a := PI * i / 8.0
		bow.append(Vector3(cos(a) * 0.070, 0.130 + sin(a) * 0.105, 0))
	cord(bow, 0.0050, IRON_LIT, BASE, 4)
	return build()


## The post by the gate the guards hang their helmets on: foot at the ground, its peg at 1.50 towards +z.
func _peg() -> ArrayMesh:
	var wood := Color("7a5840")
	board(U * 0.86, Vector3(0.105, 1.68, 0.105), wood)
	for k in 2:
		board(U * (0.045 + 0.055 * k), Vector3(0.60, 0.075, 0.10), wood.darkened(0.10), Basis(U, PI * 0.5 * k))
	for i in 4:
		var d := radial(PI * 0.5 * i)
		var a := d * 0.215 + U * 0.10
		var b := d * 0.045 + U * 0.40
		var y := (b - a).normalized()
		var x := U.cross(d)
		board((a + b) * 0.5, Vector3(0.050, a.distance_to(b), 0.042), wood.lightened(0.05), Basis(x, y, x.cross(y)), 0.005)
	turn(U * 1.70, PackedVector2Array([Vector2(0.078, -0.012), Vector2(0.078, 0.020), Vector2(0.052, 0.036), Vector2(0.064, 0.070), Vector2(0.046, 0.108), Vector2(0.001, 0.118)]), wood.lightened(0.10), 10)
	for s: float in [-1.0, 0.0, 1.0]:                                               # three pegs, the front one in use
		var b := Basis(U, s * PI * 0.5) * Basis(R, PI * 0.5 - 0.22)
		turn(Vector3(0, 1.485, 0), PackedVector2Array([Vector2(0.016, 0.04), Vector2(0.014, 0.18), Vector2(0.021, 0.205), Vector2(0.018, 0.226), Vector2(0.001, 0.232)]), Color("a47b55"), 8, b)
	shade(0, func(p: Vector3): return 0.5 + 0.5 * smoothstep(0.0, 0.45, p.y))
	return build()


## A town guard's helmet: a round steel skull with a comb over it, a riveted band, a brim that dips before and behind, a
## socket for the plume, the lining dark in it.
func _helmet() -> ArrayMesh:
	var low := Color("6d7480")
	var mid := Color("99a1ad")
	var lit := Color("d3dae0")
	var oval := Basis.from_scale(Vector3(0.93, 1.0, 1.05))
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.214, 0.018), Vector2(0.221, 0.055), Vector2(0.212, 0.108), Vector2(0.178, 0.164), Vector2(0.116, 0.206), Vector2(0.050, 0.226), Vector2(0.001, 0.230)]),
		[low, mid, mid, lit, lit, mid, mid], 22, oval)
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.001, 0.060), Vector2(0.150, 0.045), Vector2(0.205, 0.005)]), [Color("2a1c18"), Color("3b2822"), Color("4c342a")], 18, oval)
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.217, 0.006), Vector2(0.227, 0.012), Vector2(0.229, 0.040), Vector2(0.222, 0.046)]), [GILT.darkened(0.3), GILT, GILT, GILT.darkened(0.2)], 22, oval, BRASS)
	var rows := []
	var cols := []
	for j in 4:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 29:
			var a := TAU * i / 28.0
			var r: float = [0.212, 0.250, 0.288, 0.294][j]
			var dip := 0.026 * cos(2.0 * a) + 0.012
			row.append(Vector3(sin(a) * r * 0.93, [0.010, 0.002, -0.010, -0.015][j] - dip * [0.0, 0.45, 1.0, 1.05][j], cos(a) * r * 1.05))
			tone.append([low, mid, lit, low][j])
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, BASE, true)
	cord(rows[3], 0.0052, mid, BASE, 5)
	var comb := []
	var shine := []
	for i in 11:                                                                    # the comb from brow to neck
		var a := lerpf(-1.25, 1.25, i / 10.0)
		var d := Vector3(0, cos(a), sin(a) * 1.02)
		var foot := Vector3(0, 0.026 + 0.205 * d.y, 0.222 * d.z)
		var up := (d * Vector3(0, 1, 0.9)).normalized() * 0.034 * sqrt(maxf(0.0, 1.0 - pow(absf(a) / 1.27, 4.0)))
		comb.append(PackedVector3Array([foot - R * 0.012, foot + up - R * 0.0042, foot + up * 1.10, foot + up + R * 0.0042, foot + R * 0.012]))
		shine.append(PackedColorArray([mid, lit, lit, lit, mid]))
	sheet(comb, shine)
	for i in 12:
		bead(oval * (radial(TAU * (i + 0.5) / 12.0) * 0.2285) + U * 0.026, 0.0078, 0.0068, lit)
	turn(Vector3(0, 0.222, -0.058), PackedVector2Array([Vector2(0.021, 0.0), Vector2(0.017, 0.034), Vector2(0.022, 0.048), Vector2(0.015, 0.048)]), GILT, 9, Basis(R, -0.30), BRASS)
	return build()


## Its strap, 0.28 long from the brim down: leather with a brass tongue and holes.
func _chin_strap() -> ArrayMesh:
	var rows := []
	var cols := []
	for j in 8:
		var t := j / 7.0
		var x := 0.006 * sin(t * 5.0)
		var w := 0.0125 * (1.0 if j < 7 else 0.55)
		rows.append(PackedVector3Array([Vector3(x - w, -0.28 * t, 0.004 * sin(t * 4.0)), Vector3(x, -0.28 * t, 0.0035 + 0.004 * sin(t * 4.0)), Vector3(x + w, -0.28 * t, 0.004 * sin(t * 4.0))]))
		cols.append(PackedColorArray([LEATHER[1], LEATHER[0], LEATHER[1]]))
	sheet(rows, cols)
	board(Vector3(0.0, -0.045, 0.006), Vector3(0.034, 0.024, 0.005), GILT, Basis.IDENTITY, 0.002, BRASS)
	for k in 4:
		bead(Vector3(0.006 * sin((0.55 + 0.1 * k) * 5.0), -0.28 * (0.55 + 0.1 * k), 0.0065), 0.0026, 0.0012, CHAR)
	return build()
