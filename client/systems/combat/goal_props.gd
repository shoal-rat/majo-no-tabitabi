extends "res://systems/world/atelier_mesh.gd"
## What stands in a camp that is about more than its foes (goals.gd), each built once: nests of torn pages, cages, crates
## of stolen antiques, rune stones, bell posts, old columns, braziers, and what is left of them afterwards. Metres, foot
## at the origin, the side she sees first towards +z. Real things they come from: stork nests, wicker dovecotes, the
## boundary stones of Gotland, Japanese fire-watch bells, the columns of Paestum, Provençal vine-stock braziers.
const TWIG := [Color("6b4a36"), Color("805b40"), Color("54392f"), Color("93704e")]
const PAPER := [Color("f7ecd0"), Color("efdcb2"), Color("fff6e2"), Color("e2cda2")]
const PAGE := [Color("fff0c6"), Color("fbdf9e"), Color("fff8e2"), Color("f6d08c")]      # those that have lain in the sun
const INKY := Color("3a3050")
const STRAW := Color("dcae55")
const CHAR := Color("2b2527")
const ROCK := Color("a49c90")
const RUNE := Color("6d93a8")
const BRONZE := Color("9c7a45")

static var _made := {}
var _rng := RandomNumberGenerator.new()


## The mesh `id` (nest, nest_ash, cage, cage_door, lock, crate, crate_gone, stone0-4, rune0-4, post, bell, column,
## column_down, brazier, coals, hearth).
static func piece(id: String) -> ArrayMesh:
	if not _made.has(id):
		_made[id] = _build_one(id)
	return _made[id]


static func _build_one(id: String) -> ArrayMesh:
	var k = new()
	k._rng.seed = hash(id) & 0xffff
	if id.begins_with("stone"):
		k._stone(int(id.substr(5)))
	elif id.begins_with("rune"):
		k._rune(int(id.substr(4)))
	else:
		k.call("_" + id)
	return k.build()


## Which pieces a goal needs (the fire place comes with every one).
const SETS := {"burn": ["nest", "nest_ash"], "free": ["cage", "cage_door", "lock"], "cub": ["cage", "cage_door", "lock"], "steal": ["crate", "crate_gone"],
	"hold": ["stone0", "stone1", "stone2", "stone3", "stone4", "rune0", "rune1", "rune2", "rune3", "rune4"], "silence": ["post", "bell"],
	"topple": ["column", "column_down"], "calm": ["brazier", "coals"]}


## Those of a goal that are not made yet, made now: on a worker thread; keep() takes them in on the main thread.
static func ahead(ids: Array) -> Dictionary:
	var out := {}
	for id: String in ids:
		out[id] = _build_one(id)
	return out


static func missing(goal: String) -> Array:
	return (SETS.get(goal, []) + ["hearth"]).filter(func(id): return not _made.has(id))


static func keep(made: Dictionary) -> void:
	_made.merge(made)


static func clear() -> void:
	_made.clear()


func _r(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


func _of(a: Array) -> Color:
	return a[_rng.randi() % a.size()]


# ---- paper ------------------------------------------------------------------------------------------------------------

## A torn sheet that curls away from `n`; its lower edge is loose and stirs in the wind.
func _sheet(p: Vector3, along: Vector3, down: Vector3, n: Vector3, w: float, h: float, curl: float, col: Color, ink := true) -> void:
	const NU := 3
	const NV := 3
	var grid: Array = []
	for j in NV + 1:
		var v := j / float(NV)
		var row: Array = []
		for i in NU + 1:
			var u := i / float(NU) - 0.5
			var torn := _r(-0.03, 0.03) if j == NV or i == 0 or i == NU else 0.0
			row.append(p + along * (w * u + torn) + down * (h * v + torn) + n * (curl * v * v + 0.05 * sin(u * 5.0 + v * 3.0)))
		grid.append(row)
	for j in NV:
		for i in NU:
			face(grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i], col, SILK, 0.05 * j / NV, 0.05 * (j + 1) / NV)
			face(grid[j][i + 1], grid[j][i], grid[j + 1][i], grid[j + 1][i + 1], col.darkened(0.16), SILK, 0.05 * j / NV, 0.05 * (j + 1) / NV)
	if ink:
		for j in 3:
			var v := 0.22 + 0.22 * j
			var a := p + along * (-w * 0.34) + down * (h * v) + n * (curl * v * v + 0.022)
			var b := p + along * (w * _r(0.12, 0.34)) + down * (h * v) + n * (curl * v * v + 0.022)
			face(a, b, b + down * 0.022, a + down * 0.022, INKY, SILK, 0.02, 0.02)


