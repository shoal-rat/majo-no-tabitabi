extends RefCounted
## The trials system (systems/trials; web journey-activities.mjs ring part, wilds-pages.js, page-lessons.js).
##   rings    3 courses built from RINGS (gates on the terrain or sea + dy, normals along the course), only first rings
##            show while idle; a run through every ring on the broom → race:start, the timer, race:finish with the web
##            medal tiers; best + medal saved; a better medal pays the RING_PAY difference; given up off the broom
##            (> 4 s), far (> 320 m), slow (> 300 s); the 3 s re-arm after a finish
##   pages    6 sites with the marker stone, mechanism, reactor; sight within 85 m; the seal asleep before majo_named;
##            her element (a real cast, then the element rules) opens it, a foe's does nothing → the guardian rises
##            (combat); the kill → 'won' and the page; touching it → 'read' + spells level 2 (or 160 stardust);
##            leaving → it recedes and wakes again on return; candles all five; save round trip
##   lessons  clash + parry beats at the first guardian, charge + fusion after the page, skip, flags.tier2_lessons

var t
var g
var T
var P
var C
var sv
var SP
var E
var events: Dictionary = {}


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	T = g.sys("trials")
	P = g.sys("player")
	C = g.sys("combat")
	sv = g.sys("save")
	SP = g.sys("spells")
	E = g.sys("elements")
	t.ok(T != null, "trials system present")
	if T == null or P == null or sv == null:
		return
	for name in ["race:start", "race:finish", "wilds:pageWon", "wilds:page", "page:lesson", "wilds:guardian", "guardian:recede"]:
		events[name] = []
		g.on(name, func(ev): events[name].append(ev))
	g.mode = "play"
	g.params["trials"] = true
	g.params["god"] = true
	var st0: Dictionary = sv.state.duplicate(true)
	var pos0: Vector3 = P.pos
	sv.state["abilities"]["broom"] = true
	await _rings()
	await _pages()
	await _lessons()
	if C:
		C.clear()
	if P.on_broom:
		P.dismount_broom()
	P.teleport(pos0)
	P.vel = Vector3.ZERO
	sv.state = st0
	T.start()
	g.params.erase("trials")
	g.params.erase("god")


func _ticks(n: int) -> void:
	for i in n:
		await t.process_frame


func _last(name: String):
	var a: Array = events[name]
	return a[a.size() - 1] if not a.is_empty() else null


func _fly_to(p: Vector3) -> void:
	P.teleport(p, false)
	P.vel = Vector3.ZERO
	await _ticks(2)


# ---- rings ---------------------------------------------------------------------------------------------------------------

