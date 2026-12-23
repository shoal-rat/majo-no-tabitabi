extends RefCounted
## What a glacier makes (docs/systems/regions.md, the Calf Water): blocks, towers, floes, an arch, for
## render/glacier_ice.gdshader. A block is a solid cut out by planes, its edges melted round; its normals come from the planes
## themselves, so that a few hundred triangles read as hewn ice. Everything here is safe on a worker thread.

var p := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var tri := PackedInt32Array()


func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = tri
	return a


func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays())
	return m


func faces() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in tri:
		out.append(p[i])
	return out


## The planes of a block in a box of half extent 1: [normal, distance].
## flat: a plate whose sides stand upright; else everything may lean.
static func cut(rng: RandomNumberGenerator, cuts: int, flat := false) -> Array:
	var out: Array = []
	out.append([Vector3(rng.randf_range(-0.18, 0.18), 1.0, rng.randf_range(-0.18, 0.18)).normalized() if not flat else Vector3.UP, 1.0])
	out.append([Vector3.DOWN, 1.0])
	var turn := rng.randf() * TAU
	var sides := maxi(4, cuts)
	for i in sides:
		var a := turn + TAU * (i + rng.randf_range(-0.28, 0.28)) / sides
		out.append([Vector3(cos(a), 0.0 if flat else rng.randf_range(-0.10, 0.30), sin(a)).normalized(), rng.randf_range(0.76, 1.0)])
	if not flat:
		for i in 3:                                     # corners broken off high up
			var a := rng.randf() * TAU
			out.append([Vector3(cos(a), rng.randf_range(0.7, 1.4), sin(a)).normalized(), rng.randf_range(0.86, 1.16)])
	return out


## One block, its middle at xf, `half` its half extents (m). hard: how sharp its edges are (6 melted .. 24 fresh), snow: how
## much lies on it, sides x rows: its corners. notch > 0: the waves have eaten into it at xf.origin.y + notch_y.
func block(xf: Transform3D, half: Vector3, planes: Array, id: float, hard := 12.0, snow := 0.8, sides := 18, rows := 11, notch := 0.0, notch_y := 0.0) -> void:
	var o := p.size()
	for r in rows + 1:
		var t := float(r) / rows
		var up := cos(PI * t)
		var flat := sin(PI * t)
		for s in sides + 1:
			var a := TAU * (s % sides) / sides
			var d := Vector3(cos(a) * flat, up, sin(a) * flat)
			# towards the box's corners, so that rows gather where the walls are
			d = (d / maxf(maxf(absf(d.x), absf(d.z)), maxf(absf(d.y), 0.001))).lerp(d, 0.45).normalized()
			var sum := 0.0
			var top := 0.0
			var m := Vector3.ZERO
			for q: Array in planes:
				var k: float = maxf(0.0, d.dot(q[0]) / q[1])
				if k > 0.0:
					var w := pow(k, hard)
					sum += w
					top = maxf(top, w)
					m += (q[0] as Vector3) * (w / k / q[1])
			var far := pow(sum, -1.0 / hard)
			var at := d * far
			var share := top / sum
			var local := Vector3(at.x * half.x, at.y * half.y, at.z * half.z)
			if notch > 0.0:
				var bite := notch * exp(-pow((local.y - notch_y) / 0.55, 2.0))
				var side := Vector2(local.x, local.z)
				side *= maxf(0.0, 1.0 - bite / maxf(side.length(), 0.01))
				local.x = side.x
				local.z = side.y
			p.append(xf * local)
			n.append((xf.basis * Vector3(m.x / half.x, m.y / half.y, m.z / half.z)).normalized())
			c.append(Color(clampf(0.62 + 0.38 * at.y + 0.2 * (share - 0.5), 0.3, 1.0), snow * smoothstep(-0.1, 0.6, at.y), clampf((share - 0.40) / 0.55, 0.0, 1.0), id))
			if r < rows and s < sides:
				var e := o + r * (sides + 1) + s
				if r > 0:
					tri.append_array(PackedInt32Array([e, e + 1, e + sides + 1]))
				if r < rows - 1:
					tri.append_array(PackedInt32Array([e + 1, e + sides + 2, e + sides + 1]))