## A page crumpled to a ball: creased facets, a few strokes of ink still on it.
func _ball(c: Vector3, r: float, col: Color) -> void:
	const N := 7
	const M := 5
	var net: Array = []
	for j in M + 1:
		var row: Array = []
		for i in N:
			var a := PI * j / M
			row.append(c + (radial(TAU * (i + 0.5 * (j % 2)) / N) * sin(a) + U * cos(a)) * r * (_r(0.84, 1.10) if j % M else 0.94))
		net.append(row)
	for j in M:
		for i in N:
			var k := (i + 1) % N
			var s: int = j % 2          # the rows are half a step apart: two triangles a field
			var q: Array = [[net[j][i], net[j][k], net[j + 1][i]], [net[j][k], net[j + 1][k], net[j + 1][i]]] if s == 0 else [[net[j][i], net[j + 1][k], net[j + 1][i]], [net[j][i], net[j][k], net[j + 1][k]]]
			for f in q:
				face(f[0], f[2], f[1], f[1], col.darkened(_r(0.0, 0.13)))
	for i in 5:
		var a: Vector3 = (net[1 + i % 3][i] - c) * 1.02
		var b: Vector3 = (net[1 + i % 3][i + 1] - c) * 1.02
		beam(c + a.lerp(b, 0.2), c + a.lerp(b, 0.75), 0.016, INKY, BASE, 0.008)


## Twigs laid round and round, torn pages woven through them like feathers, and in the hollow what it hatches: three balls
## of crumpled script. Bookmarks hang over the rim and stir before anything else does.
func _nest() -> void:
	for ring in 5:
		var r := 0.63 + 0.095 * ring - 0.024 * ring * ring
		var y := 0.05 + 0.125 * ring
		for i in 11:
			var a := TAU * i / 11.0 + ring * 0.7 + _r(-0.1, 0.1)
			var span := _r(0.60, 1.0)
			var out := _r(-0.04, 0.07)
			var pts := PackedVector3Array()
			for j in 5:
				var u := j / 4.0 - 0.5
				pts.append(radial(a + span * u) * (r + out + 0.20 * u * u + 0.05 * sin(j * 2.0 + i)) + U * (y + _r(-0.03, 0.05) + 0.10 * u * (1.0 if i % 2 else -1.0)))
			cord(pts, _r(0.020, 0.036), _of(TWIG).lightened(0.10), BASE, 4)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.64, 0.03), Vector2(0.71, 0.30), Vector2(0.62, 0.54), Vector2(0.48, 0.50), Vector2(0.30, 0.36), Vector2(0.002, 0.30)]),
		Color("6a4b3c"), 14)
	for i in 13:                 # flat out over the rim, where the light falls on them
		var a := TAU * i / 13.0 + _r(-0.12, 0.12)
		var d := radial(a)
		var side := U.cross(d)
		var out: Vector3 = (d + U * _r(-0.30, 0.06) + side * _r(-0.35, 0.35)).normalized()
		_sheet(d * 0.56 + U * (0.60 + 0.025 * (i % 3)), side.rotated(U, _r(-0.35, 0.35)), out, U, _r(0.28, 0.40), _r(0.36, 0.54), _r(-0.10, 0.12), _of(PAGE), i % 3 != 2)
	for i in 9:                  # and between the twigs
		var a := TAU * i / 9.0 + 0.3 + _r(-0.15, 0.15)
		var d := radial(a)
		var side := U.cross(d)
		var out: Vector3 = (d * 0.85 - U * _r(0.35, 0.65) + side * _r(-0.35, 0.35)).normalized()
		_sheet(d * 0.72 + U * _r(0.28, 0.40), side.rotated(out, _r(-0.5, 0.5)), out, (U * 0.75 + d * 0.5).normalized(), _r(0.24, 0.36), _r(0.24, 0.36), _r(-0.04, 0.10), _of(PAGE), i % 2 == 0)
	for i in 3:
		var d := radial(TAU * i / 3.0 + 0.5)
		_ball(d * 0.235 + U * (0.60 + 0.03 * i), 0.215 + 0.012 * i, PAGE[(i + 2) % 4])
	for i in 4:                  # bookmarks
		var d := radial([0.7, 2.5, 4.2, 5.5][i])
		var col: Color = [RED, TEAL, RED, GILT][i]
		var side := U.cross(d) * 0.036
		var a := d * 0.46 + U * 0.60
		var b := d * 0.86 + U * 0.63
		face(a - side, a + side, b + side, b - side, col, SILK, 0.0, 0.01)
		for j in 3:
			var p := b + (d * 0.10 - U * 0.42) * (j / 3.0)
			var q := b + (d * 0.10 - U * 0.42) * ((j + 1) / 3.0)
			face(p - side, p + side, q + side, q - side, col.darkened(0.06 * j), SILK, 0.01 + 0.03 * j, 0.04 + 0.03 * j)


