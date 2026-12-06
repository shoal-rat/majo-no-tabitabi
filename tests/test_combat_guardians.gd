extends RefCounted
## Page guardians (systems/combat/guardians.gd; web src/gameplay/wilds-pages.js wake / spawnGuardian / recede / the
## arena loop, src/gameplay/page-lessons.js guardianMoves). Runs in the baked world: every site wakes near her spawn.
##   wake    hp = base × hpMul (web numbers), affixes, ward element + points, named, the event and the foe banner once,
##           the arena ring lit; a second wake while it is up changes nothing
##   ward    only the counter element breaks it
##   arena   it strays → blinks back; she leaves (> 60 m) → it recedes: no kill, no drop; waking again → full hp
##   moves   the beam 2.5 s after it rises (+ 1.4 s wind-up), the slow volley (3 bolts, 0.42 m, 8 dmg, its element)
##   won     a kill → guardian:won once; a silent kill → once, after 1.5 s; delay → waking first; clear() → nothing left

## caster = the rogue mage of rogues.js (hp 440; the web installs it over the base shade caster of types.js, hp 140)
const WEB_HP := {"pg_wind": 5280, "pg_thunder": 2420, "pg_fire": 4512, "pg_earth": 6080, "pg_water": 4320, "pg_ice": 4160}
const WEB_WARD := {"pg_wind": 360.0, "pg_thunder": 360.0, "pg_fire": 360.0, "pg_earth": 360.0, "pg_water": 360.0, "pg_ice": 360.0}
const ELS := ["fire", "water", "ice", "wind", "thunder", "earth"]

var t
var g
var C
var P
var I
var GD
var base := Vector3.ZERO
var risen: Array = []
var won: Array = []
var receded: Array = []
var killed: Array = []
var drops: Array = []


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	g.mode = "play"   # plain headless runs start no journey (save flow); combat only fights in play
	C = g.sys("combat")
	P = g.sys("player")
	I = g.sys("input")
	t.ok(C != null and C.guardians != null, "combat guardians present")
	if C == null or P == null or C.guardians == null:
		return
	GD = C.guardians
	g.params["god"] = true
	base = P.pos
	g.on("wilds:guardian", func(ev): risen.append(ev))
	g.on("guardian:won", func(ev): won.append(ev))
	g.on("guardian:recede", func(ev): receded.append(ev))
	g.on("enemy:killed", func(ev): killed.append(ev))
	g.on("combat:drop", func(ev): drops.append(ev))
	await _ticks(5)
	await _wake_all()
	await _arena()
	await _moves()
	await _won()
	await _delay_and_clear()
	C.clear()
	g.params.erase("god")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


## Wait until combat's game clock has moved on by sec (slow beats stretch it).
func _wait(sec: float) -> void:
	var t0: float = C.time
	var n := 0
	while C.time - t0 < sec and n < 2000:
		await t.physics_frame
		n += 1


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
	P.set("invuln", 0.0)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---- every site wakes ------------------------------------------------------------------------------------------------

func _wake_all() -> void:
	var sites: Array = g.data("wilds", {}).get("PAGE_SITES", [])
	t.eq(sites.size(), 6, "six page sites")
	for d in sites:
		var id := str(d.id)
		var gd: Dictionary = d.guardian
		var b := str(gd.base)
		if not C.TYPES.has(b):
			print("  pending: " + b)
			t.ok(true, "pending: " + b)
			continue
		await _place(0, 0)
		var n0 := risen.size()
		var e0: int = GD.entrances
		var e: Foe = GD.wake(id, _at(7, 5))
		t.ok(e != null, id + " wakes")
		if e == null:
			continue
		t.eq(int(e.max_hp), int(WEB_HP[id]), id + " hp = base hp × hpMul")
		t.eq(e.hp, e.max_hp, id + " at full hp")
		t.eq(e.affixes, gd.affixes, id + " affixes")
		t.ok(e.elite and e.named == id and str(e.data.get("page_site", "")) == id and e.persistent and e.aggro,
			id + " elite, named, persistent, aggro")
		t.ok(e.type == id and e.camp is Dictionary and is_equal_approx(float(e.camp.r), float(d.arena) * 0.7), id + " own camp (r = arena × 0.7)")
		t.ok(e.ward != null and str(e.ward.el) == str(d.el), id + " ward of " + str(d.el))
		if e.ward != null:
			t.eq(float(e.ward.max), float(WEB_WARD[id]), id + " ward points")
		if gd.has("element"):
			t.eq(str(e.opts.get("element", "")), str(gd.element), id + " caster element")
		t.eq(risen.size() - n0, 1, id + " wilds:guardian once")
		t.eq(GD.entrances - e0, 1, id + " one entrance")
		if risen.size() > n0:
			var ev: Dictionary = risen[risen.size() - 1]
			t.ok(ev.enemy == e and ev.id == id and ev.el == d.el, id + " event carries id, el, enemy")
		var u = g.sys("ui")
		if u and u.get("screens") is Dictionary and u.screens.has("stage"):
			var st = u.screens.stage
			t.ok(st.foe_t >= 0.0 and st.f_name.text == g.t("combat.enemy." + id) and st.f_ep.text == g.t("combat.elite." + id)
				and st.f_sub.text == g.t("gameplay.wilds.pages." + id + ".guardian"), id + " foe banner with its epithet")
		t.ok(GD.ring_lit(id) and GD.is_active() and GD.phase_of(id) == "fight", id + " arena ring lit, fight")
		var again: Foe = GD.wake(id, _at(7, 5))
		t.ok(again == e and risen.size() - n0 == 1 and GD.entrances - e0 == 1, id + " a second wake while it is up: nothing new")
		await _ticks(2)
		await _ward(e, str(d.el), id)
		var k0: int = C.stats_kills
		var kd := killed.size()
		var dr := drops.size()
		GD.recede(e, true)
		t.ok(not C.enemies.has(e) and GD.foe_of(id) == null and GD.phase_of(id) == "idle" and not GD.ring_lit(id),
			id + " recedes")
		t.ok(C.stats_kills == k0 and killed.size() == kd and drops.size() == dr, id + " receding is no kill, no drop")
		await _ticks(2)


