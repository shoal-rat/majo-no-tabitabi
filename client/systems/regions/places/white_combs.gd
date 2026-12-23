extends "res://systems/regions/place.gd"
## 白梳滩, the White Combs: dunes that walk with the wind, rain water standing blue between them, and out in the surf seven
## white fins side by side like the teeth of a comb. (docs/systems/regions.md. Its real models: Lençóis Maranhenses and
## Tottori for the dunes, Porto Katsiki for the white rock.)
##
## The wind comes over the dunes in a tangle and leaves the fins in seven straight strands that stream out over the sea. A
## broom that weaves through all the six gaps, seaward through one and landward through the next, plaits them: the plait
## hangs over the water until the next day.
## On land three sand sledges wait (systems/regions/sand_sail.gd): each has a course of poles with ribbons, every pair of
## them a breath of wind for whoever goes between.

const Sail := preload("res://systems/regions/sand_sail.gd")
const SAIL_CLOTH := preload("res://render/sand_sail.gdshader")
const STRAND := preload("res://render/wind_strand.gdshader")
const CHALK := preload("res://render/chalk.gdshader")
const U_ := Vector3.UP
const LEVEL := 4.6
const CELL := 4.0                 # m, the water's cells
const X0 := 40.0
const Z0 := 640.0
const NX := 262
const NZ := 80
const PATIENCE := 16.0            # s from one gap to the next
const HALF := 4.6                 # half the width between two poles
const HUES := [Color("d9574a"), Color("e9b13c"), Color("3f8fb8")]
# where each course begins, where its poles stand; and the time a calm hand needs (s)
const COURSES := [
	{"id": "high", "par": 54.0, "from": Vector2(208, 748), "way": [Vector2(275, 809), Vector2(357, 808), Vector2(437, 815), Vector2(521, 804), Vector2(597, 829), Vector2(675, 845), Vector2(752, 865), Vector2(830, 879), Vector2(905, 906)]},
	{"id": "mid", "par": 42.0, "from": Vector2(375, 662), "way": [Vector2(431, 695), Vector2(497, 708), Vector2(553, 742), Vector2(617, 757), Vector2(671, 793), Vector2(729, 823), Vector2(796, 834), Vector2(854, 861), Vector2(905, 906)]},
	{"id": "low", "par": 64.0, "from": Vector2(150, 850), "way": [Vector2(232, 883), Vector2(314, 903), Vector2(398, 908), Vector2(483, 906), Vector2(571, 861), Vector2(653, 880), Vector2(735, 911), Vector2(819, 923), Vector2(904, 909)]},
]

var sail: Sail
var _chalk: ShaderMaterial
var _fins: Array = []             # {x, z, h}
var _gaps: Array = []             # {p, up}: the middle of each gap and how high it reaches
var _strands: ShaderMaterial
var _canvas: ShaderMaterial
var _wood: Material
var _sheet: MeshInstance3D
var _plait := 0.0                 # what the strands show, 0..1
var _woven := 0                   # gaps gone through
var _gap := -1                    # the last one, and which way she went
var _way := 0
var _since := 0.0
var _last := Vector3.ZERO
var _on := -1                     # the course she is on
var _next := 0
var _ran := 0.0
var _ribbons: Array = []          # MultiMesh of each course's ribbons
var _dust := 0.0
var _hum := 0.0
var _seen := false
var _dir := 0                     # which way along the comb she is weaving
var _shine := -1.0


func make_materials() -> void:
	_strands = ShaderMaterial.new()
	_strands.shader = STRAND
	_strands.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	_canvas = ShaderMaterial.new()
	_canvas.shader = SAIL_CLOTH
	_canvas.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	_wood = paint()
	_chalk = ShaderMaterial.new()
	_chalk.shader = CHALK
	_chalk.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	for f: Dictionary in row.get("fins", []):
		_fins.append({"x": float(f.x), "z": float(f.z), "h": float(f.h)})
	for i in range(1, _fins.size()):
		var a: Dictionary = _fins[i - 1]
		var b: Dictionary = _fins[i]
		_gaps.append({"p": Vector3((a.x + b.x) * 0.5, 0.0, (a.z + b.z) * 0.5), "up": minf(a.h, b.h) - 4.0})


