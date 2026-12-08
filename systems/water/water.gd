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
##   set_mirror_scale(s, every = 1, shadows = true)   planar mirror size (fraction of the view per axis, 0 = off:
##                                    analytic sky only), refresh interval, sun shadows in it
##   mirror_stats() -> Dictionary     {on, scale, size, draws, shadow_draws, objects} of the mirror pass
##   MIRROR.WATER_LAYER / MIRROR.SKIP_LAYER   render layers the mirror never draws (water / grass and small things)
##   flow_at(x, z) -> Vector3          the rivers' current there: (vx, vz) m/s and the river weight 0..1 (web flowAt)

const SEA_SIZE := 2400.0
const SEA_SNAP := 64.0
const WAKE_N := 32
const WAKE_LIFE := 2.4
const MIRROR := preload("res://systems/water/mirror.gd")
const SKY_PROBE := preload("res://systems/water/sky_probe.gd")
const FLOW_HALF := 2560.0        # the flow map's half extent (web DATA_HALF = ATLAS_HALF)
const FLOW_N := 640              # texels per side: 8 m (web maps.js flowTexture N = DATA_HALF / 4)
const FLOW_REACH := 36.0         # m from a river's line where its current ends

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
var mirror: Node                 # systems/water/mirror.gd (planar reflection of the sea-level plane)
var sky_probe: Node              # systems/water/sky_probe.gd (the sky along the reflected rays)
var _calm_lake := Vector4.ZERO   # sheltered water on the sea plane (render/water.gdshader calm_*; web wLake / wMoat / wTrial)
var _calm_moat := Vector4.ZERO
var _calm_trial := Vector4.ZERO
var _trial_rx := 0.0
var _flooded := false
var _world
var flow_img: Image              # the rivers' current (RGBA8, see flow_texture)
var _flow_tex: ImageTexture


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
	sea.layers = MIRROR.WATER_LAYER
	root.add_child(sea)
	mirror = MIRROR.new()
	mirror.name = "Mirror"
	add_child(mirror)
	mirror.setup(G.sys("sky") if G.has_sys("sky") else null, sea_level)
	mirror.mats = _mats
	sky_probe = SKY_PROBE.new()
	sky_probe.name = "SkyProbe"
	add_child(sky_probe)
	var sk = G.sys("sky") if G.has_sys("sky") else null
	sky_probe.setup(sk, sk.view if sk and sk.get("view") else get_viewport())
	sky_probe.mats = _mats
	for m in _mats:
		m.set_shader_parameter("mirror_tex", mirror.texture())
		m.set_shader_parameter("sky_tex", sky_probe.texture())
	_load_bodies()
	mirror.level = sea_level
	set_mirror_scale(float(G.quality.get("water_mirror", 0.0)), int(G.quality.get("water_mirror_every", 1)),
		bool(G.quality.get("water_mirror_shadows", true)))
	_spray = _make_spray()
	root.add_child(_spray)
	_build_flow.call_deferred()   # after the world's setup: the current's speed reads the river bed's depth


func _build_flow() -> void:
	flow_img = flow_image(sea_level)
	_flow_tex = ImageTexture.create_from_image(flow_img)
	for m in _mats:
		m.set_shader_parameter("flow_tex", _flow_tex)
		m.set_shader_parameter("flow_rect", Vector3(-FLOW_HALF, -FLOW_HALF, 1.0 / (2.0 * FLOW_HALF)))


## Planar mirror size: a fraction of the 3D view per axis (0 = off: the water reflects the analytic sky only), drawn
## every `every` frames, with the sun's shadows or lit by a shadowless copy of it (no shadow pass).
func set_mirror_scale(s: float, every := 1, shadows := true) -> void:
	if mirror:
		mirror.set_scale(s, every, shadows)


func mirror_stats() -> Dictionary:
	return mirror.stats() if mirror else {"on": false}


