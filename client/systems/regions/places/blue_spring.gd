extends "res://systems/regions/place.gd"
## The Ink Spring, where the east brook rises: a well thirteen metres deep at the foot of a cliff, blue enough to write
## with. A stair of pale stone winds down into it, its lamps still burning, to a door that stands ajar.
## She writes a line with the spring's water, folds a butterbur leaf round it and sees it down the brook to the Listening
## Bridge, 540 m: the current carries it, her gusts steer it; stones, reeds, fallen trunks and the banks hold it until it
## gets another push. The boat goes on (or waits, held) wherever she is; its place is saved.
## Learnt from the Blautopf at Blaubeuren, the butterburs of Ashoro that people can stand under, and lantern floating.

const F := Forms
const U := Vector3.UP
const Shore := preload("res://systems/regions/shore.gd")
const WELL := Vector2(1418.0, 527.0)
const FLOOR := Vector3(1406.4, 0.58, 530.8)    # the platform over the edge of the well
const ROUND := 3.0                             # its radius
const LAND := Vector3(1386.6, 0.0, 534.3)
const LAUNCH := Vector2(1402.2, 525.6)
const BRIDGE_X := 953.2                        # the rope with bells, upstream of the Listening Bridge's north arch
const ROPE := [396.4, 413.6]                   # its ends (z), at the piers
const LINES := 5                               # what she writes, in turn
const LANTERNS := 3                            # letters that have arrived until the bridge's lanterns all burn
const STONE := Color("e6dfce")
const LEAF := Color("7fae56")
const GLASS := [Color("7fc6bd"), Color("9fd0a0"), Color("d8c27a"), Color("86aeda"), Color("c9a3d6")]
# what stands in the brook: metres from the spring, metres off the middle (+ to the right going down), radius, kind
const SNAGS := [[92.0, -3.0, 1.5, "stone"], [127.0, 2.9, 1.6, "stone"], [165.0, -2.7, 2.1, "reeds"], [207.0, 4.3, 2.4, "trunk"],
	[247.0, -5.6, 2.9, "reeds"], [286.0, 2.6, 1.8, "stone"], [293.0, 7.2, 1.5, "stone"], [335.0, -3.8, 2.6, "trunk"], [374.0, 6.4, 3.3, "reeds"],
	[410.0, -6.2, 1.9, "stone"], [418.0, -1.4, 1.3, "stone"], [455.0, 3.2, 3.0, "reeds"], [499.0, -4.4, 2.6, "trunk"]]
const DRAG := 0.55             # 1/s: how soon a push is spent
const PUSH := 2.5              # m/s from a gust
const REACH := 17.0            # m a gust reaches
const MARGIN := 1.3            # m from the bank at which it runs aground

var boat := {"on": false, "s": 0.0, "q": 0.0, "held": 0, "home": false}      # held: 0 free, -1 aground, n the n-th snag
var _mid := PackedVector2Array()               # the brook's middle, a point a metre
var _wide := PackedFloat32Array()              # half its width there
var _end := 0.0                                # metres to the rope
var _vs := 0.0
var _vq := 0.0
var _free := 0.0                               # s for which it cannot be caught again
var _yaw := 0.0
var _t := 0.0
var _ripple := 0.0
var _told := false
var _ask := -1e9
var _hand = null
var _deep: StandardMaterial3D
var _lit: Array = []


func make_materials() -> void:
	# lamps under water: bright enough to come up through twelve metres of it
	_deep = StandardMaterial3D.new()
	_deep.albedo_color = Color("fff0cc")
	_deep.emission_enabled = true
	_deep.emission = Color("ffd98f")
	_deep.emission_energy_multiplier = 16.0
	_deep.roughness = 1.0
	_course()
	G.on("spell:cast", _cast)


# ---- the brook's course ----------------------------------------------------------------------------------------------
func _course() -> void:
	if not _mid.is_empty():
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(sys.MAP))
	var pts: Array = []
	for r: Dictionary in d.get("rivers", []) if d is Dictionary else []:
		if str(r.id) == "eastbrook":
			pts = r.pts
	for i in range(0, pts.size() - 1):
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		var ta: Vector2 = (b - Vector2(pts[maxi(0, i - 1)][0], pts[maxi(0, i - 1)][1])) * 0.5
		var tb: Vector2 = (Vector2(pts[mini(pts.size() - 1, i + 2)][0], pts[mini(pts.size() - 1, i + 2)][1]) - a) * 0.5
		var n := maxi(1, roundi(a.distance_to(b)))
		for q in n:
			var u := float(q) / n
			_mid.append(a.bezier_interpolate(a + ta / 3.0, b - tb / 3.0, b, u))
			_wide.append(lerpf(float(pts[i][2]), float(pts[i + 1][2]), u))
		if b.x < BRIDGE_X - 30.0:
			break
	for i in range(1, _mid.size()):
		if _mid[i].x <= BRIDGE_X and _end == 0.0:
			_end = float(i)


func _i(s: float) -> int:
	return clampi(int(s), 0, _mid.size() - 2)


func way(s: float) -> Vector2:
	return (_mid[mini(_i(s) + 3, _mid.size() - 1)] - _mid[maxi(_i(s) - 3, 0)]).normalized()


## s metres down the brook, q metres to the right of its middle.
func at_course(s: float, q: float) -> Vector2:
	var i := _i(s)
	var d := way(s)
	return _mid[i].lerp(_mid[i + 1], clampf(s - i, 0.0, 1.0)) + Vector2(-d.y, d.x) * q


