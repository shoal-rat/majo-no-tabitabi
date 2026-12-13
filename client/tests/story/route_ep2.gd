extends RefCounted
## Episode two's route (quest "mages", 30 steps, web tools/acceptance/journey-story-input.js part "first"/"last" for
## these steps): plays from ANY current step of the episode to the parting at the gate. Every beat goes through the real
## interact, dialogue, broom, spell and input paths; travel is R.go (test mode: placed there; route mode: flown).
## Lessons are flown with the broom's own controls (forward / back / climb / descend, the broom key), as the web's test
## drives them with keys. Save points (R.checkpoint): the sign tour half done, the lodge, the search half done, after the
## hoop course, the old witch. Not a test file itself (tests/test_story_ep2.gd runs it).
##
##   var route = load("res://tests/story/route_ep2.gd").new()
##   await route.play(R)          # R = tests/story/route.gd after t.boot()
##   route.seen                   # step ids passed, in order · route.notes (what each lesson took)

const MAX_STEPS := 200

var R
var g
var S
var Q
var P
var inp
var I
var seen: Array = []
var notes: Array = []
var _cp: Dictionary = {}


func play(r) -> void:
	R = r
	g = R.g
	S = R.S
	Q = R.Q
	P = R.P
	inp = R.inp
	I = g.sys("interact")
	var n := 0
	while R.quest() == "mages" and n < MAX_STEPS:
		n += 1
		var id: String = R.step()
		if id == "":
			break
		if seen.is_empty() or seen.back() != id:
			seen.append(id)
		var st = S.current()
		if st is Dictionary and str(st.get("hour", "")) != "":
			await _eclipse_over()
		match id:
			"lake":
				await _lake()
			"wilds":
				await _post_road()
				var a: Vector3 = S.anchor("wilds")
				await R.go(Vector3(a.x + 40.0, S.ground(a.x + 40.0, a.z) + 27.0, a.z), {"air": true})
				await R.until(func(): return R.step() != id, 4.0)
			"gate":
				var a: Vector3 = S.anchor("gate")
				# in from the south, low under the arch
				await R.go(Vector3(a.x, a.y + 3.8, a.z + 22.0), {"air": true})
				await R.go(Vector3(a.x, a.y + 3.3, a.z + 2.0), {"air": true, "r": 1.5})
				await R.until(func(): return R.step() != id, 4.0)
			"roofs":
				await _roofs()
			"collision":
				await _collision()
			"roofWindow":
				await _beat(id)
			"lodge":
				await _inn_in()
				await _save_point("lodge")
				await R.outfit(id)
				await R.talk(id)
			"search":
				await _search()
			"room", "return", "hat", "lastNight":
				await _inn_in()
				await R.talk(id)
				if id == "hat":
					await _hat()
			"course":
				await _course()
			"stopStart":
				await _save_point("course")
				await _stop_start()
			"letGo":
				await _let_go()
			"bottle":
				await _bottle()
			"residents":
				await _inn_out()
				await _residents()
			"clue":
				await _inn_out()
				await _save_point("clue")
				await R.talk(id)
			_:
				if id.begins_with("c_") and R.has_client_route("ep2"):
					await R.client_step("ep2", id)
				elif st is Dictionary and str(st.get("action", "")) != "":
					if id in ["teach", "depart", "jeweller", "grandInn", "inquire", "searchEnd"]:
						await _inn_out()
					await R.talk(id)
		# the beat may close with a dialogue of its own (lesson2 / lesson3 after the course and the stop ring)
		await _settle()
		if R.quest() == "mages" and R.step() == id and R.stuck(id):
			return


# ---- helpers --------------------------------------------------------------------------------------------------------------

