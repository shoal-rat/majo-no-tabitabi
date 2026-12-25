extends RefCounted
## Shared pieces for the open country's props (wilds, collect): glow materials, the gem star and heart meshes, small
## primitives baked into one ArrayMesh, the sculpted LOD props of the web (models/sculpt/*.glb: chest_pack,
## briar_thicket, rubble_heap, with the web's per-material looks), the pack chest with its hinged lid, flames.
## Port of the web's props/shapes.js gemStar, pickups.js heart, errands-props.js sculptedProp, wilds-puzzles.js
## sculptChest / flame. Everything is static; nothing here touches G except the quality tier for LOD distances.

static var _glow_shaders: Dictionary = {}


## web glow(): an unlit colour × k (HDR, so bloom takes it). o: back (draw the back faces: a halo shell),
## alpha (transparent), add (additive), both (no culling), fog (default false).
static func glow(col: Color, k := 1.0, o := {}) -> ShaderMaterial:
	var key := "%s%s%s%s" % [o.get("back", false), o.has("alpha"), o.get("add", false), o.get("both", false)]
	var sh: Shader = _glow_shaders.get(key)
	if sh == null:
		var modes := ["unshaded", "fog_disabled", "shadows_disabled"]
		modes.append("cull_disabled" if o.get("both", false) else ("cull_front" if o.get("back", false) else "cull_back"))
		if o.get("add", false):
			modes.append("blend_add")
		if o.has("alpha") or o.get("add", false):
			modes.append("depth_draw_never")
		var code := "shader_type spatial;\nrender_mode %s;\nuniform vec4 col : source_color = vec4(1.0);\nuniform float k = 1.0;\n" % ", ".join(modes)
		code += "void fragment() {\n\tALBEDO = col.rgb * k;\n"
		if o.has("alpha") or o.get("add", false):
			code += "\tALPHA = col.a;\n"
		code += "}\n"
		sh = Shader.new()
		sh.code = code
		_glow_shaders[key] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	var c := col
	if o.has("alpha"):
		c.a = float(o.alpha)
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("k", k)
	return m


## web glowDynamic setGlow(v): change a glow material's strength.
static func set_glow(m: Material, k: float) -> void:
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("k", k)


