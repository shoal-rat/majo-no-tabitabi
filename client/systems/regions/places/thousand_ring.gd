extends "res://systems/regions/place.gd"
## 千轮杉, the Thousand-Ring of the Hollow Cedars (docs/systems/regions.md): the oldest tree of the island, nearly a hundred
## metres to its last tip and hollow for the first twenty-seven. Other trees have seeded themselves on its limbs and in its
## broken top. One walks in through a cleft in its foot: a room with lamps, a slice of an older tree for a table whose rings
## can be read, steps along the wall up to a knot-hole, and outside it a bracket fungus wide enough to sit on. The light of
## the moss is carried here from the gorge's mouth (hollow_cedars.gd); from then on it lives in the bark.
## Learnt from the Jomon cedar and Wilson's stump on Yakushima and from the fire-hollowed redwoods.

const F := Forms
const Wayside := preload("res://systems/regions/wayside.gd")
const TreeKit := preload("res://systems/world/tree_kit.gd")
const U_ := Vector3.UP
const C := Vector2(-642.0, -690.0)
const TALL := 74.0                             # m: the bole up to where a storm took its top
const ROOM := 27.0                             # m: how high the hollow goes
const DOOR := -0.65                            # rad, from +x towards +z
const KNOT := 1.81
const SLIT := 2.45
const DECK := 15.2                             # the knot-hole's sill over the floor (m)
const HOLES := [[DOOR, 0.0, 2.0, 5.2, 0.46], [KNOT, DECK + 1.75, 1.55, 2.25, 0.36], [SLIT, 20.6, 0.42, 2.7, 0.20]]   # way, middle over the floor, half width, half height, how thick its lip is
const LIMBS := [[33.0, 0.55, 13.5, 0.46], [37.5, 2.95, 14.5, 0.52], [41.5, 5.10, 13.0, 0.48], [46.0, 1.55, 14.0, 0.54], [50.5, 3.95, 12.0, 0.50],
	[55.0, 0.10, 11.0, 0.50], [59.0, 2.35, 10.0, 0.52], [63.0, 4.60, 9.0, 0.48], [67.0, 1.05, 7.0, 0.46]]                 # height, way, how far out, the tree on its end
const GUESTS := [["maple2", 6.5, 1, 0.55], ["maple1", 5.5, 3, 0.60], ["cherry", 5.0, 0, 0.62], ["birch", 7.0, 4, 0.55], ["maple2", 7.5, 6, 0.50], ["hawthorn", 4.0, 2, 0.58], ["maple3", 6.0, 5, 0.55]]   # species, height, on which limb, how far along
const STEPS := 66
const SWEEP := 7.2                             # rad the steps go round: once and a bit more
const LAND := 0.42                             # rad: where the boards of the sill begin, short of the knot-hole's middle
const TABLE := Vector3(-0.35, 0.80, 0.30)      # its middle, from the room's
const READ := [0.10, 0.19, 0.27, 0.36, 0.45, 0.53, 0.62, 0.70, 0.79, 0.88]                                               # where the rings lie that can be read

var bark: ShaderMaterial
var rings: ShaderMaterial
var beam: ShaderMaterial
var _y := 0.0                                  # the floor
var _glow: OmniLight3D
var _read := 0
var _pick := 0.0
var _rise := -1.0                              # s since the light was brought, -1: not on its way
var _rang := 0
var _hung := false
var _hard := PackedVector3Array()          # the bole's walls, solid while she is near


func make_materials() -> void:
	_y = ground(C.x, C.y)
	var noise: Texture2D = load("res://render/tex/noise4.png")
	bark = old_wood()
	bark.set_shader_parameter("axis", Vector3(C.x, _y, C.y))
	var holes: Array[Vector4] = []
	for h: Array in HOLES:
		holes.append(Vector4(h[0], h[1], h[2], h[3]))
	bark.set_shader_parameter("hole", holes)
	rings = ShaderMaterial.new()
	rings.shader = load("res://render/tree_rings.gdshader")
	rings.set_shader_parameter("look_noise", noise)
	beam = ShaderMaterial.new()
	beam.shader = load("res://render/light_shaft.gdshader")
	beam.set_shader_parameter("look_noise", noise)


## The bark and the wood of the very old cedars, without an opening (a fallen one, roots over a path: hollow_cedars.gd).
static func old_wood() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://render/old_wood.gdshader")
	m.set_shader_parameter("bark", TreeKit.bark())
	m.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	var none: Array[Vector4] = [Vector4(0, -9999, 1, 1), Vector4(0, -9999, 1, 1), Vector4(0, -9999, 1, 1)]
	m.set_shader_parameter("hole", none)
	return m


# ---- its shape -------------------------------------------------------------------------------------------------------
## 1 on the back of a rib, -1 in the furrow between two.
static func rib(a: float, y: float) -> float:
	var t := a + y * 0.007
	return 0.46 * cos(t * 7.0 + 0.9) + 0.30 * cos(t * 11.0 + 2.2) + 0.24 * cos(t * 4.0 + 4.1)


static func outer(a: float, y: float) -> float:
	var u := clampf(y / TALL, 0.0, 1.0)
	return 3.1 + 5.2 * pow(1.0 - u, 0.92) + 2.6 * exp(-maxf(y, -2.2) / 2.7) + 0.9 * exp(-maxf(y, 0.0) / 10.0) \
		+ rib(a, y) * (1.25 * exp(-maxf(y, 0.0) / 8.0) + 0.42 * (1.0 - 0.5 * u))


