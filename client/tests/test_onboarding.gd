extends RefCounted
## onboarding: the journal's notes (web gameplay/onboarding.js) on a journey of its own (saves in user://test_onboarding/
## only). The web's beats are queued; a system's own beat shows only when its moment comes, one card at a time, with the
## task line filled; a dialogue takes the card away and it comes back later; doing it ticks it off (flag tip_<id>, event
## onboarding:tip done) and the next waits the gap; an `after` beat waits for the one before; a beat already done before
## it is asked never shows ("known"); {interact} dismisses a card (skip); a card cut short comes back for the rest of its
## time; hints = false turns them all off. Leaves the
## save state at its defaults and her where she stood (test_player follows and expects no flags).

const TEST_DIR := "user://test_onboarding/"
const OURS := ["probe", "probe_after", "probe_known", "probe_off", "probe_page", "probe_rest", "probe_call"]

var t
var g
var O
var S
var P
var sv
var ui
var inp
var cam


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	O = g.sys("onboarding")
	S = g.sys("story")
	P = g.sys("player")
	sv = g.sys("save")
	ui = g.sys("ui")
	inp = g.sys("input")
	cam = g.sys("camera")
	t.ok(O != null, "onboarding registered")
	if O == null or sv == null or S == null or P == null:
		return
	var old_dir: String = sv.dir
	var old_disabled: bool = sv.disabled
	var home: Vector3 = P.pos
	sv.dir = TEST_DIR
	sv.erase()
	O.evs["earthwall"] = true
	O.s.look_acc = 256.0
	O.s.walk_t = 8.0
	O.s.respawned = true
	await sv.flow.start_journey("new")
	await t.frames(10)
	t.ok(not O.evs.has("earthwall") and O.s.look_acc == 0.0 and O.s.walk_t < 1.0 and not O.s.respawned,
		"an earlier guard, look, fall and walk cannot complete lessons in a new journey")
	t.ok(O.beats.size() >= 15, "the web's beats are queued (%d)" % O.beats.size())
	# the web's own beats out of the way: this run is about the machinery
	for b in O.beats:
		sv.set_flag(O._flag_of(b), true)
	var tips: Array = []
	g.on("onboarding:tip", func(e): tips.append(e))
	var gate := {"open": false, "did": false}
	var card = ui.screens.get("coach") if ui else null

	t.ok(O.add({"id": "probe", "ctx": func(_s): return gate.open, "ev": "test:probe", "max": 120.0,
		"key": "gameplay.tips.sprint"}), "a system queues its own beat")
	t.ok(not O.add({"id": "probe", "ctx": func(_s): return true}), "a duplicate id is refused")
	O.add({"id": "probe_after", "ctx": func(_s): return true, "check": func(_s): return gate.did, "after": ["probe"],
		"max": 120.0, "key": "gameplay.tips.sprint"})
	O.s.gap_t = 0.0
	await t.frames(20)
	t.eq(O.state.cur, null, "nothing before its moment, and the after beat waits for the one before")

	gate.open = true
	t.ok(await _until(func(): return O.state.cur == "probe", 3.0), "its card comes up when its moment comes")
	if card:
		t.ok(card.vis and card.tk.text != "" and card.tk.text.find("{") < 0, "the card shows a filled task (%s)" % card.tk.text)

	inp.sim_down("attack")
	await t.frames(4)
	t.ok(O.state.cur == null and (not card or not card.vis), "casting clears a travel lesson and its dismiss target")
	t.ok(not sv.flag("tip_probe"), "a combat interruption does not acknowledge the lesson")
	inp.sim_up("attack")
	await t.frames(18)
	t.ok(O.state.cur == null, "travel text waits through the gap between casts")
	t.ok(await _until(func(): return O.state.cur == "probe", 4.0), "the interrupted lesson is offered again")

	g.mode = "talk"
	await t.frames(3)
	t.eq(O.state.cur, null, "a dialogue takes the card away")
	t.ok(float(O.state.gap) > 3.0, "and asks again later (%s s)" % O.state.gap)
	g.mode = "play"
	O.s.gap_t = 0.0
	t.ok(await _until(func(): return O.state.cur == "probe", 3.0), "the card comes back after the beat")

	g.emit("test:probe", {})
	await _until(func(): return O.state.cur != "probe", 2.0)
	t.ok(sv.flag("tip_probe"), "done by doing it: flag tip_probe")
	t.ok(_had(tips, "probe", "done"), "event onboarding:tip {probe, done}")
	t.ok(float(O.state.gap) > 10.0, "the next card waits the gap (%s s)" % O.state.gap)

	O.s.gap_t = 0.0
	t.ok(await _until(func(): return O.state.cur == "probe_after", 3.0), "the after beat follows once the one before is done")
	# {interact} dismisses it: away from the book and the people, the card's own hotspot holds the key
	var a: Vector3 = S.anchor("gate")
	P.teleport(a + Vector3(6.0, 0.0, 6.0), true)
	if cam:
		cam.snap()
	var I = g.sys("interact")
	var offered := await _until(func(): return I.current != null and O.s.skip != null and is_same(I.current, O.s.skip.o), 3.0)
	t.ok(offered, "the card offers {interact} to set it aside")
	inp.sim_tap("interact")
	await _until(func(): return O.state.cur == null, 2.0)
	t.ok(sv.flag("tip_probe_after") and _had(tips, "probe_after", "skip"), "dismissed with {interact} (skip)")

	O.add({"id": "probe_known", "ctx": func(_s): return false, "check": func(_s): return true, "max": 10.0})
	await _until(func(): return sv.flag("tip_probe_known"), 2.0)
	t.ok(_had(tips, "probe_known", "known"), "a beat she already did never shows (known)")

	# the pages of the grimoire: the world stands still under them, and still the note is ticked off
	for id in ["map", "journal", "wardrobe"]:
		var row: Dictionary = O.beats.filter(func(b): return b.id == id)[0]
		var ctx: Callable = row.ctx
		row.ctx = func(_s): return true
		O.evs.erase(id)
		sv.set_flag(O._flag_of(row), false)
		O.s.gap_t = 0.0
		t.ok(await _until(func(): return O.state.cur == id, 4.0), "the note on the %s page comes up" % id)
		ui.open_menu(id)
		await t.frames(8)
		ui.screens.menu.close()
		await _until(func(): return O.state.cur == null, 1.0)
		t.ok(_had(tips, id, "done"), "and opening the page is the answer (%s)" % id)
		row.ctx = ctx

	# A contextual defence lesson stays available without stealing the interaction prompt.
	var target: Dictionary = {}
	for b in O.beats:
		if b.id == "earthwall":
			target = b
	if not target.is_empty():
		var ctx = target.ctx
		target.ctx = func(_s): return true
		sv.set_flag(O._flag_of(target), false)
		inp.sim_down("guard")
		O.s.gap_t = 0.0
		await t.frames(5)
		t.ok(O.state.cur == "earthwall" and O._compact, "a timely defensive suggestion is still available")
		t.ok(not card or (not card.ln.visible and card.tk.visible), "only the action line is shown under pressure")
		t.ok(not is_same(I.current, O.s.skip.o), "the hint has no dismiss target in combat")
		inp.sim_up("guard")
		O._close("skip")
		target.ctx = ctx
		O._danger_t = 0.0

	# an old page being taught uses the same card: the journal's notes wait for it
	var T = g.sys("trials")
	if T and T.lessons:
		O.add({"id": "probe_page", "ctx": func(_s): return true, "max": 30.0, "key": "gameplay.tips.sprint"})
		T.lessons.begin("page", "wind", null)
		O.s.gap_t = 0.0
		await t.frames(30)
		t.eq(O.state.cur, null, "no note while a page's lesson has the card")
		T.lessons.end()
		O.s.gap_t = 0.0
		t.ok(await _until(func(): return O.state.cur == "probe_page", 3.0), "and it comes once the lesson is over")
		O._close("skip")

	# cut short by one scene after another, a card does not come back for ever: it asks for the rest of its time
	O.add({"id": "probe_rest", "ctx": func(_s): return true, "max": 8.0, "key": "gameplay.tips.sprint"})
	O.s.gap_t = 0.0
	await _until(func(): return O.state.cur == "probe_rest" and O.s.cur_t > 5.0, 12.0)
	g.mode = "talk"
	await t.frames(3)
	g.mode = "play"
	O.s.gap_t = 0.0
	await _until(func(): return O.state.cur == "probe_rest", 3.0)
	t.ok(O.state.cur == "probe_rest" and O.s.cur_t >= 3.9 and O.s.cur_t < 5.0, "it comes back for its last seconds (%s)" % O.s.cur_t)
	await _until(func(): return sv.flag("tip_probe_rest"), 5.0)
	t.ok(sv.flag("tip_probe_rest"), "and is done with")

	# somebody calls to her on the same card, as Fran does in the chase
	if card:
		O.add({"id": "probe_call", "ctx": func(_s): return true, "max": 60.0, "key": "gameplay.tips.sprint"})
		O.s.gap_t = 0.0
		t.ok(await _until(func(): return O.state.cur == "probe_call" and is_same(I.current, O.s.skip.o), 4.0), "a note is up with its key")
		ui.coach({"who": "fran", "line": "This way!", "dur": 1.2})
		await t.frames(20)
		t.ok(O.state.cur == null and not is_same(I.current, O.s.skip.o), "a call takes the note and its key off the screen")
		O.s.gap_t = 0.0
		await t.frames(20)
		t.ok(O.state.cur == null and card.speaks() and card._line == "This way!", "the note does not talk over the call")
		O.s.gap_t = 0.0
		t.ok(await _until(func(): return O.state.cur == "probe_call", 8.0), "and is back when it is quiet")
		O._close("skip")

	# she got off the broom while the words about steering it were up
	var climb: Dictionary = O.beats.filter(func(b): return b.id == "broom_climb")[0]
	sv.set_flag(O._flag_of(climb), false)
	O.s.cur = climb
	O.s.cur_t = 1.0
	if ui:
		ui.coach({"task": "steer"}, &"onboarding")
	await t.frames(4)
	t.ok(not P.on_broom and O.state.cur == null and (not card or not card.vis), "on foot the words about steering the broom go")
	t.ok(not sv.flag("tip_broom_climb"), "and come back on her next flight")
	sv.set_flag(O._flag_of(climb), true)

	var hints = sv.settings.get("hints", true)
	sv.settings["hints"] = false
	O.add({"id": "probe_off", "ctx": func(_s): return true, "max": 10.0, "key": "gameplay.tips.sprint"})
	O.s.gap_t = 0.0
	await t.frames(40)
	t.eq(O.state.cur, null, "hints = false: no card")
	sv.settings["hints"] = hints

	# leave the game as the files that follow expect it
	var keep: Array = []
	for b in O.beats:
		if not (b.id in OURS):
			keep.append(b)
	O.beats = keep
	O.s.cur = null
	O.s.gap_t = 8.0
	if ui:
		ui.coach({})
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = old_dir
	sv.disabled = old_disabled
	sv.started = false
	sv.reset()
	P.teleport(home, true)
	if cam:
		cam.snap()
	await t.frames(3)


## At least `sec` of the clock and of the game: on a busy machine the frames come slowly.
func _until(cond: Callable, sec: float) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	var left := int(sec * 60.0)
	while not cond.call():
		if left <= 0 and Time.get_ticks_msec() > end:
			return false
		left -= 1
		await t.process_frame
	return true


static func _had(tips: Array, id: String, how: String) -> bool:
	for e in tips:
		if e is Dictionary and e.get("id") == id and e.get("how") == how:
			return true
	return false
