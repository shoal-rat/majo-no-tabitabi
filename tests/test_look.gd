extends RefCounted
## Look systems (sky, look, water): registration, quality tiers, material conversion, the day clock, water queries.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	for s in ["sky", "look", "water"]:
		t.ok(g.has_sys(s), s + " system registered")
	var tiers: Dictionary = g.data("quality", {})
	for name in ["low", "med", "high", "ultra"]:
		t.ok(tiers.has(name), "quality tier " + name)
		t.ok(tiers.get(name, {}).has("render_scale"), name + " has render_scale")
	t.eq(Look.kind_of("Face"), "face", "face part kind")
	t.eq(Look.kind_of("Hair_01"), "hair", "hair part kind")

	# a plain StandardMaterial3D box becomes a toon shader material
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.8, 0.3, 0.2)
	mi.mesh.surface_set_material(0, sm)
	root.add_child(mi)
	Look.apply(root, "prop_crate_large")
	var got = mi.get_surface_override_material(0)
	t.ok(got is ShaderMaterial, "Look.apply converts the material")
	t.ok(got is ShaderMaterial and got.shader == Look.shader("toon"), "props get the toon shader")
	root.free()

	# rigs, her props and the baked flora carry the look's ambient: a plain material has none (the environment's is
	# black) and went black against the sun
	var card = Look.world_material({"id": 98, "type": null, "instanced": true, "card": true, "map": 5})
	t.ok(card is ShaderMaterial and card.shader == Look.shader("flora_card"), "foliage cards get the look's card shader")
	var part = Look.world_material({"id": 1, "type": null, "instanced": true})
	t.ok(part is ShaderMaterial and part.shader == Look.shader("flora"), "untyped instanced flora gets the flora look")
	t.eq(Look.world_material({"type": "MeshBasicMaterial", "instanced": true}), null, "unlit rows stay the world's")
	var broom := PlayerProps.broom()
	var plain_props := 0
	for b: MeshInstance3D in broom.find_children("*", "MeshInstance3D", true, false):
		if not (b.material_override is ShaderMaterial):
			plain_props += 1
	t.eq(plain_props, 0, "broom parts are cel")
	broom.free()
	var rig_path := "res://assets/web/models/journey/elaina_apprentice.glb"
	if ResourceLoader.exists(rig_path):
		var a := Actor.create("char_elaina_apprentice", rig_path)
		var plain := 0
		for r: MeshInstance3D in a.find_children("*", "MeshInstance3D", true, false):
			for i in r.mesh.get_surface_count():
				if not (r.get_active_material(i) is ShaderMaterial):
					plain += 1
		t.eq(plain, 0, "every surface of an actor rig is cel")
		a.free()

	var sky = g.sys("sky")
	sky.set_hour(12.0)
	t.ok(absf(sky.hour() - 12.0) < 0.01, "set_hour/hour round trip")
	await t.frames(3)
	t.ok(sky.sun_dir.y > 0.3, "sun is up at noon")
	t.ok(float(sky.weather.get("night", 1.0)) < 0.1, "noon is not night")
	sky.set_hour(0.0)
	for i in 30:
		await t.frames(1)
	t.ok(sky.sun_dir.y < 0.0, "sun is down at midnight")
	t.ok(float(sky.weather.get("night", 0.0)) > 0.5, "midnight is night")
	sky.set_hour(12.0)

	# the 3D and the post run in the sky's HDR view; the root's 2D (the UI) stays sRGB, as on the web
	var root_vp: Viewport = t.root
	t.ok(sky.view is SubViewport and sky.view.use_hdr_2d, "3D renders in an HDR view")
	t.ok(not root_vp.use_hdr_2d and root_vp.disable_3d, "root 2D stays sRGB and draws no 3D")
	t.ok(sky.post_layer.get_parent() == sky.view, "post runs inside the view")
	t.ok(sky.view.world_3d == root_vp.find_world_3d(), "view shares the root's world")
	t.eq(Vector2i(sky.view.size), Vector2i(root_vp.get_texture().get_size()), "view renders at the root's pixel size")

	var water = g.sys("water")
	t.eq(water.level_at(9999.0, 9999.0), water.sea_level, "open sea level")
	water.wake(Vector3(1, 0, 2), 1.0)
	t.ok(true, "wake accepted")

	# baked-world hooks: a toon row from r1-bake's materials.json becomes the toon shader; unlit / cards stay the world's
	var row := {"id": 3, "name": "wall", "type": "MeshToonMaterial", "color": "#c8b090", "vertexColors": true,
		"side": "double", "opacity": 1, "alphaTest": 0, "userData": {"surface": "plaster", "look": {"rim": 0.05}}}
	var wm = Look.world_material(row)
	t.ok(wm is ShaderMaterial, "world_material makes a toon material")
	t.ok(wm is ShaderMaterial and wm.get_shader_parameter("use_vertex_color") == true, "world rows keep vertex colours")
	t.ok(Look.world_material({"type": "MeshBasicMaterial"}) == null, "unlit world rows keep the world's material")
	t.ok(Look.world_material({"type": "MeshToonMaterial", "card": true}) == null, "foliage cards keep the world's material")
	var pool = water.add_body(50.0, 50.0, 12.0, 8.0, 8.0, 1.0, true)
	t.eq(water.level_at(52.0, 50.0), 12.0, "inside a round pool")
	t.eq(water.level_at(53.5, 53.5), water.sea_level, "outside the disc but inside its square")
	water.remove_body(pool)
	t.eq(water.level_at(52.0, 50.0), water.sea_level, "removed pool")