## Only this road is part of the chapter. Follow physical stops through the interaction system.
func _post_road() -> void:
	var bells = g.sys("windbells")
	var road: Dictionary = bells.routes[0]
	for k in 3:
		if bells.stage(0) > k:
			continue
		await R.go(road.points[k], {"walk": true, "r": 1.8})
		if k != 1:
			var ready: bool = await R.until(func(): return bells._enabled(0, k) and I.current != null, 3.0)
			R.ok(ready, "east road stop %d" % k)
			if not ready:
				return
			inp.sim_tap("interact")
			await R.f(4)
			await R.read(func(): return not S.dialogue.active, 24)
		await R.until(func(): return bells.stage(0) > k, 3.0)
	R.ok(bells.stage(0) == 3, "the mail reaches East Hill before the wilds")


## Read any dialogue still open and wait until no beat plays.
func _settle() -> void:
	await R.read(func(): return not S.dialogue.active and not S.busy and g.mode == "play")


## The eclipse over the lake runs 36 s and then hands the sky back to the journey clock at the lake's sun (weather.gd):
## flown, the city is minutes away; placed there, wait for it to end before the city's steps.
func _eclipse_over() -> void:
	var f: Dictionary = R.sv.flags()
	if f.get("journey_eclipse_running", false):
		var ok: bool = await R.until(func(): return not R.sv.flags().get("journey_eclipse_running", false), 40.0)
		R.ok(ok, "the eclipse is over before the story's hours begin")
		await R.f(3)


## One save point per name, at most.
func _save_point(name: String) -> void:
	if _cp.has(name):
		return
	_cp[name] = true
	await R.checkpoint(name)


func _in_inn() -> bool:
	var d: Vector3 = S.anchor("innDoor")
	return Vector2(P.pos.x + 2119.0, P.pos.z + 514.0).length() < 9.0 and P.pos.y < 33.0 and P.pos.z < d.z


## Into the cheap inn by its street door (route mode walks in; test mode places her inside).
func _inn_in() -> void:
	if _in_inn():
		return
	var door: Vector3 = S.anchor("innDoor")
	await R.go(door + Vector3(0, 0, 2.5), {"walk": true, "r": 1.2})
	await R.go(door + Vector3(0, 0, -2.0), {"walk": true, "r": 1.3})


## Out of the inn by its street door.
func _inn_out() -> void:
	if not _in_inn():
		return
	var door: Vector3 = S.anchor("innDoor")
	await R.go(door + Vector3(0, 0, -1.5), {"walk": true, "r": 1.2})
	await R.go(door + Vector3(0, 0, 3.0), {"walk": true, "r": 1.3})


## Stop the broom where she is (back held until she hangs still).
func _brake() -> void:
	inp.sim_move(0.0, 0.0)
	if not P.on_broom or P.broom == null:
		return
	if absf(P.broom.speed) > 0.5:
		inp.sim_move(0.0, -1.0)
		await R.until(func(): return absf(P.broom.speed) <= 0.5, 4.0)
	inp.sim_move(0.0, 0.0)
	await R.f(2)


## Hold the broom on a heading and a height this frame (the route pilot's way of steering, route.gd _autopilot).
func _steer(goal: Vector3, y: float) -> void:
	var d := Vector2(goal.x - P.pos.x, goal.z - P.pos.z)
	var yaw := atan2(d.x, d.y)
	P.broom.heading = yaw
	P.broom.course = yaw
	P.yaw = yaw
	inp.sim_up("jump")
	inp.sim_up("descend")
	if P.pos.y < y - 0.6:
		inp.sim_down("jump")
	elif P.pos.y > y + 0.6:
		inp.sim_down("descend")


