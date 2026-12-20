extends RefCounted
## Fran's spar (systems/combat/spar.gd, web src/story/fran-spar.js) through C.start_spar / C.stop_spar:
##   story   the lessons' hold keeps her resting; movement 1 at the 6th cast, movement 2 at hp ≤ 30; the answer to her
##           wind-up scatters it (an opening worth budget + bonus); wind throws her off the broom; break at hp 0;
##           yield when the heroine reaches her damage floor; hold after 20 casts
##   recall  movement 3 at 30 casts, every 4th spell a beam, the guard catches it, the 对波 won → a long opening
##   hygiene stop_spar ends with "" and Fran alive, no Fran foe / shot left behind, the story's node is never freed
## Use the same clearing as the story. The roof above spawn blocks the beam.

const ANSWERS := {"fan": "wind", "rain": "wind", "bubbles": "fire", "frost": "fire", "dive": "wind", "volley": "wind"}

var t
var g
var C
var P
var base := Vector3.ZERO
var ev: Array = []


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	g.mode = "play"   # plain headless runs start no journey (save flow); combat only fights in play
	C = g.sys("combat")
	P = g.sys("player")
	t.ok(C != null and C.get("spar") != null, "combat with its spar")
	if C == null or P == null:
		return
	t.eq(g.mode, "play", "in play")
	g.params["god"] = true
	g.params["nohitstop"] = true
	var start: Vector3 = P.pos
	base = g.sys("story").anchor("franTrial")
	t.ok(base.is_finite() and base != Vector3.ZERO, "duel clearing exists")
	P.teleport(base)
	g.sys("world").settle(base)
	var hooks := {}
	for n in ["spar:phase", "spar:broken", "spar:tumble", "beam:struggle", "enemy:killed", "enemy:hit", "combat:cue"]:
		hooks[n] = func(e): ev.append([n, e])
		g.on(n, hooks[n])
	await _ticks(3)
	var before: int = C.enemies.size()
	await _story_casts()
	await _story_hp_break()
	await _wind_windows()
	await _yield()
	await _hold()
	await _recall_beam()
	t.eq(C.enemies.size(), before, "no foe left behind")
	t.eq(_count("enemy:killed"), 0, "Fran is never killed")
	t.eq(_count("enemy:hit"), 0, "her hits on Fran stay out of the combat pipeline (combo, numbers)")
	for n in hooks:
		g.off(n, hooks[n])
	C.clear()
	FoeBody.clear_pool()   # release any detached sparring rigs between headless suites
	g.params.erase("god")
	g.params.erase("nohitstop")
	P.teleport(start)


# ---- helpers --------------------------------------------------------------------------------------------------------

