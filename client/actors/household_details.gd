extends "res://actors/needlework.gd"
## The household's near details, in the same batch and distance limit as the traveller's stitching: the vest's edges and a
## linen ascot for the father, rolled hems on the women's shawls, the innkeeper's key. Nothing spans a seated lap or a sleeve.
const BARK := Color("4f3230")
const RUSSET := Color("854453")
const Grid := preload("res://actors/cloth_grid.gd")
## the father's scarf from inside his collar down into the vest: height, half width, how far forward, how deep its folds are
const SCARF := [[1.2790, 0.0120, 0.0265, 0.0], [1.2850, 0.0165, 0.0500, 0.0002], [1.2815, 0.0195, 0.0640, 0.0010], [1.2740, 0.0220, 0.0790, 0.0020],
	[1.2650, 0.0255, 0.0905, 0.0028], [1.2540, 0.0320, 0.0980, 0.0036], [1.2400, 0.0410, 0.1055, 0.0046], [1.2200, 0.0495, 0.1130, 0.0054],
	[1.1950, 0.0525, 0.1165, 0.0056], [1.1680, 0.0480, 0.1165, 0.0050], [1.1420, 0.0400, 0.1120, 0.0040], [1.1180, 0.0320, 0.1040, 0.0030],
	[1.0980, 0.0250, 0.0960, 0.0018], [1.0820, 0.0200, 0.0890, 0.0008]]
const F := Vector3.BACK
const U := Vector3.UP
const R := Vector3.RIGHT


static func family(sk: Skeleton3D, id: String) -> MeshInstance3D:
	if not sk or G.quality.get("name") == "low":
		return null
	var man := id == "char_elaina_father"
	var inn := id == "char_innkeeper"
	var label := "father_hair" if man else ("innkeeper_hair" if inn else "mother_hair")
	var source := sk.get_node_or_null(label) as MeshInstance3D
	if not source or not source.skin:
		return null
	if not _patterns.has(id):
		var work = new()
		work._sk = sk
		work._skin = source.skin
		_patterns[id] = work._family(man, inn)
	return _attach(sk, source, _patterns[id]) if _patterns[id] else null


func _family(man: bool, inn: bool) -> ArrayMesh:
	if _use(_sk, "J_Bip_C_UpperChest"):
		if man:
			_waistcoat()
		else:
			_linen(inn)
	if _tri.is_empty():
		return null
	var mesh := ArrayMesh.new()
	_flush(mesh, "cloth_detail_silk", false)
	mesh.set_meta("seams", _seams)
	return mesh


func _waistcoat() -> void:
	if _fabric("father_coat", 0):
		var uv: PackedVector2Array = _hair[Mesh.ARRAY_TEX_UV]
		for side in [0.0, 1.0]:
			var seam := []
			for i in uv.size():
				if absf(uv[i].x - side) < 0.002:
					seam.append(i)
			seam.sort_custom(func(i, j): return uv[i].y < uv[j].y)
			_sew(seam, 0.0022, GOLD, BARK, 0)
		_sew(_row(0.0), 0.004, RUSSET, LIGHT, 0)
	_ascot()