func half(s: float) -> float:
	return _wide[_i(s)]


## m/s: quick where it is narrow.
func flow(s: float) -> float:
	return clampf(19.0 / maxf(half(s), 5.0), 1.25, 2.9)


# ---- always there: the boat, what lies in the brook, the rope at the bridge ----------------------------------------------
func far() -> void:
	_leaf_boat(part("boat", {"to": 420.0}))
	_brook(part("snags", {"to": 330.0}))
	_rope(part("rope", {"to": 210.0}))
	var k = part("lantern", {"to": 260.0, "shadow": false})
	k.lamp(Vector3.ZERO, 0.95)


## A butterbur leaf folded round a letter: its rim turned up, its stalk for a mast with a light on it. Bow along +z.
func _leaf_boat(k) -> void:
	var rows := 9
	var cols := 8
	var grid := []
	for i in rows + 1:
		var t := i / float(rows)
		var z := lerpf(-0.62, 0.66, t)
		var w := 0.30 * pow(sin(PI * clampf(t * 0.96 + 0.02, 0.0, 1.0)), 0.62)
		var line := []
		for j in cols + 1:
			var a := lerpf(-1.0, 1.0, j / float(cols))
			var up := 0.20 * pow(absf(a), 2.2) + 0.15 * pow(absf(t * 2.0 - 1.0), 3.0) + 0.012 * sin(j * 2.1 + i * 1.3) - 0.03
			line.append(Vector3(a * w * (1.0 - 0.16 * absf(a)), up, z))
		grid.append(line)
	for i in rows:
		for j in cols:
			var vein := j == cols / 2 or j == cols / 2 - 1
			var col := LEAF.lightened(0.16 if vein else 0.05 * ((i + j) % 2))
			k.face(grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1], col, F.WORN)
			k.face(grid[i][j] - U * 0.012, grid[i][j + 1] - U * 0.012, grid[i + 1][j + 1] - U * 0.012, grid[i + 1][j] - U * 0.012, col.darkened(0.22), F.WORN)
	k.limb(Vector3(0, 0.02, -0.30), Vector3(0.01, 0.34, -0.26), Vector3(0, 0.62, -0.10), 0.020, 0.012, 6, LEAF.darkened(0.12))
	k.lamp(Vector3(0, 0.44, -0.08), 0.42)
	k.lathe(Vector3(-0.09, 0.055, 0.20), PackedVector2Array([Vector2(0.034, 0.0), Vector2(0.036, 0.18), Vector2(0.004, 0.18)]), Color("f7f0dc"), 9, 0, Basis(Vector3.BACK, -PI * 0.5))
	k.hoop(Vector3(0.0, 0.055, 0.20), 0.038, 0.012, Color("c8424a"), Basis(Vector3.BACK, PI * 0.5), 9, 0)


func _brook(k) -> void:
	for n in SNAGS.size():
		var g: Array = SNAGS[n]
		var p2 := at_course(g[0], g[1])
		var bed := ground(p2.x, p2.y)
		var c := Vector3(p2.x, 0.0, p2.y)
		var d := way(g[0])
		var dir := Vector3(d.x, 0, d.y)
		var side := Vector3(-d.y, 0, d.x)
		match str(g[3]):
			"stone":
				var r := float(g[2])
				F.crag(k, c + U * (r * 0.12), Vector3(r * 0.92, r * 0.74, r * 0.80), n * 1.9, F.SLATE_STONE.lightened(0.03), 300 + n, 0.16, 2)
				F.crag(k, c + dir * r * 1.05 + side * r * 0.55 - U * 0.10, Vector3(r * 0.46, r * 0.40, r * 0.42), n * 0.7, F.SLATE_STONE.lightened(0.08), 330 + n, 0.12, 1)
				F.crag(k, c - dir * r * 0.95 - side * r * 0.35 - U * 0.16, Vector3(r * 0.40, r * 0.36, r * 0.36), n * 2.7, F.SLATE_STONE, 350 + n, 0.12, 1)
			"trunk":
				# from the near bank out into the stream, its crown end afloat
				var out := signf(g[1])
				var from := c + side * out * 6.5 - dir * 1.8
				from.y = maxf(ground(from.x, from.z) + 0.25, 0.35)
				F.drift(k, from, c - side * out * 1.6 + dir * 0.9 + U * 0.06, 0.34, 40 + n)
			"reeds":
				_reeds(k, c, float(g[2]), bed, n)


func _reeds(k, c: Vector3, r: float, bed: float, n: int) -> void:
	var count := 150 if not low else 60
	for i in count:
		var a: float = i * 2.39996
		var q := r * sqrt((i + 0.5) / count) * (1.0 + 0.16 * sin(a * 3.0 + n))
		var foot := c + Vector3(cos(a), 0, sin(a)) * q
		foot.y = maxf(ground(foot.x, foot.z), -1.2)
		var h: float = (1.55 - 0.42 * q / r) * k.jitter(0.75, 1.15)
		var lean: Vector3 = Vector3(cos(a), 0, sin(a)) * k.jitter(0.05, 0.34) + Vector3(k.jitter(-0.1, 0.1), 0, k.jitter(-0.1, 0.1))
		var tip := Vector3(foot.x, h, foot.z) + lean
		var w := 0.020
		var x := Vector3(cos(a * 1.7), 0, sin(a * 1.7)) * w
		var mid := foot.lerp(tip, 0.55) - lean * 0.12
		var col: Color = Color("7d9c4e").lerp(Color("b3b264"), k.jitter(0.0, 0.8))
		k.face(foot - x, foot + x, mid + x * 0.9, mid - x * 0.9, col.darkened(0.12), k.GREEN)
		k.face(mid - x * 0.9, mid + x * 0.9, tip + x * 0.15, tip - x * 0.15, col, k.GREEN)
		if i % 6 == 0:                                         # the brown heads of the bulrush
			k.beam(tip - U * 0.05, tip + U * 0.20, 0.034, Color("7a4e34"), F.STRAW)


