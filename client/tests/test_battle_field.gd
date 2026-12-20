extends RefCounted
## Regression cases for contact, interrupted windups and the rewind clock.
var t
var g
var C
var P


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	var mode = g.mode
	g.mode = "play"
	C = g.sys("combat")
	var camps = C.camps_enabled
	var calm = C.story_calm
	var god: bool = g.params.has("god")
	P = g.sys("player")
	g.params["god"] = true
	C.camps_enabled = false
	C.story_calm = false
	await _ticks(4)
	C.clear()
	await _wall()
	_crowd()
	_seals()
	_approach()
	_windows()
	await _debris()
	await _paths()
	await _clock()
	C.clear()
	C.camps_enabled = camps
	C.story_calm = calm
	if not god:
		g.params.erase("god")
	g.mode = mode


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _wall() -> void:
	var spot: Vector3 = P.pos
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.12, 5, 9)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	wall.add_child(cs)
	g.world_root.add_child(wall)
	wall.global_position = spot + Vector3(2, 1.5, 0)
	await _ticks(3)
	var bolt = C._shots.shoot({"el": "ice", "origin": spot + Vector3(3.4, 1.0, 0),
		"dir": Vector3.LEFT, "speed": 62.0, "splash": 3.0, "turn": 0.0})
	t.ok(bolt.has("tip"), "bolt acquired a 3D head")
	P.guarding = true
	P.yaw = PI * 0.5
	C._shots._step(bolt, 0.075)
	t.ok(not bolt.alive and not bolt.reflected, "a wall precedes her guard even at 62 m/s")
	t.ok(bolt.pos.x > spot.x + 2.0 and not bolt.has("tip"), "impact stops on the near face and recycles")
	P.guarding = false
	var e: Foe = C.spawn("froststag", spot + Vector3.RIGHT * 4.0)
	e.yaw = -PI / 2.0
	e.move = Vector3.LEFT * 4.0
	CombatBeasts.stag_charge(e)
	t.eq(e.move, Vector3.ZERO, "the tell locks the stag before it commits")
	var length: float = C.fx.accents.tells.route(C, e, Vector3.LEFT, 11.0, 1.84, Color.CYAN)
	t.ok(length > 0.85 and length < 1.2, "route ends one body radius before the thin wall (%.2f)" % length)
	e.step_attack(0.86)
	CombatBeasts.stag_think(e, 0.016)
	t.ok(e.move.x < -16.0, "the live attack releases after the tell")
	e.step(0.19, C)
	t.ok(e.pos.x - spot.x > 2.84 and e.pos.x < spot.x + 3.14, "fast charge respects its full width")
	t.ok(e.stun_t > 0.0 and e.exposed_t > 1.0 and e.atk == null, "crash creates a punish window")
	t.eq(e.data.charge, 0.0, "a crashing stag cannot resume a charge")
	var w: Foe = C.spawn("wolf", spot)
	w.move = Vector3(8, 0, 6)
	w.step(0.24, C)
	t.ok(w.pos.x - spot.x < 1.41 and w.pos.z - spot.z > 1.23, "oblique step keeps the tangent")
	w.pos = spot + Vector3(2.85, 0, 0)
	w.yaw = -PI / 2.0
	t.ok(not CombatAttacks.in_arc(C, w, 4.0, 1.0), "a wall stops a bite as well as the body")
	t.ok(not CombatAttacks.in_arc_at(C, w, spot, 4.0, 1.0), "the vacated position cannot be hit through a wall")
	w.pos = spot
	w.vel = Vector3(22.0, 0, 0)
	w.move = Vector3.ZERO
	w.step(0.11, C)
	t.ok(w.vel.x < 0.0 and w.pos.x < spot.x + 1.45, "knockback rebounds without tunnelling")
	C.clear()
	var jammed: Foe = C.spawn("froststag", spot + Vector3.RIGHT * 2.94)
	CombatBeasts.stag_charge(jammed)
	t.eq(C.fx.accents.tells._live.size(), 1, "a charge against the back of a wall still announces its start")
	C.clear()
	var flier: Foe = C.spawn("moth", spot + Vector3(3.55, 1.65, 0), {"aggro": true})
	flier.yaw = -PI * 0.5
	flier.cd = 0.0
	flier.ignore_calm = true
	CombatBeasts.moth_think(flier, 0.016)
	flier.step_attack(0.7)
	for i in 12:
		flier.step(1.0 / 60.0, C)
		CombatBeasts.moth_think(flier, 1.0 / 60.0)
	t.ok(flier.pos.x > spot.x + 2.45 and not flier.data.bit and flier.data.dive <= 0.0,
		"a dive interrupted by a wall cannot take mana through it")
	C.clear()
	wall.queue_free()
	await _ticks(3)


