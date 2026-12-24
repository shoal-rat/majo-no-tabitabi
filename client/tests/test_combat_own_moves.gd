extends RefCounted
## The one move that only this foe has: the five named ones (systems/combat/named.gd) and the six page guardians
## (systems/combat/guardian_moves.gd). Each is played twice: she does nothing and it does what it says, then she answers.

const Own := preload("res://systems/combat/guardian_moves.gd")

var t
var g
var C
var P
var S
var E
var GD
var base := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	P = g.sys("player")
	S = g.sys("spells")
	E = g.sys("elements")
	GD = C.guardians
	var before := [g.mode, C.camps_enabled, C.story_calm, g.params.has("god"), P.pos, S.selected]
	g.mode = "play"
	C.camps_enabled = false
	C.story_calm = false
	g.params["god"] = true
	g.params["nohitstop"] = true
	S.learn_all()
	base = Vector3(1240.0, C.land_at(1240.0, -120.0), -120.0)      # open grass
	var W = g.sys("world")
	P.teleport(base)
	await W.settle(base)
	await _ticks(4)
	for id in CombatTricks.named:
		var own := str(CombatTricks.named[id].own)
		t.ok(CombatNamed.COL.has(own), "a real move: " + id)
		for k in ["combat.trick.", "combat.advice.", "combat.answer."]:
			t.ok(g._text.has(k + own), "its texts are there: " + k + own)
	for id in Own.COL:
		for k in ["combat.trick.", "combat.advice.", "combat.answer."]:
			t.ok(g._text.has(k + id), "its texts are there: " + k + id)
	await _greymane()
	await _crowfeather()
	await _redthroat()
	await _mossback()
	await _whitecrown()
	await _strings()
	await _rod()
	await _candles()
	await _steles()
	await _leaves()
	await _ridges()
	await _of_itself()
	await _fresh()
	g.mode = before[0]
	C.camps_enabled = before[1]
	C.story_calm = before[2]
	if not before[3]:
		g.params.erase("god")
	g.params.erase("nohitstop")
	P.teleport(before[4])
	await W.settle(before[4])


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _secs(s: float) -> void:
	var until: float = C.time + s
	while C.time < until:
		await t.physics_frame


func _fresh() -> void:
	C.clear()
	E.clear()
	P.teleport(base)
	P.vel = Vector3.ZERO
	P.yaw = 0.0
	P.guarding = false
	P.hp = P.max_hp
	P.iframes = 0.0
	P.invuln = 0.0
	await _ticks(3)


func _hush(e: Foe) -> void:
	for k in ["trick_t", "own_t", "cd", "big_cd", "swoop_cd"]:
		e.data[k] = 999.0
	e.cd = 999.0


## One of the five, alone, where the test wants it.
func _named(id: String, x: float, z: float) -> Foe:
	for row in C.encounters.elites:
		if row.id == id:
			var gr: Dictionary = row.duplicate(true)
			gr.x = base.x + x
			gr.z = base.z + z
			gr.erase("escorts")
			gr["alive"] = []
			C.encounters.spawn_elite(gr)
			var e: Foe = gr.alive[0]
			e.pos = Vector3(gr.x, C.land_at(gr.x, gr.z) + (e.hover if e.fly else 0.0), gr.z)
			e.yaw = PI
			e.aggro = true
			_hush(e)
			return e
	return null


## A guardian that does nothing by itself.
func _guard(id: String, z := 10.0) -> Dictionary:
	await _fresh()
	var e: Foe = GD.wake(id, Vector3(base.x, NAN, base.z + z))
	t.ok(e != null, id + " is awake")
	var s: Dictionary = GD._sites[id]
	_hush(e)
	s.moves.merge({"own_t": 999.0, "volley_t": 999.0, "beamed": true, "beamed2": true}, true)
	e.affixes.clear() if e.get("affixes") is Array else null
	e.pos = Vector3(base.x, C.land_at(base.x, base.z + z) + (e.hover if e.fly else 0.0), base.z + z)
	await _ticks(2)
	return s


