extends RefCounted
## Look systems (sky, look, water): registration, quality tiers, material conversion, the day clock, water queries.


## web bellcrown.js courtyardTrees: the tree index i at site-local x, z
func _site_i(x: int, z: int) -> int:
	for i in 2600:
		if -226 + ((i + 11) * 89) % 460 == x and -242 + ((i + 8) * 59) % 306 == z:
			return i
	return -1


## The textures a shader declares in the web's renderer, its includes' with it.
func _samplers(path: String, seen: Dictionary) -> int:
	if seen.has(path):
		return 0
	seen[path] = true
	var src := RegEx.create_from_string("(?<!:)//[^\\n]*").sub(FileAccess.get_file_as_string(path), "", true)
	src = RegEx.create_from_string("(?s)#if CURRENT_RENDERER != RENDERER_COMPATIBILITY.*?(#else|#endif)").sub(src, "", true)
	var n := RegEx.create_from_string("\\buniform\\s+(?:(?:highp|mediump|lowp)\\s+)?sampler").search_all(src).size()
	for inc in RegEx.create_from_string("#include\\s+\"([^\"]+)\"").search_all(src):
		n += _samplers(inc.get_string(1), seen)
	return n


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
	# what each cloth part is made of (r17 surfaces): the finish first, else the part's name
	for pr in [["cloth_traveller_wool", "wool", "wool"], ["cloth_witch_hat", "wool", "felt"], ["cloth_fran_hat", "woven", "felt"],
			["cloth_fran_hatRibbon", "woven", "silk"], ["cloth_fran_coat", "woven", "wool"], ["cloth_fran_sole", "woven", "leather"],
			["cloth_elaina_ankle", "leather", "leather"], ["cloth_fran_metal", "brass", "metal"], ["cloth_exam_gem", "glass", "glass"],
			["cloth_fran_blouse", "woven", "cotton"], ["cloth_traveller_linen", "linen", "cotton"], ["Ribbon", "", "silk"],
			["cloth_Journey_birch_broom", "", ""], ["", "", ""]]:
		t.eq(Look.surf_of(pr[0], pr[1]), pr[2], "%s is %s" % [pr[0], pr[2]])
	var dt := Look.char_detail()
	t.ok(dt != null and dt.get_width() == 256 and dt.get_image().has_mipmaps(),
		"the cloth relief map loads with mips (regenerate: node tools/look/gen-char-detail.mjs)")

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
	# the web flora colour rule: the atlas is linear data (shade, tint mask), a crown takes the instance tint and the
	# broadleaf pigment; a trunk ("mul") keeps its own bark colour and the land multiplier, not the leaves' tint
	if card is ShaderMaterial and FileAccess.file_exists("res://assets/world/protos.json"):
		t.eq(card.get_shader_parameter("tex_mode"), 1, "a crown card reads the foliage atlas as data")
		t.ok(card.get_shader_parameter("albedo_lin") != null, "the atlas goes to the linear sampler")
		t.ok(bool(card.get_shader_parameter("tint_part")) and not bool(card.get_shader_parameter("painted")), "a bush-tile crown (broad5) is tinted, not painted")
		var broad = Look.world_material({"id": 100, "type": null, "instanced": true, "card": true, "map": 5})
		t.ok(broad is ShaderMaterial and bool(broad.get_shader_parameter("painted")), "a broadleaf crown (broad1) takes the pigment")
		var trunk = Look.world_material({"id": 97, "type": null, "instanced": true})
		var bc = trunk.get_shader_parameter("base_col") if trunk is ShaderMaterial else null
		t.ok(trunk is ShaderMaterial and not bool(trunk.get_shader_parameter("tint_part")), "a trunk is a mul part")
		t.ok(bc is Vector4 and bc.w > 0.5 and bc.x > bc.y and bc.x < 0.3, "a trunk keeps its own bark brown (got %s)" % str(bc))
		var vt = trunk.get_shader_parameter("vcol_tex") if trunk is ShaderMaterial else null
		var vimg: Image = vt.get_image() if vt is Texture2D else null
		var vmin := 1e9
		var vmax := 0.0
		if vimg:
			for i in vimg.get_width():
				vmin = minf(vmin, vimg.get_pixel(i, 0).r)
				vmax = maxf(vmax, vimg.get_pixel(i, 0).r)
		t.ok(bool(trunk.get_shader_parameter("has_vcol")) and vimg != null and vimg.get_width() > 100 and vmax > vmin * 1.1,
			"a trunk keeps its own vertex colours, not only their mean (red %.3f..%.3f)" % [vmin, vmax])
		# web refreshLook on its 'flora' material: every part translucent .55 (bark rim .055); the conifers' tiers the
		# needle look .04 / .57 (Look.PAINTED_LOOK), the painted broadleaf LEAF_LOOK .28 / .55 with the bake's clumps
		# (else the needle look), the specimen crowns (birch, maple...) .13 / .55, trans .48
		var lb = trunk.get_shader_parameter("look_b") if trunk is ShaderMaterial else null
		t.ok(lb is Vector4 and is_equal_approx(lb.x, 0.55), "a trunk takes the flora translucency (got %s)" % str(lb))
		var la = broad.get_shader_parameter("look_a") if broad is ShaderMaterial else null
		var lr := 0.28 if bool(broad.get_shader_parameter("has_leaf")) else 0.04
		var lw := 0.55 if bool(broad.get_shader_parameter("has_leaf")) else 0.57
		t.ok(la is Vector4 and is_equal_approx(la.x, lr) and is_equal_approx(la.z, lw), "a painted broadleaf crown takes its look, rim %.2f (got %s)" % [lr, str(la)])
		var pine = Look.world_material({"id": 132, "type": null, "instanced": true, "map": 5})
		var pa = pine.get_shader_parameter("look_a") if pine is ShaderMaterial else null
		t.ok(pine is ShaderMaterial and bool(pine.get_shader_parameter("painted")) and pa is Vector4 and is_equal_approx(pa.x, 0.04)
			and is_equal_approx(pa.z, 0.57), "the pines' needle tiers are painted, rim .04 / wrap .57 (got %s)" % str(pa))
		var birch = Look.world_material({"id": 123, "type": null, "instanced": true, "card": true, "map": 5})
		var ba = birch.get_shader_parameter("look_b") if birch is ShaderMaterial else null
		t.ok(birch is ShaderMaterial and not bool(birch.get_shader_parameter("painted")) and ba is Vector4 and is_equal_approx(ba.x, 0.48),
			"a specimen crown (birch) is not painted, translucency .48 (got %s)" % str(ba))
		# round 14: the unpainted crowns take the web's crown volume (VERT_CROWN), centre and 1 / radii from protos.json
		var bcc = birch.get_shader_parameter("crown_c")
		var bci = birch.get_shader_parameter("crown_ir")
		t.ok(bcc is Vector4 and bcc.w > 0.5 and bcc.y > 5.0 and bci is Vector3 and bci.x > 0.2 and bci.x < 0.5,
			"a birch crown carries its crown volume (got %s, %s)" % [str(bcc), str(bci)])
		# round 15: the bake keeps the leaf clumps (web aLeaf, CUSTOM0): the painted crowns take the crown volume and
		# their clumps' planes (crownPlane), every leaf part the clumps' hue drift; an older bake (no clumps) leaves the
		# painted crowns their own shade
		var pcc = broad.get_shader_parameter("crown_c")
		if bool(broad.get_shader_parameter("has_leaf")):
			t.ok(pcc is Vector4 and pcc.w > 0.5, "a painted crown with the bake's clumps carries its crown volume (got %s)" % str(pcc))
			t.ok(bool(birch.get_shader_parameter("has_leaf")) and bool(pine.get_shader_parameter("has_leaf")),
				"the birch's crown and the pines' needle tiers read their clumps")
			t.ok(not bool(trunk.get_shader_parameter("has_leaf")), "a trunk has no leaf clumps")
		else:
			t.ok(pcc == null or (pcc is Vector4 and pcc.w < 0.5), "a painted crown without the bake's clumps keeps its own shade")
		# round 14: the places' site trees (typed toon in the bake) take the flora look; the birch's bark is a FLORA_TEX
		# data read from its own repeating map, solid (no cut-out), a closed part with the bark light
		var sb = Look.world_material({"id": 183, "type": "MeshToonMaterial", "name": "flora", "instanced": true, "map": 6, "color": "#ffffff"})
		t.ok(sb is ShaderMaterial and sb.shader == Look.shader("flora"), "a site tree's trunk gets the flora look, not the toon")
		if sb is ShaderMaterial:
			t.eq(sb.get_shader_parameter("tex_mode"), 2, "the birch bark is read as data")
			t.ok(sb.get_shader_parameter("bark_lin") != null and sb.get_shader_parameter("albedo_lin") == null, "... from the bark sampler")
			t.eq(sb.get_shader_parameter("alpha_scissor"), 0.0, "... solid, no cut-out")
			t.ok(bool(sb.get_shader_parameter("solid")) and is_equal_approx(float(sb.get_shader_parameter("leaf")), 0.0), "... a closed part with the bark light")
		# the web's surface detail (surfaces.js): bark on a tree's trunk, rock on a boulder, none on the leaves
		var ts = trunk.get_shader_parameter("surf") if trunk is ShaderMaterial else null
		t.ok(ts is Vector4 and is_equal_approx(ts.x, 11.0) and is_equal_approx(ts.y, 0.85) and is_equal_approx(ts.w, 1.3), "a trunk carries the bark layer (got %s)" % str(ts))
		t.ok(trunk.get_shader_parameter("surf_tex") is TextureLayered, "the surface library is a texture array")
		var rock = Look.world_material({"id": 119, "type": null, "instanced": true})
		var rs = rock.get_shader_parameter("surf") if rock is ShaderMaterial else null
		t.ok(rs is Vector4 and is_equal_approx(rs.x, 4.0), "a boulder carries the rock layer (got %s)" % str(rs))
		t.ok(rock is ShaderMaterial and bool(trunk.get_shader_parameter("solid")) and bool(rock.get_shader_parameter("solid")),
			"trunks and boulders are closed parts (the normal buffer takes their outward normal)")
		var cs = broad.get_shader_parameter("surf")
		t.ok(cs == null or (cs is Vector4 and cs.y <= 0.0), "crowns carry no surface detail")
	# the countryside's painted crop fields (web flora/fields.js) on the bake's parcel mesh, found from the web's plan
	var fpm = Look.world_material({"id": 0, "name": "flora-fields", "type": "MeshToonMaterial", "color": null})
	t.ok(fpm is ShaderMaterial and bool(fpm.get_shader_parameter("field_paint")) and fpm.get_shader_parameter("field_grid") is Texture2D
		and fpm.get_shader_parameter("field_par") is Texture2D, "the crop fields are painted from the web's plan, not white")
	# the web's surface detail on the baked world and the props (veilhook surfaceOf): the row's kind, paint by default,
	# the drift alone for "none", nothing on textured / flora / terrain materials
	t.eq(Look.surface_of("stone", false, false, ""), "stone", "a tagged kind is kept")
	t.eq(Look.surface_of("", false, false, "wall"), "paint", "an untagged plain material is painted")
	t.eq(Look.surface_of("", true, false, "sign"), "", "... a textured one carries no pattern")
	t.eq(Look.surface_of("none", false, false, ""), "", "\"none\" carries no pattern")
	t.eq(Look.surface_of("", false, false, "flora-fields"), "", "flora / terrain materials carry none")
	var stone_m = Look.world_material({"id": 4, "type": "MeshToonMaterial", "color": "#ffffff", "vertexColors": true, "userData": {"surface": "stone"}})
	var ss = stone_m.get_shader_parameter("surf")
	t.ok(ss is Vector4 and is_equal_approx(ss.x, 3.0) and is_equal_approx(ss.y, 0.85) and is_equal_approx(ss.w, 2.2)
		and stone_m.get_shader_parameter("surf_tex") is TextureLayered, "a baked stone row carries the stone layer (got %s)" % str(ss))
	var family := {"name": "+svc", "type": "MeshToonMaterial", "vertexColors": true,
		"userData": {"surface": "stone", "look": {"rim": 0.22, "wrap": 0.3, "detail": 0.35}}}
	var outcrop = Look.world_material(family)
	t.eq(outcrop.get_shader_parameter("field_layer"), 1, "field stones keep their natural joints")
	t.eq(outcrop.get_shader_parameter("surf").x, 4.0, "a boulder has no masonry courses")
	t.eq(family.userData.look.detail, 0.35, "look setup leaves the shared bake intact")
	family.userData = {"surface": "none", "look": {"rim": 0.3, "wrap": 0.5}}
	t.eq(Look.world_material(family).get_shader_parameter("field_layer"), 2, "cushions carry moss")
	family.userData = {"surface": "stone", "look": {"rim": 0.2, "wrap": 0.3}}
	t.eq(Look.world_material(family).get_shader_parameter("surf").x, 3.0, "cut stone stays cut stone")
	var none_m = Look.world_material({"id": 5, "type": "MeshToonMaterial", "color": "#ffffff", "userData": {"surface": "none"}})
	var ns = none_m.get_shader_parameter("surf")
	t.ok(ns is Vector4 and ns.x < 0.0 and is_equal_approx(ns.y, 0.6), "a \"none\" row keeps the colour drift alone (got %s)" % str(ns))
	# round 17: the surface library with the material grain, and the built world's weathering (wall foot, streaks) on
	# the ground the terrain material hands over, also to materials made before it; none on cloth, none on low
	t.ok(str(Look.surfaces().resource_path).ends_with("surfaces_rich.png"), "the rich surface library is the one in use")
	var plaster_m = Look.world_material({"id": 26, "type": "MeshToonMaterial", "color": "#ffffff", "vertexColors": true, "userData": {"surface": "plaster"}})
	var cloth_m = Look.world_material({"id": 10, "type": "MeshToonMaterial", "color": "#ffffff", "vertexColors": true, "userData": {"surface": "cloth"}})
	var low := not bool(g.quality.get("weathering", true))
	t.ok(low or is_equal_approx(float(plaster_m.get_shader_parameter("weather_k")), 1.0), "a baked plaster row weathers")
	t.ok(cloth_m.get_shader_parameter("weather_k") == null or float(cloth_m.get_shader_parameter("weather_k")) == 0.0, "... cloth does not")
	var gimg := Image.create(4, 4, false, Image.FORMAT_RGBAH)
	var gtex := ImageTexture.create_from_image(gimg)
	var grect := Vector4(-2560, -2560, 5120, 5120)
	var prev_ground = Look._ground
	var prev_rect = Look._ground_rect
	Look.terrain_material(gtex, grect)
	t.ok(low or (plaster_m.get_shader_parameter("ground_field") == gtex and plaster_m.get_shader_parameter("ground_rect") == grect),
		"the terrain's data texture reaches a weathered material made before it")
	if prev_ground:
		Look.terrain_material(prev_ground, prev_rect)
	# the foot shade is now one of several: eaves, balconies and the ground all take their share (wall.gdshaderinc mv_shade)
	t.ok(FileAccess.get_file_as_string("res://render/toon.gdshader").contains("* v_wall.x / PI"), "the wall foot loses sky light")
	# walls and fittings are painted once a frame: NORMAL, which the pass before the picture works out too, stays the mesh's own
	# but where indirect light goes by it
	for wall: String in ["toon", "ornament"]:
		var sh := Shader.new()
		sh.code = FileAccess.get_file_as_string("res://render/%s.gdshader" % wall)
		var bare := RegEx.create_from_string("(?s)#ifdef PAINTED_DEPTH.*?#endif").sub(sh.code, "", true)
		t.ok(bare != sh.code and RegEx.create_from_string("(?m)^\\s*NORMAL\\s*=").search(bare) == null, "render/%s keeps its painted normal for light()" % wall)
		var handed := RegEx.create_from_string("v_bent = (\\w+)").search_all(bare)
		t.ok(not handed.is_empty() and handed.all(func(m): return m.get_string(1) == "normalize"), "... at full length, or a round roof shines in half the width")
		var tier: Dictionary = g.quality
		for indirect in [false, true]:
			g.quality = tier.merged({"sdfgi": indirect, "ssil": false}, true)
			Look.wall_brush(sh)
			t.eq(sh.code.contains("#define PAINTED_DEPTH"), indirect, "... and writes it for the depth pass only where indirect light goes by it")
		g.quality = tier
	var tile_m = Look.world_material({"id": 30, "type": "MeshToonMaterial", "color": "#ffffff", "vertexColors": true, "userData": {"surface": "tile"}})
	t.ok(low or is_equal_approx(float(tile_m.get_shader_parameter("weather_k")), 1.0), "a baked roof weathers like the walls under it")
	t.ok(FileAccess.get_file_as_string("res://render/post.gdshader").contains("pow(max(c, vec3(0.0)), vec3(tone_pow))"), "the post pass takes the AgX look power")
	var tex_m = Look.world_material({"id": 38, "type": "MeshToonMaterial", "color": "#edd2aa", "map": 0, "userData": {}})
	var xs = tex_m.get_shader_parameter("surf")
	t.ok(xs == null or (xs is Vector4 and xs.y <= 0.0), "a textured row carries no detail (got %s)" % str(xs))
	var lt = Look.toon(Color.WHITE, {"surface": "wood", "look": {"detail": 0.5}}).get_shader_parameter("surf")
	t.ok(lt is Vector4 and is_equal_approx(lt.x, 1.0) and is_equal_approx(lt.y, 0.425), "a hand-built wood material: the wood layer at its look's detail (got %s)" % str(lt))
	t.eq(Look.toon(Color.WHITE).get_shader_parameter("surf"), null, "an untagged hand-built material keeps the plain wash")
	# the places' site trees: their leaf tints from the web's placement (the bake keeps none)
	var gold = Look.site_tree_tint(-2372.0, -629.0)
	t.ok(gold is Color and gold.is_equal_approx(Color.html(["cba45b", "d1ad63", "b3a063"][_site_i(-212, -109) % 3]).srgb_to_linear()),
		"a City of Magic courtyard tree west of the core is golden (got %s)" % str(gold))
	var mauve = Look.site_tree_tint(-2214.0, -651.0)
	t.ok(mauve is Color and mauve.r > mauve.g and mauve.b > mauve.g, "an upper courtyard maple is mauve (got %s)" % str(mauve))
	var yard = Look.site_tree_tint(2043.0, -30.0)
	t.ok(yard is Color and yard.is_equal_approx(Color.html("90a56e").srgb_to_linear()), "the hometown yard's front tree keeps its tint")
	t.eq(Look.site_tree_tint(-2371.4, -629.0), null, "no tint off a web site tree's spot")
	var sb := PackedFloat32Array()
	sb.resize(20)
	sb[3] = -2214.0
	sb[11] = -651.0
	sb = Look.site_tree_tints(sb, 20)
	t.ok(is_equal_approx(sb[19], 1.0) and is_equal_approx(sb[16], mauve.r), "the tint lands in the instance's custom data")
	# the foliage atlas with the web's coverage mips (tools/look/gen-flora-mips.mjs): level 0 is the bake's own
	var atl := Look.flora_atlas(5)
	var fa0 := Look._world_texture(5)
	if fa0:
		var im := atl.get_image()
		t.ok(im.has_mipmaps() and im.get_mipmap_count() == 10, "the foliage atlas carries its coverage mips (got %d)" % im.get_mipmap_count())
		var a0 := Image.load_from_file(ProjectSettings.globalize_path("res://assets/world/textures/t5.png"))
		a0.convert(Image.FORMAT_RGBA8)
		var l0 := im.duplicate()
		l0.clear_mipmaps()
		t.ok(l0.get_data() == a0.get_data(), "its level 0 is the bake's atlas (regenerate: node tools/look/gen-flora-mips.mjs)")
	# the forest floor under the crowns (world/woods.gd: it follows the trees, at the plan's 4 m): the terrain and the grass read it
	if FileAccess.file_exists("res://assets/world/world.json"):
		var wt := Look.woodland()
		t.ok(wt != null and wt.get_width() == 1280, "the plan's forest floor loads (1280²)")
		var tm := Look.terrain_material(null, Vector4(-2560, -2560, 5120, 5120))
		t.ok(bool(tm.get_shader_parameter("has_wood")) and tm.get_shader_parameter("wood_tex") == wt, "the terrain lays the forest floor")
	var broom := PlayerProps.broom()
	var plain_props := 0
	for b: MeshInstance3D in broom.find_children("*", "MeshInstance3D", true, false):
		if not (b.material_override is ShaderMaterial):
			plain_props += 1
	t.eq(plain_props, 0, "broom parts are cel")
	broom.free()
	var wand := PlayerProps.travel_wand()
	var grip := wand.get_node("InlaidWood") as MeshInstance3D
	var grip_mat := grip.get_active_material(0) as ShaderMaterial
	t.ok(grip_mat != null and grip_mat.get_shader_parameter("carried") == true, "the wand shares the rider fade")
	wand.free()
	var ep := preload("res://systems/story/client/ep1_props.gd").new(null)
	ep._build_corsage()
	var pin := ep.corsage as MeshInstance3D
	t.ok(pin != null and pin.layers == PlayerSystem.RIDER_LAYER and pin.get_active_material(0).get_shader_parameter("carried") == true,
		"the flowers stay on the collar through a compressed lens and reflection")
	t.ok(pin != null and pin.mesh.get_surface_count() == 1 and pin.mesh.get_aabb().size.z >= 0.02,
		"one sculpted corsage draw including the bells and leaf")
	# Upper chest in bind space. The projecting edge of the braid is
	# 96-101 mm in front of this plane. The knot belongs on the blouse.
	var mount: Transform3D = ep.CORSAGE_XF
	var knot := mount * Vector3(0, 0.012, -0.003)
	t.ok(knot.x > 0.055 and knot.x < 0.083 and knot.z >= 0.084 and knot.z <= 0.095
		and mount.basis.z.x > 0.28, "the knot rests beside the braid on the sloping seam")
	var cluster: AABB = mount * pin.mesh.get_aabb()
	t.ok(cluster.end.y < 0.03 and cluster.position.y > -0.075, "the flowers clear her chin and the waist bow")
	ep.free()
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

	# her cel look as the web draws it (render/cel.gdshader, render/outline.gdshader)
	t.ok(Look.shader("outline").code.contains("abs(PROJECTION_MATRIX[1][1])"),
		"outline width ignores the HDR view's flipped projection (a negative width turned her hair and hat brim black)")
	var her_path := "res://assets/web/models/journey/elaina.glb"
	if ResourceLoader.exists(her_path):
		var e := Actor.create("char_elaina", her_path)
		var by_name := {}
		for r: MeshInstance3D in e.find_children("*", "MeshInstance3D", true, false):
			by_name[str(r.name)] = r
		var mat_of := func(n: String) -> ShaderMaterial:
			return (by_name[n] as MeshInstance3D).get_active_material(0) as ShaderMaterial if by_name.has(n) else null
		var hair: ShaderMaterial = mat_of.call("akari_hair")
		t.ok(hair != null and (hair.get_shader_parameter("cel_q") as Vector4).w > 0.99, "silver hair takes the painted silver look")
		t.ok(hair != null and absf((hair.get_shader_parameter("hair_b") as Vector4).x - 0.074) < 1e-3, "hair band from the model's extras")
		t.ok(hair != null and hair.next_pass == null, "overlapping silver locks use surface ink without an intersecting hull")
		var hat: ShaderMaterial = mat_of.call("akari_witch_hat")
		t.ok(hat != null and absf(float(hat.next_pass.get_shader_parameter("weight")) - 0.12) < 1e-3, "the hat keeps a hairline of ink (x0.12)")
		var face: ShaderMaterial = null
		var fm: MeshInstance3D = by_name.get("akari_face")
		if fm:
			for i in fm.mesh.get_surface_count():
				var fs := fm.get_active_material(i) as ShaderMaterial
				if fs and fs.resource_name == "Face":
					face = fs
		t.ok(face != null and (face.get_shader_parameter("cel_q") as Vector4).w > 0.99 and bool(face.get_shader_parameter("head_rigid")),
			"her face uses the painted key in the head's frame")
		t.ok(face != null and absf(float(face.next_pass.get_shader_parameter("weight")) - 0.45) < 1e-3, "face ink 0.45")
		var coat: ShaderMaterial = mat_of.call("traveller_coat")
		t.ok(coat != null and absf((coat.get_shader_parameter("cel_g") as Vector4).z - 2.0) < 1e-3, "wardrobe cloth takes its own shade hue")
		# r17 surfaces: the coat is wool with its twill on its own UVs, the boots leather, the brass metal, the hat felt
		t.ok(coat != null and int(coat.get_shader_parameter("surf")) == 1, "her coat is wool")
		var ck = coat.get_shader_parameter("surf_k") if coat else null
		t.ok(ck is Vector4 and (ck as Vector4).x > 1.0 and (ck as Vector4).x < 5000.0 and coat.get_shader_parameter("detail_tex") == Look.char_detail(),
			"the coat's twill is laid on its UVs at a size in metres (repeats %s)" % [str(ck)])
		var boot: ShaderMaterial = mat_of.call("elaina_ankle")
		t.ok(boot != null and int(boot.get_shader_parameter("surf")) == 5, "her boots are leather")
		var brass: ShaderMaterial = mat_of.call("elaina_metal")
		t.ok(brass != null and int(brass.get_shader_parameter("surf")) == 6, "her buttons and brooch are metal")
		t.ok(hat != null and int(hat.get_shader_parameter("surf")) == 2, "her hat is felt")
		t.ok(hair != null and int(hair.get_shader_parameter("surf")) == 0 and face != null and int(face.get_shader_parameter("surf")) == 0,
			"hair and face keep their own shading (no cloth surface)")
		t.ok(e.find_child("cel_head", true, false) != null, "the head frame follows the rig")
		t.root.add_child(e)
		await t.frames(2)
		var hx = (by_name["akari_face"] as MeshInstance3D).get_instance_shader_parameter("head_x") if by_name.has("akari_face") else null
		t.ok(hx is Vector4 and absf((hx as Vector4).length() - 1.0) < 0.2, "the face gets the head's frame each frame")
		e.queue_free()
	var broom2 := PlayerProps.broom()
	var bm := broom2.find_children("*", "MeshInstance3D", true, false)
	t.ok(bm.size() == 1 and (bm[0] as MeshInstance3D).mesh.get_surface_count() == 1
		and (bm[0] as MeshInstance3D).mesh.surface_get_array_len(0) > 2000
		and ((bm[0] as MeshInstance3D).mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR,
		"the broom is the web's twig-by-twig mesh, vertex coloured")
	broom2.free()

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
	t.eq(bare.call(-2392.5, -564.5), 0.0, "west wall paving stays clear")
	t.eq(bare.call(-1917.5, -601.5), 0.0, "east wall paving stays clear")
	t.eq(bare.call(2055.0, -24.5), 1.0, "grass grows again 1 m outside the cottage's 9 m box")
	# the web's other clearings (grass.js gGround): settlement plazas, the city's box, the crown ring, the flower sea
	t.eq(bare.call(2205.0, 62.0), 0.0, "the hometown square is bare (raked gravel)")
	t.eq(bare.call(2220.0, 80.0), 0.0, "the hometown's main street is bare")
	t.ok(is_equal_approx(bare.call(2220.0, 95.0), 0.92), "past the hometown's gravel the grass is 8 %% thinner (got %s)" % str(bare.call(2220.0, 95.0)))
	t.eq(bare.call(-2160.0, -500.0), 0.0, "no grass in the city")
	t.ok(is_equal_approx(bare.call(-2160.0, -445.0), 0.92), "grass again outside the city's box (thinned: still in its settlement)")
	t.eq(bare.call(-1250.0, 470.0), 0.0, "no grass inside the crown country's ring")
	t.ok(is_equal_approx(bare.call(-1330.0, 255.0), 0.62), "lower turf under the flower sea")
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
	# the web plants its rice by paddyLayout.js farmWeight, whose shrine is Fran's forest glade (POI.forest), the ground
	# and the grass by the hometown's: a rice bed 64 m from her glade keeps no plants (bare, painted)
	t.eq(Look.plot_at(2154.0, -58.0).kind, "ripe", "web plot grid: a ripe bed near Fran's glade")
	t.eq(farm_bare.call(2154.0, -58.0), 0.0, "... no rice near the glade (web farmWeight's shrine term), no grass on the farm")
	t.eq([Look.paddy_reach({"name": "high"}), Look.paddy_reach({"name": "med"}), Look.paddy_reach({"name": "low"}),
		Look.paddy_reach({"name": "ultra"})], [60.0, 50.0, 38.0, 60.0], "rice to the web's reach per tier (paddies.js profiles)")
	t.eq(Look.paddy_lod({"name": "high"}), [7.2, 21.0, 60.0, 2.0, 5.0], "... with its detail levels: near / mid m, mid / far stride")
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
	# the blades (web grass.js patchGeometry): soft clumps with their distance from the clump centre (cR), 1 in 5 loose, a
	# quarter of those basal leaves; the web's blade levels (widths 1 / .72 / .4 at t 0 / .42 / .76, then the tip)
	var pm: ArrayMesh = Look.grass_patch(0.8, 1040, 3)
	var pa := pm.surface_get_arrays(0)
	var pv: PackedVector3Array = pa[Mesh.ARRAY_VERTEX]
	var puv: PackedVector2Array = pa[Mesh.ARRAY_TEX_UV]
	var n_loose := 0
	var n_basal := 0
	var max_cr := 0.0
	for b in 1040:
		var ky: float = pv[b * 7].y
		n_loose += 1 if ky < -0.5 else 0
		n_basal += 1 if ky < -1.5 else 0
		max_cr = maxf(max_cr, ky)
	t.ok(n_loose > 160 and n_loose < 260, "about 1 in 5 blades loose (%d of 1040)" % n_loose)
	t.ok(n_basal > 30 and n_basal < 90, "about 28 %% of those basal leaves (%d)" % n_basal)
	t.ok(max_cr > 0.95 and max_cr <= 1.0, "clumped blades carry cR 0..1 (max %.2f)" % max_cr)
	t.eq([puv[0], puv[3], puv[4], puv[6]], [Vector2(-1.0, 0.0), Vector2(0.72, 0.42), Vector2(-0.4, 0.76), Vector2(0.0, 1.0)],
		"the web's blade levels")
	var tier := str(G.quality.get("name", "high"))
	t.eq(ring.get_shader_parameter("segs"), 4.0 if tier in ["high", "ultra"] else 3.0, "blade segments match the tier, rice keeps k / segs")
	# the meadow's wild flower sprays (web meadowFlowers.js) ride on the grass rings: wedges of each flower ring, the
	# same ground rules (they get the zones too), one spray per cell
	var fl: Array = []
	for c in grass.get_children():
		if str(c.name).begins_with("Flowers"):
			fl.append(c)
	var fr: Array = Look.FLOWER_RINGS.get(tier, Look.FLOWER_RINGS.high)
	var hearts := fr.filter(func(r): return r[2] < 2.5 * r[0]).size()      # rings that begin within the wedges' common heart
	t.ok(fl.size() >= fr.size() * 4 and fl.size() <= fr.size() * Look.FLOWER_SECTORS + hearts, "the flower rings are in wedges, the sprays at her feet by themselves (%d)" % fl.size())
	var fm: ShaderMaterial = (fl[0] as MultiMeshInstance3D).material_override if fl.size() > 0 else null
	t.ok(fm != null and fm.get_shader_parameter("flowers") == true and fm.shader == Look.shader("grass"),
		"a flower ring is the grass shader in its flower mode")
	t.eq([Look.flower_patch(false).get_faces().size() > 0, (Look.flower_patch(false).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
		(Look.flower_patch(true).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()], [true, 968, 174],
		"seven-sided cupped petals and four-sided distant florets")
	Look.grass_follow(grass, Vector3(2220.0, 19.0, 60.0))
	t.eq(ring.get_shader_parameter("clear_n"), 1, "at home the shader tests only the home's floor")
	if fm:
		# the sprays end inside the grass (74 m on high; beyond, a drift is coloured blade tips and paint on the ground)
		var fn := int(fm.get_shader_parameter("clear_n"))
		var last: Array = fr[-1]
		t.ok(fn >= 1 and is_equal_approx(float(grass.get_meta("reach_flowers", 0.0)), float(last[1]) + 1.5 * float(last[0]) + 3.0),
			"... the flowers the zones out to their own reach (%d)" % fn)
	t.eq(ring.get_shader_parameter("settle_n"), 1, "... the hometown's plaza")
	t.eq((ring.get_shader_parameter("farm") as Vector4).w, 170.0, "... and the farm ring round it")
	var plod := Look.paddy_lod(G.quality)
	t.eq([ring.get_shader_parameter("paddy_reach"), ring.get_shader_parameter("paddy_lod"), ring.get_shader_parameter("paddy_shrine")],
		[Look.paddy_reach(G.quality), Vector4(plod[0], plod[1], plod[3], plod[4]), Look.PADDY_SHRINE],
		"... the tier's rice levels and the rice's own shrine (web POI.forest)")
	# in the City of Magic's square the near rings lie wholly in its bare box: hidden (the shader would clear every
	# blade, but their vertices would still run); back in the meadow every ring shows again
	for at: Vector3 in [Vector3(-2392.5, 33, -564.5), Vector3(-1917.5, 33, -601.5), Vector3(-2190, 90, -1008)]:
		Look.grass_follow(grass, at)
		var count := int(ring.get_shader_parameter("clear_n"))
		t.ok(count > 0 and count <= Look.GRASS_CLEAR_MAX, "only local paving sent to grass rings")
	Look.grass_follow(grass, Vector3(-2157.0, 20.0, -609.0))
	var hid: Array = []
	for c in grass.get_children():
		if not (c as Node3D).visible:
			hid.append(str(c.name))
	t.ok(hid.has("Ring0") and hid.has("Ring1"), "in the city square the bare near rings are hidden (%s)" % ", ".join(hid))
	Look.grass_follow(grass, Vector3(-2157.6, 20.0, -609.0))
	t.ok(not (grass.get_child(0) as Node3D).visible, "... and stay hidden as she walks on")
	Look.grass_follow(grass, Vector3(-455.0, 15.0, 150.0))
	var shown := true
	for c in grass.get_children():
		shown = shown and (c as Node3D).visible
	t.ok(shown, "... and every ring shows in the meadow")
	# from the broom the rings whose blades would be under a pixel are hidden, and come back on the way down
	Look.grass_follow(grass, Vector3(-455.0, 75.0, 150.0), 60.0)
	var tops := {}
	for c in grass.get_children():
		tops[str(c.name)] = (c as Node3D).visible
	var outer := str(grass.get_child(fl[0].get_index() - 1).name)
	t.ok(not tops.Ring0 and tops[outer], "60 m up only the wide rings are drawn (%s)" % str(tops.keys().filter(func(k): return tops[k])))
	Look.grass_follow(grass, Vector3(-455.0, 15.0, 150.0))
	t.ok((grass.get_child(0) as Node3D).visible, "... and near the ground all of them")
	Look.grass_follow(grass, Vector3(-440.0, 21.0, 345.0))          # (out of reach of the fen and of the dew pond, whose waters are zones)
	t.eq(ring.get_shader_parameter("clear_n"), 0, "in the open meadow the shader tests no zone")
	# a wedge's box is as high as its ground, so the view leaves out what lies over, under and beside it
	for at: Vector3 in [Vector3(-455.0, 15.0, 150.0), Vector3(-449.5, 15.0, 144.5), Vector3(900.0, 200.0, -900.0)]:
		Look.grass_follow(grass, at, 0.0, w.ground_span)
		var out := 0
		var tall := 0.0
		for wedge: GeometryInstance3D in grass.get_children():
			var box := wedge.global_transform * wedge.custom_aabb
			tall = maxf(tall, box.size.y)
			var lo: Vector2 = wedge.get_meta("cells_lo")
			var hi: Vector2 = wedge.get_meta("cells_hi")
			for x in range(int(lo.x), int(hi.x) + 1, 3):
				for z in range(int(lo.y), int(hi.y) + 1, 3):
					var foot := wedge.global_position + Vector3(x, 0.0, z)
					foot.y = w.height_at(foot.x, foot.z)
					out += int(foot.y > Look.GRASS_SEA and (not box.grow(-1.0).has_point(foot) or not wedge.visible and not wedge.get_meta("bare", false)))
		t.eq(out, 0, "every blade near %.0f %.0f stands in its wedge's box (the tallest %.0f m)" % [at.x, at.z, tall])
	Look.grass_follow(grass, Vector3(-440.0, 21.0, 345.0))
	t.eq(ring.get_shader_parameter("settle_n"), 0, "in the meadow there is no settlement")
	t.eq((ring.get_shader_parameter("farm") as Vector4).w, 0.0, "... and no farm")
	# the flooded trial lake: the blades stand on the bake's height patch (on the dry field they hung 12 m over the water)
	if w.has_method("set_flooded") and not bool(w.get("flooded")):
		w.set_flooded(true)
		var fr4 = ring.get_shader_parameter("flood_rect")
		t.ok(fr4 is Vector4 and is_equal_approx(fr4.x, 1456.0) and is_equal_approx(fr4.y, -274.0) and fr4.z > 600.0
			and ring.get_shader_parameter("flood_tex") is Texture2D, "flooded, the rings read the lake's height patch (%s)" % str(fr4))
		w.set_flooded(false)
		t.eq(ring.get_shader_parameter("flood_rect"), Vector4.ZERO, "... and the dry field again once it drains")
	var tm = w.get("_terrain_mat")
	t.ok(tm is ShaderMaterial and (tm as ShaderMaterial).shader == Look.shader("terrain"), "the terrain wears the look's shader")
	if tm is ShaderMaterial:
		t.eq(tm.get_shader_parameter("settle_n"), 8, "the terrain paints all eight settlements (web trSettle)")
		t.eq(tm.get_shader_parameter("farm"), Vector4(2220.0, 50.0, 64.0, 170.0), "... and the hometown's farm (web trFarm)")
		t.eq(tm.get_shader_parameter("paddy_reach"), Look.paddy_reach(G.quality) if Look.PADDY_CROPS else 0.0,
			"... and its far rice paint starts where the grass's rice hills end")
		var lawn = tm.get_shader_parameter("lawn_tiles")
		t.ok(tm.get_shader_parameter("has_lawn_tex") == true and lawn is Texture2DArray and lawn.get_layers() == 6
			and lawn.has_mipmaps(), "... and the lawn's detail tiles (the web's GRASS and CLOVER, the short lands' TURF, each with its normals)")
		var cut = tm.get_shader_parameter("rock_tiles")
		t.ok(cut is TextureLayered and cut.get_layers() == 2 and cut.get_width() >= 1024 and cut.has_mipmaps(),
			"... and the hewn rock's two tiles with their mips (node tools/look/gen-facets.mjs, then import)")
	for kind in ["terrain", "grass"]:
		var units := _samplers("res://render/%s.gdshader" % kind, {})
		t.ok(units > 8 and units <= 13, "%s.gdshader keeps to the 13 texture units of the web's renderer (%d)" % [kind, units])
	var pond = water.add_body(-455.0, 330.0, 40.0, 6.0, 6.0, 1.0, true)
	t.eq(ring.get_shader_parameter("clear_n"), 1, "a new water body near the camera clears its grass")
	t.eq(Look.grass_clear_at(w.grass_clear_zones(), -455.0, 330.0, w.height_at(-455.0, 330.0)), 0.0, "no grass under the new pond")
	water.remove_body(pond)
	t.eq(ring.get_shader_parameter("clear_n"), 0, "a removed body gives the grass back")

	# the story seasons (systems/look/seasons.gd): the zone round Fran's glade, its map, the fade, the world's part kinds
	var lk = g.sys("look")
	var zs = lk.get("seasons") if lk else null
	t.ok(zs != null, "the look carries the story seasons")
	if zs == null:
		return
	t.eq(zs.winter + zs.autumn, 0.0, "no story season: the world's own look")
	# chapter one (quest apprentice) active: the story's season shows; the quests' rows are set by hand and put back
	var Q = g.sys("quests")
	var S = g.sys("story")
	var T = S.layer.kit.time if S and S.get("layer") and S.layer.get("kit") else null
	if Q == null or T == null:
		t.fail("the seasons test needs the quests and the story kit's time")
		return
	var qs: Dictionary = Q._quests()
	var kept := {}
	for id in ["apprentice", "mages", "flowers"]:
		kept[id] = qs[id].duplicate(true) if qs.has(id) else null
	var was_season: String = T.season
	var was_free = g.sys("save").flag("story_free") if g.sys("save") else null
	qs["apprentice"] = {"state": "active", "step": 0, "vars": {}}
	T.set_season("winter")
	t.eq(zs.season, "winter", "apprentice + story:season winter → the look's season")
	var zn: Dictionary = zs.zone()
	t.ok(not zn.is_empty() and absf(float(zn.x) - 2077.0) < 8.0 and absf(float(zn.z) + 47.0) < 8.0, "the zone sits on Fran's glade")
	t.ok(float(zn.get("r", 0.0)) > 40.0 and float(zn.get("r", 0.0)) < 70.0, "... and reaches the places of her year")
	await t.frames(3)
	t.ok(zs.winter > 0.0 and zs.winter < 1.0, "a season change fades in (not a pop)")
	g.emit("quest:updated", {"id": "apprentice", "step": 1})
	t.ok(zs.winter > 0.0 and zs.winter < 1.0, "... and a step change in the same chapter keeps the fade going")
	zs.snap()
	t.eq(zs.winter, 1.0, "snap() finishes the fade")
	t.ok(zs.snow_at(2060.0, -24.5) > 0.95, "snow on the porch")
	t.ok(zs.snow_at(2092.0, -40.0) > 0.95, "... and at the stone ring")
	t.eq(zs.snow_at(2220.0, 60.0), 0.0, "none at home (the hometown)")
	var st: Dictionary = zs.stats()
	print("  seasons map %d² texels, %d trees, %d roofs, built in %.1f ms" % [int(st.map), int(st.trees), int(st.roofs), float(st.build_ms)])
	t.ok(int(st.trees) > 10, "the broadleaf trees round the glade drop leaves on the map (%d)" % int(st.trees))
	t.ok(int(st.roofs) >= 1, "Fran's roof keeps the snow off what is under it")
	zs.go("autumn")
	await t.frames(3)
	t.ok(zs.autumn > 0.0 and zs.winter > 0.0, "winter fades into autumn")
	zs.snap()
	t.ok(zs.autumn == 1.0 and zs.winter == 0.0, "... and autumn stands")
	zs.go("spring")
	zs.snap()
	t.eq(zs.winter + zs.autumn, 0.0, "spring is the world's own look")
	# a load: the saved story season (T.season, read back by the kit before game:start) stands at once
	T.season = "autumn"
	zs._on_start({"loaded": true})   # the game:start hook
	t.ok(zs.season == "autumn" and zs.autumn == 1.0, "a load in chapter one restores the saved season's look at once")
	T.season = "winter"
	zs._on_start({"loaded": true})
	t.eq(zs.winter, 1.0, "... winter too")
	# other chapters, free travel: the saved winter stays data, the look is the world's own
	qs["apprentice"] = {"state": "done", "step": 99, "vars": {}}
	qs["mages"] = {"state": "active", "step": 0, "vars": {}}
	zs._on_change({"id": "apprentice"})   # the quest:completed hook (its other listeners keep chapter clocks)
	await t.frames(3)
	t.ok(zs.season == "" and zs.winter > 0.0 and zs.winter < 1.0, "chapter two begins: the winter fades out")
	zs.snap()
	t.eq(zs.winter + zs.autumn, 0.0, "... to the world's own look")
	t.eq(T.season, "winter", "... while the saved season stays")
	zs._on_start({"loaded": true})
	t.eq(zs.winter + zs.autumn, 0.0, "mages + saved winter, loaded: the world's own look")
	qs["mages"] = {"state": "done", "step": 99, "vars": {}}
	qs["flowers"] = {"state": "active", "step": 0, "vars": {}}
	zs._on_start({"loaded": true})
	t.eq(zs.winter + zs.autumn, 0.0, "flowers + saved winter: the world's own look")
	qs["flowers"] = {"state": "done", "step": 99, "vars": {}}
	if g.sys("save"):
		g.sys("save").set_flag("story_free", true)
	g.emit("story:free", {"chapter": 3})
	zs.snap()
	t.eq(zs.winter + zs.autumn, 0.0, "free travel + saved winter: the world's own look")
	# back as it was
	for id in kept:
		if kept[id] == null:
			qs.erase(id)
		else:
			qs[id] = kept[id]
	if g.sys("save"):
		g.sys("save").set_flag("story_free", was_free if was_free != null else false)
	T.set_season(was_season)
	zs.refresh(false)
	if w:
		var conifer: Array = w._season_of("flora_pine1", {"card": false, "rule": {"crown": true}})
		t.eq(conifer[0], "conifer", "pine crowns are conifers (snow on their tiers)")
		t.eq(w._season_of("flora_maple1", {"card": true, "rule": {"crown": true}}), ["broadleaf", 1.0], "maple crowns turn red")
		t.eq(w._season_of("flora_birch_detail", {"card": true, "rule": {"crown": true}})[1], 0.0, "birch crowns turn gold")
		t.eq(w._season_of("flora_broad1", {"card": false, "rule": {}})[0], "trunk", "trunks are trunks")
		t.eq(w._season_of("flora_fern2", {"card": false})[0], "fern", "ferns go copper")
		t.eq(w._season_of("flora_flower1", {"card": false})[0], "plant", "flowers go under the snow")
		t.eq(w._season_of("flora_bush1", {"card": true})[0], "bush", "bushes are dusted")
		t.eq(w._season_of("flora_boulder2", {"card": false})[0], "rock", "boulders take a snow cap")
	var pine_m = Look.world_material({"id": 130, "type": null, "instanced": true, "map": 5, "season": "conifer"})
	t.eq(pine_m.get_shader_parameter("season_kind"), 1, "the flora look takes the part's season kind")
	var crown_m = Look.world_material({"id": 111, "type": null, "instanced": true, "card": true, "map": 5, "season": "broadleaf", "season_hue": 1.0})
	t.eq(crown_m.get_shader_parameter("season_hue"), 1.0, "... and a crown its autumn hue")
	var wall_m = Look.world_material({"id": 3, "type": "MeshToonMaterial", "color": "#ffffff"})
	t.eq(wall_m.get_shader_parameter("season_snow"), 1.0, "the baked world's toon surfaces take the winter's snow")
	t.ok(not Look.toon(Color.WHITE).get_shader_parameter("season_snow"), "hand-built props keep their own")
	# the air (round 10): the world's look shaders write the web's near-faded fog, the characters take the street canyon
	for sn in ["toon", "terrain", "flora", "flora_card", "grass", "cel", "flower_head", "flower_stem", "flower_petal", "crown", "wood", "water", "outline", "falls", "mist"]:
		var code := FileAccess.get_file_as_string("res://render/%s" % (sn + ("_body.gdshaderinc" if sn in ["terrain", "crown"] else ".gdshader")))
		t.ok(code.contains("FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS)"), "%s writes the air with the near fade (mv_air)" % sn)
	# under an overcast day sky the air has no aerial share; its colour comes ready from the sky (sky.gd GREY_AIR: the slate
	# of the deck, so far hills no longer stand blue against it)
	var inc := FileAccess.get_file_as_string("res://render/look.gdshaderinc")
	t.ok(inc.contains("1.2 * (1.0 - ov) * mv_fog.w") and inc.contains("vec3 c = mv_fog_col + scatter;"), "overcast air: no aerial fog, the sky's own slate")
	t.ok(FileAccess.get_file_as_string("res://render/cel.gdshader").contains("mv_ambient_at(nw, key, tint_k, v_wp"), "characters take the City of Magic's street canyon and the lamp pools")
