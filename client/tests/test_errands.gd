extends RefCounted
## errands (web src/gameplay/errands.js + errands-npc.js + errands-props.js):
##   data        5 errands, 7 travellers with homes at their landmarks (the carter on the ford's near bank), the ford
##               across the east brook (water edges, banks), the stove beside the shepherd's hut, easel and seat
##   travellers  out only with the broom (er_stars after majo_named); load within 140 m, recoloured, face her within
##               7 m, let go beyond 165 m; the cast / dialogue find them (cast.actor, cast.name_of)
##   letter      offer → accept (through the real dialogue, Space), deliver to greta, reply back → done, pay, keepsake
##   hat         the offer's gust launches it (dialogue hook), a wind spell's line catches it, she catches it, return
##               → done, back on his head; a reload mid-chase leaves it in the snag
##   stove       no fire: she only hears the trouble; with fire: accept, fire lights it (lantern reactor), warm → done;
##               a stove already burning moves the step on at once
##   ford        ice on the water: the sheet and its slab, the carter pushes the cart across, the step moves on; thaw
##   stars       six stray stars found → the step moves on; objective counts
##   blocking    the main story's target within 220 m hides a new offer, not a running errand
##   providers   markers, journal, tracker
## Saves are disabled in tests (save writes are skipped); the state is restored at the end.

var t
var g
var E
var P
var sv
var ui
var events := {}


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	E = g.sys("errands")
	P = g.sys("player")
	sv = g.sys("save")
	ui = g.sys("ui")
	t.ok(E != null and E.ready_ok, "errands system ready")
	if E == null or not E.ready_ok or P == null or sv == null:
		return
	for name in ["errand:accepted", "errand:step", "errand:done"]:
		events[name] = []
		g.on(name, func(ev): events[name].append(ev))
	var st0: Dictionary = sv.state.duplicate(true)
	var pos0: Vector3 = P.pos
	var started0: bool = sv.started
	var dis0: bool = sv.disabled
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	g.params["god"] = true
	sv.state["abilities"]["broom"] = true
	sv.state["errands"] = {}
	sv.state["flags"].erase("majo_named")
	E.start()
	await _data()
	await _travellers()
	await _letter()
	await _hat()
	await _stove()
	await _ford()
	await _stars()
	_blocking()
	_providers()
	# leave it as it was: her back where she stood, the world's state, the save
	if P.on_broom:
		P.dismount_broom()
	if E.ford.frozen > 0.0:
		E.ford.thaw()
	var El0 = g.sys("elements")
	if El0 and E.stove.has("pos"):
		El0.extinguish_ground(E.stove.pos, 60.0)   # the stove test's fire caught the grass (test_magic counts every cell)
	P.teleport(pos0)
	P.vel = Vector3.ZERO
	sv.state = st0
	sv.started = started0
	sv.disabled = dis0
	E.start()
	g.params.erase("god")
	g.mode = "play"


func _ticks(n: int) -> void:
	for i in n:
		await t.process_frame


func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
		if cond.call():
			return true
		await t.process_frame
	return cond.call()


func _place(p: Vector3, snap := true) -> void:
	if P.on_broom:
		P.dismount_broom()
	P.teleport(p, snap)
	P.vel = Vector3.ZERO
	await t.physics_frame
	await _ticks(2)


## walk up to a traveller (spawned) and talk the whole dialogue through (Space for every line, the first choice)
func _talk(id: String) -> void:
	var n = E.travellers.get_npc(id)
	await _place(n.pos + Vector3(1.6, 0, 1.2))
	await _until(func(): return E.travellers.is_present(id), 900)
	E.talk(id)
	await _ticks(2)
	for k in 300:
		if not E.talking:
			break
		ui.input.press("Space")
		await _ticks(3)
	t.ok(not E.talking, "%s: the talk played through" % id)


