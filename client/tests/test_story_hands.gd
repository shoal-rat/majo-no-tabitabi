extends RefCounted
## story, what a player does that no route of the story tests does: leaves a scene in the middle and goes on, flies over it,
## is fast, is far away, does things in another order.
##   chapter one    a breakfast left in the middle counts once · the rain waits while she is away · the porch stays as she
##                  has cleared it · father's newspaper is there whenever father is · a flight's way back over its first marks
##   chapter two    a branch for the first fire flung down the road · the book there is the one she packed · the children's
##                  chase to its end · the neighbour from the roof window stays away · the applicant walks off · a tray of cups
##                  through a frame that takes long · the mock exam's end finds her on the grass · hours gone by before a
##                  scene of the night, of the evening
##   chapter three  the crown's and the brazier's last words left in the middle · one gust, one scene · what is hidden is not
##                  in the way · a flower brought on the broom, high up · ice at the window before anybody has asked · who
##                  walks, walks · closed in the middle of the girl's joy, of the child's words, of the night at the inn, of
##                  a cast that has just landed

const Route := preload("res://tests/story/route.gd")
const Stage1 := preload("res://systems/story/client/ep1_stage.gd")
const Chores := preload("res://systems/story/client/ep1_04.gd")
const Lib2 := preload("res://systems/story/client/ep2_lib.gd")
const Gate := preload("res://systems/story/client/ep2_gate.gd")
const Trays := preload("res://systems/story/client/ep2_trays.gd")
const FILE_TIMEOUT := 1500.0

var t
var g
var S
var Q
var P
var sv
var R
var C
var said: Array = []


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	sv = g.sys("save")
	C = g.sys("cast")
	R = Route.new(t)
	var kept := {"state": sv.state.duplicate(true), "pos": P.pos, "started": sv.started, "disabled": sv.disabled, "outfit": P.outfit}
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	var note := func(e): said.append(str(e.id))
	g.on("dialogue:start", note)
	await _breakfast()
	await _rain()
	await _porch()
	await _paper()
	await _flight()
	await _branch()
	await _book()
	await _hatch()
	await _applicant()
	await _chase()
	_tray()
	await _mock()
	await _light()
	await _crown()
	await _favourite()
	await _queue()
	await _gust()
	await _window()
	await _brazier()
	await _closed()
	await _solid()
	g.off("dialogue:start", note)
	R.inp.sim_release_all()
	await R.dismount()
	if R.cam:
		R.cam.release()
	sv.state = kept.state
	sv.started = kept.started
	sv.disabled = kept.disabled
	Q.refresh()
	if P.outfit != kept.outfit:
		await P.set_outfit(kept.outfit, true)
	P.teleport(kept.pos, true)
	g.mode = "play"
	await t.frames(5)


## The story at this step, with everything she knows by then.
func _to(quest: String, step: String) -> void:
	R.inp.sim_release_all()
	await R.read(func(): return not S.busy and not S.dialogue.active)
	for q in ["apprentice", "mages", "flowers"]:
		sv.state.quests.erase(q)
	Q.debug_skip_to(quest, step)
	for el in ["wind", "water", "fire", "ice"]:
		sv.state.spells[el] = maxi(int(sv.state.spells.get(el, 0)), 2)
	await R.f(5)
	said.clear()


func _on_foot(p: Vector3) -> void:
	await R.dismount()
	await R.place(Vector3(p.x, S.ground(p.x, p.z, p.y + 2.0), p.z))


## Her lines read, the scene over (or `sec` gone).
func _quiet(cond: Callable, sec := 40.0) -> bool:
	var end: float = R.game_time() + sec
	while not cond.call() and R.game_time() < end:
		if S.dialogue.active:
			R.ui.input.press("Space")
		await R.f(3)
	return cond.call()


# ---- chapter one --------------------------------------------------------------------------------------------------------

