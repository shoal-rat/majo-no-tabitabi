extends RefCounted
## What a fight feels like, measured: a blow read in time pays at once, foes keep their distance from one another and
## their feet do not slide.

var t
var g
var C
var P
var S
var base := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	P = g.sys("player")
	S = g.sys("spells")
	var before := [g.mode, C.camps_enabled, C.story_calm, g.params.has("god"), P.pos]
	g.mode = "play"
	C.camps_enabled = false
	C.story_calm = false
	S.learn_all()
	S.select("fire")
	base = Vector3(1240.0, C.land_at(1240.0, -120.0), -120.0)      # open grass
	var W = g.sys("world")
	P.teleport(base)
	await W.settle(base)
	await _ticks(4)
	await _parry()
	await _dodge()
	await _crowd()
	await _fresh()
	g.mode = before[0]
	C.camps_enabled = before[1]
	C.story_calm = before[2]
	if before[3]:
		g.params["god"] = true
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
	P.teleport(base)
	P.vel = Vector3.ZERO
	P.yaw = 0.0
	P.guarding = false
	P.hp = P.max_hp
	P.iframes = 0.0
	P.invuln = 0.0
	await _ticks(3)


func _foe(type: String, x: float, z: float, calm := true) -> Foe:
	var e: Foe = C.spawn(type, Vector3(base.x + x, C.land_at(base.x + x, base.z + z), base.z + z), {"aggro": true, "yaw": PI})
	if calm:
		for k in ["trick_t", "cd", "big_cd", "swoop_cd"]:
			e.data[k] = 999.0
		e.cd = 999.0
	return e


## She is tired and her small spell is still cooling: after a blow turned aside she is not.
func _worn() -> void:
	P.mana = 30.0
	S._cd["fire:small"] = S.time + 5.0
	S._cd["fire:big"] = S.time + 9.0


func _parry() -> void:
	await _fresh()
	var e := _foe("wolf", 0, 1.8)
	_worn()
	for i in 6:
		P.guarding = true
		P.yaw = 0.0
		await t.physics_frame
		if C._guard_on:
			break
	var hp: float = P.hp
	var got := CombatAttacks.hurt_player(C, e, 14.0)
	t.ok(got == 0.0 and P.hp == hp, "parry: nothing gets through")
	t.ok(e.stun_t > 0.4 and e.exposed_t > 1.5, "parry: the attacker reels and stands open")
	t.ok(P.mana > 40.0, "parry: its force runs into her (%.0f mana)" % P.mana)
	t.ok(S.cooldown("fire") == 0.0 and S.cooldown("fire", "big") > 5.0, "parry: the small spell is ready at once, the great one is not")
	P.guarding = false
	await _secs(0.6)
	# too late: a guard that has stood for a while only blocks
	await _fresh()
	e = _foe("wolf", 0, 1.8)
	_worn()
	for i in 40:
		P.guarding = true
		P.yaw = 0.0
		await t.physics_frame
	CombatAttacks.hurt_player(C, e, 14.0)
	t.ok(P.mana < 40.0 and e.exposed_t <= 0.0, "parry: a guard raised early earns nothing")
	P.guarding = false


func _dodge() -> void:
	await _fresh()
	var e := _foe("wolf", 0, 2.2)
	_worn()
	C._shots.evade_from(P.pos)
	P.iframes = 0.3
	var got := CombatAttacks.hurt_player(C, e, 14.0)
	t.ok(got == 0.0 and e.exposed_t > 1.2, "dodge: through the blow, and the wolf stands open")
	t.ok(P.mana > 36.0 and S.cooldown("fire") == 0.0, "dodge: that pays as well")
	var slow := 1.0
	for i in 20:
		await t.physics_frame
		slow = minf(slow, Engine.time_scale)
	t.ok(slow < 0.6 or not C.guardians._setting("cinematic", true), "dodge: time holds its breath (%.2f)" % slow)
	for i in 90:
		await t.physics_frame
	t.ok(is_equal_approx(Engine.time_scale, 1.0), "dodge: and lets it go again")


## Six beasts and two pages at once: nobody stands inside another, and no pair of paws glides over the grass.
func _crowd() -> void:
	await _fresh()
	g.params["god"] = true
	var all: Array[Foe] = []
	for i in 6:
		all.append(_foe("wolf", -3.0 + 0.5 * i, 7.0 + 0.4 * (i % 3), false))
	all.append(_foe("blob", 0.4, 7.6, false))
	all.append(_foe("golem", -0.6, 8.4, false))
	await _secs(1.2)
	var inside := 0
	var pairs := 0
	var glides := 0
	var steps := 0
	var worst := 1.0
	var was := {}
	for i in 60 * 7:
		await t.physics_frame
		for a in all.size():
			var x := all[a]
			if x.dead:
				continue
			for b in range(a + 1, all.size()):
				var y := all[b]
				if y.dead or absf(y.pos.y - x.pos.y) > 1.5:
					continue
				var k := Vector2(x.pos.x - y.pos.x, x.pos.z - y.pos.z).length() / (x.radius + y.radius)
				pairs += 1
				inside += int(k < 0.8)
				worst = minf(worst, k)
			if was.has(x) and x.type == "wolf" and x.grounded and x.atk == null and x.stun_t <= 0.0:
				var v: float = Vector2(x.pos.x - was[x].x, x.pos.z - was[x].z).length() * 60.0
				steps += 1
				glides += int(v > 1.4 and not x.busy and not x._anim in ["run", "move"])
			was[x] = x.pos
	t.ok(inside < pairs * 0.01, "crowd: nobody stands inside another (%d of %d, worst %.2f)" % [inside, pairs, worst])
	t.ok(glides < maxi(1, steps / 20), "crowd: paws walk when a wolf moves (%d of %d frames glide)" % [glides, steps])
	g.params.erase("god")
