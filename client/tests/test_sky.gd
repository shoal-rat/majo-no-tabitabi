extends RefCounted
## sky: the cloud palette through the day (day unchanged, dusk warm, night blue-grey under / over the night zenith), and
## the night Moon (its path, the moonlight key, none by day or in the eclipse).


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

	t.eq(S.cloud_v(0.8), 0.0, "cloud palette: noon sun is the sunlit key")
	t.ok(absf(S.cloud_v(S.CLOUD_V_SUN[1]) - 0.38) < 0.001, "cloud palette: golden hour is the early dusk key")
	t.eq(S.cloud_v(0.21), 0.0, "cloud palette: the afternoon sun (17 h) still lights white clouds (r19)")
	t.ok(absf(S.cloud_v(0.0) - 0.72) < 0.001, "cloud palette: the sun on the horizon is the deep dusk key")
	t.eq(S.cloud_v(-0.6), 0.72, "cloud palette: below the horizon the dusk key holds (night blends by `night`)")
	var prev := -1.0
	var mono := true
	for i in 101:
		var v: float = S.cloud_v(0.5 - i * 0.01)
		mono = mono and v >= prev
		prev = v
	t.ok(mono, "cloud palette: v rises as the sun sinks")

	# by day the clouds are the web's sunlit key, exactly as before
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
	t.ok(lit.is_equal_approx(Vector3(1.25, 1.25, 1.25)), "noon: cloud_lit is the sunlit white (%s)" % lit)
	t.ok(sh.is_equal_approx(S._lin(Color8(0x8f, 0xae, 0xd1))), "noon: cloud_sh is the sunlit shade (%s)" % sh)

	# sunset: a warm cast
	sky.set_hour(18.0)
	await t.frames(3)
	lit = sky.sky_mat.get_shader_parameter("cloud_lit")
	t.ok(lit.x > lit.z * 1.15, "sunset: lit crowns are warm (%s)" % lit)

	# night: blue-grey at the web's night-cloud luminance (its sunlit column x NIGHT_DIM), the shader's night dim applied
	sky.set_hour(1.0)
	for i in 10:
		await t.frames(1)
	t.ok(float(sky.weather.get("night", 0.0)) > 0.99, "1 h is deep night")
	lit = Vector3(sky.sky_mat.get_shader_parameter("cloud_lit")) * S.NIGHT_DIM
	sh = Vector3(sky.sky_mat.get_shader_parameter("cloud_sh")) * S.NIGHT_DIM
	var zen: Vector3 = sky.sky_mat.get_shader_parameter("zen_col")
	var old_lit: Vector3 = Vector3(1.25, 1.25, 1.25) * S.NIGHT_DIM
	t.ok(absf(_lum(lit) - _lum(old_lit)) < _lum(old_lit) * 0.03, "night: crowns as bright as the web's night clouds (%.3f vs %.3f)" % [_lum(lit), _lum(old_lit)])
	t.ok(lit.z > lit.x and lit.z < lit.x * 3.0, "night: crowns are blue-grey, not indigo (%s)" % lit)
	t.ok(_lum(lit) > _lum(sh) * 2.0 and _lum(sh) > _lum(zen), "night: moonlit crowns over the bellies, both over the night zenith as on the web (%.3f / %.3f / %.3f)" % [_lum(lit), _lum(sh), _lum(zen)])

	# the night Moon: out at 1 h, lighting its clouds; the land has no night key, as on the web (moonKey 0 at Veil 0)
	t.ok(sky.moon_k > 0.9 and sky.moon_dir.y > 0.2, "1 h: the Moon is up (k %.2f, dir %s)" % [sky.moon_k, sky.moon_dir])
	t.ok(sky.sun.light_energy < 1e-4, "1 h: no key light by night, as on the web (energy %.4f)" % sky.sun.light_energy)
	t.ok(not sky.sun.shadow_enabled, "1 h: no shadow map by night")
	var key: Vector3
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
	var sun_key := Vector3(sky.sun_dir.x, maxf(sky.sun_dir.y, 0.06), sky.sun_dir.z).normalized()
	t.ok(key.dot(sun_key) > 0.9999, "noon: the key light is the sun")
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
		t.ok(clear_t > 0.75 - 0.55 * 0.25 and grey_t < 0.75 - 0.55 * 0.75, "clear days open the sky, grey ones keep their cover (%.3f / %.3f)" % [clear_t, grey_t])
	t.ok(float(sky.LOOKS["soft"]["fog"]) < sky.GREY_FOG, "the clear day's air is thinner than the grey day's")
	# the low sun's palette follows the sun's height: a clear noon is warm weather, never an evening
	if float(sky.info.get("eclipse", 0.0)) < 0.01:
		t.ok(float(sky.info.dusk) < 0.02, "clear noon: no dusk colours (%.2f)" % sky.info.dusk)
		sky.set_hour(17.5)
		await t.frames(3)
		t.ok(float(sky.info.dusk) > 0.75, "half past five: the dusk palette is in (%.2f)" % sky.info.dusk)
		sky.set_hour(12.0)
		await t.frames(3)
	# the deck hangs over every tower by day and comes down with the grey weather; the eye opens in the city's streets only
	t.ok(sky.cloud_deck(0.0) > 250.0 and sky.cloud_deck(1.0) < 100.0, "the clear day's clouds ride high, a grey day's hang low")
	t.eq(sky.canyon_eye(Vector3(0, 5, 0)), 1.0, "open country: the exposure is the sky's own")
	t.ok(sky.canyon_eye(Vector3(sky.CITY.x, 31, sky.CITY.y)) > 1.15 and sky.canyon_eye(Vector3(sky.CITY.x, 80, sky.CITY.y)) == 1.0, "the eye opens in the city's streets, not over its roofs")
	var wt = g.sys("water") if g.has_sys("water") else null
	if wt and wt.get("mirror"):
		var clip: float = sky.air_clip
		t.ok(absf(clip - (float(wt.mirror.level) - float(wt.mirror.CLIP_FOG_DEPTH))) < 1e-4, "air: mv_fog_clip is the water mirror's clip height (%s)" % clip)