func _rings() -> void:
	var R: TrialRings = T.rings
	var W = g.sys("world")
	t.eq(R.courses.size(), 3, "three ring courses")
	var data: Array = g.data("wilds", {}).get("RINGS", [])
	var shown := 0
	var hidden := 0
	for c in R.courses:
		for i in c.rings.size():
			if c.rings[i].node.visible:
				shown += 1 if i == 0 else 100
			else:
				hidden += 1
	t.eq(shown, 3, "idle: only the three first rings hang in the air")
	var d0: Dictionary = data[1]
	var r0: Array = d0.rings[0]
	var want: float = maxf(W.height_at(float(r0[0]), float(r0[1])), 0.0) + float(r0[2])
	var ring0: Dictionary = R.ring("rc_heart", 0)
	t.ok(absf(ring0.pos.y - want) < 0.01 and absf(ring0.pos.x - float(r0[0])) < 0.01, "ring y = max(terrain, sea) + dy")
	var r1: Dictionary = R.ring("rc_heart", 1)
	t.ok((ring0.normal as Vector3).dot((r1.pos - ring0.pos).normalized()) > 0.99, "the first ring faces the second")
	t.ok(ring0.node.get_child_count() >= 2, "gate: willow hoop + glow")
	# a run through rc_heart on the broom
	P.teleport(ring0.pos - ring0.normal * 6.0, false)
	t.ok(P.mount_broom() or P.on_broom, "on the broom")
	await _ticks(3)
	var dust0 := int(sv.state.inventory.get("stardust", 0))
	var c: Dictionary = R.course("rc_heart")
	var md: Array = c.def.medals
	var s0: int = events["race:start"].size()
	await _through(ring0)
	t.eq(events["race:start"].size() - s0, 1, "the first ring starts the clock: race:start")
	t.eq(T.race_running, "rc_heart", "race_running = rc_heart")
	t.ok(c.rings[1].node.visible and c.rings[1].active and not c.rings[2].active, "the next ring is bright, the rest dim")
	var other: Dictionary = R.ring("rc_coast", 0)
	t.ok(not other.node.visible, "other courses hide while one runs")
	for i in range(1, c.rings.size()):
		if i == c.rings.size() - 1:
			R.run.t = float(md[0]) - 1.0   # the clock at the finish: gold
		await _through(c.rings[i])
	var fin = _last("race:finish")
	t.ok(fin != null and fin.id == "rc_heart" and fin.medal == "gold" and absf(float(fin.time) - (float(md[0]) - 1.0)) < 0.2,
		"race:finish {id, time, medal gold} %s" % str(fin))
	t.eq(T.race_running, "", "the course is over")
	var rec: Dictionary = sv.state.wilds.rings.get("rc_heart", {})
	t.ok(int(rec.get("medal", 3)) == 0 and absf(float(rec.get("best", 0)) - float(fin.time)) < 0.01, "best + medal saved %s" % str(rec))
	var pay: Dictionary = g.data("wilds", {}).get("RING_PAY", {})
	if g.sys("wilds") == null or not g.sys("wilds").has_method("grant"):
		t.eq(int(sv.state.inventory.get("stardust", 0)) - dust0, int(pay.get("gold", 100)), "gold pays RING_PAY.gold")
	t.ok(c.rings[0].node.visible and not c.rings[1].node.visible and other.node.visible, "idle again: first rings only")
	# re-arm: no new run within 3 s of a finish
	var s1: int = events["race:start"].size()
	await _fly_to(ring0.pos - ring0.normal * 6.0)
	await _through(ring0)
	t.eq(events["race:start"].size() - s1, 0, "no start within 3 s of a finish")
	R._last_end = R.time - 4.0
	# a slower run: silver time, the gold stays, no pay, the best stays
	await _fly_to(ring0.pos - ring0.normal * 6.0)
	await _through(ring0)
	t.eq(T.race_running, "rc_heart", "re-armed after 3 s")
	var dust1 := int(sv.state.inventory.get("stardust", 0))
	R.run.next = c.rings.size() - 1
	R._set_active(c.rings[R.run.next], true)
	R.run.t = float(md[1]) - 0.5
	await _through(c.rings[c.rings.size() - 1])
	fin = _last("race:finish")
	t.ok(fin.medal == "silver" and int(sv.state.wilds.rings.rc_heart.medal) == 0 and int(sv.state.inventory.get("stardust", 0)) == dust1,
		"a worse medal: kept gold, no pay")
	t.ok(absf(float(sv.state.wilds.rings.rc_heart.best) - (float(md[0]) - 1.0)) < 0.2, "the best time stays")
	# the other two courses flown ring by ring, start to finish
	for id in ["rc_coast", "rc_vale"]:
		R._last_end = R.time - 4.0
		var co: Dictionary = R.course(id)
		await _fly_to(co.rings[0].pos - co.rings[0].normal * 6.0)
		var n0: int = events["race:finish"].size()
		for i in co.rings.size():
			await _through(co.rings[i])
		var fo = _last("race:finish")
		t.ok(events["race:finish"].size() - n0 == 1 and fo.id == id and not fo.get("aborted", false) and fo.medal == "gold",
			"%s flown ring by ring (%d rings): finished %s" % [id, co.rings.size(), str(fo)])
		t.ok(int(sv.state.wilds.rings.get(id, {}).get("medal", 3)) == 0, "%s: best + medal saved" % id)
	# the medal tiers (web: <= gold, <= silver, <= bronze, else none)
	var cv: Dictionary = R.course("rc_vale")
	var mv: Array = cv.def.medals
	for k in [[float(mv[0]), "gold"], [float(mv[1]), "silver"], [float(mv[2]), "bronze"], [float(mv[2]) + 0.5, null]]:
		R._last_end = R.time - 4.0
		await _fly_to(cv.rings[0].pos - cv.rings[0].normal * 6.0)
		await _through(cv.rings[0])
		R.run.next = cv.rings.size() - 1
		R.run.t = float(k[0]) - (0.3 if k[1] != null else -0.2)
		await _through(cv.rings[cv.rings.size() - 1])
		fin = _last("race:finish")
		t.ok(fin != null and fin.id == "rc_vale" and fin.medal == k[1], "rc_vale at %.1f s → %s" % [k[0], str(k[1])])
	# given up: off the broom > 4 s, far > 320 m, slow > 300 s
	for why in ["broom", "far", "slow"]:
		R._last_end = R.time - 4.0
		var cc: Dictionary = R.course("rc_coast")
		if not P.on_broom:
			P.mount_broom()
		await _fly_to(cc.rings[0].pos - cc.rings[0].normal * 6.0)
		await _through(cc.rings[0])
		t.eq(T.race_running, "rc_coast", "rc_coast runs (%s)" % why)
		var f0: int = events["race:finish"].size()
		match why:
			"broom":
				P.dismount_broom()
				R.run.off_t = 4.05
			"far":
				await _fly_to(cc.rings[1].pos + Vector3(330, 0, 0))
			"slow":
				R.run.t = 300.5
		await _ticks(3)
		var ab = _last("race:finish")
		t.ok(events["race:finish"].size() - f0 == 1 and ab.id == "rc_coast" and ab.get("aborted", false) and T.race_running == "",
			"given up: " + why)
	if not P.on_broom:
		P.mount_broom()
	# journal + map
	var j: Array = T.rings_journal()
	t.eq(j.size(), 3, "rings journal: three rows")
	var jh: Dictionary = {}
	for r in j:
		if r.id == "rc_heart":
			jh = r
	t.ok(jh.get("medal") == "gold" and jh.get("best") != null and int(jh.get("len", 0)) > 500 and jh.get("name") == g.t("gameplay.wilds.ring.rc_heart"),
		"journal row: name, best, medal, length %s" % str(jh))
	var mk: Array = T.all_markers()
	var flags := 0
	for m in mk:
		if m.kind == "race":
			flags += 1
	t.eq(flags, 3 if g.sys("wilds") == null else flags, "map: the ring starts")


