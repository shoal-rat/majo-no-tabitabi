extends RefCounted

const Help = preload("res://systems/quests/search_help.gd")


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var h := Help.new()
	var goal := Vector3(15, 14, 8)
	var p := Vector3.ZERO
	var fired := 0
	for i in 200:
		fired += h.observe(0.5, "roof", p, goal, false, false)
	t.eq(fired, 0, "standing still is not asking for help")
	for i in 40:
		var a := i * TAU / 16.0
		fired += h.observe(0.5, "roof", p + Vector3(sin(a), 0, cos(a)) * 4.0, goal, true, true)
	t.eq(fired, 1, "a repeated circuit earns a quiet clue first")
	for i in 57:
		fired += h.observe(0.5, "roof", p, goal, true, false)
	t.eq(fired, 3, "a second unsuccessful attempt asks for a bearing")
	t.ok(h.display > 0.0, "assistance visible during active search")
	h.observe(0.5, "roof", goal, goal, true, true)
	t.eq(h.display, 0.0, "arrival removes the cue")
	h.observe(0.5, "other", goal, goal, true, true)
	t.eq(h.level, 0, "different task starts fresh")
	h.reset()
	for i in 170:
		h.observe(0.5, "trip", Vector3(i,0,0), Vector3(210,0,0), true, false)
	t.eq(h.level, 0, "sustained forward progress")
	for i in 190:
		h.observe(0.5, "trip", Vector3(170-i,0,0), Vector3(210,0,0), true, false)
	t.eq(h.level, 0, "a chosen departure is allowed")
	for i in 155:
		var a := i * TAU / 24.0
		h.observe(0.5, "trip", Vector3(sin(a)*8.0 - 20,0,cos(a)*8.0), Vector3(210,0,0), true, true)
	t.eq(h.level, 0, "a detour into a different area stays quiet while exploring nearby")
	h.reset()
	for i in 20:
		h.observe(0.5, "wall", p, goal, true, false)
	t.eq(h.level, 1, "pushing against a wall is distinct from inactivity")
	t.ok(Help.bearing(Vector3(0,18,0)).contains("↑") and Help.bearing(Vector3(0,-8,0)).contains("↓"), "same building, another floor")
	t.ok(Help.bearing(Vector3(-20,0,-12)).contains(g.t("client.search.nw")), "negative Z is north")

	var stars := [{"id":"near", "pos":Vector3(10,4,0), "got":true}, {"id":"next", "pos":goal, "got":false}]
	t.eq(Help.nearest_star(stars, Vector3.ZERO).id, "next", "collected stars are not candidates")
	t.ok(Help.nearest_star(stars, Vector3.ONE * 250.0).is_empty(), "do not reveal distant stars")
	var q = g.sys("quests")
	var sv = g.sys("save")
	var player = g.sys("player")
	var ui = g.sys("ui")
	var e = g.sys("errands")
	var ob = g.sys("onboarding")
	var old := [sv.state.duplicate(true), sv.started, sv.disabled, player.pos, g.mode, sv.setting("hints", true), ob.s.cur]
	sv.disabled = true
	sv.started = true
	sv.state.quests = {"mages": {"state": "active", "step": q.index_of("mages","roofWindow"), "vars": {}}}
	sv.state.errands = {"list": {}, "keep": {}, "seen": {}}
	sv.state.flags = {}
	g.mode = "play"
	ob.s.cur = null
	var at: Vector3 = q.targets("mages")[0]
	player.body.global_position = at + Vector3(0, -13, 14)
	var pins := [{"id":"q_mages_0", "pos":at, "label":"test", "kind":"quest"}]
	var c := h._pick(q, player.pos, {}, "", pins)
	t.eq(c.text, g.t("client.search.step.roofWindow"), "a room above the entrance has a useful clue")
	h.reset()
	h.observe(0.5, c.id, player.pos, c.pos, false, false)
	h.effort = 28.0
	h.last_yaw = g.sys("camera").yaw - 0.3
	h.elapsed = 0.5
	var first := h.suggest(q, {}, "", pins)
	t.ok(first.get("progress","").contains("↑") and not pins[0].has("focus"), "first nudge includes elevation")
	h.cooldown = 0.0
	h.display = 0.0
	h.effort = 30.0
	h.last_yaw -= 0.5
	h.elapsed = 0.5
	var second := h.suggest(q, {}, "", pins)
	t.ok(second.get("progress","").contains("14") and pins[0].get("focus",false) and pins.size() == 1, "one existing pin, precise offset")
	g.mode = "menu"
	t.ok(h.suggest(q, {}, "", pins).is_empty() and h.display == 0.0, "menu interruptions do not keep asking")
	g.mode = "play"
	sv.settings.hints = false
	t.ok(h._silenced(), "the player can turn off hints")
	sv.settings.hints = true
	var C = g.sys("combat")
	var was: bool = C.in_combat
	C.in_combat = true
	t.ok(h._silenced(), "combat takes precedence")
	C.in_combat = was
	# Drive the actual quest tracker, including the marker layer and expiry.
	q.search.reset()
	q._sync_ui(0.55)
	var hud = ui.screens.hud
	var orig: String = hud.tr_data.get("title", "")
	for i in 117:
		q.search.elapsed = 0.55
		q.search.last_yaw = g.sys("camera").yaw - 0.31
		q._sync_ui(0.55)
		if q.search.level == 2:
			break
	t.eq(hud.tr_data.get("title",""), g.t("client.search.closer"), "second clue reaches the rendered tracker")
	var marks: Array = hud.pins.layers.get("story", [])
	t.ok(not marks.is_empty() and marks[0].get("focus", false), "existing HUD marker gains emphasis")
	for i in 21:
		q.search.elapsed = 0.55
		q._sync_ui(0.55)
	t.eq(hud.tr_data.get("title",""), orig, "ordinary tracker comes back")
	t.ok(not hud.pins.layers.story[0].get("focus",false), "focus also expires")
	sv.state.quests.mages.step = q.index_of("mages","grandInn")
	var inn: Vector3 = q.targets("mages")[0]
	t.ok(inn.distance_to(at) > 40 and h._pick(q, inn, {}, "", [{"id":"q_mages_0", "pos":inn}]).text == g.t("client.search.step.grandInn"), "the clerk is not at the skylight")
	sv.state.quests.mages.step = q.index_of("mages","lake")
	var early := h._pick(q, player.pos, {}, "", [])
	t.ok(early.get("bearing_only",false), "opening arch still unlabelled")
	var B = g.sys("windbells")
	var detour := {"pin":{"id":"wind_postrest","pos":B.routes[0].points[1]+Vector3.UP*2.25}, "card":{"objective":"test"}}
	t.eq(h._pick(q, player.pos, detour, "", []).pos, B.routes[0].points[1], "the live trail overrides a distant main quest")
	var wilds = g.sys("wilds")
	var rewards: Dictionary = wilds.wstate().puzzles
	var tested := false
	for puzzle in wilds.puzzles.list:
		if not puzzle.get("chest") or not puzzle.chest.group.visible:
			continue
		var chest: Vector3 = puzzle.chest.group.global_position
		t.ok(not wilds.puzzles.nearby_reward(chest).is_finite(), "no hint for an unsolved mechanism")
		rewards[puzzle.id] = "solved"
		t.eq(h._pick(q,chest + Vector3.RIGHT * 10,{},"",[]).pos, chest, "guide to the prize itself")
		t.ok(not wilds.puzzles.nearby_reward(chest + Vector3.RIGHT * 40).is_finite(), "no long-range chest spoilers")
		rewards[puzzle.id] = "open"
		t.ok(not wilds.puzzles.nearby_reward(chest).is_finite(), "never send the player back to a looted chest")
		rewards.erase(puzzle.id)
		tested = true
		break
	t.ok(tested, "a live puzzle reward was sampled")
	sv.flags()["journey_ferry"] = "promise"
	t.eq(h._pick(q, e.ferry.home, {}, "", []).pos, e.ferry.LOST, "find the drifting ring")
	sv.flags()["journey_ferry"] = "held"
	t.eq(h._pick(q, e.ferry.LOST, {}, "", []).pos, e.ferry.home, "the owner is now the target")
	t.eq(sv.state.quests.mages.step, q.index_of("mages","lake"), "no automatic advancement")
	sv.settings.hints = old[5]
	sv.state = old[0]
	sv.started = old[1]
	sv.disabled = old[2]
	player.body.global_position = old[3]
	g.mode = old[4]
	ob.s.cur = old[6]
	q.search.reset()
	await t.settle_crowds()