func _breakfast() -> void:
	await _to("apprentice", "c_e1_day4")
	var B = Stage1.of(S)
	await _on_foot(S.anchor("c_e1_table") + Vector3(0, 0, 2.0))
	B.lset("ep1_endured", 0)
	B.lset("ep1_protests", 0)
	var live := [true]
	Chores._breakfast(B, "c_e1_day4", func(): return live[0])
	await _quiet(func(): return said.has("c_e1_day4e") or said.has("c_e1_day4p"), 60.0)
	t.ok(said.has("c_e1_day4e"), "she has gone along without a word (%s)" % [said])
	live[0] = false                 # the journey is left here
	await _quiet(func(): return not S.dialogue.active, 20.0)
	await R.wait(0.5)
	t.eq(int(B.lget("ep1_endured")), 0, "a breakfast left in the middle does not count yet")
	live[0] = true
	said.clear()
	Chores._breakfast(B, "c_e1_day4", func(): return live[0])
	await _quiet(func(): return said.has("c_e1_day4End") and not S.dialogue.active, 60.0)
	await R.f(5)
	t.eq([int(B.lget("ep1_endured")), int(B.lget("ep1_protests"))], [1, 0], "eaten to the end it counts once")
	P.stage_seat()


func _rain() -> void:
	await _to("apprentice", "c_e1_summer")
	var Y = Stage1.of(S).year
	var line: Vector3 = Y._line_center()
	Y._rain.merge({"on": true, "pos": line + Vector3(8.0, 3.2, 0.0), "home": line + Vector3(8.0, 3.2, 0.0), "wet": 0.0, "hail": 0.0,
		"push": Vector3.ZERO, "gone": false, "how": "", "i": 0}, true)
	await _on_foot(line + Vector3(120, 0, 0))
	var was: Vector3 = Y._rain.pos
	await R.wait(3.0)
	t.ok(Y._rain.on and (Y._rain.pos as Vector3).distance_to(was) < 0.1, "nobody at the line: the cloud waits (%.1f m on its way)" % (Y._rain.pos as Vector3).distance_to(was))
	await _on_foot(line + Vector3(0, 0, 6.0))
	await R.wait(2.0)
	t.ok((Y._rain.pos as Vector3).distance_to(was) > 1.0, "she is back: it comes on")
	was = Y._rain.pos
	g.mode = "map"
	await R.wait(1.5)
	t.ok((Y._rain.pos as Vector3).distance_to(was) < 0.1, "it waits while she reads the map")
	g.mode = "play"
	Y._rain.on = false


func _porch() -> void:
	await _to("apprentice", "c_e1_winterRime")
	var Y = Stage1.of(S).year
	await _on_foot(S.anchor("c_e1_winterPath"))
	t.ok(Y.roof.runs.all(func(r): return not r.on and not r.node.visible and r.landed.visible), "the roof she has cleared stays clear")
	t.ok(not Y.winter_set.seat_snow.visible and not Y.winter_set.steam.visible, "… and the bench, and the cup has cooled")
	await _to("apprentice", "c_e1_eave")
	t.ok(Y.roof.runs.all(func(r): return r.on and r.node.visible), "before her lesson the snow lies on all three")


func _paper() -> void:
	var yard: Vector3 = S.anchor("c_e1_yardFather")
	await _on_foot(yard + Vector3(300, 0, 60))
	await _to("apprentice", "c_e1_home")
	var Y = Stage1.of(S).year
	var there := func() -> bool:
		var n = C.get_npc("father")
		return n != null and n.holder != null and is_instance_valid(n.holder) and is_instance_valid(Y.paper) and Y.paper.is_visible_in_tree() \
			and Y.paper.global_position.distance_to(n.holder.global_position + Vector3(0, 1.1, 0)) < 0.7
	await _on_foot(yard + Vector3(2.5, 0, 2.5))
	t.ok(await R.until(there, 6.0), "father sits behind his newspaper when she comes home")
	await _on_foot(yard + Vector3(300, 0, 60))
	t.ok(await R.until(func(): return not is_instance_valid(C.get_npc("father").holder), 6.0), "(his model is let go)")
	await _on_foot(yard + Vector3(2.5, 0, 2.5))
	t.ok(await R.until(there, 6.0), "… and again after she has been away")
	await _to("apprentice", "c_e1_door")
	await R.f(5)
	t.ok(not is_instance_valid(Y.paper) or not Y.paper.is_visible_in_tree(), "at the door he has put it down")


