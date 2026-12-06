extends Node3D
## Look test scene (tools/shot.sh <name> <frames> -- --look-test --hour=12 --view=hero): the heroine, a few props,
## two trees, a terrain patch with a pond and a rock hill, grass and water under the sky. Built in code so it needs
## only the synced web models (assets/web) and the look systems. Views: hero, wide, water, props.

const PATCH := 200.0
## the web capture spot (tools/play.mjs --params pos=-455,150): world-space fields (clouds) line up with the web
const AT := Vector3(-455.0, 0.0, 150.0)
const SEG := 160

var cam: Camera3D
var _field: Texture2D
var _grass_node: Node3D
var _rng := RandomNumberGenerator.new()


static func height_at(x: float, z: float) -> float:
	var h := 2.0 + 0.6 * sin(x * 0.07) * cos(z * 0.05) + 0.35 * sin(x * 0.21 + z * 0.13)
	var pond := Vector2(x + 26.0, z - 14.0).length()
	h -= 5.2 * (1.0 - smoothstep(6.0, 22.0, pond))
	var hill := Vector2(x - 46.0, z + 38.0).length()
	h += 26.0 * (1.0 - smoothstep(8.0, 34.0, hill)) + 9.0 * (1.0 - smoothstep(0.0, 12.0, hill))
	return h


static func path_dist(x: float, z: float) -> float:
	# a footpath that winds from the pond past the heroine toward the hill
	var px := 4.0 * sin(z * 0.06) + 2.5
	return absf(x - px)


func _ready() -> void:
	position = AT
	_rng.seed = 7
	_terrain()
	_hero()
	_props()
	_trees()
	_grass()
	_camera(str(G.params.get("view", "hero")))
	if G.params.has("look-shots") or G.params.has("look-perf"):
		_batch.call_deferred()


## One off-screen run for everything (tools/godot.sh … -- --offscreen --look-test --look-shots=name:hour:view,…
## [--look-perf]): each view is captured through the debug system, then (look-perf) the wide view is timed on every
## quality tier, and the run quits by itself.
func _batch() -> void:
	var sky = G.sys("sky")
	var dbg = G.sys("debug")
	if G.params.has("look-shots"):
		for spec in str(G.params["look-shots"]).split(",", false):
			var p := spec.split(":")
			if p.size() < 3:
				continue
			sky.set_hour(float(p[1]))
			_camera(p[2])
			await _settle(2.6)
			dbg.capture(p[0])
	if G.params.has("look-perf"):
		await _perf(sky, dbg)
	get_tree().quit()


func _settle(seconds: float) -> void:
	var t0 := Time.get_ticks_msec()
	var n := 0
	while n < 30 or Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await get_tree().process_frame
		n += 1


func _perf(sky, dbg) -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var tiers: Dictionary = G.data("quality", {})
	sky.set_hour(12.0)
	for name in ["low", "med", "high", "ultra"]:
		var q: Dictionary = tiers.get(name, {}).duplicate()
		q["name"] = name
		G.quality = q
		G.sys("look").apply_quality(q)
		if _grass_node:
			_grass_node.queue_free()
		_grass()
		_camera("wide")
		await _settle(1.5)
		var gpu := 0.0
		var t0 := Time.get_ticks_usec()
		for i in 120:
			await get_tree().process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		var frame := (Time.get_ticks_usec() - t0) / 120000.0
		print("[look_test] perf %s: frame %.2f ms at %s, vsync off (gpu timer %.2f ms; 0 on Metal)" % [name, frame, str(get_viewport().get_visible_rect().size), gpu / 120.0])
		dbg.capture("g_perf_" + name)


func _process(_dt: float) -> void:
	if Engine.get_process_frames() == 80 and G.sys("sky"):
		print("[look_test] sky ", G.sys("sky").info)


func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := PATCH / SEG
	for j in SEG + 1:
		for i in SEG + 1:
			var x := -PATCH * 0.5 + i * step
			var z := -PATCH * 0.5 + j * step
			var h := height_at(x, z)
			var n := Vector3(height_at(x - 0.5, z) - height_at(x + 0.5, z), 1.0, height_at(x, z - 0.5) - height_at(x, z + 0.5)).normalized()
			st.set_normal(n)
			st.add_vertex(Vector3(x, h, z))
	for j in SEG:
		for i in SEG:
			var a := j * (SEG + 1) + i
			st.add_index(a); st.add_index(a + 1); st.add_index(a + SEG + 1)
			st.add_index(a + 1); st.add_index(a + SEG + 2); st.add_index(a + SEG + 1)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = st.commit()
	# the field texture in the bake's layout: r height, g path distance, b river distance, a wall mask
	var res := 128
	var img := Image.create(res, res, false, Image.FORMAT_RGBAF)
	for j in res:
		for i in res:
			var x := -PATCH * 0.5 + (i + 0.5) / res * PATCH
			var z := -PATCH * 0.5 + (j + 0.5) / res * PATCH
			img.set_pixel(i, j, Color(height_at(x, z), path_dist(x, z), 99.0, 0.0))
	var m := ShaderMaterial.new()
	m.shader = load("res://render/terrain.gdshader")
	_field = ImageTexture.create_from_image(img)
	m.set_shader_parameter("field", _field)
	m.set_shader_parameter("has_field", true)
	m.set_shader_parameter("field_rect", Vector4(AT.x - PATCH * 0.5, AT.z - PATCH * 0.5, PATCH, PATCH))
	m.set_shader_parameter("look_noise", Look.noise())
	mi.material_override = m
	add_child(mi)