## The same talk, but she leaves for the title after its first words: nothing may be settled by that.
func _leave(id: String) -> void:
	var n = E.travellers.get_npc(id)
	await _place(n.pos + Vector3(1.6, 0, 1.2))
	await _until(func(): return E.travellers.is_present(id), 900)
	E.talk(id)
	await _ticks(12)
	t.ok(E.talking, "%s has begun to talk" % id)
	g.sys("story").dialogue.reset()
	await _ticks(2)
	t.ok(not E.talking, "%s stops when she leaves" % id)


func _lm(id: String) -> Vector3:
	for l in g.data("landmarks", {}).get("LANDMARKS", []):
		if str(l.id) == id:
			return Vector3(float(l.x), 0, float(l.z))
	return Vector3.INF


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---- data, homes, the ford, the stove ---------------------------------------------------------------------------------------

func _data() -> void:
	t.eq(E.errands.size(), 5, "five errands")
	t.eq(E.npcs.size(), 7, "the six travellers and the ferry operator")
	var homes_ok := true
	for id in E.npcs:
		var d: Dictionary = E.npcs[id]
		if not E.travellers.home(id):
			homes_ok = false
			print("  no home: ", id)
			continue
		if d.get("at") is Dictionary:
			var lm := _lm(str(d.at.lm))
			var n = E.travellers.get_npc(id)
			if _flat(n.home, lm) > 10.0:
				homes_ok = false
				print("  %s home %s far from %s" % [id, n.home, lm])
	t.ok(homes_ok, "every traveller has a home at her landmark (resolve_at)")
	var F = E.ford
	var W = g.sys("world")
	t.ok(F.ok, "the ford lies on the east brook (water under its middle)")
	t.ok(F.a > 0.5 and F.b > 0.5 and F.a < 40.0 and F.b < 40.0, "the ford's water edges found (%.1f, %.1f m)" % [F.a, F.b])
	t.ok(W.height_at(F.start.x, F.start.z) > 0.0 and W.height_at(F.end.x, F.end.z) > 0.0, "the carter's banks are dry ground")
	t.ok(_flat(E.travellers.get_npc("tomas").home, F.start) < 0.5, "the carter waits on the near bank")
	t.ok(_flat(F.c, Vector3(513, 0, 358)) < 30.0, "the ford is by FORD (x 513, z 358)")
	t.ok(not E.stove.is_empty() and _flat(E.stove.pos, _lm("shepherd_hut")) < 8.0, "the stove stands beside the shepherd's hut")
	t.ok(E.stove.get("reactor") != null and F.reactor != null, "stove and ford are elements reactors")
	t.ok(E.root.find_child("errand_easel*", true, false) != null and E.root.find_child("errand_seat*", true, false) != null,
		"the painter's easel and the witch's seat are set out")
	t.ok(F.ice != null and not F.ice.visible and F.cart != null, "the ice sheet (hidden) and the handcart are built")


# ---- the travellers ------------------------------------------------------------------------------------------------------

func _travellers() -> void:
	sv.state.abilities.broom = false
	t.ok(not E.is_open("er_letter"), "no broom: no traveller is out")
	sv.state.abilities.broom = true
	t.ok(E.is_open("er_letter") and E.is_open("er_hat") and E.is_open("er_ford"), "with the broom they are out")
	t.ok(not E.is_open("er_stars"), "the witch at the city road waits for majo_named")
	var marta = E.travellers.get_npc("marta")
	await _place(marta.home + Vector3(12, 0, 0))
	var ok := await _until(func(): return E.travellers.is_present("marta"), 900)
	t.ok(ok, "marta loads within 140 m")
	if not ok:
		return
	t.ok(marta.painted.size() >= 2, "her body is recoloured (%d own materials)" % marta.painted.size())
	var C = g.sys("cast")
	t.ok(C and C.actor("marta") == E.travellers.actor("marta"), "the cast finds her actor (dialogue speaker)")
	t.eq(C.name_of("marta") if C else null, g.t("gameplay.errands.name.marta"), "and her name")
	await _place(marta.home + Vector3(3, 0, 0))
	await _ticks(40)
	var want := atan2(P.pos.x - marta.pos.x, P.pos.z - marta.pos.z)
	t.ok(absf(wrapf(marta.holder.rotation.y - want, -PI, PI)) < 0.3, "she turns to face her within 7 m")
	await _place(marta.home + Vector3(400, 0, 0))
	await _ticks(3)
	t.ok(not E.travellers.is_present("marta"), "let go beyond 165 m")


