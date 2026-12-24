@tool
extends RefCounted
## The men's waistcoat and trousers. The model's waistcoat is a tube the shirt's sleeves come through; here it is woven finer and has
## two armholes cut into it, each with a corded edge that lies on the shirt: from the point of the shoulder down before the arm and up
## behind it.
const Islands := preload("res://actors/cloth_islands.gd")
const Grid := preload("res://actors/cloth_grid.gd")
const FINER := Vector2i(4, 1)
const LEG := 3
const MIDDLE := Vector3(0.152, 1.180, 0.001)            # a hole is what lies in an ellipsoid round the shoulder: where it is (m) …
const REACH := Vector3(0.068, 0.118, 0.055)             # … and how far it reaches in, up and down, forward and back
const FACING := Color("8e7399")
const CORD := Color("a98b92")
const EDGE := 0.0020                                    # m, half the cord's thickness


## The waistcoat's arrays (seven rows of 49 threads, already shaped) with armholes and vertex colours; `a` itself when it is no such grid.
static func cut(a: Array) -> Array:
	var rows := Grid.read(a[Mesh.ARRAY_TEX_UV], range(a[Mesh.ARRAY_VERTEX].size()))
	if rows.size() < 3:
		return a
	var s := Grid.weave(a, rows, FINER.x, FINER.y)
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