## Nothing blocks a blow now; how much did she lose between two moments?
func _open() -> float:
	g.params.erase("god")
	P.hp = P.max_hp
	P.iframes = 0.0
	return P.hp


func _shut() -> void:
	g.params["god"] = true
	P.guarding = false


func _spell(el: String, at: Vector3, r := 1.6) -> void:
	E.apply(el, at, r, 1.0, {"team": "player", "source": "player", "damage": 0, "quiet": true})


func _at(x: float, z: float) -> Vector3:
	return Vector3(base.x + x, C.land_at(base.x + x, base.z + z), base.z + z)


# ---- the five ---------------------------------------------------------------------------------------------------------------

func _greymane() -> void:
	await _fresh()
	var e := _named("greymane", 0, 10)
	t.ok(CombatNamed.start(e), "greymane lies down in the grass")
	await _secs(0.6)
	t.ok(e.hidden and e.sink > 0.5, "greymane: nothing of him to be seen")
	await _secs(0.6)
	_spell("wind", e.pos + Vector3.UP * 0.5, 2.6)
	await _ticks(3)
	t.ok(not e.hidden and e.stun_t > 0.5 and e.exposed_t > 0.5, "greymane: wind parts the grass and there he is")
	await _fresh()
	e = _named("greymane", 0, 10)
	CombatNamed.start(e)
	var eyes := false
	for i in 60 * 7:
		await t.physics_frame
		var h := CombatTricks.find("prowl")
		if h.is_empty():
			break
		eyes = eyes or h.eyes.size() == 2
	var to: Vector3 = (e.pos - P.pos).normalized()
	var f: float = CombatBeasts._her_facing()
	t.ok(eyes, "greymane: his eyes light up before he comes")
	t.ok(not e.hidden and to.x * sin(f) + to.z * cos(f) < 0.0 and e.pos.distance_to(P.pos) < 11.0, "greymane: and he comes from behind her")


func _crowfeather() -> void:
	await _fresh()
	S.select("fire")
	var e := _named("crowfeather", 0, 9)
	_open()
	t.ok(CombatNamed.start(e), "crowfeather reaches for her fire")
	for i in 240:
		await t.physics_frame
		if e.data.has("taken"):
			break
	t.ok(e.data.has("taken") and e.data.el == "fire", "crowfeather: it is his now")
	t.ok(S.cooldown("fire") > 10.0 if S.has_method("cooldown") else float(S._cd.get("fire:small", 0.0)) > S.time + 10.0, "crowfeather: and she has none")
	C.hit(e, {"amount": 9.0, "element": "fire", "source": P, "reflected": true, "kind": "reflect"})
	await _ticks(3)
	t.ok(not e.data.has("taken") and not S._cd.has("fire:small"), "crowfeather: his own bolt turned back gives it to her again")
	_shut()
	# the guard at the right moment
	await _fresh()
	e = _named("crowfeather", 0, 9)
	_open()
	CombatNamed.start(e)
	var turned := false
	for i in 240:
		await t.physics_frame
		P.yaw = 0.0
		for p in C.shots:
			if p.alive and p.reflected:
				turned = true
			elif p.alive and p.owner == e and not P.guarding and p.pos.distance_to(P.pos + Vector3.UP) < 3.4:
				P.guarding = true
		if turned:
			break
	await _secs(0.6)
	t.ok(turned and not e.data.has("taken"), "crowfeather: a perfect guard sends the feather home")
	_shut()