# ---- er_letter: through the dialogue ---------------------------------------------------------------------------------------

func _letter() -> void:
	var inv0 := int(sv.state.inventory.get("dango", 0))
	var dust0 := int(sv.state.inventory.get("stardust", 0))
	t.ok(not E._present("greta"), "the sister is not out before the letter")
	await _leave("marta")
	t.ok(E.rec("er_letter") == null, "an offer she did not hear to its end is not accepted")
	await _talk("marta")
	t.eq(E.step_of("er_letter"), "deliver", "the letter accepted: deliver")
	t.ok(events["errand:accepted"].size() == 1, "errand:accepted")
	t.ok(E.travellers.home("greta") and E._present("greta"), "now the sister is out at the west farm")
	await _leave("greta")
	t.eq(E.step_of("er_letter"), "deliver", "a talk cut off delivers nothing")
	await _talk("greta")
	t.eq(E.step_of("er_letter"), "reply", "delivered: the reply goes back")
	await _leave("marta")
	t.eq(E.step_of("er_letter"), "reply", "nor does it end the errand")
	await _talk("marta")
	t.ok(E.is_done("er_letter"), "the reply read: done")
	t.ok(events["errand:done"].size() == 1, "errand:done")
	if g.sys("wilds") == null and g.sys("collect") == null:   # else the reward hops out as pickups
		t.eq(int(sv.state.inventory.get("dango", 0)) - inv0, 2, "paid: 2 dango")
		t.eq(int(sv.state.inventory.get("stardust", 0)) - dust0, 90, "paid: 90 stardust")
	t.ok(E.estate().keep.has("recipe"), "the keepsake (recipe) in the journal")


# ---- er_hat -----------------------------------------------------------------------------------------------------------------

func _hat() -> void:
	var H = E.hat
	var otto = E.travellers.get_npc("otto")
	await _place(otto.home + Vector3(10, 0, 0))
	await _until(func(): return E.travellers.is_present("otto"), 900)
	await _ticks(2)
	t.ok(H.state == "head" and H.mesh.get_parent() is BoneAttachment3D, "the hat sits on the painter's head")
	await _leave("otto")
	t.ok(H.state == "head" and E.rec("er_hat") == null, "the hat stays on when she leaves before the gust")
	await _talk("otto")
	t.eq(H.state, "fly", "the offer's gust took it (dialogue hook errand:hatOff)")
	t.eq(E.step_of("er_hat"), "chase", "and the chase is on")
	await _ticks(30)
	t.ok(_flat(H.pos, otto.home) > 1.0, "it rides the wind away")
	var tr: Dictionary = E.tracker()
	t.eq(tr.get("title"), g.t("gameplay.errands.title.er_hat"), "the tracker follows the flying hat")
	# a wind spell whose line passes near it carries it back toward her
	var from: Vector3 = H.pos + Vector3(-20, 0, 0)
	t.ok(H.gust(from, Vector3(1, 0, 0)), "a gust along its line catches it")
	t.ok(not H.gust(from, Vector3(-1, 0, 0)), "a gust the other way misses")
	g.emit("spell:cast", {"caster": "player", "spell": "wind", "pos": H.pos + Vector3(0, 0, 40), "dir": Vector3(0, 0, -1)})
	t.ok(H.gust_t > 0.0, "spell:cast of her wind reaches the hat")
	# she catches it (the reach on foot / broom)
	await _place(H.pos - Vector3(0, 0.9, 0), false)
	H.t = 2.0
	await _ticks(3)
	t.eq(H.state, "held", "caught")
	t.eq(E.step_of("er_hat"), "return", "the hat goes back")
	await _talk("otto")
	t.ok(E.is_done("er_hat"), "returned: done")
	await _ticks(2)
	t.ok(H.state == "home" and H.mesh.visible, "back on his head")
	# a reload mid-chase: the hat waits in the snag, and reaching it catches it
	E.estate().list["er_hat"] = {"s": "active", "step": 0, "v": {}}
	H.restore()
	t.eq(H.state, "stuck", "a reload mid-chase: in the snag")
	t.ok(_flat(H.pos, _lm("moor_snags")) < 6.0, "the snag at moor_snags")
	await _place(H.pos - Vector3(0, 0.9, 0), false)
	await _ticks(3)
	t.eq(H.state, "held", "caught from the snag")
	E.complete("er_hat", {"silent": true})


