extends RefCounted
## sky: the day's colours (white crowns over blue shade at noon, gold against violet at sunset, silver-blue by night), the
## clouds (their layer, their picture, the grey deck) and the night Moon (its path, its light and shadows on the land, none
## by day or in the eclipse).


static func _lum(c: Vector3) -> float:
	return c.dot(Vector3(0.2126, 0.7152, 0.0722))


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var sky = g.sys("sky")
	var S = sky.get_script()
	var previous: String = g.mode
	for phase in ["title", "play", "menu", "talk", "cutscene"]:
		g.mode = phase
		var hidden: bool = phase in ["title", "menu"]
		t.eq(sky.view.render_target_update_mode, SubViewport.UPDATE_DISABLED if hidden else SubViewport.UPDATE_ALWAYS,
			"pause only the covered world, resume on the first frame of " + phase)
	g.mode = previous

	# The settings panel and restored preferences use the same path.
	var initial_look: String = sky.look_name
	var override = g.params.get("look")
	g.params.erase("look")
	var prefs: Dictionary = g.sys("save").settings.duplicate(true)
	prefs["look"] = "vivid"
	g.emit("settings:changed", prefs)
	t.eq(sky.look_name, "vivid", "the colour option reaches the active viewport")
	prefs["look"] = "unknown"
	g.emit("settings:changed", prefs)
	t.eq(sky.look_name, "soft", "invalid stored colour options stay safe")
	g.params["look"] = "vivid"
	g.emit("settings:changed", prefs)
	t.eq(sky.look_name, "vivid", "capture look overrides the saved look")
	if override == null:
		g.params.erase("look")
	else:
		g.params["look"] = override
	g.emit("settings:changed", g.sys("save").settings)
	sky.set_look(initial_look)

	# the day's colours (day_keys.gd): every row has a colour for every key, and turns from one to the next without a jump
	var K = S.DayKeys
	for row: String in K.ROWS:
		t.eq(K.ROWS[row].size(), K.Y.size(), "day colours: a key for every height of the sun in " + row)
		var top := 0.0
		for c: Vector3 in K.ROWS[row]:
			top = maxf(top, c.length())
		var jump := 0.0
		for i in 220:
			jump = maxf(jump, K.at(row, 0.36 - i * 0.003).distance_to(K.at(row, 0.357 - i * 0.003)))
		t.ok(jump < top * 0.05, "day colours: %s changes smoothly (%.3f of %.2f)" % [row, jump, top])
	t.ok(K.evening(0.5) == 0.0 and K.evening(0.06) == 1.0, "day colours: none of the evening at noon, all of it at sunset")
	var gold: Vector3 = K.at("low_sun", 0.06)
	var far_side: Vector3 = K.at("low_away", 0.06)
	t.ok(gold.x > gold.y * 1.5 and gold.y > gold.z * 4.0, "sunset: the skyline under the sun burns gold (%s)" % gold)
	t.ok(far_side.z > far_side.y * 1.3 and _lum(gold) > _lum(far_side), "sunset: across from it the sky is violet (%s)" % far_side)

	# by day the clouds are white crowns over a blue shade
	sky.set_hour(12.0)
	await t.frames(3)
	# Exercise the LDR path on a headless runner too. Preserve art exposure
	# while the finite-range scene target stores a dimmer picture.
	var scene_exposure: float = sky.env.tonemap_exposure
	sky.env.tonemap_exposure = 0.4
	sky._update(0.0)
	var recovered := float(sky.post_mat.get_shader_parameter("tone_exp")) * 0.4
	t.ok(is_equal_approx(recovered, sky._exp * float(sky.LOOKS[sky.look_name]["exp"])), "the viewport restores highlights before the look")
	sky.env.tonemap_exposure = scene_exposure
	sky._update(0.0)
	var lit: Vector3 = sky.sky_mat.get_shader_parameter("cloud_lit")
	var sh: Vector3 = sky.sky_mat.get_shader_parameter("cloud_sh")
	var foot: Vector3 = sky.sky_mat.get_shader_parameter("cloud_belly")
	var edge: Vector3 = sky.sky_mat.get_shader_parameter("cloud_rim")
	if float(sky.info.overcast) < 0.05:
		t.ok(_lum(lit) > 3.0 and lit.x > lit.z, "noon: the crowns are sunlit, a warm white (%s)" % lit)
		t.ok(sh.z > sh.x * 2.0 and _lum(lit) > _lum(sh) * 5.0 and _lum(sh) > _lum(foot) * 1.5, "noon: a clear blue shade, the foot deeper (%s, %s)" % [sh, foot])
	t.ok(maxf(lit[lit.max_axis_index()], edge[edge.max_axis_index()]) < sky.env.glow_hdr_threshold, "noon: the sun, glints and lamps bloom, a cloud does not")

	# sunset: a warm cast
	sky.set_hour(18.0)
	await t.frames(3)
	lit = sky.sky_mat.get_shader_parameter("cloud_lit")
	sh = sky.sky_mat.get_shader_parameter("cloud_sh")
	t.ok(lit.x > lit.z * 1.15 and sh.z > sh.y, "sunset: lit crowns are warm, their shade violet (%s, %s)" % [lit, sh])

	# night: silver-blue crowns, their shade still over the night zenith
	sky.set_hour(1.0)
	for i in 10:
		await t.frames(1)
	t.ok(float(sky.weather.get("night", 0.0)) > 0.99, "1 h is deep night")
	lit = sky.sky_mat.get_shader_parameter("cloud_lit")
	sh = sky.sky_mat.get_shader_parameter("cloud_sh")
	var zen: Vector3 = sky.sky_mat.get_shader_parameter("zen_col")
	t.ok(lit.z > lit.x and lit.z < lit.x * 3.0, "night: crowns are blue-grey, not indigo (%s)" % lit)
	t.ok(_lum(lit) > _lum(sh) * 2.0 and _lum(sh) > _lum(zen), "night: moonlit crowns over the bellies, both over the night zenith (%.3f / %.3f / %.3f)" % [_lum(lit), _lum(sh), _lum(zen)])

	# the night Moon: out at 1 h, the key of the land and of its clouds: cool, a fraction of the sun's, with one shadow map
	# close round her
	t.ok(sky.moon_k > 0.9 and sky.moon_dir.y > 0.2, "1 h: the Moon is up (k %.2f, dir %s)" % [sky.moon_k, sky.moon_dir])
	var key: Vector3 = sky.sun.transform.basis.z
	t.ok(key.dot(sky.moon_dir) > 0.999, "1 h: the key light comes from the Moon (%s / %s)" % [key, sky.moon_dir])
	var tint: Color = sky.sun.light_color
	t.ok(tint.b > tint.r * 1.3 and float(sky.info.key) > 0.2 and float(sky.info.key) < S.SUN_INTENSITY * 0.25, "1 h: moonlight is cool and faint (%s, %.2f)" % [tint, sky.info.key])
	if int(sky._q.get("shadow_size", 2048)) > 0:
		t.ok(sky.sun.shadow_enabled and sky.sun.shadow_opacity > 0.9, "1 h: the Moon casts shadows")
		t.ok(sky.sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL and sky.sun.directional_shadow_max_distance <= S.MOON_SHADOW_M, "1 h: one shadow map, close round her (%.0f m)" % sky.sun.directional_shadow_max_distance)
	sky._update(0.0)   # the eye settles at once
	var eye_cam: Camera3D = sky.get_viewport().get_camera_3d()
	if eye_cam and S.Hearths.room_at(eye_cam.global_position) < 0:
		t.ok(sky._night_eye > 0.3, "1 h: out of doors dim things lose their hue (%.2f)" % sky._night_eye)
	# at episode two's story night (angle 4.2) it stands where the web's moon billboard stood
	sky.set_hour(4.2 / PI * 12.0 + 6.0)
	await t.frames(2)
	t.ok(sky.moon_dir.distance_to(Vector3(0.22, 0.52, 0.83).normalized()) < 0.01, "story night: the Moon at the web's MOON_DIR (%s)" % sky.moon_dir)
	# set at 5 h (before dawn): no Moon, no moonlight
	sky.set_hour(5.0)
	await t.frames(2)
	t.ok(sky.moon_dir.y < 0.0 and sky.moon_k == 0.0, "5 h: the Moon has set (%s)" % sky.moon_dir)

	# by day: no Moon, the key is the sun exactly as before
	sky.set_hour(12.0)
	await t.frames(3)
	t.eq(sky.moon_k, 0.0, "noon: no Moon")
	key = sky.sun.transform.basis.z
	var sun_key := Vector3(sky.sun_dir.x, maxf(sky.sun_dir.y, S.KEY_LOW), sky.sun_dir.z).normalized()
	t.ok(key.dot(sun_key) > 0.9999, "noon: the key light is the sun")
	t.ok(sky.sun.directional_shadow_max_distance == float(sky._q.get("shadow_distance", 200.0)), "noon: the day's shadow maps are back")
	# the eclipse keeps its own Moon by the sun, and the night Moon stays out of it
	sky.set_eclipse(14.0)
	await t.frames(2)
	t.ok(sky.moon_dir.dot(sky.sun_dir) > 0.99 and sky.moon_k == 0.0, "eclipse: the Moon is by the sun, no night Moon (%.4f)" % sky.moon_dir.dot(sky.sun_dir))
	sky.set_eclipse(null)
	await t.frames(2)
	t.ok(sky.moon_dir.dot(sky.sun_dir) < 0.5, "after the eclipse: the Moon is back on its path")

	# the air (round 10): the look shaders draw the env fog with the web's near fade from mv_fog (key + fog_d); past
	# 100 m it is the environment's fog (fog_d x2.2)
	sky.set_hour(12.0)
	await t.frames(3)
	var fog: Vector4 = sky.air   # what went to mv_fog (the headless renderer reads no globals back)
	t.ok(absf(fog.w * 2.2 - sky.env.fog_density) < 1e-7 and fog.w > 0.0, "air: mv_fog.w is fog_d, the env fog its x2.2 (%s / %s)" % [fog.w, sky.env.fog_density])
	t.ok(Vector3(fog.x, fog.y, fog.z).dot(sky.sun.transform.basis.z) > 0.9999, "air: mv_fog.xyz points at the key light")
	# round 17 (clear air, saturated grade): by day the post pass takes the day grade's AgX look power; the soft look's
	# air is lighter than the web's x1.3, with no white haze and its distance tinted toward the horizon blue
	if sky.look_name == "soft":
		var tp = sky.post_mat.get_shader_parameter("tone_pow")
		t.ok(tp != null and absf(float(tp) - float(sky.GRADES["soft_sun"]["pow"])) < 0.05, "noon: the post pass takes the day grade's look power (%s)" % tp)
	t.ok(float(sky.LOOKS["soft"]["fog"]) < 1.0 and float(sky.LOOKS["soft"]["haze"]) == 0.0 and float(sky.LOOKS["soft"]["blue"]) > 0.0, "soft look: clear air, no white haze, a blue distance")
	for gn in sky.GRADES:
		t.ok(sky.GRADES[gn].has("pow"), "grade %s has a look power" % gn)
	# round 18 (bolder clear day): the soft look's clear sky has a deeper zenith and a cyan-blue horizon, a clear day
	# keeps more open sky (a higher cover threshold) and a grey day keeps the round 17 air
	if sky.look_name == "soft":
		var ov := float(sky.info.get("overcast", 1.0))
		if ov < 0.05:
			var hc: Vector3 = sky.sky_mat.get_shader_parameter("hor_col")
			t.ok(hc.distance_to(sky.CLEAR_HOR) < 0.08, "clear noon: the horizon is the clear cyan-blue (%s)" % hc)
		var clear_t: float = sky._cloud_field(sky.time, 0.2, 0.0).x
		var grey_t: float = sky._cloud_field(sky.time, 0.8, 0.0).x
		t.ok(clear_t > 0.62 and grey_t < 0.32, "clear days open the sky, grey ones keep their cover (%.3f / %.3f)" % [clear_t, grey_t])
	t.ok(float(sky.LOOKS["soft"]["fog"]) < sky.GREY_FOG, "the clear day's air is thinner than the grey day's")
	# the low sun's palette follows the sun's height: a clear noon is warm weather, never an evening
	if float(sky.info.get("eclipse", 0.0)) < 0.01:
		t.ok(float(sky.info.dusk) < 0.02, "clear noon: no dusk colours (%.2f)" % sky.info.dusk)
		sky.set_hour(17.5)
		await t.frames(3)
		t.ok(float(sky.info.dusk) > 0.75, "half past five: the dusk palette is in (%.2f)" % sky.info.dusk)
		sky.set_hour(12.0)
		await t.frames(3)
	# the clouds' layer: towers high over the land by day, a deck over the hills and the city's towers on a grey one, and the
	# broom's ceiling over both
	t.ok(sky.cloud_deck(0.0) > 300.0 and sky.cloud_deck(1.0) > 180.0 and sky.cloud_deck(1.0) < sky.cloud_deck(0.0) - 80.0, "the clear day's clouds ride high, a grey day's hang lower but clear of the hills")
	t.ok(sky.cloud_depth(0.0) > 600.0 and sky.cloud_depth(1.0) < 200.0, "the clear day's clouds are towers, a grey day's a deck")
	var ceiling: float = load("res://systems/player/broom.gd").MAX_Y
	t.ok(sky.cloud_deck(0.0) + sky.cloud_depth(0.0) < ceiling - 200.0, "a broom at its ceiling looks down on every crown")
	t.ok(ProjectSettings.has_setting("shader_globals/mv_cloud_depth"), "the layer's depth is a shader global")
	var solid := FileAccess.get_file_as_string("res://systems/weather/cloud_density.gdshaderinc")
	t.ok(solid.contains("#define CLOUD_Y mv_cloud.y") and solid.contains("#define CLOUD_H mv_cloud_depth"), "every pass takes the layer from the globals")
	var white: float = _const_of("res://systems/weather/cloud_look.gdshaderinc", "CLOUD_WHITE")
	t.ok(white > 3.0 and white < sky.env.glow_hdr_threshold, "no cloud blooms by day, however bright (%.1f < %.1f)" % [white, sky.env.glow_hdr_threshold])
	# one picture of them for the dome and for what stands in front of the land, at a share of the view's size
	var clouds = sky.clouds
	var billow: ImageTexture3D = clouds.get_param("cloud_billow")
	t.ok(billow != null and billow.get_width() == 96 and billow.get_depth() == 96 and billow.has_mipmaps(), "the clouds' lobes are there with their far steps")
	var heads: ImageTexture3D = clouds.get_param("cloud_solid")
	t.ok(heads != null and heads.get_width() == 384 and heads.get_height() == 24 and heads.get_depth() == 384, "the clouds' heads are there, a tile of 12 km")
	t.ok(clouds.get_param("cloud_plan") != null and sky.banks.mat.get_shader_parameter("cloud_solid") != null, "and the grey deck's plan and the giants' heads")
	var pics: Array[Texture2D] = clouds.pictures()
	t.ok(sky.sky_mat.get_shader_parameter("cloud_view") == pics[0] and sky.sky_mat.get_shader_parameter("cloud_view_b") == pics[1], "the dome shows the clouds' picture")
	t.ok(sky.sky_mat.get_shader_parameter("cloud_banks") == sky.banks.get_texture(), "and the giants on the horizon behind it")
	_picture(t, load("res://systems/weather/cloud_view.gd"))
	# a grey day: slate clouds, a skyline paler than its deck, no giants; over the deck the sun shines on white ones
	var grey_sh: Vector3 = S.cloud_col("sh", 0.8, 1.0)
	t.ok(_lum(grey_sh) < _lum(S.cloud_col("sh", 0.8, 0.0)) * 0.5 and grey_sh.z < grey_sh.x * 2.0, "a grey deck is slate, not blue (%s)" % grey_sh)
	t.ok(_lum(S.GREY_HOR) > _lum(grey_sh) * 3.0, "under it the skyline is pale")
	t.eq(sky.in_streets(Vector3(0, 5, 0)), 0.0, "open country: the exposure is the sky's own")
	t.ok(sky.in_streets(Vector3(sky.CITY.x, 31, sky.CITY.y)) > 0.9 and sky.in_streets(Vector3(sky.CITY.x, 80, sky.CITY.y)) == 0.0, "the eye opens in the city's streets, not over its roofs")
	var wt = g.sys("water") if g.has_sys("water") else null
	if wt and wt.get("mirror"):
		var clip: float = sky.air_clip
		t.ok(absf(clip - (float(wt.mirror.level) - float(wt.mirror.CLIP_FOG_DEPTH))) < 1e-4, "air: mv_fog_clip is the water mirror's clip height (%s)" % clip)


