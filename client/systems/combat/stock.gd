extends RefCounted
## What fights are furnished with, built once and shared: the slabs a pass guard raises, the spikes of a frost stag's
## fence, a raider's grapnel, a ball of mud, and what the named five have of their own: a crow's feather, the moss on a
## golem's shoulders, a curtain of northern light. Flat facets, a few hundred triangles each.
const SPIKE := preload("res://systems/combat/ice_spike.gdshader")
const MOSS := preload("res://systems/combat/moss_coat.gdshader")
const CURTAIN := preload("res://systems/combat/aurora.gdshader")
const PILLAR := preload("res://systems/combat/fire_pillar.gdshader")
const SCALES := preload("res://systems/combat/dust_coat.gdshader")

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


## The upper half of a slab, to be thrown: it turns about its middle.
static func slab_piece(n: int) -> ArrayMesh:
	return _once("slab_piece%d" % (n % 5), func():
		var st := SurfaceTool.new()
		st.append_from(slab(n), 0, Transform3D(Basis.from_scale(Vector3(0.80, 0.45, 1.5)), Vector3(0, -0.36, 0)))
		return st.commit())


static func slab_mat() -> Material:
	return _once("slab_mat", func(): return Look.toon(Color.WHITE, {"surface": "stone", "vertex_color": true}))


## The gold a rune stone's sign lights up with (goal_props.gd `rune0-4`).
static func rune_mat() -> Material:
	return _once("rune_mat", func(): return Look.toon(Color("#ffdf9a"), {"surface": "none", "emission": Color("#ffcf6a"), "emission_k": 1.1}))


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


## A low heap of broken turf, about a metre across: what a snake under the ground pushes up. n picks one of three.
static func clods(n: int) -> ArrayMesh:
	return _once("clods%d" % n, func():
		var rng := RandomNumberGenerator.new()
		rng.seed = 77 + n * 13
		var st := _flat()
		for i in 11:
			var a := i * 2.4 + rng.randf() * 0.6
			var d := 0.50 * sqrt(i / 11.0)
			var r := rng.randf_range(0.13, 0.25) * (1.25 - d)
			var at := Vector3(sin(a) * d, 0.24 * (1.0 - d * 1.5) + r * 0.2, cos(a) * d)
			var soil := Color("6b4a33").lerp(Color("49311f"), rng.randf())
			var ring: Array[Vector3] = []
			for k in 5:
				var b := TAU * k / 5.0 + rng.randf() * 0.5
				ring.append(at + Vector3(sin(b) * r, rng.randf_range(-0.3, 0.3) * r, cos(b) * r) * rng.randf_range(0.8, 1.15))
			var top := at + Vector3(rng.randf_range(-0.3, 0.3) * r, r * 0.85, rng.randf_range(-0.3, 0.3) * r)
			var low := at - Vector3(0, r * 0.8, 0)
			for k in 5:
				var turf := Color("6f8a3c") if i % 4 == 1 and k < 3 else soil.lightened(0.10 * (k % 3))
				_tri(st, ring[k], top, ring[(k + 1) % 5], turf)
				_tri(st, ring[(k + 1) % 5], low, ring[k], soil.darkened(0.2))
		st.generate_normals()
		return st.commit())


static func clod_mat() -> Material:
	return _once("clod_mat", func(): return Look.toon(Color.WHITE, {"surface": "earth", "vertex_color": true}))


# ---- what the page guardians have ---------------------------------------------------------------------------------------