# ---- seen from other lands -------------------------------------------------------------------------------------------
func far() -> void:
	var fine: Array = _acc()
	var coarse: Array = _acc()
	for i in _fins.size():
		_fin(fine, i, 30, 1.6)
		_fin(coarse, i, 14, 5.2)
	surface("fins", _done_acc(fine), {"finish": _chalk, "to": 620.0})
	surface("fins far", _done_acc(coarse), {"finish": _chalk, "from": 620.0})
	_far_strands()


static func _acc() -> Array:
	return [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]


static func _done_acc(a: Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = a[0]
	arrays[Mesh.ARRAY_NORMAL] = a[1]
	arrays[Mesh.ARRAY_COLOR] = a[2]
	arrays[Mesh.ARRAY_INDEX] = a[3]
	return arrays


static func _h(a: int, b: int, c := 0) -> float:
	var n := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


## A tooth of the comb: a blade of white stone, its narrow side to the gaps, its long side running out to sea. Level beds stand
## in and out of its face, rain has run grooves down it, the surf has bitten in at the foot.
func _skin(i: int, y: float, a: float) -> Vector3:
	var f: Dictionary = _fins[i]
	var tall: float = f.h
	var t := clampf(y / tall, 0.0, 1.0)
	var size := sqrt(tall / 110.0)
	var wide := size * (17.0 * pow(1.0 - pow(t, 2.1), 0.60) * (1.0 - 0.34 * t) + 1.1)          # half its length
	var thick := size * (5.3 * pow(1.0 - pow(t, 3.0), 0.55) * (1.0 - 0.50 * t) + 0.55)       # half its thickness
	var s := sin(a)
	var k := cos(a)
	var x := thick * signf(k) * pow(absf(k), 0.78)
	var z := wide * signf(s) * pow(absf(s), 0.90)
	if s > 0.0:
		z *= 1.0 - 0.34 * pow(t, 0.8)                                       # to the sea it sweeps back like a fin
	var bed := (y + 1.4 * sin(a + i) + 40.0) / 4.6
	var q := floori(bed)
	var hard := lerpf(_h(q, i, 3), _h(q + 1, i, 3), smoothstep(0.72, 1.0, bed - q))
	var out := 1.25 * (hard - 0.5)
	out += 0.85 * sin(a * 2.0 + y * 0.047 + i * 3.1) + 0.55 * sin(a * 3.0 - y * 0.081 + i * 1.7)
	out += 1.30 * (absf(sin(a * 3.5 + 0.8 * sin(y * 0.045 + i) + i * 2.0)) - 0.62)        # ribs, hollow between them
	out *= (1.0 - 0.62 * t) * size
	out -= 1.5 * exp(-pow((y - 1.3) / 1.7, 2.0)) - 1.4 * smoothstep(0.0, -5.0, y)
	var d := Vector2(k / maxf(thick, 0.5), s / maxf(wide, 0.5)).normalized()
	x += d.x * out + y * (0.078 + 0.018 * sin(i * 2.1)) + 2.2 * sin(t * PI) * (0.4 - 0.12 * i)
	z += d.y * out - y * 0.05 - 5.0 * t * t
	return Vector3(f.x + x, y, f.z + z)


## i: which tooth; round: corners of a ring, rise: metres between two rings.
func _fin(acc: Array, i: int, round_: int, rise: float) -> void:
	var tall: float = _fins[i].h
	var rows := maxi(4, int((tall + 11.0) / rise))
	var o: int = acc[0].size()
	var w := round_ + 1
	var p := PackedVector3Array()
	for r in rows + 1:
		var y := lerpf(-11.0, tall, float(r) / rows)
		for c in w:
			p.append(_skin(i, y, TAU * (c % round_) / round_))
	for r in rows + 1:
		for c in w:
			var at := p[r * w + c]
			var across := p[r * w + (c + 1) % round_] - p[r * w + (c + round_ - 1) % round_]
			var up := p[mini(r + 1, rows) * w + c] - p[maxi(r - 1, 0) * w + c]
			var n := up.cross(across).normalized()
			acc[0].append(at)
			acc[1].append(n)
			# what stands back behind its neighbours sees less of the sky
			var in_ := n.dot((p[r * w + (c + 1) % round_] + p[r * w + (c + round_ - 1) % round_] + p[mini(r + 1, rows) * w + c] + p[maxi(r - 1, 0) * w + c]) * 0.25 - at)
			acc[2].append(Color(clampf(1.0 - 1.6 * in_ / rise * 1.7, 0.45, 1.0), clampf(at.y / tall, 0.0, 1.0), i / 8.0, 1.0))
			if r < rows and c < round_:
				var e := o + r * w + c
				acc[3].append_array(PackedInt32Array([e, e + 1, e + w, e + 1, e + w + 1, e + w]))
	# the crown
	var mid := Vector3.ZERO
	for c in round_:
		mid += p[rows * w + c] / round_
	acc[0].append(mid + Vector3.UP * 0.5)
	acc[1].append(Vector3.UP)
	acc[2].append(Color(1.0, 1.0, i / 8.0, 1.0))
	for c in round_:
		acc[3].append_array(PackedInt32Array([o + rows * w + c, o + rows * w + c + 1, acc[0].size() - 1]))


## Seven strands of wind, each a pair of crossed ribbons; the shader lays them out and plaits them.
func _far_strands() -> void:
	var p := PackedVector3Array()
	var uv := PackedVector2Array()
	var tri := PackedInt32Array()
	for s in 2:
		var o := p.size()
		for i in 121:
			for e: float in [-1.0, 1.0]:
				p.append(Vector3(float(s), e, 0.0))
				uv.append(Vector2(i / 120.0, e))
		for i in 120:
			var a := o + i * 2
			tri.append_array(PackedInt32Array([a, a + 2, a + 3, a, a + 3, a + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = tri
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = _fins.size()
	for i in _fins.size():
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(_fins[i].x, 0.0, _fins[i].z)))
		mm.set_instance_custom_data(i, Color(float(i) / 7.0, float(_fins[i].h) / 200.0, _h(i, 5), 0.0))
	_parts.append(["strands", mm, {"finish": _strands, "shadow": false, "margin": 430.0}])


# ---- up close --------------------------------------------------------------------------------------------------------
func near() -> void:
	var faces := PackedVector3Array()
	var solid_acc := _acc()
	for i in _fins.size():
		_fin(solid_acc, i, 12, 7.0)
	for q: int in solid_acc[3]:
		faces.append(solid_acc[0][q])
	solid_faces(faces)
	_courses()
	_marram()
	_mats()


func _courses() -> void:
	var k = part("poles", {"to": 520.0})
	var ribbon := _ribbon_mesh()
	_ribbons.clear()
	for c in COURSES.size():
		var way: Array = COURSES[c].way
		var rows: Array = []
		var from: Vector2 = COURSES[c].from
		for i in way.size():
			var at: Vector2 = way[i]
			var to: Vector2 = way[mini(i + 1, way.size() - 1)]
			var along := (at - from).normalized() if i == way.size() - 1 else (to - from).normalized()
			var side := Vector2(-along.y, along.x)
			for s: float in [-1.0, 1.0]:
				var q := at + side * HALF * s
				var foot := Vector3(q.x, maxf(ground(q.x, q.y), LEVEL - 1.2), q.y)
				var tip := foot + Vector3(side.x * s * 0.25, 5.4 + maxf(0.0, LEVEL - foot.y), side.y * s * 0.25)
				k.limb(foot - U_ * 0.8, foot.lerp(tip, 0.5) + Vector3(side.x, 0, side.y) * 0.05, tip, 0.055, 0.03, 6, Forms.DRIFT)
				k.bead(tip + U_ * 0.06, 0.075, 0.10, HUES[c], 0)
				for r in 3:
					rows.append([tip - U_ * (0.25 + 0.42 * r), i, r])
			from = at
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = ribbon
		mm.instance_count = rows.size()
		for i in rows.size():
			mm.set_instance_transform(i, Transform3D(Basis(), rows[i][0]))
			mm.set_instance_custom_data(i, Color(_h(i, c), 1.7 - 0.25 * int(rows[i][2]), 0.0, 0.0))
			mm.set_instance_color(i, HUES[c] if int(rows[i][2]) != 1 else Color("f6ecd6"))
		_ribbons.append(mm)
		_parts.append(["ribbons %d" % c, mm, {"finish": _canvas, "to": 520.0, "shadow": false, "margin": 3.0}])
		_stand(k, c)


## Where a course begins: two sledges on their stand, a post with as many rings as the course's number.
func _stand(k, c: int) -> void:
	var from: Vector2 = COURSES[c].from
	var way: Vector2 = (COURSES[c].way[0] - from).normalized()
	var side := Vector2(-way.y, way.x)
	var yaw := atan2(way.x, way.y)
	var post := from - way * 1.2 + side * 2.4
	var foot := on_ground(post.x, post.y)
	k.limb(foot - U_ * 0.6, foot + U_ * 1.6, foot + U_ * 3.2, 0.075, 0.05, 8, Forms.DRIFT)
	for i in c + 1:
		k.hoop(foot + U_ * (2.3 + 0.22 * i), 0.085, 0.035, HUES[c], Basis(), 10, 0)
	k.block(foot + U_ * 1.55 + Vector3(way.x, 0, way.y) * 0.02, Vector3(0.95, 0.42, 0.05), Forms.PALE_WOOD, Basis(Vector3.UP, yaw + PI), Forms.WOOD)
	for i in 2:
		var at := from + side * (-2.6 - 1.9 * i) - way * 0.6
		var on := lying(normal_at(at.x, at.y), yaw + 0.12 * (i * 2 - 1))
		Sail.sledge(k, Transform3D(on, on_ground(at.x, at.y, 0.02)))
		solid_box(Transform3D(on, on_ground(at.x, at.y, 0.2)), Vector3(1.0, 0.4, 3.0))


static func _ribbon_mesh() -> ArrayMesh:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var tri := PackedInt32Array()
	for i in 13:
		for e: float in [0.0, 1.0]:
			p.append(Vector3(0, (e - 0.5) * 0.13, i / 12.0))
			n.append(Vector3.RIGHT)
			uv.append(Vector2(i / 12.0 + 2.0, e))          # u from 2: a ribbon, not the sail
	for i in 12:
		var a := i * 2
		tri.append_array(PackedInt32Array([a, a + 2, a + 3, a, a + 3, a + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = tri
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## Marram grass: tufts along the crests and in the lee, where the sand comes to rest.
func _marram() -> void:
	var k := Kit.new()
	k.rng.seed = 77
	for i in 17:
		var a := i * 2.4
		var r: float = 0.05 + 0.11 * k.rng.randf()
		var tall: float = 0.55 + 0.5 * k.rng.randf()
		var lean := Vector3(sin(a), 0, cos(a)) * (0.22 + 0.3 * k.rng.randf()) + Vector3(0.12, 0, 0.07)
		var foot := Vector3(sin(a) * r, -0.05, cos(a) * r)
		k.limb(foot, foot + lean * 0.35 + U_ * tall * 0.62, foot + lean + U_ * tall * 0.94, 0.013, 0.003, 3, Color("a9b26a").lerp(Color("d8cf94"), k.rng.randf()))
	var tuft: ArrayMesh = k.build()
	var rows := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	var tries := 1500 if low else 3600
	for i in tries:
		var x := rng.randf_range(90.0, 1040.0)
		var z := rng.randf_range(650.0, 948.0)
		var y := ground(x, z)
		if y < 5.6:
			continue
		var bulge := y - 0.25 * (ground(x - 7, z) + ground(x + 7, z) + ground(x, z - 7) + ground(x, z + 7))
		var clump := sin(x * 0.043 + 1.7 * sin(z * 0.031)) * sin(z * 0.057 + 1.1 * sin(x * 0.023))
		if bulge < 0.45 and clump < 0.62 or clump < 0.12:
			continue
		var s := rng.randf_range(0.75, 1.45)
		rows.append_array(row_of(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.15), s)), Vector3(x, y, z))))
	sow("marram", tuft, rows, {"to": 150.0, "cell": 96.0, "shadow": false})


## Beach morning-glory: runners on the sand above the beach, leaves like little hooves, trumpets of pink.
func _mats() -> void:
	var k := Kit.new()
	k.rng.seed = 9
	for arm in 5:
		var a: float = arm * TAU / 5.0 + 0.5 * k.rng.randf()
		var path := PackedVector3Array()
		for i in 6:
			var r := 0.32 * i
			path.append(Vector3(sin(a + 0.13 * i) * r, 0.035, cos(a + 0.13 * i) * r))
		k.cord(path, 0.012, Color("7d5a58"), 0, 3)
		for i in range(1, 6):
			for s: float in [-1.0, 1.0]:
				var at := path[i] + Vector3(cos(a), 0.05, -sin(a)) * s * 0.11
				var col := Color("4f8f46").lerp(Color("7fb35a"), k.rng.randf())
				k.leaf(at, Vector3(cos(a) * s, 0.25, -sin(a) * s).normalized() * 0.17, 0.085, col, U_)
			if i % 2 == arm % 2 and i > 1:
				_trumpet(k, path[i] + U_ * 0.10, 0.075)
	var mat: ArrayMesh = k.build()
	var rows := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	for i in 420 if low else 900:
		var x := rng.randf_range(130.0, 1020.0)
		var shore := 992.0 + 18.0 * sin(x / 130.0) + 12.0 * sin(x / 47.0)
		var z := shore - rng.randf_range(44.0, 78.0)
		var y := ground(x, z)
		if y < 4.9 or y > 13.0 or sin(x * 0.05) + 0.6 * sin(x * 0.017 + 2.0) < 0.15:
			continue
		var b := lying(normal_at(x, z), rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3))
		rows.append_array(row_of(Transform3D(b, Vector3(x, y, z))))
	sow("morning glory", mat, rows, {"to": 95.0, "cell": 90.0, "shadow": false})