## Burnt out: a black ring, grey ash, and green coming up through it.
func _nest_ash() -> void:
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.92, 0.012), Vector2(0.70, 0.05), Vector2(0.42, 0.085), Vector2(0.002, 0.10)]), Color("6f6a6a"), 16)
	for i in 15:
		var a := TAU * i / 15.0 + _r(-0.15, 0.15)
		var d := radial(a) * _r(0.48, 0.88) + U * 0.05
		var way := radial(a + _r(0.9, 2.2)) * _r(0.13, 0.27) + U * _r(-0.02, 0.09)
		cord(PackedVector3Array([d - way, d + U * 0.03, d + way]), _r(0.018, 0.034), CHAR.lightened(_r(0.0, 0.1)), BASE, 4)
	for i in 7:
		var d := radial(TAU * i * 0.382) * _r(0.15, 0.7)
		_sheet(d + U * 0.09, radial(i * 1.7), radial(i * 1.7 + PI * 0.5), U, 0.16, 0.18, 0.06, Color("5a4a44").lerp(PAPER[0], _r(0.0, 0.35)), false)
	for i in 17:
		var d := radial(TAU * i * 0.382 + 0.4) * _r(0.10, 0.82) + U * 0.04
		var lean := radial(i * 2.4)
		for s in 2:
			leaf(d, (lean * (0.35 if s else -0.30) + U) * _r(0.13, 0.23), 0.030, LEAF if i % 3 else LIME, lean)
	flowers(Vector3(0.28, 0.05, 0.36), 0.62, 3, Color("ffe08a"))
	flowers(Vector3(-0.42, 0.05, -0.10), 0.50, 8, Color("ffd9e6"))


# ---- a cage --------------------------------------------------------------------------------------------------------------

const CW := 0.78
const CD := 0.60
const CH := 1.12


func _cage() -> void:
	# floor and frame
	for i in 6:
		var x := lerpf(-CW + 0.10, CW - 0.10, i / 5.0)
		block(Vector3(x, 0.12, 0), Vector3(0.245, 0.05, CD * 2.0), OAK.lightened(0.05 * (i % 3)))
	for z in [-CD, CD]:
		beam(Vector3(-CW - 0.07, 0.06, z), Vector3(CW + 0.07, 0.06, z), 0.11, DARK, BASE, 0.12)
		beam(Vector3(-CW, CH, z), Vector3(CW, CH, z), 0.075, OAK)
	for x in [-CW, CW]:
		beam(Vector3(x, CH, -CD), Vector3(x, CH, CD), 0.075, OAK)
		for z in [-CD, CD]:
			beam(Vector3(x, 0.05, z), Vector3(x, CH + 0.09, z), 0.09, OAK.darkened(0.06))
			bead(Vector3(x, CH + 0.13, z), 0.062, 0.08, GILT, BRASS)
			for y in [0.16, CH - 0.05]:
				hoop(Vector3(x, y, z), 0.070, 0.013, IRON, Basis.IDENTITY, 8, BRASS)
	# bars on three sides; the front belongs to the door
	for i in 8:
		var x := lerpf(-CW + 0.13, CW - 0.13, i / 7.0)
		beam(Vector3(x, 0.14, -CD), Vector3(x, CH, -CD), 0.024, IRON, BRASS)
	for i in 5:
		var z := lerpf(-CD + 0.15, CD - 0.15, i / 4.0)
		for x in [-CW, CW]:
			beam(Vector3(x, 0.14, z), Vector3(x, CH, z), 0.024, IRON, BRASS)
	for x in [-CW, CW]:
		beam(Vector3(x, 0.60, -CD), Vector3(x, 0.60, CD), 0.030, IRON, BRASS)
	beam(Vector3(-CW, 0.60, -CD), Vector3(CW, 0.60, -CD), 0.030, IRON, BRASS)
	# the bowed roof: withies with a ridge and a carrying ring
	for i in 7:
		var x := lerpf(-CW, CW, i / 6.0)
		var pts := PackedVector3Array()
		for j in 9:
			var a := PI * j / 8.0
			pts.append(Vector3(x, CH + 0.02 + sin(a) * 0.38, -cos(a) * CD))
		cord(pts, 0.021, TWIG[i % 4], BASE, 5)
	for a in [0.28, 0.5, 0.72]:
		beam(Vector3(-CW, CH + 0.02 + sin(PI * a) * 0.38, -cos(PI * a) * CD), Vector3(CW, CH + 0.02 + sin(PI * a) * 0.38, -cos(PI * a) * CD), 0.034, OAK)
	hoop(Vector3(0, CH + 0.52, 0), 0.11, 0.018, GILT, Basis(R, -F, U), 12)
	# straw, a dish
	for i in 34:
		var p := Vector3(_r(-CW + 0.16, CW - 0.16), 0.155 + _r(0.0, 0.03), _r(-CD + 0.12, CD - 0.10))
		var d := radial(_r(0.0, TAU)) * _r(0.08, 0.17)
		beam(p - d, p + d + U * _r(0.0, 0.05), 0.012, STRAW.lightened(_r(-0.10, 0.18)))
	lathe(Vector3(0.50, 0.15, 0.36), PackedVector2Array([Vector2(0.06, 0.0), Vector2(0.10, 0.06), Vector2(0.088, 0.06), Vector2(0.002, 0.022)]), TEAL, 10)


## The front, hung at its left edge (origin = the hinge at the foot).
func _cage_door() -> void:
	var w := CW * 2.0 - 0.10
	for y in [0.16, 0.60, CH - 0.07]:
		beam(Vector3(0.0, y, 0), Vector3(w, y, 0), 0.055, OAK)
	for i in 9:
		var x := lerpf(0.02, w - 0.02, i / 8.0)
		beam(Vector3(x, 0.14, 0), Vector3(x, CH - 0.05, 0), 0.026 if i % 8 else 0.055, IRON if i % 8 else OAK, BRASS if i % 8 else BASE)
	block(Vector3(w - 0.09, 0.62, 0.035), Vector3(0.20, 0.07, 0.03), GILT, Basis.IDENTITY, BRASS)