## Glass floats on a rope between two piers, a second rope over it with bells; three lanterns under the bridge.
func _rope(k) -> void:
	var a := Vector3(BRIDGE_X, 0.06, ROPE[0])
	var b := Vector3(BRIDGE_X, 0.06, ROPE[1])
	k.cord(PackedVector3Array([a, a.lerp(b, 0.5) + Vector3(-1.1, 0, 0), b]), 0.030, F.ROPE_PALE, F.STRAW, 5)
	var hi := PackedVector3Array()
	for i in 9:
		var t := i / 8.0
		hi.append(Vector3(BRIDGE_X - 1.1 * 4.0 * t * (1.0 - t) * 0.6, 1.75 - 0.42 * 4.0 * t * (1.0 - t), lerpf(ROPE[0], ROPE[1], t)))
	k.cord(hi, 0.022, F.ROPE_PALE, F.STRAW, 5)
	for i in 13:
		var t := (i + 0.5) / 13.0
		var p := a.lerp(b, t) + Vector3(-1.1 * 4.0 * t * (1.0 - t), 0.02, 0)
		var r := 0.25 if i % 2 else 0.20
		k.bead(p, r, r * 0.97, GLASS[i % 5], 0)
		for t0 in 3:                                         # its net of cord
			k.hoop(p, r * 1.012, 0.013, F.ROPE_PALE, Basis(Vector3(0, 0, 1), t0 * PI / 3.0), 12, F.STRAW)
		if i % 2:
			var q := Vector3(BRIDGE_X - 1.1 * 4.0 * t * (1.0 - t) * 0.6, 1.75 - 0.42 * 4.0 * t * (1.0 - t), p.z)
			k.beam(q, q - U * 0.16, 0.010, F.ROPE_PALE, F.STRAW)
			k.lathe(q - U * 0.36, PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.088, 0.05), Vector2(0.066, 0.15), Vector2(0.03, 0.20), Vector2(0.004, 0.21)]), F.BRASS_KNOB, 10, k.BRASS)
			k.beam(p + U * 0.10, q - U * 0.36, 0.006, F.ROPE_PALE, F.STRAW)
	for s in 2:                                               # iron rings in the piers' facing
		var e: Vector3 = [a, b][s]
		k.hoop(e + U * 0.02, 0.12, 0.026, F.IRON, Basis(Vector3.RIGHT, PI * 0.5), 10, k.BRASS)
		k.hoop(Vector3(e.x, 1.77, e.z), 0.10, 0.024, F.IRON, Basis(Vector3.RIGHT, PI * 0.5), 10, k.BRASS)


func _lantern_at(i: int) -> Vector3:
	return Vector3(BRIDGE_X - 0.4, 5.6 - 0.5 * (i % 2), lerpf(ROPE[0], ROPE[1], (i + 1.0) / (LANTERNS + 1.0)))


# ---- the spring ------------------------------------------------------------------------------------------------------
func near() -> void:
	_platform(part("platform", {"to": 260.0}))
	_stair(part("stair", {"to": 150.0, "shadow": false}))
	var k = part("deep", {"to": 150.0, "shadow": false, "finish": _deep})
	for p: Vector3 in _lamps():
		k.bead(p, 0.17, 0.20, Color.WHITE)
	var door := _door()
	var face := Vector3(-1, 0, 0)
	k.face(door + Vector3(0.10, 0.1, -0.16), door + Vector3(0.10, 0.1, 0.22), door + Vector3(0.10, 2.35, 0.22), door + Vector3(0.10, 2.35, -0.16), Color.WHITE)
	k.face(door + Vector3(0.10, 2.35, -0.16), door + Vector3(0.10, 2.35, 0.22), door + Vector3(0.10, 0.1, 0.22), door + Vector3(0.10, 0.1, -0.16), Color.WHITE)
	k = part("rocks", {"to": 280.0})
	var foot := PackedVector3Array()
	for r: Array in [[1431.0, 512.5, 2.3], [1435.5, 518.5, 1.7], [1437.2, 525.5, 2.6], [1436.0, 533.5, 1.8], [1430.5, 539.8, 2.4], [1421.5, 543.0, 1.7], [1412.5, 543.2, 2.2],
			[1403.5, 541.0, 1.5], [1417.5, 507.5, 1.9], [1409.0, 505.3, 1.3], [1396.8, 540.4, 1.2], [1391.5, 509.5, 1.1], [1386.5, 511.8, 0.8]]:
		var s := float(r[2])
		var x := float(r[0])
		var z := float(r[1])
		var h0 := ground(x, z)
		for i in 24:                                         # it rolled down to the water's edge, it does not cling to the cliff
			if h0 < 0.9:
				break
			x = move_toward(x, WELL.x, 0.7)
			z = move_toward(z, WELL.y, 0.7 * absf(z - WELL.y) / maxf(absf(x - WELL.x), 0.7))
			h0 = ground(x, z)
		var y := maxf(h0, -1.0)
		foot.append_array(F.crag(k, Vector3(x, y + s * 0.28, z), Vector3(s, s * 0.80, s * 0.86), r[0] * 1.7, F.SLATE_STONE.lerp(Color("7f8f62"), 0.18), int(r[0]), 0.22, 2))
	solid_faces(foot)
	_green()