func _trumpet(k, at: Vector3, r: float) -> void:
	var rim := PackedVector3Array()
	var ring := PackedVector3Array()
	for i in 7:
		var a := TAU * i / 7.0
		rim.append(at + Vector3(sin(a) * r, 0.035, cos(a) * r))
		ring.append(at + Vector3(sin(a) * r * 0.42, 0.005, cos(a) * r * 0.42))
	for i in 7:
		var j := (i + 1) % 7
		k.face(ring[i], ring[j], rim[j], rim[i], Color("f08fb6"))
		k.face(at - U_ * 0.03, at - U_ * 0.03, ring[j], ring[i], Color("c94f8f"))


# ---- in the world ----------------------------------------------------------------------------------------------------
func wake() -> void:
	_rain_water()
	var P = G.sys("player")
	if sail == null and P:
		sail = Sail.new(G, P, W)
		sail.level = LEVEL
		sail.puff = _puff
	for c in COURSES.size():
		var from: Vector2 = COURSES[c].from
		var way: Vector2 = (COURSES[c].way[0] - from).normalized()
		var side := Vector2(-way.y, way.x)
		var at := from + side * -2.6 - way * 0.6
		hotspot(on_ground(at.x, at.y, 0.7), 2.6, "regions.white_combs.board", _board.bind(c), func() -> bool: return sail != null and not sail.riding)
		var post := from - way * 1.2 + side * 2.4
		hotspot(on_ground(post.x, post.y, 1.5), 1.9, "regions.white_combs.read", _read.bind(c))
	var beach := PackedVector2Array()
	for i in 12:
		var x := 190.0 + i * 68.0
		beach.append(Vector2(x, 978.0 + 18.0 * sin(x / 130.0) + 12.0 * sin(x / 47.0)))
	guests("gulls", beach, 5.0, 19.0)
	guests("crabs", beach, 6.0, 20.0)
	guests("cranes", PackedVector2Array([Vector2(700, 760), Vector2(330, 730), Vector2(560, 890), Vector2(960, 730)]), 5.0, 18.5)
	guests("butterflies", PackedVector2Array([Vector2(260, 930), Vector2(420, 926), Vector2(650, 925), Vector2(800, 928)]), 8.0, 17.5)
	guests("dragonflies", PackedVector2Array([Vector2(690, 790), Vector2(300, 730), Vector2(540, 690)]), 7.0, 18.0)