static func inner(a: float, y: float) -> float:
	var u := clampf(y / ROOM, 0.0, 1.0)
	return maxf(0.05, 6.1 * pow(1.0 - pow(u, 2.5), 0.62) + (0.20 * cos(a * 5.0 + 1.0 + y * 0.11) + 0.13 * cos(a * 9.0 - y * 0.2)) * (1.0 - u))


func _on(a: float, r: float, y: float) -> Vector3:
	return Vector3(C.x + cos(a) * r, _y + y, C.y + sin(a) * r)


## A point of an opening's rim on the bole's outer or inner side; phi goes round it.
func _rim(h: Array, phi: float, inside: bool, grow := 1.0) -> Vector3:
	var y: float = h[1] + sin(phi) * h[3] * grow
	var a: float = h[0]
	var r := 0.0
	for q in 3:
		r = inner(a, y) if inside else outer(a, y)
		a = h[0] + cos(phi) * h[2] * grow / maxf(r, 0.6)
	return _on(a, r, y)


static func _open(a: float, y: float, r: float) -> bool:
	for h: Array in HOLES:
		var d: float = angle_difference(h[0], a) * r / h[2]
		var e: float = (y - h[1]) / h[3]
		if d * d + e * e < 1.0:
			return true
	return false


class Bark:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var tri := PackedInt32Array()
	var faces := PackedVector3Array()
	var floor_ := 0.0

	func at(v: Vector3, nn: Vector3, u: Vector2, kind: float, moss: float, sky: float, deep := 0.0) -> void:
		p.append(v)
		n.append(nn)
		uv.append(u)
		uv2.append(Vector2(kind, 0))
		col.append(Color(clampf(moss, 0, 1), clampf(sky, 0, 1), clampf(deep, 0, 1), clampf((v.y - floor_) / 80.0, 0, 1)))

	## Points in rows of nx, seen from `front`; each vertex's [tile, moss, sky].
	func sheet(pts: PackedVector3Array, nx: int, front: Vector3, info: Array, hard := true) -> void:
		var ny := pts.size() / nx
		var o := p.size()
		var m := (ny / 2 - (1 if ny == 2 else 0)) * nx + nx / 2 - (1 if nx == 2 else 0)
		var turned := (pts[m + 1] - pts[m]).cross(pts[m + nx] - pts[m]).dot(front - pts[m]) < 0.0
		var sum := PackedVector3Array()
		sum.resize(pts.size())
		for j in ny - 1:
			for i in nx - 1:
				var a := j * nx + i
				var nn := (pts[a + 1] - pts[a]).cross(pts[a + nx] - pts[a]) + (pts[a + nx] - pts[a + nx + 1]).cross(pts[a + 1] - pts[a + nx + 1])
				for k: int in [a, a + 1, a + nx, a + nx + 1]:
					sum[k] += -nn if turned else nn
				tri.append_array(PackedInt32Array([o + a, o + a + 1, o + a + nx + 1, o + a, o + a + nx + 1, o + a + nx]) if turned
					else PackedInt32Array([o + a, o + a + nx + 1, o + a + 1, o + a, o + a + nx, o + a + nx + 1]))
				if hard:
					faces.append_array(PackedVector3Array([pts[a], pts[a + 1], pts[a + nx + 1], pts[a], pts[a + nx + 1], pts[a + nx]]))
		for k in pts.size():
			at(pts[k], sum[k].normalized() if sum[k].length_squared() > 1e-9 else Vector3.UP, info[k][0], 0.0, info[k][1], info[k][2])

	## A limb, a root, the lip of an opening. moss on top of it. Its bark's ridges run along it.
	func tube(line: PackedVector3Array, r: PackedFloat32Array, sides: int, moss: float, sky := 1.0, hard := true, ring := false) -> void:
		var o := p.size()
		var last := line.size() - 1
		var x := (line[1] - line[0]).cross(Vector3(0.31, 0.93, 0.2)).normalized()
		var run := 0.0
		var most := 0.0
		for e in r:
			most = maxf(most, e)
		var turns := maxf(1.0, roundf(most * 2.0))
		for j in line.size():
			var t := (line[1] - line[last - 1]).normalized() if ring and (j == 0 or j == last) else (line[mini(j + 1, last)] - line[maxi(j - 1, 0)]).normalized()
			x = x.slide(t).normalized()
			var z := x.cross(t)
			if j:
				run += line[j].distance_to(line[j - 1])
			for i in sides + 1:
				var a := TAU * i / sides
				var d := x * cos(a) + z * sin(a)
				at(line[j] + d * r[j] * (1.0 + 0.09 * sin(a * 3.0 + run * 0.4)), d, Vector2(turns * i / sides, run / 3.4), 0.0, moss * (0.45 + 0.55 * d.y) + 0.12, sky * (0.72 + 0.28 * d.y))
		for j in last:
			for i in sides:
				var a := o + j * (sides + 1) + i
				var b := a + sides + 1
				tri.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))
				if hard:
					faces.append_array(PackedVector3Array([p[a], p[b], p[b + 1], p[a], p[b + 1], p[a + 1]]))

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_INDEX] = tri
		return a