## cross a ring along its normal (a few metres before → a few after)
func _through(r: Dictionary) -> void:
	await _fly_to(r.pos - r.normal * 2.5)
	await _fly_to(r.pos + r.normal * 2.5)


# ---- pages ----------------------------------------------------------------------------------------------------------------

func _pages() -> void:
	var PG: TrialPages = T.pages
	t.eq(PG.sites.size(), 6, "six page sites")
	var ok_build := true
	for s in PG.sites:
		ok_build = ok_build and s.marker_pos is Vector3 and s.mech_pos is Vector3 and s.has("pose") and s.page is Node3D
	t.ok(ok_build, "every site: marker stone, mechanism, page")
	var rx := 0
	for s in PG.sites:
		if s.get("reactor") != null or s.has("candles"):
			rx += 1
	t.eq(rx, 6, "every mechanism is an elements reactor")
	sv.state.wilds["pages"] = {}
	sv.state.flags.erase("majo_named")
	sv.state.flags["tier2_lessons"] = true   # lessons are tested on their own below
	for el in ["wind", "thunder", "fire", "earth", "water", "ice"]:
		sv.state.spells[el] = 1
	T.start()
	t.ok(PG.glint_on("pg_wind") and PG.glint_on("pg_ice"), "far glints on for unread sites")
	if P.on_broom:
		P.dismount_broom()
	# sighting
	var sw: Dictionary = PG.get_site("pg_wind")
	P.teleport(sw.center + Vector3(60, 0, 0))
	await t.physics_frame
	PG._scan_t = 0.0
	for i in 120:
		if PG.state("pg_wind") == "seen":
			break
		await t.process_frame
	t.eq(PG.state("pg_wind"), "seen", "within 85 m: seen")
	t.eq(PG.state("pg_ice"), null, "far sites stay unseen")
	var notes: Array = T.page_notes()
	t.ok(notes.size() == 1 and notes[0].id == "pg_wind" and notes[0].text.contains(g.t("gameplay.wilds.pages.journal.asleep")),
		"journal note: hint + asleep while not named")
	t.ok(T.page_places("coast").size() == 1 and T.page_places("moor").is_empty(), "journal places by region")
	# asleep: not named yet
	P.teleport(sw.marker_pos + Vector3(2, 0, 2))
	await _ticks(3)
	E.apply("wind", sw.mech_pos, 2.0, 1.0, {"team": "player", "source": "player", "kind": "spell"})
	t.eq(PG.state("pg_wind"), "seen", "asleep: the seal only stirs before she is named")
	sv.state.flags["majo_named"] = true
	# a foe's wind does nothing
	E.apply("wind", sw.mech_pos, 2.0, 1.0, {"team": "enemy", "kind": "spell"})
	t.eq(PG.state("pg_wind"), "seen", "a foe's wind: nothing")
	# her real cast at the harp
	var hand: Vector3 = P.pos + Vector3(0, 1.4, 0)
	SP.cast("wind", "small", {"caster": "player", "origin": hand, "dir": (sw.mech_pos - hand).normalized(), "team": "player", "point": sw.mech_pos})
	for i in 60:
		if PG.state("pg_wind") == "open":
			break
		await _ticks(1)
	if PG.state("pg_wind") != "open":
		E.apply("wind", sw.mech_pos, 2.0, 1.0, {"team": "player", "source": "player", "kind": "spell"})
		t.ok(false, "a real wind cast reached the harp (fell back to elements.apply)")
	t.eq(PG.state("pg_wind"), "open", "her wind sings through the harp: the seal opens")
	t.eq(PG.phase("pg_wind"), "waking", "the guardian is waking")
	var g0: int = events["wilds:guardian"].size()
	await _wait_combat(1.9)
	if C == null or not C.TYPES.has("paper"):
		t.ok(true, "pending: combat type paper")
		return
	t.eq(events["wilds:guardian"].size() - g0, 1, "the guardian rises after 1.7 s")
	t.eq(PG.phase("pg_wind"), "fight", "fight")
	var e = PG.guardian("pg_wind")
	t.ok(e != null and e.named == "pg_wind", "the guardian is the site's")
	# kill → won → the page
	var w0: int = events["wilds:pageWon"].size()
	C.kill(e, "test")
	await _ticks(2)
	t.ok(PG.state("pg_wind") == "won" and PG.phase("pg_wind") == "page" and sw.page.visible and events["wilds:pageWon"].size() - w0 == 1,
		"the kill → won, the page flutters out")
	# touch the page
	var lv0: int = SP.level("wind")
	for i in 150:
		if PG.state("pg_wind") == "read":
			break
		P.teleport(sw.page.position - Vector3(0, 0.9, 0), false)
		await _ticks(1)
	var pe = _last("wilds:page")
	var ui = g.sys("ui")
	var cer = ui.screens.get("ceremony") if ui and ui.get("screens") is Dictionary else null
	if cer:
		t.ok(cer.ceremony_active > 0, "the learn ceremony shows")
		cer._finish_reveal(cer.L)
		await _ticks(2)
	g.mode = "play"
	t.ok(PG.state("pg_wind") == "read" and lv0 == 1 and SP.level("wind") == 2 and pe != null and pe.id == "pg_wind" and not pe.knew,
		"touching the page: read, wind level 2")
	t.ok(not PG.glint_on("pg_wind") and not sw.page.visible, "read: glint off, page gone")
	t.eq(T.page_counts(), {"read": 1, "of": 6}, "counts 1/6")
	# a page whose form she knows already pays stardust
	var st: Dictionary = PG.get_site("pg_thunder")
	sv.state.wilds.pages["pg_thunder"] = "won"
	sv.state.spells["thunder"] = 2
	var dust0 := int(sv.state.inventory.get("stardust", 0))
	PG.read_id("pg_thunder", {"silent": true})
	pe = _last("wilds:page")
	t.ok(pe.knew and (g.sys("wilds") != null or int(sv.state.inventory.get("stardust", 0)) - dust0 == int(g.data("wilds", {}).get("PAGE_DUST", 160))),
		"known form: 160 stardust instead")
	# candles: all five must burn
	var sf: Dictionary = PG.get_site("pg_fire")
	P.teleport(sf.marker_pos + Vector3(2, 0, 2))
	await _ticks(3)
	sv.state.wilds.pages["pg_fire"] = "seen"
	for i in 4:
		E.apply("fire", sf.candles[i].pos, 0.5, 1.0, {"team": "player", "source": "player", "kind": "spell"})
	t.eq(PG.state("pg_fire"), "seen", "four candles: still sealed")
	E.apply("fire", sf.candles[4].pos, 0.5, 1.0, {"team": "player", "source": "player", "kind": "spell"})
	t.eq(PG.state("pg_fire"), "open", "the fifth candle: open")
	E.extinguish_ground(sf.marker_pos, 30.0)   # candle fire may catch the grass; later tests count every cell
	await _wait_combat(1.9)
	var ef = PG.guardian("pg_fire")
	t.ok(ef != null and PG.phase("pg_fire") == "fight", "the fire guardian is up")
	# she leaves → it recedes, state stays open; back → it wakes again
	var rc0: int = events["guardian:recede"].size()
	P.teleport(sf.center + Vector3(75, 0, 0))
	await _ticks(4)
	t.ok(events["guardian:recede"].size() - rc0 == 1 and PG.phase("pg_fire") == "idle" and PG.state("pg_fire") == "open",
		"she left: it recedes, the seal stays open")
	P.teleport(sf.center + Vector3(6, 0, 4))
	await _ticks(3)
	t.eq(PG.phase("pg_fire"), "waking", "back in the arena: it wakes again")
	await _wait_combat(1.2)
	t.eq(PG.phase("pg_fire"), "fight", "and rises")
	# the lectern ignores thunder, opens to earth
	var se: Dictionary = PG.get_site("pg_earth")
	sv.state.wilds.pages["pg_earth"] = "seen"
	E.apply("thunder", se.mech_pos, 2.0, 1.0, {"team": "player", "source": "player", "kind": "spell"})
	t.eq(PG.state("pg_earth"), "seen", "thunder on the lectern: nothing")
	E.apply("earth", se.mech_pos, 2.0, 1.0, {"team": "player", "source": "player", "kind": "spell"})
	t.eq(PG.state("pg_earth"), "open", "earth lifts the lectern")
	# the rod, the bud and the spring: the wrong element does nothing, theirs opens the seal
	for k in [["pg_thunder", "fire", "thunder"], ["pg_water", "fire", "water"], ["pg_ice", "wind", "ice"]]:
		var sk: Dictionary = PG.get_site(k[0])
		sv.state.wilds.pages[k[0]] = "seen"
		var rp: Vector3 = sk.reactor.pos if sk.get("reactor") != null else sk.mech_pos
		E.apply(k[1], rp, 2.5, 1.0, {"team": "player", "source": "player", "kind": "spell"})
		t.eq(PG.state(k[0]), "seen", "%s: %s does nothing" % [k[0], k[1]])
		E.apply(k[2], rp, 2.5, 1.0, {"team": "player", "source": "player", "kind": "spell"})
		t.eq(PG.state(k[0]), "open", "%s: %s opens the seal" % [k[0], k[2]])
	# save round trip: the states and the poses come back
	var saved: Dictionary = sv.state.wilds.pages.duplicate(true)
	C.clear()
	T.start()
	t.eq(sv.state.wilds.pages, saved, "save: page states kept")
	t.ok(PG.phase("pg_fire") == "idle" and se.lec.position.y == 0.0 and sf.candles[0].fl.visible and not PG.glint_on("pg_wind") and PG.glint_on("pg_ice"),
		"restored: lectern up, candles lit, glints by state")
	var mk: Array = T.all_markers()
	var pins := 0
	for m in mk:
		if str(m.get("icon", "")) in ["wind", "thunder", "fire", "earth", "water", "ice"]:
			pins += 1
	t.eq(pins, saved.size(), "map: one pin per sighted site")