# ---- er_stove ---------------------------------------------------------------------------------------------------------------

func _stove() -> void:
	sv.state.spells["fire"] = 0
	await _talk("hanna")
	t.eq(E.rec("er_stove"), null, "without fire she only hears the trouble")
	sv.state.spells["fire"] = 1
	await _talk("hanna")
	t.eq(E.step_of("er_stove"), "light", "with fire: accepted, light the stove")
	var El = g.sys("elements")
	El.apply("fire", E.stove.pos + Vector3(0, 0.5, 0), 1.2, 1.0, {"team": "player", "source": "player"})
	await _ticks(3)
	t.ok(E.stove.st.lit, "fire lights the stove (lantern reactor)")
	El.extinguish_ground(E.stove.pos, 30.0)
	t.eq(E.step_of("er_stove"), "warm", "and the step moves on")
	await _talk("hanna")
	t.ok(E.is_done("er_stove"), "warm: done")
	# a stove already burning moves the step on at once
	E.estate().list.erase("er_stove")
	E.accept("er_stove")
	t.eq(E.step_of("er_stove"), "warm", "accepted while it burns: already warm")
	E.complete("er_stove", {"silent": true})


# ---- er_ford ----------------------------------------------------------------------------------------------------------------

func _ford() -> void:
	var F = E.ford
	F.freeze()
	t.ok(F.frozen > 0.0 and not F.crossing, "the ford: frozen before anybody asked, nobody sets off")
	E.accept("er_ford")
	t.eq(E.step_of("er_ford"), "freeze", "the ford: freeze it")
	t.ok(F.crossing, "asked for while the ice lies, it will do")
	F.restore()
	t.ok(F.frozen == 0.0 and not F.crossing, "a reload in the middle: the water, and he on his bank")
	var tom = E.travellers.get_npc("tomas")
	await _place(F.start + Vector3(0, 0, 6))
	await _until(func(): return E.travellers.is_present("tomas"), 900)
	var El = g.sys("elements")
	El.apply("ice", F.mid, 3.0, 1.0, {"team": "player", "source": "player"})
	await _ticks(2)
	t.ok(F.frozen > 0.0 and F.ice.visible and F.plat != null, "ice on the water: the sheet and its slab")
	t.ok(F.crossing and tom.walk != null, "the carter sets off across the ice")
	tom.walk.v = 30.0   # the walk itself (1.4 m/s) is the web's; the test does not wait it out
	var ok := await _until(func(): return not F.crossing, 600)
	t.ok(ok and F.across, "across")
	t.eq(E.step_of("er_ford"), "across", "the step moves on")
	t.ok(_flat(tom.pos, F.end) < 0.6, "he stands on the far bank")
	t.ok(_flat(F.cart.global_position, F.end) < 3.0, "the cart with him")
	F.frozen = 0.01
	await _ticks(3)
	t.ok(not F.ice.visible and F.plat == null, "the ice melts again")
	E.complete("er_ford", {"silent": true})
	F.restore()
	t.ok(_flat(tom.pos, F.end) < 0.6, "done: a reload keeps him across")


# ---- er_stars ---------------------------------------------------------------------------------------------------------------