func make_material(calm: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://render/water.gdshader")
	m.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	m.set_shader_parameter("wave_tex", load("res://render/tex/water_wave.png"))
	m.set_shader_parameter("calm", calm)
	m.set_shader_parameter("calm_lake", _calm_lake)
	m.set_shader_parameter("calm_moat", _calm_moat)
	m.set_shader_parameter("calm_trial", _calm_trial)
	m.set_shader_parameter("refraction", bool(G.quality.get("water_refraction", true)))
	if _flow_tex:
		m.set_shader_parameter("flow_tex", _flow_tex)
		m.set_shader_parameter("flow_rect", Vector3(-FLOW_HALF, -FLOW_HALF, 1.0 / (2.0 * FLOW_HALF)))
	if mirror:
		m.set_shader_parameter("mirror_tex", mirror.texture())
	if sky_probe:
		m.set_shader_parameter("sky_tex", sky_probe.texture())
		if sky_probe.on:
			m.set_shader_parameter("sky_vp", sky_probe.view_proj)
			m.set_shader_parameter("sky_k", 1.0)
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
		var lk = v.get("lake", {})
		var mo = v.get("moat", {})
		var tl = v.get("trialLake", {})
		if lk is Dictionary and lk.has("r"):
			_calm_lake = Vector4(float(lk.x), float(lk.z), float(lk.r), 0.0)
		if mo is Dictionary and mo.has("r0"):
			_calm_moat = Vector4(float(mo.x), float(mo.z), float(mo.r0), float(mo.r1))
		if tl is Dictionary and tl.has("rx"):
			_calm_trial = Vector4(float(tl.x), float(tl.z), 0.0, float(tl.rz))
			_trial_rx = float(tl.rx)
		for m in _mats:
			m.set_shader_parameter("calm_lake", _calm_lake)
			m.set_shader_parameter("calm_moat", _calm_moat)
			m.set_shader_parameter("calm_trial", _calm_trial)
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
	m.set_meta("mirror", absf(y - sea_level) < 0.05)   # only surfaces on the mirror's plane sample it
	mi.material_override = m
	mi.position = Vector3(x, y - (0.01 if round else 0.0), z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = MIRROR.WATER_LAYER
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


## The rivers' current over the world square (web world/water/maps.js flowTexture): FLOW_N² texels, RG = flow velocity
## 0.5 + v / 6 (m/s) along the nearest river line, B = river weight (1 within 12 m of the line, 0 at 34 m, faded inside
## the lake's shore), A = speed / 3 (4 / (depth + 1.2) m/s, 0.7-2.8, depth under the line). Only texels near a river
## line are visited.
static func flow_image(sea := 0.0) -> Image:
	var img := Image.create_empty(FLOW_N, FLOW_N, false, Image.FORMAT_RGBA8)
	img.fill(Color8(128, 128, 0, 0))
	var wd = G.data("world", {}) if G else {}
	var rivers: Array = wd.get("RIVERS", []) if wd is Dictionary else []
	if rivers.is_empty():
		return img
	var lk: Dictionary = wd.get("POI", {}).get("lake", {})
	var lake := Vector3(float(lk.get("x", 0.0)), float(lk.get("z", 0.0)), float(lk.get("r", 0.0)))
	var W = G.sys("world") if G.has_sys("world") else null
	var cell := 2.0 * FLOW_HALF / FLOW_N
	var best := {}   # texel index -> [distance, ex, ez, px, pz]
	for r in rivers:
		var pts: Array = r.get("pts", [])
		for i in pts.size() - 1:
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
			var e := b - a
			var l2 := e.length_squared()
			if l2 <= 0.0:
				continue
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * FLOW_REACH
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * FLOW_REACH
			var i0 := clampi(int(floor((lo.x + FLOW_HALF) / cell)), 0, FLOW_N - 1)
			var i1 := clampi(int(ceil((hi.x + FLOW_HALF) / cell)), 0, FLOW_N - 1)
			var j0 := clampi(int(floor((lo.y + FLOW_HALF) / cell)), 0, FLOW_N - 1)
			var j1 := clampi(int(ceil((hi.y + FLOW_HALF) / cell)), 0, FLOW_N - 1)
			var dir := e / sqrt(l2)
			for j in range(j0, j1 + 1):
				for ii in range(i0, i1 + 1):
					var c := Vector2(-FLOW_HALF + (ii + 0.5) * cell, -FLOW_HALF + (j + 0.5) * cell)
					var tt := clampf((c - a).dot(e) / l2, 0.0, 1.0)
					var q := a + e * tt
					var d := c.distance_to(q)
					var k := j * FLOW_N + ii
					if d <= FLOW_REACH and (not best.has(k) or d < best[k][0]):
						best[k] = [d, dir.x, dir.y, q.x, q.y]
	for k in best:
		var row: Array = best[k]
		var ii := int(k) % FLOW_N
		var j := int(k) / FLOW_N
		var c := Vector2(-FLOW_HALF + (ii + 0.5) * cell, -FLOW_HALF + (j + 0.5) * cell)
		var depth := maxf(0.2, sea - float(W.height_at(row[3], row[4]))) if W else 1.0
		var w := 1.0 - clampf((float(row[0]) - 12.0) / 22.0, 0.0, 1.0)
		if lake.z > 0.0:
			w *= clampf((c.distance_to(Vector2(lake.x, lake.y)) - (lake.z - 30.0)) / 40.0, 0.0, 1.0)
		if w <= 0.0:
			continue
		var sp := clampf(4.0 / (depth + 1.2), 0.7, 2.8) * w
		img.set_pixel(ii, j, Color8(roundi(clampf(0.5 + float(row[1]) * sp / 6.0, 0.0, 1.0) * 255.0),
			roundi(clampf(0.5 + float(row[2]) * sp / 6.0, 0.0, 1.0) * 255.0), roundi(w * 255.0), roundi(minf(1.0, sp / 3.0) * 255.0)))
	return img


## The rivers' current at (x, z): Vector3(vx, vz, river weight), bilinear on the flow map (web maps.js flowAt).
func flow_at(x: float, z: float) -> Vector3:
	if flow_img == null:
		return Vector3.ZERO
	var u := clampf((x + FLOW_HALF) * FLOW_N / (2.0 * FLOW_HALF) - 0.5, 0.0, FLOW_N - 1.001)
	var v := clampf((z + FLOW_HALF) * FLOW_N / (2.0 * FLOW_HALF) - 0.5, 0.0, FLOW_N - 1.001)
	var i := int(u)
	var j := int(v)
	var c := flow_img.get_pixel(i, j).lerp(flow_img.get_pixel(i + 1, j), u - i).lerp(
		flow_img.get_pixel(i, j + 1).lerp(flow_img.get_pixel(i + 1, j + 1), u - i), v - j)
	if c.b <= 0.0:
		return Vector3.ZERO
	return Vector3((c.r - 128.0 / 255.0) * 6.0, (c.g - 128.0 / 255.0) * 6.0, c.b)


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
	var alive := false
	for i in WAKE_N:
		if _wake[i].w > 0.0:
			_wake_t[i] += dt
			var w := _wake[i]
			w.w = maxf(0.0, w.w - dt / WAKE_LIFE)
			_wake[i] = w
			alive = true
	var count := _wake_live if alive else 0   # every point faded: the shader skips its 32-point loop
	# the trial basin is sheltered water only while it is flooded (systems/world set_flooded)
	if _world == null and G.has_sys("world"):
		_world = G.sys("world")
	var fl: bool = _world != null and bool(_world.get("flooded"))
	if fl != _flooded:
		_flooded = fl
		_calm_trial.z = _trial_rx if fl else 0.0
		for m: ShaderMaterial in _mats:
			m.set_shader_parameter("calm_trial", _calm_trial)
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("zen_col", zen)
		m.set_shader_parameter("hor_col", hor)
		m.set_shader_parameter("wake", _wake)
		m.set_shader_parameter("wake_count", count)