## Planks to a round floor on piles, a rail of rope with a gap where the stair begins, a slant desk with an ink bottle, a
## little crane with a copper can, the board that says what this is.
func _platform(k) -> void:
	var a := on_ground(LAND.x, LAND.z, 0.10)
	var e := FLOOR + Vector3(-ROUND * 0.93, 0, ROUND * 0.36)
	F.walkway(k, PackedVector3Array([a, Vector3(1393.0, 0.50, 533.4), e]), 1.35, false, 2.6)
	var n := 19
	for i in n:                                              # the floor's planks run towards the well
		var q := lerpf(-ROUND, ROUND, (i + 0.5) / n)
		var long := 2.0 * sqrt(maxf(0.05, ROUND * ROUND - q * q))
		k.block(FLOOR + Vector3(0, k.jitter(-0.006, 0.006), q), Vector3(long, 0.05, ROUND * 2.0 / n - 0.018), F.DRIFT.darkened(k.jitter(0.0, 0.20)), Basis(), F.WOOD)
	for i in 28:                                             # its rim
		var p: Vector3 = FLOOR + k.radial(TAU * i / 28.0) * ROUND
		var q: Vector3 = FLOOR + k.radial(TAU * (i + 1) / 28.0) * ROUND
		k.beam(p - U * 0.05, q - U * 0.05, 0.10, F.DRIFT.darkened(0.30), F.WOOD)
	for i in 8:
		var p: Vector3 = FLOOR + k.radial(TAU * (i + 0.5) / 8.0) * (ROUND - 0.25)
		k.beam(Vector3(p.x, maxf(ground(p.x, p.z), -9.0) - 0.5, p.z), p - U * 0.06, 0.17, F.DRIFT.darkened(0.34), F.WOOD)
	var posts := []
	for i in 12:
		var turn := TAU * i / 12.0
		var d: Vector3 = k.radial(turn)
		var gap := d.dot((e - FLOOR).normalized()) > 0.90 or d.dot(_top_way()) > 0.86
		posts.append(Vector3.INF if gap else FLOOR + d * (ROUND - 0.09))
	for i in 12:
		var p: Vector3 = posts[i]
		if p == Vector3.INF:
			continue
		k.beam(p - U * 0.25, p + U * 0.86, 0.085, F.DRIFT.darkened(0.12), F.WOOD)
		k.bead(p + U * 0.88, 0.062, 0.05, F.DRIFT.lightened(0.05), F.WOOD)
		var q: Vector3 = posts[(i + 1) % 12]
		if q != Vector3.INF:
			k.swag(p + U * 0.78, q + U * 0.78, 0.09, 0.022, F.ROPE_PALE)
			k.swag(p + U * 0.42, q + U * 0.42, 0.09, 0.018, F.ROPE_PALE)
	# the desk, its back to the well
	var t := _desk()
	var b := _desk_basis()
	for s in [-0.38, 0.38]:
		k.beam(t + b * Vector3(s, 0, 0.16), t + b * Vector3(s, 0.86, 0.16), 0.055, F.OAK, F.WOOD)
		k.beam(t + b * Vector3(s, 0, -0.18), t + b * Vector3(s, 0.98, -0.18), 0.055, F.OAK, F.WOOD)
	k.block(t + b * Vector3(0, 0.95, 0), Vector3(0.98, 0.035, 0.56), F.OAK.lightened(0.08), b * Basis(Vector3.RIGHT, 0.24), F.WOOD)
	k.block(t + b * Vector3(-0.08, 0.985, 0.02), Vector3(0.34, 0.006, 0.26), Color("faf2dd"), b * Basis(Vector3.RIGHT, 0.24), 0)
	k.lathe(t + b * Vector3(0.32, 0.985, -0.12), PackedVector2Array([Vector2(0.045, 0.0), Vector2(0.052, 0.03), Vector2(0.044, 0.07), Vector2(0.020, 0.085), Vector2(0.022, 0.105), Vector2(0.004, 0.105)]), Color("2b4fae"), 10, 0)
	k.beam(t + b * Vector3(0.325, 1.06, -0.12), t + b * Vector3(0.41, 1.33, -0.17), 0.010, Color("f4ead2"), 0)
	F.petal(k, t + b * Vector3(0.35, 1.13, -0.13), t + b * Vector3(0.44, 1.42, -0.20), 0.05, Color("f4ead2"))
	k.lamp(t + b * Vector3(-0.42, 1.30, -0.20), 0.72)
	k.beam(t + b * Vector3(-0.42, 0.9, -0.20), t + b * Vector3(-0.42, 1.62, -0.20), 0.030, F.IRON)
	k.beam(t + b * Vector3(-0.42, 1.60, -0.20), t + b * Vector3(-0.42, 1.55, -0.02), 0.020, F.IRON)
	for i in 6:                                              # leaves laid ready in a basket
		k.lathe(t + b * Vector3(0.80, 0.30 + 0.022 * i, 0.05), PackedVector2Array([Vector2(0.30 - 0.012 * i, 0.03), Vector2(0.17, 0.0), Vector2(0.01, 0.012)]), LEAF.darkened(0.05 * (i % 3)), 11, F.WORN)
	k.lathe(t + b * Vector3(0.80, 0.0, 0.05), PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.30, 0.30), Vector2(0.33, 0.33), Vector2(0.29, 0.33), Vector2(0.22, 0.04)]), Color("b98f58"), 14, F.STRAW)
	# the crane: a bent pole, a chain, a can hanging just over the water
	var c: Vector3 = FLOOR + k.radial(PI * 0.5 + 0.42) * (ROUND - 0.35)
	var over: Vector3 = FLOOR + k.radial(PI * 0.5 + 0.42) * (ROUND + 0.95)
	k.limb(c, c + U * 1.6, over + U * 1.95, 0.055, 0.030, 7, F.DARK_OAK)
	k.beam(over + U * 1.93, over + U * 0.62, 0.012, F.IRON, k.BRASS)
	k.lathe(over + U * 0.16, PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.13, 0.02), Vector2(0.15, 0.24), Vector2(0.135, 0.24), Vector2(0.115, 0.04)]), Color("c47a4a"), 12, k.BRASS)
	k.hoop(over + U * 0.44, 0.15, 0.010, F.IRON, Basis(Vector3.RIGHT, PI * 0.5), 12, k.BRASS)
	F.path_lamp(k, on_ground(LAND.x - 1.6, LAND.z + 1.7), 1.15)
	F.bench(k, FLOOR + Vector3(-0.2, 0.02, -ROUND + 0.62), 0.0, 1.7)