## A talk / object step whose beat runs longer than the reading (the ladder cutscene): interact, then read until the
## step moves on, guarded by game time rather than a line count.
func _beat(id: String) -> void:
	var st = S.current()
	await R.dismount()
	var p: Vector3 = S.target(st)
	if R.fly:
		# a roof-top target: down onto the roof from the broom (walking there would end in the street)
		await R.go(p + Vector3(0.0, 1.2, 1.6), {"air": true, "r": 1.2})
		await R.dismount()
	else:
		await R.go(p + Vector3(0.0, 0.0, 1.6), {"walk": true, "r": 1.2})
	var offered: bool = await R.until(func(): return I.current != null, 4.0)
	R.ok(offered, "%s: interact offered at %s (she is at %s)" % [id, p, P.pos])
	inp.sim_tap("interact")
	await R.f(3)
	var t := 0.0
	while R.step() == id and t < 30.0:
		if S.dialogue.active:
			R.ui.input.press("Space")
		await R.f(3)
		t += 3.0 * g.get_process_delta_time()
	R.ok(R.step() != id, "%s: the beat played and the step moved on (now %s)" % [id, R.step()])


# ---- the steps ---------------------------------------------------------------------------------------------------------------

func _lake() -> void:
	var a: Vector3 = S.anchor("lakeCrossing")
	# 21 m over the water (the flooded lake's surface is the anchor's height, its bed far below)
	await R.go(Vector3(a.x, maxf(a.y, S.ground(a.x, a.z)) + 21.0, a.z), {"air": true})
	var ok: bool = await R.until(func(): return R.step() != "lake", 60.0)
	R.ok(ok and R.sv.flag("journey_eclipse_peak"), "lake: the eclipse peaked over the trial lake")
	# she watches it to the end (a step's hour set while it runs would be undone when it hands the sky back)
	await _eclipse_over()


## The four shop plaques on the roofs, in the order the marker lists them (a save half way).
func _roofs() -> void:
	for k in 8:
		if R.step() != "roofs":
			break
		if S.beats.count(S.vars().get("signs")) >= 2:
			await _save_point("roofs")
		var left: Array = Q.targets("mages")
		if left.is_empty():
			break
		var before: int = S.beats.count(S.vars().get("signs"))
		await R.go(left[0] + Vector3(0, 1.5, 0), {"air": true, "r": 3.0})
		await R.until(func(): return S.beats.count(S.vars().get("signs")) > before or R.step() != "roofs", 3.0)
	notes.append({"roofs": S.beats.count(S.vars().get("signs")) if S.vars() is Dictionary else -1})


## Low over the accident roof: the crash plays as a cutscene, then Saya's lines.
func _collision() -> void:
	var r: Vector3 = S.anchor("roof")
	var g8: Vector3 = S.anchor("gate")
	# up the gate street at roof height, then onto the roof
	await R.go(Vector3(g8.x, r.y + 7.0, r.z), {"air": true})
	await R.go(Vector3(r.x, r.y + 5.0, r.z + 6.0), {"air": true, "r": 2.0})
	var hit: bool = await R.until(func(): return S.busy, 4.0)
	R.ok(hit and g.mode == "cutscene", "collision: the roof crash plays as a cutscene")
	await R.read(func(): return R.step() != "collision", 300)
	R.ok(not R.sv.flag("majo_brooch"), "collision: the brooch is lost in the crash")


## The moonlit search: each glint from the broom (street, balcony, eaves, ridge), Saya's lines at each (a save half way).
func _search() -> void:
	await _inn_out()
	for sid in ["alley", "balcony", "eaves", "ridge"]:
		if R.step() != "search":
			break
		var found = S.vars().get("spots")
		if found is Dictionary and found.has(sid):
			continue
		if S.beats.count(found) >= 2:
			await _save_point("search")
		var gl = null
		for x in S.beats.glints:
			if x.id == sid:
				gl = x
		R.ok(gl != null and gl.node.visible, "search: the %s glint shows" % sid)
		if gl == null:
			continue
		# again if the press missed it (she drifted off the prompt, or another spot was nearer)
		var offered := false
		for attempt in 3:
			await R.go(gl.pos - Vector3(0, 0.35, 0) + Vector3(0, 1.0, 0), {"air": true, "r": 1.0,
				"done": func(): return I.current != null and S.beats.near_spot == gl})   # this glint's own prompt
			await _brake()
			offered = await R.until(func(): return I.current != null and S.beats.near_spot == gl, 3.0)
			inp.sim_tap("interact")
			await R.f(3)
			await R.read(func(): return S.vars() is Dictionary and S.vars().get("spots", {}).has(sid) and not S.busy)
			if S.vars().get("spots", {}).has(sid):
				break
		R.ok(offered, "search: %s offers a look (she is at %s)" % [sid, P.pos])
		R.ok(S.vars().get("spots", {}).has(sid), "search: %s looked at" % sid)


