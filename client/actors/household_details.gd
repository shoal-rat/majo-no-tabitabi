extends "res://actors/needlework.gd"
## Same batch and distance limit as the traveller's stitching. Sew the
## vest edges into their actual shoulder and waist weights. The high knot
## and collar fasten to the chest. Nothing spans a seated lap or a sleeve.
const BLUE := Color("23435d")
const RUSSET := Color("854453")
const VIOLET := Color("694875")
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
			_sew(seam, 0.0022, GOLD, BLUE, 0)
		_sew(_row(0.0), 0.004, RUSSET, LIGHT, 0)
		_pocket()
	# Two turned collar ends cover the base of the knot, including the
	# return seen in profile when he looks down at the table.
	for s: float in [-1, 1]:
		var root := Vector3(s * 0.012, 1.264, 0.079)
		_lock(root, root + U * 0.015, Vector3(s * 0.046, 1.284, 0.058),
			Vector3(s * 0.050, 1.292, 0.025), 0.013, F + R * s * 0.7, RUSSET, false)
	# Pleated cravat. Its two faces meet at a narrow silk ridge.
	var start := _pos.size()
	var i := 0
	for row: Vector3 in [Vector3(0.012, 1.270, 0.072), Vector3(0.014, 1.251, 0.083),
			Vector3(0.020, 1.207, 0.101), Vector3(0.025, 1.171, 0.105),
			Vector3(0.017, 1.148, 0.102), Vector3(0.001, 1.126, 0.102)]:
		var centre := Vector3(0, row.y, row.z)
		_point(centre - R * row.x, F - R * 0.48, RUSSET.darkened(0.28))
		_point(centre + F * 0.006, F, RUSSET.lightened(0.12))
		_point(centre + R * row.x, F + R * 0.48, RUSSET)
		if i:
			_zip(start + 3 * (i - 1), 3)
		i += 1
	var knot := Vector3(0, 1.257, 0.086)
	_jewel(knot, F, 0.0165, 0.014, PLUM.darkened(0.29))
	_jewel(knot + F * 0.003, F, 0.014, 0.011, RUSSET)
	_badge(Vector3(0, 1.204, 0.107), F, 0.011, TIDE)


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
			var col := BLUE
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


func _linen(inn: bool) -> void:
	var bow := TEAL if inn else VIOLET
	var tail := BLUE if inn else PLUM
	# Follow the slope of the collar. The back runs all the way down to
	# the waist tape and takes the spine weights from each blouse row.
	if not _fabric("innkeeper_blouse" if inn else "mother_blouse", 0):
		return
	var rows := PackedVector3Array([
		Vector3(0.039, 1.222, 0.107), Vector3(0.052, 1.246, 0.103),
		Vector3(0.066, 1.270, 0.083), Vector3(0.074, 1.291, 0.066),
		Vector3(0.072, 1.306, 0.043), Vector3(0.066, 1.317, 0.014),
		Vector3(0.062, 1.318, -0.012), Vector3(0.059, 1.309, -0.041),
		Vector3(0.056, 1.288, -0.065), Vector3(0.056, 1.255, -0.079),
		Vector3(0.055, 1.212, -0.086), Vector3(0.051, 1.163, -0.091),
		Vector3(0.042, 1.102, -0.088), Vector3(0.039, 1.064, -0.092),
		Vector3(0.039, 1.048, -0.091)])
	for s: float in [-1, 1]:
		var start := _pos.size()
		for i in rows.size():
			var center := rows[i] * Vector3(s, 1, 1)
			var a := (rows[mini(i + 1, rows.size() - 1)] - rows[maxi(i - 1, 0)]).normalized()
			var n := Vector3(0.27 * s, -a.z, a.y).normalized()
			var axis := R.slide(n).normalized()
			var anchor := _anchor(center)
			for j in 5:
				var p := center + axis * ((j - 2) * 0.006) - n * (0.00074 * absf(j - 2))
				var color := bow if j == 0 or j == 4 else PEARL
				_stitch(anchor, p, n + R * ((j - 2) * 0.20), color)
			if i:
				_zip(start + (i - 1) * 5, 5)
		_jewel(Vector3(s * 0.037, 1.222, 0.111), F, 0.006, 0.006, GOLD)
		var a := Vector3(s * 0.005, 1.265, 0.088)
		_lock(a, a + R * s * 0.033 + U * 0.031, a + R * s * 0.056 - U * 0.006, a + U * 0.002,
			0.011, F, bow, false)
		_lock(a, Vector3(s * 0.013, 1.246, 0.104), Vector3(s * 0.028, 1.24, 0.115),
			Vector3(s * 0.022, 1.212, 0.124), 0.008, F, tail, false)
	if inn:
		_room_key()
	else:
		_badge(Vector3(0, 1.265, 0.094), F, 0.016, TIDE)
		_jewel(Vector3(0, 1.236, 0.108), F, 0.0034, 0.008, GOLD)


## A little brass passkey loops through the knot and follows the slope of
## the bib. The open ring, stem and two teeth share the apron draw.
func _room_key() -> void:
	var c := Vector3(0.0, 1.264, 0.098)
	var down := Vector3(0.08, -1, 0.59).normalized()
	var n := down.cross(R).normalized()
	var across := n.cross(down)
	_jewel(c - down * 0.009, n, 0.005, 0.006, TEAL)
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
