extends RefCounted
## story: the three chapters start to finish, then free travel (chapter routes in tests/story/route_ep1..3.gd, helpers in
## tests/story/route.gd): a new journey at the book; chapter one (Fran's storm, the stars, the spar and the meteor lake,
## the diploma); chapter two (the eclipse lake, the City of Magic, the crash and the lost brooch, Saya's lessons, the
## brooch back, the hat, the parting); chapter three (the woods, the flower girl, the crown town, the grey field, the
## rain, the paper half a year on) and the credits; free travel after it, kept by a save. Each chapter saves and
## continues from the title at three points or more. Then the recollection rematch worn down to "yield" leaving the
## quests and the lake alone, and the other diploma branch (yield → investHeld).
## The player is placed by teleport where a player would travel (flying across the map takes minutes here; the route
## baseline, tools/story/baseline.gd, flies it); every beat itself goes through the real interact, dialogue, broom and
## input paths. Saves go to user://test_story/ only.

const Route = preload("res://tests/story/route.gd")
const TEST_DIR := "user://test_story/"
const ROUTES := ["res://tests/story/route_ep1.gd", "res://tests/story/route_ep2.gd", "res://tests/story/route_ep3.gd"]
const CHAPTERS := ["apprentice", "mages", "flowers"]
const FILE_TIMEOUT := 2400.0   # plays all three expanded chapters end to end (~1100 s of real time on a desktop)

var t
var g
var S
var Q
var P
var sv
var ui
var inp
var cam
var R
var impacts := 0
var _old_dir := ""
var _was_flooded := false
var _home := Vector3.ZERO


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	sv = g.sys("save")
	ui = g.sys("ui")
	inp = g.sys("input")
	cam = g.sys("camera")
	t.ok(S != null and Q != null and sv != null and g.sys("cast") != null and g.sys("interact") != null, "story systems registered")
	if S == null or Q == null or sv == null or P == null:
		return
	g.on("journey:trial-impact", func(_e): impacts += 1)
	_old_dir = sv.dir
	var W = g.sys("world")
	_was_flooded = W != null and W.flooded
	_home = P.pos
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	R = Route.new(t)
	await _journey()
	await _rematch()
	await _alternate()
	# leave the game quiet for the files that follow
	Engine.time_scale = 1.0
	inp.sim_release_all()
	S.spar.reset()
	S.finale.reset()
	if cam:
		cam.release()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"
	# the world as the files that follow expect it: the lake as it was, her back where she stood
	if W and W.flooded != _was_flooded:
		W.set_flooded(_was_flooded)
	P.teleport(_home, true)
	if cam:
		cam.snap()
	await _f(3)


# ---- helpers (the recollection and the other diploma) -----------------------------------------------------------------

func _f(n := 1) -> void:
	await t.frames(n)


func _until(cond: Callable, sec: float) -> bool:
	return await R.until(cond, sec)


func _step() -> String:
	return S.current_id()


func _place(p: Vector3, snap := true) -> void:
	await R.place(p, snap)


func _dismount() -> void:
	await R.dismount()


func _talk(id: String) -> void:
	await R.talk(id)


# ---- the journey: three chapters, then free travel -------------------------------------------------------------------

func _journey() -> void:
	await sv.flow.start_journey("new")
	await _f(10)
	t.eq(_step(), "book", "a new journey starts at the book")
	t.eq(g.mode, "play", "and plays")
	for i in CHAPTERS.size():
		var q: String = CHAPTERS[i]
		t.eq(R.quest(), q, "chapter %d is %s" % [i + 1, q])
		t.eq(S.chapter(), i, "chapter index %d" % i)
		if not ResourceLoader.exists(ROUTES[i]):
			t.fail("route missing: " + ROUTES[i])
			return
		var route = load(ROUTES[i]).new()
		await route.play(R)
		if not Q.is_done(q):
			t.fail("chapter %d (%s) did not end at %s" % [i + 1, q, _step()])
			return
		var saves: int = R.checkpoints.filter(func(c): return c.quest == q).size()
		t.ok(saves >= 3, "chapter %d saved and continued at %d points" % [i + 1, saves])
		var ends = S.story_state().get("clockEnd")
		t.ok(ends is Dictionary and float(ends.get(q, 0.0)) > 0.0, "chapter %d's play time is kept (%s)" % [i + 1, ends])
	t.ok(sv.flag("majo_saya_hat") and sv.flag("majo_brooch") and sv.flag("majo_finished") and sv.flag("majo_paper"),
		"ending flags: hat, brooch, finished, paper")
	await _free_travel("after the credits")
	# free travel is kept by a save
	S.save()
	await sv.flow.start_journey("continue")
	await _f(10)
	await _free_travel("continued")


func _free_travel(when: String) -> void:
	await _until(func(): return sv.flag("story_free") and g.mode == "play", 10.0)
	t.ok(sv.flag("story_free") and g.mode == "play", "%s: free travel, in play (%s)" % [when, g.mode])
	t.eq(S.chapter(), 3, "%s: past the last chapter" % when)
	t.eq(S.clock.key(), "free", "%s: the clock counts free travel apart" % when)
	t.eq(S.story_outfit(), "", "%s: her clothes are hers to pick" % when)
	var j: Array = ui.providers["journal"].call()
	t.ok(not j.is_empty() and str(j[0].get("id", "")) == "free", "%s: the journal leads with free travel" % when)
	for q in CHAPTERS:
		t.ok(Q.is_done(q), "%s: %s done" % [when, q])
	# every activity gate is open: encounters (apprentice done), the clearing trials (mages done), the wilds pages and
	# the stray stars (majo_named), the swimsuits (majo_finished); none waits on a chapter
	t.ok(Q.is_done("apprentice") and Q.is_done("mages") and sv.flag("majo_named") and sv.flag("majo_finished"),
		"%s: encounters, trials, pages, errands and the whole wardrobe are open" % when)
	var W = load("res://systems/player/wardrobe.gd")
	t.ok(W.unlocked("swim_a", sv.flags()) and W.unlocked("swim_b", sv.flags()) and W.unlocked("voile", sv.flags()), "%s: every outfit is hers to pick" % when)


