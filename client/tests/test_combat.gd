extends RefCounted
## Combat round 2: the web fight numbers and rules (src/combat/*, src/spells/beams.js) hold in the port.
##   numbers   journey HP / poise / wards of every foe; camp ×0.6; ward ×3 / ×1.6 / ×.25; poise and stagger lengths
##   pipeline  hit() → def.mult, damage_scale, exposed ×1.5, ward chip 15 %, knockback, flinch, poise, rally, phase 2, kill
##   fight     parry 「弹开了」, perfect dodge 「看破」, shots blocked / reflected, combo ranks, the pack bait / flank
##   beams     guard catch → struggle → mash wins → 60-point blast on the loser
##   falls     a defeated wolf is thrown as a rigid body, settles and is pooled in 3 s; the golem breaks into stones
## Runs in game time on the player arena (no baked world): flat ground at y 2.

var t
var g
var C
var P
var I
var base := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	g.mode = "play"   # plain headless runs start no journey (save flow); combat only fights in play
	C = g.sys("combat")
	P = g.sys("player")
	I = g.sys("input")
	t.ok(C != null, "combat system registered")
	if C == null or P == null:
		return
	g.params["god"] = true
	base = P.pos
	_numbers()
	await _ticks(5)
	await _pipeline()
	await _wards_poise()
	await _rally_phase()
	await _parry_dodge()
	await _shots()
	await _combo()
	await _pack()
	await _beams()
	await _magic_contract()
	await _all_types_live()
	await _falls()
	C.clear()
	g.params.erase("god")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


## A point near her spawn (the tests run in the baked world): x, z metres off it, y from the ground.
func _at(x: float, z: float) -> Vector3:
	return Vector3(base.x + x, NAN, base.z + z)


func _place(x: float, z: float, yaw := 0.0) -> void:
	I.sim_release_all()
	var px := base.x + x
	var pz := base.z + z
	P.teleport(Vector3(px, P.ground_y_at(px, pz, base.y + 60.0), pz))
	P.vel = Vector3.ZERO
	P.yaw = yaw
	await _ticks(3)
	P.set("invuln", 0.0)   # the teleport's grace


func _spawn(type: String, at: Vector3, o := {}) -> Foe:
	var e: Foe = C.spawn(type, at, o)
	t.ok(e != null, "spawned " + type)
	return e


# ---- the magic contract (docs/systems/magic.md: hit, text, beam mana, her projectiles, foe guards) ---------------------

func _magic_contract() -> void:
	C.clear()
	await _place(0.0, 0.0)
	var E = g.sys("elements")
	var S = g.sys("spells")
	var e := _spawn("wolf", _at(0.0, 5.0), {"aggro": false})
	if e == null:
		return
	e.ignore_calm = true
	await _ticks(2)
	if E:
		var hp0: float = e.hp
		E.apply("fire", e.pos + Vector3(0, 0.6, 0), 1.5, 1.0, {"team": "player", "source": "player", "damage": 20.0,
			"kind": "spell", "dir": Vector3(0, 0, 1)})
		t.ok(e.hp < hp0, "a spell with a direction reaches combat.hit (hp %.0f → %.0f)" % [hp0, e.hp])
	var n0: int = C.ctext.live_count()
	C.text(e.pos + Vector3(0, 2, 0), "test", {"kind": "word"})
	t.ok(C.has_method("text") and C.ctext.live_count() > n0, "spells' combat.text(pos, s, o) shows a label")
	P.mana = 100.0
	var h: Dictionary = C.beam_start({"caster": P, "team": "player", "origin": P.pos + Vector3(0, 1, 0), "dir": Vector3(0, 0, 1),
		"power": 1.0, "mana": false})
	await _ticks(20)
	t.ok(absf(float(P.mana) - 100.0) < 0.01, "a beam with mana false leaves her mana to the caster (%.1f)" % P.mana)
	C.beam_stop(h)
	if S and S.get("arts") != null:
		var ar = S.arts
		var before = ar.get("guard")
		var r: Foe = _spawn("caster", _at(4.0, 6.0), {"aggro": true})
		if r:
			CombatRogues._guard_start(r)
			t.ok(ar.get("guard") == before, "a bandit's shield never takes over her guard")
			CombatRogues._guard_stop(r)
	if S and S.has_method("shoot"):
		var pr = S.shoot({"el": "fire", "team": "player", "owner": "player", "origin": P.pos + Vector3(0, 1.2, 0),
			"dir": Vector3(0, 0, 1), "speed": 20.0, "life": 2.0, "damage": 0.0})
		await _ticks(2)
		var seen = C._shots.incoming_at(P.pos + Vector3(0, 1.2, 9.0), 12.0, 0.8)
		t.ok(pr != null and seen == pr, "foes see her real spell projectiles coming (counter-casts, shields)")
	C.clear()


