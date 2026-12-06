extends RefCounted
## story: both episodes start to finish (port of the web acceptance tools/acceptance/journey-story.mjs, same
## checkpoints): a new journey at the book; the story's outfits at book / duel / promise / lodge; Fran's trial (the
## storm, the stars, the spar with its lessons skipped by {interact}, the meteor making the trial lake once); the small
## forms after the diploma; the eclipse over the lake; the roof crash and the repair; a save at the lodge continued with
## no spell raised; the course, the brooch back, the hat, the parting, the credits roll back to play; the recollection
## rematch worn down to "yield" leaving the quests and the lake alone; the other diploma branch (yield → investHeld).
## The player is placed by teleport where the web drove her with keys (walking / flying across the map would take
## minutes here); every beat itself goes through the real interact, dialogue, broom and input paths. Combat and magic
## are the story's stand-ins (systems/story/stubs.gd) until those systems land. Saves go to user://test_story/ only.

const TEST_DIR := "user://test_story/"

var t
var g
var S
var Q
var P
var sv
var ui
var inp
var cam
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
	await _first()
	await _last()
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


# ---- helpers ----------------------------------------------------------------------------------------------------------

func _f(n := 1) -> void:
	await t.frames(n)


## wait (game frames) until cond() or `sec` real seconds pass
func _until(cond: Callable, sec: float) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await t.process_frame
	return true


func _step() -> String:
	return S.current_id()


func _place(p: Vector3, snap := true) -> void:
	P.teleport(p, snap)
	if cam:
		cam.snap()
	await _f(3)


func _mount() -> void:
	if not P.on_broom:
		P.mount_broom()
		await _f(4)


func _dismount() -> void:
	if P.on_broom:
		P.dismount_broom("ground")
		await _f(4)


func _fly_to(p: Vector3) -> void:
	await _mount()
	P.teleport(p, false)
	if cam:
		cam.snap()
	await _f(2)


func _outfit(id: String) -> void:
	var want := "elaina" if sv.flag("majo_named") else "apprentice"
	await _until(func(): return P.outfit == want, 8.0)
	t.eq(P.outfit, want, "%s: she wears the story's outfit" % id)


## a talk / object step: stand by its target, press interact, read through the dialogue
func _talk(id: String) -> void:
	var step = S.current()
	await _dismount()
	var p: Vector3 = S.target(step)
	if id != "repair":
		await _place(p + Vector3(0.0, 0.0, 1.6))
	var I = g.sys("interact")
	var offered := await _until(func(): return I.current != null, 4.0)
	t.ok(offered, "%s: interact offered at %s (she is at %s)" % [id, p, P.pos])
	if not offered:
		await _place(p + Vector3(0.6, 0.0, 0.6))
		await _until(func(): return I.current != null, 2.0)
	inp.sim_tap("interact")
	await _f(3)
	for k in 400:
		if _step() != id:
			break
		ui.input.press("Space")
		await _f(3)
	t.ok(_step() != id, "%s: the beat played and the step moved on (now %s)" % [id, _step()])


func _aim_at(target: Vector3) -> void:
	# web T.cam(from, to): the camera looks from her chest at the target, so {cast} flies there
	var from: Vector3 = P.pos + Vector3(0, 1.43, 0)
	var dir := (target - from).normalized()
	P.yaw = atan2(dir.x, dir.z)
	if cam:
		cam.cinematic(from - dir * 0.8 + Vector3(0, 0.1, 0), target, 0.0)
	await _f(2)


func _brooch() -> float:
	return g.sys("cast").accessory_scale(P.actor, "Journey_Brooch")


# ---- episode one and the first part of two (web part "first") -----------------------------------------------------------

