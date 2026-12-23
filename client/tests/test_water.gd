extends RefCounted
## Water: the planar mirror (systems/water/mirror.gd) — quality rows, layers, the reflected pose and its picture, the
## crop and clip maths, what hides the water from the scan, which surfaces sample it; the sky probe; the rivers' flow.


func _check_rider(t, water, player, pool_mat: ShaderMaterial) -> void:
	var mr = water.mirror
	t.ok(mr.rider_vp.world_3d == mr.vp.world_3d and mr.rider_vp.transparent_bg, "one live rig in a transparent tile")
	t.ok(mr.rider_in_view(Vector3(0, -2, -6), 1.0, 0.6), "the reflected rider fits the camera")
	t.ok(not mr.rider_in_view(Vector3(0, -7, -4), 1.0, 0.6), "a reflection outside the frame costs no draw")
	t.ok(not mr.rider_in_view(Vector3(0, 0, 5), 1.0, 0.6), "nothing reflected behind the eye")
	var lens := Camera3D.new()
	t.root.add_child(lens)
	lens.position = Vector3(2440, 2, -298)
	var saved_pos: Vector3 = player.visual_pos
	var mounted: bool = player.on_broom
	player.visual_pos = Vector3(2440, 0.6, -305)
	player.on_broom = true
	water.set_mirror_scale(0.0, 2, false)
	mr._update_rider(lens, 1.0, 0.6)
	t.ok(mr.rider_on and not mr.on, "low and Web can reflect her without drawing the world")
	t.eq(mr.rider_vp.size, Vector2i(224, 224), "bounded low-tier pass")
	t.eq(mr.rider_cam.cull_mask, PlayerSystem.RIDER_LAYER | mr.LIGHT_LAYER, "the pass only sees her and its sun")
	t.ok(float(water.mat.get_shader_parameter("rider_k")) > 0.99, "the sea shows a low pass")
	t.eq(float(pool_mat.get_shader_parameter("rider_k")), 0.0, "the sea image cannot leak onto a higher pool")
	var to_rider: Vector3 = player.visual_pos + Vector3.UP * 0.68 - Vector3(2440, -2, -298)
	var clip: Vector4 = mr.rider_projection * Vector4(to_rider.x, to_rider.y, to_rider.z, 0.0)
	t.ok(clip.w > 0.0 and absf(clip.x) + absf(clip.y) < 0.001, "the reflected ray hits the tile centre")
	player.visual_pos.y = 25.0
	mr._update_rider(lens, 1.0, 0.6)
	t.ok(not mr.rider_on, "high flight retires the tile")
	lens.position.y = 15.0
	mr._draw_rider(lens, Vector3(2440, 13, -305), 12.0, 1.0)
	t.eq(mr.rider_cam.global_position.y, 9.0, "reflect the eye about the local pool level")
	t.eq(float(pool_mat.get_shader_parameter("rider_k")), 1.0, "the pool can reflect its own rider")
	t.eq(float(water.mat.get_shader_parameter("rider_k")), 0.0, "a pool reflection stays out of the sea")
	player.on_broom = false
	mr._update_rider(lens, 1.0, 0.6)
	t.ok(not mr.rider_on and mr.rider_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "stop at dismount")
	t.eq(float(pool_mat.get_shader_parameter("rider_k")), 0.0, "no stale image")
	player.on_broom = mounted
	player.visual_pos = saved_pos
	lens.free()