func _lock() -> void:
	block(Vector3(0, -0.10, 0), Vector3(0.155, 0.14, 0.065), GILT, Basis.IDENTITY, BRASS)
	lathe(Vector3(0, -0.17, 0), PackedVector2Array([Vector2(0.002, -0.022), Vector2(0.075, 0.0), Vector2(0.07, 0.02)]), GILT, 10, BRASS)
	block(Vector3(0, -0.10, 0.036), Vector3(0.026, 0.055, 0.01), DARK)
	var pts := PackedVector3Array()
	for j in 9:
		var a := PI * j / 8.0
		pts.append(Vector3(cos(a) * 0.052, -0.03 + sin(a) * 0.085, 0))
	cord(pts, 0.014, IRON, BRASS, 6)


# ---- a crate of stolen antiques --------------------------------------------------------------------------------------------

func _crate() -> void:
	var w := 0.50
	var d := 0.36
	var h := 0.56
	for y in 3:
		var c: Color = WOODS[y % 3]
		for z in [-d, d]:
			block(Vector3(0, 0.12 + y * 0.19, z), Vector3(w * 2.0, 0.165, 0.035), c)
		for x in [-w, w]:
			block(Vector3(x, 0.12 + y * 0.19, 0), Vector3(0.035, 0.165, d * 2.0), c.darkened(0.08))
	block(Vector3(0, 0.04, 0), Vector3(w * 2.0, 0.04, d * 2.0), OAK)
	for x in [-w, w]:
		for z in [-d, d]:
			beam(Vector3(x, 0.0, z), Vector3(x, h + 0.03, z), 0.065, DARK)
			for y in [0.05, h - 0.02]:
				block(Vector3(x * 1.012, y, z * 1.02), Vector3(0.12, 0.07, 0.075), GILT, Basis.IDENTITY, BRASS)
	for x in [-w, w]:
		var s := signf(x)
		cord(PackedVector3Array([Vector3(x, 0.42, -0.14), Vector3(x + 0.07 * s, 0.33, -0.08), Vector3(x + 0.07 * s, 0.33, 0.08), Vector3(x, 0.42, 0.14)]), 0.018, ROPE)
	# the lid leans at the back, straw boils over, and there is what they took
	block(Vector3(0.05, 0.36, -d - 0.13), Vector3(w * 1.9, 0.035, d * 2.0), WOODS[1], Basis(R, 1.25))
	for i in 46:
		var p := Vector3(_r(-w + 0.06, w - 0.06), h - 0.04 + _r(0.0, 0.05), _r(-d + 0.05, d - 0.05))
		var v := radial(_r(0.0, TAU)) * _r(0.08, 0.16)
		beam(p - v, p + v + U * _r(-0.02, 0.07), 0.012, STRAW.lightened(_r(-0.10, 0.2)))
	lathe(Vector3(-0.22, h - 0.06, 0.02), PackedVector2Array([Vector2(0.07, 0.0), Vector2(0.15, 0.13), Vector2(0.14, 0.22), Vector2(0.055, 0.31), Vector2(0.05, 0.36), Vector2(0.085, 0.40), Vector2(0.07, 0.40), Vector2(0.04, 0.35)]),
		Color("f3efe6"), 14)
	for y in [0.09, 0.20]:
		hoop(Vector3(-0.22, h - 0.06 + y, 0.02), 0.142 if y < 0.1 else 0.150, 0.010, Color("2f6f9a"), Basis.IDENTITY, 16, BASE)
	for t in [Basis.IDENTITY, Basis(F, PI * 0.5), Basis(R, PI * 0.5) * Basis(F, 0.6)]:
		hoop(Vector3(0.22, h + 0.13, 0.04), 0.135, 0.011, GILT, t, 16)
	bead(Vector3(0.22, h + 0.13, 0.04), 0.045, 0.045, Color("4fa3b8"))
	beam(Vector3(0.05, h + 0.02, 0.24), Vector3(0.40, h + 0.06, 0.20), 0.075, PAPER[1])
	hoop(Vector3(0.22, h + 0.04, 0.22), 0.046, 0.012, RED, axis_basis(Vector3(0.35, 0.04, -0.04).normalized()), 8, BASE)


const WOODS := [Color("a8713f"), Color("b98250"), Color("96603a")]


func _crate_gone() -> void:
	for i in 40:
		var p := radial(TAU * i * 0.382) * _r(0.04, 0.62) + U * 0.02
		var v := radial(_r(0.0, TAU)) * _r(0.08, 0.17)
		beam(p - v, p + v + U * _r(0.0, 0.03), 0.012, STRAW.lightened(_r(-0.12, 0.16)))
	block(Vector3(0.34, 0.03, -0.22), Vector3(0.62, 0.035, 0.15), WOODS[0], Basis(U, 0.5))


# ---- rune stones ---------------------------------------------------------------------------------------------------------------