func _stars() -> void:
	sv.state.flags["majo_named"] = true
	t.ok(E.is_open("er_stars"), "named: the witch at the city road is out")
	E.accept("er_stars")
	t.eq(E.step_of("er_stars"), "stars", "find the stray stars")
	await _stars_tracker()
	var ws: Dictionary = sv.state.get("wilds", {})
	sv.state["wilds"] = ws
	ws["stars"] = {}
	# real star ids when the wilds system is there (its star_count, like the web's, counts only its own stars)
	var ids: Array = []
	var Wl = g.sys("wilds")
	if Wl and Wl.has_method("stars"):
		for st in Wl.stars():
			ids.append(str(st.id))
	for k in range(ids.size(), 6):
		ids.append("s%d" % k)
	for k in 5:
		ws.stars[ids[k]] = true
	g.emit("wilds:star", {"id": ids[4], "n": 5, "of": 30})
	t.eq(E.step_of("er_stars"), "stars", "five: not yet")
	t.ok(E.objective("er_stars").contains("5"), "the objective counts 5")
	ws.stars[ids[5]] = true
	g.emit("wilds:star", {"id": ids[5], "n": 6, "of": 30})
	t.eq(E.step_of("er_stars"), "tell", "six: tell her")


## "Find the stars" has no one place: it must not cover the main quest's objective everywhere, nor an errand with a place.
func _stars_tracker() -> void:
	var q0 = sv.state.get("quests")
	var list0: Dictionary = E.estate().list.duplicate(true)
	var w0 = sv.state.get("wilds")
	sv.state["wilds"] = {}
	sv.state["quests"] = {"mages": {"state": "active", "step": 0, "vars": {}}}
	for id in list0:
		if id != "er_stars":
			E.estate().list.erase(id)
	t.ok(not g.sys("quests").active().is_empty(), "a main quest is running")
	await _place(Vector3(2220, 0, 50))
	t.eq(E.tracker(), {}, "main quest running, no star near: the stars' errand keeps quiet")
	var star: Dictionary = g.sys("wilds").star_list[0]
	var at: Vector3 = P.pos
	P.body.global_position = star.pos + Vector3(40, 0, 0)
	t.eq(E.tracker().get("source_id"), "er_stars", "a star within reach: the errand speaks")
	P.body.global_position = at
	E.estate().list["er_stove"] = {"s": "active", "step": 0}
	t.eq(E._tracked().e.id, "er_stove", "an errand with a place outranks the one without")
	E.estate().list.erase("er_stove")
	sv.state["quests"] = {}
	t.eq(E.tracker().get("source_id"), "er_stars", "no quest running: the stars are the thing to do")
	E.estate().list.merge(list0, true)
	sv.state["quests"] = q0
	sv.state["wilds"] = w0


# ---- blocking, providers ------------------------------------------------------------------------------------------------------

func _blocking() -> void:
	var greta = E.travellers.get_npc("hanna")
	E.estate().list.erase("er_stove")
	E.refresh_blocked(greta.home + Vector3(100, 0, 0))
	t.ok(not E.is_open("er_stove"), "the story's target within 220 m: the offer steps aside")
	E.refresh_blocked(greta.home + Vector3(300, 0, 0))
	t.ok(E.is_open("er_stove"), "beyond 220 m: out again")
	E.accept("er_stove")
	E.refresh_blocked(greta.home + Vector3(50, 0, 0))
	t.ok(E.is_open("er_stove"), "a running errand keeps its traveller")
	E.refresh_blocked(null)


func _providers() -> void:
	var m: Array = E.markers()
	var kinds := {}
	for x in m:
		kinds[x.label] = true
	t.ok(kinds.has(g.t("gameplay.errands.title.er_stars")), "map: the running errand's target pin")
	var j: Dictionary = E.journal()
	t.eq(j.get("of"), 5, "journal lists the five")
	t.ok(int(j.get("done", 0)) >= 3 and j.get("keeps", []).size() >= 2, "journal: done ones and keepsakes")
	var tr: Dictionary = E.tracker()
	t.ok(tr.has("title") and tr.has("objective"), "tracker: title + objective")
	t.eq(E.name_of("ilse"), g.t("gameplay.errands.name.ilse"), "name_of")
	t.ok(E.npc("ilse") != null and E.npc("nobody") == null, "npc() for the cast: known ids only")
