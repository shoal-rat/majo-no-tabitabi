extends RefCounted
## The finer cut of every tier but low, made once per model when it loads: her blouse gets a folded linen collar and a soft silk bow
## in place of the model's flat slabs, her travelling coat and its hood are woven finer, with a round cord down both fronts and the
## hood's rose collar turned out over the shoulders.
## Bind space, the outfits' own materials and swatches: no new draws.
const Grid := preload("res://actors/cloth_grid.gd")
const DONE := &"fine_cut"
## the plain swatches of the silk sheet (chart v): u runs from the fold's colour (0.006) to the crest's (0.080)
const LINEN := 0.406
const SILK := 0.531
const ROSE := 0.281
const OPEN := 0.012                      # m, how much lower the neck of her blouse is in front: a small notch at the throat
## the collar's leaf from the front edge round to the nape: degrees at the neck, degrees and height of its lower edge
const LEAF := [[6.0, 23.0, 1.2305], [11.0, 30.0, 1.2360], [18.0, 40.0, 1.2440], [29.0, 52.0, 1.2510], [43.0, 65.0, 1.2560], [60.0, 79.0, 1.2585],
	[79.0, 94.0, 1.2600], [99.0, 110.0, 1.2612], [119.0, 127.0, 1.2622], [139.0, 144.0, 1.2630], [160.0, 162.0, 1.2635], [180.0, 180.0, 1.2636]]
## the fall from the crease to the edge, with a line of stitching before it: share of the way, swatch u
const FALL := [[0.10, 0.070], [0.30, 0.070], [0.55, 0.070], [0.78, 0.070], [0.875, 0.076], [0.905, 0.030], [0.935, 0.076], [1.0, 0.074]]

## the coat's rose collar, from under the hood over the shoulder to a point above the bow: the row and column of the finer cloth where
## its inner edge lies, then its outer edge (columns count from the front edge)
const TURNED: Array[Vector4] = [Vector4(0.0, 32.0, 1.5, 32.0), Vector4(0.0, 26.0, 1.5, 26.0), Vector4(0.0, 20.0, 1.45, 20.0),
	Vector4(0.0, 14.0, 1.5, 14.5), Vector4(0.0, 8.0, 1.75, 10.0), Vector4(0.0, 3.5, 2.3, 7.0), Vector4(0.5, 0.0, 3.1, 4.7),
	Vector4(1.8, 0.0, 3.85, 2.6), Vector4(3.2, 0.0, 4.45, 1.1), Vector4(4.6, 0.0, 4.85, 0.2)]
## across it: share of the way out, height over the coat, how far it rolls over the coat's edge (m), swatch u
const ROLL := [[0.0, -0.0015, 0.0046, 0.030], [0.0, 0.0044, 0.0034, 0.058], [0.10, 0.0070, 0.0, 0.078], [0.30, 0.0066, 0.0, 0.072],
	[0.55, 0.0060, 0.0, 0.066], [0.80, 0.0054, 0.0, 0.062], [0.90, 0.0052, 0.0, 0.070], [0.93, 0.0047, 0.0, 0.034],
	[0.96, 0.0052, 0.0, 0.076], [1.0, 0.0042, 0.0, 0.074], [1.0, 0.0006, -0.0010, 0.030]]


static func apply(root: Node, id: String) -> void:
	if id in ["char_elaina", "char_elaina_apprentice"]:
		_once(root, "traveller_blouse", _blouse)
		_once(root, "traveller_skirt", _skirt)
	if id == "char_elaina":
		_once(root, "traveller_coat", _coat)
		_small(root, "elaina_ankle", ["elaina_outsole", "elaina_roseToe", "elaina_book", "elaina_paper", "elaina_stitch", "elaina_rose"])
		_small(root, "elaina_metal", ["elaina_gem"])
	elif id == "char_elaina_apprentice":
		_small(root, "elaina_ankle", ["elaina_outsole", "elaina_roseToe"])