## The signs, strokes of a made-up script: [x, y, x, y], y in heights of the stone.
const SIGNS := [[[0, 0.30, 0, 0.78], [0, 0.62, 0.14, 0.74], [0, 0.48, -0.14, 0.60]], [[-0.10, 0.34, 0.10, 0.76], [0.10, 0.34, -0.10, 0.76], [-0.13, 0.55, 0.13, 0.55]],
	[[-0.10, 0.32, -0.10, 0.76], [-0.10, 0.76, 0.11, 0.60], [0.11, 0.60, -0.10, 0.46]], [[0, 0.32, 0, 0.60], [0, 0.60, 0.13, 0.76], [0, 0.60, -0.13, 0.76]],
	[[-0.11, 0.38, 0.0, 0.76], [0.11, 0.38, 0.0, 0.76], [0.0, 0.32, 0.0, 0.50]]]


static func _tall(n: int) -> float:
	return 1.10 + 0.16 * ((n * 2) % 5)


static func _lean(n: int) -> Basis:
	return Basis(F, 0.09 * sin(n * 2.4 + 0.7)) * Basis(R, 0.05 * sin(n * 1.7) - 0.01)


## Its sign on both faces (she comes from outside), `w` wide and standing `out` from the middle.
func _sign(n: int, w: float, out: float, depth: float, col: Color) -> void:
	var h := _tall(n)
	var lean := _lean(n)
	for q in SIGNS[n % 5]:
		for s in [1.0, -1.0]:
			beam(lean * Vector3(q[0] * s, q[1] * h, out * s), lean * Vector3(q[2] * s, q[3] * h, out * s), w, col, BASE, depth)


## What lights up on it once she has held the ring that long.
func _rune(n: int) -> void:
	_sign(n, 0.058, 0.136, 0.022, Color.WHITE)


## One of the five round a ring: a leaning boundary stone, picture side to +z, its sign cut into both faces.
func _stone(n: int) -> void:
	var h := _tall(n)
	var lean := _lean(n)
	var out: Array[Vector2] = []
	for q in [Vector2(-0.30, -0.25), Vector2(0.30, -0.25), Vector2(0.27, 0.45), Vector2(0.36, 0.78), Vector2(0.24, 0.97), Vector2(0.0, 1.05), Vector2(-0.24, 0.97), Vector2(-0.36, 0.78), Vector2(-0.27, 0.45)]:
		out.append(Vector2(q.x * _r(0.93, 1.07), q.y * h))
	var mid := Vector2(0, h * 0.5)
	for s in [1.0, -1.0]:
		var c := lean * Vector3(mid.x, mid.y, 0.13 * s)
		for i in out.size():
			var a := out[i]
			var b := out[(i + 1) % out.size()]
			var a1 := a.lerp(mid, 0.13)
			var b1 := b.lerp(mid, 0.13)
			var tone := ROCK.lightened(0.05 * sin(i * 2.3 + n))
			var e := [lean * Vector3(a.x, a.y, 0.07 * s), lean * Vector3(b.x, b.y, 0.07 * s), lean * Vector3(b1.x, b1.y, 0.125 * s), lean * Vector3(a1.x, a1.y, 0.125 * s)]
			if s > 0.0:
				face(e[0], e[1], e[2], e[3], tone.lightened(0.05))
				face(e[3], e[2], c, c, tone)
				var f := [lean * Vector3(a.x, a.y, -0.07), lean * Vector3(b.x, b.y, -0.07)]
				face(f[0], f[1], e[1], e[0], tone.darkened(0.10))
			else:
				face(e[1], e[0], e[3], e[2], tone.darkened(0.08))
				face(e[2], e[3], c, c, tone.darkened(0.12))
	_sign(n, 0.036, 0.133, 0.018, RUNE)
	for i in 5:
		var d := radial(i * 1.3 - 1.0)
		bead(d * _r(0.24, 0.40) + U * 0.02, _r(0.07, 0.13), 0.08, ROCK.darkened(_r(0.05, 0.2)))
		leaf(d * 0.30, (d * 0.6 + U) * _r(0.16, 0.26), 0.035, LEAF if i % 2 else MOSS, d)


# ---- a bell post ---------------------------------------------------------------------------------------------------------------------

const ARM := Vector3(1.18, 5.86, 0.0)     # where the bell hangs


