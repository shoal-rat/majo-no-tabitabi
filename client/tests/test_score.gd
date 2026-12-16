extends RefCounted
## Check real world queries and actual MP3 playback, including the story clock.
const Score := preload("res://systems/audio/score.gd")
var g
var A
var D
var t


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	A = g.sys("audio")
	D = A.director
	_library()
	_travel()
	await _playback()


func _library() -> void:
	t.eq(A.music_table.size(), 24, "all 24 moods registered")
	t.eq(A.music_layers.size(), 10, "six exploration and four combat parts")
	var expected := {}
	for id in A.music_table.values() + A.music_layers.values() + Score.CHIMES:
		expected[id] = true
		t.eq(A.path_of(id), Score.DIR + id + ".mp3", "the local recording wins over sync " + id)
		var track = load(A.path_of(id))
		var repeats: bool = id.begins_with("bgm_") and id != "bgm_eclipse"
		t.ok(track is AudioStreamMP3 and track.loop == repeats and track.get_length() > 1.0, "form " + id)
		if repeats:
			t.ok(track.loop_offset == 7.5 and track.get_length() > 60.0, "complete performance with decay " + id)
			t.ok(absf(A._wrap_head(id, track.get_length() + 2.0, track.get_length()) - 9.5) < 0.001, "loop head " + id)
	for f in DirAccess.get_files_at(Score.DIR):
		if f.ends_with(".mp3"):
			t.ok(expected.has(f.get_basename()), "score directory has no unused recordings " + f)
	for id in A.music_layers:
		var base = load(A.path_of(id))
		var part = load(A.path_of(A.music_layers[id]))
		t.eq(base.get_length(), part.get_length(), "frame-aligned " + id)
		t.eq(base.loop_offset, part.loop_offset, "loop-aligned " + id)
	t.ok(A.path_of("amb_lake").begins_with(A.AUDIO_DIR), "keep water ambience")