func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _until(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await t.physics_frame
	return cond.call()


func _bout(o: Dictionary) -> Dictionary:
	var h := {"r": null}
	var f := func(): h.r = await C.start_spar(o)
	f.call()
	return h


func _log(o: Dictionary) -> Dictionary:
	var l := {"hits": 0, "fired": 0, "blocked": 0, "reflected": 0, "dodged": 0, "taken": 0, "attempts": 0}
	l.merge(o, true)
	return l


func _fran():
	for e in C.enemies:
		if e.type == "fran_spar":
			return e
	return null


func _st(k: String):
	var s = C.spar.stats
	return s.get(k) if s is Dictionary else null


func _count(name: String) -> int:
	var n := 0
	for x in ev:
		if x[0] == name:
			n += 1
	return n


func _last(name: String):
	for i in range(ev.size() - 1, -1, -1):
		if ev[i][0] == name:
			return ev[i][1]
	return null


func _home() -> void:
	P.teleport(base)
	P.vel = Vector3.ZERO
	P.guarding = false
	await _ticks(3)
	P.set("invuln", 0.0)
	P.set("iframes", 0.0)


func _leaks(what: String) -> void:
	await _ticks(3)
	t.ok(not C.spar.active and C.spar.d == null, what + ": the bout is over")
	t.ok(_fran() == null, what + ": no Fran foe left")
	var live := 0
	for s in C.shots:
		if s.alive and s.data.has("fran_spar"):
			live += 1
	t.eq(live, 0, what + ": her bolts are spent")


# ---- story: hold, movement 1 by casts, stop --------------------------------------------------------------------------

func _story_casts() -> void:
	await _home()
	var ext := Node3D.new()
	ext.name = "fran_story_node"
	g.world_root.add_child(ext)
	ext.global_position = base + Vector3(0, 0, -6)
	var log := _log({"fired": 5})
	var held := [true]
	var h := _bout({"mode": "story", "fran": ext, "pos": base, "log": log, "lessons": null, "hold": func(): return held[0]})
	await _ticks(2)
	var fr = _fran()
	t.ok(C.spar.active and fr != null, "story bout: Fran is a foe")
	if fr == null:
		return
	t.ok(fr.node == ext, "she wears the story's node")
	t.ok(C.in_combat, "in combat while the spar runs")
	t.eq(_st("phase"), 0, "movement 0 at 5 casts")
	t.eq(fr.max_hp, 105.0, "story: 105 hp")
	# Split the original 150-frame rest between idle, draw and follow-through.
	await _ticks(82)
	t.ok(not P.actor.pose._holding(0) and P.actor.pose.motion.grip == 0.0, "a held lesson alone leaves the hands empty")
	t.ok(P.play_action("cast_channel", {"face_aim": false}), "start the first casting gesture")
	await _ticks(20)
	P.actor.stop("upper", 0.12, "cast_channel")
	await _ticks(48)
	t.ok(P.actor.pose._holding(0) and P.actor.pose.motion.grip > 0.99, "remain ready between casts in the spar")
	t.eq(int(log.fired), 5, "a held lesson keeps her resting (no cast in 2.5 s)")
	t.eq(_st("stage"), "rest", "resting while held")
	g.emit("spell:clash", {"a": "guard", "result": "block", "defender": fr})
	await _ticks(2)
	t.eq(_last("combat:cue").get("kind") if _last("combat:cue") else "", "ward", "the tutor blocking is an outgoing shield contact")
	held[0] = false
	var dmg := [0.0]
	var watch := func():
		for s in C.shots:
			if s.alive and s.data.get("fran_spar", -1) != -1:
				dmg[0] = s.damage
		return _st("phase") == 1
	var ok := await _until(watch, 8.0)
	t.ok(ok, "movement 1 begins after her 6th cast")
	t.eq(int(log.fired), 6, "six casts")
	t.eq(_st("remaining"), 105.0, "by casts: hp untouched")
	t.eq(dmg[0], 7.0, "her first-movement bolt: 11 × 0.6")
	var pe = _last("spar:phase")
	t.ok(pe is Dictionary and pe.phase == 1, "spar:phase 1")
	t.ok(float(_st("remaining")) > 0.0, "Fran alive when stopped")
	C.stop_spar()
	await _ticks(2)
	t.eq(h.r, "", "stop_spar ends the bout without a result")
	t.ok(is_instance_valid(ext) and ext.is_inside_tree(), "the story's node is not freed")
	await _leaks("stop")
	ext.queue_free()


# ---- story: movement 2 by hp, answer scatters, wind tumbles, break -------------------------------------------------

func _story_hp_break() -> void:
	await _home()
	var log := _log({"hits": 70})
	var h := _bout({"mode": "story", "pos": base, "log": log})
	await _ticks(2)
	var fr = _fran()
	t.ok(fr != null and fr.node != null, "no story node: combat builds her body")
	if fr == null:
		return
	t.eq(_st("phase"), 1, "hp 35 ≤ 70: a resumed bout starts in movement 1")
	var ok := await _until(func(): return _st("stage") == "windup" and ANSWERS.has(str(_st("pattern"))), 8.0)
	t.ok(ok, "she gathers a spell")
	var pat := str(_st("pattern"))
	var dial = C.spar._circle
	t.ok(dial and dial.visible and dial.mesh.get_surface_count() == 1, "one open surface telegraphs the cast")
	if dial:
		var first = dial.mesh
		var pages := {}
		for key in dial.TINT:
			dial.open(key)
			pages[dial.mesh] = key
			t.eq(dial.mesh.get_surface_count(), 1, "one draw for " + key)
		t.eq(pages.size(), 9, "each spell has its own outline")
		dial.open(pat)
		t.ok(dial.mesh == first, "repeated spells reuse their geometry")
	C.hit(fr, {"amount": 22.0, "element": ANSWERS[pat], "source": P})
	var be = _last("spar:broken")
	t.ok(be is Dictionary and be.pattern == pat, "the answer scatters the wind-up (spar:broken)")
	t.ok(dial and not dial.visible, "an interrupt removes the tell immediately")
	t.eq(_st("stage"), "opening", "a long opening")
	t.eq(_st("remaining"), 16.0, "the opening is worth budget 14 + bonus 5")
	t.eq(_st("phase"), 1, "a new movement waits for the rest")
	t.eq(fr.hp, 16.0, "the foe's hp follows hers")
	await _ticks(2)
	t.eq(_last("combat:cue").get("kind") if _last("combat:cue") else "", "break", "a paid interrupt confirms as a break after the filter")
	ok = await _until(func(): return _st("phase") == 2, 6.0)
	t.ok(ok, "movement 2 at hp ≤ 30")
	t.ok(_st("stage") == "rest", "it begins at a rest")
	var end = C.spar.d
	var bolt = C._shots.bolt(C.spar._caster(), fr.pos + Vector3.UP, Vector3.UP, {"damage": 12.0, "life": 4.0})
	C.hit(fr, {"amount": 22.0, "element": "wind", "source": P})
	t.eq(_count("spar:tumble"), 1, "a gust throws her off the broom")
	t.ok(bolt.damage == 0.0 and bolt.life <= bolt.age, "the last gust retires outgoing fire")
	await _ticks(3)
	t.ok(h.r == null and C.spar.active, "the last gust keeps the camera while she falls")
	ok = await _until(func(): return h.r != null, 2.0)
	t.eq(h.r, "break", "her hp to 0: break")
	t.ok(end.get("settled", false) and end.recover <= 0.12, "settle before the story cut")
	t.eq(float(log.hits), 105.0, "log.hits holds every point")
	var defeated := false
	for x in ev:
		if x[0] == "combat:cue" and x[1].kind == "finish":
			defeated = true
	t.ok(not defeated, "ending a lesson never shows a kill")
	t.ok(C.spar.last is Dictionary and C.spar.last.result == "break", "last bout recorded")
	await _leaks("break")


func _wind_windows() -> void:
	for windup in [true, false]:
		await _home()
		var log := _log({"hits": 30, "fired": 12})
		var h := _bout({"mode": "story", "pos": base, "log": log})
		await _ticks(4)
		var d = C.spar.d
		var under: Vector3 = d.cur
		if windup:
			# Directly under the falling rider. She must find her own
			# footing, not push the pupil out of a successful interrupt.
			under.y = C.spar._standing(under.x, under.z)
			P.teleport(under)
			under = P.pos
		var stage := "windup" if windup else "opening"
		d.stage = stage
		d.pattern = "dive"
		d.wait = 0.6
		var n := _count("spar:tumble")
		var breaks := _count("spar:broken")
		C.hit(_fran(), {"amount": 4.0, "element": "sun", "source": P})
		var paid := float(log.hits)
		var gust := {"amount": 13.0, "element": "wind", "source": P}
		C.hit(_fran(), gust)
		C.hit(_fran(), gust)
		t.eq(_count("spar:tumble"), n + 1, "one gust grounds a rider in " + stage)
		t.eq(_count("spar:broken"), breaks + int(windup), "interrupt a windup once")
		t.eq(log.fired, 12 + int(windup), "an interrupted dive counts only once")
		t.eq(float(log.hits), paid, "a gust inside hit lock reacts without double payment")
		t.ok(d.tumble and d.wait > 2.5 and d.dive == null, "one recovery after a gust")
		t.ok(await _until(func(): return d.get("settled", false), 1.3), "land within the opening")
		t.ok(absf(d.cur.y - C.spar._standing(d.cur.x, d.cur.z)) < 0.01, "measured touchdown")
		if windup:
			var gap := Vector2(d.cur.x - P.pos.x, d.cur.z - P.pos.z).length()
			t.ok(gap > 1.0, "skirts separate at touchdown %.3f" % gap)
			t.ok(Vector2(under.x - P.pos.x, under.z - P.pos.z).length() < 0.04, "no displacement of the pupil")
			t.ok(C.spar.fran.pos.distance_to(d.cur) < 0.001, "the hittable body follows the landing")
			P.vel = d.cur.direction_to(P.pos) * -19.0
			var motion: Vector3 = P.vel
			var dir := motion.normalized()
			var near: Vector3 = P.pos + dir * 0.48
			var free: Vector3 = C.spar._give_way(near, near, 1.0 / 60.0)
			t.ok(free.distance_to(P.pos) >= 1.0, "a direct dash has space for both coats")
			t.ok(P.vel.is_equal_approx(motion), "separation never consumes the dash")
			P.vel = Vector3.ZERO
		C.stop_spar()
		await _ticks(2)
		t.eq(h.r, "", "stop after a bank")
		await _leaks("wind " + stage)


# ---- story: the heroine worn down to her floor ------------------------------------------------------------------------

func _yield() -> void:
	await _home()
	g.params.erase("god")
	P.hp = 30.0
	var log := _log({})
	var h := _bout({"mode": "story", "pos": base, "log": log})
	await _ticks(2)
	var fr = _fran()
	t.eq(P.damage_floor, 10.0, "her damage floor: clamp(hp, 1, 10)")
	if fr != null:
		P.set("invuln", 0.0)
		P.set("iframes", 0.0)
		P.take_damage(25.0, {"element": "sun", "from": fr.pos})
		t.eq(P.hp, 10.0, "her hp stops at the floor")
	await _until(func(): return h.r != null, 2.0)
	t.eq(h.r, "yield", "worn down to the floor: yield")
	t.eq(float(log.taken), 20.0, "Fran's hit is counted as taken")
	t.ok(P.damage_floor == null, "the floor is given back")
	P.hp = P.max_hp
	g.params["god"] = true
	await _leaks("yield")


# ---- story: she weathers 20 casts --------------------------------------------------------------------------------------

func _hold() -> void:
	await _home()
	var log := _log({"fired": 19, "attempts": 1})
	var h := _bout({"mode": "story", "pos": base, "log": log})
	await _ticks(2)
	t.eq(_st("phase"), 2, "19 casts: a resumed bout starts in movement 2")
	await _until(func(): return h.r != null, 8.0)
	t.eq(h.r, "hold", "20 casts and she tried: hold")
	t.eq(int(log.fired), 20, "twenty casts")
	await _leaks("hold")


# ---- recall: movement 3, the beam and the 对波 -------------------------------------------------------------------------

func _recall_beam() -> void:
	await _home()
	var log := _log({"fired": 29})
	var h := _bout({"mode": "recall", "pos": base, "log": log})
	await _ticks(2)
	var fr = _fran()
	if fr == null:
		t.fail("recall: no Fran")
		return
	t.eq(fr.max_hp, 480.0, "recall: 480 hp")
	t.eq(_st("phase"), 2, "29 casts: movement 2")
	var ok := await _until(func(): return _st("phase") == 3, 15.0)
	t.ok(ok, "recall reaches movement 3 at 30 casts")
	var pe = _last("spar:phase")
	t.ok(pe is Dictionary and pe.phase == 3, "spar:phase 3")
	C.spar.d.beam_n = 3   # the 4th spell since movement 2 is a beam
	var beam := [null]
	var seek := func():
		for b in C.beams.list:
			if b.caster == fr:
				beam[0] = b
		return beam[0] != null
	ok = await _until(seek, 6.0)
	t.ok(ok, "every 4th spell a beam")
	if not ok:
		C.stop_spar()
		await _leaks("recall")
		return
	t.eq(_st("pattern"), "beam", "the beam is her pattern")
	t.ok(C.spar._circle and not C.spar._circle.visible, "released beams retire the tell")
	t.eq(_st("stage"), "rest", "no opening while the beam runs")
	var face := func():
		P.yaw = atan2(fr.pos.x - P.pos.x, fr.pos.z - P.pos.z)
		P.guarding = true
	var caught := func():
		face.call()
		return C.struggle != null
	ok = await _until(caught, 3.0)
	t.ok(ok, "her guard catches Fran's beam: the 对波")
	for i in 400:
		if C.struggle == null:
			break
		face.call()
		C.beam_mash()
		await t.physics_frame
	var se = _last("beam:struggle")
	t.ok(se is Dictionary and se.state == "end" and se.winner == "player", "mashing wins the 对波")
	t.eq(_st("stage"), "opening", "won: a long opening")
	P.guarding = false
	C.stop_spar()
	await _ticks(2)
	t.eq(h.r, "", "recall stopped")
	await _leaks("recall")
