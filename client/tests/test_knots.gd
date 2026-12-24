extends RefCounted
## The ten knots (systems/knots): their clocks, who gives them, the loops on her broom, and that each of them does in the
## world what its words say, and nothing once it is off again.

const Rules := preload("res://systems/knots/rules.gd")
const Cords := preload("res://systems/knots/cords.gd")
const Card := preload("res://ui/screens/knot_card.gd")

var t
var g
var K
var P
var S
var C
var E
var W
var I
var sv
var at := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	K = g.sys("knots")
	P = g.sys("player")
	S = g.sys("spells")
	C = g.sys("combat")
	E = g.sys("elements")
	W = g.sys("world")
	I = g.sys("input")
	sv = g.sys("save")
	t.ok(K != null, "the knots are a system")
	if K == null:
		return
	_clocks()
	_roads()
	_words()
	_shapes()
	var before := [g.mode, P.pos, sv.state.duplicate(true), sv.started, sv.disabled]
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	g.params["god"] = true
	at = _open_ground()
	P.teleport(at)
	await W.settle(at)
	await _secs(0.6)
	await _coming()
	await _card()
	S.learn_all()
	sv.state.flags["majo_named"] = true
	sv.state.flags["majo_finished"] = true
	for id: String in K.ids:
		K.give(id)
	await _each()
	await _page()
	await _pedlar()
	g.params.erase("god")
	C.clear()
	sv.state = before[2]
	sv.started = before[3]
	sv.disabled = before[4]
	K.start()
	P.teleport(before[1])
	g.mode = before[0]


func _secs(s: float) -> void:
	for i in ceili(s * 60.0):
		await t.physics_frame


## Level, dry, no roof, no sleeping bell that keeps the broom down.
func _open_ground() -> Vector3:
	var bells = g.sys("windbells")
	for c: Vector2 in [Vector2(-360, -240), Vector2(586, 790), Vector2(-1000, 40), Vector2(2080, 440)]:
		for i in 60:
			var p := Vector3(c.x + 9.0 * sqrt(i) * cos(i * 2.4), 0.0, c.y + 9.0 * sqrt(i) * sin(i * 2.4))
			p.y = W.height_at(p.x, p.z)
			if bells and bells.locked_at(p) >= 0 or P.world_is_water(p.x, p.z):
				continue
			var flat := true
			for k in 8:
				var q := p + Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0)) * 8.0
				flat = flat and absf(W.height_at(q.x, q.z) - p.y) < 0.8 and not P.world_is_water(q.x, q.z)
			if flat:
				return p
	return P.pos


# ---- without a world ---------------------------------------------------------------------------------------------------

func _clocks() -> void:
	var s := Rules.Skim.new()
	var k := 1.0
	for i in 170:
		k = s.step(1.0 / 60.0, true, false)
	t.eq(k, 1.0, "2.8 s of low flight are not enough")
	for i in 12:
		k = s.step(1.0 / 60.0, true, false)
	t.eq(k, Rules.CHEAP_K, "after three seconds the boost is cheaper")
	for i in 600:
		k = s.step(1.0 / 60.0, false, false)
	t.eq(k, Rules.CHEAP_K, "and it waits for her")
	for i in 179:
		k = s.step(1.0 / 60.0, false, true)
	t.eq(k, Rules.CHEAP_K, "for three seconds of boost")
	for i in 3:
		k = s.step(1.0 / 60.0, false, true)
	t.eq(k, 1.0, "and no longer")
	for i in 60 * 19:
		k = s.step(1.0 / 60.0, true, false)
	t.eq(k, 1.0, "the cord dries for twenty seconds")
	for i in 60 * 5:
		k = s.step(1.0 / 60.0, true, false)
	t.eq(k, Rules.CHEAP_K, "then it works again")
	var h := Rules.Still.new()
	for i in 80:
		h.step(1.0 / 60.0, true, true)
	t.ok(not h.hidden, "a second and a third: she is seen")
	for i in 15:
		h.step(1.0 / 60.0, true, true)
	t.ok(h.hidden, "a second and a half: nobody sees her")
	for i in 60:
		h.step(1.0 / 60.0, false, true)
	t.ok(h.hidden, "two or three steps are allowed")
	for i in 30:
		h.step(1.0 / 60.0, false, true)
	t.ok(not h.hidden, "more are not")
	var e := Rules.Echo.new()
	t.ok(not e.heard("steam", 1.0), "one mixture has no echo")
	t.ok(not e.heard("steam", 2.0), "nor the same one twice")
	t.ok(e.heard("conduct", 4.0), "a different one within four seconds has")
	t.ok(not e.heard("steam", 4.5), "the echo rests for a moment")
	t.ok(not e.heard("conduct", 12.0), "too late is too late")


