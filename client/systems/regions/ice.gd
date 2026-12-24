extends RefCounted
## What a glacier makes (docs/systems/regions.md, the Calf Water): blocks, towers, floes, an arch, for
## render/glacier_ice.gdshader. A block is a solid cut out by planes, its edges melted round; its normals come from the planes
## themselves, so that a few hundred triangles read as hewn ice. Everything here is safe on a worker thread.

var p := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var tri := PackedInt32Array()
var mid := Vector2.ZERO            # the middle of the piece that is being made: afloat it turns about this (`own` in the shader)


func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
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


## Planes for carve(): the box `half` (m) with `cuts` leaning sides and its corners knocked off.
static func cut_flat(rng: RandomNumberGenerator, half: Vector3, cuts: int) -> Array:
	var out: Array = []
	var turn := rng.randf() * TAU
	for i in cuts:
		var a := turn + TAU * (i + rng.randf_range(-0.3, 0.3)) / cuts
		var m := Vector3(cos(a), rng.randf_range(-0.12, 0.34), sin(a)).normalized()
		out.append([m, Vector2(m.x * half.x, m.z * half.z).length() * rng.randf_range(0.80, 1.0)])
	for i in 4:
		var a := rng.randf() * TAU
		var m := Vector3(cos(a), rng.randf_range(0.5, 1.6) * (1.0 if i < 3 else -1.0), sin(a)).normalized()
		out.append([m, (absf(m.x) * half.x + absf(m.y) * half.y + absf(m.z) * half.z) * rng.randf_range(0.55, 0.74)])
	return out


## One block, its middle at xf, `half` its half extents (m). hard: how sharp its edges are (6 melted .. 24 fresh), snow: how
## much lies on it, sides x rows: its corners. notch > 0: the waves have eaten into it at xf.origin.y + notch_y.
## inside: only its far walls are drawn, so that one sees what is frozen into it.
func block(xf: Transform3D, half: Vector3, planes: Array, id: float, hard := 12.0, snow := 0.8, sides := 18, rows := 11, notch := 0.0, notch_y := 0.0, inside := false) -> void:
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
			uv.append(mid)
			if r < rows and s < sides:
				var e := o + r * (sides + 1) + s
				if r > 0:
					tri.append_array(PackedInt32Array([e, e + 1, e + sides + 1] if inside else [e, e + sides + 1, e + 1]))
				if r < rows - 1:
					tri.append_array(PackedInt32Array([e + 1, e + sides + 2, e + sides + 1] if inside else [e + 1, e + sides + 1, e + sides + 2]))


## A box of half extents `half` with everything beyond the planes [unit normal, distance in m] taken off.
## Returns its faces: [normal, corners against the clock seen from outside].
static func carve(half: Vector3, planes: Array) -> Array:
	var faces: Array = []
	for q: Array in [[Vector3.RIGHT, half.x], [Vector3.LEFT, half.x], [Vector3.UP, half.y], [Vector3.DOWN, half.y], [Vector3.BACK, half.z], [Vector3.FORWARD, half.z]]:
		var m: Vector3 = q[0]
		var u := m.cross(Vector3.UP if absf(m.y) < 0.5 else Vector3.RIGHT)
		var v := m.cross(u)
		var at := m * float(q[1])
		var a := u * u.abs().dot(half)
		var b := v * v.abs().dot(half)
		faces.append([m, PackedVector3Array([at + a + b, at - a + b, at - a - b, at + a - b])])
	for q: Array in planes:
		var m: Vector3 = q[0]
		var d: float = q[1]
		var left: Array = []
		var rim := PackedVector3Array()
		for f: Array in faces:
			var poly: PackedVector3Array = f[1]
			var kept := PackedVector3Array()
			for i in poly.size():
				var a := poly[i]
				var b := poly[(i + 1) % poly.size()]
				var da := m.dot(a) - d
				var db := m.dot(b) - d
				if da <= 0.0:
					kept.append(a)
				if (da <= 0.0) != (db <= 0.0):
					var x := a.lerp(b, da / (da - db))
					kept.append(x)
					rim.append(x)
			if kept.size() > 2:
				left.append([f[0], kept])
		if rim.size() > 5:
			var at := Vector3.ZERO
			for x in rim:
				at += x / rim.size()
			var u := (rim[0] - at).normalized()
			var v := m.cross(u)
			var order: Array = []
			for x in rim:
				order.append([atan2((x - at).dot(v), (x - at).dot(u)), x])
			order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			var cap := PackedVector3Array()
			for o: Array in order:
				if cap.is_empty() or cap[cap.size() - 1].distance_squared_to(o[1]) > 1e-4:
					cap.append(o[1])
			if cap.size() > 3 and cap[0].distance_squared_to(cap[cap.size() - 1]) < 1e-4:
				cap.remove_at(cap.size() - 1)
			if cap.size() > 2:
				left.append([m, cap])
		faces = left
	return faces