## Her skirt as it is, the shorts under it and the waistband in one draw; pleats and lace are read by number, 1 and 2.
static func _skirt(src: ArrayMesh, _skin: Skin) -> ArrayMesh:
	return Grid.few(src, [[0, 3], [1], [2]])


## Low keeps the model's own slabs. Only the neck of her blouse lies as close to her throat as on the other tiers: past its edge
## one looked into the body, where the back of the ink hull is a black stain.
static func plain(root: Node, id: String) -> void:
	if id in ["char_elaina", "char_elaina_apprentice"]:
		_once(root, "traveller_blouse", _close_neck, &"plain_cut")


static func _once(root: Node, part: String, cut: Callable, done := DONE) -> void:
	var mi := root.find_child(part, true, false) as MeshInstance3D
	if not mi or not mi.mesh is ArrayMesh or not mi.skin:
		return
	if not mi.mesh.has_meta(done):
		mi.mesh.set_meta(done, cut.call(mi.mesh, mi.skin))
	mi.mesh = mi.mesh.get_meta(done)


## Small parts of one plain colour each go into one draw with the part they lie on, their colours into its points: the boots with
## their rose soles and cuffs, the book and its stitches; and what is gold. The stones on her boots become gold buttons, as painted.
const Look := preload("res://systems/look/look.gd")
const BUTTON := Color("f3b95f")
static func _small(root: Node, host: String, parts: Array) -> void:
	var on := root.find_child(host, true, false) as MeshInstance3D
	var others: Array[MeshInstance3D] = []
	for name: String in parts:
		var mi := root.find_child(name, true, false) as MeshInstance3D
		if mi and mi.mesh and mi.mesh.get_surface_count() == 1:
			others.append(mi)
	if not on or not on.mesh or not on.mesh.surface_get_material(0) is BaseMaterial3D or others.size() != parts.size():
		return
	if not on.mesh.has_meta(DONE):
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		var p := PackedVector3Array()
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		var c := PackedColorArray()
		var b := PackedInt32Array()
		var w := PackedFloat32Array()
		var index := PackedInt32Array()
		for mi: MeshInstance3D in [on] + others:
			var a := mi.mesh.surface_get_arrays(0)
			var from := mi.mesh.surface_get_material(0) as BaseMaterial3D
			var dye: Color = Look.DYES.get(from.resource_name, from.albedo_color)
			for i: int in a[Mesh.ARRAY_INDEX]:
				index.append(p.size() + i)
			for q: Vector3 in a[Mesh.ARRAY_VERTEX]:
				c.append((BUTTON if mi.name == &"elaina_gem" and q.y < 0.3 else dye).srgb_to_linear())
			for q: Vector2 in a[Mesh.ARRAY_TEX_UV]:
				uv.append(q if mi == on else q + Vector2(0.0, 4.0))      # off the rows by which needlework.gd finds the boot's edge
			p.append_array(a[Mesh.ARRAY_VERTEX])
			n.append_array(a[Mesh.ARRAY_NORMAL])
			b.append_array(a[Mesh.ARRAY_BONES])
			w.append_array(a[Mesh.ARRAY_WEIGHTS])
		out[Mesh.ARRAY_VERTEX] = p
		out[Mesh.ARRAY_NORMAL] = n
		out[Mesh.ARRAY_TEX_UV] = uv
		out[Mesh.ARRAY_COLOR] = c
		out[Mesh.ARRAY_BONES] = b
		out[Mesh.ARRAY_WEIGHTS] = w
		out[Mesh.ARRAY_INDEX] = index
		var plain := on.mesh.surface_get_material(0).duplicate() as BaseMaterial3D
		plain.set_meta("extras", on.mesh.surface_get_material(0).get_meta("extras", {}))
		plain.set_meta(&"outline", {"albedo": Look.DYES.get(plain.resource_name, plain.albedo_color)})      # white by itself
		plain.resource_name += "_all"
		plain.albedo_color = Color.WHITE
		plain.vertex_color_use_as_albedo = true
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		mesh.surface_set_name(0, (on.mesh as ArrayMesh).surface_get_name(0))
		mesh.surface_set_material(0, plain)
		on.mesh.set_meta(DONE, mesh)
	on.mesh = on.mesh.get_meta(DONE)
	for mi in others:
		mi.get_parent().remove_child(mi)
		mi.queue_free()