## The chase through the trees comes by its ninth mark again at the seventeenth, five metres higher.
func _flight() -> void:
	await _to("apprentice", "c_e1_chaseRun")
	var k = S.layer.kit
	var pts: PackedVector3Array = k._pts
	await R.mount()
	k._v["next"] = 8
	P.teleport(pts[16], false)
	await R.f(6)
	t.eq(int(k._v.get("next", 0)), 8, "the seventeenth mark is nothing yet for one who is on her way to the ninth")
	P.teleport(pts[10], false)
	await R.f(6)
	t.eq(int(k._v.get("next", 0)), 11, "a short cut to a mark further on counts those before it")
	P.teleport(pts[20], false)
	await R.f(6)
	t.eq(int(k._v.get("next", 0)), 21, "… also a long one")


# ---- chapter two --------------------------------------------------------------------------------------------------------

func _branch() -> void:
	await _to("mages", "c_e2_campFire")
	var ring: Vector3 = S.anchor("c_e2_fireRing")
	await _on_foot(ring + Vector3(0, 0, 1.6))
	S.interact()
	var craft = g.sys("craft")
	var lying := func() -> Array: return craft.parts_near(ring, 14.0).filter(func(p): return str(p.type) == "log_short")
	await _quiet(func(): return not S.dialogue.active and lying.call().size() == 3, 40.0)
	t.eq(lying.call().size(), 3, "three dry branches round the camp")
	lying.call()[0].global_position = ring + Vector3(60, 8, 0)
	await R.f(3)
	t.eq(lying.call().size(), 2, "one is flung down the road")
	await R.wait(3.0)
	t.eq(lying.call().size(), 3, "… and lies where it lay at first again")
	_again()


func _book() -> void:
	var XT = load("res://tests/test_story_x_ep2.gd")
	for book in ["herbs", null]:
		await _to("mages", "c_e2_campSupper")
		S.layer.kit.ledger.set_var("ep1_volume", book)
		await XT._camp_supper(R, "c_e2_campSupper")
		var which: Array = said.filter(func(id): return str(id).begins_with("c_e2_campSupper_") and not id in ["c_e2_campSupper_a", "c_e2_campSupper_hat", "c_e2_campSupper_stars"])
		t.eq(which, ["c_e2_campSupper_" + ("herbs" if book == "herbs" else "vol1")], "the book from her bag (%s)" % book)
	for b in ["nicole", "herbs", "theory", "stars", "diary"]:
		t.ok(g.has_text("story.dlg.client.c_e2_campSupper_" + b), "she has something to say about each: %s" % b)
	var steps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/ep1/steps.json")).inserts
	var pack := []
	for x in steps:
		for s in x.steps:
			if s.id == "c_e1_pack":
				pack = s["values"]
	t.eq(pack, ["nicole", "herbs", "theory", "stars", "diary"], "… of those she can pack")


func _hatch() -> void:
	await _to("mages", "c_e2_race")
	var stg = Lib2.stage()
	var top: Vector3 = S.anchor("c_e2_hatch")
	await _on_foot(top + Vector3(12, 0, 40))
	var man = C.get_npc("e2Hatchman")
	t.ok(await R.until(func(): return man.holder != null and stg._hatch_top != Vector3.ZERO, 8.0), "the neighbour has a model, and his window is there")
	stg._hatch.phase = "gone"
	await R.f(3)
	C._erase(man)
	t.ok(await R.until(func(): return man.holder != null and is_instance_valid(man.holder), 8.0), "she has been far away: it is built again")
	await R.f(3)
	t.ok(not man.holder.visible, "he has flown off, and stays away")