## The ward holds against anything but its counter element; the counter breaks it.
func _ward(e: Foe, el: String, id: String) -> void:
	var cnt: Array = CombatWards.COUNTER[el]
	var other := ""
	for x in ELS:
		if x != el and not cnt.has(x):
			other = x
			break
	e.iframes = 0.0
	C.damage(e, 100.0, {"element": other, "source": P})
	t.ok(e.ward != null and float(e.ward.hp) > 0.0, id + " ward holds against " + other)
	e.iframes = 0.0
	C.damage(e, 400.0, {"element": str(cnt[0]), "source": P})
	t.ok(e.ward != null and float(e.ward.hp) <= 0.0, id + " ward breaks to " + str(cnt[0]))


# ---- the arena: blink back, leave, wake again ----------------------------------------------------------------------

func _arena() -> void:
	var id := "pg_earth"
	if not C.TYPES.has("golem"):
		print("  pending: golem")
		return
	await _place(0, 0)
	var e: Foe = GD.wake(id, _at(7, 5))
	if e == null:
		t.fail("pg_earth wakes for the arena")
		return
	e.cd = 999.0
	var w := e.pos
	if g.mode == "play" and GD._setting("cinematic", true):
		await _ticks(3)
		t.ok(Engine.time_scale < 0.99, "the entrance's slow beat (got %.2f)" % Engine.time_scale)
		await _ticks(70)
		t.eq(Engine.time_scale, 1.0, "time back to 1 after the slow beat")
	var c: Vector3 = GD.center_of(id)
	t.ok(_flat(c, base) < 25.0, "a rise point far from the site: the arena centre follows it")
	C.damage(e, 500.0, {"source": P})
	t.ok(e.hp < e.max_hp, "hurt before she leaves")
	# it strays past arena + 14 m → it blinks back to where it rose
	e.pos = Vector3(c.x + 40.0, e.pos.y, c.z)
	await _ticks(2)
	t.ok(_flat(e.pos, w) < 2.0, "a stray guardian blinks back (%.1f m off the rise point)" % _flat(e.pos, w))
	# she leaves
	var k0: int = C.stats_kills
	var kd := killed.size()
	var dr := drops.size()
	var rc := receded.size()
	await _place(0, 90)
	await _ticks(2)
	t.ok(_flat(P.pos, c) > 60.0, "she is past PAGE_LEAVE")
	t.ok(not C.enemies.has(e) and GD.phase_of(id) == "idle" and GD.foe_of(id) == null and not GD.is_active(),
		"she left the arena → it receded")
	t.ok(C.stats_kills == k0 and killed.size() == kd and drops.size() == dr, "receding: not a kill, no drop")
	t.ok(receded.size() == rc + 1 and receded[receded.size() - 1].quiet == false, "guardian:recede (not quiet)")
	await _place(0, 0)
	var e2: Foe = GD.wake(id, _at(7, 5))
	t.ok(e2 != null and e2 != e and e2.hp == e2.max_hp and int(e2.max_hp) == int(WEB_HP[id]), "waking again: full hp")
	GD.recede(e2, true)
	await _ticks(2)


# ---- its own moves -------------------------------------------------------------------------------------------------

