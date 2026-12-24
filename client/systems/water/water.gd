extends Node
## water — the sea / lake surfaces and their hooks. Port of the web water look (src/world/water/*). Levels: the web
## island has one water plane at y = 0 (sea, lake, rivers, moat); the bake may add pool bodies in
## res://assets/world/water.json ({"bodies": [{"x", "z", "y", "w", "d", "calm"}]}). See docs/systems/look.md.
##
## API (G.sys("water")):
##   level_at(x, z) -> float          water surface height at a point (sea level 0, or a pool's level)
##   is_water(x, z, y) -> bool        point under a water surface
##   wake(pos, strength = 1.0)        a wake ring where something moves through the water (swimming, creatures; web
##                                    water.wake: 1.5 m/s, 2.6 s), at most one per 0.14 s within 1.5 m of the last;
##                                    the broom's own calls lay nothing: systems/wake keeps her trail; call each frame
##   ripple(x, z, strength = 1.0) -> bool   an expanding ring (a splash, a drop landing, a cast; web water.ripple:
##                                    2.4 m/s, 2.6 s); false over dry ground
##   spray(pos, amount = 1.0, vel = Vector3.ZERO)   one-shot splash of droplets (dive, landing, spells)
##   add_body(x, z, y, w, d, calm = 1.0, round = false) -> MeshInstance3D   a lake / pool surface (round: a disc, w = diameter)
##   add_sheet(x0, z0, y, cell, nx, wet) -> MeshInstance3D   still water that fills many hollows at one height: cells of `cell`
##                                     metres, nx a row, a byte each (0 dry); swimmers and wading keep to the wet ones
##   remove_body(node)                 drop a surface added with add_body or add_sheet
##   event "water:bodies" (count) after add_body / remove_body (the world re-feeds the grass's bare pools)
##   sea_level                        0.0
##   set_mirror_scale(s, every = 1, shadows = true)   scenery mirror size (fraction of the view per axis), refresh
##                                    interval and shadows. Zero keeps the sky and near rider.
##   mirror_stats() -> Dictionary     {on, rider, rider_size, scale, size, draws, shadow_draws, objects}
##   MIRROR.WATER_LAYER / MIRROR.SKIP_LAYER   render layers the mirror never draws (water / grass and small things)
##   flow_at(x, z) -> Vector3          the rivers' current there: (vx, vz) m/s and the river weight 0..1 (web flowAt)
##   dress(mesh, y)                    the look of still water for scenery at height y: nobody swims in it

# the sea's mesh (web water.js waterGeometry): one grid round the camera, ~2 m apart near its centre and stretching to
# 4500 m at the rim; while the broom's pressure waves run, a finer one (0.65 / 0.54 / 0.48 m) carries their lift
const GRID_N := [96, 128, 128]          # web baseGrid: 96 on low, else 128 cells a side
const GRID_PRESS_N := [120, 152, 176]   # web pressureGrid
const GRID_PRESS_NEAR := [0.65, 0.54, 0.48]
const GRID_FAR := 4500.0
const GRID_SNAP := 4.0                  # m the base grid moves by (web gridStep), 0.5 m for the fine one
const GRID_SNAP_PRESS := 0.5
const RIPPLE_N := 12             # web MAX_RIPPLES
const WAKE_RING_N := 24          # web MAX_WAKES (med and up; low draws the ripples only)
const RING_LIFE := 2.6           # s (web wRing life)
const MIRROR := preload("res://systems/water/mirror.gd")
const SKY_PROBE := preload("res://systems/water/sky_probe.gd")
const PRESSURE := preload("res://systems/water/pressure.gd")
const AIR_TRAIL := preload("res://systems/water/air_trail.gd")
const DROPS := preload("res://systems/water/drops.gd")
const PLUME := preload("res://systems/water/plume.gd")
const PRESSURE_TIER := {"low": 0, "med": 1, "high": 2, "ultra": 2}
const CONTACT_TAPS := [0, 5, 6]  # depth taps of the foam rings round rocks and piers, per tier
const WALK := {"low": 10}        # steps to a reflected bank where no mirror is (15), and none for a phone on low
const FLOW_HALF := 2560.0        # the flow map's half extent (web DATA_HALF = ATLAS_HALF)
const FLOW_N := 640              # texels per side: 8 m (web maps.js flowTexture N = DATA_HALF / 4)
const FLOW_HALF_WIDTH := 12.0    # m from a river's line to its bank, where the river's own points name none
const FLOW_FADE := 22.0          # m past it where its current ends
const CALM_N := 4                # sheltered rounds the shaders hold (render/shore.gdshaderinc)
const SHELF := "res://systems/water/shelf.png"   # the flow map before the rivers: the metres off the coast (tools/water/shelf.py)
const MAP := "res://data/map/regions.json"       # where the ground was cut anew: its rivers and lakes (tools/map/gen-map.mjs)

const LAKE_REACH := 150.0       # m from a lake above the sea at which the mirror turns to it
const LAKE_LEAST := 18.0        # m across: smaller pools never take it