func _first() -> void:
	await g.sys("save").flow.start_journey("new")
	await _f(10)
	t.eq(_step(), "book", "a new journey starts at the book")
	t.eq(g.mode, "play", "and plays")
	var count := 0
	while _step() != "" and count < 42:
		count += 1
		var step = S.current()
		var id: String = step.id
		if id == "lodge":
			await _outfit(id)
			S.save()
			t.ok(sv.exists(), "the journey is written at the lodge")
			return
		if id in ["book", "duel", "promise"]:
			await _outfit(id)
		if str(step.get("action", "")) != "":
			await _talk(id)
			if id == "invest":
				# Fran teaches small forms only: thunder and earth at level 1, nothing charged
				var sp: Dictionary = sv.state.spells
				var all_one := true
				for e in ["wind", "water", "fire", "ice", "thunder", "earth"]:
					all_one = all_one and int(sp.get(e, 0)) == 1
				t.ok(all_one, "invest grant: every element at its small form %s" % sp)
				t.ok(sv.flag("majo_named") and sv.flag("majo_brooch"), "named, with the brooch")
				await _f(3)
				t.ok(absf(_brooch() - 1.0) < 0.01, "the brooch shows on her (%s)" % _brooch())
		elif id == "storm":
			await _storm()
		elif id == "practice":
			await _practice()
		elif id == "duel":
			await _bout()
		elif id == "lake":
			await _lake()
		elif id == "wilds":
			var a: Vector3 = S.anchor("wilds")
			await _fly_to(Vector3(a.x + 40.0, S.ground(a.x + 40.0, a.z) + 27.0, a.z))
			await _until(func(): return _step() != "wilds", 3.0)
		elif id == "gate":
			var a: Vector3 = S.anchor("gate")
			await _fly_to(Vector3(a.x, a.y + 3.3, a.z + 2.0))
			await _until(func(): return _step() != "gate", 3.0)
		elif id == "collision":
			var r: Vector3 = S.anchor("roof")
			await _fly_to(Vector3(r.x, r.y + 5.0, r.z + 6.0))
			await _until(func(): return S.busy, 3.0)
			t.ok(S.busy and g.mode == "cutscene", "the roof crash plays as a cutscene")
			for k in 300:
				if _step() != "collision":
					break
				ui.input.press("Space")
				await _f(3)
			t.ok(not sv.flag("majo_brooch"), "the brooch is lost in the crash")
			await _f(2)
			t.ok(_brooch() < 0.01, "and gone from her coat (%s)" % _brooch())
		elif id == "course":
			await _course()
		if _step() == id:
			t.fail("step stuck %s %s mode %s" % [id, S.debug(), g.mode])
			return
	t.fail("episode one ended without reaching the lodge")


func _storm() -> void:
	await _place(S.anchor("franTrial"))
	inp.sim_down("guard")
	var ok := await _until(func(): return _step() != "storm", 20.0)
	inp.sim_up("guard")
	t.ok(ok, "the storm: her guard takes Fran's marks (%s)" % S.debug().progress)


func _practice() -> void:
	for k in 9:
		if _step() != "practice":
			break
		var star: Vector3 = S.target(S.current())
		var q := star + Vector3(0, 0, 6)
		await _place(Vector3(q.x, S.ground(q.x, q.z) + 0.03, q.z))
		await _aim_at(star)
		inp.sim_tap("cast")
		await _f(16)
		var sp = g.sys("spells")
		if sp:   # the real wind has a gesture and a .45 s cooldown: let it land before the next tap (the stub had none)
			await _until(func(): return sp.cooldown("wind", "small") <= 0.0, 2.0)
	if cam:
		cam.release()
	t.eq(_step(), "duel", "the practice: three stars lit with wind")