## A thick altar candle, 1.95 m to the wick, in a pool of its own wax: drips run down it, the top glows from inside.
static func candle() -> ArrayMesh:
	return _once("candle", func():
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var st := _flat()
		var wax := Color("fbeed0").srgb_to_linear()
		const N := 12
		# the profile from the pool up; the rim is uneven
		var prof := [[0.62, 0.0], [0.56, 0.07], [0.36, 0.13], [0.30, 0.30], [0.285, 1.2], [0.27, 1.70], [0.25, 1.80]]
		for j in prof.size() - 1:
			for i in N:
				var pt := func(k: int, m: int) -> Vector3:
					var a := TAU * (k % N) / N
					var w: float = prof[m][0] * (1.0 + (0.10 * sin(a * 3.0 + 1.0) if m < 2 else 0.03 * sin(a * 5.0 + m)))
					var y: float = prof[m][1] + (0.07 * sin(a * 2.0 + 0.6) if m >= 5 else 0.0)
					return Vector3(sin(a) * w, y, cos(a) * w)
				var warm := wax.lerp(Color("ffb867").srgb_to_linear(), clampf((prof[j][1] - 1.0) * 0.9, 0.0, 0.75))
				_quad(st, pt.call(i, j), pt.call(i, j + 1), pt.call(i + 1, j + 1), pt.call(i + 1, j), warm.darkened(0.05 * (i % 2)))
		for i in N:
			var a := TAU * i / N
			var b := TAU * (i + 1) / N
			_tri(st, Vector3(sin(a) * 0.25, 1.80 + 0.07 * sin(a * 2.0 + 0.6), cos(a) * 0.25), Vector3(0, 1.74, 0),
				Vector3(sin(b) * 0.25, 1.80 + 0.07 * sin(b * 2.0 + 0.6), cos(b) * 0.25), Color("ffd08a").srgb_to_linear())
		for i in 7:      # drips
			var a := i * 0.95 + rng.randf() * 0.4
			var o := Vector3(sin(a), 0, cos(a))
			var side := Vector3(o.z, 0, -o.x) * rng.randf_range(0.035, 0.06)
			var y0 := 1.80
			var y1 := rng.randf_range(0.45, 1.35)
			var p0 := o * 0.262
			var p1 := o * 0.30
			_quad(st, p0 - side + Vector3.UP * y0, p1 + Vector3.UP * (y0 - 0.05), p1 * 1.08 + Vector3.UP * (y1 + 0.08), p0 * 1.08 - side + Vector3.UP * y1, wax.lightened(0.12))
			_quad(st, p1 + Vector3.UP * (y0 - 0.05), p0 + side + Vector3.UP * y0, p0 * 1.08 + side + Vector3.UP * y1, p1 * 1.08 + Vector3.UP * (y1 + 0.08), wax.darkened(0.04))
			_tri(st, p0 * 1.08 - side + Vector3.UP * y1, p1 * 1.12 + Vector3.UP * (y1 + 0.03), p0 * 1.08 + side + Vector3.UP * y1, wax)
		for i in 4:      # the wick
			var a := TAU * i / 4.0
			var b := TAU * (i + 1) / 4.0
			_quad(st, Vector3(sin(a) * 0.022, 1.74, cos(a) * 0.022), Vector3(sin(a) * 0.016 + 0.02, 1.95, cos(a) * 0.016),
				Vector3(sin(b) * 0.016 + 0.02, 1.95, cos(b) * 0.016), Vector3(sin(b) * 0.022, 1.74, cos(b) * 0.022), Color("3a2a22"))
		st.generate_normals()
		return st.commit())


## The candle's wax lets its own light through.
static func candle_mat() -> Material:
	return _once("candle_mat", func(): return Look.toon(Color.WHITE, {"surface": "none", "vertex_color": true, "emission": Color("ffa552"), "emission_k": 0.20,
		"look": {"wrap": 0.6, "rim": 0.3}}))


static func wax_mat() -> Material:
	return _once("wax_mat", func(): return Look.toon(Color.WHITE, {"surface": "none", "vertex_color": true, "look": {"wrap": 0.6, "rim": 0.3}}))