var sea_level := 0.0
var sea: MeshInstance3D
var mat: ShaderMaterial
var bodies: Array = []           # [{x, z, y, w, d, node}]
var _spray: GPUParticles3D
var _sky
var _mats: Array[ShaderMaterial] = []
var mirror: Node                 # systems/water/mirror.gd (planar reflection of the sea-level plane)
var sky_probe: Node              # systems/water/sky_probe.gd (the sky along the reflected rays)
var pressure: Node               # systems/water/pressure.gd (the broom's pressure waves)
var air_trail                    # systems/water/air_trail.gd (the air her brush displaces; web broom.airTrail)
var drops                        # systems/water/drops.gd (the beads torn off the shoulders)
var plume                        # systems/water/plume.gd (the skimming spray plume)
var _trail_on := false
var wake_src := {}               # the brush pressing the water this frame (web flight-wake.js source), empty when none
var wake_strength := 0.0         # its drive 0..1 (web flightWake.strength)
var _clock := 0.0
var _wtime := 0.0                # the surface's clock (web wTime: += dt from the water's creation), wrapped at 3600 s
var _wtime_hold := -1.0          # --water-clock=S: hold the surface's clock at S s (stills matched to a web frame's wTime)
var _drop_acc := 0.0
var _drop_density := 1.0
var _ripples := PackedVector4Array()     # x, z, birth (ring clock s), strength (0 = free): web wRipples
var _wake_rings := PackedVector4Array()  # web wWakes
var _rip_i := 0
var _wkr_i := 0
var _rclock := 0.0               # the rings' clock: runs on while a sweep holds the surface's clock
var _ring_last := -99.0          # ring clock of the newest ring (the shader skips its loops 2.6 s after it)
var _wkr_last := Vector3(1e9, 0.0, -99.0)   # the last wake() ring: x, z, ring clock
var _wade_t := 0.0               # web water.update wadeT
var _ring_was := false
var _calm := PackedVector4Array()   # sheltered rounds on the sea plane: x, z, r (render/shore.gdshaderinc calm_rounds)
var _clear_bay := Vector4.ZERO   # r21: a sheltered clear bay (render/water.gdshader clear_bay; systems/world/landforms.gd)
var _calm_trial := Vector4.ZERO
var _shore_calm := Vector4.ZERO  # what the terrain last got of it
var _ground: RefCounted          # the ground (world/ground_skin.gd) that has the foam's tile
var _ground_sky := Projection()  # the sky probe's view the terrain last got
var _trial_rx := 0.0
var _flooded := false
var _world
var flow_img: Image              # the rivers' current (RGBA8, see flow_texture)
var _flow_tex: ImageTexture
var _grid_base: ArrayMesh
var _grid_press: ArrayMesh


func setup() -> void:
	_ripples.resize(RIPPLE_N)
	_wake_rings.resize(WAKE_RING_N)
	mat = make_material(0.0)
	_mats.append(mat)
	var root: Node = G.world_root if G.world_root else self
	sea = MeshInstance3D.new()
	sea.name = "Sea"
	var gtier := int(PRESSURE_TIER.get(str(G.quality.get("name", "high")), 2))
	_grid_base = grid_mesh(GRID_N[gtier])
	_grid_press = grid_mesh(GRID_PRESS_N[gtier], GRID_PRESS_NEAR[gtier], GRID_FAR, 12.0)
	sea.mesh = _grid_base
	sea.extra_cull_margin = 4.0   # the swell and the pressure waves lift it (render/water.gdshader vertex)
	mat.set_shader_parameter("lift", 1.0)   # the sea only: pools and dug ponds stay flat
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
	sky_probe.mirror = mirror
	pressure = PRESSURE.new()
	pressure.name = "Pressure"
	add_child(pressure)
	var ptier := int(PRESSURE_TIER.get(str(G.quality.get("name", "high")), 2))
	pressure.setup(ptier)
	_drop_density = [0.61, 0.84, 1.0][ptier]
	air_trail = AIR_TRAIL.new()
	drops = DROPS.new()
	drops.setup(root, ptier, MIRROR.FX_LAYER)
	plume = PLUME.new()
	plume.setup(root, ptier, MIRROR.FX_LAYER)
	for m in _mats:
		m.set_shader_parameter("mirror_tex", mirror.texture())
		m.set_shader_parameter("rider_tex", mirror.rider_vp.get_texture())
		m.set_shader_parameter("sky_tex", sky_probe.texture())
	_wtime_hold = float(G.params.get("water-clock", "-1"))
	_load_bodies()
	mirror.home = sea_level
	mirror.level = sea_level
	mirror.planes = plane_near
	mirror.wet = func(x: float, z: float) -> bool: return absf(level_at(x, z) - mirror.level) < 0.05
	set_mirror_scale(float(G.quality.get("water_mirror", 0.0)), int(G.quality.get("water_mirror_every", 1)),
		bool(G.quality.get("water_mirror_shadows", false)))
	_spray = _make_spray()
	root.add_child(_spray)
	_build_flow.call_deferred()   # after the world's setup: the current's speed reads the river bed's depth


func _build_flow() -> void:
	# the terrain's data texture (r = height, m; web wData): the swell's depth mask for the sea's lift
	var wv = G.sys("world") if G.has_sys("world") else null
	var dt = wv.get("_data_tex") if wv else null
	if wv and dt == null and not G.booted_ok:                 # behind the title the ground is laid over many frames
		G.booted.connect(_build_flow, CONNECT_ONE_SHOT)
		return
	if dt is Texture2D:
		mat.set_shader_parameter("data_tex", dt)
		mat.set_shader_parameter("data_half", FLOW_HALF)   # the bake's square [-2560, 2560]² (web DATA_HALF)
	flow_img = flow_image(sea_level)
	_flow_tex = ImageTexture.create_from_image(flow_img)
	for m in _mats:
		m.set_shader_parameter("flow_tex", _flow_tex)
		m.set_shader_parameter("flow_rect", Vector3(-FLOW_HALF, -FLOW_HALF, 1.0 / (2.0 * FLOW_HALF)))
	_ground = null                                            # the ground's skin may be there already: it is given the current too