func _moves() -> void:
	var id := "pg_earth"
	if not C.TYPES.has("golem"):
		return
	await _place(0, 0)
	var e: Foe = GD.wake(id, _at(9, 6))
	if e == null:
		t.fail("pg_earth wakes for the moves")
		return
	e.cd = 999.0
	var t0: float = C.time
	var beam_t := -1.0
	var shot_t := -1.0
	var seen := {}
	var shot = null
	for i in 1400:
		await t.physics_frame
		if e.dead:
			break
		e.cd = maxf(e.cd, 99.0)
		var now: float = C.time - t0
		if beam_t < 0.0:
			for b in C.beams.list:
				if b.get("caster") == e:
					beam_t = now
		for p in C.shots:
			if p.owner == e and is_equal_approx(float(p.size), 0.42):
				if shot_t < 0.0:
					shot_t = now
					shot = p
				seen[p.id] = true
		if shot_t >= 0.0 and now - shot_t > 1.2:
			break
	print("  guardian moves: beam at %.2f s, first volley bolt at %.2f s, %d bolts" % [beam_t, shot_t, seen.size()])
	t.ok(beam_t >= 3.85 and beam_t <= 4.2, "the beam: 2.5 s after it rises + 1.4 s wind-up (got %.2f s)" % beam_t)
	t.ok(shot_t >= 6.8 and shot_t <= 8.7, "the volley: first at 6 s (after the beam's recover) + 0.8 s wind-up (got %.2f s)" % shot_t)
	if shot != null:
		t.ok(str(shot.el) == "earth" and float(shot.damage) == 8.0 and is_equal_approx(float(shot.speed), 10.0)
			and is_equal_approx(float(shot.turn), 0.35), "volley bolts: its element, 8 dmg, 10 m/s, turn 0.35")
	t.eq(seen.size(), 3, "three bolts")
	GD.recede(e, true)
	await _ticks(2)


# ---- won ----------------------------------------------------------------------------------------------------------

func _won() -> void:
	if not C.TYPES.has("paper") or not C.TYPES.has("golem"):
		return
	await _place(0, 0)
	var e: Foe = GD.wake("pg_wind", _at(7, 5))
	var w0 := won.size()
	C.kill(e, "test")
	t.eq(won.size() - w0, 1, "a kill → guardian:won")
	if won.size() > w0:
		var ev: Dictionary = won[won.size() - 1]
		t.ok(ev.id == "pg_wind" and ev.el == "wind" and ev.pos is Vector3 and ev.enemy == e, "guardian:won {id, el, pos}")
	t.ok(GD.phase_of("pg_wind") == "idle" and not GD.ring_lit("pg_wind") and not GD.is_active(), "won: the ring goes dark")
	await _wait(1.8)
	t.eq(won.size() - w0, 1, "guardian:won only once")
	var e2: Foe = GD.wake("pg_earth", _at(7, 5))
	C.kill(e2, "test", {"silent": true})
	await _wait(1.0)
	t.eq(won.size() - w0, 1, "a silent kill: not yet")
	await _wait(0.7)
	t.eq(won.size() - w0, 2, "a silent kill → guardian:won after 1.5 s")
	await _ticks(2)


# ---- delay, clear ---------------------------------------------------------------------------------------------------

func _delay_and_clear() -> void:
	if not C.TYPES.has("paper") or not C.TYPES.has("golem"):
		return
	await _place(0, 0)
	var n0 := risen.size()
	var r = GD.wake("pg_wind", _at(7, 5), 1.0)
	t.ok(r == null and GD.phase_of("pg_wind") == "waking" and GD.ring_lit("pg_wind") and GD.is_active(),
		"wake with a delay: the circle blooms and the motes gather first")
	await _wait(0.5)
	t.eq(risen.size() - n0, 0, "not risen at 0.5 s")
	await _wait(0.6)
	t.eq(risen.size() - n0, 1, "risen after 1.0 s")
	t.ok(GD.foe_of("pg_wind") != null and GD.phase_of("pg_wind") == "fight", "fight")
	var e2: Foe = GD.wake("pg_earth", _at(-8, 6))
	t.ok(e2 != null and GD.ring_lit("pg_wind") and GD.ring_lit("pg_earth") and GD.ring_count() >= 2, "two arenas, two rings lit")
	var e1: Foe = GD.foe_of("pg_wind")
	GD.clear()
	await _ticks(2)
	t.ok(not C.enemies.has(e1) and not C.enemies.has(e2) and GD.foe_of("pg_wind") == null and GD.foe_of("pg_earth") == null,
		"clear(): no guardians left")
	t.ok(GD.ring_count() == 0 and C.world.get_node_or_null("guardian_rings") == null, "clear(): no ring nodes")
	t.ok(not GD.is_active() and Engine.time_scale == 1.0, "clear(): idle, time at 1")