func _bout() -> void:
	await _place(S.anchor("franTrial") + Vector3(-2, 0, 3))
	Engine.time_scale = 3.0
	var skipped := false
	var saw_guard := false
	var opened := false
	var end := Time.get_ticks_msec() + 120000
	while _step() == "duel" and Time.get_ticks_msec() < end:
		var L = S.spar.lessons
		if not skipped and L.state != null and L.state.shown:
			skipped = true
			inp.sim_release_all()
			await _f(2)
			inp.sim_tap("interact")
			await _f(4)
			t.ok(not L.active and sv.flag("spar_lessons"), "the lessons skip with {interact} (%s)" % [L.state])
		var st = S.spar.stats
		if st == null:
			inp.sim_release_all()
			await _f(1)
			continue
		var fran = S.spar.fran_center()
		if fran is Vector3:
			await _aim_at(fran)
		var near := 99.0
		var Cb = g.sys("combat")   # with combat registered, Fran's bolts are combat's (start_spar), else the stand-ins
		for list in [S.stubs.shots, Cb.shots if Cb and Cb.get("shots") is Array else []]:
			for s in list:
				if s.team == "enemy" and s.get("alive") != false:
					near = minf(near, s.pos.distance_to(P.pos))
		if near < 4.0:
			inp.sim_down("guard")
		else:
			inp.sim_up("guard")
		if P.guarding:
			saw_guard = true
		if st.stage == "opening":
			opened = true
			inp.sim_tap("attack")
		await _f(2)
	inp.sim_release_all()
	Engine.time_scale = 1.0
	if cam:
		cam.release()
	t.ok(saw_guard, "her guard went up against Fran's bolts")
	t.ok(opened, "Fran opened after her spells")
	t.ok(S.vars() == null or _step() != "duel", "the spar ended (%s)" % [S.spar.last])
	t.ok(S.spar.last != null and str(S.spar.last.result) in ["break", "yield", "hold"], "the spar has an outcome (%s)" % [S.spar.last])
	if g.sys("spells") and S.spar.last != null:
		t.ok(float(S.spar.last.get("hits", 0)) > 0.0, "her real spells reach Fran in the stand-in spar (%s hits)" % [S.spar.last.get("hits")])
	t.eq(impacts, 1, "the meteor fell once")
	t.ok(sv.flag("majo_trial_lake") and g.sys("world").flooded, "and made the trial lake")
	t.eq(_step(), "invest", "the diploma comes next")


func _lake() -> void:
	var a: Vector3 = S.anchor("lakeCrossing")
	await _fly_to(Vector3(a.x, S.ground(a.x, a.z) + 21.0, a.z))
	Engine.time_scale = 3.0
	var sky = g.sys("sky")
	var max_eclipse := 0.0
	var end := Time.get_ticks_msec() + 30000
	while _step() == "lake" and Time.get_ticks_msec() < end:
		if sky:
			max_eclipse = maxf(max_eclipse, float(sky.weather.get("eclipse", 0.0)))
		await _f(1)
	Engine.time_scale = 1.0
	t.ok(sv.flag("journey_eclipse_peak") and sv.flag("majo_trial_lake"), "the eclipse peaked over the lake")
	if sky:
		t.ok(max_eclipse >= 0.92, "the sky darkened with it (eclipse %.2f)" % max_eclipse)


func _course() -> void:
	var a: Vector3 = S.anchor("practice")
	await _place(a)
	await _mount()
	inp.sim_move(0.0, 1.0)
	await _f(30)
	for j in 3:
		var goal: Vector3 = S.scenes.hoop_pos(j)
		var nxt: Vector3 = S.scenes.hoop_pos(1 if j == 2 else j + 1)
		var dir := Vector3(nxt.x - goal.x, 0, nxt.z - goal.z).normalized()
		if dir == Vector3.ZERO:
			dir = Vector3.FORWARD
		P.teleport(goal - dir * 2.0, false)
		await _f(2)
		P.teleport(goal + dir * 2.0, false)
		await _f(3)
	inp.sim_move(0.0, 0.0)
	await _until(func(): return _step() != "course", 2.0)
	t.ok(_step() != "course", "the hoop course: three rings flown (%s)" % S.debug().progress)


# ---- continue at the lodge, the rest of episode two (web part "last") ---------------------------------------------------

