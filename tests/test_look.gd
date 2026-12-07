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

	# grass-free zones (render/grass.gdshader clear_zone): room floors and open pool water, nothing in the open meadow
	var w = g.sys("world")
	if w == null or not w.has_method("grass_clear_zones") or not bool(w.get("ready_ok")):
		t.fail("world not ready: no bake in assets/world? (node tools/bake/bake.mjs)")
		return
	var zones: Array = w.grass_clear_zones()
	var bare := func(x: float, z: float) -> float: return Look.grass_clear_at(zones, x, z, w.height_at(x, z))
	t.eq(bare.call(2220.0, 48.0), 0.0, "no grass on her home's floor")
	t.eq(bare.call(2227.5, 55.5), 0.0, "no grass in her home's corner")
	t.eq(bare.call(2055.0, -35.0), 0.0, "no grass on Fran's cottage floor")
	t.eq(bare.call(-1100.0, 320.0), 0.0, "no grass in the reed tarn's water")
	t.eq(bare.call(-1093.0, 323.0), 0.0, "no grass near the tarn's rim, under water")
	t.eq(bare.call(-455.0, 150.0), 1.0, "the open meadow keeps its grass")
	t.eq(bare.call(2055.0, -24.5), 1.0, "grass grows again 1 m outside the cottage's 9 m box")
	# the web's other clearings (grass.js gGround): settlement plazas, the city's box, the crown ring, the flower sea
	t.eq(bare.call(2205.0, 62.0), 0.0, "the hometown square is bare (raked gravel)")
	t.eq(bare.call(2220.0, 80.0), 0.0, "the hometown's main street is bare")
	t.ok(is_equal_approx(bare.call(2220.0, 95.0), 0.92), "past the hometown's gravel the grass is 8 %% thinner (got %s)" % str(bare.call(2220.0, 95.0)))
	t.eq(bare.call(-2160.0, -500.0), 0.0, "no grass in the city")
	t.ok(is_equal_approx(bare.call(-2160.0, -445.0), 0.92), "grass again outside the city's box (thinned: still in its settlement)")
	t.eq(bare.call(-1250.0, 470.0), 0.0, "no grass inside the crown country's ring")
	t.ok(is_equal_approx(bare.call(-1330.0, 255.0), 0.42), "low turf under the flower sea")
	# farm plots round the hometown (web paddyFarm, plot grid): rice hills, bare soil, vegetable rows; the field from the bake
	var fa := FileAccess.open("res://assets/world/terrain/data_rgba16f.bin", FileAccess.READ)
	var field_at := func(x: float, z: float) -> Dictionary:
		var hgt := func(px: float, pz: float) -> float:
			fa.seek((int((pz + 2560.0) / 2.0) * 2560 + int((px + 2560.0) / 2.0)) * 8)
			return fa.get_buffer(8).decode_half(0)
		fa.seek((int((z + 2560.0) / 2.0) * 2560 + int((x + 2560.0) / 2.0)) * 8)
		var b := fa.get_buffer(8)
		var h0: float = b.decode_half(0)
		var n := Vector3(-(hgt.call(x + 2.0, z) - h0), 2.0, -(hgt.call(x, z + 2.0) - h0)).normalized()
		return {"h": h0, "road": b.decode_half(2), "river": b.decode_half(4), "slope": 1.0 - n.y}
	var farm_bare := func(x: float, z: float) -> float:
		var f: Dictionary = field_at.call(x, z)
		return Look.grass_clear_at(zones, x, z, f.h, f)
	t.eq(Look.plot_at(2265.0, 185.0).kind, "young", "web plot grid: a rice bed")
	t.eq(Look.plot_at(2308.0, 142.0).kind, "vegetable", "web plot grid: a vegetable bed")
	t.eq(farm_bare.call(2265.0, 185.0), 1.0 if Look.PADDY_CROPS else 0.0,
		"a rice bed grows its hills with PADDY_CROPS (the blades gather on them), else it is bare and painted")
	t.eq(Look.plot_at(2248.0, 182.0).kind, "soil", "web plot grid: a tilled bed")
	t.eq(farm_bare.call(2248.0, 182.0), 0.0, "no grass on tilled soil")
	var veg := 0.0
	for k in 10:
		veg += farm_bare.call(2306.0 + k * 0.1, 142.0)
	t.ok(veg > 2.0 and veg < 9.0, "a vegetable bed grows rows (%s of 10 points)" % str(veg))
	t.eq(farm_bare.call(-455.0, 150.0), 1.0, "no farm in the open meadow")
	var home := {}
	for zn: Dictionary in zones:
		if zn.kind == "floor" and Vector2(float(zn.x) - 2220.0, float(zn.z) - 48.0).length() < 0.5:
			home = zn
	t.eq([home.get("hx"), home.get("hz")], [9.0, 9.0], "home floor = the web's 9 m box (grass.js homeEdge)")
	var grass: Node3D = w.get("_grass")
	if grass == null:
		t.fail("the world has no grass rings")
		return
	var ring: ShaderMaterial = (grass.get_child(0) as MultiMeshInstance3D).material_override
	t.eq((grass.get_meta("clear_zones", []) as Array).size(), zones.size(), "the rings hold every zone")
	Look.grass_follow(grass, Vector3(2220.0, 19.0, 60.0))
	t.eq(ring.get_shader_parameter("clear_n"), 1, "at home the shader tests only the home's floor")
	t.eq(ring.get_shader_parameter("settle_n"), 1, "... the hometown's plaza")
	t.eq((ring.get_shader_parameter("farm") as Vector4).w, 170.0, "... and the farm ring round it")
	Look.grass_follow(grass, Vector3(-455.0, 15.0, 150.0))
	t.eq(ring.get_shader_parameter("clear_n"), 0, "in the open meadow the shader tests no zone")
	t.eq(ring.get_shader_parameter("settle_n"), 0, "... no settlement")
	t.eq((ring.get_shader_parameter("farm") as Vector4).w, 0.0, "... and no farm")
	var tm = w.get("_terrain_mat")
	t.ok(tm is ShaderMaterial and (tm as ShaderMaterial).shader == Look.shader("terrain"), "the terrain wears the look's shader")
	if tm is ShaderMaterial:
		t.eq(tm.get_shader_parameter("settle_n"), 8, "the terrain paints all eight settlements (web trSettle)")
		t.eq(tm.get_shader_parameter("farm"), Vector4(2220.0, 50.0, 64.0, 170.0), "... and the hometown's farm (web trFarm)")
		t.eq(tm.get_shader_parameter("paddy_reach"), Look.PADDY_REACH if Look.PADDY_CROPS else 0.0,
			"... and its far rice paint starts where the grass's rice hills end")
		t.ok(tm.get_shader_parameter("has_lawn_tex") == true and tm.get_shader_parameter("lawn_tex") is Texture2D
			and tm.get_shader_parameter("clover_nrm") is Texture2D, "... and the web's lawn detail tiles (GRASS, CLOVER)")
	var pond = water.add_body(-455.0, 150.0, 40.0, 6.0, 6.0, 1.0, true)
	t.eq(ring.get_shader_parameter("clear_n"), 1, "a new water body near the camera clears its grass")
	t.eq(Look.grass_clear_at(w.grass_clear_zones(), -455.0, 150.0, w.height_at(-455.0, 150.0)), 0.0, "no grass under the new pond")
	water.remove_body(pond)
	t.eq(ring.get_shader_parameter("clear_n"), 0, "a removed body gives the grass back")