func _applicant() -> void:
	await _to("mages", "c_e2_applicant")
	await _on_foot(S.anchor("c_e2_applicantSpot") + Vector3(-4, 0, 5))
	var man = C.get_npc("e2Applicant")
	t.ok(await R.until(func(): return man.actor != null, 8.0), "the applicant is there")
	Lib2.stage().hold["e2Applicant"] = true      # as in the scene: she has steadied him, he stands on the road
	C.air_pose("e2Applicant", S.anchor("c_e2_applicantSpot"), 0.0, false)
	await R.f(5)
	var live := [true]
	var from: Vector3 = man.pos
	Gate._walk_off(S, func(): return live[0])
	await R.wait(1.2)
	t.ok(man.actor.current == "walk" and man.pos.distance_to(from) > 0.8, "he walks out of the gate on his legs (%s)" % man.actor.current)
	live[0] = false
	await R.f(4)
	t.ok(man.pose != "walk", "… and stands when the way ends")


## Up the canyon, over the keep and down the same canyon again: every mark of it, in turn.
func _chase() -> void:
	await _to("mages", "c_e2_kidsChase")
	var k = S.layer.kit
	var pts: PackedVector3Array = k._pts
	await R.mount()
	P.teleport(pts[0] + Vector3(0, 30, 0), false)
	await _quiet(func(): return not S.dialogue.active and not S.busy, 30.0)
	var seen := []
	for i in pts.size():
		if R.step() != "c_e2_kidsChase":
			break
		P.teleport(pts[i], false)
		await R.f(8)
		seen.append(int(k._v.get("next", 0)) if R.step() == "c_e2_kidsChase" and k._v is Dictionary else pts.size())
		if i == 3:
			await R.wait(1.0)
			t.eq(int(k._v.get("next", 0)), 4, "at the canyon's end the way goes up to the keep, not back")
	t.eq(seen, range(1, pts.size() + 1), "one mark after the other")
	t.ok(await R.until(func(): return R.step() != "c_e2_kidsChase", 4.0), "the children are caught at the last one")


func _mock() -> void:
	await _to("mages", "c_e2_mock")
	var c: Vector3 = S.anchor("c_e2_mockSky")
	await _on_foot(S.anchor("c_e2_mockSaya") + Vector3(0, 0, 1.6))
	await R.until(func(): return R.g.sys("interact").current != null, 4.0)
	Lib2.lset("mock", "")
	S.interact()
	await R.f(10)
	var hp: float = P.hp
	var end: float = R.game_time() + 60.0
	while R.game_time() < end and str(Lib2.lget("mock", "")) == "":
		if not P.on_broom and not S.dialogue.active:
			await R.mount()
		if P.on_broom and P.pos.y < c.y + 15.0 and not Lib2.stage() == null and _riders_up(c) > 0:
			P.teleport(c + Vector3(0, 19, 0), false)
		for id in ["e2KidA", "e2KidB", "e2KidC", "saya"]:
			var to: Vector3 = (C.pos_of(id) as Vector3) - P.pos
			if to.length() > 0.5:
				g.emit("spell:cast", {"spell": "wind", "caster": "player", "pos": P.pos, "dir": to.normalized(), "form": "small"})
		await R.f(6)
	await R.until(func(): return S.dialogue.active, 8.0)
	t.ok(said.has("c_e2_mock_win"), "she has blown them all off their brooms (%s)" % [said])
	t.ok(P.grounded and not P.on_broom and absf(P.pos.y - S.ground(P.pos.x, P.pos.z, P.pos.y + 1.0)) < 0.3, "she stands on the grass when Saya speaks (%.1f m up, on the broom: %s)" % [P.pos.y - S.ground(P.pos.x, P.pos.z, P.pos.y + 1.0), P.on_broom])
	t.ok((C.pos_of("saya") as Vector3).distance_to(P.pos) < 6.0, "… before her")
	await _quiet(func(): return R.step() != "c_e2_mock", 40.0)
	t.ok(is_equal_approx(P.hp, hp), "… and has not been hurt (%.0f of %.0f)" % [P.hp, hp])
	t.ok(R.step() != "c_e2_mock", "the exam is over")