## The web's water grid (water.js waterGeometry): (n + 1)² vertices on the plane y = 0, the axis
## f(s) = sign(s) (a |s| + (far - a) |s|^exponent) for s in [-1, 1], a = near n / 2: ~`near` m apart at the centre,
## `far` m out at the rim. Front faces up (Godot: clockwise seen from above).
static func grid_mesh(n: int, near := 2.0, far := GRID_FAR, exponent := 4.0) -> ArrayMesh:
	var a := near * float(n) * 0.5
	var axis := PackedFloat32Array()
	axis.resize(n + 1)
	for i in n + 1:
		var s := 2.0 * float(i) / float(n) - 1.0
		axis[i] = signf(s) * (a * absf(s) + (far - a) * pow(absf(s), exponent))
	var pos := PackedVector3Array()
	pos.resize((n + 1) * (n + 1))
	var nrm := PackedVector3Array()
	nrm.resize(pos.size())
	nrm.fill(Vector3.UP)
	for j in n + 1:
		for i in n + 1:
			pos[j * (n + 1) + i] = Vector3(axis[i], 0.0, axis[j])
	var idx := PackedInt32Array()
	idx.resize(n * n * 6)
	var o := 0
	for j in n:
		for i in n:
			var a0 := j * (n + 1) + i
			var c := a0 + n + 1
			idx[o] = a0
			idx[o + 1] = a0 + 1
			idx[o + 2] = c
			idx[o + 3] = a0 + 1
			idx[o + 4] = c + 1
			idx[o + 5] = c
			o += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Planar mirror size: a fraction of the 3D view per axis (0 = scenery off, rider still available), drawn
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
	m.set_shader_parameter("wave_tex", load("res://systems/water/sea_tiles.png"))
	m.set_shader_parameter("calm", calm)
	m.set_shader_parameter("calm_rounds", _calm)
	m.set_shader_parameter("calm_n", _calm.size())
	m.set_shader_parameter("calm_trial", _calm_trial)
	m.set_shader_parameter("clear_bay", _clear_bay)
	m.set_shader_parameter("refraction", bool(G.quality.get("water_refraction", true)))
	var sky = G.sys("sky") if G.has_sys("sky") else null
	m.set_shader_parameter("scene_gain", sky.scene_gain() if sky and sky.has_method("scene_gain") else 1.0)
	m.set_shader_parameter("debug_view", int(G.params.get("water-debug", "0")))   # --water-debug=N (render/water.gdshader)
	if _flow_tex:
		m.set_shader_parameter("flow_tex", _flow_tex)
		m.set_shader_parameter("flow_rect", Vector3(-FLOW_HALF, -FLOW_HALF, 1.0 / (2.0 * FLOW_HALF)))
	if mirror:
		m.set_shader_parameter("mirror_tex", mirror.texture())
		m.set_shader_parameter("rider_tex", mirror.rider_vp.get_texture())
	if pressure:
		m.set_shader_parameter("press_cell", pressure.cell)
	if sky_probe:
		m.set_shader_parameter("sky_tex", sky_probe.texture())
		if sky_probe.on:
			m.set_shader_parameter("sky_vp", sky_probe.view_proj)
			m.set_shader_parameter("sky_k", 1.0)
	m.set_shader_parameter("ring_wakes", str(G.quality.get("name", "high")) != "low")   # web: wakes for WQ > 0
	m.set_shader_parameter("contact_taps", CONTACT_TAPS[int(PRESSURE_TIER.get(str(G.quality.get("name", "high")), 2))])
	m.set_shader_parameter("walk", 0 if G.quality.get("compact_world", false) else int(WALK.get(str(G.quality.get("name", "high")), 15)))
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
		var tl = v.get("trialLake", {})
		for c: Array in waters().calm.slice(0, CALM_N):
			_calm.append(Vector4(c[0], c[1], c[2], 0.0))
		if tl is Dictionary and tl.has("rx"):
			_calm_trial = Vector4(float(tl.x), float(tl.z), 0.0, float(tl.rz))
			_trial_rx = float(tl.rx)
		for m in _mats:
			m.set_shader_parameter("calm_rounds", _calm)
			m.set_shader_parameter("calm_n", _calm.size())
			m.set_shader_parameter("calm_trial", _calm_trial)
		for p in v.get("pools", []):
			var r := float(p.get("r", 4.0))
			add_body(float(p.get("x", 0)), float(p.get("z", 0)), float(p.get("level", 0)) + 0.01, r * 2.0, r * 2.0, 1.0, true)
	elif v is Dictionary and v.get("bodies") is Array:
		for b in v["bodies"]:
			add_body(float(b.get("x", 0)), float(b.get("z", 0)), float(b.get("y", 0)), float(b.get("w", 10)), float(b.get("d", 10)), float(b.get("calm", 1)))