## A water-lily leaf about 2.6 m across with its slit, pale veins and a turned-up reddish rim; every third one carries a
## flower.
static func lily(n: int) -> ArrayMesh:
	return _once("lily%d" % (n % 3), func():
		var rng := RandomNumberGenerator.new()
		rng.seed = 21 + n
		var st := _flat()
		const SEG := 27
		var green := Color("2f7d48").lerp(Color("4f9440"), 0.35 * (n % 3)).srgb_to_linear()
		var vein := Color("9cc86a").srgb_to_linear()
		var red := Color("a8485a").srgb_to_linear()
		var rim: Array = []
		for i in SEG + 1:
			var a := 0.20 + (TAU - 0.40) * i / SEG
			var o := Vector3(sin(a), 0, cos(a))
			var r := 1.28 + 0.05 * sin(a * 4.0 + n)
			rim.append([o * 0.12, o * r * 0.55 + Vector3.UP * 0.02, o * r * 0.90 + Vector3.UP * 0.05, o * r + Vector3.UP * (0.20 + 0.05 * sin(a * 3.0 + n))])
		for i in SEG:
			var tone := vein if i % 3 == 1 else green.darkened(0.10 * (i % 2))
			for j in 3:
				if i % 3 == 1:          # a vein narrows from the middle outwards, the blade closes over it
					var m0: Vector3 = (rim[i][j] as Vector3).lerp(rim[i + 1][j], 0.34 + 0.05 * j)
					var m1: Vector3 = (rim[i][j] as Vector3).lerp(rim[i + 1][j], 0.66 - 0.05 * j)
					var n0: Vector3 = (rim[i][j + 1] as Vector3).lerp(rim[i + 1][j + 1], 0.39 + 0.05 * j)
					var n1: Vector3 = (rim[i][j + 1] as Vector3).lerp(rim[i + 1][j + 1], 0.61 - 0.05 * j)
					_both(st, rim[i][j], rim[i][j + 1], n0, m0, green)
					_both(st, m0, n0, n1, m1, tone if j < 2 else tone.lerp(red, 0.4))
					_both(st, m1, n1, rim[i + 1][j + 1], rim[i + 1][j], green)
				else:
					_both(st, rim[i][j], rim[i][j + 1], rim[i + 1][j + 1], rim[i + 1][j], tone if j < 2 else tone.lerp(red, 0.55))
		if n % 3 == 1:
			for ring in 3:
				for i in 9 - ring:
					var a := TAU * i / (9 - ring) + ring * 0.4
					var o := Vector3(sin(a), 0, cos(a))
					var side := Vector3(o.z, 0, -o.x) * 0.11
					var at := Vector3(0.42, 0.07, -0.34)
					var tip := at + o * (0.44 - 0.10 * ring) + Vector3.UP * (0.15 + 0.16 * ring)
					var mid := at + o * (0.25 - 0.06 * ring) + Vector3.UP * (0.04 + 0.07 * ring)
					_both(st, at, mid - side, tip, mid + side, Color("ffe3ee").lerp(Color("ec7fa6"), 0.3 * (2 - ring) + rng.randf() * 0.1).srgb_to_linear())
		st.generate_normals()
		return st.commit())


# ---- what the named five have ---------------------------------------------------------------------------------------------