## The same as carve(), as ice: every face flat, its edges thin and turned a little outwards, so that they glow and glint.
## rim: how wide that edge is (m); low: how much of the open sky its foot still sees (0..1).
func hewn(xf: Transform3D, half: Vector3, planes: Array, id: float, snow := 0.9, rim := 0.9, low := 0.5) -> void:
	for f: Array in carve(half, planes):
		var poly: PackedVector3Array = f[1]
		var m: Vector3 = f[0]
		var count := poly.size()
		var at := Vector3.ZERO
		for x in poly:
			at += x / count
		var ins := PackedVector3Array()               # for each edge the way inwards, in the face's plane
		var reach := 1e9
		for i in count:
			var on := (poly[(i + 1) % count] - poly[i]).normalized()
			var way := m.cross(on)
			ins.append(way)
			reach = minf(reach, (at - poly[i]).dot(way))
		if reach < 0.004:
			continue
		var r := minf(rim, reach * 0.62)
		var inner := PackedVector3Array()
		for i in count:
			var a := ins[(i + count - 1) % count]
			var b := ins[i]
			inner.append(poly[i] + (a + b) * (r / maxf(0.35, 1.0 + a.dot(b))))
		for i in count:                                # an edge shorter than its rim shrinks to a point
			var j := (i + 1) % count
			if (inner[j] - inner[i]).dot(poly[j] - poly[i]) < 0.0:
				var one := (inner[i] + inner[j]) * 0.5
				inner[i] = one
				inner[j] = one
		var up := (xf.basis * m).normalized()
		var lies := snow * smoothstep(0.30, 0.75, up.y)
		var thick := clampf(0.42 + reach / 5.5, 0.42, 1.0)
		var o := p.size()
		for ring in 2:
			for i in count:
				var x: Vector3 = poly[i] if ring == 0 else inner[i]
				var side := (x - at).normalized()
				p.append(xf * x)
				n.append((up + xf.basis * side * (0.46 if ring == 0 else 0.05)).normalized())
				c.append(Color(lerpf(low, 1.0, clampf(0.5 + 0.5 * x.y / half.y, 0.0, 1.0)), lies, 0.0 if ring == 0 else thick, id))
				uv.append(mid)
		for i in count:
			var j := (i + 1) % count
			tri.append_array(PackedInt32Array([o + i, o + count + j, o + j, o + i, o + count + i, o + count + j]))
		for i in range(1, count - 1):
			tri.append_array(PackedInt32Array([o + count, o + count + i + 1, o + count + i]))


## The same solid as hewn() for far off: its faces without their edges, some thirty triangles.
func plain(xf: Transform3D, half: Vector3, planes: Array, id: float, snow := 0.9, low := 0.5) -> void:
	for f: Array in carve(half, planes):
		var up: Vector3 = (xf.basis * f[0]).normalized()
		var o := p.size()
		for x: Vector3 in f[1]:
			p.append(xf * x)
			n.append(up)
			c.append(Color(lerpf(low, 1.0, clampf(0.5 + 0.5 * x.y / half.y, 0.0, 1.0)), snow * smoothstep(0.30, 0.75, up.y), 0.45, id))
			uv.append(mid)
		for i in range(1, f[1].size() - 1):
			tri.append_array(PackedInt32Array([o, o + i + 1, o + i]))


## A string of a frozen fall: half round, its back in the rock. path from the top down, radii as long; out: away from the
## wall; open: how white the air in it has made it (0.6 clear and blue .. 0.95).
func pipe(path: PackedVector3Array, radii: PackedFloat32Array, out: Vector3, id: float, open := 0.92) -> void:
	const SIDES := 6
	var o := p.size()
	var across := Vector3.UP.cross(out).normalized()
	for r in path.size():
		for s in SIDES + 1:
			var a := PI * (float(s) / SIDES) * 1.16 - 0.08 * PI
			var m := across * cos(a) + out * sin(a)
			p.append(path[r] + m * radii[r])
			n.append((m + Vector3.UP * (1.6 if r == 0 else 0.7 if r == 1 else 0.0)).normalized())
			c.append(Color(open if r > 0 else 1.0, 1.0 if r < 2 else 0.0, maxf(0.0, sin(a)), id))
			uv.append(mid)
			if r < path.size() - 1 and s < SIDES:
				var i := o + r * (SIDES + 1) + s
				var q := PackedInt32Array([i, i + 1, i + SIDES + 1, i + 1, i + SIDES + 2, i + SIDES + 1])
				if (Vector3.DOWN.cross(across * -sin(a + 0.1) + out * cos(a + 0.1))).dot(m) < 0.0:
					q = PackedInt32Array([i, i + SIDES + 1, i + 1, i + 1, i + SIDES + 1, i + SIDES + 2])
				tri.append_array(q)