func _desk() -> Vector3:
	return FLOOR + Vector3(0.55, 0.025, ROUND - 1.15)


func _desk_basis() -> Basis:
	return Basis(U, PI + 0.30)


## Out from the platform to where the drowned stair begins.
func _top_way() -> Vector3:
	return Vector3(0.52, 0, -0.854)


## The stair: t 0 under the platform's rail to 1 before the door.
func _step(t: float) -> Vector3:
	var turn := lerpf(3.52, 3.52 + 5.75, t)                   # from the platform round by the north and the cliff
	var r := lerpf(9.7, 3.1, pow(t, 0.9))
	var y := lerpf(0.02, -12.25, pow(t, 0.94))
	return Vector3(WELL.x + cos(turn) * r, y, WELL.y + sin(turn) * r / 1.12)


func _stair(k) -> void:
	var n := 72
	for i in n:
		var t := (i + 0.5) / n
		var p := _step(t)
		var q := _step(minf(1.0, t + 0.008))
		var o := _step(maxf(0.0, t - 0.008))
		var d := Vector3(q.x - o.x, 0, q.z - o.z).normalized()
		var x := U.cross(d)
		var deep := clampf(p.y - ground(p.x, p.z) + 0.6, 0.5, 5.0)
		k.block(p - U * deep * 0.5, Vector3(1.75, deep, 0.66), STONE.darkened(k.jitter(0.0, 0.10) + 0.06 * (i % 2)), Basis(x, U, d), F.WORN)
		k.block(p + d * 0.27 + U * 0.03, Vector3(1.83, 0.07, 0.16), STONE.lightened(0.10), Basis(x, U, d), F.WORN)
	for p: Vector3 in _lamps():
		k.lathe(p - U * 0.85, PackedVector2Array([Vector2(0.13, 0.0), Vector2(0.10, 0.10), Vector2(0.055, 0.16), Vector2(0.050, 0.62), Vector2(0.12, 0.68), Vector2(0.004, 0.69)]), STONE.darkened(0.05), 8, F.WORN)
	# the door: an arch in the well's far side, two leaves of old bronze, one of them open a hand's breadth
	var door := _door()
	for s in [-1.0, 1.0]:
		k.block(door + Vector3(0.0, 1.05, s * 0.98), Vector3(0.7, 2.5, 0.52), STONE.darkened(0.03), Basis(), F.WORN)
	for i in 7:
		var a := PI * (i + 0.5) / 7.0
		k.block(door + Vector3(0.0, 2.25 + sin(a) * 0.98, cos(a) * 0.98), Vector3(0.72, 0.50, 0.48), STONE.darkened(0.05 * (i % 2)), Basis(Vector3.RIGHT, -a + PI * 0.5), F.WORN)
	k.block(door + Vector3(-0.02, 1.25, -0.46), Vector3(0.09, 2.7, 0.60), Color("4f8d84"), Basis(), k.BRASS)
	k.block(door + Vector3(-0.20, 1.25, 0.46), Vector3(0.09, 2.7, 0.58), Color("4f8d84"), Basis(U, -0.55), k.BRASS)
	k.block(door + Vector3(-0.7, -0.35, 0), Vector3(1.6, 0.5, 2.4), STONE, Basis(), F.WORN)


func _door() -> Vector3:
	return Vector3(WELL.x + 3.5, -12.6, WELL.y - 0.4)


func _lamps() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 9:
		var t := (i + 0.6) / 9.0
		var p := _step(t)
		var in_ := Vector3(WELL.x - p.x, 0, WELL.y - p.z).normalized()
		out.append(p + in_ * 0.72 + U * 0.95)
	return out