func _crowd() -> void:
	var p: Vector3 = P.pos + Vector3.BACK * 4.0
	var wolf: Foe = C.spawn("wolf", p)
	var rock: Foe = C.spawn("golem", p)
	t.ok(rock.parts.has("crest") and wolf.parts.has("crest"), "pooled rigs have their mantle sockets")
	var at := rock.pos
	C.contacts.separate(rock, wolf)
	t.ok(rock.pos.distance_to(wolf.pos) > 0.31, "coincident centres separate")
	t.ok(rock.pos.distance_to(at) < wolf.pos.distance_to(at) * 0.3, "the heavier body moves less")
	rock.boss = true
	at = rock.pos
	C.contacts.separate(rock, wolf)
	t.eq(rock.pos, at, "a boss is not pushed by a pack mate")
	rock.boss = false
	rock.k = 0.0
	C.contacts.separate(rock, wolf)
	t.eq(rock.pos, at, "no separation displacement through stopped time")
	t.ok(C.mine("player") and C.mine({"caster": "player"}) and C.mine({"owner": P}), "attribution accepts both supported source formats")
	t.ok(not C.mine("enemy") and not C.mine(rock), "attribution rejects non-player origins")
	var damage: float = C.damage(wolf, 12.0, {"source": "player", "element": "earth"})
	t.ok(damage > 0.0 and C.mine(wolf.hit_by), "string spell source survives the entire damage pipeline")
	C.damage(rock, 500.0, {"element": "earth", "heavy": true, "source": P})
	t.ok(rock.armor <= 0 and not rock.parts.crest.visible, "breaking the stone shell removes its mantle")
	C.clear()
	var pooled: Foe = C.spawn("golem", p)
	FoeBody.update(pooled, 0.016, C.time)
	t.ok(pooled.armor > 0 and pooled.parts.crest.visible, "a reused stone guard carries fresh armor")
	C.clear()


func _seals() -> void:
	var shots = C._shots
	var spot: Vector3 = P.pos + Vector3.RIGHT * 3.0
	var count: int = g._listeners["element:applied"].size()
	var calls := [0]
	var o := {"el": "ice", "answer": ["fire"], "delay": 1.0, "on_dispel": func(): calls[0] += 1}
	var h: Dictionary = shots.seal({}, spot, o)
	var other: Dictionary = shots.seal({}, spot + Vector3.BACK * 12.0, o)
	var hit := {"team": "player", "element": "fire", "pos": h.seal + Vector3.UP * 8.0}
	shots.dispel(hit)
	hit.pos = h.seal
	hit.team = "enemy"
	shots.dispel(hit)
	t.eq(calls[0], 0, "remote or hostile fire cannot dispel her seal")
	hit.team = "player"
	g.emit("element:applied", hit)
	shots.dispel(hit)
	t.ok(h.dead and not other.dead and calls[0] == 1, "one local answer, one dispel")
	CombatShots.cancel(other)
	shots._tick_seals(0.01)
	t.eq(shots._seals.size(), 0, "interrupt removes a rune on the next step")
	h = shots.seal({"alive": func(): return false}, spot, o)
	shots._tick_seals(0.01)
	t.ok(h.dead, "a departed caster cannot leave an armed seal")
	var old: float = P.hp
	h = shots.seal({}, P.pos, o)
	shots._tick_seals(0.95)
	t.ok(not h.dead, "no early strike")
	shots._tick_seals(0.06)
	t.ok(h.dead and shots._seals.is_empty() and calls[0] == 1 and P.hp == old, "expiry completes without a false dispel")
	for i in 12:
		h = shots.seal({}, spot, o)
		shots.clear()
	t.ok(h.dead and shots._seals.is_empty(), "clearing combat also clears pending seals")
	t.eq(g._listeners["element:applied"].size(), count, "repeated ice circles never accumulate subscriptions")
	C.clear()