## Saya's five-ring arc on the practice field, flown through each ring along the arc.
func _course() -> void:
	var a: Vector3 = S.anchor("practice")
	await _inn_out()
	await R.go(a, {"walk": true})
	await R.mount()
	inp.sim_move(0.0, 1.0)
	await R.until(func(): return P.speed > 3.0, 3.0)
	for j in 5:
		var v = S.vars()
		if R.step() != "course" or int(v.get("rings", 0)) > j:
			continue
		var goal: Vector3 = S.scenes.hoop_pos(j)
		var nxt: Vector3 = S.scenes.hoop_pos(mini(4, j + 1))
		var prv: Vector3 = S.scenes.hoop_pos(maxi(0, j - 1))
		var dir := Vector3(nxt.x - prv.x, 0, nxt.z - prv.z).normalized()
		if dir == Vector3.ZERO:
			dir = Vector3.FORWARD
		inp.sim_move(0.0, 1.0)
		await R.go(goal - dir * 3.0, {"air": true, "r": 1.0})
		await R.go(goal + dir * 3.0, {"air": true, "r": 1.0})
		await R.until(func(): return int(S.vars().get("rings", 0)) > j or R.step() != "course", 2.0)
	inp.sim_move(0.0, 0.0)
	await R.until(func(): return R.step() != "course", 3.0)
	R.ok(R.step() != "course", "course: five rings flown (%s)" % [S.debug().progress])


## Full speed into the coral ring, stop dead inside it, kick off again — twice.
func _stop_start() -> void:
	for n in 6:
		if R.step() != "stopStart" or int(S.vars().get("stops", 0)) >= 2:
			break
		var ring_node = S.beats.stop_ring()
		R.ok(ring_node != null and ring_node.visible, "stopStart: the coral ring stands on the field")
		if ring_node == null:
			return
		var ring: Vector3 = ring_node.global_position
		var start := ring + Vector3(-24.0, 0.0, 9.0)
		await R.go(start, {"air": true, "r": 1.5})
		await _brake()
		var before := int(S.vars().get("stops", 0))
		# in at speed: forward held toward the ring at its height until the lesson arms
		var armed := false
		var t := 0.0
		while t < 10.0:
			_steer(ring, ring.y)
			inp.sim_move(0.0, 1.0)
			await R.f(1)
			t += g.get_process_delta_time()
			if S.beats.lesson.armed:
				armed = true
				break
		inp.sim_up("jump")
		inp.sim_up("descend")
		# stop dead: back held until she hangs still inside the ring
		inp.sim_move(0.0, -1.0)
		var held: bool = await R.until(func(): return S.beats.lesson.phase == "held", 3.0)
		# kick off: forward again within 2.4 s
		inp.sim_move(0.0, 1.0)
		await R.until(func(): return S.beats.lesson.phase != "held", 3.0)
		inp.sim_move(0.0, 0.0)
		await R.f(4)
		var after := int(S.vars().get("stops", 0)) if S.vars() is Dictionary else before + 1
		notes.append({"stop": n, "armed": armed, "held": held, "stops": after})
		R.ok(armed and held and (after > before or R.step() != "stopStart"),
			"stopStart: in at speed, stopped dead, kicked off (%s → %s)" % [before, after])
	await R.until(func(): return R.step() != "stopStart", 3.0)