func _travel() -> void:
	var p = g.sys("player")
	var sky = g.sys("sky")
	var wx = g.sys("weather")
	var world = g.sys("world")
	var flowers = g.sys("story").flowers
	var mode0: String = g.mode
	var old := [p.pos, sky.weather.night, wx.state.rain_here, wx.state.sheltered, flowers.fade, p.on_broom,
		p.speed, p.boosting, D.last_threat, D.hot_until, D.flight_t, D.flight_on, D.page_near, D.named, A.intensity]
	g.mode = "play"
	D.last_threat = -99.0
	D.hot_until = -99.0
	D.page_near = false
	D.flight_on = false
	D.flight_t = 0.0
	p.speed = 0.0
	p.on_broom = false
	sky.weather.night = 0.0
	wx.state.rain_here = 0.0
	wx.state.sheltered = false
	flowers.fade = 0.0
	for row in [["home","home"], ["franDoor","forest"], ["lakeCrossing","lake"], ["gate","town"],
			["snag","wood"], ["flowerGirl","flowers"], ["crownInn","crown"], ["bookstall","sun"]]:
		p.body.global_position = world.anchor(row[0])
		D._sample_env()
		t.eq(D._choose_mood(), row[1], "anchor " + row[0])
		if row[0] == "gate":
			t.ok(D.env.town > 0.9, "the market reaches the actual gate")
	p.body.global_position = world.anchor("home")
	D._sample_env()
	t.eq(Score.layer("bgm_home", D.env, 1.0), 0.0, "room leaves space for the table")
	D._update_ambience()
	t.ok(D.levels.fire > 0.1 and D.levels.meadow < 0.21, "quiet room and nearby grate")
	p.body.global_position = Vector3(2220, 19, 65)
	D._sample_env()
	t.eq(D._choose_mood(), "home", "same piece in the lane")
	t.eq(Score.layer("bgm_home", D.env, 0.0), 1.0, "street ensemble")
	var bells = g.sys("windbells")
	var flags: Dictionary = g.sys("save").flags()
	var id: String = bells.routes[bells.SEA].tags[2]
	var here = flags.get(id)
	flags.erase(id)
	p.body.global_position = bells.routes[bells.SEA].points[2]
	D._sample_env()
	t.eq(D._choose_mood(), "tide", "the old stair has a melody")
	t.eq(Score.layer("bgm_tide", D.env, 1.0), 0.0, "no answer before ringing")
	t.eq(bells.coast_at(bells.ISLE), 0, "do not reveal the light from offshore")
	flags[id] = true
	D._sample_env()
	t.eq(D._choose_mood(), "tide", "keep the phrase when fog lifts")
	t.eq(Score.layer("bgm_tide", D.env, 0.0), 1.0, "lantern answers on the same downbeat")
	for i in [0.25, 0.5, 0.75, 1.0]:
		p.body.global_position = (bells.routes[bells.SEA].points[2] as Vector3).lerp(bells.ISLE, i)
		D._sample_env()
		D.env.alt = 15.0
		t.eq(Score.travel(D.env, "tide", true, false), "tide", "stay with the light in crossing")
		D.env.racing = true
		t.eq(Score.travel(D.env, "tide", true, false), "flight", "a race still has priority")
	t.eq(bells.coast_at(Vector3(222, 15, 700)), 0, "do not annex the whole coast")
	if here == null:
		flags.erase(id)
	else:
		flags[id] = here
	for row in [[-1750,-646,"town"],[-2154,-824,"town"],[-1153,465,"crown"],[2310,73,"home"],[-1235,-286,"ridge"]]:
		var x: int = row[0]
		var z: int = row[1]
		p.body.global_position = Vector3(x,world.height_at(x,z),z)
		D._sample_env()
		t.eq(D._choose_mood(), row[2], "terrace / high pass %s" % str(row))
	p.body.global_position = world.anchor("flowerGirl")
	flowers.fade = 1.0
	D._sample_env()
	t.eq(D._choose_mood(), "ash", "same flower field after its colour drains")
	p.body.global_position = world.anchor("bookstall")
	sky.weather.night = 1.0
	D._sample_env()
	t.eq(D._choose_mood(), "night", "the shipping sky exposes weather.night")
	t.eq(Score.layer("bgm_town", D.env, 1.0), 0.0, "market stalls fall quiet even if combat was hot")
	t.eq(Score.layer("bgm_forest", D.env, 1.0), 0.0, "recorder sleeps")
	D.env.veil = 0.4
	D.env.hour = 6.0
	t.eq(D._choose_mood(), "dawn", "predawn")
	D.env.hour = 18.0
	t.eq(D._choose_mood(), "dusk", "sundown")
	sky.weather.night = 0.0
	wx.state.rain_here = 0.77
	D._sample_env()
	t.eq(D._choose_mood(), "rain", "open rain")
	wx.state.rain_here = 0.35
	D._sample_env()
	t.eq(Score.travel(D.env,"rain",false,false), "rain", "rain has a softer exit threshold")
	wx.state.sheltered = true
	D._sample_env()
	t.eq(D._choose_mood(), "sun", "shelter")
	wx.state.rain_here = 0.0
	D._sample_env()
	D.env.snow = 0.7
	t.eq(D._choose_mood(), "ridge", "winter")
	D._sample_env()
	t.eq(Score.layer("bgm_sun", D.env, 1.0), 0.0, "stand and listen")
	p.speed = 6.0
	D._sample_env()
	t.eq(Score.layer("bgm_sun", D.env, 0.0), 1.0, "walking answer")
	D.page_near = true
	t.eq(D._choose_mood(), "pages", "unfinished trial")
	D.page_near = false
	p.on_broom = true
	p.speed = 15.0
	D._sample_env()
	D._update_flight(0.25)
	t.eq(D.flight_on, false, "no music cut on a short hop")
	for i in 6:
		D._update_flight(0.25)
	t.eq(D._choose_mood(), "flight", "low-skimming cruise")
	t.ok(Score.layer("bgm_flight", D.env, 0.0) < 0.12, "quiet cruise")
	p.body.global_position += 110.0 * Vector3.UP
	D._sample_env()
	t.ok(Score.layer("bgm_flight", D.env, 0.0) > 0.72, "height adds lift")
	p.boosting = true
	D._sample_env()
	t.eq(Score.layer("bgm_flight", D.env, 0.0), 1.0, "boost")
	D._on_enemy_spawned({"enemy":{"pos":p.pos,"aggro":false}})
	t.eq(D._choose_mood(), "flight", "spawning a neutral camp is silent")
	D._on_enemy_spawned({"enemy":{"pos":p.pos,"aggro":true}})
	t.eq(D._choose_mood(), "battle", "alert foe")
	D.named = true
	t.eq(D._choose_mood(), "boss", "guardian")
	var spar = g.sys("story").spar
	var combat = g.sys("combat").spar
	var bout = spar.duel
	var fight = combat.d
	spar.duel = {"story":true}
	combat.d = {"log":{}, "phase":1, "hp":18, "stage":"rest", "pattern":null}
	t.eq(D._choose_mood(), "duel", "story spar")
	D._update_intensity("duel")
	t.eq(A.intensity, 1.0, "second spar movement")
	spar.duel.story = false
	D.hot_until = -99.0
	t.eq(D._choose_mood(), "final", "recollection")
	D._update_intensity("final")
	t.eq(A.intensity, 0.0, "second movement stays quiet in recall")
	combat.d.phase = 2
	D._update_intensity("final")
	t.eq(A.intensity, 1.0, "third recall movement")
	spar.duel = bout
	combat.d = fight
	g.mode = "ending"
	t.eq(D._choose_mood(), "ending", "credits")
	g.mode = mode0
	p.body.global_position = old[0]
	sky.weather.night = old[1]
	wx.state.rain_here = old[2]
	wx.state.sheltered = old[3]
	flowers.fade = old[4]
	p.on_broom = old[5]
	p.speed = old[6]
	p.boosting = old[7]
	D.last_threat = old[8]
	D.hot_until = old[9]
	D.flight_t = old[10]
	D.flight_on = old[11]
	D.page_near = old[12]
	D.named = old[13]
	A.intensity = old[14]
	D._sample_env()


func _playback() -> void:
	var mode0: String = g.mode
	var wx = g.sys("weather")
	var old_age = wx.state.eclipse_age
	var enabled: bool = wx.enabled
	wx.enabled = false
	g.mode = "play"
	wx.state.eclipse_age = 13.0
	D.kick()
	var deadline := Time.get_ticks_msec() + 5000
	var deck = null
	while Time.get_ticks_msec() < deadline and deck == null:
		await t.frames(1)
		for candidate in A._decks:
			if candidate.id == "bgm_eclipse" and candidate.player != null:
				deck = candidate
	t.ok(deck != null, "eclipse has priority in flight")
	if deck != null:
		t.eq(deck.offset, 13.0, "saved eclipse age becomes the actual playback head")
		g.mode = "menu"
		await t.frames(4)
		t.ok(deck.player.stream_paused, "pause holds the eclipse")
		g.mode = "play"
		await t.frames(4)
		t.ok(not deck.player.stream_paused, "resume with the sun")
	wx.state.eclipse_age = old_age
	wx.enabled = enabled
	g.mode = mode0
	D.kick()
	await t.frames(6)
	t.ok(A.music_target != "eclipse", "return to automatic selection")
	t.eq(A.debug().errors, [], "no loading errors")