## A step waits while she sleeps by a fire or is about elsewhere: its scene has the light its words speak of.
func _light() -> void:
	var B = g.sys("byways")
	var sun := func() -> float: return fposmod(S.beats._angle_now(), TAU)
	var spoken := func() -> bool: return S.dialogue.active
	await _to("mages", "c_e2_mossPatch")
	await R.wait(1.5)
	await B.rest(9.0)
	t.ok(sun.call() < 2.0, "she has slept until the forenoon (%.2f)" % sun.call())
	await _on_foot(S.target(S.current()) + Vector3(0.6, 0, 0.6))
	S.interact()
	t.ok(await R.until(spoken, 10.0) and sun.call() > 3.9 and sun.call() < 4.6, "the roofs lie in the moonlight they speak of (%.2f)" % sun.call())
	_again()
	await _to("mages", "c_e2_innHatch")
	await R.wait(1.5)
	await B.rest(2.0)
	await _on_foot(S.target(S.current()) + Vector3(0.6, 0, 0.6))
	var late: float = sun.call()
	S.interact()
	await R.wait(2.0)
	t.ok(S.busy and absf(sun.call() - late) < 0.1 and late > 3.3, "an evening two hours on goes on (%.2f, was %.2f)" % [sun.call(), late])
	_again()
	await _to("flowers", "c_e3_dusk")
	await R.wait(1.5)
	await B.rest(13.0)
	t.ok(sun.call() < 1.5, "and again until the forenoon (%.2f)" % sun.call())
	await _on_foot(S.anchor("c_e3_brazier") + Vector3(0, 0, 3.0))
	t.ok(await R.until(func(): return S.dialogue.active and said.has("c_e3_dusk"), 20.0) and sun.call() > 2.9 and sun.call() < 3.3, "the flowers are burnt in the evening (%.2f, %s)" % [sun.call(), said])
	_again()


## Three cups under the broom, flown as smoothly as one can: the machine may hold its breath, only a hard stop throws them.
func _tray() -> void:
	var T: Dictionary = Trays._tray()
	var st: Dictionary = Trays._laid(T, 0)
	var on := func() -> int: return st.cups.filter(func(c): return c.on).size()
	var way := {"at": S.anchor("c_e2_kitchen") + Vector3(0, 12, 0), "speed": 0.0}
	var fly := func(sec: float, dt: float) -> void:
		var left := sec
		while left > 0.001:
			way.speed = move_toward(float(way.speed), 12.0, 4.0 * dt)
			way.at += Vector3(1, 0, 0) * float(way.speed) * dt
			Trays._swing(st, T, way.at, dt)
			left -= dt
	fly.call(5.0, 1.0 / 60.0)
	t.eq(on.call(), 3, "a tray flown straight on keeps its cups")
	for long: float in [0.1, 0.25, 0.4]:
		fly.call(long, long)
		fly.call(1.5, 1.0 / 60.0)
		t.eq(on.call(), 3, "… through a frame of %.2f s" % long)
	fly.call(3.0, 1.0 / 25.0)
	t.eq(on.call(), 3, "… at twenty-five frames a second")
	way.at += Vector3(0, -40, 300)
	fly.call(1.5, 1.0 / 60.0)
	t.eq(on.call(), 3, "… and when she is put somewhere else")
	for i in 90:                      # against a wall
		Trays._swing(st, T, way.at, 1.0 / 60.0)
	t.ok(on.call() < 3, "a hard stop throws them (%d left)" % on.call())
	T.root.queue_free()


func _riders_up(c: Vector3) -> int:
	return ["e2KidA", "e2KidB", "e2KidC", "saya"].filter(func(id): return (C.pos_of(id) as Vector3).y > c.y + 6.0).size()


# ---- chapter three ------------------------------------------------------------------------------------------------------

func _x():
	return S.layer.module("ep3")


func _crown() -> void:
	await _to("flowers", "c_e3_crown")
	_x().vars()["e3_picks"] = {"0": true, "1": true, "2": true}      # saved with the third flower in her hand
	_x().reset("c_e3_crown", true)
	await _on_foot(S.anchor("meadow"))
	t.ok(await _quiet(func(): return R.step() != "c_e3_crown", 30.0), "three flowers picked, the last words left: they are said again and the crown is made (%s)" % [said])
	t.eq(said.count("c_e3_crownDone"), 1, "… once")


