extends RefCounted
## Water: the planar mirror (systems/water/mirror.gd) — quality rows, layers, the reflected pose and its picture, the
## crop and clip maths, which surfaces sample it.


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
	t.ok(not bool(tiers.get("med", {}).get("water_mirror_shadows", true)), "med: the mirror is lit without shadows")
	t.ok(bool(tiers.get("high", {}).get("water_mirror_shadows", false)), "high: the mirror keeps the sun's shadows")

	# layers: the water never draws in its own mirror; the sun on its own layer, the mirror's light never in the view
	t.eq(water.sea.layers, M.WATER_LAYER, "the sea is on the water layer")
	t.eq(sky.sun.layers, M.SUN_LAYER, "the sun is on its own layer")
	t.eq(sky.SUN_LAYER, M.SUN_LAYER, "sky and mirror agree on the sun layer")
	t.eq(sky.MIRROR_LIGHT_LAYER, M.LIGHT_LAYER, "sky and mirror agree on the mirror light layer")
	await t.frames(2)   # the mirror joins the view deferred (the view may be busy adding its own children at setup)
	t.ok(water.mirror.vp.get_parent() == sky.view, "the mirror renders inside the 3D view (drawn before it)")
	t.ok(water.mirror.vp.world_3d == sky.view.world_3d, "the mirror shares the world")
	t.ok(water.mirror.env != null and not water.mirror.env.glow_enabled and not water.mirror.env.ssao_enabled, "the mirror's air has no glow / SSAO")
	t.ok(water.mirror.env.fog_height_density >= 100.0, "the clip fog is on")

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
	t.ok(not bool(pool_mat.get_meta("mirror", true)), "a pool above the sea keeps the analytic sky")
	t.eq(pool.layers, M.WATER_LAYER, "bodies are on the water layer")
	var lagoon = water.add_body(80.0, 80.0, water.sea_level, 20.0, 20.0, 1.0)
	t.ok(bool(lagoon.material_override.get_meta("mirror", false)), "a body on the sea plane samples the mirror")
	t.ok(lagoon.material_override.get_shader_parameter("mirror_tex") != null, "it has the mirror's texture")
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