func _approach() -> void:
	# The spawn street has a solid obstruction at 8.6 metres. Use
	# the flat rehearsal ring for the full edge-of-reach approach.
	var original: Vector3 = P.pos
	var start := Vector3(2093.0, 25.0, -89.0)
	var facing: float = P.yaw
	var guard: bool = C._guard_on
	var guard_t: float = C._guard_t
	var grace: float = P.invuln
	var iframe: float = P.iframes
	var velocity: Vector3 = P.vel
	var hp: float = P.hp
	var mana: float = P.mana
	var dt := 1.0 / 60.0
	g.params.erase("god")
	var sidesteps := ["sidestep", "dash", "long_dash", "early", "miss", "high", "spent", "cancel"]
	for test in ["wolf", "long", "parry", "moth", "froststag"] + sidesteps:
		C.clear()
		P.body.global_position = start
		P.yaw = PI * 0.5
		P.hp = P.max_hp
		P.mana = P.max_mana
		P.iframes = 0.0
		P.invuln = 0.0
		P.vel = Vector3.ZERO
		P.guarding = test == "parry"
		C._guard_on = P.guarding
		C._guard_t = C.time
		var kind: String = test if test in ["moth", "froststag"] else "wolf"
		var far: bool = test.begins_with("long")
		var pos := start + Vector3.RIGHT * (10.95 if far else 5.6)
		if kind == "moth":
			pos.y += 3.4
		var e: Foe = C.spawn(kind, pos, {"aggro": true, "persistent": true})
		e.ignore_calm = true
		e.yaw = -PI * 0.5
		e.cd = 0.0
		e.data["ready"] = 2.0
		if kind == "froststag":
			CombatBeasts.stag_charge(e)
		var nearest := INF
		var height := INF
		var passed := false
		for i in 99:
			e.step(dt, C)
			if e.stun_t <= 0.0:
				e.def.think.call(e, dt)
			C.contacts.clear_player(e, P.pos)
			if i == (69 if far else 44) and test in sidesteps:
				C.fx.accents.tells.step()
				t.eq(C.fx.accents.tells._live.size(), 1, "the route stays visible during the lunge")
				if test != "sidestep":
					P.iframes = 0.26
					var old: Vector3 = start
					if test == "miss":
						old += Vector3.BACK * 2.5
					if test == "high":
						old += Vector3.UP * 4.0
					C._shots.evade_from(old)
					if test == "early":
						C._shots._evade_t -= 0.42
					elif test == "spent":
						C._shots.end_evade()
					elif test == "cancel":
						e.stop_attack()
				P.body.global_position = start + Vector3.BACK * 2.5
			var offset: Vector3 = e.pos - P.pos
			var d := Vector2(offset.x, offset.z).length()
			nearest = minf(nearest, d)
			if d < 0.9:
				height = minf(height, offset.y)
			passed = passed or offset.x < -0.5
		t.eq(P.hp < P.max_hp, test != "parry" and test not in sidesteps, "%s has a live contact, avoidable on a read" % test)
		t.ok(P.hp >= P.max_hp - 19, "%s cannot strike twice" % test)
		if test == "parry":
			t.ok(e.exposed_t > 0 and e.atk == null, "guard interrupts the bite but keeps the landing clearance")
		if test in sidesteps:
			if test not in ["cancel", "long_dash"]:
				t.ok(passed and nearest >= 2.48, "a sidestep leaves the wolf committed to its original target")
			t.eq(e._read_t == C.time, test in ["dash", "long_dash"], "%s only counts at the vacated, reachable capsule" % test)
			if test in ["dash", "long_dash"]:
				t.ok(e.exposed_t > 0.0 and not C._shots.dodge_origin().is_finite(), "one read spends exactly one dodge")
			C._shots.end_evade()
			C.fx.accents.tells.step()
			t.eq(C.fx.accents.tells._live.size(), 0, "contact or interruption clears the lane")
		elif test == "moth":
			t.ok(passed and height > 1.98, "the dive clears the player's head (%.2f)" % height)
			t.ok(P.mana < P.max_mana, "a connected dive can still drain mana")
		else:
			t.ok(nearest >= (1.94 if kind == "froststag" else 1.67) and nearest <= 2.06,
				"%s reaches but clears a standing traveller (%.2f)" % [test, nearest])
	C.clear()
	P.body.global_position = original
	P.yaw = facing
	P.guarding = false
	P.vel = velocity
	P.invuln = grace
	P.iframes = iframe
	P.hp = hp
	P.mana = mana
	C._guard_on = guard
	C._guard_t = guard_t
	g.params["god"] = true