## Butterbur leaves as wide as a table along the bank, ferns on the rocks' feet, irises in the shallows.
func _green() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1420
	var burs := PackedFloat32Array()
	var ferns := PackedFloat32Array()
	var iris := PackedFloat32Array()
	var tries := 2600 if not low else 1100
	for i in tries:
		var p := Vector2(rng.randf_range(1364.0, 1444.0), rng.randf_range(494.0, 552.0))
		var h: float = W.terrain_top_at(p.x, p.y)
		if absf(p.y - (533.6 + (p.x - 1390.0) * -0.13)) < 1.5 and p.x < 1405.0:
			continue
		var tilt := Vector2(W.terrain_top_at(p.x + 1.0, p.y) - W.terrain_top_at(p.x - 1.0, p.y), W.terrain_top_at(p.x, p.y + 1.0) - W.terrain_top_at(p.x, p.y - 1.0)).length() * 0.5
		var at := Vector3(p.x, h - 0.04, p.y)
		var turn := Basis(U, rng.randf() * TAU)
		if h > 0.12 and h < 1.5 and tilt < 0.45 and rng.randf() < 0.16:
			burs.append_array(row_of(Transform3D(turn.scaled(Vector3.ONE * rng.randf_range(0.7, 1.35)), at)))
		elif h > 0.3 and h < 16.0 and tilt > 0.35 and tilt < 2.6 and rng.randf() < 0.36:
			ferns.append_array(row_of(Transform3D(turn.scaled(Vector3.ONE * rng.randf_range(0.7, 1.7)), at)))
		elif h > -0.45 and h < 0.10 and rng.randf() < 0.42:
			iris.append_array(row_of(Transform3D(turn.scaled(Vector3.ONE * rng.randf_range(0.8, 1.3)), Vector3(p.x, h, p.y))))
	sow("butterburs", _butterbur(), burs, {"to": 120.0 if not low else 70.0, "cell": 40.0})
	sow("ferns", _fern(), ferns, {"to": 85.0 if not low else 45.0, "cell": 40.0, "shadow": false})
	sow("irises", _iris(), iris, {"to": 80.0 if not low else 45.0, "cell": 40.0, "shadow": false})


func _butterbur() -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 8
	for i in 5:
		var a := i * 2.4 + 0.3
		var h: float = [1.45, 1.10, 0.86, 1.24, 0.60][i]
		var top: Vector3 = k.radial(a) * (0.20 + 0.15 * i) + U * h
		k.limb(k.radial(a) * 0.05 - U * 0.1, k.radial(a) * 0.10 + U * h * 0.55, top, 0.030, 0.018, 5, Color("9dbb6c"))
		var r: float = [0.62, 0.54, 0.44, 0.58, 0.34][i]
		var lean := Basis(k.radial(a + PI * 0.5), -0.24 - 0.05 * i)
		var n := 14
		var tone := Color("5f9450").lerp(Color("8ab95e"), 0.2 * i)
		for q in n:
			if q == n - 1:
				continue                                 # the notch where the stalk comes in
			var t0 := a + PI + TAU * (q + 0.5) / n
			var t1 := a + PI + TAU * (q + 1.5) / n
			var e0: float = r * (1.0 + 0.05 * (q % 2))
			var e1: float = r * (1.0 + 0.05 * ((q + 1) % 2))
			var m0: Vector3 = top + lean * (k.radial(t0) * e0 * 0.55 + U * 0.055)
			var m1: Vector3 = top + lean * (k.radial(t1) * e1 * 0.55 + U * 0.055)
			var o0: Vector3 = top + lean * (k.radial(t0) * e0 - U * (0.02 + 0.04 * (q % 2)))
			var o1: Vector3 = top + lean * (k.radial(t1) * e1 - U * (0.02 + 0.04 * ((q + 1) % 2)))
			var col := tone.lightened(0.06 * (q % 2))
			k.face(top, m0, m1, top, col.lightened(0.10), k.GREEN)
			k.face(m0, o0, o1, m1, col, k.GREEN)
			k.face(m1, o1, o0, m0, col.lightened(0.14), k.GREEN)
	return k.build()


func _fern() -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 12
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
			var col := Color("4d8a4a").lerp(Color("96c169"), t)
			for s in [-1.0, 1.0]:
				var tip: Vector3 = p + side * s * w + out * 0.035 - U * 0.02
				k.face(last, last.lerp(p, 0.62), tip, tip, col, k.GREEN)
				k.face(tip, tip, last.lerp(p, 0.62), last, col.lightened(0.08), k.GREEN)
			last = p
	return k.build()


func _iris() -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 5
	for i in 9:
		var a := i * 2.4
		var foot: Vector3 = k.radial(a) * 0.05 * (1 + i % 3)
		var h: float = 0.62 + 0.10 * (i % 4)
		var tip: Vector3 = foot + k.radial(a) * 0.20 + U * h
		var x: Vector3 = k.radial(a + PI * 0.5) * 0.020
		k.face(foot - x, foot + x, foot.lerp(tip, 0.6) + x + U * 0.05, foot.lerp(tip, 0.6) - x + U * 0.05, Color("5f8f58"), k.GREEN)
		k.face(foot.lerp(tip, 0.6) - x + U * 0.05, foot.lerp(tip, 0.6) + x + U * 0.05, tip, tip, Color("86ad66"), k.GREEN)
	for i in 2:
		var c: Vector3 = k.radial(1.0 + 2.6 * i) * 0.10 + U * (0.74 + 0.12 * i)
		k.beam(Vector3(c.x * 0.4, 0, c.z * 0.4), c, 0.014, Color("6f9a5a"), k.GREEN)
		for q in 3:
			var d: Vector3 = k.radial(TAU * q / 3.0 + i)
			F.petal(k, c, c + d * 0.13 - U * 0.05, 0.085, Color("5a5fc8"), (U + d * 0.4).normalized())
			F.petal(k, c, c + k.radial(TAU * (q + 0.5) / 3.0 + i) * 0.05 + U * 0.11, 0.05, Color("7f86e2"), d)
		k.bead(c, 0.016, 0.02, Color("f2cf5a"))
	return k.build()