static func _bind(skin: Skin, bone: String) -> int:
	for i in skin.get_bind_count():
		if skin.get_bind_name(i) == bone:
			return i
	return -1


static func _add(out: ArrayMesh, arrays: Array, src: Mesh, s: int) -> void:
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_name(out.get_surface_count() - 1, src.surface_get_name(s))
	out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(s))


# ---- blouse -------------------------------------------------------------------------------------------------------

static func _blouse(src: ArrayMesh, skin: Skin) -> ArrayMesh:
	var chest := _bind(skin, "J_Bip_C_UpperChest")
	var ribs := _bind(skin, "J_Bip_C_Chest")
	var a := src.surface_get_arrays(0)
	var rows := Grid.read(a[Mesh.ARRAY_TEX_UV], range(a[Mesh.ARRAY_VERTEX].size()))
	if src.get_surface_count() != 8 or chest < 0 or ribs < 0 or rows.size() != 12:
		return src
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for r in 2:                          # her throat is free where the collar opens
		for i: int in rows[r]:
			p[i].y -= _open(atan2(p[i].x, p[i].z)) * (1.0 if r == 0 else 0.45)
	var around := _around(p, rows)
	_to_throat(p, rows[0])               # inside the collar its edge lies closer to her throat
	for r in range(8, 12):               # tucked in: its foot keeps clear of the waistband at both sides
		for i: int in rows[r]:
			p[i].x *= 0.985 if r == 8 else 0.955
	a[Mesh.ARRAY_VERTEX] = p
	var out := ArrayMesh.new()
	_add(out, Grid.surface([_collar(around, chest, 1.0), _collar(around, chest, -1.0)], a, PackedInt32Array(range(p.size()))), src, 0)
	_add(out, Grid.surface([_loop(chest, 1.0), _loop(chest, -1.0), _knot(chest), _tail(chest, ribs, 1.0), _tail(chest, ribs, -1.0)]), src, 3)
	return out


static func _to_throat(p: PackedVector3Array, edge: PackedInt32Array) -> void:
	for i: int in edge:
		var near := smoothstep(1.6, 0.9, absf(atan2(p[i].x, p[i].z)))
		p[i] = Vector3(p[i].x * (1.0 - 0.22 * near), p[i].y + 0.003 * near, p[i].z * (1.0 - 0.22 * near))


## The model's own blouse with its neck closed; its coarser levels stay.
static func _close_neck(src: ArrayMesh, _skin: Skin) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		if s == 0:
			var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var rows := Grid.read(a[Mesh.ARRAY_TEX_UV], range(p.size()))
			if rows.size() != 12:
				return src
			_to_throat(p, rows[0])
			a[Mesh.ARRAY_VERTEX] = p
		var coarse := {}
		for level: Dictionary in RenderingServer.mesh_get_surface(src.get_rid(), s).get("lods", []):
			var raw: PackedByteArray = level.index_data
			var index := PackedInt32Array()
			for k in raw.size() / 2:         # fewer than 65536 points: two bytes each
				index.append(raw.decode_u16(k * 2))
			coarse[float(level.edge_length)] = index
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], coarse)
		out.surface_set_name(s, src.surface_get_name(s))
		out.surface_set_material(s, src.surface_get_material(s))
	return out