## An arch of ice along a line: ring by ring, thick at the feet, hollowed underneath.
func arch(line: PackedVector3Array, wide: PackedVector2Array, sides: int, id: float) -> void:
	var o := p.size()
	var rings := line.size()
	var frames: Array = []
	for r in rings:
		var on := (line[mini(r + 1, rings - 1)] - line[maxi(r - 1, 0)]).normalized()
		var side := on.cross(Vector3.UP if absf(on.y) < 0.98 else Vector3.RIGHT)
		# the plane of the arch gives it its depth, whatever way the line runs just there
		var flat := (line[rings - 1] - line[0])
		flat.y = 0.0
		side = flat.normalized().cross(Vector3.UP)
		frames.append([side, side.cross(on).normalized()])
	for r in rings:
		for s in sides + 1:
			var a := TAU * (s % sides) / sides
			var k := cos(a)
			var u := sin(a)
			var w := wide[r]
			var rough := 1.0 + 0.10 * sin(a * 3.0 + r * 0.55) + 0.07 * sin(a * 5.0 - r * 0.83 + 1.0) + 0.05 * sin(a * 8.0 + r * 1.9)
			var out: Vector3 = frames[r][0] * (signf(k) * pow(absf(k), 0.7) * w.x) + frames[r][1] * (signf(u) * pow(absf(u), 0.8) * w.y)
			p.append(line[r] + out * rough)
	for r in rings:
		for s in sides + 1:
			var i := o + r * (sides + 1) + s
			var across := p[o + r * (sides + 1) + (s + 1) % sides] - p[o + r * (sides + 1) + (s + sides - 1) % sides]
			var along := p[o + mini(r + 1, rings - 1) * (sides + 1) + s] - p[o + maxi(r - 1, 0) * (sides + 1) + s]
			var m := across.cross(along).normalized()
			if m.dot(p[i] - line[r]) < 0.0:
				m = -m
			n.append(m)
			c.append(Color(clampf(0.68 + 0.32 * m.y, 0.3, 1.0), smoothstep(0.1, 0.7, m.y), 0.45 + 0.3 * absf(m.y), id))
			if r < rings - 1 and s < sides:
				var q := PackedInt32Array([i, i + 1, i + sides + 1, i + 1, i + sides + 2, i + sides + 1])
				# front faces run clockwise: turned about where the line's frame is left-handed
				var face := (p[i + sides + 1] - p[i]).cross(p[i + 1] - p[i])
				if face.dot(p[i] - line[r]) < 0.0:
					q = PackedInt32Array([i, i + sides + 1, i + 1, i + 1, i + sides + 1, i + sides + 2])
				tri.append_array(q)


## A frozen fall: a sheet over the points of a wall, given row by row from the top (each `cols` wide); it bulges out and
## breaks into pipes.
func fall(wall: PackedVector3Array, cols: int, out: Vector3, id: float) -> void:
	var o := p.size()
	var rows := wall.size() / cols
	var at := PackedVector3Array()
	for r in rows:
		for s in cols:
			var u := float(s) / (cols - 1) * 2.0 - 1.0
			var belly := sqrt(maxf(0.0, 1.0 - u * u))
			var pipe := absf(sin(s * 1.9 + 0.7 * sin(r * 0.33 + s)))
			at.append(wall[r * cols + s] + out * (-1.5 + belly * (5.0 + 1.6 * sin(r * 0.47 + id * 9.0)) + belly * 1.9 * pipe))
	for r in rows:
		for s in cols:
			var across := at[r * cols + mini(s + 1, cols - 1)] - at[r * cols + maxi(s - 1, 0)]
			var down := at[mini(r + 1, rows - 1) * cols + s] - at[maxi(r - 1, 0) * cols + s]
			var m := across.cross(down).normalized()
			if m.dot(out) < 0.0:
				m = -m
			p.append(at[r * cols + s])
			n.append(m)
			c.append(Color(0.9, 0.35 * smoothstep(0.1, 0.6, m.y), 0.35 + 0.4 * absf(sin(s * 1.9)), id))
			if r < rows - 1 and s < cols - 1:
				var i := o + r * cols + s
				var q := PackedInt32Array([i, i + 1, i + cols, i + 1, i + cols + 1, i + cols])
				if (at[(r + 1) * cols + s] - at[r * cols + s]).cross(at[r * cols + s + 1] - at[r * cols + s]).dot(out) < 0.0:
					q = PackedInt32Array([i, i + cols, i + 1, i + 1, i + cols, i + cols + 1])
				tri.append_array(q)