## The linen square tied round his neck: it comes out of the split of the collar, one side laid over the other, and spreads in soft
## folds that go into the vest.
func _ascot() -> void:
	if not _fabric("father_blouse", 0):
		return
	var s := Grid.Sheet.plain(21, 25, 0)
	var tone := PackedColorArray()
	for r in s.rows:
		var v := float(r) / (s.rows - 1)
		var k := mini(int(v * (SCARF.size() - 1)), SCARF.size() - 2)
		var cut := []
		for d in 4:
			cut.append(cubic_interpolate(SCARF[k][d], SCARF[k + 1][d], SCARF[maxi(k - 1, 0)][d], SCARF[mini(k + 2, SCARF.size() - 1)][d], v * (SCARF.size() - 1) - k))
		var loose := smoothstep(0.25, 0.60, v)
		var edge := 0.62 - 1.25 * smoothstep(0.12, 1.0, v)          # of the upper side, aslant
		for j in s.cols:
			var u := 2.0 * j / (s.cols - 1) - 1.0
			var fold := cos(PI * (2.5 * u + 0.55 * sin(2.2 * u + 1.2 * v) - 1.5 * v + 0.3))
			var line := exp(-pow((u - edge + 0.09) / 0.07, 2.0)) * smoothstep(0.10, 0.22, v)
			s.p[r * s.cols + j] = Vector3(cut[1] * u * (1.0 + 0.03 * fold * loose), cut[0] - 0.005 * u * u * smoothstep(0.1, 0.3, v),
				cut[2] - 0.40 * cut[1] * u * u + cut[3] * fold + 0.0018 * smoothstep(edge - 0.05, edge + 0.05, u) * smoothstep(0.1, 0.25, v))
			tone.append(LINEN[0].lerp(LINEN[1], clampf(0.85 * maxf(-fold, 0.0) * (0.35 + 0.65 * loose) + 0.55 * line + smoothstep(0.75, 1.0, absf(u)) * 0.25
				+ 0.6 * smoothstep(0.16, 0.0, v), 0.0, 1.0)))
	s.dress()
	var out := signf(s.n[s.cols * 9 + s.cols / 2].z)
	var start := _pos.size()
	var ends := [_anchor(Vector3(0.0, 1.262, 0.090)), _anchor(Vector3(0.0, 1.105, 0.100))]      # hung on the nearest threads it broke into steps
	for i in s.p.size():
		_stitch(ends[0], s.p[i], s.n[i] * out, tone[i])
		var low := smoothstep(1.235, 1.120, s.p[i].y)
		var mix := {}
		for k in 8:
			var j: int = 4 * ends[k / 4] + k % 4
			var share: float = _hair[Mesh.ARRAY_WEIGHTS][j] * (low if k > 3 else 1.0 - low)
			if share > 0.0:
				mix[_hair[Mesh.ARRAY_BONES][j]] = mix.get(_hair[Mesh.ARRAY_BONES][j], 0.0) + share
		var bones := mix.keys()
		for k in 4:
			_joints[_joints.size() - 4 + k] = bones[k] if k < bones.size() else 0
			_weights[_weights.size() - 4 + k] = mix[bones[k]] if k < bones.size() else 0.0
	for r in s.rows - 1:
		_zip(start + r * s.cols, s.cols)


func _anchor(p: Vector3) -> int:
	var verts: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
	var at := 0
	var best := INF
	for i in verts.size():
		var d := p.distance_squared_to(verts[i])
		if d < best:
			best = d
			at = i
	return at


## A rolled hem along both edges of the shawl.
func _linen(inn: bool) -> void:
	const WOOL := [Color("fdf0d8"), Color("b99c86")]
	var shawl := "innkeeper_metal" if inn else "mother_metal"
	_piping(shawl, 0, 0.0, 0.0021, WOOL)
	_piping(shawl, 0, 1.0, 0.0024, WOOL)
	if inn:
		_room_key()


## A little brass passkey is pinned where the shawl crosses. The open ring, stem and two teeth share the shawl's draw.
func _room_key() -> void:
	var c := Vector3(0.034, 1.183, 0.142)
	var down := Vector3(0.06, -1, 0.29).normalized()
	var n := down.cross(R).normalized()
	var across := n.cross(down)
	_jewel(c - down * 0.009, n, 0.005, 0.006, RUSSET)
	for i in 19:
		var a := TAU * i / 18
		var radial := across * cos(a) + down * sin(a)
		_brass(c + radial * 0.011, radial, n, i, 0.0026)
	_rod(c + down * 0.010, down * 0.035, across, n)
	for t: float in [0.032, 0.041]:
		_rod(c + down * t, across * (0.012 if t > 0.04 else 0.008), -down, n)


func _rod(a: Vector3, span: Vector3, side: Vector3, n: Vector3) -> void:
	const T := [0.0, 0.10, 0.90, 1.0]
	for i in 4:
		_brass(a + span * float(T[i]), side, n, i, 0.0028 if i in [1, 2] else 0.0003)


func _brass(center: Vector3, side: Vector3, n: Vector3, row: int, size: float) -> void:
	for j in 8:
		var a := TAU * j / 8
		var q := side * cos(a) + n * sin(a)
		var tint := LIGHT if j in [1, 2] else (GOLD if j < 5 else DARK)
		_point(center + q * size, q, tint)
	if row:
		_bridge(_pos.size() - 16, 8)


func _zip(first: int, count: int) -> void:
	for j in count - 1:
		var i := first + j
		_triangle(i, i + 1, i + count)
		_triangle(i + 1, i + count + 1, i + count)