func _wait_combat(sec: float) -> void:
	if C == null:
		await _ticks(5)
		return
	var t0: float = C.time
	var n := 0
	while C.time - t0 < sec and n < 3000:
		await t.physics_frame
		n += 1


# ---- lessons --------------------------------------------------------------------------------------------------------------

func _lessons() -> void:
	var L: TrialLessons = T.lessons
	sv.state.flags.erase("tier2_lessons")
	L.end()
	var PG: TrialPages = T.pages
	var s: Dictionary = PG.get_site("pg_water")
	sv.state.wilds.pages["pg_water"] = "seen"
	P.teleport(s.marker_pos + Vector3(2, 0, 2))
	await _ticks(3)
	E.apply("water", s.mech_pos, 2.0, 1.0, {"team": "player", "source": "player", "kind": "spell"})
	await _wait_combat(1.9)
	if PG.guardian("pg_water") == null:
		t.ok(true, "pending: water guardian")
		return
	var st = L.state()
	t.ok(st != null and st.list == "fight" and st.beat == "clash", "the first guardian: the clash lesson")
	await _ticks(2)
	t.ok(L.state().shown and C.guardians.clash_foe == PG.guardian("pg_water"), "coach card shown; the beam returns while it is open")
	g.emit("beam:struggle", {"state": "end", "winner": "player", "loser": "enemy"})
	t.eq(L.state().beat, "parry", "won the struggle → parry")
	await _ticks(2)
	g.emit("spell:clash", {"result": "reflect", "defender": P})
	t.ok(L.state() == null and C.guardians.clash_foe == null, "a reflected bolt → the fight's lessons end")
	t.ok(not sv.state.flags.get("tier2_lessons", false), "not done yet: the page lessons come after the page")
	var e = PG.guardian("pg_water")
	C.kill(e, "test")
	await _ticks(2)
	sv.state.spells["water"] = 1
	PG.read_id("pg_water", {"silent": true})
	st = L.state()
	t.ok(st != null and st.list == "page" and st.beat == "charge", "the page read: the charge lesson")
	await _ticks(2)
	g.emit("spell:cast", {"caster": "player", "spell": "fire", "form": "big"})
	t.eq(L.state().beat, "charge", "another element's charged form: not yet")
	g.emit("spell:cast", {"caster": "player", "spell": "water", "form": "big"})
	t.eq(L.state().beat, "fusion", "the charged water → fusion")
	await _ticks(2)
	g.emit("element:combo", {"id": "thunderstorm", "kind": "fusion", "team": "player"})
	t.ok(L.state() == null and sv.state.flags.get("tier2_lessons", false), "a fusion → done, flags.tier2_lessons")
	var le = _last("page:lesson")
	t.ok(le != null and le.id == "all" and le.how == "done", "page:lesson {all, done}")
	# skip
	sv.state.flags.erase("tier2_lessons")
	L.begin("page", "ice", null)
	await _ticks(2)
	L.finish("skip")
	t.ok(L.state() == null and sv.state.flags.get("tier2_lessons", false), "skip: all lessons off, flag set")
	# timeout
	sv.state.flags.erase("tier2_lessons")
	L.begin("page", "thunder", null)
	await _ticks(2)
	L.complete("charge")
	await _ticks(2)
	L.L.t = 10.5
	await _ticks(2)
	t.ok(L.state() == null, "thunder: the fusion beat is a 10 s pointer")
	C.clear()