static func _const_of(path: String, name: String) -> float:
	var m := RegEx.create_from_string("const float " + name + " = ([0-9.]+)").search(FileAccess.get_file_as_string(path))
	return float(m.get_string(1)) if m else -1.0


## The clouds' picture built up over time: a share of the view, a ninth of its rays a frame, two pictures in turn, all of
## it afresh after a cut.
func _picture(t, View) -> void:
	var v = View.new()
	v.over_time = true
	var cam := Camera3D.new()
	t.root.add_child(cam)
	cam.position = Vector3(0, 400, 0)
	var fresh := func(i: int): return v._mat(v._kept[i]).get_shader_parameter("fresh")
	var a: int = v.follow(cam, Vector2(1920, 1080), Vector2.ZERO)
	t.eq(v.size, Vector2i(960, 540), "the clouds' picture is half the view's size")
	t.eq(v._rays.size, Vector2i(320, 180), "a frame draws a ninth of it")
	t.ok(fresh.call(a), "the first picture is drawn whole")
	var other: int = v.follow(cam, Vector2(1920, 1080), Vector2.ZERO)
	t.ok(a != other and v.pictures()[a] != v.pictures()[other], "two pictures in turn, each built on the other")
	t.ok(not fresh.call(other) and v._kept[a].size == v.size and v._kept[other].size == v.size, "the next one carries the last over")
	cam.position.z = -1.0
	var b: int = v.follow(cam, Vector2(1920, 1080), Vector2(3.0, 0.0))
	var moved: Vector3 = v._mat(v._kept[b]).get_shader_parameter("moved")
	t.ok(moved.is_equal_approx(Vector3(3.0, 0.0, -1.0)), "by the way of the camera and of the wind (%s)" % moved)
	# what stood ahead of the last camera is found where it stood in the last picture: the middle
	var m: ShaderMaterial = v._mat(v._kept[b])
	var ahead := Vector3(0.0, 0.0, -500.0)
	var w := ahead.dot(m.get_shader_parameter("was_w"))
	t.ok(absf(ahead.dot(m.get_shader_parameter("was_u")) / w - 0.5) < 1e-4 and absf(ahead.dot(m.get_shader_parameter("was_v")) / w - 0.5) < 1e-4, "the last camera's middle is the middle of its picture")
	# nine frames send a ray through the middle of every pixel (cloud_view.gdshader: uv * grid.xy + grid.zw), here of the first block
	var met := {}
	for i in 9:
		var kept: ShaderMaterial = v._mat(v._kept[v.follow(cam, Vector2(1920, 1080), Vector2.ZERO)])
		var grid: Vector4 = v._mat(v._rays).get_shader_parameter("grid")
		var ray := Vector2(0.5 / 320.0 * grid.x + grid.z, 0.5 / 180.0 * grid.y + grid.w) * Vector2(v.size)
		if ray.is_equal_approx(kept.get_shader_parameter("turn") + Vector2(0.5, 0.5)):
			met[Vector2i(ray)] = true
	t.eq([met.size(), v._mat(v._kept[0]).get_shader_parameter("block")], [9, 3], "in nine frames every pixel has had its ray")
	cam.position.x = 500.0
	t.ok(fresh.call(v.follow(cam, Vector2(1920, 1080), Vector2.ZERO)), "after a cut it starts afresh")
	t.ok(fresh.call(v.follow(cam, Vector2(1600, 900), Vector2.ZERO)), "and in a new size")
	v.over_time = false
	v.follow(cam, Vector2(1280, 720), Vector2.ZERO)
	t.eq(v._rays.size, Vector2i(640, 360), "without the past every ray is drawn every frame")
	v.free()
	cam.free()