func _favourite() -> void:
	await _to("flowers", "c_e3_fav")
	var X = _x()
	var girl: Vector3 = X.npc_pos("flowerGirl")
	await R.go(girl + Vector3(0.5, 16, 0.5), {"air": true})
	X.vars()["e3_holding"] = 2
	await R.wait(1.0)
	t.ok(P.on_broom and P.control and not X.field._trying and not said.has("c_e3_favTry"), "sixteen metres over the girl nothing is handed to her (%s)" % [said])
	await _on_foot(girl + Vector3(1.6, 0, 1.2))
	t.ok(await R.until(func(): return X.field._trying or said.has("c_e3_favTry"), 6.0), "beside her it is")
	await _quiet(func(): return not X.field._trying and not S.busy, 30.0)
	# the right one at the first guess, and the game closed in the middle of her joy
	await _to("flowers", "c_e3_fav")
	X.set_led("fav", "")
	X.set_led("favTries", 0)
	X.vars()["e3_holding"] = 0
	await _on_foot(girl + Vector3(1.6, 0, 1.2))
	t.ok(await _quiet(func(): return str(X.led("fav", "")) != "", 20.0), "red it is")
	_again()
	t.ok(await _quiet(func(): return R.step() != "c_e3_fav" and not S.busy, 40.0), "closed there and opened again, the chapter goes on (%s)" % [said])
	t.eq(said.count("c_e3_favTry"), 1, "… she is glad of it once more")
	t.eq([str(X.led("fav", "")), int(X.led("favTries", 0))], ["first", 1], "… and it is still the first guess")


func _queue() -> void:
	await _to("flowers", "c_e3_queue")
	var T = _x().town
	await _on_foot(S.anchor("c_e3_queueEnd") + Vector3(2, 0, 3))
	await _quiet(func(): return not S.busy and not S.dialogue.active, 30.0)
	var man = C.get_npc("e3Trader")
	t.ok(await R.until(func(): return man.actor != null, 8.0), "the trader stands in the queue")
	T._walkers.clear()
	T._go("e3Trader", man.pos, man.pos + Vector3(0, 0, -4), 1.35)
	await R.wait(0.8)
	t.eq(man.actor.current, "walk", "who moves up in the queue walks")
	await R.wait(3.6)
	t.ok(man.pose != "walk" and man.actor.current != "walk", "… and stands again (%s)" % man.actor.current)


func _gust() -> void:
	await _to("flowers", "c_e3_wand")
	var X = _x()
	var D = load("res://tests/test_story_x_ep3.gd").Drive.new(R)
	var young: Vector3 = X.npc_pos("youngGuard")
	await _on_foot(young + Vector3(0, 0, 4.0))
	await _quiet(func(): return not S.busy and not S.dialogue.active, 20.0)
	if X.town.w4_state == "wait":
		await D.cast_at("wind", young + Vector3(0, 1.2, 0))
	t.eq(str(X.led("wand", "")), "cast", "her gust reaches the young guard before the senior does")
	await _quiet(func(): return R.step() != "c_e3_wand" and not S.busy, 60.0)
	await R.wait(1.0)
	t.eq(said.count("c_e3_senior"), 1, "one gust, one scene (%s)" % [said])
	t.ok(R.step() != "c_e3_wand", "and the story goes on")


func _window() -> void:
	await _to("flowers", "c_e3_stall")
	var X = _x()
	var sill: Vector3 = X.anchor("c_e3_sill")
	sill.y = X.height(sill.x, sill.z) + 1.2
	X.town._ice_at(sill, 1.0)
	await R.f(5)
	t.ok(not X.town._iced and not X.led("ice", false), "ice at the window before anybody has asked for it is only ice")
	X.vars()["e3_stallTalked"] = true
	X.town._ice_at(sill, 1.0)
	await R.f(5)
	t.ok(X.town._iced or X.led("ice", false), "after the talk it is what the child wanted")
	await _quiet(func(): return R.step() != "c_e3_stall" and not S.busy, 40.0)
	# in the save the flower stands on the sill, and the child has not said a word yet
	sv.state.flags.erase("e3_stall")
	await _to("flowers", "c_e3_stall")
	X.vars()["e3_stallTalked"] = true
	X.set_led("ice", true)
	await _on_foot(X.anchor("c_e3_stall") + Vector3(1.0, 0, 1.5))
	_again()
	t.ok(await _quiet(func(): return R.step() != "c_e3_stall" and not S.busy, 40.0), "closed before the child has found her words: she says them when the game is opened again, and the chapter goes on (%s)" % [said])
	t.eq(said.count("c_e3_iceFlower"), 1, "… once")