func sleep() -> void:
	if sail:
		sail.stop("ground")
		sail = null
	_on = -1
	var ws = G.sys("water")
	if ws and is_instance_valid(_sheet):
		ws.remove_body(_sheet)
	_sheet = null


## The rain water lies between the dunes at one height; what would run out into the sea has run out.
func _rain_water() -> void:
	var ws = G.sys("water")
	if ws == null or not ws.has_method("add_sheet"):
		return
	_sheet = ws.add_sheet(X0, Z0, LEVEL, CELL, NX, wet_cells())
	if _sheet:
		_sheet.visibility_range_end = 1500.0


## A byte a cell: is there rain water in it? A hollow that lies open to the sea holds none.
func wet_cells() -> PackedByteArray:
	var rows := PackedFloat32Array()                         # the corners' heights
	rows.resize((NX + 1) * (NZ + 1))
	for j in NZ + 1:
		for i in NX + 1:
			rows[j * (NX + 1) + i] = ground(X0 + i * CELL, Z0 + j * CELL)
	var wet := PackedByteArray()                             # 1 some of it under water, 2 all of it
	wet.resize(NX * NZ)
	for j in NZ:
		for i in NX:
			var o := j * (NX + 1) + i
			var a := minf(rows[o], rows[o + 1])
			var b := maxf(rows[o], rows[o + 1])
			a = minf(a, minf(rows[o + NX + 1], rows[o + NX + 2]))
			b = maxf(b, maxf(rows[o + NX + 1], rows[o + NX + 2]))
			wet[j * NX + i] = 2 if b < LEVEL else 1 if a < LEVEL else 0
	var open := PackedInt32Array()
	for q in wet.size():
		var i := q % NX
		var j := q / NX
		if wet[q] == 2 and (j == NZ - 1 or (i == 0 or i == NX - 1) and Z0 + j * CELL > 800.0):
			wet[q] = 3
			open.append(q)
	var at := 0
	while at < open.size():
		var q := open[at]
		at += 1
		for d: int in [-1, 1, -NX, NX]:
			var p := q + d
			if p >= 0 and p < wet.size() and absi(p % NX - q % NX) <= 1 and wet[p] == 2:
				wet[p] = 3
				open.append(p)
	# a cell on the edge belongs to the water beside it
	var out := PackedByteArray()
	out.resize(wet.size())
	for q in wet.size():
		if wet[q] == 2:
			out[q] = 1
		elif wet[q] == 1:
			var rain := false
			var sea := false
			for dz in [-NX, 0, NX]:
				for dx in [-1, 0, 1]:
					var p: int = q + dz + dx
					if p < 0 or p >= wet.size() or absi(p % NX - q % NX) > 1:
						continue
					rain = rain or wet[p] == 2
					sea = sea or wet[p] == 3
			out[q] = 1 if rain and not sea else 0
	return out


