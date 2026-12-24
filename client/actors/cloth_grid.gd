@tool
extends RefCounted
## A woven panel: the rows and columns a garment's chart lays out, read whatever order the importer gave the vertices, woven finer,
## shaped, and written back as one closed sheet with fresh normals. Many sheets may share a surface.

## One sheet, rows x cols.
class Sheet:
	var rows := 0
	var cols := 0
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var turn := false                    # the triangles face the other way

	## Room for a new sheet hung on one bind.
	static func plain(rows_: int, cols_: int, bind: int, turned := false) -> Sheet:
		var s := Sheet.new()
		s.rows = rows_
		s.cols = cols_
		s.turn = turned
		var count := rows_ * cols_
		s.p.resize(count)
		s.uv.resize(count)
		s.b.resize(4 * count)
		s.w.resize(4 * count)
		for i in count:
			s.b[4 * i] = bind
			s.w[4 * i] = 1.0
		return s

	func round_() -> bool:
		return p[0].distance_squared_to(p[cols - 1]) < 1e-9 and p[(rows - 1) * cols].distance_squared_to(p[rows * cols - 1]) < 1e-9

	## Normals from the woven threads; a sheet that closes on itself is smooth across its seam.
	func dress() -> void:
		var shut := round_()
		var last := cols - 1
		n.resize(rows * cols)
		for r in rows:
			var up := maxi(r - 1, 0) * cols
			var low := mini(r + 1, rows - 1) * cols
			for j in cols:
				var l := j - 1 if j > 0 else (last - 1 if shut else 0)
				var k := j + 1 if j < last else (1 if shut else last)
				var v := (p[low + j] - p[up + j]).cross(p[r * cols + k] - p[r * cols + l])
				if v.length_squared() < 1e-18:   # a row drawn together to a point
					v = (p[low + j] - p[up + j]).cross(p[mini(r + 1, rows - 1) * cols + k] - p[mini(r + 1, rows - 1) * cols + l])
				n[r * cols + j] = v.normalized() * (-1.0 if turn else 1.0)


## The rows of a panel (vertex numbers, along u), or [] when it is no full grid.
static func read(uv: PackedVector2Array, panel: Array) -> Array:
	var found := {}
	for i: int in panel:
		var key := roundi(uv[i].y * 4096.0)
		if not found.has(key):
			found[key] = []
		found[key].append(i)
	var keys := found.keys()
	keys.sort()
	var out := []
	for k in keys:
		var row: Array = found[k]
		if keys.size() < 2 or row.size() * keys.size() != panel.size():
			return []
		row.sort_custom(func(i, j): return uv[i].x < uv[j].x)
		out.append(PackedInt32Array(row))
	return out


## The panel woven `fr` times as fine along its rows and `fc` times along its columns (Catmull-Rom through its own threads).
static func weave(a: Array, grid: Array, fr: int, fc := 1) -> Sheet:
	var s := Sheet.new()
	var nr := grid.size()
	var nc: int = grid[0].size()
	s.rows = (nr - 1) * fr + 1
	s.cols = (nc - 1) * fc + 1
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var shut := p[grid[0][0]].distance_squared_to(p[grid[0][nc - 1]]) < 1e-9 and p[grid[-1][0]].distance_squared_to(p[grid[-1][nc - 1]]) < 1e-9
	var count := s.rows * s.cols
	s.p.resize(count)
	s.uv.resize(count)
	s.b.resize(4 * count)
	s.w.resize(4 * count)
	var q: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for r in s.rows:
		var k := mini(r / fr, nr - 2)
		var f := float(r - k * fr) / fr
		for j in s.cols:
			var c := mini(j / fc, nc - 2)
			var g := float(j - c * fc) / fc
			var at := r * s.cols + j
			for d in 4:
				var row: PackedInt32Array = grid[clampi(k + d - 1, 0, nr - 1)]
				if g == 0.0:
					q[d] = p[row[c]]
				else:
					var before := c - 1 if c > 0 else (nc - 2 if shut else 0)
					var after := c + 2 if c + 2 < nc else (1 if shut else nc - 1)
					q[d] = p[row[c]].cubic_interpolate(p[row[c + 1]], p[row[before]], p[row[after]], g)
			if k == 0:
				q[0] = 2.0 * q[1] - q[2]
			if k == nr - 2:
				q[3] = 2.0 * q[2] - q[1]
			s.p[at] = q[1] if f == 0.0 else (q[2] if f == 1.0 else q[1].cubic_interpolate(q[2], q[0], q[3], f))
			var i0: int = grid[k][c]
			var i1: int = grid[k][c + 1]
			var i2: int = grid[k + 1][c]
			var i3: int = grid[k + 1][c + 1]
			s.uv[at] = uv[i0].lerp(uv[i1], g).lerp(uv[i2].lerp(uv[i3], g), f)
			_blend(a, s, at, [i0, i1, i2, i3], [(1.0 - f) * (1.0 - g), (1.0 - f) * g, f * (1.0 - g), f * g])
	s.dress()
	# the sheet faces the way the panel did
	var same := 0.0
	for r in nr:
		same += n[grid[r][nc / 2]].dot(s.n[r * fr * s.cols + (nc / 2) * fc])
	if same < 0.0:
		s.turn = true
		for i in count:
			s.n[i] = -s.n[i]
	return s


