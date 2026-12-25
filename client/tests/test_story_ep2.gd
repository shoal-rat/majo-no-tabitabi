extends RefCounted
## story ep2: episode two 「魔法使之国」 start to finish as the web plays it (web 079f11a, quest "mages", 30 steps;
## port of the web acceptance journey-story-input.js for these steps). A new journey jumps to the lake with what episode
## one leaves (the grants, the trial lake), then tests/story/route_ep2.gd plays every step through the real interact,
## dialogue, broom, spell and input paths: the eclipse, the gate, the four roof plaques, the crash, the repair and the
## heal, the inn by its roof window and ladder, the night search of four glints, the five-ring course, the stop ring and
## the let-go lessons twice each, wind at the bottle, three residents, the old witch's coin, the brooch back, the hat, the
## dawn and the parting. Save points on the way are continued from the title (R.checkpoint). Saves in
## user://test_story_ep2/ only; the lake, her place and the input are left as they were.

const TEST_DIR := "user://test_story_ep2/"
const Route = preload("res://tests/story/route.gd")
const RouteEp2 = preload("res://tests/story/route_ep2.gd")
const STEPS := ["lake", "wilds", "gate", "guard", "signs", "roofs", "collision", "repair", "heal", "inquire", "jeweller",
	"grandInn", "roofWindow", "lodge", "search", "searchEnd", "room", "teach", "course", "stopStart", "letGo", "praise",
	"bottle", "wrists", "residents", "clue", "return", "hat", "lastNight", "depart"]

var t
var g
var S
var Q
var P
var sv
var _old_dir := ""
var _was_flooded := false
var _home := Vector3.ZERO
var _hours: Dictionary = {}
var _tiles := {}                # step -> the accident roof has its tiles on
var _clock := {"on": true, "ok": true, "log": [], "step": "", "t": 0.0, "seen": {}, "night": 0.0, "moon": false}


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	sv = g.sys("save")
	t.ok(S != null and Q != null and sv != null and P != null and S.beats != null, "story systems and the episode-two beats")
	if S == null or Q == null or sv == null or P == null:
		return
	var W = g.sys("world")
	_old_dir = sv.dir
	_was_flooded = W != null and W.flooded
	_home = P.pos
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	g.on("quest:updated", _on_step)
	await _journey()
	g.off("quest:updated", _on_step)
	# leave the game quiet for the files that follow
	Engine.time_scale = 1.0
	var inp = g.sys("input")
	if inp:
		inp.sim_release_all()
	var cam = g.sys("camera")
	if cam:
		cam.release()
	var ui = g.sys("ui")
	if ui:
		ui.fade(0.0, 0.0)
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"
	if W and W.flooded != _was_flooded:
		W.set_flooded(_was_flooded)
	if P.on_broom:
		P.dismount_broom("ground")
	P.set_control(true)
	P.teleport(_home, true)
	if cam:
		cam.snap()
	await t.frames(3)


## Each step the quest reaches: the story clock shows the step's hour by the time it is played.
func _on_step(e) -> void:
	if not (e is Dictionary) or e.get("id") != "mages":
		return
	var st = S.current()
	if st is Dictionary and str(st.get("hour", "")) != "":
		_hours[str(st.id)] = str(st.hour)


## The story clock, every frame: a step with an hour, once it has been current for 1.5 s of play (the hour's fade
## done), is played with the sky at that hour (web HOURS lo..hi).
func _watch_clock() -> void:
	while _clock.on:
		await t.process_frame
		var st = S.current()
		var id: String = str(st.id) if st is Dictionary else ""
		if id != _clock.step:
			_clock.step = id
			_clock.t = 0.0
			_clock.age = 0.0
		_clock.age += g.get_process_delta_time()
		if _clock.age > 0.3 and not _tiles.has(id) and S.scenes._whole:
			_tiles[id] = S.scenes._whole.visible
		if id == "search":
			# the night of the search: the sky is dark and the moon is up
			var w = g.sys("weather")
			_clock.night = maxf(_clock.night, float(w.state.get("night", 0.0)) if w else 0.0)
			var sky = g.sys("sky")
			_clock.moon = _clock.moon or (sky != null and float(sky.moon_k) > 0.5)
		if g.mode != "play" or S.busy:
			continue
		_clock.t += g.get_process_delta_time()
		if not (st is Dictionary) or str(st.get("hour", "")) == "" or _clock.t < 1.5 or Q.tracked_id() != "mages":
			continue
		var h: Dictionary = S.beats.hours.get(str(st.hour), {})
		var a := _angle()
		_clock.seen[id] = true
		if not h.is_empty() and (a < float(h.lo) - 0.02 or a > float(h.hi) + 0.02) and not _clock.log.has(id):
			_clock.ok = false
			_clock.log.append(id)
			print("  clock: %s wants %s, angle %.2f" % [id, st.hour, a])