func _redthroat() -> void:
	await _fresh()
	var e := _named("redthroat", 0, 6.0)      # she stands in the middle ring
	var hp := _open()
	t.ok(CombatNamed.start(e), "redthroat heats the ground")
	await _secs(3.4)
	t.ok(P.hp < hp, "redthroat: who stays is burnt (%d)" % int(hp - P.hp))
	_shut()
	await _fresh()
	e = _named("redthroat", 0, 6.0)
	hp = _open()
	CombatNamed.start(e)
	await _secs(1.62)                          # the inner ring has burst: in there now
	P.teleport(_at(0, 3.2))
	await _secs(1.8)
	t.ok(P.hp == hp, "redthroat: where it has burst it is cool")
	_shut()
	await _fresh()
	e = _named("redthroat", 0, 6.0)
	if E.add_field("puddle", P.pos, 2.2) != null:
		hp = _open()
		CombatNamed.start(e)
		await _secs(3.4)
		t.ok(hp - P.hp < 1.0, "redthroat: with wet feet it only steams")
	_shut()


func _mossback() -> void:
	await _fresh()
	var e := _named("mossback", 0, 9)
	e.hp = e.max_hp * 0.5
	var hp: float = e.hp
	await _secs(5.0)
	t.ok(e.hp > hp + e.max_hp * 0.02 and e.hp < hp + e.max_hp * 0.08, "mossback: the moss mends it, a little at a time")
	C.hit(e, {"amount": 1.0, "element": "fire", "source": P, "kind": "spell"})
	await _ticks(2)
	hp = e.hp
	await _secs(7.0)
	t.ok(e.hp <= hp, "mossback: burnt moss mends nothing")


func _whitecrown() -> void:
	await _fresh()
	var e := _named("whitecrown", 0, 10)
	t.ok(CombatNamed.start(e), "whitecrown stands in the light")
	await _secs(1.0)
	var hp: float = e.hp
	C.hit(e, {"amount": 40.0, "element": "fire", "source": P, "kind": "spell"})
	t.ok(e.hp == hp and e.data.has("light"), "whitecrown: nothing of hers gets through")
	var n0: int = CombatTricks.find("aurora").n
	await _secs(3.2)
	t.ok(CombatTricks.find("aurora").n >= n0 + 1, "whitecrown: he throws his lances on a beat")
	for i in 2:
		C.hit(e, {"amount": 6.0, "element": "ice", "source": P, "reflected": true, "kind": "reflect"})
		await _ticks(3)
	t.ok(not e.data.has("light") and e.stun_t > 1.5, "whitecrown: two of them sent back and it breaks")
	hp = e.hp
	C.hit(e, {"amount": 40.0, "element": "fire", "source": P, "kind": "spell"})
	t.ok(e.hp < hp, "whitecrown: then he can be hurt again")


# ---- the six ------------------------------------------------------------------------------------------------------------------

func _strings() -> void:
	var s: Dictionary = await _guard("pg_wind")
	var e: Foe = s.guardian
	var hp := _open()
	t.ok(Own.start(s, e), "pg_wind tunes its strings")
	await _secs(3.4)
	t.ok(P.hp < hp, "pg_wind: a string through her hurts")
	_shut()
	await _fresh()
	s = await _guard("pg_wind")
	e = s.guardian
	hp = _open()
	Own.start(s, e)
	await _ticks(2)
	var h := CombatTricks.find("pg_wind")
	var mid: Vector3 = (h.dirs[2] as Vector3).rotated(Vector3.UP, 0.155) * 10.0
	P.teleport(Vector3(h.from.x + mid.x, C.land_at(h.from.x + mid.x, h.from.z + mid.z), h.from.z + mid.z))
	await _secs(3.6)
	t.ok(P.hp == hp, "pg_wind: between two strings there is nothing")
	_shut()
	s = await _guard("pg_wind")
	e = s.guardian
	hp = _open()
	Own.start(s, e)
	for i in 300:
		await t.physics_frame
		h = CombatTricks.find("pg_wind")
		if h.is_empty() or e.stun_t > 0.0:
			break
		# strings 0..4 sound one after another, hers is the middle one
		P.yaw = 0.0
		P.guarding = e.atk != null and e.atk.t > 1.3 + Own.PLUCK * 2 - 0.12 and h.n < 3
	t.ok(P.hp == hp and e.stun_t > 0.8, "pg_wind: a guard in time sends the note back")
	_shut()