## The blouse round her neck: how far its first rows stand out from her middle, and how high, for every degree (0 in front).
static func _around(p: PackedVector3Array, rows: Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for r in 5:
		var ring: PackedInt32Array = rows[r]
		var at := PackedVector2Array()
		at.resize(361)
		for j in ring.size() - 1:
			var a := p[ring[j]]
			var b := p[ring[j + 1]]
			var u := rad_to_deg(atan2(a.x, a.z))
			var span := rad_to_deg(angle_difference(deg_to_rad(u), atan2(b.x, b.z)))
			for d in range(ceili(minf(u, u + span)), floori(maxf(u, u + span)) + 1):
				var q := a.lerp(b, (d - u) / span) if span != 0.0 else a
				at[posmod(d, 360)] = Vector2(Vector2(q.x, q.z).length(), q.y)
		at[360] = at[0]
		out.append(at)
	return out


static func _reach(around: Array[PackedVector2Array], angle: float, y: float) -> float:
	var deg := fposmod(rad_to_deg(angle), 360.0)
	var d := mini(int(deg), 359)
	var over := around[0][d].lerp(around[0][d + 1], deg - d)
	for r in range(1, around.size()):
		var low := around[r][d].lerp(around[r][d + 1], deg - d)
		if y >= low.y or r == around.size() - 1:
			return lerpf(low.x, over.x, clampf((y - low.y) / maxf(over.y - low.y, 0.0001), 0.0, 1.0))
		over = low
	return over.x


## How far the neck of her blouse is lower than at the nape, at an angle (0 in front).
static func _open(angle: float) -> float:
	return OPEN * exp(-pow(angle / 0.28, 2.0))


## One half of a shirt collar: a stand round the neck, folded over at the top, falling to a point in front.
static func _collar(around: Array[PackedVector2Array], bind: int, side: float) -> Grid.Sheet:
	var stand := [[1.2770, 1.05, 0.020], [1.3035, 0.955, 0.035], [1.3070, 0.99, 0.070], [1.3060, 1.05, 0.078]]
	var s := Grid.Sheet.plain(stand.size() + FALL.size() + 3, LEAF.size(), bind, side < 0.0)
	for j in LEAF.size():
		var top := deg_to_rad(LEAF[j][0])
		var end := deg_to_rad(LEAF[j][1])
		var drop := _open(top)
		for r in stand.size():
			var z := cos(top)
			s.p[r * s.cols + j] = Vector3(sin(top) * 0.049 * stand[r][1] * side, stand[r][0] - drop * (0.6 if r == 0 else 1.0), z * (0.047 if z > 0.0 else 0.060) * stand[r][1])
			s.uv[r * s.cols + j] = Vector2(stand[r][2], LINEN)
		for r in FALL.size() + 3:         # the leaf, its edge, and its shade on the blouse
			var under := r >= FALL.size()
			var t: float = [1.0, 1.06, 1.11][r - FALL.size()] if under else FALL[r][0]
			var angle := lerpf(top, end, t)
			var y: float = 1.3045 - drop + (LEAF[j][2] - 1.3045 + drop) * pow(t, 1.1)
			var reach := _reach(around, angle * side, y)
			reach += [0.0014, 0.0010, 0.0002][r - FALL.size()] if under else 0.0040 + 0.0050 * sin(PI * pow(minf(t, 0.97), 0.8)) - 0.0012 * t
			var at := (stand.size() + r) * s.cols + j
			s.p[at] = Vector3(sin(angle) * reach * side, y, cos(angle) * reach)
			s.uv[at] = Vector2([0.022, 0.030, 0.050][r - FALL.size()] if under else FALL[r][1], LINEN)
	s.dress()
	return s


## A full loop of the bow: the ribbon runs out in front, turns, and comes back behind, gathered small at the knot.
static func _loop(bind: int, side: float) -> Grid.Sheet:
	var s := Grid.Sheet.plain(19, 9, bind, side < 0.0)
	for r in s.rows:
		var way := float(r) / (s.rows - 1)
		var front := way <= 0.5
		var u := pow(maxf(sin(PI * way), 0.0), 0.85)
		var half := 0.0070 + 0.0205 * smoothstep(0.0, 0.70, u) - 0.0050 * smoothstep(0.72, 1.0, u)
		var bulge := (0.0155 if front else 0.0055) * sin(TAU * way)
		for j in s.cols:
			var t := 2.0 * j / (s.cols - 1) - 1.0
			var pleat := cos(PI * 2.6 * t + 0.5 * side) * exp(-pow((u - 0.28) / 0.26, 2.0))
			var deep := bulge + (0.0030 if front else 0.0015) * pleat - 0.0030 * t * t * u
			var y := t * half + 0.0045 * sin(PI * u) - 0.0110 * u * u - 0.0015 * u * (1.0 - t)
			if not front:
				y -= 0.0045 * sin(PI * u)
			var x := 0.068 * u - 0.0125 * t * t * smoothstep(0.55, 1.0, u)
			var light := 0.066 - 0.040 * exp(-u / 0.13) - 0.016 * maxf(-pleat, 0.0) + 0.010 * maxf(pleat, 0.0) - (0.0 if front else 0.030)
			s.p[r * s.cols + j] = Vector3(side * x, 1.2255 + y, 0.1265 - 1.9 * x * x + deep)
			s.uv[r * s.cols + j] = Vector2(clampf(light, 0.006, 0.080), SILK)
	s.dress()
	return s


static func _knot(bind: int) -> Grid.Sheet:
	var s := Grid.Sheet.plain(9, 9, bind)
	for r in s.rows:
		var up := 2.0 * r / (s.rows - 1) - 1.0
		for j in s.cols:
			var t := 2.0 * j / (s.cols - 1) - 1.0
			s.p[r * s.cols + j] = Vector3(sin(t * 1.35) * 0.0128 * (1.0 - 0.10 * up * up), 1.2245 + up * (0.0150 - 0.0016 * (1.0 - t * t)),
				0.1320 + cos(up * PI * 0.62) * 0.0085 * cos(t * 1.25))
			var light := 0.066 - 0.028 * pow(absf(t), 3.0) - 0.024 * pow(absf(up), 3.0) - 0.018 * exp(-pow((t - 0.25) / 0.10, 2.0))
			s.uv[r * s.cols + j] = Vector2(clampf(light, 0.006, 0.080), SILK)
	s.dress()
	return s


## A tail of the bow: hangs free of the blouse, widens, sways a little to the side, cut aslant.
static func _tail(chest: int, ribs: int, side: float) -> Grid.Sheet:
	var s := Grid.Sheet.plain(13, 6, chest)
	for r in s.rows:
		var t := float(r) / (s.rows - 1)
		var half := 0.0052 + 0.0085 * smoothstep(0.0, 0.35, t) + 0.0016 * t
		var lean := side * (0.004 + 0.034 * pow(t, 1.2) + 0.0045 * sin(PI * 1.5 * t))
		for j in s.cols:
			var across := 2.0 * j / (s.cols - 1) - 1.0
			var fold := cos(PI * 1.15 * across + 0.7 * side)
			var y := 1.2170 - (0.148 if side > 0.0 else 0.128) * t - across * side * 0.0072 * smoothstep(0.8, 1.0, t)
			var z := 0.1262 + 0.0060 * sin(PI * 1.25 * t + 0.4) - 0.006 * t + 0.0030 * fold * (1.0 - 0.35 * t) + 0.0014 * sin(5.0 * t) * across
			var at := r * s.cols + j
			s.p[at] = Vector3(lean + across * half, y, z)
			s.uv[at] = Vector2(clampf(0.060 - 0.034 * exp(-t / 0.06) + 0.014 * fold, 0.006, 0.080), SILK)
			s.b[4 * at + 1] = ribs
			s.w[4 * at + 1] = 0.75 * smoothstep(1.20, 1.10, y)
			s.w[4 * at] = 1.0 - s.w[4 * at + 1]
	s.dress()
	return s


# ---- the travelling coat ------------------------------------------------------------------------------------------

static func _coat(src: ArrayMesh, _skin: Skin) -> ArrayMesh:
	var cloth: Grid.Sheet
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var finer: int = {0: 2, 1: 2, 5: 3}.get(s, 0)
		if finer:
			var rows := Grid.read(a[Mesh.ARRAY_TEX_UV], range(a[Mesh.ARRAY_VERTEX].size()))
			if rows.is_empty():
				return src
			var sheet := Grid.weave(a, rows, finer)
			if s == 0:
				cloth = sheet
			a = Grid.surface([sheet])
		elif s in [2, 3]:
			var mean := 0.0
			for q: Vector3 in a[Mesh.ARRAY_VERTEX]:
				mean += q.x
			var edge := 0 if (cloth.p[(cloth.rows - 1) * cloth.cols].x > 0.0) == (mean > 0.0) else cloth.cols - 1
			a = Grid.surface([Grid.cord(cloth, edge, 0.0042, Vector2(0.061, ROSE)), _turned(cloth, edge)])
		_add(out, a, src, s)
	return Grid.few(out, [[0, 1, 2, 3, 4, 5, 7, 8], [6, 9, 10, 11, 12, 13, 14, 15]])      # the last ten are the brooch


## One side of the turned collar: it lies on the coat, over the cap of the sleeve and round the front edge.
static func _turned(cloth: Grid.Sheet, edge: int) -> Grid.Sheet:
	var s := Grid.Sheet.plain(ROLL.size(), 25, 0)
	var threads := []
	threads.resize(Mesh.ARRAY_MAX)
	threads[Mesh.ARRAY_BONES] = cloth.b
	threads[Mesh.ARRAY_WEIGHTS] = cloth.w
	var last := TURNED.size() - 1
	for j in s.cols:
		var way := float(j) / (s.cols - 1) * last
		var i := mini(int(way), last - 1)
		var cut := TURNED[i].cubic_interpolate(TURNED[i + 1], TURNED[i - 1] if i else 2.0 * TURNED[0] - TURNED[1],
			TURNED[i + 2] if i < last - 1 else 2.0 * TURNED[last] - TURNED[last - 1], way - i).max(Vector4.ZERO)
		var rim := _at(cloth, cloth.p, edge, cut.x, cut.y)
		var over := (rim - _at(cloth, cloth.p, edge, lerpf(cut.x, cut.z, 0.15), lerpf(cut.y, cut.w, 0.15))).normalized()
		for r in s.rows:
			var roll: Array = ROLL[r]
			var row := lerpf(cut.x, cut.z, roll[0])
			var col := lerpf(cut.y, cut.w, roll[0])
			var p := _at(cloth, cloth.p, edge, row, col) + _at(cloth, cloth.n, edge, row, col).normalized() * float(roll[1]) + over * float(roll[2])
			var lift: float = 1.3035 + 0.75 * roll[1] - 11.8 * p.z * p.z - p.y
			p.y += 0.5 * (lift + sqrt(lift * lift + 9e-6)) * smoothstep(0.060, 0.084, absf(p.x))
			var at := r * s.cols + j
			s.p[at] = p
			s.uv[at] = Vector2(roll[3], ROSE)
			var r0 := mini(int(row), cloth.rows - 2)
			var c0 := mini(int(col), cloth.cols - 2)
			var from := r0 * cloth.cols + absi(edge - c0)
			var on := -1 if edge else 1
			var f := row - r0
			var g := col - c0
			Grid._blend(threads, s, at, [from, from + on, from + cloth.cols, from + cloth.cols + on], [(1.0 - f) * (1.0 - g), (1.0 - f) * g, f * (1.0 - g), f * g])
	s.dress()
	if s.n[5 * s.cols + 6].y < 0.0:
		s.turn = true
		s.dress()
	return s


## A place between the threads of a sheet, its columns counted from one edge.
static func _at(cloth: Grid.Sheet, what: PackedVector3Array, edge: int, row: float, col: float) -> Vector3:
	var r := mini(int(row), cloth.rows - 2)
	var c := mini(int(col), cloth.cols - 2)
	var i := r * cloth.cols + absi(edge - c)
	var side := -1 if edge else 1
	return what[i].lerp(what[i + side], col - c).lerp(what[i + cloth.cols].lerp(what[i + cloth.cols + side], col - c), row - r)