func _model(id: String) -> Node3D:
	var row: Dictionary = Look.manifest().get(id, {})
	var path := "res://assets/web/" + str(row.get("file", ""))
	if not ResourceLoader.exists(path):
		push_warning("[look_test] missing model " + path)
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate()
	var s := float(row.get("scale", 1.0))
	n.scale = Vector3(s, s, s)
	Look.apply(n, id)
	add_child(n)
	return n


func _place(n: Node3D, x: float, z: float, yaw := 0.0) -> void:
	if n:
		n.position = Vector3(x, height_at(x, z), z)
		n.rotation.y = yaw


func _hero() -> void:
	var h := _model("char_akari")
	_place(h, 0.0, 0.0, 0.0)
	if h == null:
		return
	h.name = "Heroine"
	# no clips in the model file: lower the arms from the T-pose so the silhouette reads (the player owns animation)
	for sk: Skeleton3D in h.find_children("*", "Skeleton3D", true, false):
		for pair in [["J_Bip_L_UpperArm", -1.15], ["J_Bip_R_UpperArm", 1.15]]:
			var b := sk.find_bone(pair[0])
			if b >= 0:
				sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(Vector3(0, 0, 1), pair[1]))


func _props() -> void:
	_place(_model("prop_barrel_large"), 2.4, -1.2, 0.4)
	_place(_model("prop_crate_large"), 3.4, 0.4, 0.9)
	_place(_model("bld_fox_statue"), -3.2, -2.6, 0.5)
	_place(_model("prop_bench"), -2.0, 1.8, -0.4)
	var andon := _model("prop_andon")
	_place(andon, 1.6, 2.0, 0.0)
	if andon:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 0.6, 0)
		lamp.light_color = Color(1.0, 0.72, 0.42)
		lamp.light_energy = 0.0
		lamp.omni_range = 6.0
		lamp.shadow_enabled = false
		andon.add_child(lamp)
		G.on("sky:night", func(on): lamp.light_energy = 2.2 if on else 0.0)
		if G.sys("sky") and G.sys("sky").weather.get("night", 0.0) > 0.5:
			lamp.light_energy = 2.2


func _trees() -> void:
	for t in [["tree_broadleaf_1", -9.0, -8.0], ["tree_cherry_1", 9.0, -12.0], ["tree_broadleaf_1", -40.0, 30.0], ["tree_cherry_1", 20.0, 22.0], ["tree_broadleaf_1", 28.0, -6.0]]:
		_place(_model(t[0]), t[1], t[2], _rng.randf() * TAU)


func _grass() -> void:
	var g := Look.grass(_field, Vector4(AT.x - PATCH * 0.5, AT.z - PATCH * 0.5, PATCH, PATCH), G.quality)
	add_child(g)
	_grass_node = g


func _camera(view: String) -> void:
	if cam == null:
		cam = Camera3D.new()
		cam.far = 4000.0
		add_child(cam)
	cam.fov = 50.0
	var hy := height_at(0, 0)
	match view:
		"wide":
			cam.position = Vector3(-14.0, hy + 9.0, 34.0)
			cam.look_at(AT + Vector3(14.0, hy + 4.0, -20.0))
		"water":
			cam.position = Vector3(-8.0, height_at(-8.0, 32.0) + 4.5, 32.0)
			cam.look_at(AT + Vector3(-27.0, -1.0, 12.0))
		"props":
			cam.position = Vector3(1.0, hy + 1.6, 5.4)
			cam.look_at(AT + Vector3(0.6, hy + 0.7, -0.5))
		_:
			cam.fov = 40.0
			cam.position = Vector3(0.6, hy + 1.45, 3.6)
			cam.look_at(AT + Vector3(0.0, hy + 1.05, 0.0))
	cam.current = true
	G.camera = cam
	if _grass_node:
		Look.grass_follow(_grass_node, cam.global_position)