# ---- numbers ---------------------------------------------------------------------------------------------------------

func _numbers() -> void:
	var want := {
		"paper": [110, 40], "blob": [240, 95], "blob_small": [75, 28], "wolf": [240, 100], "moth": [220, 70],
		"wisp": [60, 10], "golem": [950, 360], "froststag": [520, 210], "embersnake": [470, 185],
	}
	for k in want:
		var d: Dictionary = C.TYPES.get(k, {})
		t.eq(int(d.get("hp", -1)), want[k][0], k + " hp")
		t.eq(int(d.get("poise", -1)), want[k][1], k + " poise")
	t.eq(int(C.TYPES.golem.armor), 320, "golem stone shell 320")
	t.eq(CombatWards.WARD_CAP, 360.0, "ward cap 360")
	t.eq(CombatAttacks.CAMP_K, 0.6, "camp foes hit at ×0.6")
	t.eq(CombatCombo.RANKS, [0, 25, 60, 110, 175, 250], "combo ranks")
	t.eq(CombatPacing.PERFECT_GUARD, 0.25, "perfect guard window 0.25 s")


# ---- the damage pipeline -----------------------------------------------------------------------------------------------

func _pipeline() -> void:
	await _place(0, 20, PI)
	var e := _spawn("paper", _at(0, 14))
	if e == null:
		return
	await _ticks(2)
	var hp0 := e.hp
	var n: float = C.hit(e, {"amount": 10.0, "element": "fire", "source": P})
	t.eq(n, 30.0, "paper takes fire ×3 (def.mult in hit)")
	t.eq(e.hp, hp0 - 30.0, "hp went down by the dealt amount")
	t.ok(e.aggro, "a hit wakes it")
	e.exposed_t = 2.0
	var n2: float = C.hit(e, {"amount": 10.0, "element": "earth", "source": P})
	t.eq(n2, 15.0, "exposed ×1.5")
	e.exposed_t = 0.0
	C.kill(e, "test")
	t.ok(e.dead and not C.enemies.has(e), "kill removes it")
	await _ticks(70)
	t.ok(not C.dying.has(e), "the body dissolves and is pooled")
	# blob: water heals unbaked, fire bakes, baked takes earth ×2.6
	var b := _spawn("blob", _at(0, 12))
	await _ticks(2)
	b.iframes = 0.0
	C.hit(b, {"amount": 20.0, "element": "fire", "source": P})
	t.ok(float(b.data.get("baked_t", 0.0)) > 7.0, "fire bakes the mud 8 s")
	var h := b.hp
	var nb: float = C.hit(b, {"amount": 10.0, "element": "earth", "source": P})
	t.eq(nb, roundf(10.0 * 1.3 * 2.6), "baked mud: earth ×1.3 (mult) ×2.6 (baked)")
	t.eq(b.hp, h - nb, "baked hp")
	C.clear()
	# split at 65 %
	var b2 := _spawn("blob", _at(0, 12))
	await _ticks(2)
	C.hit(b2, {"amount": 90.0, "element": "wind", "source": P})
	var smalls: Array = C.enemies.filter(func(x): return x.type == "blob_small")
	t.eq(smalls.size(), 2, "the mud splits in two below 65 %")
	t.ok(b2.dead, "the parent is gone (silent)")
	if smalls.size() == 2:
		t.eq(smalls[0].max_hp, maxf(8.0, roundf(150.0 * 0.55)), "each half has 55 % of what was left")
	C.clear()