static func _both(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_quad(st, a, b, c, d, col)
	_quad(st, d, c, b, a, col.darkened(0.12))


## A flight feather of 1.1 m, quill to +z: that end arrives first.
static func feather() -> ArrayMesh:
	return _once("feather", func():
		var st := _flat()
		var ink := Color("2e2646")
		var sheen := Color("7a62c8")
		var wide := func(u: float) -> float: return 0.17 * sqrt(sin(PI * clampf(u * 0.90 + 0.07, 0.0, 1.0)))
		for s in [-1.0, 1.0]:
			for i in 9:
				var u := i / 9.0
				var v := (i + 1) / 9.0
				var nick := 0.45 if i == (3 if s > 0.0 else 6) else 1.0
				var za := lerpf(-0.60, 0.24, u)
				var zb := lerpf(-0.60, 0.24, v)
				_both(st, Vector3(0, 0, za), Vector3(s * wide.call(u), 0.035, za - 0.09), Vector3(s * wide.call(v) * nick, 0.035, zb - 0.09),
					Vector3(0, 0, zb), ink.lerp(sheen, 0.75 - 0.6 * u if i % 2 else 0.35 - 0.3 * u))
		for k in 2:
			var w := Vector3(0.011, 0, 0) if k == 0 else Vector3(0, 0.011, 0)
			_both(st, Vector3(0, 0, -0.62) - w * 0.2, Vector3(0, 0, -0.62) + w * 0.2, Vector3(0, 0, 0.50) + w * 1.5, Vector3(0, 0, 0.50) - w * 1.5, Color("d9cdf2"))
		st.generate_normals()
		return st.commit())


static func feather_mat() -> Material:
	return _once("feather_mat", func(): return Look.toon(Color.WHITE, {"surface": "none", "vertex_color": true, "emission": Color("#5b3fb4"), "emission_k": 0.5}))


## Cushions of moss on whatever looks up on a body's back, in its rest pose: sampled once from the model itself, so they sit
## on the stone. UV.x = 0 at the foot of a cushion .. 1 on its crown, UV.y = 1 on the small flowers.
static func moss(body: Node3D) -> ArrayMesh:
	return _once("moss", func(): return _moss(body))


static func _moss(body: Node3D) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	var found: Array = []            # [at, normal]
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if mi.skin == null or sk == null or mi.mesh == null:
			continue
		var to := Transform3D()
		var n: Node3D = sk
		while n != null and n != body:
			to = n.transform * to
			n = n.get_parent_node_3d()
		var rest: Array[Transform3D] = []
		for k in mi.skin.get_bind_count():
			var b := mi.skin.get_bind_bone(k)
			if b < 0:
				b = sk.find_bone(mi.skin.get_bind_name(k))
			rest.append(to * sk.get_bone_global_rest(b) * mi.skin.get_bind_pose(k) if b >= 0 and sk.get_bone_name(b) == "Body" else Transform3D(Basis.IDENTITY * 0.0, Vector3.INF))
		for s in mi.mesh.get_surface_count():
			_upward(mi.mesh.surface_get_arrays(s), rest, rng, found)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var set: Array[Vector3] = []
	for f in found:
		if set.size() >= 44:
			break
		var near := false
		for q in set:
			near = near or q.distance_squared_to(f[0]) < 0.045
		if not near:
			set.append(f[0])
			_cushion(st, f[0], f[1], rng)
	return st.commit()


## Area-weighted places on the faces that look up, in random order.
static func _upward(a: Array, rest: Array[Transform3D], rng: RandomNumberGenerator, out: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones = a[Mesh.ARRAY_BONES]
	var w = a[Mesh.ARRAY_WEIGHTS]
	var idx = a[Mesh.ARRAY_INDEX]
	if v.is_empty() or bones == null or w == null:
		return
	var per: int = bones.size() / v.size()
	var at := PackedVector3Array()
	at.resize(v.size())
	for i in v.size():
		var best := 0
		for k in per:
			if w[i * per + k] > w[i * per + best]:
				best = k
		var m: Transform3D = rest[clampi(bones[i * per + best], 0, rest.size() - 1)]
		at[i] = m * v[i] if m.origin.is_finite() else Vector3.INF
	var n: int = idx.size() if idx != null else v.size()
	var got: Array = []
	for i in range(0, n - 2, 3):
		var p: Vector3 = at[idx[i] if idx != null else i]
		var q: Vector3 = at[idx[i + 1] if idx != null else i + 1]
		var r: Vector3 = at[idx[i + 2] if idx != null else i + 2]
		if not (p.is_finite() and q.is_finite() and r.is_finite()):
			continue
		var x := (r - p).cross(q - p)          # clockwise faces look towards the viewer
		var area := x.length() * 0.5
		if area < 1e-5 or x.y / (area * 2.0) < 0.35:
			continue
		var many := area / 0.012
		for k in int(many) + (1 if rng.randf() < many - int(many) else 0):
			var s := sqrt(rng.randf())
			var t := rng.randf()
			got.append([p * (1.0 - s) + q * (s * (1.0 - t)) + r * (s * t), x / (area * 2.0)])
	for i in range(got.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = got[i]
		got[i] = got[j]
		got[j] = tmp
	out.append_array(got)


static func _cushion(st: SurfaceTool, at: Vector3, n: Vector3, rng: RandomNumberGenerator) -> void:
	var u := n.lerp(Vector3.UP, 0.4).normalized()
	var x := u.cross(Vector3.FORWARD if absf(u.y) > 0.4 else Vector3.UP).normalized()
	var z := x.cross(u)
	var r := rng.randf_range(0.13, 0.27)
	var tone: Color = [Color("4c7a37"), Color("6b9a45"), Color("88ae52"), Color("5d8a52")][rng.randi() % 4]
	var turn := rng.randf() * TAU
	var rings := [[1.0, -0.05, 0.0], [0.86, 0.30, 0.45], [0.48, 0.52, 0.85]]
	var pts: Array = []
	for j in 3:
		var ring: Array = []
		for i in 8:
			var a := turn + TAU * i / 8.0
			var d := x * cos(a) + z * sin(a)
			var k: float = rings[j][0] * r * rng.randf_range(0.86, 1.12)
			ring.append([at + d * k + u * (rings[j][1] * r), (d * (1.0 - rings[j][2] * 0.8) + u * (0.25 + rings[j][2])).normalized(), rings[j][2]])
		pts.append(ring)
	var top := [at + u * r * 0.60, u, 1.0]
	var put := func(q: Array):
		st.set_color(tone.darkened(0.30 * (1.0 - q[2])).srgb_to_linear())
		st.set_uv(Vector2(q[2], 0.0))
		st.set_normal(q[1])
		st.add_vertex(q[0])
	for i in 8:
		var k := (i + 1) % 8
		for j in 2:
			for q in [pts[j][i], pts[j + 1][i], pts[j + 1][k], pts[j][i], pts[j + 1][k], pts[j][k]]:
				put.call(q)
		for q in [pts[2][i], top, pts[2][k]]:
			put.call(q)
	# a few strands hang where the stone falls away
	if n.y < 0.75:
		for i in 3:
			var d := Vector3(n.x, 0, n.z).normalized().rotated(Vector3.UP, (i - 1) * 0.5)
			var foot := at + d * r * 0.9
			var side := d.cross(Vector3.UP) * 0.022
			var low := foot + d * 0.05 + Vector3.DOWN * rng.randf_range(0.18, 0.42)
			for q in [[foot - side, d, 0.4], [low, d, 0.1], [foot + side, d, 0.4]]:
				put.call(q)
	if rng.randf() < 0.55:
		for i in rng.randi_range(1, 3):
			var c: Vector3 = at + u * r * 0.62 + (x * rng.randf_range(-0.5, 0.5) + z * rng.randf_range(-0.5, 0.5)) * r
			var col := (Color("fff4d2") if rng.randf() < 0.7 else Color("ffd45e")).srgb_to_linear()
			for k in 5:
				var a := TAU * k / 5.0
				var b := a + TAU / 7.0
				for q in [c, c + (x * cos(a) + z * sin(a)) * 0.034 + u * 0.010, c + (x * cos(b) + z * sin(b)) * 0.034 + u * 0.010]:
					st.set_color(col)
					st.set_uv(Vector2(1.0, 1.0))
					st.set_normal(u)
					st.add_vertex(q)


static func moss_mat() -> ShaderMaterial:
	return _once("moss_mat", func():
		var m := ShaderMaterial.new()
		m.shader = MOSS
		m.set_shader_parameter("look_noise", Look.noise())
		m.set_shader_parameter("look_trans", 0.35)
		return m)


## Moth scales that glint on a body of radius 1 and height 1, foot at the origin (scale it to the foe).
static func scales() -> ArrayMesh:
	return _once("scales", func():
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 26:
			var y := 0.10 + 0.92 * (i + 0.5) / 26.0
			var a := i * 2.4
			var r := 1.12 - 0.35 * absf(y - 0.5)
			for c in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				st.set_uv(c)
				st.set_uv2(Vector2(fmod(i * 0.618, 1.0), 0.13 + 0.12 * fmod(i * 0.37, 1.0)))
				st.add_vertex(Vector3(sin(a) * r, y, cos(a) * r))
		return st.commit())


static func scales_mat() -> ShaderMaterial:
	return _once("scales_mat", func():
		var m := ShaderMaterial.new()
		m.shader = SCALES
		return m)


## An open drum of radius and height 1 in `rows` rows: UV.x round, UV.y up.
static func drum(rows: int) -> ArrayMesh:
	return _once("drum%d" % rows, func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in rows + 1:
			for i in 57:
				var a := TAU * i / 56.0
				st.set_uv(Vector2(i / 56.0, float(j) / rows))
				st.set_normal(Vector3(sin(a), 0, cos(a)))
				st.add_vertex(Vector3(sin(a), float(j) / rows, cos(a)))
		for j in rows:
			for i in 56:
				var k := j * 57 + i
				for q in [k, k + 57, k + 1, k + 1, k + 57, k + 58]:
					st.add_index(q)
		return st.commit())


## The same drum as a pillar of fire.
static func pillar_mat() -> ShaderMaterial:
	return _once("pillar_mat", func():
		var m := ShaderMaterial.new()
		m.shader = PILLAR
		m.set_shader_parameter("look_noise", Look.noise())
		return m)


static func curtain_mat() -> ShaderMaterial:
	return _once("curtain_mat", func():
		var m := ShaderMaterial.new()
		m.shader = CURTAIN
		m.set_shader_parameter("look_noise", Look.noise())
		return m)