func _brazier() -> void:
	sv.state.flags["e3_duskLit"] = true          # saved in the middle of the old guard's words: the fire burns
	await _to("flowers", "c_e3_dusk")
	await _on_foot(S.anchor("c_e3_brazier") + Vector3(3.5, 0, -3.0))
	t.ok(await _quiet(func(): return R.step() != "c_e3_dusk", 60.0), "the old guard says it again and the chapter goes on (%s)" % [said])
	t.eq(said.count("c_e3_duskTalk"), 1, "… once")


## The game closed at this moment and opened again: the story begins anew over what the save holds.
func _again() -> void:
	said.clear()
	S.start(true)


func _closed() -> void:
	var X = _x()
	await _to("flowers", "inn")
	await _on_foot(S.target(S.current()) + Vector3(0, 0, 1.2))
	await _quiet(func(): return not S.busy and not S.dialogue.active, 20.0)
	S.interact()
	t.ok(await R.until(func(): return S.dialogue.active and said.has("inn"), 10.0), "she lies on the bed and counts the boards")
	var night: float = S.beats._angle_now()
	_again()
	await R.wait(2.5)
	t.ok(R.step() == "inn" and absf(angle_difference(S.beats._angle_now(), night)) < 0.05, "closed in the middle of the night she has the night still before her (%.2f, was %.2f, at %s)" % [S.beats._angle_now(), night, R.step()])
	await _to("flowers", "c_e3_well")
	X.vars()["e3_stallTalked"] = true
	X.vars().erase("e3_herbs")
	X.plaza._water_at(X.plaza._box(), 1.0)
	t.ok(X.plaza._herbing, "the water has reached the herbs")
	_again()
	await R.wait(3.0)
	t.ok(not said.has("c_e3_herbs"), "a journey opened before the child has seen it does not begin with her words (%s)" % [said])
	var bare: Array = []
	for f in DirAccess.get_files_at("res://systems/story/client"):
		if f.begins_with("ep3_") and f.ends_with(".gd"):
			for line in FileAccess.get_file_as_string("res://systems/story/client/" + f).split("\n"):
				if line.strip_edges().begins_with("await X.wait("):
					bare.append("%s: %s" % [f, line.strip_edges()])
	t.eq(bare, [], "whoever waits in chapter three asks whether the journey is still the same")


## Every body of the chapter's set pieces: in the way when one sees it, not in the way when one does not.
func _solid() -> void:
	var X = _x()
	for step in ["woods", "c_e3_crown", "c_e3_stall", "c_e3_dusk", "c_e3_sill", "c_e3_prints", "c_e3_flyon"]:
		await _to("flowers", step)
		await R.f(3)
		var ghosts := 0
		var there := 0
		for n in [X.wood.g1, X.wood.g2, X.town.g4, X.town.g5]:
			if n == null:
				continue
			for b in n.find_children("*", "StaticBody3D", true, false):
				if b.is_visible_in_tree():
					there += int(b.collision_layer != 0)
				else:
					ghosts += int(b.collision_layer != 0)
		t.eq(ghosts, 0, "%s: nothing she cannot see is in her way (%d she can)" % [step, there])
	await _to("flowers", "c_e3_stall")
	t.ok(X.town.stall5.is_visible_in_tree() and X.town.stall5.find_children("*", "StaticBody3D", true, false).all(func(b): return b.collision_layer != 0), "by day the stall is there, and one cannot walk through it")