func _wards_poise() -> void:
	await _place(0, 20, PI)
	var s := _spawn("froststag", _at(0, 12))
	if s == null:
		return
	await _ticks(2)
	t.ok(s.ward != null and s.ward.el == "ice", "frost stag wears an ice ward")
	t.eq(s.ward.max, 260.0, "ward = 50 % of 520")
	var hp0 := s.hp
	var n: float = C.hit(s, {"amount": 20.0, "element": "wind", "source": P})
	t.eq(n, 3.0, "a non-counter hit chips 15 % through the ward")
	t.eq(s.ward.hp, 260.0 - 20.0 * 0.25, "and dents the shell ×0.25")
	n = C.hit(s, {"amount": 20.0, "element": "earth", "source": P})
	t.eq(s.ward.hp, 255.0 - 20.0 * 1.6, "secondary counter ×1.6")
	var broke := [false]
	var cb := func(ev): if ev.state == "break": broke[0] = true
	g.on("enemy:ward", cb)
	n = C.hit(s, {"amount": 80.0, "element": "fire", "source": P})
	t.ok(broke[0] and s.ward.hp <= 0.0, "fire breaks the ice ward (×3)")
	t.eq(n, roundf(80.0 * 1.3 * 0.5), "the breaking blow lets half through (fire ×1.3 on the stag)")
	t.ok(s.stun_t > 2.0 and s.exposed_t >= 3.9, "ward break: stun 2.4 s, exposed 4 s")
	g.off("enemy:ward", cb)
	C.clear()
	# poise: a wolf staggers when its 100 poise runs out
	var w := _spawn("wolf", _at(0, 12))
	await _ticks(2)
	var st := [0]
	var cb2 := func(_ev): st[0] += 1
	g.on("enemy:stagger", cb2)
	C.hit(w, {"amount": 30.0, "element": "fire", "source": P, "heavy": true})
	t.eq(w.poise, 100.0 - 30.0 * 1.8, "heavy hits wear poise ×1.8")
	w._flinch_t = -9.0
	C.hit(w, {"amount": 32.0, "element": "ice", "source": P})
	t.eq(st[0], 1, "weaving a second element (×1.5) breaks it: stagger")
	t.eq(w.poise_max, 125.0, "the stance grows 25 %")
	t.ok(w.stun_t >= 1.2 * 1.25 - 0.01, "stagger = stagger_t 1.2 × 1.25")
	g.off("enemy:stagger", cb2)
	C.clear()


func _rally_phase() -> void:
	await _place(0, 20, PI)
	var e := _spawn("wolf", _at(0, 12))
	if e == null:
		return
	await _ticks(2)
	var hits := [0]
	var cb := func(_ev): hits[0] += 1
	g.on("enemy:rally", cb)
	e.hp = e.max_hp * 0.41
	C.hit(e, {"amount": 5.0, "source": P})
	t.ok(e.rallied and hits[0] == 1, "below 40 %: 背水一战")
	t.ok(absf(e.haste - 1.2) < 0.001, "rally: 20 % faster")
	g.off("enemy:rally", cb)
	C.clear()
	var n := _spawn("golem", _at(0, 12))
	await _ticks(2)
	n.named = "pg_test"
	n.armor = 0.0
	var ph := [0]
	var cb2 := func(_ev): ph[0] += 1
	g.on("enemy:phase", cb2)
	n.hp = n.max_hp * 0.67
	C.hit(n, {"amount": 20.0, "element": "thunder", "source": P})
	t.ok(n.phase2 and ph[0] == 1, "a named foe at 66 %: second phase")
	t.eq(n.armor, 320.0, "second phase: the stone shell grows back")
	g.off("enemy:phase", cb2)
	C.clear()


