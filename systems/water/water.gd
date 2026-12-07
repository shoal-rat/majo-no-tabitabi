extends Node
## water — the sea / lake surfaces and their hooks. Port of the web water look (src/world/water/*). Levels: the web
## island has one water plane at y = 0 (sea, lake, rivers, moat); the bake may add pool bodies in
## res://assets/world/water.json ({"bodies": [{"x", "z", "y", "w", "d", "calm"}]}). See docs/systems/look.md.
##
## API (G.sys("water")):
##   level_at(x, z) -> float          water surface height at a point (sea level 0, or a pool's level)
##   is_water(x, z, y) -> bool        point under a water surface
##   wake(pos, strength = 1.0)        add a foam point to the trail (broom low over water, swimming); call each frame
##   spray(pos, amount = 1.0, vel = Vector3.ZERO)   one-shot splash of droplets (dive, landing, spells)
##   add_body(x, z, y, w, d, calm = 1.0, round = false) -> MeshInstance3D   a lake / pool surface (round: a disc, w = diameter)
##   remove_body(node)                 drop a surface added with add_body
##   event "water:bodies" (count) after add_body / remove_body (the world re-feeds the grass's bare pools)
##   sea_level                        0.0

const SEA_SIZE := 2400.0
const SEA_SNAP := 64.0
const WAKE_N := 32
const WAKE_LIFE := 2.4

var sea_level := 0.0
var sea: MeshInstance3D
var mat: ShaderMaterial
var bodies: Array = []           # [{x, z, y, w, d, node}]
var _wake := PackedVector4Array()
var _wake_t := PackedFloat32Array()
var _wake_i := 0
var _wake_live := 0
var _spray: GPUParticles3D
var _sky
var _mats: Array[ShaderMaterial] = []


func setup() -> void:
	_wake.resize(WAKE_N)
	_wake_t.resize(WAKE_N)
	mat = make_material(0.0)
	_mats.append(mat)
	var root: Node = G.world_root if G.world_root else self
	sea = MeshInstance3D.new()
	sea.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(SEA_SIZE, SEA_SIZE)
	pm.subdivide_width = 16
	pm.subdivide_depth = 16
	sea.mesh = pm
	sea.material_override = mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sea)
	_load_bodies()
	_spray = _make_spray()
	root.add_child(_spray)


func make_material(calm: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://render/water.gdshader")
	m.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	m.set_shader_parameter("calm", calm)
	m.set_shader_parameter("refraction", bool(G.quality.get("water_refraction", true)))
	m.render_priority = -1
	return m


func _load_bodies() -> void:
	var path := "res://assets/world/water.json"
	if not FileAccess.file_exists(path):
		return
	var v = JSON.parse_string(FileAccess.get_file_as_string(path))
	if v is Dictionary and v.has("seaLevel"):
		# the bake's format (r1-bake assets/world/water.json): one surface at sea level over every ground below it,
		# plus rock-held pools (flat discs at their own level; the bake's disc mesh sits under ours)
		sea_level = float(v["seaLevel"])
		if sea:
			sea.position.y = sea_level
		for p in v.get("pools", []):
			var r := float(p.get("r", 4.0))
			add_body(float(p.get("x", 0)), float(p.get("z", 0)), float(p.get("level", 0)) + 0.01, r * 2.0, r * 2.0, 1.0, true)
	elif v is Dictionary and v.get("bodies") is Array:
		for b in v["bodies"]:
			add_body(float(b.get("x", 0)), float(b.get("z", 0)), float(b.get("y", 0)), float(b.get("w", 10)), float(b.get("d", 10)), float(b.get("calm", 1)))


func add_body(x: float, z: float, y: float, w: float, d: float, calm := 1.0, round := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if round:
		var cm := CylinderMesh.new()   # a flat disc (rock-held pools): no corners poking past the rim
		cm.top_radius = w * 0.5
		cm.bottom_radius = w * 0.5
		cm.height = 0.02
		cm.rings = 1
		cm.radial_segments = 40
		cm.cap_bottom = false
		mi.mesh = cm
	else:
		var pm := PlaneMesh.new()
		pm.size = Vector2(w, d)
		mi.mesh = pm
	var m := make_material(calm)
	mi.material_override = m
	mi.position = Vector3(x, y - (0.01 if round else 0.0), z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(G.world_root if G.world_root else self).add_child(mi)
	bodies.append({"x": x, "z": z, "y": y, "w": w, "d": d, "round": round, "node": mi, "mat": m})
	_mats.append(m)
	G.emit("water:bodies", bodies.size())
	return mi


func remove_body(node: MeshInstance3D) -> void:
	for i in bodies.size():
		if bodies[i]["node"] == node:
			_mats.erase(bodies[i]["mat"])
			bodies.remove_at(i)
			node.queue_free()
			G.emit("water:bodies", bodies.size())
			return


func level_at(x: float, z: float) -> float:
	for b in bodies:
		var inside: bool = Vector2(x - b["x"], z - b["z"]).length() <= b["w"] * 0.5 if b["round"] else \
			(absf(x - b["x"]) <= b["w"] * 0.5 and absf(z - b["z"]) <= b["d"] * 0.5)
		if inside:
			return b["y"]
	return sea_level


func is_water(x: float, z: float, y: float) -> bool:
	return y < level_at(x, z)


func wake(pos: Vector3, strength := 1.0) -> void:
	_wake[_wake_i] = Vector4(pos.x, level_at(pos.x, pos.z), pos.z, clampf(strength, 0.0, 1.0))
	_wake_t[_wake_i] = 0.0
	_wake_i = (_wake_i + 1) % WAKE_N
	_wake_live = mini(_wake_live + 1, WAKE_N)


func spray(pos: Vector3, amount := 1.0, vel := Vector3.ZERO) -> void:
	if not _spray:
		return
	var xf := Transform3D(Basis(), Vector3(pos.x, level_at(pos.x, pos.z), pos.z))
	var n := int(clampf(12.0 * amount, 2.0, 64.0))
	for i in n:
		var v := vel * 0.4 + Vector3(randf_range(-1.5, 1.5), randf_range(2.0, 4.5), randf_range(-1.5, 1.5)) * sqrt(amount)
		_spray.emit_particle(xf, v, Color(1, 1, 1, 1), Color(), GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY)


func _make_spray() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "WaterSpray"
	p.amount = 256
	p.lifetime = 1.1
	p.emitting = true
	p.one_shot = false
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.damping_min = 0.5
	pm.damping_max = 1.2
	p.process_material = pm
	p.amount_ratio = 0.0   # nothing emits by itself: only emit_particle() bursts
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.12)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.92, 0.97, 1.0, 0.8)
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam and sea:
		sea.global_position = Vector3(snappedf(cam.global_position.x, SEA_SNAP), sea_level, snappedf(cam.global_position.z, SEA_SNAP))
	if _sky == null:
		_sky = G.sys("sky")
	var zen = _sky.sky_mat.get_shader_parameter("zen_col") if _sky and _sky.sky_mat else Vector3(0.03, 0.25, 0.6)
	var hor = _sky.sky_mat.get_shader_parameter("hor_col") if _sky and _sky.sky_mat else Vector3(0.25, 0.6, 0.8)
	for i in WAKE_N:
		if _wake[i].w > 0.0:
			_wake_t[i] += dt
			var w := _wake[i]
			w.w = maxf(0.0, w.w - dt / WAKE_LIFE)
			_wake[i] = w
	var count := _wake_live
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("zen_col", zen)
		m.set_shader_parameter("hor_col", hor)
		m.set_shader_parameter("wake", _wake)
		m.set_shader_parameter("wake_count", count)
