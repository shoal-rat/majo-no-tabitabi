extends RefCounted
## Life shell (systems/life/life.gd) and instanced skinning (systems/life/vat.gd): registration, density per quality
## tier, the threat pool and the events that feed it, module loading, a procedural bake (bone rows, clips, frames),
## tint packing and a MultiMesh pool's buffer. The modules have their own tests (test_life_<module>.gd).

const Vat := preload("res://systems/life/vat.gd")


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	t.ok(g.has_sys("life"), "life system registered")
	var L = g.sys("life")
	if L == null:
		return
	var tiers: Dictionary = g.data("quality", {})
	var want := {"low": 0.3, "med": 0.65, "high": 1.0, "ultra": 1.3}
	for k in want:
		t.ok(absf(float(tiers.get(k, {}).get("life", -1.0)) - want[k]) < 0.001, "quality %s: life density %.2f" % [k, want[k]])
	t.ok(L.tier > 0.0, "life tier from the quality row (%.2f)" % L.tier)
	t.ok(L.root is Node3D and L.root.is_inside_tree(), "life root in the world")
	for m in L.modules:
		t.ok(L.modules[m].has_method("update"), "module %s has update()" % m)
	t.ok(L.modules.has("herds"), "herds module loaded")

	# ---- threats: pooled, aged, queried by distance
	L.threats.clear()
	L.add_threat(Vector3(10, 0, 10), 8.0, 1.0)
	t.eq(L.threats.size(), 1, "add_threat")
	t.ok(not L.threat_at(14.0, 0.0, 10.0).is_empty(), "a threat 4 m away is felt")
	t.ok(L.threat_at(40.0, 0.0, 10.0).is_empty(), "30 m away it is not")
	g.emit("spell:meteor", {"pos": Vector3(100, 0, 100)})
	var found := false
	for th in L.threats:
		if absf(float(th.x) - 100.0) < 0.01 and float(th.r) >= 40.0:
			found = true
	t.ok(found, "a meteor scares life 40 m round")
	for i in 30:
		await t.frames(1)
	var t0 := Time.get_ticks_msec()
	while L.threats.size() > 0 and Time.get_ticks_msec() - t0 < 3000:
		await t.frames(1)
	t.eq(L.threats.size(), 0, "threats fade (0.5 s)")
	var st: Dictionary = L.stats()
	t.ok(st.has("tier") and st.has("ms") and st.has("enabled"), "stats() reports tier / ms / enabled")
	L.set_enabled(false)
	t.ok(not L.enabled and not L.root.visible, "set_enabled(false) hides life")
	L.set_enabled(true)
	t.ok(L.enabled and L.root.visible, "and back")

	# ---- vat: a two-bone procedural body
	var box := BoxMesh.new()
	box.size = Vector3(1, 1, 1)
	var parts := [{"mesh": box, "bone": 0, "color": Color(1, 0, 0)}, {"mesh": box, "bone": 1, "color": Color(0, 1, 0), "part": 1}]
	var pose := func(state: String, k: float) -> Array:
		var lift := 1.0 if state == "jump" else 0.0
		return [Transform3D.IDENTITY, Transform3D(Basis(), Vector3(0, 1.0 + lift * sin(k * TAU), 0))]
	var b: Dictionary = Vat.bake_procedural(parts, 2, pose, {"idle": [1.0, 4], "jump": [0.5, 8]})
	t.ok(b.mesh is ArrayMesh, "baked mesh")
	t.eq(int(b.n_bones), 2, "bones")
	t.eq(int(b.rows), 12, "rows = frames of all clips (4 + 8)")
	t.eq(int(b.clips.jump.row0), 4, "the second clip starts after the first")
	t.ok(absf(float(b.clips.jump.fps) - 16.0) < 0.001, "fps = frames / duration")
	t.ok(b.tex is ImageTexture, "bone texture")
	var img: Image = b.tex.get_image()
	t.eq(img.get_width(), 2 * 3, "3 texels per bone")
	t.eq(img.get_height(), 12, "one row per frame")
	var px := img.get_pixel(3 + 1, 4 + 0)   # bone 1, frame jump#0, second texel = row 1 of the 3x4 matrix
	t.ok(absf(px.g - 1.0) < 0.001 and absf(px.a - 1.0) < 0.001, "bone 1 jump#0 row 1 = (0, 1, 0, ty = 1) (%s)" % px)
	var arr: Array = b.mesh.surface_get_arrays(0)
	t.ok(arr[Mesh.ARRAY_CUSTOM0] != null and arr[Mesh.ARRAY_CUSTOM1] != null, "bone indices and weights in CUSTOM0/1")
	# frames: row A, row B, mix
	var fr := Vat.frame(b.clips.jump, 0.5 / 16.0 * 3.0)
	t.ok(int(fr.x) == 5 and int(fr.y) == 6 and absf(fr.z - 0.5) < 0.001, "frame() at 1.5 frames → rows 5/6 mix .5 (%s)" % fr)
	var wrap := Vat.frame(b.clips.idle, 1.0 + 0.125)
	t.ok(int(wrap.x) == 0 and absf(wrap.z - 0.5) < 0.001, "loops wrap (%s)" % wrap)
	var hold := Vat.frame(b.clips.jump, 9.0, false)
	t.ok(int(hold.x) == 11 and int(hold.y) == 11, "loop false holds the last frame (%s)" % hold)
	# tint packing: 1 = unchanged, each channel in 1/128 steps
	var pk := Vat.pack_tint(Color(1, 1, 1))
	t.eq(int(pk), 128 + 128 * 256 + 128 * 65536, "pack_tint(white) = 128 per channel")
	t.ok(Vat.pack_tint(Color(0, 0, 0)) >= 1.0, "a black tint is never 0 (0 = no tint)")
	# pool: 16 floats per instance, visible count = puts
	var pool := Vat.Pool.new(b, 4, "test")
	L.root.add_child(pool.node)
	pool.begin()
	pool.put(Transform3D(Basis(), Vector3(1, 2, 3)), fr, pk)
	pool.put(Transform3D(Basis(), Vector3(4, 5, 6)), wrap, 0.0)
	pool.commit()
	t.eq(pool.mm.visible_instance_count, 2, "two instances drawn")
	t.ok(pool.mm.use_custom_data, "per-instance custom data (rows, mix, tint)")
	# the buffer goes straight to the RenderingServer: 12 floats of transform rows + (row A, row B, mix, tint)
	var buf: PackedFloat32Array = pool.buf
	t.eq(buf.size(), 4 * 16, "16 floats per instance")
	t.ok(int(buf[12]) == 5 and int(buf[13]) == 6 and absf(buf[14] - 0.5) < 0.001 and absf(buf[15] - pk) < 0.5, "instance custom = (row A, row B, mix, tint)")
	t.ok(absf(buf[16 + 3] - 4.0) < 0.001 and absf(buf[16 + 7] - 5.0) < 0.001 and absf(buf[16 + 11] - 6.0) < 0.001, "instance transform origin in the rows")
	pool.node.queue_free()
	await t.frames(1)