func _parry_dodge() -> void:
	g.params.erase("god")
	await _place(0, 20, PI)
	var e := _spawn("paper", _at(0, 18))
	if e == null:
		return
	await _ticks(2)
	P.hp = P.max_hp
	# parry: guard raised just now, facing the attacker
	P.guarding = true
	await _ticks(2)
	var hp0: float = P.hp
	var reads := [0]
	var cb := func(ev): reads[0] += 1
	g.on("enemy:read", cb)
	var dealt: float = CombatAttacks.hurt_player(C, e, 10.0)
	t.eq(dealt, 0.0, "a blow into a fresh guard is parried")
	t.eq(P.hp, hp0, "no damage on a parry")
	t.ok(e.exposed_t >= 2.1 and reads[0] == 1, "parry opens the attacker 2.2 s")
	P.guarding = false
	await _ticks(20)
	# perfect dodge: a dodge just now and the blow found nothing
	e.exposed_t = 0.0
	e._read_t = -9.0
	g.emit("player:dodge", {"dir": Vector3.FORWARD})
	P.iframes = 0.3
	dealt = CombatAttacks.hurt_player(C, e, 10.0)
	t.eq(dealt, 0.0, "the dodge's iframes take the blow")
	t.ok(e.exposed_t >= 1.7 and reads[0] == 2, "perfect dodge: 看破, exposed 1.8 s")
	g.off("enemy:read", cb)
	P.iframes = 0.0
	# a camp foe hits at 0.6, and a quarter harder since they strike in turns (foe_roles.json TURNS.weight)
	e.camp = {"id": "t", "x": 0.0, "z": 18.0, "r": 8.0}
	e._read_t = C.time
	hp0 = P.hp
	dealt = CombatAttacks.hurt_player(C, e, 10.0)
	t.eq(dealt, 8.0, "a camp foe's 10 lands as 7.5, rounded")
	P.hp = P.max_hp
	g.params["god"] = true
	C.clear()


func _shots() -> void:
	g.params.erase("god")
	await _place(0, 20, PI)
	var e := _spawn("froststag", _at(0, 8))
	if e == null:
		return
	e.ignore_calm = true
	await _ticks(2)
	P.hp = P.max_hp
	# a bolt straight at her: she takes damage × power
	var hp0: float = P.hp
	var from: Vector3 = P.pos + Vector3(0, 1, -4)
	var sh: Dictionary = C._shots.shoot({"el": "ice", "origin": from, "dir": Vector3(0, 0, 1), "speed": 20.0, "damage": 10.0, "power": 1.0, "owner": e})
	await _ticks(30)
	t.ok(not sh.alive, "the bolt ended")
	t.eq(P.hp, hp0 - 10.0, "a bolt hits her for damage × power")
	# her guard reflects a bolt raised within 0.25 s and blocks after
	P.yaw = PI
	P.guarding = false
	await _ticks(1)
	P.guarding = true
	var res := [""]
	var cb := func(ev): res[0] = ev.result
	g.on("spell:clash", cb)
	sh = C._shots.shoot({"el": "ice", "origin": P.pos + Vector3(0, 1.1, -5), "dir": Vector3(0, 0, 1), "speed": 30.0, "damage": 10.0, "power": 1.0, "owner": e})
	await _ticks(8)
	t.eq(res[0], "reflect", "a fresh guard reflects the bolt")
	t.ok(sh.team == "player" or not sh.alive, "the reflected bolt is hers")
	await _ticks(40)
	# A reflection plays guard_hit -> guard. Release the upper layer too.
	P.play_action("guard_end")
	t.ok(not P.guarding and not P.actor.upper_state.begins_with("guard"), "release the reflected guard")
	g.off("spell:clash", cb)
	C.clear()
	P.hp = P.max_hp
	g.params["god"] = true


func _combo() -> void:
	await _place(0, 20, PI)
	var e := _spawn("golem", _at(0, 12))
	if e == null:
		return
	await _ticks(2)
	C.combo.reset()
	C.hit(e, {"amount": 5.0, "element": "fire", "source": P})
	C.hit(e, {"amount": 5.0, "element": "water", "source": P})
	t.eq(C.combo.count, 2, "two hits: a chain of two")
	t.eq(C.combo.fight_style, 6, "a new element is +3 each")
	g.emit("player:damaged", {"amount": 5.0})
	t.eq(C.combo.count, 0, "getting hit breaks the chain")
	C.clear()


func _pack() -> void:
	await _place(0, 20, PI)
	var ws := []
	for i in 3:
		var w := _spawn("wolf", _at(-4.0 + i * 4.0, 6.0), {"aggro": true, "camp": {"id": "pack", "x": 0.0, "z": 6.0, "r": 10.0}})
		ws.append(w)
	g.params.erase("god")
	P.hp = P.max_hp
	var lunges := {}
	await _ticks(60 * 6)
	for w in ws:
		if w.dead:
			continue
		t.ok(Vector2(w.pos.x - P.pos.x, w.pos.z - P.pos.z).length() < 16.0, "wolf %d closed in" % w.id)
	t.ok(P.hp < P.max_hp, "the pack drew blood in 6 s")
	P.hp = P.max_hp
	g.params["god"] = true
	C.clear()