## Bone weights between up to four threads: the four heaviest, together 1.
static func _blend(a: Array, s: Sheet, at: int, from: Array, share: Array) -> void:
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	for d in 4:
		if share[d] > 0.999:
			for k in 4:
				s.b[4 * at + k] = bones[4 * from[d] + k]
				s.w[4 * at + k] = weights[4 * from[d] + k]
			return
	var mix := {}
	for d in 4:
		if share[d] <= 0.0:
			continue
		for k in 4:
			var w: float = weights[4 * from[d] + k] * share[d]
			if w > 0.0:
				mix[bones[4 * from[d] + k]] = mix.get(bones[4 * from[d] + k], 0.0) + w
	var keys := mix.keys()
	if keys.size() > 4:
		keys.sort_custom(func(x, y): return mix[x] > mix[y])
	var sum := 0.0
	for k in mini(4, keys.size()):
		sum += mix[keys[k]]
	for k in mini(4, keys.size()):
		s.b[4 * at + k] = keys[k]
		s.w[4 * at + k] = mix[keys[k]] / sum


## A round cord sewn along one column of a sheet, `thick` in radius, all of it on one spot of the texture.
static func cord(cloth: Sheet, edge: int, thick: float, swatch := Vector2.ZERO) -> Sheet:
	const SIDES := 6
	var s := Sheet.plain(cloth.rows, SIDES + 1, 0)
	for r in s.rows:
		var i := r * cloth.cols + edge
		var along := (cloth.p[mini(r + 1, s.rows - 1) * cloth.cols + edge] - cloth.p[maxi(r - 1, 0) * cloth.cols + edge]).normalized()
		var up := cloth.n[i]
		var side := along.cross(up).normalized()
		for j in SIDES + 1:
			var angle := TAU * j / SIDES
			var at := r * s.cols + j
			s.p[at] = cloth.p[i] + up * ((cos(angle) - 0.14) * thick) + side * (sin(angle) * thick)
			s.uv[at] = swatch
			for k in 4:
				s.b[4 * at + k] = cloth.b[4 * i + k]
				s.w[4 * at + k] = cloth.w[4 * i + k]
	s.dress()
	# the cord's skin faces out
	if s.n[0].dot(s.p[0] - cloth.p[edge]) < 0.0:
		s.turn = true
		s.dress()
	return s


## The sheets as one surface's arrays, with whatever panels of the old surface stay as they were (`keep`: vertex numbers).
static func surface(sheets: Array, a: Array = [], keep: PackedInt32Array = []) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var index := PackedInt32Array()
	if not keep.is_empty():
		var to := {}
		for i in keep:
			to[i] = p.size()
			p.append(a[Mesh.ARRAY_VERTEX][i])
			n.append(a[Mesh.ARRAY_NORMAL][i])
			uv.append(a[Mesh.ARRAY_TEX_UV][i])
			for k in 4:
				b.append(a[Mesh.ARRAY_BONES][4 * i + k])
				w.append(a[Mesh.ARRAY_WEIGHTS][4 * i + k])
		for i: int in a[Mesh.ARRAY_INDEX]:
			if to.has(i):
				index.append(to[i])
	for s: Sheet in sheets:
		var base := p.size()
		p.append_array(s.p)
		n.append_array(s.n)
		uv.append_array(s.uv)
		b.append_array(s.b)
		w.append_array(s.w)
		for r in s.rows - 1:
			for j in s.cols - 1:
				var i := base + r * s.cols + j
				var t := i + s.cols
				# a front face runs clockwise seen from its normal's side
				var quad := [i, t, t + 1, i, t + 1, i + 1] if s.turn else [i, t + 1, t, i, i + 1, t + 1]
				index.append_array(quad)
	out[Mesh.ARRAY_VERTEX] = p
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_BONES] = b
	out[Mesh.ARRAY_WEIGHTS] = w
	out[Mesh.ARRAY_INDEX] = index
	return out


## The mesh with its surfaces drawn in fewer steps: each group (surfaces of one material) becomes one.
static func few(src: ArrayMesh, groups: Array) -> ArrayMesh:
	var count := 0
	for parts: Array in groups:
		count += parts.size()
	if src.get_surface_count() != count:
		return src
	var out := ArrayMesh.new()
	for parts: Array in groups:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _joined(src, parts))
		out.surface_set_name(out.get_surface_count() - 1, src.surface_get_name(parts[0]))
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(parts[0]))
	return out


static func _joined(src: ArrayMesh, parts: Array) -> Array:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var index := PackedInt32Array()
	for s: int in parts:
		var a := src.surface_get_arrays(s)
		for i: int in a[Mesh.ARRAY_INDEX]:
			index.append(p.size() + i)
		p.append_array(a[Mesh.ARRAY_VERTEX])
		n.append_array(a[Mesh.ARRAY_NORMAL])
		uv.append_array(a[Mesh.ARRAY_TEX_UV])
		b.append_array(a[Mesh.ARRAY_BONES])
		w.append_array(a[Mesh.ARRAY_WEIGHTS])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = p
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_BONES] = b
	out[Mesh.ARRAY_WEIGHTS] = w
	out[Mesh.ARRAY_INDEX] = index
	return out
