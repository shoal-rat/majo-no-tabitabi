extends "res://actors/needlework.gd"
## The household's near details, in the same batch and distance limit as the traveller's stitching: the vest's edges, a pocket square
## and a linen ascot for the father, rolled hems on the women's shawls, the innkeeper's key. Nothing spans a seated lap or a sleeve.
const BARK := Color("4f3230")
const RUSSET := Color("854453")
const TEAL := Color("1c535d")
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
	if _use(_sk, "J_Bip_C_Head"):
		_locks(man, inn)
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
		_pocket()
	_ascot()


## The linen square tied round his neck: a crossed knot between the points of the collar and soft folds that spread below it and go
## into the vest.
func _ascot() -> void:
	if not _fabric("father_blouse", 0):
		return
	# height, half width, how far it stands off the middle, how deep the folds are
	const FALL := [[1.281, 0.021, 0.066, 0.0010], [1.268, 0.017, 0.084, 0.0016], [1.256, 0.018, 0.092, 0.0022], [1.243, 0.027, 0.103, 0.0040],
		[1.221, 0.036, 0.113, 0.0052], [1.194, 0.039, 0.118, 0.0056], [1.167, 0.035, 0.117, 0.0050], [1.143, 0.027, 0.111, 0.0040], [1.122, 0.018, 0.100, 0.0024]]
	const N := 17
	var start := _pos.size()
	for i in FALL.size():
		var cut: Array = FALL[i]
		for j in N:
			var u := 2.0 * j / (N - 1) - 1.0
			var fold := cos(PI * (3.0 * u + 0.35 * sin(2.4 * u) - 0.5 * float(i) / FALL.size()))
			var p := Vector3(cut[1] * u, float(cut[0]) - 0.006 * u * u, float(cut[2]) - 0.42 * float(cut[1]) * u * u + float(cut[3]) * fold)
			_stitch(_anchor(p), p, F + R * (u * 0.8 + 0.9 * sin(PI * 3.0 * u) * float(cut[3]) / 0.0056), LINEN[0].lerp(LINEN[1], 0.75 * maxf(-fold, 0.0) + 0.25 * absf(u)))
		if i:
			_zip(start + (i - 1) * N, N)
	# the turn that holds it, slightly askew
	start = _pos.size()
	for i in 4:
		for j in 9:
			var u := j / 4.0 - 1.0
			var p := Vector3(0.0205 * u, 1.2745 - 0.0058 * i - 0.003 * u, 0.0915 + 0.0035 * sin(PI * i / 3.0) - 0.011 * u * u)
			_stitch(_anchor(p), p, F + R * u + U * (0.6 - 0.4 * i), LINEN[0].lerp(LINEN[1], 0.7 if i in [0, 3] else 0.1))
		if i:
			_zip(start + (i - 1) * 9, 9)


## One folded square and its turned edge share the weights from the
## neighbouring facing. At the seated bend the corners stay on the vest.
func _pocket() -> void:
	var n := Vector3(-0.61, 0.03, 0.79).normalized()
	var r := U.cross(n)
	var start := _pos.size()
	for y in 4:
		for x in 9:
			var t := (x - 4) / 4.0
			var h := 0.0
			var col := BARK
			if y == 1:
				h = 0.010
				col = GOLD
			elif y == 2:
				h = 0.013
				col = RUSSET
			elif y == 3:
				h = 0.013 + (0.015 if x == 3 or x == 6 else 0.0)
				col = PEARL
			var p := Vector3(-0.093, 1.151, 0.085) + r * (0.027 * t) + U * h - n * t * t * 0.003
			_stitch(_anchor(p), p, n, col)
		if y:
			_zip(start + (y - 1) * 9, 9)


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


func _locks(man: bool, inn: bool) -> void:
	if man:
		var shade := Color("7b5848")
		_lock(Vector3(0.038, 1.503, 0.042), Vector3(0.038, 1.499, 0.095),
			Vector3(0.003, 1.462, 0.100), Vector3(-0.024, 1.428, 0.084), 0.010, F, shade, false)
		_lock(Vector3(0.029, 1.496, 0.060), Vector3(0.014, 1.478, 0.105),
			Vector3(-0.020, 1.461, 0.092), Vector3(-0.030, 1.439, 0.085), 0.004, F, shade.lightened(0.12), false)
		_lock(Vector3(0.008, 1.492, 0.052), Vector3(-0.040, 1.479, 0.097),
			Vector3(-0.066, 1.456, 0.084), Vector3(-0.068, 1.419, 0.057), 0.0058, F, shade, false)
		for s: float in [-1, 1]:
			_lock(Vector3(s * 0.062, 1.492, 0.040), Vector3(s * 0.091, 1.462, 0.035),
				Vector3(s * 0.080, 1.431, 0.055), Vector3(s * 0.079, 1.405, 0.028),
				0.006, R * s + F, shade, false)
	else:
		var silk := Color("8e5a42") if inn else Color("e2d3d0")
		var under := Color("794a39") if inn else Color("cbb8bf")
		_lock(Vector3(-0.025, 1.49, 0.069), Vector3(0.014, 1.458, 0.113),
			Vector3(0.043, 1.457, 0.098), Vector3(0.064, 1.415, 0.078), 0.0068, F, silk, false)
		_lock(Vector3(0.0, 1.475, 0.068), Vector3(-0.017, 1.437, 0.102),
			Vector3(-0.086, 1.439, 0.089), Vector3(-0.066, 1.373, 0.083), 0.004, F, under, false)
		for s: float in [-1, 1]:
			var axis := Vector3(s, 0.20, -0.36).normalized()
			_badge(Vector3(s * 0.063, 1.399, -0.106), axis, 0.014, TEAL if inn else TIDE)
