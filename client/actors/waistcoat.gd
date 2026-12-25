@tool
extends RefCounted
## The men's waistcoat and trousers. The model's waistcoat is a tube the shirt's sleeves come through; here it is woven finer and has
## two armholes cut into it, each with a corded edge that lies on the shirt: from the point of the shoulder down before the arm and up
## behind it.
const Islands := preload("res://actors/cloth_islands.gd")
const Grid := preload("res://actors/cloth_grid.gd")
const FINER := Vector2i(4, 1)
const LEG := 2
const MIDDLE := Vector3(0.152, 1.180, 0.001)            # a hole is what lies in an ellipsoid round the shoulder: where it is (m) …
const REACH := Vector3(0.068, 0.118, 0.055)             # … and how far it reaches in, up and down, forward and back
const FACING := Color("8e7399")
const CORD := Color("a98b92")
const EDGE := 0.0020                                    # m, half the cord's thickness
const SMOOTH := 4                                       # times the edge of a hole is drawn towards its neighbours
const AIR := 0.004                                      # m, the waistcoat's strap over the shirt


## A man's arms and shoulders under the sleeves, a finger's breadth slimmer: with the arms down the skin came out of the shirt at the
## point of the shoulder.
static func slim(src: ArrayMesh) -> ArrayMesh:
	var a := src.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in p.size():
		var x := absf(p[i].x)
		p[i] -= n[i] * (0.009 * smoothstep(0.080, 0.110, x) * smoothstep(0.42, 0.34, x) * smoothstep(1.10, 1.15, p[i].y))
	a[Mesh.ARRAY_VERTEX] = p
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, src.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	out.surface_set_name(0, src.surface_get_name(0))
	out.surface_set_material(0, src.surface_get_material(0))
	return out


## The waistcoat's arrays (seven rows of 49 threads, already shaped) with armholes and vertex colours; `a` itself when it is no such
## grid. `shirt`: the arrays of the shirt under it, `binds`: its binds as the waistcoat numbers them.
static func cut(a: Array, shirt: Array = [], binds: PackedInt32Array = []) -> Array:
	var rows := Grid.read(a[Mesh.ARRAY_TEX_UV], range(a[Mesh.ARRAY_VERTEX].size()))
	if rows.size() < 3:
		return a
	var s := Grid.weave(a, rows, FINER.x, FINER.y)
	if shirt:
		_follow(s, shirt, binds)
	var off := PackedFloat32Array()              # > 0 cloth, < 0 inside a hole, 0 on its edge
	for p in s.p:
		off.append(_off(p))
	var from := []
	from.resize(Mesh.ARRAY_MAX)
	from[Mesh.ARRAY_BONES] = s.b.duplicate()
	from[Mesh.ARRAY_WEIGHTS] = s.w.duplicate()
	var p := s.p.duplicate()
	var uv := s.uv.duplicate()
	var edge := off.duplicate()
	for r in s.rows:                             # the last thread inside the hole goes out to its edge
		for j in s.cols:
			var i := r * s.cols + j
			if off[i] >= 0.0:
				continue
			var near := 2.0
			for k: int in [i - s.cols if r else -1, i + s.cols if r < s.rows - 1 else -1, i - 1 if j else -1, i + 1 if j < s.cols - 1 else -1]:
				if k < 0 or off[k] <= 0.0:
					continue
				var t := off[i] / (off[i] - off[k])
				if t < near:
					near = t
					s.p[i] = p[i].lerp(p[k], t)
					s.uv[i] = uv[i].lerp(uv[k], t)
					Grid._blend(from, s, i, [i, k, i, i], [1.0 - t, t, 0.0, 0.0])
					edge[i] = 0.0
	var index := PackedInt32Array()
	for r in s.rows - 1:
		for j in s.cols - 1:
			var i := r * s.cols + j
			var q := [i, i + 1, i + s.cols + 1, i + s.cols]
			var turn := 1 if edge[q[0]] < 0.0 or edge[q[2]] < 0.0 else 0      # the corner that is cut off lies opposite the seam between the two halves
			for half: Array in [[q[turn], q[turn + 1], q[(turn + 2) % 4]], [q[turn], q[(turn + 2) % 4], q[(turn + 3) % 4]]]:
				if edge[half[0]] < 0.0 or edge[half[1]] < 0.0 or edge[half[2]] < 0.0 or edge[half[0]] + edge[half[1]] + edge[half[2]] <= 0.0:
					continue
				index.append_array([half[0], half[2], half[1]] if s.turn else half)
	var shade := FACING.srgb_to_linear()
	var tone := PackedColorArray()
	for i in s.p.size():
		tone.append(Color.WHITE.lerp(shade, 1.0 - smoothstep(0.0, 0.025, minf(s.uv[i].x, 1.0 - s.uv[i].x))))
	var cords := []
	for side: float in [1.0, -1.0]:
		var ring := []
		for i in s.p.size():
			if edge[i] == 0.0 and s.p[i].x * side > 0.0:
				ring.append(i)
		ring.sort_custom(func(i, j): return _round(s.p[i]) < _round(s.p[j]))
		for k in SMOOTH:                         # cut along the threads the edge has square corners
			var was := PackedVector3Array()
			for i: int in ring:
				was.append(s.p[i])
			for i in ring.size():
				s.p[ring[i]] = was[i].lerp((was[i - 1] + was[(i + 1) % ring.size()]) * 0.5, 0.5)
		var line := Grid.Sheet.plain(ring.size() + 1, 1, 0)
		for r in line.rows:
			var i: int = ring[r % ring.size()]
			line.p[r] = s.p[i]
			line.n.append(s.n[i])
			for k in 4:
				line.b[4 * r + k] = s.b[4 * i + k]
				line.w[4 * r + k] = s.w[4 * i + k]
		cords.append(Grid.cord(line, 0, EDGE, Vector2(0.3, 0.5)))
	var out := Grid.surface([s])
	out[Mesh.ARRAY_INDEX] = index
	out = Grid.surface(cords, out, _used(index))
	var rim := CORD.srgb_to_linear()
	var whole := PackedColorArray()
	for i in _used(index):
		whole.append(tone[i])
	while whole.size() < out[Mesh.ARRAY_VERTEX].size():
		whole.append(rim)
	out[Mesh.ARRAY_COLOR] = whole
	return out


