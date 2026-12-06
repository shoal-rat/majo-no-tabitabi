extends RefCounted
## Ice floes on water (web src/elements/floes.js): ice on open water freezes a floe she can stand on (r 1.5–10 m,
## platform r × .86, top .3 m above the water), it bobs ±4 cm, melts 4 × faster near fire, shrinks over the last 30 %
## of its life, ≤ 24 at once.

const MAX := 24
const TOP := 0.3

var E
var floes: Array = []
var _mat: StandardMaterial3D


func _init(elements) -> void:
	E = elements


func _water_y(x: float, z: float) -> float:
	var W = G.sys("world")
	if W == null:
		return -INF
	return W.water_level_at(x, z)


## freeze a floe on open water at (x, z); null when (x, z) is not deep enough water
func freeze(x: float, z: float, r := 4.0, duration := 30.0):
	var W = G.sys("world")
	if W == null:
		return null
	var wy := _water_y(x, z)
	if wy == -INF or not (W.height_at(x, z) < wy - 0.3):
		return null
	r = clampf(r, 1.5, 10.0)
	var root := Node3D.new()
	root.name = "floe"
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(r)
	mi.material_override = _material()
	root.add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r * 0.86
	cyl.height = 0.85
	cs.shape = cyl
	cs.position.y = TOP - 0.425
	body.add_child(cs)
	root.add_child(body)
	root.position = Vector3(x, wy, z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3.ONE * 0.2
	var parent: Node = G.world_root if G.world_root else E
	parent.add_child(root)
	var f := {"x": x, "z": z, "r": r, "y": wy, "top": wy + TOP, "duration": duration, "t": 0.0, "node": root, "mesh": mi, "shape": cyl,
		"seed": randf() * 10.0, "dead": false, "k": 1.0, "pr": r * 0.86}
	floes.append(f)
	if floes.size() > MAX:
		_kill(floes[0], true)
	var at := Vector3(x, wy, z)
	E.burst("hit_ice", at)
	var fx = G.sys("fx")
	if fx and fx.has_method("ring"):
		fx.ring(at + Vector3(0, 0.05, 0), {"color": Color("cff4ff"), "radius": r * 1.6, "dur": 0.6})
	E.sfx("freeze", at)
	G.emit("element:reaction", {"type": "freeze", "pos": at, "power": 1.0, "floe": f})
	return f


func at(x: float, z: float) -> Dictionary:
	for f in floes:
		if not f.dead and Vector2(f.x - x, f.z - z).length() < f.pr:
			return f
	return {}


func update(dt: float) -> void:
	var t: float = E.time
	for i in range(floes.size() - 1, -1, -1):
		var f: Dictionary = floes[i]
		if f.dead:
			continue
		var hot: float = E.fire.heat_at(f.x, f.z)
		f.t += dt * (4.0 if hot > 0.0 else 1.0)
		var left: float = 1.0 - f.t / f.duration
		if left <= 0.0:
			_kill(f, true)
			continue
		var grow := smoothstep(0.0, 0.35, f.t)
		f.k = 0.35 + 0.65 * (left / 0.3) if left < 0.3 else 1.0
		var s: float = (0.2 + 0.8 * grow) * f.k
		var m: Node3D = f.mesh
		m.scale = Vector3(s, 0.6 + 0.4 * f.k, s)
		m.position.y = sin(t * 1.3 + f.seed) * 0.04 - (1.0 - f.k) * 0.12
		m.rotation.x = sin(t * 0.9 + f.seed * 2.0) * 0.012
		m.rotation.z = cos(t * 1.1 + f.seed) * 0.012
		var pr: float = f.r * 0.86 * f.k
		if absf(pr - f.pr) > 0.06 * f.r:
			f.pr = pr
			f.shape.radius = pr
			f.top = f.y + TOP - (1.0 - f.k) * 0.12


## melt every floe within r of (x, z) by sec seconds
func melt_near(x: float, z: float, r: float, sec: float) -> int:
	var n := 0
	for f in floes:
		if not f.dead and Vector2(f.x - x, f.z - z).length() < r + f.r:
			f.t += sec
			n += 1
	return n


func _kill(f: Dictionary, splash: bool) -> void:
	if f.dead:
		return
	f.dead = true
	var p: Vector3 = f.node.position
	if is_instance_valid(f.node):
		f.node.queue_free()
	floes.erase(f)
	if splash:
		E.burst("splash", p)
		E.sfx("splash", p)


func clear() -> void:
	for f in floes.duplicate():
		_kill(f, false)


func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.emission_enabled = true
		_mat.emission = Color("3c7fa6")
		_mat.emission_energy_multiplier = 0.9   # web .3 on a Lambert; the client's warm sun bleaches it beige without more
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.albedo_color = Color(1, 1, 1, 0.9)
		# the web's matte Lambert ice with its hex vertex colours (sRGB), not a glossy sky mirror
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.85
		_mat.metallic_specular = 0.2
	return _mat


## a faceted slab: 9-sided top ring, mid ring, bottom ring (web floeGeometry)
func _mesh(r: float) -> ArrayMesh:
	var N := 9
	var rad: Array = []
	var a0 := randf() * TAU
	for i in N:
		rad.append(r * (0.8 + 0.24 * randf()))
	var ring := func(y: float, s: float, jit: float) -> Array:
		var out := []
		for i in N:
			var a := a0 + (float(i) / N) * TAU + (randf() - 0.5) * jit
			out.append(Vector3(cos(a) * rad[i] * s, y + (randf() - 0.5) * 0.05, sin(a) * rad[i] * s))
		return out
	var top: Array = ring.call(TOP, 0.86, 0.12)
	var mid: Array = ring.call(TOP - 0.2, 1.0, 0.1)
	var bot: Array = ring.call(-0.55, 0.72, 0.15)
	var c_top := Color("f2fbff")
	var c_side := Color("9fd6f2")
	var c_deep := Color("5fa8d8")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ctr := Vector3(0, TOP + 0.03, 0)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		st.set_color(col)
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	for i in N:
		var j := (i + 1) % N
		tri.call(ctr, top[j], top[i], c_top)
		tri.call(top[i], top[j], mid[j], c_side)
		tri.call(top[i], mid[j], mid[i], c_side)
		tri.call(mid[i], mid[j], bot[j], c_deep)
		tri.call(mid[i], bot[j], bot[i], c_deep)
		tri.call(Vector3(0, -0.7, 0), bot[i], bot[j], c_deep)
	st.generate_normals()
	return st.commit()