func _rod() -> void:
	var s: Dictionary = await _guard("pg_thunder")
	var e: Foe = s.guardian
	var hp := _open()
	t.ok(Own.start(s, e), "pg_thunder points at the sky")
	await _secs(3.4)
	t.ok(P.hp < hp, "pg_thunder: the bolt finds who stands still")
	_shut()
	s = await _guard("pg_thunder")
	e = s.guardian
	Own.start(s, e)
	P.teleport(Vector3(e.pos.x + 1.6, C.land_at(e.pos.x + 1.6, e.pos.z), e.pos.z))
	await _ticks(2)
	var ehp: float = e.hp
	await _secs(3.1)
	t.ok(e.stun_t > 1.0 and e.hp < ehp, "pg_thunder: led to his own feet, it strikes him")


func _candles() -> void:
	var s: Dictionary = await _guard("pg_fire")
	var e: Foe = s.guardian
	t.ok(Own.start(s, e), "pg_fire sets out its candles")
	var h := CombatTricks.find("pg_fire")
	t.ok(h.candles.size() >= 3, "pg_fire: %d of them" % h.candles.size())
	P.teleport(h.candles[0].at + Vector3(1.0, 0.1, 0.0))
	await _ticks(3)
	var hp := _open()
	await _secs(5.4)
	t.ok(P.hp < hp, "pg_fire: beside a burning one she is caught by the pillar")
	_shut()
	s = await _guard("pg_fire")
	e = s.guardian
	Own.start(s, e)
	h = CombatTricks.find("pg_fire")
	for q in h.candles:
		_spell("water" if q.at.x > base.x else "wind", q.at + Vector3.UP * 1.2, 1.2)
		await _ticks(2)
	t.ok(e.stun_t > 1.5 and CombatTricks.find("pg_fire").is_empty(), "pg_fire: all of them out, and it stands there dazed")


func _steles() -> void:
	var s: Dictionary = await _guard("pg_earth", 12.0)
	var e: Foe = s.guardian
	var hp := _open()
	t.ok(Own.start(s, e), "pg_earth strikes the ground")
	await _secs(2.2)
	t.ok(P.hp < hp, "pg_earth: a stone comes up where she stood")
	_shut()
	await _secs(2.6)
	var h := CombatTricks.find("pg_earth")
	t.ok(h.get("stones", []).size() == 4, "pg_earth: four stay standing")
	if h.is_empty():
		return
	var q: Dictionary = h.stones[0]
	var W = g.sys("world")
	var side := (q.node.global_basis.z as Vector3) * 2.0
	t.ok(not C.clear_segment(q.at + side + Vector3.UP * 1.2, q.at - side + Vector3.UP * 1.2), "pg_earth: one can stand behind them")
	t.ok(W.fit(P.pos, 0.3, 1.5), "pg_earth: she is not shut inside one")
	E.apply("thunder", q.at + Vector3.UP, 1.2, 1.5, {"team": "player", "source": "player", "damage": 20, "heavy": true, "quiet": true})
	await _ticks(3)
	t.ok(h.stones.size() <= 3 and not h.stones.has(q), "pg_earth: thunder breaks it")