func begin() -> void:
	var st := state()
	_plait = 1.0 if _today() == int(st.get("plaited", -9)) else 0.0
	_woven = 6 if _plait > 0.5 else 0
	if _strands:
		_strands.set_shader_parameter("plait", _plait)


static func _today() -> int:
	var save = G.sys("save")
	return int(float(save.state.get("playTime", 0.0)) / 1440.0) if save else 0


# ---- the sledge ------------------------------------------------------------------------------------------------------
func _read(c: int) -> void:
	var id_: String = COURSES[c].id
	var best := float(state().get("best_" + id_, 0.0))
	var name_ := G.t("regions.white_combs.course_" + id_)
	if best > 0.0:
		say("post_best", {"name": name_, "best": "%.1f" % best}, 5.0)
	else:
		say("post", {"name": name_, "par": "%d" % int(COURSES[c].par)}, 5.0)


func _board(c: int) -> void:
	var from: Vector2 = COURSES[c].from
	var to: Vector2 = COURSES[c].way[0]
	var yaw := atan2(to.x - from.x, to.y - from.y)
	if not sail.board(on_ground(from.x, from.y), yaw, root, _wood, _canvas):
		return
	var cam = G.sys("camera")
	if cam:
		cam.set_behind(yaw)
	_on = c
	_next = 0
	_ran = 0.0
	sound("wings_open", on_ground(from.x, from.y, 1.5), 0.45, 0.8)
	if not bool(state().get("sailed", false)):
		state()["sailed"] = true
		say("sail_first", {}, 7.0)