func _last() -> void:
	if _step() != "lodge":
		return
	await g.sys("save").flow.start_journey("continue")
	await _f(10)
	t.ok(sv.loaded, "continue loads the save")
	t.eq(_step(), "lodge", "continue resumes at the lodge")
	var raised := false
	for k in sv.state.spells:
		raised = raised or int(sv.state.spells[k]) > 1
	t.ok(not raised, "a named save loads with the small forms it had %s" % sv.state.spells)
	var count := 0
	while _step() != "" and count < 30:
		count += 1
		var step = S.current()
		var id: String = step.id
		if id == "lodge":
			await _outfit(id)
		if str(step.get("action", "")) != "":
			await _talk(id)
			if id == "return":
				await _f(2)
				t.ok(sv.flag("majo_brooch") and absf(_brooch() - 1.0) < 0.01, "Saya gives the brooch back (%s)" % _brooch())
			if id == "hat":
				await _f(2)
				var saya = g.sys("cast").actor("saya")
				t.ok(sv.flag("majo_saya_hat"), "the hat is Saya's")
				if saya:
					t.ok(absf(g.sys("cast").accessory_scale(saya, "Journey_ApprenticeHat") - 1.0) < 0.01, "and she wears it")
		elif id == "course":
			await _course()
		if _step() == id:
			t.fail("step stuck %s %s mode %s" % [id, S.debug(), g.mode])
			return
	# the parting at the gate ends episode two: the epilogue and the credits roll, then free travel
	var end_seen := false
	for k in 3000:
		if end_seen and g.mode == "play":
			break
		if g.mode == "ending":
			end_seen = true
			ui.input.press("Enter")
		await _f(2)
	t.ok(end_seen and g.mode == "play", "the credits roll and hand back to play (%s, %s)" % [end_seen, g.mode])
	t.ok(Q.is_done("mages") and Q.is_done("apprentice"), "both episodes are done")
	t.ok(sv.flag("majo_saya_hat") and sv.flag("majo_brooch") and sv.flag("majo_finished"), "ending flags: hat, brooch, finished")
	t.eq(S.chapter(), 2, "chapter 2 (free travel)")


# ---- the recollection and the other diploma ------------------------------------------------------------------------------

func _rematch() -> void:
	if not Q.is_done("mages"):
		return
	var canonical := JSON.stringify(sv.state.quests)
	impacts = 0
	await _dismount()
	await _place(S.anchor("franTrial") + Vector3(0, 0, 0.5))
	await _until(func(): return g.sys("interact").current != null, 3.0)
	inp.sim_tap("interact")
	await _f(6)
	t.ok(S.spar.memory, "the trial ground offers the recollection rematch")
	P.hp = 18.0
	var lowest := 18.0
	Engine.time_scale = 3.0
	var end := Time.get_ticks_msec() + 60000
	while S.spar.active and Time.get_ticks_msec() < end:
		await _f(1)
		lowest = minf(lowest, P.hp)
	Engine.time_scale = 1.0
	var last = S.spar.last
	t.ok(not S.spar.active and last != null and last.result == "yield" and float(last.taken) > 0.0,
		"worn down to her floor the rematch ends in yield (%s, lowest hp %.1f)" % [last, lowest])
	t.ok(int(S.story_state().get("practiceBouts", 0)) >= 1, "the bout is counted")
	t.eq(JSON.stringify(sv.state.quests), canonical, "the rematch leaves the quests alone")
	t.ok(impacts == 0 and g.sys("world").flooded, "and the lake as it is")


func _alternate() -> void:
	if not Q.is_done("mages"):
		return
	var finale: Dictionary = sv.state.duplicate(true)
	impacts = 0
	sv.flags().erase("majo_trial_lake")
	g.sys("world").set_flooded(false)
	Q.debug_skip_to("apprentice", "duel")
	sv.flags().erase("majo_brooch")
	sv.flags().erase("majo_named")
	await _place(S.anchor("franTrial") + Vector3(-2, 0, 3))
	P.hp = 16.0
	await _f(10)
	t.ok(S.spar.active, "the saved first-episode duel starts again")
	Engine.time_scale = 3.0
	var end := Time.get_ticks_msec() + 60000
	while _step() == "duel" and Time.get_ticks_msec() < end:
		if S.finale.time > 0.85:
			ui.input.press("Enter")
		await _f(2)
	Engine.time_scale = 1.0
	t.ok(impacts == 1 and g.sys("world").flooded, "skipping the finale still makes the lake (impacts %d)" % impacts)
	var v = S.vars()
	t.ok(_step() == "invest" and v is Dictionary and v.get("franResult") == "yield" and float(S.spar.last.taken) > 0.0,
		"the other branch: yield (%s, step %s)" % [S.spar.last, _step()])
	await _talk("invest")
	t.ok(sv.flag("majo_brooch") and sv.flag("majo_named") and _step() == "promise", "the held diploma names her too (investHeld)")
	sv.state = finale
	S.save()
