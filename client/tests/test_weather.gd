extends RefCounted
## Weather (systems/weather): the journey fronts and their share of clear / cumulus / cloudy / showers, the story cues,
## rain at a point and under a roof, the lake clearing, the eclipse's clock and flags, the sky clock on the save's play
## time (same time → same weather), the travelling rain, wet ground, and the elements asking the weather for rain.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	t.ok(g.has_sys("weather"), "weather system registered")
	var W = g.sys("weather")
	var sky = g.sys("sky")
	var sv = g.sys("save")
	var P = g.sys("player")
	if W == null or sky == null or sv == null or P == null:
		t.fail("weather needs sky, save and player")
		return
	for m in ["rain_at", "is_raining_at", "begin_eclipse", "weather_name", "force", "stats", "shots"]:
		t.ok(W.has_method(m), "weather." + m)
	var keep_flags: Dictionary = sv.flags().duplicate(true)
	var keep_time := float(sv.state.get("playTime", 0.0))
	var keep_started: bool = sv.started
	var keep_mode: String = g.mode
	var keep_pos: Vector3 = P.pos
	sv.started = true
	g.mode = "play"

	# ---- the fronts: web numbers and the share of the road's weather (client: ~47 / 33 / 12 / 8 %, about 80 % sunny or
	# partly sunny; the web's ~30 / 40 / 20 / 10 came from cover exponent 1.5)
	t.ok(absf(W.front(0.0, 0.0, 0.0) - (-0.1273)) < 0.001, "front(0, 0, 0) = web value (%.4f)" % W.front(0.0, 0.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var cls := [0, 0, 0, 0]
	var cover_pow: float = g.sys("sky").COVER_POW
	var n := 20000
	for i in n:
		var f: float = W.front(rng.randf_range(-2300.0, 2300.0), rng.randf_range(-700.0, 300.0), rng.randf_range(0.0, 40000.0))
		var rain := smoothstep(0.5, 0.88, f)
		var cover := 0.13 + 0.6 * pow(clampf((f + 1.0) / 2.05, 0.0, 1.0), cover_pow)
		cls[3 if rain > 0.48 else 2 if cover > 0.42 else 1 if cover > 0.25 else 0] += 1
	var share := [float(cls[0]) / n, float(cls[1]) / n, float(cls[2]) / n, float(cls[3]) / n]
	t.ok(share[0] + share[1] > 0.76 and share[0] + share[1] < 0.85, "about 80%% of the road is sunny or partly sunny (%.2f)" % (share[0] + share[1]))
	t.ok(share[0] > 0.38 and share[0] < 0.55, "about 47%% clear (%.2f)" % share[0])
	t.ok(share[1] > 0.26 and share[1] < 0.42, "about 33%% fair cumulus (%.2f)" % share[1])
	t.ok(share[2] > 0.07 and share[2] < 0.17, "about 12%% cloudy (%.2f)" % share[2])
	t.ok(share[3] > 0.04 and share[3] < 0.14, "about 8%% showers (%.2f)" % share[3])
	# a clear period and a thick period at one place differ (web journey-cloud-weather: > .22)
	var lo := 1.0
	var hi := 0.0
	for k in 400:
		var f2: float = W.front(-1200.0, -300.0, k * 60.0)
		var c := 0.13 + 0.6 * pow(clampf((f2 + 1.0) / 2.05, 0.0, 1.0), cover_pow)
		lo = minf(lo, c)
		hi = maxf(hi, c)
	t.ok(hi - lo > 0.22, "clear and thick periods differ at one place (%.2f .. %.2f)" % [lo, hi])

	# ---- story cues by step and place (web prepare())
	t.eq(W._cue_for("storm"), ["testing", 2080.0, -65.0, 205.0], "storm: the testing weather over the trial hill")
	t.eq(W._cue_for("promise"), ["farewell", 2210.0, 10.0, 330.0], "promise: farewell at home")
	t.eq(W._cue_for("gate"), ["arrival", -2160.0, -510.0, 290.0], "gate: arrival over the City of Magic")
	t.eq(W._cue_for("depart"), ["farewell", -2160.0, -510.0, 290.0], "depart: farewell over the city")
	t.eq(W._cue_for("lake"), [], "the lake has no cue (the clearing does it)")

	# ---- the sky clock is the save's play time; the same time gives the same weather
	sv.state["playTime"] = 9000.0
	sv.flags()["journey_sun_offset"] = 120.0
	# Exercise a load immediately after the previous story weather was applied.
	W._stage_t = 0.25
	sky.set_cue({"cover": 0.92, "rain": 0.95}, P.pos.x, P.pos.z, 900.0)
	W._resync()
	await t.frames(3)
	t.ok(W._stage != "~" and float(sky.weather.cover) < 0.91, "reload replaces a stale cue before the first sky snap")
	t.ok(absf(float(sky.time) - 9000.0) < 1.0, "sky clock follows playTime (%.1f)" % sky.time)
	t.ok(absf(float(sky.clock_offset) - 120.0) < 0.001, "clock offset from flags.journey_sun_offset")
	var p0: Vector3 = P.pos
	var a: Dictionary = sky.weather.duplicate()
	sv.state["playTime"] = 30000.0
	await t.frames(3)
	var b: Dictionary = sky.weather.duplicate()
	sv.state["playTime"] = 9000.0
	await t.frames(3)
	var c2: Dictionary = sky.weather.duplicate()
	t.ok(absf(float(a.cover) - float(c2.cover)) < 0.01 and absf(float(a.rain) - float(c2.rain)) < 0.03, "replaying the same time gives the same weather (cover %.3f / %.3f)" % [a.cover, c2.cover])
	var f_a: float = W.front(p0.x, p0.z, 9000.0)
	var f_b: float = W.front(p0.x, p0.z, 30000.0)
	if absf(f_a - f_b) > 0.2:
		t.ok(absf(float(a.cover) - float(b.cover)) > 0.02, "another time, another sky (%.2f vs %.2f)" % [a.cover, b.cover])

	# ---- rain at a point: forced showers round her, the name of the weather
	W.force({"cover": 0.9, "rain": 1.0, "warmth": 0.1, "wind": 1.5})
	await t.frames(4)
	var here: Vector3 = P.pos
	t.ok(W.rain_at(here) > 0.95, "rain_at(Vector3) in pinned showers (%.2f)" % W.rain_at(here))
	t.ok(absf(W.rain_at(here.x, here.z) - W.rain_at(here)) < 0.0001, "rain_at(x, z) = rain_at(Vector3)")
	t.ok(float(W.state.rain) > 0.9, "state.rain follows (%.2f)" % W.state.rain)
	t.eq(W.weather_name(), g.t("world.weather.showers"), "the weather is called showers")
	t.ok(P.rain_at(here) > 0.48, "the climb's slick-rock check sees the rain (player.rain_at)")
	# a roof stops the rain at one point and not the next
	var roof := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 0.5, 6)
	shape.shape = box
	roof.add_child(shape)
	var gy: float = g.sys("world").height_at(here.x + 40.0, here.z) if g.sys("world") else here.y
	g.world_root.add_child(roof)
	roof.global_position = Vector3(here.x + 40.0, gy + 6.0, here.z)
	await t.frames(3)
	t.ok(not W.is_raining_at(here.x + 40.0, here.z), "no rain under a roof")
	var open_x := here.x + 52.0
	for dx in [52.0, 64.0, 28.0, 76.0]:
		if W.is_raining_at(here.x + dx, here.z):
			open_x = here.x + dx
			break
	t.ok(W.is_raining_at(open_x, here.z), "rain beside it")
	var E = g.sys("elements")
	if E and E.has_method("is_raining_at"):
		t.ok(E.is_raining_at(open_x, here.z), "elements.is_raining_at asks the weather (wet status, fires)")
		t.ok(not E.is_raining_at(here.x + 40.0, here.z), "elements: dry under the roof")
	# sheltered: her under the roof hides the travelling rain
	P.teleport(Vector3(here.x + 40.0, gy + 0.05, here.z))
	await _until(t, func(): return bool(W.state.sheltered), 600)
	t.ok(bool(W.state.sheltered), "sheltered under the roof")
	var st: Dictionary = W.stats()
	t.ok(not st.rain_on, "no rain streaks while sheltered")
	P.teleport(Vector3(here.x + 52.0, gy + 0.05, here.z))
	await _until(t, func(): return not bool(W.state.sheltered), 600)
	t.ok(not bool(W.state.sheltered), "out in the open again")
	st = W.stats()
	t.ok(st.rain_on, "the travelling rain falls round the camera")
	t.ok(int(st.rain_drops) >= 1600 and int(st.rain_drops) <= 3200, "rain drops per tier (%d)" % st.rain_drops)
	roof.queue_free()
	# the ground soaks slowly
	var w0 := float(W.state.wet)
	var t0 := Time.get_ticks_msec()
	await _until(t, func(): return Time.get_ticks_msec() - t0 > 300, 2000)
	t.ok(float(W.state.wet) > w0 or w0 >= 0.999, "the ground soaks in the rain (%.3f → %.3f)" % [w0, W.state.wet])
	# the breeze carries the journey wind
	if E and "weather" in E and E.weather:
		t.ok(E.weather.breeze.length() < (2.4 + 1.6 + 0.6) * 1.5 + 0.01, "breeze x the journey wind stays in range")

	# ---- the lake clearing: the eclipse's window over the lake stops even pinned showers
	var f: Dictionary = sv.flags()
	f["majo_trial_lake"] = true
	f["journey_eclipse_running"] = true
	f["journey_eclipse_age"] = 0.0
	f.erase("journey_eclipse_seen")
	f.erase("journey_eclipse_peak")
	t.ok(W.rain_at(1725.0, -48.0) < 0.001, "no rain over the lake while the eclipse runs")
	t.ok(W.lake_clearing(1725.0 + 600.0, -48.0) < 0.001, "the clearing ends 530 m out")
	W.force(null)
	# ---- the eclipse: begin, peak at 14 s, end at 36 s, the sun moved on
	f["journey_eclipse_running"] = false
	t.ok(W.begin_eclipse(), "the eclipse begins over the flooded lake")
	t.ok(not W.begin_eclipse(), "and only once at a time")
	t.ok(bool(f.get("journey_eclipse_running", false)), "journey_eclipse_running")
	f["journey_eclipse_age"] = 13.95
	var max_ecl := 0.0
	await _until(t, func(): return sv.flag("journey_eclipse_peak"), 3000)
	t.ok(sv.flag("journey_eclipse_peak"), "the peak at 14 s sets journey_eclipse_peak")
	t.ok(bool(W.state.lake_scene), "the lake scene holds the staged sun")
	t.ok(sky.lake_scene, "sky.lake_scene")
	f["journey_eclipse_age"] = 16.0
	for i in 30:
		await t.frames(1)
		max_ecl = maxf(max_ecl, float(sky.weather.get("eclipse", 0.0)))
	t.ok(max_ecl >= 0.92, "the sky darkens with it (%.2f)" % max_ecl)
	f["journey_eclipse_age"] = 35.99
	await _until(t, func(): return sv.flag("journey_eclipse_seen"), 3000)
	t.ok(sv.flag("journey_eclipse_seen") and not f.get("journey_eclipse_running", true), "it ends at 36 s: journey_eclipse_seen")
	var expect := (2.69 - 0.85) * 1440.0 / TAU - float(sv.state.get("playTime", 0.0))
	t.ok(absf(float(f.get("journey_sun_offset", 0.0)) - expect) < 1.0, "the staged lake sun becomes the journey sun (offset %.1f)" % f.get("journey_sun_offset", 0.0))
	await t.frames(2)
	t.ok(W.state.eclipse_age == null, "no eclipse age after it")
	t.ok(not W.begin_eclipse(), "seen: it does not begin again")

	# ---- the City of Magic's dry pocket in the cloud deck (sky → mv_cloud_pocket)
	var pocket = RenderingServer.global_shader_parameter_get("mv_cloud_pocket")
	if pocket is Vector4:
		t.ok(Vector2(pocket.x + 2160.0, pocket.y + 520.0).length() < 45.0, "the dry pocket drifts round the city (%.0f, %.0f)" % [pocket.x, pocket.y])

	# ---- the sun-column survey under the deck (web cloud-shafts.js updateMap): centred on the camera's sun foot,
	# drawn again only when something moved; beams on every tier
	if W._col_vp != null:
		var c3 := Camera3D.new()
		t.root.add_child(c3)
		c3.global_position = Vector3(-455.0, 20.0, 150.0)
		var sun0: Vector3 = sky.sun_dir
		var base: float = W._deck_base(sky)
		var n0: int = W._col_updates
		W._col_box.w = 0.0
		W._update_column(sky, c3, base)
		W._update_column(sky, c3, base)
		if sun0.y >= 0.025:
			t.ok(W._col_updates == n0 + 1, "the survey is drawn once, not again while nothing moved (%d)" % (W._col_updates - n0))
			var sbox: Vector4 = W._col_box
			var foot := Vector2(c3.global_position.x, c3.global_position.z) + Vector2(sun0.x, sun0.z) * (maxf(0.0, base - 20.0) / maxf(0.055, sun0.y))
			var uv := (foot - Vector2(sbox.x, sbox.y)) * sbox.z
			t.ok(absf(uv.x - 0.5) < 0.01 and absf(uv.y - 0.5) < 0.01, "the survey is centred on the camera's sun foot (%.3f, %.3f)" % [uv.x, uv.y])
			# the land's cloud shadows read the same survey (render/look.gdshaderinc mv_cloud_shadow, web mvCloudSunAt)
			# (headless the dummy renderer keeps no globals: checked where it renders)
			var gbox = RenderingServer.global_shader_parameter_get("mv_cloud_sun_box")
			if gbox is Vector4:
				t.ok(gbox.is_equal_approx(sbox), "the land's cloud shadows get the survey's box (%s)" % [gbox])
				t.ok(RenderingServer.global_shader_parameter_get("mv_cloud_sun_map") != null, "the land's cloud shadows get the survey map")
		else:
			t.ok(W._col_box.w == 0.0, "no survey with the sun down")
			var gbox0 = RenderingServer.global_shader_parameter_get("mv_cloud_sun_box")
			if gbox0 is Vector4:
				t.ok(gbox0.w == 0.0, "no survey shadows on the land with the sun down")
		c3.queue_free()
	# the clouds before the land: the dome's own picture, for a rider under, in and over the layer alike
	if W._veil_mi != null:
		var same := true
		for map: String in ["cloud_view", "cloud_view_b"]:
			same = same and W._veil_mat.get_shader_parameter(map) != null and W._veil_mat.get_shader_parameter(map) == sky.sky_mat.get_shader_parameter(map)
		t.ok(same, "the land and the dome show one picture of the clouds")
		var keep_cam: Vector3 = P.pos
		# a pass over the whole screen, so no longer than it shows something: not at noon under clouds that hang over all the land
		var bare := 0
		for zi in 320:
			for xi in 320:
				var at := Vector3(xi * 16.0 - 2552.0, 0.0, zi * 16.0 - 2552.0)
				at.y = g.sys("world").height_at(at.x, at.z)
				if at.y > 201.0 and not W.SUMMITS.any(func(b: AABB): return b.has_point(at)):
					bare += 1
		t.eq(bare, 0, "all land over the foot of the clouds lies in one of the summits' boxes")
		f["journey_sun_offset"] = (PI * 0.5 - 0.85) * 1440.0 / TAU - float(sv.state.get("playTime", 0.0))
		# from under the clouds they can only stand before the summits (boxes round them); from among and above them, before all
		for row: Array in [[20.0, 0.2, false], [20.0, 0.8, false], [450.0, 0.2, true], [1200.0, 0.2, true]]:
			W.force({"cover": row[1], "rain": 0.0, "warmth": 0.3, "wind": 1.0})
			P.teleport(Vector3(keep_cam.x, row[0], keep_cam.z), false)   # up there, not set down on the ground below
			W.state.wet = 0.0
			if g.sys("camera"):
				g.sys("camera").snap()
			await t.frames(3)
			t.ok(W._veil_mi.visible == row[2] and W._veil_tops[2].visible != row[2],
				"seen from %.0f m under cover %.1f the clouds stand before %s" % [row[0], row[1], "all the land" if row[2] else "the summits alone"])
		W.force(null)
		P.teleport(keep_cam)
	t.ok(W._beam_steps() >= 6, "beams on every tier (%d steps)" % W._beam_steps())
	# the air's own shadow (web nearbyOcclusion): tested where the web's first sun cascade lies, round her
	t.ok(W._air_taps() >= 2 and W._air_tests() >= 3, "beams test the air's shadow on every tier (%d taps, %d tests)"
		% [W._air_taps(), W._air_tests()])
	var c4 := Camera3D.new()
	t.root.add_child(c4)
	c4.global_position = P.pos + Vector3(0.0, 2.0, 5.0)
	c4.look_at(P.pos, Vector3.UP)
	var ab: Vector4 = W._air_box(c4)
	var off := Vector2(ab.x - P.pos.x, ab.z - P.pos.z)
	t.ok(ab.w in [15.0, 18.0, 24.0] and absf(off.length() - ab.w * 0.3) < 0.01 and off.y < 0.0,
		"the air test box sits round her, pushed along the view (%.1f m, half %.0f m)" % [off.length(), ab.w])
	c4.queue_free()

	# ---- restore
	W.force(null)
	sv.state["flags"] = keep_flags
	sv.state["playTime"] = keep_time
	sv.started = keep_started
	g.mode = keep_mode
	W._resync()
	P.teleport(keep_pos)
	await t.frames(3)


## frames until cond() holds (headless frames can be far shorter than the weather's 0.25 s checks)
func _until(t, cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cond.call():
			return
		await t.frames(1)