# ---- the recollection and the other diploma ------------------------------------------------------------------------------

func _rematch() -> void:
	if not Q.is_done("mages"):
		return
	var canonical := JSON.stringify(sv.state.quests)
	impacts = 0
	await _dismount()
	await _settle_trial()   # the journey's save leaves her at the bookstall, 790 m off: the trial ground loads first
	await _place(S.anchor("franTrial") + Vector3(0, 0, 0.5))
	await _until(func(): return g.sys("interact").current != null, 3.0)
	inp.sim_tap("interact")
	await _f(6)
	t.ok(S.spar.memory, "the trial ground offers the recollection rematch")
	P.hp = 18.0
	var lowest := 18.0
	Engine.time_scale = 1.0   # normal speed: at 3x a physics step moves a bolt ~1.5 m, enough to pass her by
	# a game-time budget (400 s): a slow machine takes longer, it does not cut the bout short (the old 60 s wall-clock
	# budget was the intermittent "yield" failure: under load the bout was still running when it ran out)
	var hurt: Array = []   # what took her hp in the bout (source/element amount): the failure message names it
	var on_hurt := func(e):
		if e is Dictionary and hurt.size() < 12:
			var src = e.get("source")
			hurt.append("%s/%s %.1f" % [str(src.get("type")) if src is Object and "type" in src else str(src), str(e.get("element")), float(e.get("amount", 0.0))])
	g.on("player:damaged", on_hurt)
	var g0: float = R.game_time()
	var wall := Time.get_ticks_msec() + 900000
	while S.spar.active and R.game_time() - g0 < 400.0 and Time.get_ticks_msec() < wall:
		await _f(1)
		lowest = minf(lowest, P.hp)
	Engine.time_scale = 1.0
	var last = S.spar.last
	t.ok(not S.spar.active and last != null and last.result == "yield" and float(last.taken) > 0.0,
		"worn down to her floor the rematch ends in yield (%s, lowest hp %.1f, hurt by %s)" % [last, lowest, hurt])
	g.off("player:damaged", on_hurt)
	t.ok(int(S.story_state().get("practiceBouts", 0)) >= 1, "the bout is counted")
	t.eq(JSON.stringify(sv.state.quests), canonical, "the rematch leaves the quests alone")
	t.ok(impacts == 0 and g.sys("world").flooded, "and the lake as it is")


## The trial lake drained for the held-diploma branch (set_flooded drops the trial ground's colliders; they stream in
## again over the next frames).
func _drain() -> void:
	g.sys("world").set_flooded(false)
	await _settle_trial()


## The trial ground's physics in before she stands on it (after a lake change, or from the bookstall 790 m away). The
## intermittent "yield … taken 0, hurt by fall 8" was this: the world streams around the camera, which was still at the
## bookstall, so the frame after settle() dropped the trial ground's heightfield again; placed there, she stood on
## nothing while it streamed back in, and under load (frames of 6-8 physics steps) she was 1-3 m down when it came,
## fell through to the out-of-world floor and came back with 8 damage, her damage floor. Now settle() pins the
## position's colliders, they stream around her too, and the player's loading guard holds her on the land meanwhile.
func _settle_trial() -> void:
	var W = g.sys("world")
	var ft: Vector3 = S.anchor("franTrial")
	if W.has_method("settle"):
		W.settle(ft)
		await _until(func(): return W.ground_ready(ft.x, ft.z), 5.0)
	await _f(2)


func _alternate() -> void:
	if not Q.is_done("mages"):
		return
	var finale: Dictionary = sv.state.duplicate(true)
	impacts = 0
	sv.flags().erase("majo_trial_lake")
	await _drain()
	Q.debug_skip_to("apprentice", "duel")
	sv.flags().erase("majo_brooch")
	sv.flags().erase("majo_named")
	await _place(S.anchor("franTrial") + Vector3(-2, 0, 3))
	P.hp = 16.0
	await _f(10)
	t.ok(S.spar.active, "the saved first-episode duel starts again")
	Engine.time_scale = 1.0   # normal speed: at 3x a physics step moves a bolt ~1.5 m, enough to pass her by
	var g0: float = R.game_time()
	var wall := Time.get_ticks_msec() + 900000
	while _step() == "duel" and R.game_time() - g0 < 400.0 and Time.get_ticks_msec() < wall:
		if S.finale.time > 0.85:
			ui.input.press("Enter")
		await _f(2)
	Engine.time_scale = 1.0
	t.ok(impacts == 1 and g.sys("world").flooded, "skipping the finale still makes the lake (impacts %d)" % impacts)
	var v = S.vars()
	t.ok(_step() == "invest" and v is Dictionary and v.get("franResult") == "yield" and float(S.spar.last.taken) > 0.0,
		"the other branch: yield (%s, step %s)" % [S.spar.last, _step()])
	await _talk("invest")
	# the step after invest: the web's promise, or the first client layer step the chapter folders put before it
	var order: Array = Q.defs["apprentice"].steps.map(func(st): return str(st.id))
	var after: String = order[order.find("invest") + 1] if order.has("invest") and order.find("invest") + 1 < order.size() else "promise"
	t.ok(sv.flag("majo_brooch") and sv.flag("majo_named") and _step() == after,
		"the held diploma names her too (investHeld; now at %s, want %s)" % [_step(), after])
	sv.state = finale
	S.save()
