extends RefCounted
## What fights are furnished with, built once and shared: the slabs a pass guard raises, the spikes of a frost stag's
## fence, a raider's grapnel, a ball of mud. Flat facets, a few hundred triangles each.
const SPIKE := preload("res://systems/combat/ice_spike.gdshader")

static var _made := {}


static func _once(key: String, make: Callable):
	if not _made.has(key):
		_made[key] = make.call()
	return _made[key]


static func _flat() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	return st


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	for p in [a, b, c]:
		st.set_color(col)
		st.add_vertex(p)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


# ---- stone -----------------------------------------------------------------------------------------------------------

## An upright slab about .9 wide and 2.2 tall, foot at the origin, its face to +z: a rough outline, a chiselled bevel and
## a groove cut across it. n picks one of five.
static func slab(n: int) -> ArrayMesh:
	return _once("slab%d" % (n % 5), func(): return _slab(n % 5))


static func _slab(n: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 911 + n * 37
	var w := 0.46 + rng.randf() * 0.05
	var h := 2.0 + rng.randf() * 0.45
	var out: Array[Vector2] = []
	for p in [Vector2(-1.0, -0.25), Vector2(1.0, -0.25), Vector2(0.97, 0.42), Vector2(1.0, 0.80), Vector2(0.45, 1.0),
			Vector2(-0.30, 0.95), Vector2(-0.92, 0.74), Vector2(-1.0, 0.36)]:
		out.append(Vector2(p.x * w * rng.randf_range(0.90, 1.08), p.y * h * rng.randf_range(0.96, 1.04)))
	var st := _flat()
	var stone := Color("a89f8d")
	var mid := Vector2.ZERO
	for p in out:
		mid += p / out.size()
	for s in [1.0, -1.0]:
		var rim: Array[Vector3] = []
		var inner: Array[Vector3] = []
		for p in out:
			rim.append(Vector3(p.x, p.y, 0.07 * s))
			var q: Vector2 = p.lerp(mid, 0.17)
			inner.append(Vector3(q.x, q.y, (0.15 + rng.randf_range(-0.02, 0.03)) * s))
		var c := Vector3(mid.x, mid.y, 0.16 * s)
		for i in out.size():
			var j := (i + 1) % out.size()
			var tone := stone.darkened(0.05 + 0.20 * fmod(i * 0.618 + n * 0.3, 1.0))
			if s > 0.0:
				_quad(st, rim[i], inner[i], inner[j], rim[j], tone)
				_tri(st, inner[i], c, inner[j], stone.lightened(0.05 * (i % 2)))
				_quad(st, rim[i], rim[j], Vector3(out[j].x, out[j].y, -0.07), Vector3(out[i].x, out[i].y, -0.07), tone.darkened(0.12))
			else:
				_quad(st, rim[j], inner[j], inner[i], rim[i], tone)
				_tri(st, inner[j], c, inner[i], stone.darkened(0.04 * (i % 2)))
	st.generate_normals()
	return st.commit()


static func slab_mat() -> Material:
	return _once("slab_mat", func(): return Look.toon(Color.WHITE, {"surface": "stone", "vertex_color": true}))


# ---- ice -------------------------------------------------------------------------------------------------------------

static func _crystal(st: SurfaceTool, at: Vector3, axis: Vector3, r: float, h: float, turn: float) -> void:
	var x := axis.cross(Vector3.FORWARD if absf(axis.y) > 0.5 else Vector3.UP).normalized()
	var z := x.cross(axis)
	var lo: Array[Vector3] = []
	var mid: Array[Vector3] = []
	for i in 6:
		var a := turn + TAU * i / 6.0
		var d := x * cos(a) + z * sin(a)
		lo.append(at + d * r * (0.86 + 0.14 * sin(i * 2.4 + turn)) - axis * 0.30)
		mid.append(at + d * r * (0.70 + 0.12 * cos(i * 1.7 + turn)) + axis * h * (0.66 + 0.07 * sin(i * 3.1 + turn)))
	var tip := at + axis * h + x * r * 0.25
	for i in 6:
		var j := (i + 1) % 6
		var g := 0.5 + 0.5 * sin(i * 2.7 + turn * 3.0)
		for q in [[lo[i], 0.0], [mid[i], 0.66], [mid[j], 0.66], [lo[i], 0.0], [mid[j], 0.66], [lo[j], 0.0],
				[mid[i], 0.66], [tip, 1.0], [mid[j], 0.66]]:
			st.set_color(Color(float(q[1]) * h / 2.5, g, 0.0))
			st.add_vertex(q[0])


## One spike of the fence: a crystal of 2.5 m and four that crowd its foot.
static func spike(n: int) -> ArrayMesh:
	return _once("spike%d" % (n % 3), func():
		var st := _flat()
		var k := n % 3
		_crystal(st, Vector3.ZERO, Vector3(0.05 * (k - 1), 1, 0.05).normalized(), 0.34, 2.5, 0.4 + k)
		for i in 4:
			var a := TAU * i / 4.0 + k * 0.7
			var d := Vector3(sin(a), 0, cos(a))
			_crystal(st, d * 0.27, (Vector3.UP + d * (0.32 + 0.12 * (i % 2))).normalized(), 0.17 + 0.03 * (i % 2), 1.0 + 0.35 * ((i + k) % 3), a)
		st.generate_normals()
		return st.commit())


static func spike_mat() -> ShaderMaterial:
	return _once("spike_mat", func():
		var m := ShaderMaterial.new()
		m.shader = SPIKE
		m.set_shader_parameter("look_noise", Look.noise())
		m.set_shader_parameter("look_trans", 0.45)
		return m)


# ---- a raider's grapnel, a ball of mud ---------------------------------------------------------------------------------

static func grapnel() -> ArrayMesh:
	return _once("grapnel", func():
		var b = preload("res://systems/world/atelier_mesh.gd").new()
		var iron := Color("6d6478")
		b.beam(Vector3(0, 0, -0.30), Vector3(0, 0, 0.22), 0.055, iron, b.BRASS)
		b.hoop(Vector3(0, 0, -0.34), 0.06, 0.016, iron, Basis.IDENTITY, 10)
		for i in 3:
			var a := TAU * i / 3.0
			var d := Vector3(sin(a), cos(a), 0)
			var pts := PackedVector3Array()
			for j in 7:
				var u := j / 6.0
				pts.append(d * (0.30 * sin(u * 2.2)) + Vector3(0, 0, 0.22 + 0.10 * sin(u * PI) - 0.34 * u))
			b.cord(pts, 0.030, iron, b.BRASS, 5)
			b.bead(pts[6], 0.045, 0.06, Color("d8c8e8"), b.BRASS)
		return b.build())


static func mudball() -> ArrayMesh:
	return _once("mudball", func():
		var sm := SphereMesh.new()
		sm.radius = 0.42
		sm.height = 0.80
		sm.radial_segments = 12
		sm.rings = 7
		var a := sm.get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in v.size():
			var p := v[i]
			v[i] = p * (1.0 + 0.16 * sin(p.x * 11.0 + 1.0) * cos(p.y * 9.0) + 0.10 * sin(p.z * 14.0))
		a[Mesh.ARRAY_VERTEX] = v
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m)


static func mud_mat() -> Material:
	return _once("mud_mat", func(): return Look.toon(Color("#7d5a3a"), {"surface": "earth", "look": {"rim": 0.35}}))
