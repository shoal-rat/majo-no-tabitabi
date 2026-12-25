extends RefCounted
## systems/world/ground_skin.gd: the ground's near and far material, and the one past the sun's shadow maps. The others are the
## same shader body without what has faded before they begin, so they must agree in their parameters and in where the fades end.

const Ground := preload("res://systems/world/ground_skin.gd")
const Look := preload("res://systems/look/look.gd")


func run(t) -> void:
	# where the far one may begin: the constants of the shader, and the lens and the screen that move them
	var body := FileAccess.get_file_as_string("res://render/terrain_body.gdshaderinc")
	var fade := RegEx.create_from_string("const float DET_FAR = ([\\d.]+);").search(body)
	t.ok(fade != null and is_equal_approx(float(fade.get_string(1)), Ground.FADE), "the lawn's detail ends where the far ground may begin")
	var step := RegEx.create_from_string("float step_k = clamp\\(log2\\(max\\(aa, [\\d.]+\\) / ([\\d.]+)\\)").search(body)
	t.ok(step != null and absf(float(step.get_string(1)) * 16.0 - Ground.FINE) < 1e-4, "... and the rock's near strokes (four octaves up)")
	t.ok(Ground.reach(55.0, 1080.0) > 215.0 and Ground.reach(55.0, 1080.0) < 235.0, "at 1080 lines that is %.0f m" % Ground.reach(55.0, 1080.0))
	t.ok(Ground.reach(20.0, 1080.0) > 2.5 * Ground.reach(55.0, 1080.0) and Ground.reach(55.0, 2160.0) > 440.0, "a long lens and a fine screen push it out")
	t.eq(Ground.reach(55.0, 360.0), Ground.FADE, "never nearer than the lawn's own fade")

	# one body, the same uniforms
	var names := []
	for kind in ["terrain", "terrain_far", "terrain_gi", "terrain_far_gi", "terrain_out"]:
		var row := []
		for u in Look.shader(kind).get_shader_uniform_list():
			row.append(u.name)
		names.append(row)
	t.ok(names[0].size() > 30 and names.all(func(row): return row == names[0]), "all of them take the same %d parameters" % names[0].size())
	# indirect light goes by the depth pass's normals: a tier that has it gets the painted ones there
	var g = t.root.get_node("G")
	var was: Dictionary = g.quality
	var tiers := []
	for q: Dictionary in [{"ssao": true}, {"ssao": true, "sdfgi": true}, {"ssil": true}]:
		g.quality = q
		tiers.append([Look.ground_shader(), Look.ground_shader(true)])
	g.quality = was
	var plain := [Look.shader("terrain"), Look.shader("terrain_far")]
	var gi := [Look.shader("terrain_gi"), Look.shader("terrain_far_gi")]
	t.eq(tiers, [plain, gi, gi], "the painted normals go to the depth pass only for indirect light")
	g.quality = {"ssao": true, "sdfgi": true}
	var none := Look.ground_beyond()
	g.quality = {"ssao": true}
	t.ok(none == null and Look.ground_beyond() == Look.shader("terrain_out"), "and only without it the ground past the shadow maps may light itself")
	g.quality = was

	# a piece goes over once it is far enough off, and comes back only when it is clearly nearer
	var m := ShaderMaterial.new()
	m.shader = Look.shader("terrain")
	m.set_shader_parameter("path_width", 1.7)
	var skin := Ground.new(m, Look.shader("terrain_far"))
	t.ok(skin.far != skin.near and skin.far.get_shader_parameter("path_width") == 1.7, "the far one starts with what the near one has")
	skin.put("sea_level", 0.25)
	t.eq([skin.near.get_shader_parameter("sea_level"), skin.far.get_shader_parameter("sea_level")], [0.25, 0.25], "what is put reaches both")
	var piece := MeshInstance3D.new()
	piece.mesh = BoxMesh.new()
	(piece.mesh as BoxMesh).size = Vector3(100, 20, 100)
	piece.position = Vector3(0, 0, 0)
	t.root.add_child(piece)
	skin.wear(piece)
	t.ok(piece.material_override == skin.near, "a new piece wears the whole shader")
	var line: float = Ground.reach(55.0, 1080.0) + Ground.SLACK
	var worn := []
	for d: float in [10.0, line + 0.5 * Ground.HOLD, line + 2.0 * Ground.HOLD, line + 0.5 * Ground.HOLD, line - 10.0]:   # metres from its side
		skin.follow(Vector3(50.0 + d, 0, 0), 55.0, 1080.0)
		worn.append(piece.material_override == skin.far)
	t.eq(worn, [false, false, true, true, false], "it goes over past the line and comes back within it")
	skin.follow(Vector3(50.0 + line + 100.0, 0, 0), 55.0, 1080.0)
	var gone: bool = piece.material_override == skin.far
	skin.follow(Vector3(50.0 + line + 100.0, 0, 0), 25.0, 1080.0)
	t.ok(gone and piece.material_override == skin.near, "a zoom brings the detail back without a step")
	# and a third one past the end of the sun's shadow maps
	var three := Ground.new(m, Look.shader("terrain_far"), Look.shader("terrain_out"), 260.0)
	three.put("sea_level", 0.5)
	t.eq(three.all().map(func(q): return q.get_shader_parameter("sea_level")), [0.5, 0.5, 0.5], "what is put reaches all three")
	three.wear(piece)
	worn = []
	for d: float in [10.0, 255.0, 268.0, 290.0, 268.0, 255.0, 10.0]:
		three.follow(Vector3(50.0 + d, 0, 0), 55.0, 1080.0)
		worn.append(three.all().find(piece.material_override))
	t.eq(worn, [0, 1, 1, 2, 2, 1, 0], "no shadow map reaches a piece that lights itself")
	three.follow(Vector3(400, 0, 0), 55.0, 1080.0)
	var dark := piece.material_override == three.past
	three.lamp(Vector3(-30, 5, 0), 40.0)
	three.follow(Vector3(400, 0, 0), 55.0, 1080.0)
	t.ok(dark and piece.material_override == three.far, "a wide lamp's light on the ground shows from beyond the maps too")
	piece.queue_free()

	# the world: what lies about the camera wears the near one, the far hills the far one, and every piece one of them
	await t.boot()
	var w = t.root.get_node("G").sys("world")
	if w == null or not w.ready_ok or w.skin == null:
		t.fail("no world")
		return
	await t.frames(3)
	var off := []
	for u: String in names[0]:
		if not w.skin.all().all(func(q): return q.get_shader_parameter(u) == w.skin.near.get_shader_parameter(u)):
			off.append(u)
	t.ok(off.is_empty(), "the game keeps them alike (%s)" % ", ".join(off))
	var quality: Dictionary = t.root.get_node("G").quality
	t.eq(float(w.skin.near.get_shader_parameter("facet_ao")) > 0.0, bool(quality.get("ssao", false)), "painted planes darken by themselves only where the screen's occlusion is on")
	var c: Camera3D = w._camera()
	var count := {"near": 0, "far": 0, "past": 0, "wrong": 0}
	var makes := {}
	var met := {}
	for n: MeshInstance3D in w.skin._pieces:
		makes[(n.mesh as ArrayMesh).surface_get_format(0)] = true
		for twin in n.get_children():
			if twin is MeshInstance3D and twin.material_override in w.skin.all() and not twin.visible:
				met[[(twin.mesh as ArrayMesh).surface_get_format(0), twin.material_override]] = true
		var box: AABB = n.global_transform * n.mesh.get_aabb()
		var d := c.global_position.distance_to(c.global_position.clamp(box.position, box.end))
		var is_past: bool = n.material_override == w.skin.past
		var is_far: bool = is_past or n.material_override == w.skin.far
		count["past" if is_past else "far" if is_far else "near"] += 1
		if (n.material_override != w.skin.near and not is_far) or (is_far and d < w.skin.out - Ground.SLACK) or (not is_far and d > w.skin.out + Ground.HOLD + Ground.STEP) \
				or (is_past and w.skin.past != w.skin.far and d < w.skin.maps - Ground.STEP):
			count.wrong += 1
	t.ok(count.near > 3 and count.far + count.past > 300 and count.wrong == 0, "tiles and rocks wear the one for their distance (%s)" % count)
	t.ok(makes.size() > 1 and met.size() == w.skin.all().size() * makes.size(), "all are ready for each of the %d kinds of mesh, unseen" % makes.size())