## One side of the bole's wall.
func _wall(b: Bark, inside: bool, ys: Array, cols: int) -> void:
	var o := b.p.size()
	var nx := cols + 1
	for j in ys.size():
		for i in nx:
			var a := TAU * i / cols
			var y: float = ys[j]
			var top := smoothstep(66.0, TALL, y) * (2.6 * sin(a * 5.0 + 0.7) + 1.7 * sin(a * 9.0 + 2.0)) if not inside else 0.0
			var r := inner(a, y) if inside else outer(a, y)
			var e := 0.03
			var da := _on(a + e, inner(a + e, y) if inside else outer(a + e, y), y) - _on(a - e, inner(a - e, y) if inside else outer(a - e, y), y)
			var dy := _on(a, inner(a, y + e) if inside else outer(a, y + e), y + e) - _on(a, inner(a, y - e) if inside else outer(a, y - e), y - e)
			var nn := da.cross(dy).normalized()                 # points inwards
			var f := rib(a, y)
			if inside:
				b.at(_on(a, r, y), nn, Vector2(9.0 * i / cols, y / 3.4), 2.0, 0.55 * exp(-y / 2.0) + 0.16, 0.30 + 0.18 * exp(-y / 5.0))
			else:
				b.at(_on(a, r, y + top), -nn, Vector2(15.0 * i / cols, y / 3.4), 1.0,
					0.86 * exp(-maxf(y, 0.0) / 11.0) + 0.30 * smoothstep(0.2, -0.9, sin(a)) + 0.10, 0.60 + 0.40 * smoothstep(0.0, 24.0, y) + 0.18 * f, 0.5 - 0.75 * f)
	for j in ys.size() - 1:
		for i in cols:
			var q := o + j * nx + i
			b.tri.append_array(PackedInt32Array([q, q + nx + 1, q + 1, q, q + nx, q + nx + 1]) if inside else PackedInt32Array([q, q + 1, q + nx + 1, q, q + nx + 1, q + nx]))
			var a := TAU * (i + 0.5) / cols
			var y: float = (float(ys[j]) + float(ys[j + 1])) * 0.5
			if not _open(a, y, inner(a, y) if inside else outer(a, y)):
				b.faces.append_array(PackedVector3Array([b.p[q], b.p[q + 1], b.p[q + nx + 1], b.p[q], b.p[q + nx + 1], b.p[q + nx]]))


## The elbow of a limb: out from the bole, then up. at 0..1.
func _limb(l: Array, u: float) -> Vector3:
	var a: float = l[1]
	var from := outer(a, l[0]) * 0.55
	return _on(a + 0.10 * sin(u * 3.0), lerpf(from, l[2], sin(u * PI * 0.5)), float(l[0]) + 6.0 * (1.0 - cos(u * PI * 0.5)) - 0.9 * sin(u * PI))


# ---- always there ----------------------------------------------------------------------------------------------------
func far() -> void:
	_y = ground(C.x, C.y)
	var b := Bark.new()
	b.floor_ = _y
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000
	var cols := 72 if not low else 44
	_wall(b, false, [-7.0, -5.0, -3.4, -2.2, -1.2, -0.4, 0.4, 1.2, 2.2, 3.4, 5.0, 7.0, 9.5, 12.0, 14.5, 17.0, 20.0, 23.5, 27.0, 31.0, 35.5, 40.0, 45.0, 50.0, 55.0, 60.0, 64.0, 67.0, 70.0, 72.0, TALL], cols)
	_wall(b, true, [-0.4, 0.8, 2.2, 4.0, 6.2, 8.6, 11.0, 13.4, 15.8, 18.2, 20.6, 22.8, 24.6, 25.9, 26.6, 26.95], 48 if not low else 32)
	# where the top broke off there is earth now
	var pts := PackedVector3Array()
	var info := []
	for j in 4:
		for i in 25:
			var a := TAU * i / 24
			var r: float = outer(a, TALL) * [1.02, 0.7, 0.35, 0.02][j]
			pts.append(_on(a, r, [TALL - 3.4, TALL - 2.2, TALL - 1.4, TALL - 1.1][j]))
			info.append([Vector2(i / 6.0, j / 3.0), 1.0, 0.9])
	b.sheet(pts, 25, _on(0, 0, 200.0), info)
	for h: Array in HOLES:                                   # through the wall, with a lip grown round each end
		const N := 28
		pts = PackedVector3Array()
		info = []
		var lip := PackedVector3Array()
		var sill := PackedVector3Array()
		for j in 6:
			var t := j / 5.0
			for i in N + 1:
				var phi := TAU * i / N
				var q := _rim(h, phi, false).lerp(_rim(h, phi, true), t)
				if j == 0:
					lip.append(q)
				if j == 5:
					sill.append(q)
				q += (_on(h[0], lerpf(outer(h[0], h[1]), inner(h[0], h[1]), t), h[1]) - q).normalized() * (0.10 + 0.16 * sin(phi * 5.0 + t * 4.0)) * sin(PI * t) * minf(1.0, float(h[2]))
				pts.append(q)
				info.append([Vector2(i / float(N) * maxf(1.0, roundf(h[3])), t * 1.4), 0.45 * (1.0 - t), lerpf(0.75, 0.34, t)])
		b.sheet(pts, N + 1, _on(h[0], (outer(h[0], h[1]) + inner(h[0], h[1])) * 0.5, h[1]), info)
		var r1 := PackedFloat32Array()
		var r2 := PackedFloat32Array()
		for i in N + 1:
			r1.append(float(h[4]) * (1.0 + 0.22 * sin(i * TAU / N * 3.0 + 1.0)))
			r2.append(float(h[4]) * 0.42)
		b.tube(lip, r1, 7, 0.75, 0.8, false, true)
		b.tube(sill, r2, 5, 0.1, 0.4, false, true)
	var many := 13 if not low else 8                          # roots, two of them the door's posts
	for i in many + 2:
		var a := DOOR + (0.46 if i == many else -0.46) if i >= many else TAU * (i + 0.5 * rng.randf()) / many
		if i < many and absf(angle_difference(a, DOOR)) < 0.62:
			continue
		var long := rng.randf_range(11.0, 21.0) if i < many else 8.5
		var turn := rng.randf_range(-0.30, 0.30) if i < many else 0.20 * signf(angle_difference(DOOR, a))
		var ph := rng.randf() * TAU
		var line := PackedVector3Array()
		var r := PackedFloat32Array()
		for j in 12:
			var u := j / 11.0
			var d := lerpf(outer(a, 1.0) * 0.74, outer(a, 0.0) + long, u)
			var w := a + turn * u + 0.05 * sin(u * 7.0 + ph) * u
			var x := C.x + cos(w) * d
			var z := C.y + sin(w) * d
			var thick := lerpf(1.75, 0.20, pow(u, 0.62)) * (1.0 if i < many else 0.72)
			line.append(Vector3(x, lerpf(_y + 2.1, ground(x, z) + thick * 0.18, smoothstep(0.0, 0.42, u)), z))
			r.append(thick)
		b.tube(line, r, 8, 0.95, 0.85)
	for l: Array in LIMBS:
		var line := PackedVector3Array()
		var r := PackedFloat32Array()
		for j in 10:
			var u := j / 9.0
			line.append(_limb(l, u))
			r.append(lerpf(2.0 - 0.012 * l[0], float(l[3]) * 1.75, pow(u, 0.7)) + (0.5 * (1.0 - u * 5.0) if u < 0.2 else 0.0))
		b.tube(line, r, 8, 1.0, 0.9, false)
	surface("bole", b.arrays(), {"finish": bark, "to": 2300.0})
	_hard = b.faces