func _leaves() -> void:
	var s: Dictionary = await _guard("pg_water")
	var e: Foe = s.guardian
	var began := Own.start(s, e)
	t.ok(began, "pg_water goes under")
	if not began:
		return
	var h := CombatTricks.find("pg_water")
	t.ok(e.hidden and h.leaves.size() == 3, "pg_water: three leaves, nobody to be seen")
	var wrong: Dictionary = h.leaves.filter(func(q): return not q["true"])[0]
	_spell("fire", wrong.at + Vector3.UP * 0.3, 0.8)
	await _ticks(2)
	t.ok(e.hidden and h.leaves.size() == 2, "pg_water: the wrong leaf is only a leaf")
	var right: Dictionary = h.leaves.filter(func(q): return q["true"])[0]
	_spell("thunder", right.at + Vector3.UP * 0.3, 0.8)
	await _ticks(3)
	t.ok(not e.hidden and e.stun_t > 1.5 and e.pos.distance_to(right.at) < 3.0, "pg_water: the one with the bubbles is not")
	s = await _guard("pg_water")
	e = s.guardian
	Own.start(s, e)
	h = CombatTricks.find("pg_water")
	right = h.leaves.filter(func(q): return q["true"])[0]
	P.teleport(right.at + Vector3(0.5, 0.1, 0.0))
	await _ticks(2)
	var hp := _open()
	await _secs(4.2)
	t.ok(P.hp < hp and not e.hidden, "pg_water: left alone it comes up under her")
	_shut()


func _ridges() -> void:
	var s: Dictionary = await _guard("pg_ice")
	var e: Foe = s.guardian
	var hp := _open()
	t.ok(Own.start(s, e), "pg_ice lowers its head")
	await _secs(2.4)
	t.ok(P.hp < hp, "pg_ice: the middle ridge runs through her")
	_shut()
	s = await _guard("pg_ice")
	e = s.guardian
	Own.start(s, e)
	var way := CombatAttacks.flat_dir(e.pos, P.pos).rotated(Vector3.UP, 0.2) * 10.0
	P.teleport(Vector3(e.pos.x + way.x, C.land_at(e.pos.x + way.x, e.pos.z + way.z), e.pos.z + way.z))
	await _ticks(2)
	hp = _open()
	var from_it := [0.0]                  # the fire below may set the grass alight: only the guardian's harm counts here
	var told := func(ev): from_it[0] += float(ev.amount) if is_same(ev.get("source"), e) else 0.0
	g.on("player:damaged", told)
	await _secs(1.25)
	var h := CombatTricks.find("pg_ice")
	t.ok(not h.is_empty() and h.spikes.size() >= 3, "pg_ice: they are on their way")
	if not h.is_empty() and not h.spikes.is_empty():
		var lane: int = h.spikes[-1].lane
		_spell("fire", h.spikes[-1].at + Vector3.UP * 0.8, 0.9)
		await _ticks(3)
		t.ok(h.lanes[lane].stop, "pg_ice: fire stops one")
	await _secs(1.6)
	g.off("player:damaged", told)
	t.eq(from_it[0], 0.0, "pg_ice: between two of them she is safe")
	_shut()
	h = CombatTricks.find("pg_ice")
	if not h.is_empty() and not h.spikes.is_empty():
		var q: Dictionary = h.spikes[0]
		e.pos = q.at
		CombatTricks.crashed(e)
		t.ok(e.stun_t > 1.0, "pg_ice: its own charge ends in its own ice")


## Nobody starts them: they come by themselves, and the first one not before nine seconds.
func _of_itself() -> void:
	var s: Dictionary = await _guard("pg_thunder")
	s.moves.erase("own_t")
	var e: Foe = s.guardian
	var at := -1.0
	var t0: float = C.time
	while C.time - t0 < 16.0:
		await t.physics_frame
		if not CombatTricks.find("pg_thunder").is_empty():
			at = C.time - t0
			break
	t.ok(at > 8.0 and at < 14.0, "a guardian uses its move of its own accord (after %.1f s)" % at)
	await _fresh()
	e = _named("redthroat", 0, 7)
	e.data.erase("own_t")
	t0 = C.time
	at = -1.0
	while C.time - t0 < 9.0:
		await t.physics_frame
		if e.atk != null and e.atk.name == "embers":
			at = C.time - t0
			break
	t.ok(at > 2.0, "and so does a named one (after %.1f s)" % at)