## No road gets shorter by more than 5 %, whatever its length, flown with the broom's own numbers: by day and by night, with a
## small tank and a large one, skimming whenever the cord is dry or only when the mana is out.
func _roads() -> void:
	for regen: float in [P.MANA_DAY, P.MANA_NIGHT]:
		for tank: float in [100.0, 160.0]:
			var bare := _flight(regen, tank, false, false)
			var best := [0.0, 0]
			for eager in [false, true]:
				var with := _flight(regen, tank, true, eager)
				for i in range(1, bare.size()):
					var wins: float = 1.0 - with[i] / bare[i]
					if wins > best[0]:
						best = [wins, (i + 1) * 100]
			t.ok(best[0] < 0.036, "skimming saves %.1f %% at most, over %d m (mana %.1f a second, %d of it)" % [best[0] * 100.0, best[1], regen, tank])


## Seconds to every 100 m of a road of 4 km. eager: she skims for the cord first, whenever it is dry.
func _flight(regen: float, tank: float, knot: bool, eager: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var s := Rules.Skim.new()
	var dt := 1.0 / 60.0
	var mana := tank
	var speed := Broom.CRUISE
	var gust := 0.0
	var x := 0.0
	var tired := false
	var i := 0
	while x < 4000.0:
		i += 1
		if mana <= 0.5:
			tired = true
		elif mana > 15.0:
			tired = false
		var b := not tired and not (eager and s.left <= 0.0 and s.dry <= 0.0)
		var due: float = s.step(dt, not b, b) if knot else 1.0
		mana = clampf(mana + (-Broom.BOOST_MANA * due if b else regen) * dt, 0.0, tank)
		gust = lerpf(1.0 if b else 0.0, gust, exp(-(4.2 if b else 2.4) * dt))
		var target := Broom.CRUISE + (Broom.BOOST - Broom.CRUISE) * gust
		speed = lerpf(target, speed, exp(-(0.84 if speed > target else 1.25 + 0.92 * gust) * dt))
		x += speed * dt
		if x >= (out.size() + 1) * 100.0:
			out.append(i * dt)
	return out


func _words() -> void:
	t.eq(K.ids.size(), 10, "ten knots")
	var bad := []
	for id: String in K.ids:
		for w in ["name", "does", "how", "where"]:
			if not g.has_text("knots.%s.%s" % [id, w]):
				bad.append(id + "." + w)
		if K.data.knots[id].from.is_empty():
			bad.append(id + " has nobody who gives it")
	t.eq(bad, [], "every knot has its words and somebody who gives it")
	var froms := {}
	for id: String in K.ids:
		for f: String in K.data.knots[id].from:
			t.ok(not froms.has(f), "%s gives one knot" % f)
			froms[f] = id
	var B = g.sys("byways")
	var R = g.sys("regions")
	for f: String in froms:
		var what := f.get_slice(":", 0)
		var id := f.get_slice(":", 1)
		t.ok((what == "region" and R.places.has(id)) or (what == "byway" and B.quests.has(id)) or (what == "named" and CombatTricks.named.has(id))
			or (what == "combos" and int(id) <= E.C.COMBOS.size()), "%s exists" % f)


func _shapes() -> void:
	for id: String in K.ids:
		var sh := Cords.shape(id)
		var inside := true
		for s: PackedVector2Array in sh[0]:
			for p in s:
				inside = inside and absf(p.x) <= 1.12 and absf(p.y) <= 1.12
		var by_turns := true
		for h: Array in sh[1]:
			by_turns = by_turns and h[2] in [0, 1]
		t.ok(inside and by_turns, "%s: a cord of %d crossings within its field" % [id, sh[1].size()])
		var m := Cords.mesh(id, Color.RED, 0.08)
		t.ok(m.get_surface_count() == 1 and m.get_aabb().size.length() < 0.36, "%s is a thing of a hand's breadth" % id)


# ---- how they come to her ----------------------------------------------------------------------------------------------

func _coming() -> void:
	sv.state = sv.default_state()
	K.start()
	t.eq([K.owned(), K.loops()], [0, 0], "a new journey has neither knots nor loops")
	g.emit("region:done", {"id": "lampwick_fen", "pay": 0})
	t.ok(K.has("heron") and not K.on("heron"), "the fen gives the heron, which waits for a loop")
	sv.state.flags["majo_named"] = true
	t.eq(K.loops(), 1, "her name brings the first loop")
	t.ok(K.tie("heron") and K.on("heron"), "the heron hangs in it")
	g.emit("region:done", {"id": "lampwick_fen", "pay": 0})
	t.eq(K.owned(), 1, "nobody gives twice")
	g.emit("combat:elite", {"id": "greymane"})
	t.eq([K.owned(), K.has("return_wind")], [2, true], "who has nothing new for her gives the next one she lacks")
	t.ok(not K.tie("return_wind"), "one loop holds one knot")
	sv.state.flags["majo_finished"] = true
	sv.state.wilds.pages = {"a": 1, "b": 1}
	t.eq(K.loops(), 3, "the second story and two pages bring the others")
	g.emit("element:discovered", {"id": "x", "total": 10, "of": 29})
	t.ok(K.on("echo"), "with a loop free she ties a new one on at once")
	t.ok(K.untie("echo") and not K.on("echo") and K.tie("return_wind"), "one off, another on")
	var kept: Dictionary = sv.state.duplicate(true)
	sv.state = kept
	K.start()
	t.eq([K.owned(), K.tied()], [3, ["heron", "return_wind"]], "a save keeps what she has and what hangs where")
	var old: Dictionary = sv.default_state()
	old.erase("knots")
	old.flags["majo_named"] = true
	old["regions"] = {"sky_stair": {"seen": true, "done": true}}
	old["combat"] = {"cleared": {}, "elites": {"whitecrown": 12.0}, "seen": {}}
	sv.state = old
	K.start()
	t.ok(K.has("goose") and K.has("thin_ice") and K.owned() == 2, "an old save finds what it has earned")
	K.start()
	t.eq(K.owned(), 2, "once")
	sv.state["knots"] = {"own": {"heron": 1, "nonsense": 1}, "on": ["nonsense", "heron", "goose"], "from": 3}
	K.start()
	t.eq(K.tied(), ["heron"], "a broken entry is dropped")
	sv.state = sv.default_state()
	K.start()


## The card with the new knot: two that come together are shown one after the other, and a talk or a rest, which need the
## same third of the picture, put it away until they are over.
func _card() -> void:
	var ui = g.sys("ui")
	var stage = ui.scr("stage")
	await _secs(1.2)
	ui.coach({"line": "—"})
	K.give("heron")
	K.give("goose")
	await _secs(1.4)
	t.ok(not Card.is_up(), "somebody speaks in the same place: it waits")
	ui.coach({})
	await _secs(1.0)
	t.ok(Card.is_up() and Card._row[0] == "heron", "the first of two knots has its card")
	t.ok(g.sys("onboarding")._busy(), "and the travel notes keep their tips until it is gone")
	await _secs(1.5)
	t.ok(Card.is_up() and Card._row[0] == "heron", "the second does not push it away")
	for scene in ["talk", "rest"]:
		if scene == "talk":
			g.mode = "talk"
		else:
			stage.letterbox(true)
		await _secs(0.5)
		t.ok(not Card.is_up(), "%s: the card leaves the lower third" % scene)
		g.mode = "play"
		stage.letterbox(false)
		await _secs(1.2)
		t.ok(Card.is_up() and Card._row[0] == "heron", "%s: it comes again afterwards" % scene)
	await _secs(4.5)
	g.mode = "talk"
	await _secs(0.5)
	g.mode = "play"
	await _secs(1.2)
	t.ok(Card.is_up() and Card._row[0] == "goose", "one that has been read stays away, the next takes its turn")
	Card.aside()
	sv.state = sv.default_state()
	K.start()


# ---- what they do ------------------------------------------------------------------------------------------------------

func _only(id: String) -> void:
	for k in K.tied().duplicate():
		K.untie(k)
	if id != "":
		t.ok(K.tie(id), id + " is tied on")
	C.clear()
	S.clear()
	P.mana = P.max_mana
	P.teleport(at)
	P.vel = Vector3.ZERO
	await _secs(0.3)
	P.set("invuln", 0.0)


func _foe(kind: String, off: Vector3, o := {}) -> Foe:
	var p := at + off
	p.y = W.height_at(p.x, p.z)
	return C.spawn(kind, p, o)


func _each() -> void:
	# return wind
	await _only("return_wind")
	g.emit("enemy:read", {"enemy": null, "parry": true})
	t.ok(not S.free_gust, "a parry is no dodge")
	g.emit("enemy:read", {"enemy": null})
	t.ok(S.free_gust and K.sign_id == "return_wind", "a blow read in time: the next gust is free, and one sees it")
	var had: float = P.mana
	S.try_cast("wind")
	t.ok(P.mana >= had and not S.free_gust, "it cost nothing")
	await _secs(1.0)
	had = P.mana
	S.try_cast("wind")
	t.ok(P.mana < had - 5.0, "the one after it costs what it always does")
	g.emit("enemy:read", {"enemy": null})
	await _secs(Rules.GUST_KEEP + 0.3)
	t.ok(not S.free_gust, "the free one does not wait for ever")
	# borrowed flame
	await _only("borrowed_flame")
	g.emit("spell:clash", {"pos": at, "a": "guard", "b": "fire", "result": "reflect", "defender": P})
	t.eq([S.lent, S.lent_n], ["fire", 3], "a bolt sent back leaves its element on three charms")
	var e := _foe("wolf", Vector3(0, 0, 7), {"aggro": false})
	e.hp = 9000.0
	e.max_hp = 9000.0
	var els := []
	var heard := func(ev): if is_same(ev.enemy, e) and not ev.dot: els.append(ev.element)
	g.on("enemy:hit", heard)
	for i in 4:
		S.cast("charm", "small", {"caster": "player", "team": "player", "target": e, "dir": (e.center() - P.pos - Vector3.UP).normalized()})
		await _secs(0.6)
	g.off("enemy:hit", heard)
	t.eq([els.count("fire") >= 3, S.lent_n], [true, 0], "three charms burn, the fourth is paper again (%s)" % [els])
	# empty purse
	await _only("empty_purse")
	P.mana = 12.0
	await _secs(0.1)
	t.eq(S.charm_k, 0.5, "with an empty purse the charms come twice as fast")
	t.eq(await _charms(3.0) >= 16, true, "sixteen and more in three seconds")
	P.mana = 60.0
	await _secs(0.1)
	t.eq(S.charm_k, 1.0, "with a full one they do not")
	t.ok(await _charms(3.0) <= 10, "ten at most")
	# heron
	await _only("heron")
	e = _foe("wolf", Vector3(0, 0, 9), {"aggro": false})
	e.yaw = PI
	await _secs(1.7)
	t.ok(C.veiled and K.reeds._node.visible, "she stands still: reeds come up and nobody sees her")
	await _secs(4.0)
	t.ok(not e.aggro, "the wolf nine metres before her neither")
	S.try_cast("ice")
	await _secs(0.1)
	t.ok(not C.veiled, "a spell gives her away")
	await _only("")
	t.ok(not C.veiled, "without the knot she is always there")
	await _secs(2.0)
	t.ok(not C.veiled, "however still she stands")
	# stitch
	await _only("stitch")
	var a := _foe("wolf", Vector3(-1.0, 0, 8), {"aggro": false})
	var b := _foe("wolf", Vector3(3.6, 0, 9), {"aggro": false})
	for w: Foe in [a, b]:
		w.hp = 900.0
		w.max_hp = 900.0
	S.aim.target = a
	t.ok(K.stitch(), "the thread ties the wolf to its neighbour")
	var hb := b.hp
	C.damage(a, 50.0, {"element": "thunder", "source": P})
	t.ok(absf((900.0 - a.hp) * Rules.TIE_SHARE - (hb - b.hp)) < 1.5, "what one feels the other feels at two fifths (%.0f, %.0f)" % [900.0 - a.hp, hb - b.hp])
	S.aim.target = b
	t.ok(not K.stitch(), "one thread at a time")
	await _secs(Rules.TIE_SEC + 0.3)
	hb = b.hp
	C.damage(a, 50.0, {"element": "thunder", "source": P})
	t.eq(b.hp, hb, "after five seconds they are strangers again")
	S.aim.target = null
	# echo
	await _only("echo")
	e = _foe("wolf", Vector3(0, 0, 8), {"aggro": false})
	e.hp = 900.0
	e.max_hp = 900.0
	E.combo_emit("steam", e.pos, {"team": "player"})
	await _secs(0.8)
	t.eq(e.hp, 900.0, "one mixture sounds once")
	E.combo_emit("conduct", e.pos, {"team": "player"})
	await _secs(0.8)
	t.ok(e.hp < 900.0, "a second, different one sounds again and hurts (%.0f)" % (900.0 - e.hp))
	# long night
	await _only("long_night")
	t.eq([P.mana_night, P.mana_day], [4.0, 4.5], "nights give more, days less")
	var sky = g.sys("sky")
	var was: float = sky.hour()
	sky.set_hour(1.0)
	await _secs(0.5)
	var back := []
	for aloft in [false, true]:
		if aloft:
			P.teleport(at + Vector3(0, 12, 0))
			P.broom.mount()
			P.set_state("broom")
		P.mana = 40.0
		await _secs(1.0)
		back.append(P.mana - 40.0)
	t.ok(absf(back[0] - 4.0) < 0.2 and absf(back[1] - P.MANA_NIGHT) < 0.1, "on her feet %.1f a second, on the broom as ever %.1f" % back)
	P.broom.dismount("ground")
	P.set_state("ground")
	sky.set_hour(was)
	await _only("")
	t.eq([P.mana_night, P.mana_day], [1.6, 6.0], "without the knot it is as it was")
	await _goose()
	await _skim()
	await _ice()


func _charms(sec: float) -> int:
	var n := [0]
	var count := func(ev): if ev.spell == "charm" and ev.caster is String: n[0] += 1
	g.on("spell:cast", count)
	I.sim_down("attack")
	var keep: float = P.mana
	for i in int(sec * 60.0):
		P.mana = keep
		await t.physics_frame
	I.sim_up("attack")
	g.off("spell:cast", count)
	return n[0]


func _goose() -> void:
	await _only("goose")
	var e := _foe("wolf", Vector3(0, 0, 0), {"aggro": false})
	e.hp = 900.0
	e.max_hp = 900.0
	for fast in [true, false]:
		var v := 20.0 if fast else 4.0
		P.teleport(at + Vector3(0, 0.2, -26.0 if fast else -8.0))
		P.yaw = 0.0
		P.broom.mount()
		P.set_state("broom")
		I.sim_down("jump")
		for i in 60:
			P.broom.speed = v
			P.vel = Vector3(0, P.vel.y, v)
			await t.physics_frame
		I.sim_up("jump")
		var up: float = P.pos.y - W.height_at(P.pos.x, P.pos.z)
		var hp := e.hp
		var mana: float = P.mana
		P.broom.dismount("manual")
		P.set_state("air")
		e.pos = P.pos + Vector3(P.vel.x, 0, P.vel.z) * (0.42 if fast else 0.9)
		e.pos.y = W.height_at(e.pos.x, e.pos.z)
		var lie := e.pos as Vector3
		var low := INF
		for i in 96:
			await t.physics_frame
			low = minf(low, P.pos.y - W.height_at(P.pos.x, P.pos.z))
		if fast:
			t.ok(low > -0.4 and P.grounded and W.height_at(lie.x, lie.z) - lie.y < 0.05, "she stands on the ground she came down on (%.2f m), and it lies as it lay" % low)
			t.ok(up > 2.0 and hp - e.hp > 15.0 and P.mana < mana + 6.0, "off the broom at speed, %.1f m up, she comes down like a goose: %.0f off the wolf" % [up, hp - e.hp])
		else:
			t.eq(e.hp, hp, "a slow dismount is a dismount")


func _skim() -> void:
	await _only("skimmer")
	P.broom.mount()
	P.set_state("broom")
	var ready := false
	for i in 60 * 6:
		P.broom.skim = 0.8
		P.broom.boosting = false
		K._skimming(1.0 / 60.0, P)
		ready = ready or P.broom.thrift < 1.0
	t.ok(ready and K.sign_id == "skimmer", "low flight pays, and one sees it")
	await _only("")
	t.eq(P.broom.thrift, 1.0, "without the knot a boost costs what it costs")
	P.broom.dismount("ground")
	P.set_state("ground")


## A shore she can walk out from, by the keys, and then the same walk without the knot.
func _ice() -> void:
	var from := _shore()
	t.ok(from.is_finite(), "there is a shore to walk out from")
	if not from.is_finite():
		return
	at = Vector3(from.x, W.height_at(from.x, from.z), from.z)
	var way: float = from.y
	for id in ["thin_ice", ""]:
		await _only(id)
		await W.settle(at)
		var cam = g.sys("camera")
		var start: Vector3 = P.pos
		P.mana = P.max_mana
		var dry := 0
		var out := 0
		for i in 60 * 5:
			cam.yaw = way + PI
			I.sim_move(0, 1)
			await t.physics_frame
			if P.world_is_water(P.pos.x, P.pos.z) and W.height_at(P.pos.x, P.pos.z) < P.pos.y - 1.2:
				out += 1
				dry += 1 if P.state == "ground" else 0
		I.sim_release_all()
		var far := Vector2(P.pos.x - start.x, P.pos.z - start.z).length()
		if id != "":
			t.ok(out > 60 and dry > out * 0.9, "she walks out over deep water on her own ice: %.0f m, %d of %d ticks on her feet" % [far, dry, out])
			t.ok(P.mana < P.max_mana - 4.0, "it costs mana (%.0f left)" % P.mana)
			t.ok(E.floes.floes.size() <= 24, "the path thaws behind her")
		else:
			t.eq(dry, 0, "without the knot she swims")
		E.floes.clear()


## (x, bearing, z) of a dry place at the Mirror Lake from which deep water begins within a few metres and goes on for thirty.
func _shore() -> Vector3:
	for k in 48:
		var d := Vector2.from_angle(k * TAU / 48.0)
		for r in range(60, 320, 2):
			var p := Vector2(160.0, 402.0) + d * r
			if P.world_is_water(p.x, p.y):
				continue
			var ok: bool = absf(W.height_at(p.x, p.y) - W.water_level_at(p.x - d.x * 9.0, p.y - d.y * 9.0)) < 1.4 and W.fit(Vector3(p.x, W.height_at(p.x, p.y), p.y), 0.8, 2.0)
			for m in [9.0, 14.0, 20.0, 26.0, 32.0]:
				var q: Vector2 = p - d * m
				ok = ok and P.world_is_water(q.x, q.y) and W.water_level_at(q.x, q.y) - W.height_at(q.x, q.y) > 1.6
			if ok:
				return Vector3(p.x, atan2(-d.x, -d.y), p.y)
			break
	return Vector3.INF


# ---- on paper ----------------------------------------------------------------------------------------------------------

func _page() -> void:
	var ui = g.sys("ui")
	await _only("")
	K.open()
	await t.process_frame
	t.ok(not ui.modals.is_empty(), "the page lies open")
	var page = ui.modals.back().update.get_object()
	var i: int = K.ids.find("heron")
	page._go(i)
	page._turn(i)
	t.ok(K.on("heron"), "one press ties it on")
	page._turn(i)
	t.ok(not K.on("heron"), "one more takes it off")
	for j in 4:
		page._turn(j)
	t.eq(K.tied().size(), mini(4, K.loops()), "never more than there are loops")
	page._close()
	await t.process_frame
	t.ok(ui.modals.is_empty(), "and it closes")
	ui.open_menu("spells")
	for q in 20:
		await t.process_frame
	var spells = ui.screens.menu.panes.spells
	t.eq(spells.data.filter(func(s): return s.kind == "knot").size(), 10, "the book of spells lists what she owns")
	spells._set_sel(spells.data.size() - 1)
	await t.process_frame
	ui.close_menu()
	for q in 20:
		await t.process_frame
	g.mode = "play"


func _pedlar() -> void:
	var shop = g.sys("collect").shop
	var own: Dictionary = K.kstate().own
	own.clear()
	own["heron"] = 1
	K._refresh()
	sv.add_item("stardust", 200)
	var rows: Array = shop.rows("pedlar").filter(func(r): return r.id == "knot")
	t.eq([rows.size(), rows[0].price if not rows.is_empty() else 0], [1, 90], "Toby has one she lacks, for ninety")
	var had: int = sv.item_count("stardust")
	t.ok(shop.buy("pedlar", "knot"), "she buys it")
	t.eq([K.owned(), sv.item_count("stardust")], [2, had - 90], "it is hers")
	t.ok(not shop.buy("pedlar", "knot"), "one a day")
	var after: Dictionary = shop.rows("pedlar").filter(func(r): return r.id == "knot")[0]
	t.eq([after.name, after.out], [rows[0].name, true], "the one she bought stays on his cloth")
	shop.state()["day"] = shop.day() - 7
	after = shop.rows("pedlar").filter(func(r): return r.id == "knot")[0]
	t.ok(after.name != rows[0].name and not after.out, "another one another day")
	for id in K.ids:
		own[id] = 1
	t.eq(shop.rows("pedlar").filter(func(r): return r.id == "knot").size(), 0, "to somebody who has all he sells none")