func _windows() -> void:
	var fx = C.fx.accents
	var e: Foe = C.spawn("golem", P.pos + Vector3.RIGHT * 4.2)
	e.aggro = true
	e.cd = 0.0
	e.ignore_calm = true
	CombatBeasts.golem_think(e, 0.016)
	t.ok(e.atk != null and e.atk.name == "slam", "the stone guard winds up")
	t.eq(fx.tells._live.size(), 1, "one telegraph per swing")
	for i in 64:
		fx.hit(e.pos, Vector3.RIGHT, 1.2, Color.CORAL)
	t.eq(fx.live, fx._pool.size(), "cosmetic pool stays bounded")
	fx.step(0.65)
	t.eq(fx.live, 0, "all sparks return")
	t.eq(fx.tells._live.size(), 1, "time held on the attack holds its telegraph")
	e.stun(0.65)
	fx.step(0.0)
	t.eq(fx.tells._live.size(), 0, "interrupt immediately clears the warning")
	e.attack("old", 1.0, 1.0, Callable())
	fx.tells.disc(C, e, e.pos, 2.1, Color.WHITE)
	e.attack("new", 1.0, 1.0, Callable())
	fx.step(0.0)
	t.eq(fx.tells._live.size(), 0, "replacement cannot inherit a stale ring")
	var stag: Foe = C.spawn("froststag", P.pos + Vector3.RIGHT * 4.2)
	CombatBeasts.stag_charge(stag)
	t.eq(fx.tells._live.size(), 1, "one continuous charge path")
	t.ok(CombatBeasts.in_route(stag, P.pos), "the projected charge contains the committed point")
	t.ok(not CombatBeasts.in_route(stag, P.pos + Vector3.BACK * 1.65), "step over either side to avoid the charge")
	t.ok(not CombatBeasts.in_route(stag, P.pos + Vector3.LEFT * 5.2), "the charge cannot strike beyond its tip")
	t.ok(not CombatBeasts.in_route(stag, stag.pos + Vector3.BACK), "the rounded rear leaves both corners safe")
	stag.atk.t = 0.65
	fx.step(0.0)
	var slice: int = fx.tells._live[0].next
	fx.step(0.0)
	t.ok(slice > 0 and fx.tells._live[0].next == slice, "a stopped attack cannot spread the grass twice")
	stag.atk.t = 0.0
	stag.step_attack(0.86)
	fx.step(0.0)
	t.eq(fx.tells._live.size(), 0, "charge launch retires the path")
	t.ok(stag.data.charge > 0.0 and stag.data.charge_v.x < -16.0, "charge uses the locked aim")
	C.damage(stag, 105.0, {"element": "fire", "source": P})
	t.ok(stag.ward.hp <= 0 and stag.data.charge == 0.0 and stag.exposed_t > 0, "ward break cancels the active charge")
	t.ok(not stag.ward.shell.mi.visible, "the old shell is hidden in the very same frame")
	var shells := 0
	for mi in fx._pool:
		if mi.visible and mi.mesh == fx._fracture:
			shells += 1
	t.eq(shells, 1, "the whole shattering shell shares one accent slot")
	C.clear()
	t.eq(fx.live, 0, "clearing a fight drains its accent pool")
	var snake: Foe = C.spawn("embersnake", P.pos + Vector3.RIGHT * 3.6)
	snake.ignore_calm = true
	snake.aggro = true
	snake.cd = 0.0
	CombatBeasts.snake_think(snake, 0.016)
	snake.step_attack(0.68)
	t.ok(snake.atk != null and not snake.atk.fired, "last part of the bite is interruptible")
	t.eq(fx.tells._live.size(), 1, "bite sector remains during the snap")
	snake.stun(0.5)
	fx.step(0.0)
	t.eq(fx.tells._live.size(), 0, "cancelled snap has no remaining tell")
	t.eq(C.timer_count(), 0, "a cancelled bite cannot fire on a delayed timer")
	C.clear()
	var beam_foe: Foe = C.spawn("golem", P.pos + Vector3.RIGHT * 3.6)
	var beam = C.beams.start({"caster": beam_foe, "origin": beam_foe.center(), "dir": Vector3.LEFT})
	beam_foe.data["beam"] = beam
	C.beams.stop(beam)
	t.ok(beam_foe.data.get("beam") == null, "ended beam releases the link back to its caster")
	C.clear()