## r21: the Pillar Bay's clear water (x, z, rx, rz; rz 0 = none): turquoise shelves, teal channels, less mirror.
func set_clear_bay(v: Vector4) -> void:
	_clear_bay = v
	for m in _mats:
		m.set_shader_parameter("clear_bay", v)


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
	m.set_meta("water_y", y)
	mi.material_override = m
	mi.position = Vector3(x, y - (0.01 if round else 0.0), z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = MIRROR.WATER_LAYER
	mi.visibility_range_end = 90.0 * maxf(w, d)      # a pool farther off is a line of pixels
	(G.world_root if G.world_root else self).add_child(mi)
	bodies.append({"x": x, "z": z, "y": y, "w": w, "d": d, "round": round, "node": mi, "mat": m})
	_mats.append(m)
	G.emit("water:bodies", bodies.size())
	return mi


func dress(mesh: MeshInstance3D, y: float) -> void:
	var m := make_material(1.0)
	m.set_meta("water_y", y)
	mesh.material_override = m
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.layers = MIRROR.WATER_LAYER
	_mats.append(m)
	mesh.tree_exiting.connect(func() -> void: _mats.erase(m), CONNECT_ONE_SHOT)


func remove_body(node: MeshInstance3D) -> void:
	for i in bodies.size():
		if bodies[i]["node"] == node:
			_mats.erase(bodies[i]["mat"])
			bodies.remove_at(i)
			node.queue_free()
			G.emit("water:bodies", bodies.size())
			return


## The sea plane's fresh and sheltered waters, as the ground was last cut: rivers (pts: [[x, z, half width if known], …]),
## lake (x, z, r), calm (rounds [x, z, r] where no swell runs and no surf breaks: the lake, a tidal flat).
static func waters() -> Dictionary:
	var wd = G.data("world", {}) if G else {}
	var out := {"rivers": [], "lake": {}, "calm": []}
	if wd is Dictionary:
		out.rivers = wd.get("RIVERS", [])
		out.lake = wd.get("POI", {}).get("lake", {})
	var map = JSON.parse_string(FileAccess.get_file_as_string(MAP)) if FileAccess.file_exists(MAP) else null
	if map is Dictionary:
		out.rivers = map.rivers
		out.lake = map.lakes[0]
		for r: Dictionary in map.regions:
			if r.has("calm"):
				out.calm.append(r.calm)
	if out.lake.has("r"):
		out.calm.push_front([out.lake.x, out.lake.z, out.lake.r])
	return out


## The water's map over the world square, FLOW_N² texels: RG = the rivers' velocity 0.5 + v / 6 (m/s) along the nearest
## river line (4 / (depth + 1.2) m/s, 0.7-2.8, depth under the line), B = river weight (1 between its banks, 0 at
## 22 m past them, faded inside the lake's shore), A = how far the sea lies off the coast, sqrt(m / 250) (SHELF, baked by
## tools/water/shelf.py). Only texels near a river line are visited.
static func flow_image(sea := 0.0) -> Image:
	var img: Image = load(SHELF).duplicate()
	var w0 := waters()
	var rivers: Array = w0.rivers
	if rivers.is_empty():
		return img
	var lk: Dictionary = w0.lake
	var lake := Vector3(float(lk.get("x", 0.0)), float(lk.get("z", 0.0)), float(lk.get("r", 0.0)))
	var W = G.sys("world") if G.has_sys("world") else null
	var cell := 2.0 * FLOW_HALF / FLOW_N
	var best := {}   # texel index -> [metres past the bank, ex, ez, px, pz]
	for r in rivers:
		var pts: Array = r.get("pts", [])
		for i in pts.size() - 1:
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
			var e := b - a
			var l2 := e.length_squared()
			if l2 <= 0.0:
				continue
			var wa := maxf(FLOW_HALF_WIDTH, float(pts[i][2])) if pts[i].size() > 2 else FLOW_HALF_WIDTH
			var wb := maxf(FLOW_HALF_WIDTH, float(pts[i + 1][2])) if pts[i + 1].size() > 2 else FLOW_HALF_WIDTH
			var reach := maxf(wa, wb) + FLOW_FADE
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * reach
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * reach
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
					var d := c.distance_to(q) - lerpf(wa, wb, tt)
					var k := j * FLOW_N + ii
					if d <= FLOW_FADE and (not best.has(k) or d < best[k][0]):
						best[k] = [d, dir.x, dir.y, q.x, q.y]
	for k in best:
		var row: Array = best[k]
		var ii := int(k) % FLOW_N
		var j := int(k) / FLOW_N
		var c := Vector2(-FLOW_HALF + (ii + 0.5) * cell, -FLOW_HALF + (j + 0.5) * cell)
		var depth := maxf(0.2, sea - float(W.height_at(row[3], row[4]))) if W else 1.0
		var w := 1.0 - clampf(float(row[0]) / FLOW_FADE, 0.0, 1.0)
		if lake.z > 0.0:
			w *= clampf((c.distance_to(Vector2(lake.x, lake.y)) - (lake.z - 30.0)) / 40.0, 0.0, 1.0)
		if w <= 0.0:
			continue
		var sp := clampf(4.0 / (depth + 1.2), 0.7, 2.8) * w
		img.set_pixel(ii, j, Color8(roundi(clampf(0.5 + float(row[1]) * sp / 6.0, 0.0, 1.0) * 255.0),
			roundi(clampf(0.5 + float(row[2]) * sp / 6.0, 0.0, 1.0) * 255.0), roundi(w * 255.0), img.get_pixel(ii, j).a8))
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
	var cur := Vector2(c.r - 128.0 / 255.0, c.g - 128.0 / 255.0) * 6.0
	if cur.length() < 0.3 * c.b:   # a water closed in by land: fresh, but no river (they run at 0.7 m/s and up)
		return Vector3.ZERO
	return Vector3(cur.x, cur.y, c.b)


func level_at(x: float, z: float) -> float:
	for b in bodies:
		var inside: bool = Vector2(x - b["x"], z - b["z"]).length() <= b["w"] * 0.5 if b["round"] else \
			(absf(x - b["x"]) <= b["w"] * 0.5 and absf(z - b["z"]) <= b["d"] * 0.5)
		if inside and (not b.has("wet") or _sheet_at(b, x, z)):
			return b["y"]
	return sea_level


## The plane the mirror should reflect across, seen from `eye`: the nearest lake's that lies higher than the sea, while the
## eye is above it, no further than LAKE_REACH m from its edge and not turned away from it; else the sea's. The plane in use
## holds on until another is clearly nearer.
func plane_near(eye: Vector3, look: Vector3, now: float) -> float:
	var best := sea_level
	var least := LAKE_REACH
	var ahead := Vector2(look.x, look.z)
	for b in bodies:
		var y: float = b["y"]
		if y < sea_level + 0.05 or minf(b["w"], b["d"]) < LAKE_LEAST or eye.y < y + 0.02 or eye.y > y + 220.0:
			continue
		var on := Vector2(b["x"] - eye.x, b["z"] - eye.z)
		var far := maxf(0.0, on.length() - b["w"] * 0.5) if b["round"] else \
			Vector2(maxf(0.0, absf(on.x) - b["w"] * 0.5), maxf(0.0, absf(on.y) - b["d"] * 0.5)).length()
		if far > 0.0 and on.dot(ahead) < -0.25 * on.length():
			continue
		far += eye.y - y                             # (from high above, the wide sea counts for more)
		if absf(y - now) < 0.02:
			far -= 30.0
		if far < least:
			least = far
			best = y
	return best


func is_water(x: float, z: float, y: float) -> bool:
	return y < level_at(x, z)


func wake(pos: Vector3, strength := 1.0) -> void:
	var P = G.sys("player") if G.has_sys("player") else null
	if P != null and P.get("on_broom") and Vector2(pos.x - P.pos.x, pos.z - P.pos.z).length_squared() < 1.0:
		return   # the broom's own call: her trail lives in the wake map (systems/wake)
	# web water.wake: a ring (swimming calls every frame; the web lays one per 0.14 s)
	if _rclock - _wkr_last.z >= 0.14 or Vector2(pos.x - _wkr_last.x, pos.z - _wkr_last.y).length_squared() > 2.25:
		if _ring(_wake_rings, _wkr_i, pos.x, pos.z, minf(1.2, maxf(0.05, strength))):
			_wkr_i = (_wkr_i + 1) % WAKE_RING_N
			_wkr_last = Vector3(pos.x, pos.z, _rclock)


## web water.ripple: an expanding ring (2.4 m/s for 2.6 s), strength 0.05-1.5; false over dry ground.
func ripple(x: float, z: float, strength := 1.0) -> bool:
	if not _ring(_ripples, _rip_i, x, z, minf(1.5, maxf(0.05, strength))):
		return false
	_rip_i = (_rip_i + 1) % RIPPLE_N
	return true


func _ring(arr: PackedVector4Array, i: int, x: float, z: float, k: float) -> bool:
	if not _wet(x, z):
		return false
	arr[i] = Vector4(x, z, _rclock, k)
	_ring_last = _rclock
	return true


## The visible surface at (x, z) (web water.surfaceAt): the level plus the open sea's swell (the shader's lift);
## -INF over dry ground. The pressure waves' height stays on the GPU and is left out.
func surface_at(x: float, z: float) -> float:
	var lv := level_at(x, z)
	if _world == null and G.has_sys("world"):
		_world = G.sys("world")
	if _world == null or not _world.has_method("height_at"):
		return lv
	var h := float(_world.height_at(x, z))
	if h >= lv:
		return -INF
	if lv != sea_level:
		return lv
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var c := cam.global_position if cam else Vector3(x, 0.0, z)
	var wind := float(_sky.weather.get("wind", 1.0)) if _sky else 1.0
	return lv + swell_at(x, z, lv - h, _wtime, c, wind)


## web swellAt: the shader's swell height (render/water.gdshader w_swell_h x wsea), 0 off the deep open sea
func swell_at(x: float, z: float, depth: float, t: float, cam: Vector3, wind := -1.0) -> float:
	var k := smoothstep(4.0, 10.0, depth) * (1.0 - calm_at(x, z)) * (1.0 - smoothstep(140.0, 380.0, Vector2(x - cam.x, z - cam.z).length()))
	if k <= 0.0:
		return 0.0
	var a1 := 0.165 * (0.8 * x + 0.6 * z) - 1.27 * t
	var a2 := 0.262 * (-0.3 * x + 0.954 * z) - 1.60 * t
	var a3 := 0.419 * (0.954 * x - 0.3 * z) - 2.03 * t
	var h := 0.18 * sin(a1) + 0.10 * sin(a2) + 0.05 * sin(a3)
	# Callers measuring the original web component omit wind. Visible-surface
	# queries include both shorter trains, as in the shader's w_breaker.
	if wind >= 0.0:
		var a := sin(0.512 * x + 0.137 * z - 2.28 * t)
		var b := sin(0.297 * x - 0.589 * z - 2.544 * t)
		h += (0.056 * (a + 0.32 * (a * a - 0.5)) + 0.029 * (b + 0.32 * (b * b - 0.5))) * (0.72 + 0.32 * wind)
	return h * k


## How sheltered the sea plane lies at (x, z), 0..1: the calm rounds, the flooded trial basin (web wCalmAt).
func calm_at(x: float, z: float) -> float:
	var k := 0.0
	for c in _calm:
		k = maxf(k, 1.0 - smoothstep(c.z - 25.0, c.z + 10.0, Vector2(x - c.x, z - c.y).length()))
	if _calm_trial.z >= 1.0:
		k = maxf(k, 1.0 - smoothstep(1.12, 1.38, Vector2((x - _calm_trial.x) / _calm_trial.z, (z - _calm_trial.y) / _calm_trial.w).length()))
	return k


## Water at (x, z): the ground under the surface there (web heightAt < SEA_LEVEL).
func _wet(x: float, z: float) -> bool:
	if _world == null and G.has_sys("world"):
		_world = G.sys("world")
	if _world == null or not _world.has_method("height_at"):
		return true
	return float(_world.height_at(x, z)) < level_at(x, z)


func spray(pos: Vector3, amount := 1.0, vel := Vector3.ZERO) -> void:
	ripple(pos.x, pos.z, clampf(amount, 0.3, 1.5))   # web splash: a ring with the burst
	if not _spray:
		return
	var xf := Transform3D(Basis(), Vector3(pos.x, level_at(pos.x, pos.z), pos.z))
	var n := int(clampf(12.0 * amount, 2.0, 64.0))
	for i in n:
		var v := vel * 0.4 + Vector3(randf_range(-1.5, 1.5), randf_range(2.0, 4.5), randf_range(-1.5, 1.5)) * sqrt(amount)
		_spray.emit_particle(xf, v, Color(1, 1, 1, 1), Color(), GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY)


## Wading and swimming (web water.update): off the broom, in the water (under 0.4 m above it, over ground below it)
## at over 0.6 m/s or swimming, a ripple every 0.4 s (0.7 s under 3 m/s), 0.7 strong (0.3 when slower). The swim's
## wake rings come through wake() (systems/player).
func _wade(dt: float) -> void:
	_wade_t -= dt
	if _wade_t > 0.0:
		return
	var P = G.sys("player") if G.has_sys("player") else null
	if P == null or P.get("on_broom"):
		return
	var p: Vector3 = P.pos
	var sp := float(P.get("speed"))
	var swim: bool = P.get("state") == "swim"
	if p.y < level_at(p.x, p.z) + 0.4 and (sp > 0.6 or swim) and ripple(p.x, p.z, 0.7 if sp > 0.6 else 0.3):
		_wade_t = 0.4 if sp > 3.0 else 0.7


## The air her brush displaces (web broom.js: airTrail.record every frame on the broom, over ground or water; cleared
## off it).
func _air(_dt: float) -> void:
	if air_trail == null:
		return
	var P = G.sys("player") if G.has_sys("player") else null
	if P == null or not P.get("on_broom") or P.get("broom") == null:
		if _trail_on:
			air_trail.clear()
			_trail_on = false
		return
	_trail_on = true
	var p: Vector3 = P.pos
	var lv := level_at(p.x, p.z)
	var g := lv
	if _world and _world.has_method("height_at"):
		g = float(_world.height_at(p.x, p.z))
	var b = P.broom
	var turn := clampf(0.45 * float(b.yaw_rate) / 1.05 + 0.55 * (-sin(float(b.bank)) / 0.72), -1.0, 1.0)
	air_trail.record(p, P.vel, maxf(lv, g), turn, _clock)


## The brush pressing the water (web flight-wake.js update): the lower, outer bristle envelope (the broom holder's
## (0, -0.09, -0.96)) within 1.65 m of the surface at over 1 m/s relative to the current. drive = wakeDrive(speed) x
## (1 - smoothstep(0.12, 1.65, clearance)) x the shore's smoothstep(0.065, 0.83, depth). Fills wake_src.
func _brush() -> bool:
	wake_strength = 0.0
	var P = G.sys("player") if G.has_sys("player") else null
	if P == null or not P.get("on_broom") or P.get("broom") == null:
		return false
	var holder = P.get("_broom_holder")
	if not (holder is Node3D) or not holder.is_inside_tree() or not holder.visible:
		return false
	var tip: Vector3 = holder.global_transform * Vector3(0.0, -0.09, -0.96)
	var surface := level_at(tip.x, tip.z)
	var clearance := tip.y - surface
	if clearance >= 1.65:
		return false
	var wv = G.sys("world") if G.has_sys("world") else null
	var depth := surface - float(wv.height_at(tip.x, tip.z)) if wv and wv.has_method("height_at") else 10.0
	if depth < 0.06:
		return false
	var cur := flow_at(tip.x, tip.z) if flow_img else Vector3.ZERO
	var v: Vector3 = P.vel
	var vx := v.x - cur.x
	var vz := v.z - cur.y
	var speed := sqrt(vx * vx + vz * vz)
	if speed <= 1.0 or Vector2(v.x, v.z).length() <= 1.0:
		return false
	var b = P.broom
	var drive := Broom.wake_drive(speed) * (1.0 - smoothstep(0.35, 1.9, clearance)) * smoothstep(0.065, 0.83, depth)
	if drive <= 0.012:
		return false
	var arc := float(b.yaw_rate) / 1.05
	var load := -sin(float(b.bank)) / 0.72
	wake_strength = drive
	wake_src.x = tip.x
	wake_src.z = tip.z
	wake_src.dx = vx / speed
	wake_src.dz = vz / speed
	wake_src.speed = speed
	wake_src.drive = drive
	wake_src.turn = clampf(0.45 * arc + 0.55 * load, -1.0, 1.0)
	wake_src.clearance = clearance
	wake_src.y = surface
	wake_src.cx = cur.x
	wake_src.cz = cur.y
	# the droplets torn off the shoulders: a pass at a metre already throws some
	wake_src.spray = Broom.wake_drive(speed) * (1.0 - smoothstep(0.40, 1.65, clearance)) * smoothstep(0.065, 0.83, depth)
	wake_src.speed_k = Broom.wake_drive(speed)
	return true


## Droplets torn off the shedding shoulders aft and outboard of the bristles (web flight-wake.js update): (26 + 102 x
## speedK) x spray per second (x 0.61 / 0.84 / 1 by tier), a loaded outside bank throwing the longer, higher sheet.
func _shed(dt: float) -> void:
	var sp := float(wake_src.spray)
	var turn := float(wake_src.turn)
	var drive := float(wake_src.drive)
	var dx := float(wake_src.dx)
	var dz := float(wake_src.dz)
	var spd := float(wake_src.speed)
	# the plume grows faster than the beads: a dive or a boost throws a tall sheet (web flight-wake.js)
	if plume:
		plume.spray(dt, Vector3(float(wake_src.x), float(wake_src.y), float(wake_src.z)), float(wake_src.y), dx, dz, dx * spd, dz * spd,
			sp * (0.55 + 0.65 * float(wake_src.speed_k)), turn)
	if sp <= 0.0 or drops == null:
		_drop_acc = 0.0
		return
	_drop_acc += dt * (26.0 + 102.0 * float(wake_src.speed_k)) * sp * _drop_density
	var n := 0
	while _drop_acc >= 1.0 and n < 8:
		_drop_acc -= 1.0
		n += 1
		var side := 1.0 if randf() < 0.5 + 0.30 * turn else -1.0
		var r := randf()
		var force := 1.0 + 0.53 * side * turn
		var aft := (0.28 + pow(randf(), 1.5) * 3.9) * sp
		var spread := side * ((0.60 + drive * 1.12) * force + aft * 0.19 + 0.48 * (r - 0.5))
		var outward := side * (1.35 + 4.2 * r + 2.3 * drive) * sqrt(sp) * force
		var carry := (0.8 + randf() * 2.6) * sp
		var ax := float(wake_src.x) - dx * aft - dz * spread
		var az := float(wake_src.z) - dz * aft + dx * spread
		# web drop(): on water at least 5.5 cm deep, with no dry land between the bristles and it (every 0.55 m)
		var surf := surface_at(ax, az)
		if is_inf(surf) or not _drop_path(float(wake_src.x), float(wake_src.z), ax, az):
			continue
		var v := Vector3(float(wake_src.cx) - dz * outward + dx * carry, 0.48 + (1.35 + 3.25 * randf()) * sqrt(sp) * force,
			float(wake_src.cz) + dx * outward + dz * carry)
		drops.add(Vector3(ax, surf + 0.014, az), v, 0.014 + r * r * (0.017 + 0.037 * sp), true)


func _drop_path(x0: float, z0: float, x1: float, z1: float) -> bool:
	if _world == null or not _world.has_method("height_at"):
		return true
	var ox := x1 - x0
	var oz := z1 - z0
	var steps := ceili(sqrt(ox * ox + oz * oz) / 0.55)
	for i in range(1, steps + 1):
		var x := x0 + ox * i / steps
		var z := z0 + oz * i / steps
		if level_at(x, z) - float(_world.height_at(x, z)) < 0.055:
			return false
	return true


func _make_spray() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "WaterSpray"
	p.amount = 256
	p.lifetime = 1.1
	p.emitting = false   # Godot takes emit_particle()'s particles only while the system is not emitting by itself
	p.one_shot = false
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.damping_min = 0.5
	pm.damping_max = 1.2
	p.process_material = pm
	var q := SphereMesh.new()   # web flight-wake.js: low-poly spheres
	q.radius = 0.06
	q.height = 0.12
	q.radial_segments = 6
	q.rings = 3
	var m := ShaderMaterial.new()
	m.shader = load("res://render/water_drop.gdshader")
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# world-space drops: the node follows the camera (_process) so its box, not the world origin, decides the culling
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-60.0, -20.0, -60.0), Vector3(120.0, 40.0, 120.0))
	return p


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam and sea:
		# the fine grid while the pressure waves run or their foam lasts (web hasPressure), snapped finer
		var fine: bool = pressure != null and pressure.active()
		var step := GRID_SNAP_PRESS if fine else GRID_SNAP
		var gm: ArrayMesh = _grid_press if fine else _grid_base
		if sea.mesh != gm:
			sea.mesh = gm
		sea.global_position = Vector3(snappedf(cam.global_position.x, step), sea_level, snappedf(cam.global_position.z, step))
		if _spray and _spray.is_inside_tree():
			_spray.global_position = cam.global_position
	if _sky == null:
		_sky = G.sys("sky")
	_clock += dt
	_wtime = _wtime_hold if _wtime_hold >= 0.0 else fmod(_wtime + dt, 3600.0)
	_rclock += dt
	_wade(dt)
	var rings := _rclock - _ring_last < RING_LIFE + 0.1   # a ring still spreading: the shader runs its loops
	var pr_on := false
	if pressure:
		var was: bool = pressure.active()
		var pressing := _brush()
		pressure.advance(dt, _clock, wake_src if pressing else null)
		if pressing:
			_shed(dt)
		else:
			_drop_acc = 0.0
		pr_on = pressure.active()
		_air(dt)
		if drops:
			drops.step(dt, _clock, air_trail, self)
		if plume and cam:
			plume.step(dt, _clock, air_trail, cam.global_position)
		if pr_on or was:
			var tex: Texture2D = pressure.texture()
			for m: ShaderMaterial in _mats:
				m.set_shader_parameter("press_tex", tex)
				m.set_shader_parameter("press_rect", pressure.rect)
	# the trial basin is sheltered water only while it is flooded (systems/world set_flooded)
	if _world == null and G.has_sys("world"):
		_world = G.sys("world")
	var fl: bool = _world != null and bool(_world.get("flooded"))
	if fl != _flooded:
		_flooded = fl
		_calm_trial.z = _trial_rx if fl else 0.0
		for m: ShaderMaterial in _mats:
			m.set_shader_parameter("calm_trial", _calm_trial)
	# the ground beside the sea asks the same surf where each wave stands (render/shore.gdshaderinc)
	var ground = _world.get("skin") if _world else null
	if ground:
		ground.put("shore", Vector4(_wtime, sea_level, 1.0, 0.0))
		if ground != _ground:
			_ground = ground
			ground.put("foam_tex", mat.get_shader_parameter("wave_tex"))
			ground.put("sky_tex", sky_probe.texture())
			ground.put("flow_tex", _flow_tex)
			ground.put("calm_rounds", _calm)
			ground.put("calm_n", _calm.size())
		if _ground_sky != sky_probe.view_proj:      # the flooded rice beds hold the same sky
			_ground_sky = sky_probe.view_proj
			ground.put("sky_vp", _ground_sky)
		if _shore_calm != _calm_trial:
			_shore_calm = _calm_trial
			ground.put("shore_calm", _calm_trial)
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("w_time", _wtime)
		if rings or _ring_was:
			m.set_shader_parameter("ripples", _ripples)
			m.set_shader_parameter("wake_rings", _wake_rings)
			m.set_shader_parameter("ring_time", _rclock if rings else -99.0)
	_ring_was = rings


