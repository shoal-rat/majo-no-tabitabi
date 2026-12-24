extends "res://systems/story/kit/posy.gd"
## What stands about in the Crown (chapter three) and is looked at from close by: the gate's brazier with its basket of flowers
## taken off travellers and the table their bags are opened on, the child's window and stall, the belfry's notice, the inn's
## desk. Built on the main thread by systems/story/client/ep3_town.gd; one mesh a piece, in metres round the piece's own foot.

const IRON_LOW := Color("35343c")
const IRON_MID := Color("55555f")
const IRON_LIT := Color("8a8b96")
const RUST := Color("8c5636")
const ASHES := [Color("57535a"), Color("8b8688"), Color("b4aeaa")]
const CHAR := Color("2b2428")
const WICKER := [Color("7d5a34"), Color("b58b54"), Color("d6b078")]
const PLANK := Color("94694a")
const PLANK_OLD := Color("7c5a40")
const LINEN := [Color("b9a27e"), Color("e0cfa9"), Color("f4e9cd")]
const HEM := Color("b8453a")
const LEATHER := [Color("5a3222"), Color("8a5232"), Color("b4763f")]
const WILT := Color("8d7b63")
const PAPERS := [Color("dc4338"), Color("f3b62a"), Color("3f74cf")]       # the three colours one may see in the town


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
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.545, 1.075), Vector2(0.505, 0.995), Vector2(0.42, 0.945)]), [IRON_MID, IRON_LOW, CHAR], 26)
	_hammer(0, 0.34)
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.562, 1.036), Vector2(0.606, 1.044), Vector2(0.618, 1.066), Vector2(0.600, 1.088), Vector2(0.552, 1.086),
		Vector2(0.540, 1.064)]), [IRON_LOW, IRON_MID, IRON_LIT, IRON_LIT, IRON_MID, IRON_LOW], 26)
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
	return build()


func _ashes() -> void:
	var first := _p.size()
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.485, 0.975), Vector2(0.38, 0.985), Vector2(0.25, 1.010), Vector2(0.12, 1.035), Vector2(0.001, 1.045)]),
		[ASHES[0], ASHES[1], ASHES[2], ASHES[1], ASHES[2]], 18)
	for i in range(first, _p.size()):                                               # raked, never level
		var q := _p[i].snapped(Vector3.ONE * 0.002)
		_p[i].y += 0.030 * sin(q.x * 13.0 + 1.0) * cos(q.z * 11.0) + 0.010 * _mark(q)
		_colors[i] = _colors[i] * (0.80 + 0.35 * _mark(q, 5.0))
	for i in 15:                                                                    # stalks burnt through
		var a := 2.39996 * i
		var c := radial(a) * 0.36 * sqrt((i + 0.5) / 15.0) + U * 1.035
		var d := radial(a * 1.7 + 0.6) * (0.07 + 0.05 * _mark(c)) + U * 0.02 * sin(i * 1.3)
		cord(PackedVector3Array([c - d, c + U * 0.012, c + d]), 0.0052, CHAR if i % 3 else Color("5c4a44"), BASE, 4)
	for i in 5:
		var a := 1.9 * i + 0.4
		marigold(radial(a) * (0.12 + 0.05 * i) + U * 1.050, (U + radial(a + 1.0) * 0.6).normalized(), 0.040, i, [CHAR, Color("453a3c"), Color("6d6466")])
	for i in 9:                                                                     # petals the fire has only singed
		var a := 2.39996 * i + 1.0
		var c := radial(a) * (0.10 + 0.034 * i) + U * 1.058
		petal(c, radial(a * 1.3), U, 0.034, 0.018, 0.5, -0.3, [CHAR, [Color("8f3a34"), Color("4b5c92"), Color("a8812f")][i % 3], Color("6d5a52")], i, 0.4, 0.1, 2, 2)


## Flowers taken off the day's travellers, hanging their heads over the edge of a woven basket.
func _basket() -> ArrayMesh:
	_wicker(0.200, 0.255, 0.33)
	var first := _p.size()
	turn(U * 0.26, PackedVector2Array([Vector2(0.235, -0.02), Vector2(0.10, 0.025), Vector2(0.001, 0.03)]), Color("3d4026"), 10)
	for i in 13:
		var a := 2.39996 * i
		var k := sqrt((i + 0.7) / 13.0)
		var out := radial(a)
		var low := out * 0.10 * k + U * 0.27
		var bend := out * (0.10 + 0.13 * k) + U * (0.43 - 0.06 * k + 0.03 * sin(i * 2.7))
		var top := out * (0.13 + 0.20 * k) + U * (0.415 - 0.115 * k * k + 0.02 * sin(i * 1.9))
		cord(PackedVector3Array([low, low.lerp(bend, 0.6) + U * 0.02, bend, top]), 0.0040, Color("7d8450") if i % 2 else Color("6b7a45"), BASE, 4)
		var kind: String = "PCMPCPMCPMCPC"[i]
		_plain = i % 3 == 2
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
		for i in 45:
			var a := TAU * i / 44.0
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
	turn(U * 1.02, PackedVector2Array([Vector2(0.43, 0.0), Vector2(0.30, 0.08), Vector2(0.12, 0.13), Vector2(0.001, 0.14)]), Color("454a2a"), 12)
	var first := _p.size()
	for i in 22:
		var a := 2.39996 * i
		var k := sqrt((i + 0.6) / 22.0)
		var c := radial(a) * 0.43 * k + U * (1.18 - 0.13 * k * k + 0.02 * sin(i * 2.1))
		var out := radial(a + 0.7 * sin(i * 1.7))
		cord(PackedVector3Array([c - out * 0.20 - U * 0.01, c - out * 0.08 + U * 0.02, c]), 0.0040, Color("73804a"), BASE, 3)
		_plain = i % 4 != 0
		head("PCMPCMPCPMC"[i % 11], c, (out * 0.75 + U * (0.5 + 0.4 * sin(i * 1.3))).normalized(), i + 0.6, 1.12)
		if i % 2:
			frond(c - out * 0.09, (radial(a + 2.0) + U * 0.2).normalized() * 0.13, 0.015, Color("7c8a4c"), 0.4)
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