func _post() -> void:
	# a debarked spruce, set a little askew, the way a fire-watch post stands
	var foot := Vector3.ZERO
	var tops := [Vector3(0.02, 1.6, 0.03), Vector3(0.0, 3.4, 0.05), Vector3(-0.05, 5.0, 0.03), Vector3(-0.12, 6.35, 0.0)]
	var radii := [0.135, 0.115, 0.098, 0.082, 0.050]
	for j in 4:
		var b: Vector3 = tops[j]
		var frame := axis_basis((b - foot).normalized())
		lathe(foot, PackedVector2Array([Vector2(radii[j], 0.0), Vector2(radii[j + 1], (b - foot).length())]), WOODS[(j + 1) % 3], 9, BASE, frame)
		hoop(b, radii[j + 1] + 0.012, 0.018, ROPE, frame, 10, BASE)
		hoop(b - U * 0.045, radii[j + 1] + 0.014, 0.018, ROPE, frame, 10, BASE)
		foot = b
	bead(foot + U * 0.05, 0.09, 0.12, RED)
	# the arm with its brace and stay
	beam(Vector3(-0.42, 5.64, 0), Vector3(1.40, 5.99, 0), 0.085, OAK)
	beam(Vector3(-0.03, 4.95, 0.0), Vector3(0.72, 5.82, 0.0), 0.055, OAK)
	swag(Vector3(-0.12, 6.30, 0), Vector3(1.36, 6.02, 0), 0.06, 0.013, ROPE)
	# rungs for whoever rang it once
	for i in 11:
		var y := 0.55 + i * 0.42
		beam(Vector3(-0.21, y, 0.02), Vector3(0.21, y + _r(-0.02, 0.02), 0.02), 0.030, WOODS[i % 3])
	for i in 7:
		var d := radial(TAU * i / 7.0)
		bead(d * _r(0.18, 0.30) + U * 0.03, _r(0.09, 0.15), 0.11, ROCK.darkened(_r(0.0, 0.18)))
	# moth silk between post and arm, cocoons in it
	for i in 9:
		var u := i / 8.0
		var a := Vector3(-0.02, lerpf(5.1, 6.1, u), 0.02)
		var b := Vector3(lerpf(0.40, 1.32, u), lerpf(5.68, 5.95, u), _r(-0.03, 0.03))
		swag(a, b, _r(0.10, 0.34), 0.006, Color("e8dcf4"))
	for i in 5:
		var p := Vector3(lerpf(0.20, 0.92, i / 4.0), lerpf(5.30, 5.62, i / 4.0) - _r(0.0, 0.14), _r(-0.07, 0.07))
		lathe(p, PackedVector2Array([Vector2(0.004, -0.15), Vector2(0.060, -0.04), Vector2(0.055, 0.05), Vector2(0.004, 0.14)]), Color("cdb8ea"), 8, LAMP, Basis(F, _r(-0.4, 0.4)))


## Bronze, a hand and a half across; its origin is the hook it hangs from.
func _bell() -> void:
	hoop(Vector3(0, -0.055, 0), 0.055, 0.014, IRON, Basis(R, -F, U), 10)
	lathe(Vector3(0, -0.62, 0), PackedVector2Array([Vector2(0.262, 0.0), Vector2(0.272, 0.035), Vector2(0.232, 0.10), Vector2(0.212, 0.24), Vector2(0.200, 0.36), Vector2(0.150, 0.455), Vector2(0.060, 0.50), Vector2(0.002, 0.51)]),
		BRONZE, 18, BRASS)
	lathe(Vector3(0, -0.62, 0), PackedVector2Array([Vector2(0.002, 0.44), Vector2(0.17, 0.34), Vector2(0.20, 0.10), Vector2(0.24, 0.0), Vector2(0.262, 0.0)]), DARK, 14)
	for y in [0.115, 0.375]:
		hoop(Vector3(0, -0.62 + y, 0), 0.236 if y < 0.2 else 0.204, 0.012, GILT, Basis.IDENTITY, 18)
	for i in 8:
		bead(Vector3(0, -0.345, 0) + radial(TAU * i / 8.0) * 0.214, 0.022, 0.026, GILT, BRASS)
	cord(PackedVector3Array([Vector3(0, -0.18, 0), Vector3(0.01, -0.45, 0), Vector3(0, -0.68, 0)]), 0.012, ROPE)
	bead(Vector3(0, -0.70, 0), 0.050, 0.055, IRON, BRASS)
	# a strip of paper in the wind, as on any bell
	for k in 2:
		var s := 1.0 if k == 0 else -1.0
		for j in 4:
			var a := Vector3(0, -0.76 - 0.11 * j, 0.002 * s)
			face(a - R * 0.06 * s, a + R * 0.06 * s, a + R * 0.06 * s - U * 0.11, a - R * 0.06 * s - U * 0.11, PAPER[0] if j != 1 else RED, SILK, 0.05 * j, 0.05 * (j + 1))


# ---- a column --------------------------------------------------------------------------------------------------------------------------

const DRUMS: Array[float] = [0.0, 1.75, 3.40, 4.95, 6.20]