func _puff(what: String, at: Vector3, k: float) -> void:
	var fx = G.sys("fx")
	match what:
		"land":
			sound("dodge" if G.sys("audio") and G.sys("audio").has("dodge") else "paper", at, 0.35 + 0.3 * k, 0.75)
			if fx:
				fx.burst("dust", at + U_ * 0.1, {"scale": 0.7 + 0.8 * k, "count": 10 + int(14 * k), "color": Color("f0dfc2")})
		"splash":
			sound("splash_big" if k > 0.55 else "splash", at, 0.4 + 0.3 * k)
			var ws = G.sys("water")
			if ws:
				ws.spray(at, 0.6 + k)
				ws.ripple(at.x, at.z, 0.8)
		"hop":
			sound("wing_flap", at, 0.3, 1.1)


func _sailing(dt: float, her: Vector3) -> void:
	if not sail.riding:
		if _on >= 0:
			_end_of_ride()
		return
	if not G.sys("player").on_broom:
		sail.stop("ground")
		return
	sail.place(dt)
	_ran += dt
	# sand and water thrown up behind
	_dust -= dt
	if _dust <= 0.0 and not sail.in_air and sail.speed > 5.0:
		_dust = 0.09 if sail.on_water else 0.13
		var f := Vector3(sin(sail.P.yaw), 0, cos(sail.P.yaw))
		var at: Vector3 = her - f * 1.3 - U_ * 0.3
		if sail.on_water:
			var ws = G.sys("water")
			if ws:
				ws.spray(at, 0.14 + 0.02 * sail.speed, f * sail.speed * 0.4 + U_ * 1.5)
				ws.ripple(at.x, at.z, 0.35)
		else:
			var fx = G.sys("fx")
			if fx:
				fx.burst("dust", at, {"scale": 0.32 + 0.03 * sail.speed + 0.5 * sail.slip, "count": 3 + int(6.0 * sail.slip), "color": Color("f0dfc2")})
	# the next pair of poles
	if _on < 0:
		return
	var way: Array = COURSES[_on].way
	var gate: Vector2 = way[_next]
	var from: Vector2 = COURSES[_on].from if _next == 0 else way[_next - 1]
	var along := (gate - from).normalized()
	var rel := Vector2(her.x, her.z) - gate
	var was := Vector2(_last.x, _last.z) - gate
	if was.dot(along) < 0.0 and rel.dot(along) >= 0.0 and absf(rel.dot(Vector2(-along.y, along.x))) < 26.0:
		if absf(rel.dot(Vector2(-along.y, along.x))) < HALF + 0.6:
			_gate(_next, on_ground(gate.x, gate.y, 3.0))
		_next += 1                                                    # gone by outside: no wind from it, the ride goes on
		if _next >= way.size():
			_arrive()