## High over the field: let go of the broom, call it back before the ground — twice.
func _let_go() -> void:
	var a: Vector3 = S.anchor("practice")
	for n in 6:
		if R.step() != "letGo" or int(S.vars().get("drops", 0)) >= 2:
			break
		var before := int(S.vars().get("drops", 0))
		await R.go(Vector3(a.x, S.ground(a.x, a.z) + 12.0, a.z), {"air": true, "r": 2.0})
		await _brake()
		await R.f(4)
		inp.sim_tap("broom")      # let go
		var falling: bool = await R.until(func(): return S.beats.lesson.phase == "falling" and S.beats.lesson.airT > 0.45, 3.0)
		inp.sim_tap("broom")      # call it back
		await R.until(func(): return P.on_broom and S.beats.lesson.phase == "idle", 3.0)
		await R.f(4)
		var after := int(S.vars().get("drops", 0)) if S.vars() is Dictionary else before + 1
		notes.append({"drop": n, "falling": falling, "drops": after, "on_broom": P.on_broom})
		R.ok(falling and (after > before or R.step() != "letGo"), "letGo: let go high up and called the broom back (%s → %s)" % [before, after])
	await R.until(func(): return R.step() != "letGo", 3.0)


## Wind at the bottle on the shed's ridge, from the ground a few steps off.
func _bottle() -> void:
	var sp = g.sys("spells")
	if sp and str(sp.get("selected")) != "wind":
		inp.sim_tap("el4")   # Digit4: wind (Book.ELEMENT_ORDER)
		await R.f(3)
	for k in 8:
		if R.step() != "bottle":
			break
		var b: Vector3 = S.beats.bottle().global_position + Vector3(0, 0.18, 0)
		var q := b + Vector3(0, 0, 6)
		await R.go(Vector3(q.x, S.ground(q.x, q.z) + 0.03, q.z), {"walk": true, "r": 1.0})
		await R.aim_at(b)
		inp.sim_tap("cast")
		await R.f(16)
		if sp:
			await R.until(func(): return sp.cooldown("wind", "small") <= 0.0, 2.0)
		await R.until(func(): return R.step() != "bottle", 1.0)
	if R.cam:
		R.cam.release()
	R.ok(R.step() != "bottle", "bottle: the wind rattled the bottle on the shed")


## Three people at the market, each asked about the brooch.
func _residents() -> void:
	var C = g.sys("cast")
	for rid in S.beats.residents:
		var id := str(rid)
		if R.step() != "residents":
			break
		if S.vars().get("asked", {}).has(id):
			continue
		# they walk about: go to where the resident is now, and again if the press reached someone else
		var offered := false
		for attempt in 3:
			var p = C.pos_of(id) if C else null
			if not (p is Vector3):
				p = S.anchor(id)
			await R.go(p + Vector3(0, 0, 1.6), {"walk": true, "r": 1.2})
			offered = await R.until(func(): return C.is_present(id) and I.current != null, 10.0)
			inp.sim_tap("interact")
			await R.f(3)
			await R.read(func(): return S.vars().get("asked", {}).has(id) and not S.busy)
			if S.vars().get("asked", {}).has(id):
				break
		R.ok(offered, "residents: %s can be asked (present %s, at %s)" % [id, C.is_present(id), P.pos])
		R.ok(S.vars().get("asked", {}).has(id), "residents: %s asked" % id)


## The hat scene: the spare hat on Saya, and the brooch back on her coat.
func _hat() -> void:
	await R.f(2)
	var C = g.sys("cast")
	R.ok(R.sv.flag("majo_saya_hat") and R.sv.flag("majo_brooch"), "hat: the hat is Saya's and the brooch is back")
	if C and P.actor:
		R.ok(absf(C.accessory_scale(P.actor, "Journey_Brooch") - 1.0) < 0.01, "hat: the brooch shows on her coat")
	var saya = C.actor("saya") if C else null
	if saya:
		R.ok(absf(C.accessory_scale(saya, "Journey_ApprenticeHat") - 1.0) < 0.01, "hat: Saya wears the spare hat")