## One drum between two heights, fluted; the frame lets a fallen one lie where it rolled.
func _drum(k: int, at: Vector3, frame: Basis) -> void:
	var lo := 0.70 - 0.035 * k
	var hi := lo - 0.035
	var h: float = DRUMS[k + 1] - DRUMS[k]
	var n := 32
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var ia := 0.055 if i % 2 else 0.0
		var ib := 0.0 if i % 2 else 0.055
		var chip := 0.0
		if k == 3:
			chip = 0.34 + 0.30 * sin(a * 1.0 + 0.8) + 0.10 * sin(a * 5.0)      # broken off slantwise
		var chip2 := 0.0
		if k == 3:
			chip2 = 0.34 + 0.30 * sin(b * 1.0 + 0.8) + 0.10 * sin(b * 5.0)
		var tone := STONE.darkened(0.12 + 0.05 * sin(i * 1.9 + k * 2.0) + (0.06 if i % 2 else 0.0))
		var p0 := radial(a) * (lo - ia)
		var p1 := radial(b) * (lo - ib)
		var q0 := radial(a) * (hi - ia) + U * (h - 0.03 - chip)
		var q1 := radial(b) * (hi - ib) + U * (h - 0.03 - chip2)
		face(at + frame * p0, at + frame * p1, at + frame * q1, at + frame * q0, tone)
		face(at + frame * q0, at + frame * q1, at + frame * (U * (h - 0.03 - (0.30 if k == 3 else 0.0))), at + frame * (U * (h - 0.03 - (0.30 if k == 3 else 0.0))), STONE.darkened(0.04))
		face(at + frame * p1, at + frame * p0, at, at, STONE.darkened(0.24))


func _foot() -> void:
	block(Vector3(0, 0.05, 0), Vector3(1.90, 0.34, 1.90), STONE.darkened(0.20))
	lathe(Vector3(0, 0.20, 0), PackedVector2Array([Vector2(0.92, 0.0), Vector2(0.94, 0.10), Vector2(0.80, 0.17), Vector2(0.86, 0.24), Vector2(0.74, 0.31)]), STONE.darkened(0.10), 24)


func _column() -> void:
	_foot()
	lathe(Vector3(0, 0.46, 0), PackedVector2Array([Vector2(0.62, 0.0), Vector2(0.50, 5.0)]), STONE.darkened(0.55), 16)      # no sky between the drums
	for k in 4:
		_drum(k, Vector3(0.012 * sin(k * 2.0), 0.46 + DRUMS[k], 0.014 * cos(k * 3.0)), Basis(U, k * 0.4))
	ivy(Vector3(0.10, 3.7, 0.70), 3.2, 4, F)
	ivy(Vector3(-0.60, 2.3, 0.34), 1.9, 9, Vector3(-0.86, 0, 0.5).normalized())
	for i in 6:
		var d := radial(i * 1.1 + 0.4)
		leaf(d * 1.02 + U * 0.02, (d * 0.5 + U) * _r(0.20, 0.34), 0.045, LEAF if i % 2 else LIME, d)


## The stump and three drums in a row towards +z.
func _column_down() -> void:
	_foot()
	lathe(Vector3(0, 0.46, 0), PackedVector2Array([Vector2(0.69, 0.0), Vector2(0.68, 0.22), Vector2(0.40, 0.34), Vector2(0.002, 0.27)]), STONE.darkened(0.08), 20)
	var z := 1.35
	for k in 4:
		var h: float = DRUMS[k + 1] - DRUMS[k]
		var r := 0.66 - 0.035 * k
		_drum(k, Vector3(0.16 * sin(k * 2.3), r - 0.10, z), Basis(U, 0.10 * sin(k * 3.1)) * Basis(R, PI * 0.5) * Basis(U, k * 0.7))
		z += h + 0.10 + 0.05 * k
	for i in 11:
		var p := Vector3(_r(-1.1, 1.1), 0.05, _r(0.8, 6.6))
		block(p, Vector3(_r(0.12, 0.32), _r(0.10, 0.22), _r(0.12, 0.30)), STONE.darkened(_r(0.05, 0.2)), Basis(U, _r(0.0, 3.0)) * Basis(R, _r(-0.3, 0.3)))
	flowers(Vector3(0.86, 0.02, 2.5), 0.62, 5, Color("fff0b8"))
	flowers(Vector3(-0.84, 0.02, 4.3), 0.55, 2, Color("ffc8d8"))
	for i in 12:
		var p := Vector3((0.78 if i % 2 else -0.78) + _r(-0.1, 0.1), 0.0, 1.0 + i * 0.5)
		var d := radial(i * 2.4)
		leaf(p, (d * 0.4 + U) * _r(0.18, 0.32), 0.04, LEAF if i % 3 else LIME, d)


# ---- fire -------------------------------------------------------------------------------------------------------------------------------

## An iron basket on three bent legs. The coals are a mesh of their own.
func _brazier() -> void:
	for i in 3:
		var d := radial(TAU * i / 3.0 + 0.3)
		cord(PackedVector3Array([d * 0.44, d * 0.33 + U * 0.16, d * 0.17 + U * 0.42, d * 0.23 + U * 0.66, d * 0.36 + U * 0.98]), 0.026, IRON, BRASS, 6)
		bead(d * 0.45 + U * 0.03, 0.050, 0.045, IRON, BRASS)
		bead(d * 0.375 + U * 1.02, 0.045, 0.06, GILT, BRASS)
	for row in [[0.60, 0.235], [0.76, 0.285], [0.92, 0.345]]:
		hoop(Vector3(0, row[0], 0), row[1], 0.020, IRON, Basis.IDENTITY, 18, BRASS)
	for i in 12:
		var d := radial(TAU * i / 12.0)
		cord(PackedVector3Array([d * 0.05 + U * 0.53, d * 0.21 + U * 0.57, d * 0.285 + U * 0.76, d * 0.350 + U * 0.95]), 0.012, IRON, BRASS, 4)
	lathe(Vector3(0, 0.55, 0), PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.19, 0.03), Vector2(0.255, 0.18), Vector2(0.21, 0.24), Vector2(0.002, 0.30)]), CHAR, 12)
	for i in 5:
		var a := _r(0.0, TAU)
		beam(radial(a) * 0.23 + U * 0.80, radial(a + PI + _r(-0.5, 0.5)) * 0.21 + U * _r(0.86, 0.98), 0.055, TWIG[i % 4].darkened(0.15))