func wake() -> void:
	var a := on_ground(LAND.x, LAND.z, 0.10)
	var e := FLOOR + Vector3(-ROUND * 0.93, 0, ROUND * 0.36)
	var bend := Vector3(1393.0, 0.50, 533.4)
	for q: Array in [[a, bend], [bend, e]]:
		var d: Vector3 = (q[1] - q[0]).normalized()
		var x := U.cross(d).normalized()
		solid_box(Transform3D(Basis(x, d.cross(x), d), (q[0] + q[1]) * 0.5 - U * 0.05), Vector3(1.4, 0.14, q[0].distance_to(q[1]) + 0.2))
	solid_cylinder(FLOOR - U * 0.20, ROUND, 0.225)
	for i in 9:                                              # the first steps, down into the water
		var p := _step((i + 0.5) / 72.0)
		solid_box(Transform3D(Basis(), p - U * 0.4), Vector3(1.5, 0.8, 1.5))
	solid_box(Transform3D(_desk_basis(), _desk() + U * 0.5), Vector3(1.0, 1.0, 0.55))
	solid_box(Transform3D(Basis(), FLOOR + Vector3(-0.2, 0.25, -ROUND + 0.62)), Vector3(1.7, 0.5, 0.45))
	hotspot(_desk() + _desk_basis() * Vector3(0, 0.6, 0.75), 1.7, "regions.blue_spring.write", write)
	hotspot(FLOOR + _top_way() * (ROUND - 0.3) + U * 0.3, 1.6, "regions.blue_spring.look", _look, func(): return not bool(state().get("looked", false)))
	guests("dragonflies", PackedVector2Array([Vector2(1396.0, 520.0), Vector2(1412.0, 536.0)]), 7.0, 18.5)
	guests("fish", PackedVector2Array([Vector2(1402.0, 521.0)]), 5.0, 21.0)
	guests("frogs", PackedVector2Array([Vector2(1386.0, 518.0)]), 18.0, 5.0)
	guests("glowmoths", PackedVector2Array([Vector2(1390.0, 524.0), Vector2(1424.0, 540.0)]), 19.0, 5.0)


# ---- the letter ------------------------------------------------------------------------------------------------------
func begin() -> void:
	var st := state()
	boat = {"on": false, "s": 0.0, "q": 0.0, "held": 0, "home": false}
	if st.get("boat") is Dictionary:
		boat.merge(st.boat, true)
		boat.held = int(boat.held)
	_vs = 0.0
	_vq = 0.0
	_free = 0.0
	hand()
	_place_boat(0.0)
	for n in _lit:
		n.queue_free()
	_lit.clear()
	var one: MeshInstance3D = root.get_node_or_null("lantern")
	if one:
		one.visible = false
		for i in mini(LANTERNS, int(st.get("sent", 0))):
			var n: MeshInstance3D = one.duplicate()
			n.position = _lantern_at(i)
			n.visible = true
			root.add_child(n)
			_lit.append(n)


func write() -> void:
	var now := Time.get_ticks_msec() * 0.001
	if boat.on and not boat.home and now - _ask > 9.0:
		_ask = now
		var c := at_course(boat.s, boat.q)
		say("still", {"n": roundi(Vector2(FLOOR.x, FLOOR.z).distance_to(c) / 0.75 / 10.0) * 10})
		return
	var st := state()
	var line := int(st.get("line", 0)) % LINES
	st["line"] = line + 1
	var P = G.sys("player")
	if P:
		P.act("interact")
	say("l%d" % (line + 1), {}, 7.0)
	sound("ui_chime", _desk() + U, 0.3, 1.2)
	sound("splash", Vector3(LAUNCH.x, 0, LAUNCH.y), 0.25, 1.5, 1.0)
	launch()


## A new boat at the spring.
func launch() -> void:
	var best := 0.0
	var least := INF
	for i in 40:
		var d := _mid[i].distance_squared_to(LAUNCH)
		if d < least:
			least = d
			best = float(i)
	var w := way(best)
	boat = {"on": true, "s": best, "q": (LAUNCH - at_course(best, 0.0)).dot(Vector2(-w.y, w.x)), "held": 0, "home": false}
	_vs = 0.0
	_vq = 0.0
	_free = 3.0
	_told = false
	_keep()
	_place_boat(0.0)


func _keep() -> void:
	state()["boat"] = {"on": boat.on, "s": snappedf(boat.s, 0.1), "q": snappedf(boat.q, 0.1), "held": boat.held, "home": boat.home}


func _look() -> void:
	state()["looked"] = true
	say("deep", {}, 7.0)
	var P = G.sys("player")
	if P:
		P.act("kneel")
	sound("crystal_chime", Vector3(WELL.x, -2.0, WELL.y), 0.3, 0.6)