## The trees that grow on it are the wood's own (systems/world/grove.gd), hung in the air.
func _hang() -> void:
	if _hung or W == null or not ("grove" in W) or W.grove == null:
		return
	_hung = true
	var by := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var put := func(species: String, at: Vector3, k: float) -> void:
		if not W.grove.takes("flora_" + species):
			return
		var a := rng.randf() * TAU
		var hue := rng.randf()
		var c := cos(a) * k
		var s := sin(a) * k
		if not by.has(species):
			by[species] = PackedFloat32Array()
		by[species].append_array(PackedFloat32Array([c, 0.0, s, at.x, 0.0, k, 0.0, at.y, -s, 0.0, c, at.z, 0.14 + 0.16 * hue, 0.34 + 0.12 * hue, 0.10, 0.0, 1.0, 1.0, 1.0, 0.0]))
	for l: Array in LIMBS:
		put.call("cedar", _limb(l, 1.0) - U_ * 0.6, l[3])
	for q: Array in [[0.4, 1.5, 0.58], [2.5, 1.7, 0.52], [4.6, 1.4, 0.55]]:
		put.call("cedar", _on(q[0], q[1], TALL - 2.4), q[2])
	for g: Array in GUESTS:
		var tall := float(TreeKit.row(g[0]).get("height", 10.0))
		put.call(g[0], _limb(LIMBS[g[2]], g[3]) + U_ * 0.8, float(g[1]) / tall)
	for species: String in by:
		W.grove.add("the_thousand_ring", "flora_" + species, by[species], PackedInt32Array(), 1.0 if species == "cedar" else 2.2)


func begin() -> void:
	_hang()
	_show(1.2 if state().get("done", false) else 0.0)


# ---- inside ----------------------------------------------------------------------------------------------------------
func near() -> void:
	_y = ground(C.x, C.y)
	solid_faces(_hard)
	var k := part("steps", {"to": 220.0})
	k.rng.seed = 12
	_steps(k)
	_deck(part("deck", {"to": 420.0}))
	_room(part("room", {"to": 90.0, "shadow": false}))
	_bank(part("bank", {"to": 420.0, "finish": Wayside.stone()}))
	_table()
	_sprouts(part("sprouts", {"to": 160.0, "shadow": false}))
	# a blade of sun through the slit, down to the table
	var a := _on(SLIT, inner(SLIT, 21.0) - 0.2, 21.4)
	var d := (_on(0.0, 0.0, 1.0) + Vector3(TABLE.x, 0, TABLE.z)) - a
	surface("beam", shaft_arrays([[a - d.normalized() * 1.2, d.length() + 1.0, 0.42, 1.0], [a - d.normalized() * 1.2 + Vector3(0.2, 0.9, 0.1), d.length() + 1.0, 0.25, 0.7]], d.normalized()), {"finish": beam, "shadow": false, "to": 120.0})


