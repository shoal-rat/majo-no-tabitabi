extends RefCounted
## The porch is playable with no sound and no custom camera. Check
## meter timing independent of framerate, then the real interaction.
const Route := preload("res://tests/story/route.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Song := preload("res://systems/story/client/cottage_song.gd")
const TEST_DIR := "user://test_apprentice_song/"
const STEP := "c_e1_day22"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var folder: String = r.sv.dir
	var disabled: bool = r.sv.disabled
	r.sv.dir = TEST_DIR
	r.sv.disabled = false
	r.sv.erase()
	_score(r)
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to("apprentice", STEP)
	await r.f(12)
	var b = Stage.of(r.S)
	if await Lesson._start(r, STEP, Lesson._task_on(r, "rhythm")):
		await _play(r, b)
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.ok(b._rhythm == null and not r.S.busy, "no voice from the last journey")
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false


func _score(r) -> void:
	var s = Song.new()
	# Mix 6% more slowly than the nominal video clock. Wrap twice.
	s._latency = 0.052
	for i in range(1, 1801):
		var raw := i * 0.94 / 60.0
		s._advance(1.0 / 60, fposmod(raw, Song.PERIOD * 16.0), 0.0)
	r.ok(absf(s.elapsed - (28.2 - s._latency)) < 0.01, "sync to the audible beat through output latency and loops")
	s = Song.new()
	for i in 60:
		s._advance(1.0 / 60, 0.0, 0.0)
	r.ok(is_equal_approx(s.elapsed, 1.0), "muted play without a mix cursor")
	r.ok(s.Hum.loop and absf(s.Hum.get_length() - s.PERIOD * 16.0) < 0.001, "four bars loop cleanly")
	r.ok(not s.Tap.loop and s.Tap.get_length() < 0.28, "a tap leaves space for the second hand")
	s.playing = true
	for i in 8:
		s.elapsed = 83.0 * s.PERIOD + i / 90.0
		s.judge()
	r.ok(s.n == 8 and s.good == 1, "a flurry completes the task without scoring a beat eight times")
	for hz in [20, 30, 60, 120]:
		s = Song.new()
		s.playing = true
		for i in 8:
			s.elapsed = floorf((i + 15) * s.PERIOD * hz) / hz
			s.judge()
		r.ok(s.mask == 255 and s.good == 8, "eight clear beats at %d Hz spanning the loop" % hz)
	s = Song.new()
	s.playing = true
	s.elapsed = s.PERIOD * 0.5
	r.ok(not s.judge() and s.n == 1 and s.pulse() == 0.0, "odd timing has its own response")


func _play(r, b) -> void:
	var card = G.sys("ui").scr("coach")
	var song = b._rhythm
	await r.wait(0.55)
	r.ok(card._beat.visible and card._beat.phrase == song, "the dots and the sound have a single conductor")
	r.ok(song._voices.bus == &"Voice" and song._tap.bus == &"Sfx" and song._voices.playing, "hum and cloth follow the settings")
	r.ok(b.P().pos.distance_to(song.centre + Song.REST_AT) < 0.1, "both feet behind the bench")
	r.ok(b.P().actor.reach.R != null and b.P().actor.reach.L != null, "two hands over the rail")
	var clock: float = song.elapsed
	var previous = G.mode
	G.mode = "menu"
	await r.f(19) # the game clock can be suspended in a menu
	r.ok(song._voices.stream_paused and is_equal_approx(song.elapsed, clock), "reading the journal pauses the beat")
	G.mode = previous
	await r.wait(0.084)
	r.ok(song.elapsed > clock and not song._voices.stream_paused, "resume from the same beat")
	for i in 8:
		r.inp.sim_tap("interact")
		# sim_tap releases on a physics timer, independent of render FPS.
		await r.wait(0.115)
	r.ok(song.n == 8 and song.good <= 3, "tapping without listening is also accepted (%s, %s)" % [song.n, song.good])
	await r.read(func(): return r.step() != STEP)
	r.ok(r.step() != STEP and b.lget("ep1_back") == "odd", "the teacher still replies to a different rhythm")
	r.ok(b._rhythm == null and not song.playing and not is_instance_valid(song._voices), "a clean musical exit")
	r.ok(b.P().actor.reach.R == null and b.P().actor.reach.L == null, "both hands are free for the next wind spell")
