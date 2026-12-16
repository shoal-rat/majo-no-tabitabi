extends RefCounted

func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var a = g.sys("audio")
	var d = a.director
	var sample: AudioStreamWAV = a.Synth.render("canopy", 24000)
	t.ok(not sample.stereo and sample.get_length() > 0.45, "leaves have a dedicated spatial sample")
	t.eq(a.names.canopy.bus, "amb", "crown brushes respect the ambience mix")
	var p = g.sys("player")
	var wx = g.sys("weather")
	var was: Vector3 = p.pos
	var mode: String = g.mode
	g.mode = "play"
	var old_flight: bool = p.on_broom
	var old_age = wx.state.eclipse_age
	var old_want = d.want
	p.on_broom = true
	p.body.global_position = Vector3(120, 1, 400)
	d.want = "flight"
	d._sample_env()
	d._update_ambience()
	t.ok(d.levels.lake > 0.12 or d.levels.river > 0.12, "lapping water over the flooded bend")
	d.env.water_gap = 24.0
	d._update_ambience()
	t.eq(d.levels.lake + d.levels.river, 0.0, "low over a cliff, far above the water below")
	p.body.global_position.y = 14.0
	d._sample_env()
	d._update_ambience()
	t.ok(d.levels.lake + d.levels.river == 0.0 and d.music_target > 0.9, "a few broom lengths above the surface")
	p.body.global_position.y = 130.0
	d._sample_env()
	d._update_ambience()
	for bed in d.levels:
		if bed != "wind":
			t.eq(d.levels[bed], 0.0, "above the ground beds: " + bed)
	t.ok(d.levels.wind > 0.0 and d.levels.wind < 0.25 and d.music_target == 0.0, "only high wind")
	d.want = "battle"
	d._update_ambience()
	t.eq(d.music_target, 1.0, "danger still has a voice")
	d.want = "eclipse"
	wx.state.eclipse_age = 14.0
	d._sample_env()
	t.eq(d.hush, 0.0, "local to the lake")
	p.body.global_position = Vector3(1712, 15, -42)
	for age in [7.0, 13.0, 16.0, 23.0]:
		wx.state.eclipse_age = age
		d._sample_env()
		d._update_ambience()
		t.eq(d.music_target, 0.0 if age in [13.0, 16.0] else 1.0, "totality at %s" % age)
	for side in [-1, 1]:
		var trees := [{"pos": Vector3(side * 2, 0, 0), "height": 9.0}]
		var pass_by: Vector3 = d.crown_pass(Vector3(0, 6, 4), Vector3(0, 6, -4), trees)
		t.eq(signf(pass_by.x), float(side), "a swept crown on the correct side")
		t.ok(not d.crown_pass(Vector3(0, 1, 4), Vector3(0, 1, -4), trees).is_finite(), "no leaf sound under the crown")
	d.hush = 0.0
	d.env.merge({"on_broom": false, "alt": 0.0, "veil": 1.0, "town": 0.0, "rain": 0.0, "wet": 0.0, "mount": 0.0}, true)
	d.want = "night"
	d._update_ambience()
	var clear: float = d.levels.night
	d.env.rain = 0.86
	d._update_ambience()
	var shower: float = d.levels.night
	t.ok(clear >= 0.75 and shower < 0.5 * clear, "a downpour masks field crickets")
	d.want = "battle"
	d._update_ambience()
	t.ok(d.levels.night < 0.45 * shower and d.levels.rain > 0.37 and d.levels.rain < 0.73, "make room for danger while the rain continues")
	d.want = "flight"
	d.env.merge({"on_broom": true, "alt": 20.0, "veil": 0.0, "rain": 0.0, "speed": 17.0}, true)
	d._update_ambience()
	t.ok(d.levels.meadow < 0.42 and d.levels.wind > 0.0, "birds retreat below a cruising broom")
	wx.state.eclipse_age = old_age
	p.body.global_position = was
	p.on_broom = old_flight
	d.want = old_want
	g.mode = mode
	d._sample_env()
	d._update_ambience()