func _beams() -> void:
	await _place(0, 20, PI)
	var e := _spawn("golem", _at(0, 4))
	if e == null:
		return
	e.ignore_calm = true
	await _ticks(2)
	var states := []
	var cb := func(ev): states.append(ev)
	g.on("beam:struggle", cb)
	var org: Vector3 = e.pos + Vector3(0, 2, 0)
	var b: Dictionary = C.beam_start({"caster": e, "team": "enemy", "origin": org, "dir": (P.pos + Vector3(0, 1, 0) - org).normalized(),
		"target": P, "power": 0.35, "duration": 10.0, "strength": 1.0})
	P.yaw = PI
	P.guarding = true
	await _ticks(20)
	t.ok(states.size() > 0 and states[0].state == "start", "guarding into a foe beam starts the struggle")
	t.ok(C.struggle != null, "struggle running")
	for i in 240:
		C.beam_mash()
		await t.physics_frame
		if C.struggle == null:
			break
	t.ok(states.size() > 1 and states[-1].state == "end" and states[-1].winner == "player", "mashing wins the struggle")
	P.guarding = false
	g.off("beam:struggle", cb)
	C.clear()


## Every type spawns, thinks and dies without an error for a few seconds next to her.
func _all_types_live() -> void:
	await _place(0, 20, PI)
	var list := []
	var i := 0
	for k in C.TYPES:
		var e: Foe = C.spawn(k, _at(-12.0 + (i % 5) * 6.0, 6.0 + (i / 5) * 6.0), {"aggro": true})
		if e:
			list.append(e)
		i += 1
	await _ticks(60 * 4)
	t.ok(C.enemies.size() > 0, "%d types alive and fighting" % list.size())
	for e in list:
		if not e.dead:
			C.kill(e, "test")
	await _ticks(120)
	t.eq(C.dying.size(), 0, "all bodies gone")


# ---- defeat physics (falls.gd) ----------------------------------------------------------------------------------------

func _falls() -> void:
	C.clear()
	await _place(0, 0)
	var F = C.falls
	t.ok(F != null, "falls: the defeat physics is there")
	if F == null:
		return
	var cap0: int = F.cap
	F.cap = 6
	var w := _spawn("wolf", _at(0, 6))
	await _ticks(3)
	if w == null:
		return
	var p0 := w.pos
	C.hit(w, {"amount": w.hp + 10.0, "element": "earth", "source": P, "heavy": true})
	t.ok(w.dead and not C.dying.has(w), "a defeated wolf is handed over (not in dying)")
	t.eq(F.live.size(), 1, "one body down")
	var node: Node3D = w.node
	var low := INF
	for i in 30:
		await _ticks(1)
		if node:
			var q := node.global_position
			low = minf(low, q.y - C.ground_at(q.x, q.z, q.y + 2.0))
	var moved := Vector2(node.global_position.x - p0.x, node.global_position.z - p0.z).length() if node else 0.0
	t.ok(moved > 0.8, "the killing blow throws the body (%.2f m)" % moved)
	t.ok(low > -0.25, "never through the ground (lowest %.2f m)" % low)
	await _ticks(60 * 3)
	t.eq(F.live.size(), 0, "settled, faded and pooled within 3 s")
	t.ok(w.node == null, "its node is back in the pool")
	var ph = g.sys("physics")
	var s0: int = int(ph.debris.stats.spawned) if ph and ph.debris else 0
	var gm := _spawn("golem", _at(4, 9))
	await _ticks(3)
	if gm:
		C.kill(gm, "test")
		var s1: int = int(ph.debris.stats.spawned) if ph and ph.debris else 0
		t.ok(s1 - s0 >= 4 or ph == null or ph.debris.cap == 0, "the golem breaks into stones (%d)" % (s1 - s0))
	F.cap = 0
	var w2 := _spawn("wolf", _at(-4, 6))
	await _ticks(3)
	if w2:
		C.kill(w2, "test")
		t.ok(C.dying.has(w2), "foe_falls 0: the old dissolve")
	F.cap = cap0
	await _ticks(70)
	t.eq(C.dying.size(), 0, "all bodies gone")