## The strap over the shoulder moves with the shirt under it. Hung on the chest alone it stayed in the air when the arm went down.
static func _follow(s: Grid.Sheet, shirt: Array, binds: PackedInt32Array) -> void:
	var under := PackedInt32Array()
	var q: PackedVector3Array = shirt[Mesh.ARRAY_VERTEX]
	var facing: PackedVector3Array = shirt[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = shirt[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = shirt[Mesh.ARRAY_WEIGHTS]
	for i in q.size():
		if q[i].y > 1.17 and absf(q[i].x) > 0.055 and absf(q[i].x) < 0.165:
			under.append(i)
	for i in s.p.size():
		var p := s.p[i]
		var hold := smoothstep(0.060, 0.085, absf(p.x)) * smoothstep(1.19, 1.235, p.y)
		if hold <= 0.001:
			continue
		var near := INF
		var top := -1
		var sum := 0.0
		var mix := {}
		for k in under:
			var d := p.distance_squared_to(q[k])
			if d < near and facing[k].y > -0.2:
				near = d
				top = k
			if d < 0.0009:
				var share := 1.0 / (d + 2e-5)
				sum += share
				for c in 4:
					if weights[4 * k + c] > 0.0:
						var bind := binds[bones[4 * k + c]]
						mix[bind] = mix.get(bind, 0.0) + weights[4 * k + c] * share
		if top < 0 or sum <= 0.0:
			continue
		var over := (p - q[top]).dot(facing[top])
		if over < AIR:
			s.p[i] = p + facing[top] * ((AIR - over) * hold)
		for bind in mix:
			mix[bind] *= hold / sum
		for c in 4:
			if s.w[4 * i + c] > 0.0:
				mix[s.b[4 * i + c]] = mix.get(s.b[4 * i + c], 0.0) + s.w[4 * i + c] * (1.0 - hold)
		var keys := mix.keys()
		keys.sort_custom(func(x, y): return mix[x] > mix[y])
		keys = keys.slice(0, 4)
		var whole := 0.0
		for bind in keys:
			whole += mix[bind]
		for c in 4:
			s.b[4 * i + c] = keys[c] if c < keys.size() else 0
			s.w[4 * i + c] = mix[keys[c]] / whole if c < keys.size() else 0.0
	s.dress()
	_lie(s, shirt)


## Round the neck it stood two fingers off the shirt, and the collar went in and out of it. There it lies down on the shirt, and the
## collar's leaf falls over it.
static func _lie(s: Grid.Sheet, shirt: Array) -> void:
	var faces := PackedVector3Array()
	var q: PackedVector3Array = shirt[Mesh.ARRAY_VERTEX]
	for i: int in shirt[Mesh.ARRAY_INDEX]:
		faces.append(q[i])
	var cloth := TriangleMesh.new()
	if not cloth.create_from_faces(faces):
		return
	for i in s.p.size():
		var p := s.p[i]
		var r := Vector2(p.x, p.z + 0.008).length()
		var near := smoothstep(0.122, 0.094, r) * smoothstep(1.19, 1.215, p.y)
		if near <= 0.001:
			continue
		var n := s.n[i] * signf(s.n[i].dot(Vector3(p.x, 0.06, p.z + 0.008)))
		var hit := cloth.intersect_ray(p + n * 0.002, -n)
		var gap := (hit.position as Vector3).distance_to(p) if hit else 1.0
		if gap < 0.048:
			s.p[i] = p - n * (maxf(gap - 0.003 - 0.003 * smoothstep(0.090, 0.115, r), 0.0) * near)
	s.dress()


## The trousers woven finer down the leg: thigh and shin share the threads between them, so a knee bends in a curve.
static func trousers(a: Array) -> Array:
	var legs := []
	for panel: Array in Islands.panels(a):
		var rows := Grid.read(a[Mesh.ARRAY_TEX_UV], panel)
		if rows.size() < 3:
			return a
		legs.append(Grid.weave(a, rows, LEG))
	return Grid.surface(legs)


static func _off(p: Vector3) -> float:
	return ((Vector3(absf(p.x), p.y, p.z) - MIDDLE) / REACH).length() - 1.0


static func _round(p: Vector3) -> float:
	return atan2((p.y - MIDDLE.y) / REACH.y, (p.z - MIDDLE.z) / REACH.z)


static func _used(index: PackedInt32Array) -> PackedInt32Array:
	var seen := {}
	for i in index:
		seen[i] = true
	var out := PackedInt32Array(seen.keys())
	out.sort()
	return out
