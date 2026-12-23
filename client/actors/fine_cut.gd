extends RefCounted
## The finer cut of every tier but low, made once per model when it loads: her blouse gets a folded linen collar and a soft silk bow
## in place of the model's flat slabs, her travelling coat and its hood collar are woven finer, with a round cord down both fronts.
## Bind space, the outfits' own materials and swatches: no new draws.
const Grid := preload("res://actors/cloth_grid.gd")
const DONE := &"fine_cut"
## the plain swatches of the silk sheet (chart v): u runs from the fold's colour (0.006) to the crest's (0.080)
const LINEN := 0.406
const SILK := 0.531
const ROSE := 0.281
## the collar's leaf from the front edge round to the nape: degrees at the neck, degrees and height of its lower edge
const LEAF := [[6.0, 23.0, 1.2305], [11.0, 30.0, 1.2360], [18.0, 40.0, 1.2440], [29.0, 52.0, 1.2510], [43.0, 65.0, 1.2560], [60.0, 79.0, 1.2585],
	[79.0, 94.0, 1.2600], [99.0, 110.0, 1.2612], [119.0, 127.0, 1.2622], [139.0, 144.0, 1.2630], [160.0, 162.0, 1.2635], [180.0, 180.0, 1.2636]]
## the fall from the crease to the edge, with a line of stitching before it: share of the way, swatch u
const FALL := [[0.10, 0.070], [0.30, 0.070], [0.55, 0.070], [0.78, 0.070], [0.875, 0.076], [0.905, 0.030], [0.935, 0.076], [1.0, 0.074]]


static func apply(root: Node, id: String) -> void:
	if id in ["char_elaina", "char_elaina_apprentice"]:
		_once(root, "traveller_blouse", _blouse)
	if id == "char_elaina":
		_once(root, "traveller_coat", _coat)


static func _once(root: Node, part: String, cut: Callable) -> void:
	var mi := root.find_child(part, true, false) as MeshInstance3D
	if not mi or not mi.mesh is ArrayMesh or not mi.skin:
		return
	if not mi.mesh.has_meta(DONE):
		mi.mesh.set_meta(DONE, cut.call(mi.mesh, mi.skin))
	mi.mesh = mi.mesh.get_meta(DONE)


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
	var out := ArrayMesh.new()
	_add(out, a, src, 0)
	_add(out, Grid.surface([_collar(a, rows, chest, 1.0), _collar(a, rows, chest, -1.0)]), src, 1)
	_add(out, Grid.surface([_loop(chest, 1.0), _loop(chest, -1.0), _knot(chest), _tail(chest, ribs, 1.0), _tail(chest, ribs, -1.0)]), src, 3)
	return out


## How far the blouse stands out from her middle at an angle (0 in front) and height.
static func _reach(p: PackedVector3Array, rows: Array, angle: float, y: float) -> float:
	var k := 0
	while k < 3 and y < p[rows[k + 1][0]].y:
		k += 1
	var row := rows[k] as PackedInt32Array
	var low := rows[k + 1] as PackedInt32Array
	var f := clampf((p[row[0]].y - y) / (p[row[0]].y - p[low[0]].y), 0.0, 1.0)
	var hit := PackedFloat32Array([0.0, 0.0])
	for side in 2:
		var ring: PackedInt32Array = low if side else row
		for j in ring.size() - 1:
			var u := atan2(p[ring[j]].x, p[ring[j]].z)
			var span := angle_difference(u, atan2(p[ring[j + 1]].x, p[ring[j + 1]].z))
			var d := angle_difference(u, angle)
			if span != 0.0 and d / span >= -0.001 and d / span <= 1.001:
				var q := p[ring[j]].lerp(p[ring[j + 1]], clampf(d / span, 0.0, 1.0))
				hit[side] = Vector2(q.x, q.z).length()
				break
	return lerpf(hit[0], hit[1], f)


## One half of a shirt collar: a stand round the neck, folded over at the top, falling to a point in front.
static func _collar(a: Array, rows: Array, bind: int, side: float) -> Grid.Sheet:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var stand := [[1.2770, 1.05, 0.020], [1.3035, 0.955, 0.035], [1.3070, 0.99, 0.070], [1.3060, 1.05, 0.078]]
	var s := Grid.Sheet.plain(stand.size() + FALL.size() + 1, LEAF.size(), bind, side < 0.0)
	for j in LEAF.size():
		var top := deg_to_rad(LEAF[j][0])
		var end := deg_to_rad(LEAF[j][1])
		for r in stand.size():
			var z := cos(top)
			s.p[r * s.cols + j] = Vector3(sin(top) * 0.049 * stand[r][1] * side, stand[r][0], z * (0.047 if z > 0.0 else 0.060) * stand[r][1])
			s.uv[r * s.cols + j] = Vector2(stand[r][2], LINEN)
		for r in FALL.size() + 1:
			var under := r == FALL.size()
			var t: float = 1.0 if under else FALL[r][0]
			var angle := lerpf(top, end, t)
			var y: float = 1.3045 + (LEAF[j][2] - 1.3045) * pow(t, 1.1)
			var reach := _reach(p, rows, angle, y)
			reach += 0.0014 if under else 0.0040 + 0.0050 * sin(PI * pow(minf(t, 0.97), 0.8)) - 0.0012 * t
			var at := (stand.size() + r) * s.cols + j
			s.p[at] = Vector3(sin(angle) * reach * side, y, cos(angle) * reach)
			s.uv[at] = Vector2(0.030 if under else FALL[r][1], LINEN)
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
			a = Grid.surface([_cord(cloth, mean > 0.0)])
		_add(out, a, src, s)
	return out


## A round cord sewn down the coat's front edge.
static func _cord(cloth: Grid.Sheet, left: bool) -> Grid.Sheet:
	const SIDES := 6
	const R := 0.0036
	var edge := 0 if (cloth.p[(cloth.rows - 1) * cloth.cols].x > 0.0) == left else cloth.cols - 1
	var s := Grid.Sheet.plain(cloth.rows, SIDES + 1, 0)
	for r in s.rows:
		var i := r * cloth.cols + edge
		var along := (cloth.p[mini(r + 1, s.rows - 1) * cloth.cols + edge] - cloth.p[maxi(r - 1, 0) * cloth.cols + edge]).normalized()
		var up := cloth.n[i]
		var side := along.cross(up).normalized()
		for j in SIDES + 1:
			var angle := TAU * j / SIDES
			var at := r * s.cols + j
			s.p[at] = cloth.p[i] + up * (cos(angle) * R - 0.0005) + side * (sin(angle) * R)
			s.uv[at] = Vector2(0.061, ROSE)
			for k in 4:
				s.b[4 * at + k] = cloth.b[4 * i + k]
				s.w[4 * at + k] = cloth.w[4 * i + k]
	s.dress()
	# the cord's skin faces out
	if s.n[0].dot(s.p[0] - cloth.p[edge]) < 0.0:
		s.turn = true
		s.dress()
	return s