func _debris() -> void:
	var ph = g.sys("physics")
	ph.clear()
	var at: Vector3 = P.pos + Vector3.RIGHT * 7.0
	at.y = C.ground_at(at.x, at.z, at.y + 3.0)
	var D = ph.debris
	D.spawn(at + Vector3(0.86, 0.4, 0), Vector3.ZERO, Vector3.ZERO, 0.11, "stone", Color.GRAY)
	await _ticks(3)
	var chip
	for piece in D.pieces:
		if piece.live:
			chip = piece
			break
	t.ok(chip != null, "a live Jolt chip")
	if chip:
		var x: float = chip.cur.origin.x
		CombatAttacks.shockwave(C, null, at, 4.0, 2.0, {"knock": 8.0})
		await _ticks(6)
		t.ok(chip.cur.origin.x > x + 0.11, "ground shock displaces nearby debris")
	ph.clear()


func _paths() -> void:
	var ph = g.sys("physics")
	ph.clear()
	var at: Vector3 = P.pos + Vector3.UP * 1.55
	var d = ph.debris
	d.spawn(at, Vector3(4, 3, 0), Vector3(1, 2, 0), 0.11, "wood", Color.WHITE, -1, at, &"prop")
	d.spawn(at + Vector3.BACK, Vector3.ZERO, Vector3.ZERO, 0.12, "stone", Color.GRAY)
	await _ticks(18)
	var p
	for piece in d.pieces:
		if piece.live and piece.source == &"prop":
			p = piece
			break
	t.ok(p != null and p.used >= 5, "a moving chip has sampled transforms")
	t.eq(ph.recall(&"crater", at, 0.8), 0, "earth cannot claim wood")
	t.eq(ph.recall(&"prop", at + Vector3.LEFT * 2, 0.8), 0, "restore matches origin, not neighbours")
	t.eq(ph.recall(&"prop", at, 0.8), 1, "only the matching emitter rewinds")
	if p:
		var dist: float = p.cur.origin.distance_to(at)
		t.eq(ph.blast(p.cur.origin, 0.12, 6.0), 0, "Jolt cannot knock a rewinding chip")
		await _ticks(24)
		t.ok(p.live and p.cur.origin.distance_to(at) < 0.84 * dist, "reverse playback approaches the source")
		await _ticks(30)
		t.ok(not p.live, "replay retires on time")
	ph.clear()


func _clock() -> void:
	var craft = g.sys("craft")
	craft.learn("rewind", true)
	var rw = craft.rewind
	var at: Vector3 = P.pos + Vector3.RIGHT * 4.0
	var rec: Dictionary = rw.offer("echo", at, 1.25, 1.7)
	P.mana = P.max_mana
	t.ok(rw.restore_at(at), "a story target starts the watch")
	await _ticks(30)
	t.ok(rw._watch.visible and rw._watch.mesh.get_surface_count() == 1, "watch visible in one surface")
	t.ok(not rw.restore_at(at), "no double rewind")
	await _ticks(132)
	t.ok(not rw.running and not rw._watch.visible and not rw._warp.visible, "afterglow and distortion retire")
	rw.withdraw(rec)