func _gate(i: int, at: Vector3) -> void:
	sail.push(2.0)
	sound("wind_chime", at, 0.5, pow(2.0, float([0, 2, 4, 7, 9, 12, 14, 16, 19][i % 9]) / 12.0) * 0.8)
	var fx = G.sys("fx")
	if fx:
		fx.ring(at, {"radius": HALF, "color": HUES[_on].to_rgba32() >> 8, "dur": 0.45, "intensity": 0.7})


func _arrive() -> void:
	var id_: String = COURSES[_on].id
	var st := state()
	var best := float(st.get("best_" + id_, 0.0))
	var what := {"time": "%.1f" % _ran, "best": "%.1f" % best, "leaps": sail.leaps}
	if best <= 0.0 or _ran < best:
		st["best_" + id_] = snappedf(_ran, 0.1)
		say("sail_par" if _ran < float(COURSES[_on].par) else "sail_done" if best <= 0.0 else "sail_best", what, 5.5)
	else:
		say("sail_again", what, 5.0)
	var yard = sys.place("salt_sledges")
	if yard and yard.awake:
		yard.ring()
	_on = -1


func _end_of_ride() -> void:
	if _next > 0 and sail.distance > 60.0:
		say("sail_stop", {"far": "%d" % int(sail.distance), "leaps": sail.leaps}, 4.0)
	_on = -1