## Still water that fills many hollows at one height (a bog's pools, a lagoon behind its bars): one flat mesh, one row of
## bodies. (x0, z0) is its north-west corner, cell the metres a cell measures, nx the cells of a row; wet holds a byte a
## cell, 0 where there is no water. Swimmers, wading and the grass keep to those cells (level_at, World.grass_clear_zones).
func add_sheet(x0: float, z0: float, y: float, cell: float, nx: int, wet: PackedByteArray) -> MeshInstance3D:
	var nz := wet.size() / nx
	var at := {}                 # corner -> vertex: cells share theirs, so no seam can open between them
	var points := PackedVector3Array()
	var tris := PackedInt32Array()
	for i in wet.size():
		if wet[i] == 0:
			continue
		var q := [0, 0, 0, 0]
		for c in 4:
			var gx := i % nx + (c & 1)
			var gz := i / nx + (c >> 1)
			var key := gz * (nx + 1) + gx
			if not at.has(key):
				at[key] = points.size()
				points.append(Vector3(gx * cell, 0.0, gz * cell))
			q[c] = at[key]
		tris.append_array(PackedInt32Array([q[0], q[1], q[2], q[1], q[3], q[2]]))
	var up := PackedVector3Array()
	up.resize(points.size())
	up.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = up
	arrays[Mesh.ARRAY_INDEX] = tris
	var mesh := ArrayMesh.new()
	if not points.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := make_material(1.0)
	m.set_meta("water_y", y)
	mi.material_override = m
	mi.position = Vector3(x0, y, z0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = MIRROR.WATER_LAYER
	(G.world_root if G.world_root else self).add_child(mi)
	bodies.append({"x": x0 + nx * cell * 0.5, "z": z0 + nz * cell * 0.5, "y": y, "w": nx * cell, "d": nz * cell, "round": false,
		"node": mi, "mat": m, "wet": wet, "cell": cell, "nx": nx, "x0": x0, "z0": z0})
	_mats.append(m)
	G.emit("water:bodies", bodies.size())
	return mi


func _sheet_at(b: Dictionary, x: float, z: float) -> bool:
	var i := int((z - float(b.z0)) / float(b.cell)) * int(b.nx) + mini(int((x - float(b.x0)) / float(b.cell)), int(b.nx) - 1)
	return i >= 0 and i < b.wet.size() and b.wet[i] != 0
