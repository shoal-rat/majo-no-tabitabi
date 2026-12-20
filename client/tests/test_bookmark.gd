extends RefCounted

func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var sv = g.sys("save")
	var E = g.sys("errands")
	var q = g.sys("quests")
	var ui = g.sys("ui")
	var page = load("res://ui/screens/menu/bookmark.gd")
	var old := [sv.state.duplicate(true), sv.started, sv.disabled, g.mode]
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	sv.state.quests = {}
	sv.state.errands = {"list": {}, "keep": {}, "seen": {}}
	sv.state.inventory = {}
	sv.state.flags = {}
	t.eq(page.page().things, "", "empty hands invent no souvenir")
	for id in ["apprentice", "mages", "flowers"]:
		sv.state.quests.clear()
		for i in q.defs[id].steps.size():
			sv.state.quests[id] = {"step": i, "state": "active", "vars": {}}
			var entry: Dictionary = page.page()
			t.ok(entry.main != "" and entry.main != g.t("client.book.roam"), "%s has narrative context" % q.step_id(id))
	sv.state.quests.clear()
	sv.state.quests["mages"] = {"step": 0, "state": "active", "vars": {}}
	t.eq(page.page().main_at, null, "bearing before the stone arch, no premature pin")
	var ix := 0
	for step in q.defs.mages.steps:
		if step.id == "teach":
			break
		ix += 1
	sv.state.quests.mages.step = ix
	var last: Dictionary = page.page()
	t.ok(last.main == g.t("client.book.leaf.teach") and last.main_at is Vector3, "the story's actual meeting point")
	for name in ["c_e2_lesson", "course"]:
		ix += 1
		sv.state.quests.mages.step = ix
		t.eq(q.step_id("mages"), name, "the two flight lessons follow the meeting")
		t.eq(page.page().main, g.t("client.book.leaf." + name), "the bookmark moves on from the appointment")
	sv.state.quests.mages.step = ix - 2
	E.accept("er_letter")
	t.ok(page.page().things.contains(g.t("client.book.delivered")), "the outbound letter")
	E.advance("er_letter")
	sv.state = sv.sanitize_merge(sv.default_state(), JSON.parse_string(JSON.stringify(sv.state)))
	t.ok(page.page().things.contains(g.t("client.book.reply")), "reply instead of the original after a cold read")
	sv.state.errands.list.er_letter.s = "done"
	sv.flags()["journey_ferry"] = "held"
	var note: Dictionary = page.page()
	t.ok(note.things.contains(g.t("client.book.light")) and not note.things.contains(g.t("client.book.reply")), "carry only what is still in hand")
	t.eq(note.side_at, E.ferry.home, "the meeting point survives a load")
	ui.open_menu("journal")
	await t.frames(4)
	var menu = ui.screens.menu
	var pane = menu.panes.journal
	t.ok(pane.data[0].get("bookmark", false) and pane.nav.i == 0, "the first leaf on J")
	t.ok(pane.sp.det.get_child(0).size.y <= pane.sp.det.size.y, "the journal fits in the right column")
	page.locate(menu, note.main_at)
	await t.frames(2)
	t.ok(menu.cur == "map" and menu.panes.map.focus.visible, "focus the live map")
	t.eq(menu.panes.map.focus.wx, note.main_at.x, "map x")
	t.eq(menu.panes.map.focus.wz, note.main_at.z, "map z")
	menu.close()
	sv.state = old[0]
	sv.started = old[1]
	sv.disabled = old[2]
	g.mode = old[3]
	await t.settle_crowds()