# ---- the plait -------------------------------------------------------------------------------------------------------
func _weaving(dt: float, her: Vector3) -> void:
	_since += dt
	var P = G.sys("player")
	if P == null or not P.on_broom or sail and sail.riding or _last == Vector3.ZERO or her.distance_squared_to(_last) > 900.0:
		return
	if _woven >= 6:
		return
	for i in _gaps.size():
		var g: Dictionary = _gaps[i]
		var a: float = _last.z - g.p.z
		var b: float = her.z - g.p.z
		if a * b > 0.0 or a == b:
			continue
		var x := lerpf(_last.x, her.x, a / (a - b))
		if absf(x - _lean(i, her.y)) > 17.0 or her.y > g.up:
			continue
		_went_through(i, 1 if b > a else -1, Vector3(x, her.y, g.p.z))
		return
	if _woven > 0 and _since > PATIENCE:
		_woven = 0
		_gap = -1
		say("undone")


## The gap's middle at height y: the fins lean.
func _lean(i: int, y: float) -> float:
	return _gaps[i].p.x + y * 0.078


func _went_through(i: int, way: int, at: Vector3) -> void:
	var follows: bool = _woven > 0 and absi(i - _gap) == 1 and way == -_way
	if not follows:
		if not (i == 0 or i == _gaps.size() - 1):
			if _woven > 0:
				say("undone")
			_woven = 0
			_gap = -1
			return
		if _woven == 0 and not bool(state().get("tried", false)):
			state()["tried"] = true
			say("weave_first", {}, 6.0)
		_woven = 0
	# straight on: from one end to the other, never back
	elif _woven > 1 and (i - _gap) != _dir:
		_woven = 0
		_gap = -1
		say("undone")
		return
	if _woven == 1:
		_dir = i - _gap
	_woven += 1
	_gap = i
	_way = way
	_since = 0.0
	sound("crystal_chime", at, 0.5, pow(2.0, float([0, 2, 4, 7, 9, 12][_woven - 1]) / 12.0) * 0.8)
	var fx = G.sys("fx")
	if fx:
		fx.ring(at, {"radius": 7.0, "color": 0xf4f1ff, "dur": 0.7, "intensity": 0.6})
		fx.burst("sparkle_hang", at, {"scale": 1.6, "count": 14, "color": Color("fff2d6")})
	if _woven < 6:
		return
	var st := state()
	st["plaited"] = _today()
	st["plaits"] = int(st.get("plaits", 0)) + 1
	say("plaited" if int(st.plaits) == 1 else "plaited_again", {}, 7.0)
	sound("chime", at, 0.8, 0.75)
	sound("chime", at, 0.6, 1.125, 0.35)
	_shine = 0.0
	done()



func drift(dt: float) -> void:
	var want := _woven / 6.0
	if absf(want - _plait) > 0.0005 and _strands:
		_plait = move_toward(_plait, want, dt * (0.16 if want > _plait else 0.4))
		_strands.set_shader_parameter("plait", _plait)
	if _shine >= 0.0 and _strands:                            # a light runs down the finished plait
		_shine += dt * 0.22
		_strands.set_shader_parameter("glow", minf(_shine, 1.0))
		if _shine > 1.0:
			_shine = -1.0


func tick(dt: float, her: Vector3) -> void:
	if sail:
		_sailing(dt, her)
	_weaving(dt, her)
	_hum -= dt
	if _hum <= 0.0:
		_hum = 9.0
		var st := state()
		if int(st.get("plaited", -9)) != -9 and int(st.plaited) != _today() and _woven >= 6:
			_woven = 0                                                # a new day: the wind has shaken it loose
		if not _seen and not bool(st.get("told", false)) and her.z > 820.0 and Vector2(her.x - 571.0, her.z - 1010.0).length() < 260.0:
			_seen = true
			st["told"] = true
			say("comb", {}, 7.0)
	_last = her