## Shafts of light: quads whose vertices carry [foot of the shaft's axis, way] and are turned to the eye in the shader.
## Each row: where it starts, how long, how wide, how strong. way: a fixed direction, or ZERO: with the sun.
static func shaft_arrays(rows: Array, way := Vector3.ZERO) -> Array:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var tri := PackedInt32Array()
	for q: Array in rows:
		var o := p.size()
		for i in 4:
			p.append(q[0])
			n.append(way if way != Vector3.ZERO else U_)
			uv.append(Vector2(-1.0 if i % 2 == 0 else 1.0, 0.0 if i < 2 else 1.0))
			uv2.append(Vector2(q[1], q[2]))
			col.append(Color(q[3], 0.0 if way == Vector3.ZERO else 1.0, fposmod(q[0].x * 0.137 + q[0].z * 0.071, 1.0)))
		tri.append_array(PackedInt32Array([o, o + 1, o + 3, o, o + 3, o + 2]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = tri
	return a


## Height and way of the steps at u 0..1.
static func stair(u: float) -> Vector2:
	return Vector2(KNOT - LAND - SWEEP * (1.0 - u), DECK * u)


## Boards let into the wall, a rope on posts along them; what one walks on is a smooth ramp under their edges.
func _steps(k) -> void:
	var ramp := PackedVector3Array()
	var last: Vector3
	for i in STEPS:
		var u := (i + 1.0) / STEPS
		var s := stair(u)
		var r := inner(s.x, s.y)
		var d := Vector3(cos(s.x), 0, sin(s.x))
		var t := Vector3(-d.z, 0, d.x)
		var from := _on(s.x, r - 1.45, s.y - 0.05)
		var to := _on(s.x, r + 0.45, s.y - 0.05)
		var tone := F.OAK.darkened(k.jitter(0.0, 0.16))
		k.beam(from, to, 0.09, tone, F.WOOD, SWEEP / STEPS * r * 0.86)
		k.limb(from + d * 0.35 - U_ * 0.02, from + d * 0.9 - U_ * 0.34, _on(s.x, r + 0.2, s.y - 0.75), 0.05, 0.06, 5, F.DARK_OAK)
		if i % 4 == 0:
			k.beam(from + d * 0.08 - U_ * 0.1, from + d * 0.08 + U_ * 0.95, 0.055, F.DARK_OAK, F.WOOD)
			k.bead(from + d * 0.08 + U_ * 0.97, 0.05, 0.05, F.DARK_OAK, F.WOOD)
			if i:
				k.swag(last, from + d * 0.08 + U_ * 0.86, 0.10, 0.022, F.ROPE_PALE)
			last = from + d * 0.08 + U_ * 0.86
		if i % 11 == 5:                                      # a lamp hangs at every quarter turn
			k.cord(PackedVector3Array([_on(s.x, r - 0.1, s.y + 2.9), _on(s.x, r - 0.55, s.y + 2.75), _on(s.x, r - 0.6, s.y + 2.35)]), 0.012, F.ROPE_PALE)
			k.lamp(_on(s.x, r - 0.6, s.y + 2.15), 1.05)
		# the ramp
		var s0 := stair(float(i) / STEPS)
		var r0 := inner(s0.x, s0.y)
		var a0 := _on(s0.x, r0 - 1.5, s0.y - 0.02)
		var b0 := _on(s0.x, r0 + 0.4, s0.y - 0.02)
		var a1 := _on(s.x, r - 1.5, s.y - 0.02)
		var b1 := _on(s.x, r + 0.4, s.y - 0.02)
		ramp.append_array(PackedVector3Array([a0, b0, b1, a0, b1, a1]))
	# a threshold of boards through the knot-hole
	for i in 9:
		var r := lerpf(inner(KNOT, DECK) - 1.6, outer(KNOT, DECK) + 0.9, (i + 0.5) / 9.0)
		var t := Vector3(-sin(KNOT), 0, cos(KNOT))
		var m := _on(KNOT, r, DECK - 0.05)
		k.beam(m - t * 1.25, m + t * 1.25, 0.08, F.OAK.darkened(k.jitter(0.0, 0.18)), F.WOOD, 0.44)
	var t := Vector3(-sin(KNOT), 0, cos(KNOT)) * 1.35
	var a := _on(KNOT, inner(KNOT, DECK) - 1.7, DECK - 0.01)
	var b := _on(KNOT, outer(KNOT, DECK) + 1.0, DECK - 0.01)
	ramp.append_array(PackedVector3Array([a - t, b - t, b + t, a - t, b + t, a + t]))
	solid_faces(ramp)


## A bracket fungus outside the knot-hole: bands of ochre and rust, a cream rim, and on it a rail, a bench and a lamp.
func _deck(k) -> void:
	var d := Vector3(cos(KNOT), 0, sin(KNOT))
	var t := Vector3(-d.z, 0, d.x)
	var c := _on(KNOT, outer(KNOT, DECK) - 0.9, DECK)
	const N := 26
	var reach := func(phi: float) -> float: return 4.3 * (1.0 + 0.06 * sin(phi * 5.0) + 0.04 * sin(phi * 9.0 + 1.0))
	var bands := [[0.0, 0.0, Color("b06a34")], [0.42, 0.02, Color("b9742f")], [0.62, 0.00, Color("8f4d2a")], [0.80, -0.03, Color("d09a52")], [0.93, -0.09, Color("e9cf9a")], [1.0, -0.22, Color("f3e6c4")], [0.95, -0.42, Color("ecdcb6")], [0.55, -0.95, Color("d8c093")], [0.10, -1.7, Color("c4a878")]]
	var pts := []
	for q: Array in bands:
		var ring := PackedVector3Array()
		for i in N + 1:
			var phi := -PI * 0.5 + PI * i / N
			var r: float = reach.call(phi) * q[0]
			ring.append(c + (d * cos(phi) + t * sin(phi) * 1.12) * r + U_ * (float(q[1]) - 0.02 + (0.03 * sin(phi * 7.0) if q[0] > 0.5 else 0.0)))
		pts.append(ring)
	var hard := PackedVector3Array()
	for j in bands.size() - 1:
		for i in N:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var e: Vector3 = pts[j + 1][i + 1]
			var g: Vector3 = pts[j + 1][i]
			k.gradient(a, b, e, g, bands[j][2], bands[j + 1][2], F.WORN) if j < 5 else k.gradient(g, e, b, a, bands[j + 1][2], bands[j][2], F.WORN)
			hard.append_array(PackedVector3Array([a, b, e, a, e, g]))
	solid_faces(hard)
	for i in 7:                                              # the rail
		var phi := -PI * 0.42 + PI * 0.84 * i / 6.0
		var r: float = reach.call(phi) * 0.90
		var foot := c + (d * cos(phi) + t * sin(phi) * 1.12) * r
		k.beam(foot - U_ * 0.12, foot + U_ * 0.92, 0.075, F.DARK_OAK, F.WOOD)
		k.bead(foot + U_ * 0.95, 0.07, 0.06, F.DARK_OAK, F.WOOD)
		if i:
			var phi0 := -PI * 0.42 + PI * 0.84 * (i - 1) / 6.0
			var f0 := c + (d * cos(phi0) + t * sin(phi0) * 1.12) * (float(reach.call(phi0)) * 0.90)
			for up in [0.84, 0.46]:
				k.swag(f0 + U_ * up, foot + U_ * up, 0.07, 0.024, F.ROPE_PALE)
			solid_box(Transform3D(F.basis(atan2((foot - f0).z, -(foot - f0).x)), (f0 + foot) * 0.5 + U_ * 0.5), Vector3(f0.distance_to(foot), 1.0, 0.10))
	F.bench(k, c + d * 2.0 - t * 2.2, atan2(d.x, d.z) + 0.35, 1.5, Color("7d8f4e"))
	k.beam(c + d * 1.3 + t * 2.75, c + d * 1.3 + t * 2.75 + U_ * 2.3, 0.08, F.DARK_OAK, F.WOOD)
	k.beam(c + d * 1.3 + t * 2.75 + U_ * 2.22, c + d * 1.95 + t * 2.5 + U_ * 2.3, 0.06, F.DARK_OAK, F.WOOD)
	k.lamp(c + d * 1.95 + t * 2.5 + U_ * 1.92, 1.15)
	for i in 6:                                              # smaller ones up the bark beside it
		var a := KNOT + [0.42, 0.55, -0.40, -0.52, 0.36, -0.60][i] as float
		var y: float = DECK + [3.2, 5.4, 2.4, 6.6, -3.1, -4.4][i]
		shelf(k, _on(a, outer(a, y) - 0.10, y), Vector3(cos(a), 0, sin(a)), [0.9, 0.6, 1.1, 0.7, 1.2, 0.8][i])


## A small bracket fungus growing out along d.
static func shelf(k, at: Vector3, d: Vector3, size: float) -> void:
	var t := Vector3(-d.z, 0, d.x)
	var rows := [[0.0, 0.05, Color("a5602f")], [0.55, 0.05, Color("8a4a28")], [0.85, 0.0, Color("dcae66")], [1.0, -0.10, Color("f3e6c4")], [0.6, -0.30, Color("dcc79c")], [0.0, -0.55, Color("c4a878")]]
	const N := 10
	for j in rows.size() - 1:
		for i in N:
			var q := []
			for e: Array in [[j, i], [j, i + 1], [j + 1, i + 1], [j + 1, i]]:
				var phi: float = -PI * 0.5 + PI * float(e[1]) / N
				q.append(at + (d * cos(phi) + t * sin(phi) * 1.15) * size * float(rows[e[0]][0]) + Vector3.UP * size * float(rows[e[0]][1]))
			k.gradient(q[0], q[1], q[2], q[3], rows[j][2], rows[j + 1][2], Forms.WORN) if j < 3 else k.gradient(q[3], q[2], q[1], q[0], rows[j + 1][2], rows[j][2], Forms.WORN)


## The hill was cut here for the tree to stand level: mossy rock holds it on the upper side.
func _bank(k) -> void:
	k.rng.seed = 12
	var hard := PackedVector3Array()
	for i in 10:                                             # up to the path that comes to the door
		var a := lerpf(2.9, 4.85, i / 9.0) + k.jitter(-0.06, 0.06) as float
		var r := 16.4 + [0.0, 2.6, 0.6, 3.4, 0.2, 3.0, 1.0, 3.6, 0.3, 1.8][i] as float
		var h := (1.9 + 1.4 * sin(PI * i / 9.0)) * k.jitter(0.8, 1.2) as float
		var p := on_ground(C.x + cos(a) * r, C.y + sin(a) * r)
		hard.append_array(F.crag(k, p + U_ * h * 0.12, Vector3(h * 1.35, h * 1.05, h * 1.0), PI * 0.5 - a + k.jitter(-0.3, 0.3) as float, Color("767d6c").darkened(k.jitter(0.0, 0.12)), 600 + i, -1000.0, 2 if not low else 1))
	for q in k._p.size():
		var p: Vector3 = k._p[q]
		k._uvs[q] = Vector2(0.0, maxf(0.0, p.y - ground(p.x, p.z)))
	solid_faces(hard)


## What has been carried in: lamps on long cords, a shelf of jars, cushions, a kettle, a broom rack by the door.
func _room(k) -> void:
	k.rng.seed = 5
	var mid := _on(0, 0, 0)
	for i in 9:                                              # lamps from the dark at the top, each at its own height
		var a := i * 2.4
		var r := 0.7 + 0.33 * i
		var y := 9.5 - 0.72 * i + (2.2 if i % 3 == 0 else 0.0)
		if r > 2.6:
			y = maxf(y, 5.2)
		var p := _on(a, r, y)
		k.cord(PackedVector3Array([_on(a, r * 0.25, 24.5), _on(a, r * 0.8, (24.5 + y) * 0.5), p + U_ * 0.3]), 0.011, F.ROPE_PALE)
		k.lamp(p, 0.85 + 0.25 * (i % 3))
	for i in 5:                                              # cushions round the table
		var a := 0.5 + i * TAU / 5.0
		var p := mid + Vector3(TABLE.x + cos(a) * 2.45, 0.10, TABLE.z + sin(a) * 2.45)
		F.sack(k, p, Vector3(0.34, 0.12, 0.34), F.basis(a), [Color("b8583f"), Color("d6a84e"), Color("5f7f5a"), Color("8a5a78"), Color("4f7389")][i], 20 + i, 7, 3.2, 0.5)
	var w := DOOR - 1.85                                      # a shelf let into the wall
	for s in 3:
		var y := 1.05 + 0.62 * s
		for i in 5:
			var a0 := w - 0.30 + 0.12 * i
			k.beam(_on(a0, inner(a0, y) - 0.14, y), _on(a0 + 0.125, inner(a0 + 0.125, y) - 0.14, y), 0.05, F.OAK, F.WOOD, 0.44)
		for i in 7:
			var a0 := w - 0.27 + 0.09 * i
			var p := _on(a0, inner(a0, y) - 0.17, y + 0.03)
			var h: float = k.jitter(0.13, 0.26)
			var g := Color.from_hsv(k.jitter(0.05, 0.5), 0.30, k.jitter(0.55, 0.85))
			if (i + s) % 4 == 3:                              # rolled papers between the jars
				for e in 3:
					k.beam(p + Vector3(0.03 * e, 0.03, 0.0), p + Vector3(0.03 * e, 0.24 + 0.03 * e, 0.02), 0.035, F.CREAM.darkened(0.06 * e))
			else:
				k.lathe(p, PackedVector2Array([Vector2(0.055, 0.0), Vector2(0.078, h * 0.35), Vector2(0.070, h * 0.75), Vector2(0.040, h * 0.9), Vector2(0.046, h)]), g, 9, F.WORN)
				k.bead(p + U_ * (h + 0.012), 0.043, 0.03, F.DRIFT, F.WOOD)
	F.pot(k, mid + Vector3(TABLE.x + 0.75, TABLE.y + 0.02, TABLE.z - 0.45), 0.6, 0.62)
	for i in 3:
		var a := 2.0 + i * 1.3
		k.lathe(mid + TABLE + Vector3(cos(a) * 1.05, 0.02, sin(a) * 1.05), PackedVector2Array([Vector2(0.028, 0.0), Vector2(0.045, 0.02), Vector2(0.05, 0.075), Vector2(0.042, 0.075), Vector2(0.032, 0.02), Vector2(0.002, 0.018)]), F.CREAM, 10, F.WORN)
	for i in 12:                                             # needles swept into a heap, a few cones
		var a: float = k.jitter(0.0, TAU)
		k.bead(_on(DOOR - 0.75, 4.9, 0.05) + Vector3(cos(a), 0, sin(a)) * k.jitter(0.1, 0.55), 0.05, 0.08, Color("7a4a2c"), F.WOOD)


## The slice of an older tree that serves as a table, on three of its own roots.
func _table() -> void:
	var c := _on(0, 0, 0) + TABLE
	var edge := func(a: float) -> float: return 1.72 * (1.0 + 0.05 * cos(a * 3.0 + 0.5) + 0.03 * cos(a * 7.0) + 0.015 * cos(a * 13.0))
	var p := PackedVector3Array([c])
	var uv := PackedVector2Array([Vector2.ZERO])
	var tri := PackedInt32Array()
	const N := 56
	for j in range(1, 5):
		for i in N:
			var a := TAU * i / N
			var u := j / 4.0
			p.append(c + Vector3(cos(a), 0, sin(a)) * float(edge.call(a)) * u)
			uv.append(Vector2(cos(a), sin(a)) * u)
			var o := 1 + (j - 1) * N
			if j == 1:
				tri.append_array(PackedInt32Array([0, 1 + i, 1 + (i + 1) % N]))
			else:
				tri.append_array(PackedInt32Array([o - N + i, o + i, o + (i + 1) % N, o - N + i, o + (i + 1) % N, o - N + (i + 1) % N]))
	var up := PackedVector3Array()
	up.resize(p.size())
	up.fill(U_)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = up
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = tri
	surface("rings", a, {"finish": rings, "shadow": false, "to": 90.0})
	var b := Bark.new()
	b.floor_ = _y
	var pts := PackedVector3Array()
	var info := []
	for j in 4:
		for i in N + 1:
			var w := TAU * i / N
			pts.append(c + Vector3(cos(w), 0, sin(w)) * float(edge.call(w)) * [1.0, 1.045, 1.04, 0.90][j] + U_ * [0.0, -0.05, -0.30, -0.36][j])
			info.append([Vector2(6.0 * i / N, j * 0.12), 0.05, 0.42])
	b.sheet(pts, N + 1, c + Vector3(cos(PI), -0.15, sin(PI)) * 9.0, info)
	for i in 3:
		var w := 0.6 + i * TAU / 3.0
		var line := PackedVector3Array()
		var r := PackedFloat32Array()
		for j in 6:
			var u := j / 5.0
			line.append(c + Vector3(cos(w + u * 0.3), 0, sin(w + u * 0.3)) * lerpf(0.55, 1.35, u * u) + U_ * lerpf(-0.30, -0.80, u))
			r.append(lerpf(0.30, 0.14, u))
		b.tube(line, r, 7, 0.2, 0.40)
	surface("table", b.arrays(), {"finish": bark, "shadow": false, "to": 90.0})
	solid_faces(b.faces)
	solid_cylinder(c - U_ * 0.45, 1.70, 0.44)


## Mushrooms at the foot and in the room: each with a cap that keeps a little light at night.
func _sprouts(k) -> void:
	k.rng.seed = 31
	for i in 46 if not low else 20:
		var inside := i % 4 == 0
		var a: float = k.jitter(0.0, TAU)
		if absf(angle_difference(a, DOOR)) < 0.42:
			continue
		var r: float = inner(a, 0.2) - k.jitter(0.25, 0.7) if inside else outer(a, 0.0) + k.jitter(0.3, 3.4)
		var x := C.x + cos(a) * r
		var z := C.y + sin(a) * r
		var at := Vector3(x, ground(x, z) - 0.02, z)
		for q in 3 + i % 4:
			var o := at + k.radial(q * 2.4) * k.jitter(0.0, 0.26) as Vector3
			var h: float = k.jitter(0.08, 0.26)
			var w: float = h * k.jitter(0.42, 0.68)
			var cap := Color("d8b25a") if i % 3 else Color("c9764a")
			k.lathe(o, PackedVector2Array([Vector2(h * 0.10, 0.0), Vector2(h * 0.07, h * 0.55), Vector2(h * 0.09, h * 0.85)]), F.CREAM, 6, F.WORN)
			k.lathe(o + U_ * h * 0.80, PackedVector2Array([Vector2(w * 0.96, -0.012), Vector2(w, 0.0), Vector2(w * 0.72, h * 0.20), Vector2(w * 0.30, h * 0.31), Vector2(0.002, h * 0.33)]), cap, 9, F.WORN)


# ---- in her presence -------------------------------------------------------------------------------------------------
func wake() -> void:
	var s := near_root.get_node_or_null("beam") as GeometryInstance3D
	if s:
		s.extra_cull_margin = 30.0                             # its cards unfold in the shader
	_glow = OmniLight3D.new()
	_glow.light_color = Color("ffc88a")
	_glow.light_energy = 2.3
	_glow.omni_range = 13.0
	_glow.omni_attenuation = 1.3
	_glow.shadow_enabled = false
	_glow.position = _on(0, 0, 5.4)
	near_root.add_child(_glow)
	hotspot(_on(0, 0, 0) + TABLE + Vector3(1.2, -0.2, -1.0), 2.4, "regions.thousand_ring.read", _ring)
	var d := Vector3(cos(KNOT), 0, sin(KNOT))
	hotspot(_on(KNOT, outer(KNOT, DECK) + 1.6, DECK + 0.6), 1.7, "regions.thousand_ring.sit", _sit)
	guests("glowmoths", PackedVector2Array([C + Vector2(16, -6), C + Vector2(-10, 15)]), 19.0, 5.0)
	guests("treebirds", PackedVector2Array([C + Vector2(20, 4), C + Vector2(-18, -12)]), 5.5, 18.5)
	guests("butterflies", PackedVector2Array([C + Vector2(15, -11), C + Vector2(6, 19)]), 8.0, 17.0)
	_show(1.2 if state().get("done", false) else 0.0)


func _show(high: float) -> void:
	bark.set_shader_parameter("lit", Vector2(high, 1.0 if high > 0.0 else 0.0))
	rings.set_shader_parameter("lit", clampf(high * 1.0, 0.0, 1.0))


## One of the rings that tell something, the next each time.
func _ring() -> void:
	var P = G.sys("player")
	if P:
		P.act("interact")
	_pick = 1.0
	rings.set_shader_parameter("pick", Vector2(READ[_read], 1.0))
	say("ring%d" % _read, {}, 6.5)
	sound("crystal_chime", _on(0, 0, 1.0), 0.30, 0.55 + 0.07 * _read)
	_read = (_read + 1) % READ.size()


func _sit() -> void:
	var P = G.sys("player")
	if P:
		P.act("sit_ground")
	say("rest%d" % (randi() % 3), {}, 5.0)


## The light of the moss has been brought to the door (hollow_cedars.gd).
func light() -> void:
	if _rise >= 0.0:
		return
	_rise = 0.0
	_rang = 0
	sound("bell", _on(DOOR, 6.0, 2.0), 0.45, 0.62)


func lit() -> bool:
	return bool(state().get("done", false))


func tick(dt: float, _her: Vector3) -> void:
	if _pick > 0.0 and _rise < 0.0:
		_pick = maxf(0.0, _pick - dt / 6.5)
		rings.set_shader_parameter("pick", Vector2(READ[(_read + READ.size() - 1) % READ.size()], smoothstep(0.0, 0.25, _pick)))
	if _rise >= 0.0:
		_rise += dt
		var out := clampf(_rise / 5.0, 0.0, 1.0)               # first the rings, from the heart to the bark
		rings.set_shader_parameter("lit", out)
		while _rang < READ.size() and out >= float(READ[_rang]):
			sound("crystal_chime", _on(0, 0, 1.0), 0.42, 0.5 * pow(2.0, [0, 2, 5, 7, 9, 12, 14, 17, 19, 24][_rang] / 12.0))
			_rang += 1
		var high := clampf((_rise - 4.0) / 8.0, 0.0, 1.0) * 1.2  # then the furrows, up to the tip
		bark.set_shader_parameter("lit", Vector2(high, 1.0 if high > 0.0 else 0.0))
		if _rise > 12.0:
			_rise = -1.0
			_show(1.2)
			if not lit():
				state()["done"] = true               # the valley's own row tells that something has been finished (hollow_cedars.gd)
				say("woke", {}, 7.0)
			else:
				say("again", {}, 4.5)
	if _glow:
		var sky = G.sys("sky")
		var day: float = 1.0 - clampf(float(sky.weather.night), 0.0, 1.0) if sky else 0.0
		_glow.light_energy = (2.3 + 3.2 * day) * (0.94 + 0.06 * sin(Time.get_ticks_msec() * 0.004))   # by day the eye is used to more