## Her wind: a push for the boat if it lies in the gust's way.
func _cast(e) -> void:
	if not boat.on or boat.home:
		return
	var g: Dictionary = Shore.cast_of(e, "wind")
	if g.is_empty():
		return
	var dir: Vector2 = g.to
	var rel := at_course(boat.s, boat.q) - Vector2(g.from.x, g.from.z)
	var along := rel.dot(dir)
	if along < -1.0 or along > REACH * (1.4 if g.big else 1.0) or (rel - dir * along).length() > 2.2 + 0.16 * along:
		return
	push(dir, PUSH * (1.6 if g.big else 1.0))


func push(dir: Vector2, strength: float) -> void:
	var w := way(boat.s)
	_vs += dir.dot(w) * strength
	_vq += dir.dot(Vector2(-w.y, w.x)) * strength
	if boat.held != 0:
		boat.held = 0
		_free = 3.5
		_keep()
	var c2 := at_course(boat.s, boat.q)
	var ws = G.sys("water")
	if ws:
		ws.ripple(c2.x, c2.y, 0.6)
	sound("splash", Vector3(c2.x, 0, c2.y), 0.16, 1.8)


## By hand, when it is caught and she stands beside it: off, and a little towards the middle.
func _nudge() -> void:
	var w := way(boat.s)
	var P = G.sys("player")
	if P:
		P.act("offer")
	push((w * 0.8 - Vector2(-w.y, w.x) * signf(boat.q)).normalized(), PUSH * 0.75)


## One step of its voyage. Returns true when it has come to the rope.
func sail(dt: float) -> bool:
	_free = maxf(0.0, _free - dt)
	if boat.held != 0:
		return false
	var s: float = boat.s
	var q: float = boat.q
	var h := half(s)
	var v := flow(s) * (1.0 - 0.5 * minf(1.0, q * q / (h * h)))
	var turn := angle_difference(way(s - 3.0).angle(), way(s + 6.0).angle()) / 9.0
	_vq += (-turn * v * v * 3.0 - 0.16 * q / h + 0.10 * sin(_t * 0.31 + s * 0.05)) * dt      # the bend throws it outward
	_vq *= exp(-DRAG * dt)
	_vs *= exp(-DRAG * dt)
	s += maxf(-1.5, v + _vs) * dt
	q += _vq * dt
	boat.s = clampf(s, 0.0, _end)
	boat.q = q
	if s >= _end:
		return true
	h = half(boat.s) - MARGIN
	if absf(q) > h:
		boat.q = clampf(q, -h, h)
		if _free <= 0.0:
			_caught(-1)
		else:
			_vq = -signf(q) * 0.3
		return false
	if _free <= 0.0:
		for n in SNAGS.size():
			var g: Array = SNAGS[n]
			if Vector2(boat.s - g[0], q - g[1]).length() < g[2] + 0.35:
				_caught(n + 1)
				break
	return false


func _caught(by: int) -> void:
	boat.held = by
	_vs = 0.0
	_vq = 0.0
	_keep()
	if not _told:
		_told = true
		say("held")


func drift(dt: float) -> void:
	if not boat.on:
		return
	_t += dt
	if not boat.home and sail(dt):
		_arrived()
	_place_boat(dt)


func _place_boat(dt: float) -> void:
	var n: Node3D = root.get_node_or_null("boat")
	if n == null:
		return
	n.visible = boat.on
	if not boat.on or _mid.is_empty():
		return
	var c2 := at_course(boat.s, boat.q)
	var ws = G.sys("water")
	var y: float = ws.surface_at(c2.x, c2.y) if ws and dt > 0.0 else 0.0
	var w := way(boat.s)
	var to := atan2(w.x, w.y) + clampf(_vq * 0.35, -0.7, 0.7) + 0.22 * sin(_t * 0.4)
	_yaw = lerp_angle(_yaw, to, 1.0 if dt == 0.0 else minf(1.0, dt * (1.2 if boat.held == 0 else 0.2)))
	n.transform = Transform3D(Basis(U, _yaw) * Basis(Vector3.BACK, 0.07 * sin(_t * 1.3)) * Basis(Vector3.RIGHT, 0.05 * sin(_t * 1.7 + 1.0)), Vector3(c2.x, y + 0.05, c2.y))
	if _hand != null:
		_hand.o.pos = n.position + U * 0.3
	_ripple -= dt
	if _ripple <= 0.0 and dt > 0.0 and ws and _her_near(n.position, 60.0):
		_ripple = 0.8 if boat.held == 0 else 2.2
		ws.ripple(c2.x, c2.y, 0.22)


func _her_near(p: Vector3, reach: float) -> bool:
	return sys._her.is_finite() and p.distance_squared_to(sys._her) < reach * reach


func _arrived() -> void:
	boat.home = true
	var st := state()
	st["sent"] = int(st.get("sent", 0)) + 1
	_keep()
	var p := Vector3(BRIDGE_X, 1.4, at_course(_end, boat.q).y)
	for i in 5:
		sound("bell_small", p + Vector3(0, 0, i - 2.0), 0.5, [1.0, 1.25, 1.5, 1.875, 2.0][i], 0.16 * i)
	if _her_near(p, 90.0):
		say("home%d" % mini(LANTERNS, int(st.sent)), {}, 7.0)
		done()                                               # she has seen it home herself
	begin()


## The hand that frees it: one hotspot that follows the boat.
func hand() -> void:
	var I = G.sys("interact")
	if I == null or _hand != null:
		return
	_hand = I.add({"pos": Vector3.ZERO, "radius": 2.6, "priority": 2, "prompt": G.t("regions.blue_spring.push"), "on_interact": _nudge,
		"enabled": func(): return boat.on and boat.held != 0 and not boat.home})