## A stand-in world for the scan: open water everywhere (-5 m), one broad ridge (x 20-60 m, 10 m high).
class Ridge:
	func height_at(x: float, _z: float) -> float:
		return 10.0 if x > 20.0 and x < 60.0 else -5.0


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var water = g.sys("water")
	var sky = g.sys("sky")
	var M = water.MIRROR
	t.ok(water.mirror != null, "the water has a mirror")
	var tiers: Dictionary = g.data("quality", {})
	t.eq(float(tiers.get("low", {}).get("water_mirror", -1.0)), 0.0, "low: no mirror (analytic sky)")
	for name in ["med", "high", "ultra"]:
		var s := float(tiers.get(name, {}).get("water_mirror", 0.0))
		t.ok(s >= 0.4 and s <= 1.0, name + " has a mirror size")
	# web: the view's shadow map leaves its mirror unchanged (r14: the same reflection with the renderer's shadows off),
	# so the crowns reflected from below glow pale with their back light instead of sitting in their own shadow
	for name in ["med", "high", "ultra"]:
		t.ok(not bool(tiers.get(name, {}).get("water_mirror_shadows", true)), name + ": the mirror is lit without shadows")

	# layers: the water never draws in its own mirror; the sun on its own layer, the mirror's light never in the view
	t.eq(water.sea.layers, M.WATER_LAYER, "the sea is on the water layer")
	t.eq(sky.sun.layers, M.SUN_LAYER, "the sun is on its own layer")
	t.eq(sky.SUN_LAYER, M.SUN_LAYER, "sky and mirror agree on the sun layer")
	# the mirror is the only camera without render layers 18-20 (it always leaves them out): mv_air gives it the
	# reflected path's air and the cloud veil (systems/weather/cloud_veil.gdshader) skips it (MV_MIRROR_LAYERS)
	t.eq(M.SKIP_LAYER | M.WATER_LAYER | M.FX_LAYER, 917504, "MV_MIRROR_LAYERS (render/look.gdshaderinc) = the layers the mirror leaves out")
	t.eq(sky.MIRROR_LIGHT_LAYER, M.LIGHT_LAYER, "sky and mirror agree on the mirror light layer")
	await t.frames(2)   # the mirror joins the view deferred (the view may be busy adding its own children at setup)
	t.ok(water.mirror.vp.get_parent() == sky.view, "the mirror renders inside the 3D view (drawn before it)")
	t.ok(water.mirror.vp.world_3d == sky.view.world_3d, "the mirror shares the world")
	t.ok(water.mirror.env != null and not water.mirror.env.glow_enabled and not water.mirror.env.ssao_enabled, "the mirror's air has no glow / SSAO")
	t.ok(water.mirror.env.fog_height_density >= 100.0, "the clip fog is on")
	var gain := float(water.mat.get_shader_parameter("scene_gain"))
	t.ok(is_equal_approx(gain * sky.env.tonemap_exposure, 1.0), "the refracted bed recovers the scene exposure")
	t.ok(is_equal_approx(gain * water.sky_probe.env.tonemap_exposure, 1.0), "reflected clouds retain their brightness")
	t.ok(is_equal_approx(gain * water.mirror.env.tonemap_exposure, 1.0), "the reflected rider keeps her exposure")

	# the reflected pose: position mirrored across the plane, forward and up mirrored
	var mr = water.mirror
	var cam := Transform3D(Basis.looking_at(Vector3(0.8, -0.3, -0.5).normalized(), Vector3.UP), Vector3(10.0, 6.0, -4.0))
	var mx: Transform3D = mr.mirror_xform(cam)
	t.ok(mx.origin.is_equal_approx(Vector3(10.0, 2.0 * mr.level - 6.0, -4.0)), "mirrored position")
	var f: Vector3 = -cam.basis.z
	t.ok((-mx.basis.z).is_equal_approx(Vector3(f.x, -f.y, f.z)), "mirrored forward")
	t.ok(absf(mx.basis.determinant() - 1.0) < 1e-4, "a proper rotation")
	# a point on the plane lands on the same row, left-right flipped, in both pictures
	var proj := Projection.create_perspective(50.0, 16.0 / 9.0, 0.1, 1000.0)
	var p := Vector3(30.0, mr.level, -20.0)
	var a: Vector4 = proj * Projection(cam.affine_inverse()) * Vector4(p.x, p.y, p.z, 1.0)
	var b: Vector4 = proj * Projection(mx.affine_inverse()) * Vector4(p.x, p.y, p.z, 1.0)
	t.ok(absf(a.y / a.w - b.y / b.w) < 1e-4, "plane point: same row in the mirror")
	t.ok(absf(a.x / a.w + b.x / b.w) < 1e-4, "plane point: mirrored column")
	# a point above the plane shows below the horizon in the mirror (it is a reflection)
	var q := Vector3(30.0, mr.level + 8.0, -20.0)
	var qa: Vector4 = proj * Projection(cam.affine_inverse()) * Vector4(q.x, q.y, q.z, 1.0)
	var qb: Vector4 = proj * Projection(mx.affine_inverse()) * Vector4(q.x, q.y, q.z, 1.0)
	t.ok(qb.y / qb.w < qa.y / qa.w, "what stands above the water hangs below it in the mirror")

	# the horizon and the clip
	var ty := tan(deg_to_rad(25.0))
	var tx := ty * 16.0 / 9.0
	var level_cam := Transform3D(Basis.looking_at(Vector3(0, 0, -1), Vector3.UP), Vector3(0, mr.level + 3.0, 0))
	t.ok(absf(mr.horizon_ndc(level_cam, tx, ty)) < 1e-4, "a level camera: the horizon is mid-screen")
	var up_cam := Transform3D(Basis.looking_at(Vector3(0, 1, -0.2).normalized(), Vector3.UP), Vector3(0, mr.level + 3.0, 0))
	t.ok(mr.horizon_ndc(up_cam, tx, ty) <= -1.0, "looking at the sky: no water on screen")
	var near: float = mr.clip_near(mr.mirror_xform(level_cam), tx, ty, 3.0)
	t.ok(absf(near - 3.0 / ty) < 1e-3, "clip: where the steepest ray meets the plane")

	# which surfaces sample the mirror
	var pool = water.add_body(50.0, 50.0, 12.0, 8.0, 8.0, 1.0, true)
	var pool_mat: ShaderMaterial = pool.material_override
	t.eq(float(pool_mat.get_meta("water_y", 0.0)), 12.0, "a body knows its level")
	var far := Vector3(9000.0, 14.0, 9000.0)
	var tarn = water.add_body(far.x, far.z, 12.0, 60.0, 60.0, 1.0, true)
	var puddle = water.add_body(far.x + 400.0, far.z, 12.0, 8.0, 8.0, 1.0, true)
	t.eq(water.plane_near(far, Vector3.FORWARD, water.sea_level), 12.0, "at a lake above the sea the mirror takes the lake's plane")
	t.eq(water.plane_near(far + Vector3(0, 0, 90), Vector3.BACK, water.sea_level), water.sea_level, "turned away from it, the sea's")
	t.eq(water.plane_near(far + Vector3(0, 0, 400), Vector3.FORWARD, water.sea_level), water.sea_level, "far from it, the sea's")
	t.eq(water.plane_near(far + Vector3(400, 0, 0), Vector3.FORWARD, water.sea_level), water.sea_level, "a pool of a few metres never takes it")
	water.remove_body(tarn)
	water.remove_body(puddle)
	t.eq(pool.layers, M.WATER_LAYER, "bodies are on the water layer")
	var lagoon = water.add_body(80.0, 80.0, water.sea_level, 20.0, 20.0, 1.0)
	t.eq(float(lagoon.material_override.get_meta("water_y", -1.0)), water.sea_level, "a body on the sea plane samples the sea's mirror")
	t.ok(lagoon.material_override.get_shader_parameter("mirror_tex") != null, "it has the mirror's texture")
	t.ok(pool_mat.get_shader_parameter("rider_tex") != null, "raised pools share the live rider texture")
	_check_rider(t, water, g.sys("player"), pool_mat)
	water.remove_body(pool)
	water.remove_body(lagoon)
	t.ok(water.mat.get_shader_parameter("wave_tex") != null, "the painted wave tile is bound")

	# off: the water falls back to the analytic sky
	water.set_mirror_scale(0.0)
	t.ok(not mr.on, "scale 0 turns the mirror off")
	var mk = water.mat.get_shader_parameter("mirror_k")
	t.ok(mk == null or float(mk) == 0.0, "off: the sea reflects the analytic sky")
	water.set_mirror_scale(float(g.quality.get("water_mirror", 0.0)), int(g.quality.get("water_mirror_every", 1)),
		bool(g.quality.get("water_mirror_shadows", true)))
	t.ok(water.mirror_stats().has("on"), "mirror_stats reports")

	# no sky in the mirror: it clears to alpha 0, the water takes the sky along its own reflected rays
	t.ok(mr.vp.transparent_bg, "the mirror clears to alpha 0 (its alpha = where land stands)")
	t.eq(mr.env.background_mode, Environment.BG_COLOR, "the mirror draws no sky pass")
	var sp = water.sky_probe
	t.ok(sp != null and sp.vp.get_parent() == sky.view, "the sky probe renders inside the 3D view")
	t.ok(sp.cam.cull_mask == 0, "the sky probe draws the sky only")
	t.ok(water.mat.get_shader_parameter("sky_tex") != null, "the water has the probe's sky")

	# what hides the water from the scan: the height field (no colliders) and a solid collider
	var ridge := Ridge.new()
	t.ok(mr.hidden(ridge, Vector3(0, 2, 0), Vector3(100, 0, 0), false), "a ridge between the eye and the water hides it")
	t.ok(not mr.hidden(ridge, Vector3(0, 2, 0), Vector3(0, 0, 18), false), "open water in front is seen")
	t.ok(not mr.hidden(ridge, Vector3(0, 30, 0), Vector3(100, 0, 0), false), "from high above the ridge the water is seen")
	var wall := StaticBody3D.new()
	wall.collision_layer = M.SOLID_MASK
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.0, 20.0, 20.0)
	cs.shape = bx
	wall.add_child(cs)
	t.root.add_child(wall)
	wall.global_position = Vector3(5000.0, 600.0, 5000.0)
	await t.frames(3)
	var eye := Vector3(4990.0, 602.0, 5000.0)
	t.ok(mr.hidden(null, eye, Vector3(5030.0, 600.0, 5000.0), true), "a wall between the eye and the water hides it")
	t.ok(not mr.hidden(null, eye, Vector3(4990.0, 600.0, 5030.0), true), "water beside the wall is seen")
	wall.queue_free()

	# the rivers' current (web maps.js flowTexture): downstream along the eastbrook, nothing far off or in the lake
	t.ok(water.flow_img != null and water.flow_img.get_width() == water.FLOW_N, "the flow map is built")
	var lines: Dictionary = water.waters()
	var line: Array = lines.rivers[0].pts
	var up := Vector2(line[line.size() / 4][0], line[line.size() / 4][1])
	var below := Vector2(line[line.size() / 4 + 1][0], line[line.size() / 4 + 1][1])
	var cur: Vector3 = water.flow_at((up.x + below.x) * 0.5, (up.y + below.y) * 0.5)
	var down := (below - up).normalized()
	t.ok(cur.z > 0.9, "on the eastbrook's line the river weight is full")
	t.ok(Vector2(cur.x, cur.y).normalized().dot(down) > 0.95, "the current runs downstream")
	t.ok(Vector2(cur.x, cur.y).length() > 0.6 and Vector2(cur.x, cur.y).length() < 2.9, "the current's speed is in the web's range")
	t.eq(water.flow_at(-1500.0, 1500.0), Vector3.ZERO, "no current far from the rivers")
	t.ok(water.flow_at(float(lines.lake.x), float(lines.lake.z)).z < 0.05, "no current in the middle of the lake")
	t.ok(water.calm_at(float(lines.lake.x) + float(lines.lake.r) * 0.6, float(lines.lake.z)) > 0.99, "and the lake lies calm")
	# waters closed in by land are fresh to the shader (no surf, no sea colour) and no river to anyone else
	var closed := Vector2(1464.0, -552.0)
	var cell := 2.0 * float(water.FLOW_HALF) / float(water.FLOW_N)
	t.ok(water.flow_img.get_pixel(int((closed.x + water.FLOW_HALF) / cell), int((closed.y + water.FLOW_HALF) / cell)).b > 0.9, "the plunge pool under the tepui's fall counts as fresh water")
	t.eq(water.flow_at(closed.x, closed.y), Vector3.ZERO, "and carries no river")
	t.ok(water.flow_img.get_pixel(int((2445.0 + water.FLOW_HALF) / cell), int((-277.0 + water.FLOW_HALF) / cell)).b < 0.01, "the open sea is not fresh")
	# the baked coast is the coast of today's ground
	var ground = g.sys("world")
	var seen := 0
	var wrong := 0
	for j in range(4, water.FLOW_N, 9):
		for i in range(4, water.FLOW_N, 9):
			var h := float(ground.height_at((i + 0.5) * cell - water.FLOW_HALF, (j + 0.5) * cell - water.FLOW_HALF))
			if absf(h) >= 1.5:
				seen += 1
				wrong += int((h < 0.0) != (water.flow_img.get_pixel(i, j).a > 0.0))
	t.ok(seen > 4000 and wrong <= 12, "systems/water/shelf.png fits the ground (%d of %d texels off); else run tools/water/shelf.py" % [wrong, seen])

	# the ground beside the water lays the same foam, and its flooded rice beds hold the same sky
	var terrain = ground.get("_terrain_mat")
	t.ok(terrain is ShaderMaterial and terrain.get_shader_parameter("foam_tex") == water.mat.get_shader_parameter("wave_tex"), "the beach has the water's foam")
	t.ok(terrain.get_shader_parameter("sky_tex") == water.mat.get_shader_parameter("sky_tex"), "and the probe's sky")
	t.ok(absf(float(terrain.get_shader_parameter("shore").x) - float(water.mat.get_shader_parameter("w_time"))) < 1e-4, "both keep one clock, so no wave breaks at the waterline")

	# scenery that only looks like water: it takes the clock with the rest, nobody swims in it, and it leaves no trace
	var plate := MeshInstance3D.new()
	plate.mesh = PlaneMesh.new()
	t.root.add_child(plate)
	plate.global_position = Vector3(5200.0, 700.0, 5200.0)
	var n_mats: int = water._mats.size()
	var n_bodies: int = water.bodies.size()
	water.dress(plate, 700.0)
	await t.frames(2)
	t.ok(water._mats.size() == n_mats + 1 and water.bodies.size() == n_bodies, "a dressed mesh is drawn as water without being a body")
	t.eq(plate.material_override.get_shader_parameter("w_time"), water.mat.get_shader_parameter("w_time"), "it keeps the water's clock")
	plate.queue_free()
	await t.frames(2)
	t.eq(water._mats.size(), n_mats, "its material goes with it")

	# the surface's own clock (web wTime: += dt from the water's creation; --water-clock=S holds it for matched stills)
	var w0 := float(water.mat.get_shader_parameter("w_time"))
	await t.frames(3)
	var w1 := float(water.mat.get_shader_parameter("w_time"))
	t.ok(w1 > w0 and w1 - w0 < 1.0, "the surface's clock runs with the frames")
	var hold: float = water._wtime_hold
	water._wtime_hold = 19.5
	await t.frames(1)
	t.ok(is_equal_approx(float(water.mat.get_shader_parameter("w_time")), 19.5), "a held clock stands at its value")
	water._wtime_hold = hold

	# the broom's pressure waves (web pressure-field.js): the window round the brush, its whole-cell moves, the linger
	var pf = water.pressure
	t.ok(pf != null and pf.n >= 88 and pf.cell > 0.5, "the water has a pressure field")
	var PF = load("res://systems/water/pressure.gd")
	var pw = PF.new()
	t.root.add_child(pw)
	pw.setup(1)
	t.eq(pw.n, 112, "tier 1: 112 nodes")
	t.ok(not pw.active(), "no brush yet: the field is off")
	var src := {"x": 100.0, "z": 200.0, "dx": 0.0, "dz": 1.0, "speed": 14.0, "drive": 0.4, "turn": 0.0}
	pw.advance(1.0 / 60.0, 0.0, src)
	t.ok(pw.active() and pw.steps == 1, "the first press starts the field at once")
	var mid: Vector2 = Vector2(pw.rect.x, pw.rect.y) + Vector2.ONE * (pw.n >> 1) * pw.cell
	t.ok(absf(mid.x - 100.0) < pw.cell and absf(mid.y - 190.0) < pw.cell, "the window's centre trails the brush by 10 m")
	t.ok(is_equal_approx(pw.rect.z, 1.0 / (pw.n * pw.cell)) and is_equal_approx(pw.rect.w, 0.5 / pw.n), "rect maps world to the texture")
	var x0: float = pw.rect.x
	var s0: int = pw.steps
	for i in 6:
		src.z += 14.0 / 60.0
		pw.advance(1.0 / 60.0, i / 60.0, src)
	t.eq(pw.steps - s0, 4, "40 steps a second at 60 fps")
	t.eq(pw.rect.x, x0, "under 5 cells off: the window stays")
	src.z += 4.0
	pw.advance(1.0 / 30.0, 0.2, src)
	t.ok(pw.rect.y > -2000.0 and absf(pw.rect.y + (pw.n >> 1) * pw.cell - (src.z - 10.0)) < pw.cell, "5 cells off: it moves by whole cells")
	for i in 280:
		pw.advance(1.0 / 60.0, 1.0, null)
	t.ok(pw.active(), "the waves run on after the brush lifts")
	for i in 40:
		pw.advance(1.0 / 60.0, 1.0, null)
	t.ok(not pw.active(), "5 s without a brush: the field stops")
	pw.queue_free()

	# the sea's mesh (web waterGeometry): ~2 m apart at the centre, 4500 m out at the rim; the fine grid while the
	# pressure waves run; the lift (swell x wsea + pressure height) on the sea only
	var gm: ArrayMesh = water.grid_mesh(128)
	var gv: PackedVector3Array = gm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	t.eq(gv.size(), 129 * 129, "the base grid: 129² vertices")
	t.ok(absf(gv[0].x + 4500.0) < 0.01 and absf(gv[128].x - 4500.0) < 0.01, "it reaches 4500 m at the rim")
	var c0: Vector3 = gv[64 * 129 + 64]
	t.ok(c0.length() < 0.01 and absf(gv[64 * 129 + 65].x - c0.x - 2.0) < 0.05, "about 2 m apart at its centre")
	var fv: PackedVector3Array = water.grid_mesh(176, 0.48, 4500.0, 12.0).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	t.ok(absf(fv[88 * 177 + 89].x - 0.48) < 0.01, "the fine grid: 0.48 m at its centre")
	t.ok(water.sea.mesh is ArrayMesh, "the sea is drawn on the grid")
	t.eq(float(water.mat.get_shader_parameter("lift")), 1.0, "the sea lifts with the swell")
	t.ok(water.make_material(1.0).get_shader_parameter("lift") == null, "pools stay flat")
	t.ok(absf(water.swell_at(2446.0, -277.0, 17.0, 18.966, Vector3(2444.0, 2.0, -283.0)) - 0.142) < 0.003, "the swell's height matches the web's swellAt")
	t.eq(water.swell_at(2446.0, -277.0, 2.0, 18.966, Vector3(2444.0, 2.0, -283.0)), 0.0, "no swell over shallows")
	t.eq(water.swell_at(2446.0, -277.0, 17.0, 18.966, Vector3(2846.0, 2.0, -277.0)), 0.0, "nor 380 m from the camera")

	# rings (web wRing): ripples and wake rings on their own clock, only over water; swimming lays one per 0.14 s
	var rip0: int = water._rip_i
	t.ok(water.ripple(2446.0, -277.0, 0.8), "a ripple on the open sea")
	t.eq(water._rip_i, (rip0 + 1) % water.RIPPLE_N, "it takes the next ripple slot")
	var rv: Vector4 = water._ripples[rip0]
	t.ok(is_equal_approx(rv.x, 2446.0) and is_equal_approx(rv.y, -277.0) and is_equal_approx(rv.w, 0.8), "x, z, strength")
	t.ok(not water.ripple(2056.0, -6.0, 0.8), "no ripple on dry ground")
	t.ok(water.ripple(2446.0, -277.0, 9.0) and water._ripples[(rip0 + 1) % water.RIPPLE_N].w == 1.5, "strength held at 1.5")
	await t.frames(2)
	t.ok(float(water.mat.get_shader_parameter("ring_time")) > -90.0, "a live ring: the shader runs its loops")
	var wk0: int = water._wkr_i
	water._wkr_last = Vector3(1e9, 0.0, -99.0)
	water.wake(Vector3(2446.0, 0.0, -277.0), 0.6)
	water.wake(Vector3(2446.3, 0.0, -277.0), 0.6)
	t.eq(water._wkr_i, (wk0 + 1) % water.WAKE_RING_N, "two calls within 0.14 s and 1.5 m: one wake ring")

	# the air her brush displaces (web broom-air-trail.js): downwash between the cores, lift outside them
	var at = water.AIR_TRAIL.new()
	for i in 30:
		at.record(Vector3(0.0, 0.9, i * 0.4), Vector3(0.0, 0.0, 24.0), 0.0, 0.0, i / 60.0)
	t.ok(at.count >= 3, "sections laid along her track")
	var dwn: Vector3 = at.sample(Vector3(0.0, 0.8, 6.0), 0.6)
	var lift: Vector3 = at.sample(Vector3(2.6, 0.8, 6.0), 0.6)
	t.ok(dwn.y < -0.5 and lift.y > 0.0, "downwash between the cores (%.2f), lift outside (%.2f)" % [dwn.y, lift.y])
	t.ok(at.sample(Vector3(40.0, 0.8, 6.0), 0.6) == Vector3.ZERO, "still air far off")
	t.ok(at.sample(Vector3(0.0, 0.8, 6.0), 4.0) == Vector3.ZERO, "and once it has rolled out (2.5 s)")
	at.record(Vector3(0.0, 8.0, 12.0), Vector3(0.0, 0.0, 24.0), 0.0, 0.0, 0.6)
	var n0: int = at.count
	at.record(Vector3(0.0, 8.0, 14.0), Vector3(0.0, 0.0, 24.0), 0.0, 0.0, 0.7)
	t.eq(at.count, n0, "over 5 m up: no new section")

	# drops (web flight-wake.js drops): thrown, landing on water rings it; the plume (wake-spray.js): one draw
	var preset := str(g.quality.get("name", "high"))
	var expected := Vector2i(60,400) if preset == "low" else (Vector2i(100,600) if preset == "med" else Vector2i(152,720))
	t.ok(water.drops.mmi.multimesh.mesh is SphereMesh and water.drops.cap == expected.x, "%s uses %d spherical drops" % [preset,expected.x])
	t.ok(water.plume.cap == expected.y and water.plume.mmi.multimesh.use_custom_data, "%s uses a %d-sprite plume" % [preset,expected.y])
	var rings0: int = water.drops.rings
	water.drops._cool = 0.0
	water.drops.add(Vector3(2446.0, 0.3, -277.0), Vector3(1.0, 1.0, 0.0), 0.03, false)
	for i in 60:
		water.drops.step(1.0 / 60.0, 0.0, null, water)
	t.ok(water.drops.landings > 0 and water.drops.rings > rings0, "a drop lands and rings the water")
	water.plume.spray(1.0 / 30.0, Vector3(2446.0, 0.5, -277.0), 0.0, 0.0, 1.0, 0.0, 24.0, 0.8, 0.0)
	water.plume.step(1.0 / 60.0, 0.0, null, Vector3(2440.0, 2.0, -285.0))
	t.ok(water.plume.live > 20 and water.plume.mmi.visible, "the plume throws its four kinds (%d sprites)" % water.plume.live)
	var told := true
	for i in water.plume.live:
		var age: float = water.plume._buf[i * 16 + 1]
		told = told and age > 0.0 and age < 1.0 and absf(water.plume._buf[i * 16 + 2]) < 1e-3
	t.ok(told, "every sprite carries its age and the height of the water it rises from")
	for i in 180:
		water.plume.step(1.0 / 60.0, 0.0, null, Vector3(2440.0, 2.0, -285.0))
	t.eq(water.plume.live, 0, "and it all falls back within 3 s")