func _coals() -> void:
	for i in 13:
		var d := radial(TAU * i * 0.382) * _r(0.03, 0.20)
		bead(d + U * _r(0.80, 0.86), _r(0.035, 0.065), 0.045, Color("ff7a2a").lerp(Color("ffc04a"), _r(0.0, 0.8)), LAMP)


## A traveller's fire: a ring of stones, three logs, a kettle on a crooked stick.
func _hearth() -> void:
	for i in 9:
		var d := radial(TAU * i / 9.0)
		lathe(d * 0.46 - U * 0.03, PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.125, 0.07), Vector2(0.085, 0.15), Vector2(0.002, 0.17)]), ROCK.darkened(_r(0.0, 0.2)), 7, BASE, Basis(U, i * 1.7) * Basis(R, _r(-0.2, 0.2)))
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.40, 0.01), Vector2(0.20, 0.045), Vector2(0.002, 0.06)]), CHAR, 12)
	for i in 5:
		var a := i * TAU / 5.0 + 0.4
		var foot := radial(a) * 0.36 + U * 0.03
		var d := radial(a + PI + 0.3) * 0.05 + U * 0.27 - foot
		lathe(foot, PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.050, 0.004), Vector2(0.056, 0.2), Vector2(0.044, d.length()), Vector2(0.002, d.length() + 0.01)]),
			TWIG[i % 4], 7, BASE, axis_basis(d.normalized()))
	cord(PackedVector3Array([Vector3(-0.78, -0.05, 0), Vector3(-0.60, 0.55, 0), Vector3(-0.30, 0.95, 0), Vector3(0.02, 1.02, 0)]), 0.024, TWIG[1], BASE, 6)
	cord(PackedVector3Array([Vector3(0.0, 1.02, 0), Vector3(0.0, 0.86, 0), Vector3(0.02, 0.72, 0)]), 0.008, IRON, BRASS, 4)
	lathe(Vector3(0.0, 0.45, 0), PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.12, 0.01), Vector2(0.145, 0.08), Vector2(0.115, 0.17), Vector2(0.05, 0.20), Vector2(0.002, 0.205)]), Color("5c5264"), 12, BRASS)
	hoop(Vector3(0.0, 0.64, 0), 0.09, 0.010, IRON, Basis(R, -F, U), 10)
	cord(PackedVector3Array([Vector3(0.13, 0.52, 0), Vector3(0.20, 0.57, 0), Vector3(0.23, 0.63, 0)]), 0.017, Color("5c5264"), BRASS, 5)
	_bench(1.02, 1.25, 0.17, TWIG[2])
	_bench(-1.00, 0.95, 0.15, TWIG[0])


## Half a trunk, the split side up, on two stubs: somebody used to sit here.
func _bench(z: float, length: float, r: float, bark: Color) -> void:
	const N := 7
	const CUT := Color("d8ae80")
	var mid := Vector3(0.0, 0.14 + r, z)
	var h := R * length * 0.5
	var rim: Array[Vector3] = []                 # from the near edge under the log to the far edge
	for i in N + 1:
		var a := PI * i / N
		rim.append(Vector3(0.0, -r * 0.95 * sin(a) * (1.0 + 0.06 * sin(i * 2.6)), r * 1.08 * cos(a)))
	for i in N:
		face(mid + rim[i] - h, mid + rim[i + 1] - h, mid + rim[i + 1] + h, mid + rim[i] + h, bark.lightened(0.10) if i % 2 else bark.darkened(0.08))
		for j in 3:                                # year rings at both ends
			var o := 1.0 - j / 3.0
			var e := o - 1.0 / 3.0
			var tone := CUT.darkened([0.42, 0.10, 0.22][j])
			face(mid + h + rim[i] * o, mid + h + rim[i + 1] * o, mid + h + rim[i + 1] * e, mid + h + rim[i] * e, tone)
			face(mid - h + rim[i + 1] * o, mid - h + rim[i] * o, mid - h + rim[i] * e, mid - h + rim[i + 1] * e, tone)
	for k in 5:                                    # the split face, along the grain
		var a := rim[N].lerp(rim[0], k / 5.0)
		var b := rim[N].lerp(rim[0], (k + 1) / 5.0)
		face(mid + a - h, mid + b - h, mid + b + h, mid + a + h, CUT.darkened([0.16, 0.02, 0.09, 0.0, 0.20][k]))
	for s in [-1.0, 1.0]:
		lathe(Vector3(length * 0.33 * s, -0.06, z), PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.115, 0.12), Vector2(0.10, 0.30)]), bark.darkened(0.22), 8)