func _angle() -> float:
	var f: Dictionary = sv.flags()
	return fposmod(0.85 + (float(sv.state.get("playTime", 0.0)) + float(f.get("journey_sun_offset", 0.0))) * TAU / 1440.0, TAU)


func _journey() -> void:
	await sv.flow.start_journey("new")
	await t.frames(10)
	t.eq(S.current_id(), "book", "a new journey starts at the book")
	# what episode one leaves: its grants (debug_skip_to) and the trial lake the meteor made
	Q.debug_skip_to("mages", "lake")
	sv.set_flag("majo_trial_lake", true)
	var W = g.sys("world")
	if W and not W.flooded:
		W.set_flooded(true)
	await t.frames(5)
	t.eq("%s/%s" % [Q.tracked_id(), S.current_id()], "mages/lake", "episode two starts at the lake")
	var R = Route.new(t)
	var route = RouteEp2.new()
	_watch_clock()
	await route.play(R)
	_clock.on = false
	await t.frames(3)
	# every step passed, in order
	var passed: Array = []
	for id in STEPS:
		if Q.passed("mages", id) or Q.is_done("mages"):
			passed.append(id)
	t.eq(passed.size(), STEPS.size(), "every step of episode two passed (%s)" % [route.seen])
	t.eq([_tiles.get("roofs"), _tiles.get("repair"), _tiles.get("heal")], [true, false, true], "the roof they go through has its tiles before, not while it waits to be mended, and again after")
	t.ok(route.seen.size() >= STEPS.size(), "the route played each step (%d of %d: %s)" % [route.seen.size(), STEPS.size(), route.seen])
	t.ok(Q.is_done("mages"), "quest mages is done")
	t.ok(sv.flag("majo_finished"), "majo_finished: her wardrobe is hers again")
	t.ok(sv.flag("majo_brooch") and sv.flag("majo_brooch_returned"), "the brooch is back on her")
	t.ok(sv.flag("majo_saya_hat") and sv.flag("majo_coin") and sv.flag("majo_signs") and sv.flag("majo_repaired"),
		"the episode's notes: signs, repair, coin, Saya's hat")
	t.ok(_clock.ok, "each step with an hour plays at that hour (%d steps watched) %s" % [_clock.seen.size(), _clock.log])
	t.ok(_clock.seen.has("stopStart") and _clock.seen.has("letGo"), "the morning lessons were watched by the clock (%s)" % [_clock.seen.keys()])
	t.ok(_clock.night > 0.6 and _clock.moon, "the search runs at night under the moon (night %.2f, moon %s)" % [_clock.night, _clock.moon])
	t.ok(_hours.size() >= 18, "the story clock moved through dusk, night, morning, afternoon (%d steps with hours)" % _hours.size())
	# the counters each step asked for
	var v = sv.state.get("quests", {}).get("mages", {}).get("vars", {})
	t.eq(S.beats.count(v.get("signs")), 4, "four roof plaques seen")
	t.eq(S.beats.count(v.get("spots")), 4, "four glints looked at")
	t.ok(int(v.get("rings", 0)) >= 5, "five rings flown (%s)" % v.get("rings"))
	t.ok(int(v.get("stops", 0)) >= 2, "two stops in the ring (%s)" % v.get("stops"))
	t.ok(int(v.get("drops", 0)) >= 2, "two let-goes caught (%s)" % v.get("drops"))
	t.ok(bool(v.get("rattled", false)), "the bottle rattled")
	t.eq(S.beats.count(v.get("asked")), 3, "three residents asked")
	t.ok(R.checkpoints.size() >= 3, "save points continued from the title: %s" % [R.checkpoints])
	# her clothes: the story's choice (episode three runs on at once)
	var want: String = S.story_outfit()
	if want != "":
		await R.until(func(): return P.outfit == want, 8.0)
		t.eq(P.outfit, want, "she wears the story's outfit")
	t.eq(Q.tracked_id(), "flowers", "episode three follows at once")
	for line in R.log_lines:
		print("  route: ", line)
	print("  ep2 notes: ", route.notes)
