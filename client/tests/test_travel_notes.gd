extends RefCounted
## travel_notes (web src/gameplay/travel-notes.js): nine wayside notes; the interact prompt records one (flag
## journey_<id>, toast, journal), once — westFold heals her every time; within 32 m the place is discovered (map pin);
## a wind spell aimed at the mill's sails from close by records the mill. The passport: a country is stamped and announced the
## first time she comes to it, and the title names the place of a saved journey.

var t
var g
var TN
var P
var sv


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	TN = g.sys("travel_notes")
	P = g.sys("player")
	sv = g.sys("save")
	t.ok(TN != null and TN.ready_ok, "travel_notes system ready")
	if TN == null or P == null or sv == null:
		return
	var st0: Dictionary = sv.state.duplicate(true)
	var pos0: Vector3 = P.pos
	var started0: bool = sv.started
	var dis0: bool = sv.disabled
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	for p in TN.points:
		sv.state.flags.erase(TN.key(p.id))
		sv.state.discovered.erase(TN.key(p.id))
	t.eq(TN.points.size(), 9, "nine waysides")
	var mill: Dictionary = TN.by_id.mill
	t.ok(Vector2(mill.pos.x - 1818, mill.pos.z + 77).length() > 3.0, "the mill's spot is 3.75 m off its centre")
	var W = g.sys("world")
	t.ok(absf(mill.pos.y - W.height_at(mill.pos.x, mill.pos.z)) < 0.01, "on the ground")
	t.ok(TN._enabled("standingStones"), "the prompt is offered before")
	t.ok(TN.record("standingStones"), "record a note")
	t.ok(sv.state.flags.get("journey_standingStones", false), "flag journey_standingStones")
	t.ok(not TN._enabled("standingStones") and not TN.record("standingStones"), "once")
	var j: Array = TN.journal()
	t.ok(j.size() == 1 and j[0].id == "journey_standingStones" and j[0].text == g.t("gameplay.travelNotes.standingStones.text"),
		"the journal keeps it")
	P.hp = 1.0
	t.ok(TN.record("westFold") and P.hp == P.max_hp, "westFold: a rest heals her")
	P.hp = 1.0
	t.ok(TN._enabled("westFold") and TN.record("westFold") and P.hp == P.max_hp, "every time")
	# discovered within 32 m: a map pin
	t.ok(TN.markers().is_empty(), "no pin before she has been there")
	var ps: Dictionary = TN.by_id.pass
	P.teleport(ps.pos + Vector3(20, 0, 0))
	await t.physics_frame
	for i in 3:
		await t.process_frame
	var m: Array = TN.markers()
	t.ok(m.size() == 1 and m[0].label == g.t("gameplay.travelNotes.pass.title"), "within 32 m: the pass is on the map")
	# the mill: a wind spell aimed at its sails from close by
	var from: Vector3 = mill.pos + Vector3(-20, 5, 0)
	g.emit("spell:cast", {"caster": "player", "spell": "wind", "pos": from, "dir": Vector3(-1, 0, 0)})
	t.ok(not sv.state.flags.get("journey_mill", false), "wind aimed away: nothing")
	g.emit("spell:cast", {"caster": "player", "spell": "fire", "pos": from, "dir": Vector3(1, 0, 0)})
	t.ok(not sv.state.flags.get("journey_mill", false), "fire: nothing")
	g.emit("spell:cast", {"caster": "player", "spell": "wind", "pos": from, "dir": Vector3(1, 0, 0)})
	t.ok(sv.state.flags.get("journey_mill", false), "wind at the sails: the mill turns (recorded)")
	await _passport()
	P.teleport(pos0)
	P.vel = Vector3.ZERO
	sv.state = st0
	sv.started = started0
	sv.disabled = dis0
	await t.settle_crowds()


func _stand(x: float, z: float) -> void:
	P.put(Vector3(x, g.sys("world").height_at(x, z), z), true)
	await t.frames(75)


func _passport() -> void:
	var S = g.sys("story")
	var ui = g.sys("ui")
	var card = ui.screens.stage
	var told := []
	var hear := func(c): told.append(c.id)
	g.on("country:enter", hear)
	ui.banner("")
	await t.frames(75)       # seen where she is, whatever ran before this file: from here on she arrives, not begins
	sv.state.stamps = {}
	sv.state.discovered = {}
	S.busy = true
	await _stand(2055, -20)
	t.eq(sv.state.stamps.keys(), ["hometown", "forest"], "at Fran's cottage: the forest's stamp, and home's before it")
	t.ok(sv.state.discovered.get("forest", false), "the map knows the forest's name")
	t.eq(ui.screens.menu._region(), "forest", "the pages' header can say where she is")
	t.ok(told.is_empty(), "a scene is not talked over")
	S.busy = false
	await t.frames(30)
	t.eq(told, ["forest"], "then the country is announced")
	t.ok(card.ban.visible and card.b_title.text == g.t("world.place.forest") and card.b_ep.text == g.t("story.quests.apprentice.title")
		and card.b_ticket.visible, "by the card of its name, with the episode and its stamp")
	await _stand(1340, -110)
	t.eq(sv.state.stamps.keys(), ["hometown", "forest", "wilds"], "the wilds")
	t.eq(told, ["forest"], "one card at a time")
	ui.banner("")
	await t.frames(30)
	t.eq(told, ["forest", "wilds"], "the next one after it")
	await _stand(2055, -20)
	ui.banner("")
	await t.frames(30)
	t.eq(told, ["forest", "wilds"], "a country is announced once")
	await _stand(700, 300)
	t.eq(sv.state.stamps.size(), 3, "open land has no stamp")
	t.eq(ui.screens.menu._region(), "", "nor a name in the pages' header")
	S.busy = true
	await _stand(-1250, 455)
	await t.frames(720)
	S.busy = false
	ui.banner("")
	await t.frames(30)
	t.ok(sv.state.stamps.has("crown") and told.size() == 2, "a lesson took her on her arrival: no card out of the blue after it")
	await _stand(-1460, 196)
	await t.frames(30)
	t.eq(told, ["forest", "wilds"], "nor another country's")
	await _stand(-1250, 455)
	t.eq(told, ["forest", "wilds", "crown"], "but at her next arrival")
	ui.banner("")
	sv.state = sv.default_state()
	await _stand(2055, -20)
	await t.frames(30)
	t.eq([sv.state.stamps.size(), told.size()], [2, 3], "a journey that begins here has the stamp, and no card")
	g.off("country:enter", hear)
	for q: Array in [[2220, 50, "hometown"], [2100, -84, "trial"], [-2119, -514, "inn"], [-2160, -560, "bellcrown"], [-2160, -400, ""],
			[-1250, 455, "crown"], [700, 300, ""]]:
		t.eq(TN.place_at(q[0], q[1]), q[2], "the place at %d, %d" % [q[0], q[1]])
	t.ok(TN.place_at(1725, -48) == "" and TN.place_at(1725, -48, true) == "trialLake", "the lake has a name once it is there")
	t.eq(ui.screens.title._place_of({"player": Vector3(2055, 24, -34)}), g.t("world.place.forest"), "the title names the place of the save")
	t.eq(ui.screens.title._place_of({"player": Vector3(700, 10, 300)}), g.t("world.name"), "or the journey, on open land")