## web gemStar(r0, r1, depth, mat) layered: [[outer r, inner r, apex depth, material], ...] → one mesh, a surface each.
## Five points in the XY plane, one apex in front (+z) and one behind; flat facets.
static func gem_star_mesh(layers: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for L in layers:
		var r0: float = L[0]
		var r1: float = L[1]
		var dz: float = L[2]
		var rim: Array[Vector3] = []
		for i in 10:
			var a := float(i) / 10.0 * TAU + PI / 2.0
			var r := r0 if i % 2 == 0 else r1
			rim.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 10:
			var a := rim[i]
			var b := rim[(i + 1) % 10]
			_tri(st, Vector3(0, 0, dz), a, b, Vector3.ZERO)
			_tri(st, Vector3(0, 0, -dz), b, a, Vector3.ZERO)
		st.set_material(L[3])
		st.commit(mesh)
	return mesh


## One flat triangle facing away from `inside` (Godot fronts are clockwise).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var n := (b - a).cross(c - a)
	var out := (a + b + c) / 3.0 - inside
	if n.dot(out) > 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = -n.normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


## The puffy heart of the heart pickup (web heartShape + extrude): a body and a larger glowing back shell.
static func heart_mesh(k: float, depth: float, body: Material, shell: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for pass_i in 2:
		var kk := k if pass_i == 0 else k * 1.175
		var dd := depth if pass_i == 0 else depth * 1.12
		var pts := PackedVector2Array()
		var segs := [[Vector2(0, -0.9), Vector2(0.35, -0.55), Vector2(1.0, -0.2), Vector2(0.95, 0.3)],
			[Vector2(0.95, 0.3), Vector2(0.9, 0.8), Vector2(0.25, 0.9), Vector2(0, 0.45)],
			[Vector2(0, 0.45), Vector2(-0.25, 0.9), Vector2(-0.9, 0.8), Vector2(-0.95, 0.3)],
			[Vector2(-0.95, 0.3), Vector2(-1.0, -0.2), Vector2(-0.35, -0.55), Vector2(0, -0.9)]]
		for s in segs:
			for j in 8:
				var t := float(j) / 8.0
				var u := 1.0 - t
				var p: Vector2 = s[0] * u * u * u + s[1] * 3.0 * u * u * t + s[2] * 3.0 * u * t * t + s[3] * t * t * t
				pts.append(p * kk)
		var tris := Geometry2D.triangulate_polygon(pts)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var h := dd * 0.5
		for i in range(0, tris.size(), 3):
			var a := pts[tris[i]]
			var b := pts[tris[i + 1]]
			var c := pts[tris[i + 2]]
			_tri(st, Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(c.x, c.y, h), Vector3(a.x, a.y, -1.0))
			_tri(st, Vector3(a.x, a.y, -h), Vector3(b.x, b.y, -h), Vector3(c.x, c.y, -h), Vector3(a.x, a.y, 1.0))
		for i in pts.size():
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			var mid := (a + b) * 0.5
			var inside := Vector3(mid.x * 0.5, mid.y * 0.5, 0.0)
			_tri(st, Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(b.x, b.y, -h), inside)
			_tri(st, Vector3(a.x, a.y, h), Vector3(b.x, b.y, -h), Vector3(a.x, a.y, -h), inside)
		st.set_material(body if pass_i == 0 else shell)
		st.commit(mesh)
	return mesh


## Bake a primitive mesh into `mesh` as one more surface (xform applied).
static func add_prim(mesh: ArrayMesh, prim: PrimitiveMesh, mat: Material, xform := Transform3D()) -> void:
	var arr := prim.get_mesh_arrays()
	if xform != Transform3D():
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in v.size():
			v[i] = xform * v[i]
			n[i] = (xform.basis * n[i]).normalized()
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TANGENT] = null
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


static func add_sphere(mesh: ArrayMesh, r: float, mat: Material, at := Vector3.ZERO, rings := 8, segs := 12) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.rings = rings
	s.radial_segments = segs
	add_prim(mesh, s, mat, Transform3D(Basis(), at))


static func cyl(rt: float, rb: float, h: float, segs := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


static func mesh_node(mesh: Mesh, at := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The merged AABB of every mesh under node, in node space.
static func node_aabb(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[node, Transform3D()]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var n: Node = e[0]
		var x: Transform3D = e[1]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var b := x * (n as MeshInstance3D).mesh.get_aabb()
			out = b if first else out.merge(b)
			first = false
		for c in n.get_children():
			if c is Node3D:
				stack.append([c, x * (c as Node3D).transform])
	return out


## Multiply the toon albedo of every mesh under node (web item tint).
static func tint(node: Node, col: Color, variants: Dictionary) -> void:
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for c in meshes:
		var mi := c as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var m := mi.get_active_material(s)
			if m is ShaderMaterial and not variants.has(m):
				var mm := (m as ShaderMaterial).duplicate() as ShaderMaterial
				var a = mm.get_shader_parameter("albedo")
				if a is Color:
					mm.set_shader_parameter("albedo", (a as Color) * col)
				variants[m] = mm
			if variants.has(m):
				mi.set_surface_override_material(s, variants[m])


## web pickups.js proceduralFood: a small built look for foods without a model.
static func procedural_food(item: String) -> Node3D:
	var g := Node3D.new()
	var mesh := ArrayMesh.new()
	match item:
		"carrot":
			var c := cyl(0.068, 0.004, 0.34, 10)
			add_prim(mesh, c, Look.toon(Color("#f08a24"), {"surface": "none", "look": {"spec": 0.2, "specPower": 30.0}}))
			for i in 3:
				var l := cyl(0.0, 0.03, 0.16, 5)
				add_prim(mesh, l, Look.toon(Color("#5fae48")), Transform3D(Basis(Vector3.BACK, (i - 1) * 0.4), Vector3(0, 0.24, 0)))
		"berry":
			for p in [Vector3.ZERO, Vector3(0.07, 0.03, 0.04), Vector3(-0.06, 0.02, 0.05), Vector3(0.01, 0.08, -0.03)]:
				add_sphere(mesh, 0.07, Look.toon(Color("#c8234a")), p, 6, 8)
			add_prim(mesh, cyl(0.0, 0.03, 0.08, 5), Look.toon(Color("#5fae48")), Transform3D(Basis(), Vector3(0, 0.15, 0)))
		"sun_tea":
			add_prim(mesh, cyl(0.11, 0.08, 0.16, 12), Look.toon(Color("#f3ead2")))
			add_prim(mesh, cyl(0.095, 0.095, 0.02, 12), glow(Color("#ffc35a"), 1.6), Transform3D(Basis(), Vector3(0, 0.075, 0)))
		"moon_mochi":
			add_prim(mesh, _sphere(0.15), Look.toon(Color("#fbf6ec")), Transform3D(Basis().scaled(Vector3(1, 0.7, 1)), Vector3.ZERO))
			add_sphere(mesh, 0.05, glow(Color("#ffe39a"), 1.6), Vector3(0, 0.1, 0.06), 4, 6)
		"glowshroom":
			add_prim(mesh, cyl(0.035, 0.05, 0.18, 6), Look.toon(Color("#dfe9ff")), Transform3D(Basis(), Vector3(0, -0.04, 0)))
			add_prim(mesh, _sphere(0.14), glow(Color("#7af0ff"), 1.8), Transform3D(Basis().scaled(Vector3(1, 0.55, 1)), Vector3(0, 0.07, 0)))
		"sunseed":
			for i in 5:
				add_prim(mesh, _sphere(0.05), Look.toon(Color("#3b2a1a") if i % 2 else Color("#6a5236")),
					Transform3D(Basis().scaled(Vector3(0.6, 1, 0.6)), Vector3((i - 2) * 0.06, 0, (i % 2) * 0.05)))
		_:
			add_sphere(mesh, 0.13, Look.toon(Color("#ffd27a")))
	g.add_child(mesh_node(mesh))
	return g


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.rings = 6
	s.radial_segments = 10
	return s


# ---- sculpted props (web errands-props.js sculptedProp) ----------------------------------------------------------------

static var _sculpt_cache: Dictionary = {}


## web lodPlan(k): [[lod, from metres], ...] by quality tier.
static func lod_plan(k := 1.0) -> Array:
	var q := str(G.quality.get("name", "high")) if G.quality is Dictionary else "high"
	if q == "low":
		return [[1, 0.0], [2, 24.0 * k]]
	if q == "med":
		return [[0, 0.0], [1, 14.0 * k], [2, 42.0 * k]]
	return [[0, 0.0], [1, 22.0 * k], [2, 64.0 * k]]


## A sculpted prop (models/sculpt/<file>.glb, LOD0..2 nodes): its levels switched by visibility ranges, each surface
## given mats[material name] (or mats["*"]). null when the GLB is missing. far: where the last level ends.
static func sculpted(file: String, mats: Dictionary, k := 1.0, far := 220.0, shadow := true) -> Node3D:
	var path := "res://assets/web/models/sculpt/%s.glb" % file
	var ps: PackedScene = _sculpt_cache.get(path)
	if ps == null:
		if not ResourceLoader.exists(path):
			return null
		ps = load(path)
		_sculpt_cache[path] = ps
	var src: Node = ps.instantiate()
	var root := Node3D.new()
	root.name = file
	var plan := lod_plan(k)
	for i in plan.size():
		var lv: int = plan[i][0]
		var from: float = plan[i][1]
		var to: float = plan[i + 1][1] if i + 1 < plan.size() else far
		var n := src.find_child("%s_LOD%d" % [file, lv], true, false)
		if not (n is MeshInstance3D):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = (n as MeshInstance3D).mesh
		mi.visibility_range_begin = from
		mi.visibility_range_end = to
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(s)
			var nm := sm.resource_name if sm else ""
			var m = mats.get(nm, mats.get("*"))
			if m:
				mi.set_surface_override_material(s, m)
		root.add_child(mi)
	src.free()
	return root if root.get_child_count() > 0 else null


## web propMat: a toon material that lets the sculpt's own vertex colours through (they are its colour, not a shade on
## it), tinted when a tint is given.
static func prop_mat(surface: String, look := {}, tint := Color.WHITE, double := false) -> ShaderMaterial:
	var m := Look.toon(tint, {"vertex_color": true, "surface": surface, "look": look})
	if double:   # web side: DoubleSide (briar leaves); the toon shader with culling off, as look.gd builds it for rows
		if _toon_double == null:
			_toon_double = Shader.new()
			_toon_double.code = m.shader.code.replace("render_mode diffuse_lambert,", "render_mode cull_disabled, diffuse_lambert,")
		m.shader = _toon_double
	return m


static var _toon_double: Shader


# ---- the pack chest (web wilds-puzzles.js sculptChest) ---------------------------------------------------------------

class Chest:
	extends RefCounted
	var group: Node3D
	var hinge: Node3D
	var inner_mat: ShaderMaterial
	var opened := false
	var v := -1.0
	var want := 0.0

	func open(instant := false) -> void:
		opened = true
		want = 1.0
		if instant:
			_apply(1.0)

	func close(instant := false) -> void:
		opened = false
		want = 0.0
		if instant:
			_apply(0.0)

	## the lid swings over ~.25 s
	func tick(dt: float) -> void:
		if v != want:
			_apply(minf(want, v + dt * 4.0) if want > v else maxf(want, v - dt * 4.0))

	func _apply(x: float) -> void:
		v = x
		if hinge:
			hinge.rotation.x = -1.9 * v
		set_glow(inner_mat, 0.05 + v)

	static func set_glow(m: Material, k: float) -> void:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("k", k)


static var _chest_mats: Dictionary = {}


static func chest() -> Chest:
	var h := Chest.new()
	if _chest_mats.is_empty():
		_chest_mats = {"ChestWood_wood": prop_mat("wood", {"detail": 0.35, "rim": 0.3}),
			"ChestIron_metal": prop_mat("metal", {"spec": 0.6, "specPower": 44.0, "rim": 0.45})}
	var g := Node3D.new()
	g.name = "chest"
	var body := sculpted("chest_pack", _chest_mats, 0.5)
	var lid := sculpted("chest_pack_lid", _chest_mats, 0.5)
	h.hinge = Node3D.new()
	if body and lid:
		g.add_child(body)
		h.hinge.position = Vector3(0, 0.54, -0.31)
		h.hinge.add_child(lid)
	else:
		# the old primitive chest (sculpt missing)
		var m := ArrayMesh.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(0.9, 0.55, 0.6)
		add_prim(m, bx, Look.toon(Color("#7a5232")), Transform3D(Basis(), Vector3(0, 0.28, 0)))
		g.add_child(mesh_node(m))
		var lm := ArrayMesh.new()
		var lb := BoxMesh.new()
		lb.size = Vector3(0.92, 0.18, 0.62)
		add_prim(lm, lb, Look.toon(Color("#8a6040")), Transform3D(Basis(), Vector3(0, 0.09, 0.31)))
		h.hinge.position = Vector3(0, 0.55, -0.31)
		h.hinge.add_child(mesh_node(lm))
	g.add_child(h.hinge)
	h.inner_mat = glow(Color("#ffd27a"), 1.5)
	var im := ArrayMesh.new()
	var ib := BoxMesh.new()
	ib.size = Vector3(0.88, 0.02, 0.5)
	add_prim(im, ib, h.inner_mat, Transform3D(Basis(), Vector3(0, 0.49, 0)))
	g.add_child(mesh_node(im, Vector3.ZERO, false))
	h.group = g
	h._apply(0.0)
	return h


# ---- flames (web wilds-puzzles.js flame()) ---------------------------------------------------------------------------

class Flame:
	extends Node3D
	var outer: MeshInstance3D
	var inner: MeshInstance3D

	func tick(t: float) -> void:
		outer.scale = Vector3(1.0 + 0.1 * sin(t * 13.0), 1.0 + 0.18 * sin(t * 9.3) + 0.08 * sin(t * 21.0), 1.0 + 0.1 * cos(t * 11.0))
		inner.scale = Vector3(1.0, 1.0 + 0.2 * sin(t * 15.7), 1.0)
		rotation.y = t * 1.4


static func flame(scale := 1.0) -> Flame:
	var f := Flame.new()
	f.name = "flame"
	var om := ArrayMesh.new()
	add_prim(om, cyl(0.0, 0.55 * scale, 1.5 * scale, 9), glow(Color("#ff7a2a"), 1.6, {"alpha": 0.85}), Transform3D(Basis(), Vector3(0, 0.75 * scale, 0)))
	f.outer = mesh_node(om, Vector3.ZERO, false)
	var inm := ArrayMesh.new()
	add_prim(inm, cyl(0.0, 0.3 * scale, 1.0 * scale, 8), glow(Color("#ffd27a"), 2.0, {"alpha": 0.9}), Transform3D(Basis(), Vector3(0, 0.5 * scale, 0)))
	f.inner = mesh_node(inm, Vector3.ZERO, false)
	f.add_child(f.outer)
	f.add_child(f.inner)
	return f


## A solid round collider on the world layer (spells burst on it, she stands on it): r, y0..y1 around pos.
static func collider(parent: Node3D, pos: Vector3, r: float, y0: float, y1: float, tag := "") -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = "col_" + tag
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = maxf(0.1, y1 - y0)
	cs.shape = sh
	b.add_child(cs)
	parent.add_child(b)
	b.global_position = Vector3(pos.x, (y0 + y1) * 0.5, pos.z)
	return b
