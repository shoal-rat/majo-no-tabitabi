extends RefCounted
## Combat round 2, the journey population (web src/combat/encounters.js, spawner.js, trials.js) in the port:
##   numbers    spawn / despawn radii, affixes, trial rounds and ring = the converted web consts; mulberry32 = the web's
##   placement  spot_ok (NO_FOES, anchors, water); every camp centre and every ring point of the four guild camps is
##              valid ground (web guild-logic); the roadside sprinkle and the shore ring land on the web's spots
##   streaming  a camp spawns when she comes within 88 m, rests past 150 m, is cleared, respawns after its time
##   tiers      kinds on med, mobileKinds on phones / low; the guild camps likewise (pending until guild.gd has them)
##   elites     the 18 % camp roll over six affixes (seeded), leader camps, a named elite (hp, escorts, remembered)
##   gates      calm, camps_enabled, armed, first meetings, ambush / pickpocket gates
##   waves      spawn_wave → true when every member is down, false when combat clears it
##   trial      five rounds → clear with best / clears / reward; leaving the ring, abort, the 1 hp floor
##   save       save_state → wipe → load_state round-trips through JSON
## Runs in the baked world at her spawn (home, inside NO_FOES): test camps are moved to her, she stays.

const WEB_SPRINKLE := {
	"spr0": [1536.40, -112.68, "blob", "wisp", 199.575], "spr20": [114.59, -148.72, "blob", "wisp", 188.609],
	"spr41": [-1523.84, -409.74, "moth", "wisp", 198.329],
}
const WEB_SHORE := {
	"shore1": [1804.79, 130.94, "wisp"], "shore2": [1640.56, 140.50, "paper"], "shore3": [1542.20, 34.90, "wisp"],
	"shore4": [1565.99, -152.43, "wisp"], "shore5": [1713.47, -234.20, "blob"],
}

var t
var g
var C
var P
var E
var base := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	g.mode = "play"   # plain headless runs start no journey (save flow); combat only fights in play
	C = g.sys("combat")
	P = g.sys("player")
	t.ok(C != null and C.encounters != null, "combat system with encounters")
	if C == null or P == null:
		return
	E = C.encounters
	C.force_armed = true   # quests exist now: camps wait for quest "apprentice" (web armed()); the tests arm combat
	g.params["god"] = true
	g.params["nohitstop"] = "1"
	base = P.pos
	t.eq(g.mode, "play", "the game is in play mode")
	C.clear()
	_numbers()
	_placement()
	await _streaming()
	_tiers()
	await _elites()
	await _gates()
	await _waves()
	await _trial()
	_save()
	C.clear()
	E.load_state({})
	C.force_armed = false
	g.params.erase("god")
	g.params.erase("nohitstop")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _at(x: float, z: float) -> Vector3:
	return Vector3(base.x + x, NAN, base.z + z)


func _group(id: String, x: float, z: float) -> Dictionary:
	return E.make_group({"id": id, "x": base.x + x, "z": base.z + z, "r": 9.0, "kinds": [["paper", 2], ["blob", 1]],
		"mobileKinds": [["paper", 1]], "respawn": 200.0})


func _by_id(list: Array, id: String) -> Dictionary:
	for c in list:
		if c.id == id:
			return c
	return {}


# ---- numbers ---------------------------------------------------------------------------------------------------------

func _numbers() -> void:
	var de: Dictionary = g.data("combat.encounters", {})
	t.eq(CombatEncounters.SPAWN_R, float(de.get("SPAWN_R", -1)), "camps stream in at 88 m")
	t.eq(CombatEncounters.SPAWN_R_AIR, float(de.get("SPAWN_R_AIR", -1)), "120 m on the broom")
	t.eq(CombatEncounters.DESPAWN_R, float(de.get("DESPAWN_R", -1)), "and rest past 150 m")
	t.ok(CombatEncounters.RANDOM_AFFIX == de.get("RANDOM_AFFIX", []), "the six random camp affixes")
	var ds: Dictionary = g.data("combat.spawner", {})
	t.eq(CombatSpawner.MAX_ACTIVE, int(ds.get("MAX_ACTIVE", -1)), "24 foes at most")
	var dtr: Dictionary = g.data("combat.trials", {})
	t.eq(CombatTrials.RING_R, float(dtr.get("RING_R", -1)), "trial ring r 26")
	var rounds: Array = dtr.get("ROUNDS", [])
	var same := rounds.size() == CombatTrials.ROUNDS.size()
	if same:
		for i in rounds.size():
			var a: Array = CombatTrials.ROUNDS[i]
			var b: Array = rounds[i]
			same = same and a.size() == b.size()
			for k in mini(a.size(), b.size()):
				same = same and str(a[k][0]) == str(b[k][0]) and int(a[k][1]) == int(b[k][1])
	t.ok(same, "trial rounds = web ROUNDS")
	t.eq(E.camps.size(), 27, "23 camps of the web, 4 goal camps of our own")
	t.eq(E.elites.size(), 5, "5 named elites")
	var r = CombatEncounters.Rng.new(2207)
	var got := "%.9f %.9f %.9f" % [r.next(), r.next(), r.next()]
	t.eq(got, "0.402506802 0.161431329 0.462854309", "mulberry32(2207) = the web's")
	# (the web wrote whole minutes: a record of 1:03 read "1 minute" and could never be told from 1:58)
	t.eq(CombatTrials.fmt_time(30.04), "0:30.0", "a trial's time reads like a stopwatch")
	t.eq(CombatTrials.fmt_time(185.46), "3:05.5", "with tenths")
	t.eq(CombatTrials.fmt_time(185.96, false), "3:05", "the running clock drops them and never runs ahead")
	t.eq(CombatTrials.fmt_time(59.97), "1:00.0", "a carry goes into the minute")


# ---- placement -------------------------------------------------------------------------------------------------------

func _placement() -> void:
	t.ok(E.in_no_foes(2220.0, 50.0), "home is NO_FOES")
	t.ok(not E.spot_ok(base.x, base.z), "no foe at her door")
	t.ok(not E.spot_ok(180.0 + 20.0, -208.0), "nor within 35 m of a story anchor")
	t.ok(C.is_water(120.0, 400.0), "the 镜湖 lake is water")
	t.ok(not E.spot_ok(120.0, 400.0), "no foe on water")
	var bad_centres: Array = []
	for c in E.camps:
		if not E.spot_ok(float(c.x), float(c.z)):
			bad_centres.append(c.id)
	t.eq(bad_centres, [], "every camp centre is valid ground (web: none fails)")
	# web guild-logic: the four guild camps pass spotOk on every ring point (48 bearings, r 3..c.r step 0.5)
	var guild := 0
	for c in E.camps:
		if not str(c.id).begins_with("antique_"):
			continue
		guild += 1
		var bad := 0
		var first := ""
		for a in 48:
			var yaw := a * PI / 24.0
			var rr := 3.0
			while rr <= float(c.r):
				var x := float(c.x) + rr * cos(yaw)
				var z := float(c.z) + rr * sin(yaw)
				if not E.spot_ok(x, z):
					bad += 1
					if first == "":
						first = "%.1f,%.1f slope %.2f water %s" % [x, z, E.slope_at(x, z), C.is_water(x, z)]
				rr += 0.5
		t.eq(bad, 0, "%s: every spawn ring point is valid ground (first bad: %s)" % [c.id, first])
	t.eq(guild, 4, "four guild camps")
	# the roadside sprinkle and the shore ring: seeded, on the web's spots (density 1 = high tier)
	var q0: Dictionary = g.quality
	g.quality = {"name": "high", "flora_density": 1.0}
	var sp: Array = E.build_sprinkles()
	var sp2: Array = E.build_sprinkles()
	g.quality = q0
	t.eq(sp.size(), 42, "42 roadside spots (web)")
	var same := sp.size() == sp2.size()
	for i in mini(sp.size(), sp2.size()):
		same = same and sp[i].x == sp2[i].x and sp[i].z == sp2[i].z and sp[i].day == sp2[i].day
	t.ok(same, "the sprinkle is seeded (same spots every build)")
	for id in WEB_SPRINKLE:
		var w: Array = WEB_SPRINKLE[id]
		var s := _by_id(sp, id)
		t.ok(not s.is_empty() and absf(s.x - w[0]) < 0.05 and absf(s.z - w[1]) < 0.05 and s.day == w[2] and s.night == w[3]
			and absf(s.respawn - w[4]) < 0.01, "%s on the web's spot %s (got %s)" % [id, str(w), str([s.get("x"), s.get("z"), s.get("day"), s.get("night"), s.get("respawn")])])
	var ok_all := true
	for s in sp:
		ok_all = ok_all and E.spot_ok(s.x, s.z)
	t.ok(ok_all, "every roadside spot is valid ground")
	var sh: Array = E.build_shore()
	t.eq(sh.size(), 5, "5 shore spots (web: two fall in Fran's forest)")
	for id in WEB_SHORE:
		var w: Array = WEB_SHORE[id]
		var s := _by_id(sh, id)
		t.ok(not s.is_empty() and absf(s.x - w[0]) < 0.05 and absf(s.z - w[1]) < 0.05 and s.day == w[2],
			"%s on the web's spot %s" % [id, str(w)])


# ---- streaming -------------------------------------------------------------------------------------------------------

func _streaming() -> void:
	var c := _group("test_camp", 220.0, 0.0)
	E.camps.append(c)
	await _ticks(40)
	t.ok(not c.spawned, "a camp 220 m off stays empty")
	c.x = base.x + 60.0
	await _ticks(40)
	t.ok(c.spawned, "she came within 88 m: the camp is out")
	var mobile: bool = g.quality.get("mobile", false) or g.quality.get("name") == "low" or OS.has_feature("mobile")
	t.eq(c.alive.size(), 1 if mobile else 3, "camp roster for this tier")
	t.ok(c.alive.all(func(e): return e.roadside), "ordinary camp groups use patrol perception")
	var tagged := true
	for e in c.alive:
		tagged = tagged and is_same(e.camp, c) and is_same(e.encounter, c)
	t.ok(tagged, "its foes know their camp")
	t.ok(E.stats().camps.has("test_camp") and E.active, "stats list it")
	c.x = base.x + 160.0
	await _ticks(40)
	t.ok(not c.spawned and c.alive.is_empty(), "she left (> 150 m): the camp rests")
	t.ok(not E.state.cleared.has("test_camp"), "resting is not clearing")
	c.x = base.x + 120.0
	await _ticks(40)
	t.ok(not c.spawned, "between 88 and 150 m nothing new comes")
	c.x = base.x + 60.0
	await _ticks(40)
	t.ok(c.spawned, "back within 88 m: out again")
	for e in c.alive.duplicate():
		C.kill(e, "test")
	t.ok(c.alive.is_empty(), "the dead leave the camp at once (spawner.on_killed)")
	await _ticks(40)
	t.ok(not c.spawned, "beaten: the camp is down")
	var cl := float(E.state.cleared.get("test_camp", 0.0))
	t.ok(cl > 0.0 and absf(cl - E.now()) < 2.0, "its clear time is remembered")
	await _ticks(40)
	t.ok(not c.spawned, "no respawn before its 200 s")
	E.state.cleared["test_camp"] = E.now() - 201.0
	await _ticks(40)
	t.ok(c.spawned, "back after its respawn time")
	E.despawn_group(c)
	E.camps.erase(c)
	E.state.cleared.erase("test_camp")


# ---- tiers -------------------------------------------------------------------------------------------------------------

func _tiers() -> void:
	var q0: Dictionary = g.quality
	var c := _group("tier_camp", 50.0, 20.0)
	for q in [{"name": "med"}, {"name": "low", "mobile": true}, {"name": "low"}]:
		g.quality = q
		E.spawn_camp(c)
		t.eq(c.alive.size(), 3 if q.name == "med" else 1, "%s: %s" % [str(q), "kinds" if q.name == "med" else "mobileKinds"])
		E.despawn_group(c)
	# web guild-logic: the guild camps spawn kinds on med and mobileKinds on phones, plain (no elite), on dry land
	for gc in E.camps:
		if not str(gc.id).begins_with("antique_"):
			continue
		var missing := ""
		for list in [gc.kinds, gc.mobileKinds]:
			for k in list:
				if not C.TYPES.has(str(k[0])) and missing == "":
					missing = str(k[0])
		if missing != "":
			print("  pending: " + missing + " (" + str(gc.id) + ")")
			t.ok(true, "pending: " + missing)
			continue
		for q in [{"name": "med"}, {"name": "low", "mobile": true}]:
			g.quality = q
			E.spawn_camp(gc)
			var want := 0
			for k in (gc.kinds if q.name == "med" else gc.mobileKinds):
				want += int(k[1])
			t.eq(gc.alive.size(), want, "%s %s: tier count" % [gc.id, q.name])
			print("  guild %s %s: %d" % [gc.id, q.name, gc.alive.size()])
			var fine := true
			for e in gc.alive:
				fine = fine and not e.elite and not C.is_water(e.pos.x, e.pos.z)
			t.ok(fine, "%s: plain guild members on dry land" % gc.id)
			E.despawn_group(gc)
	g.quality = q0


# ---- elites -------------------------------------------------------------------------------------------------------------

func _elites() -> void:
	seed(4242)
	var n := 0
	var aff := {}
	var idx_ok := true
	for i in 5000:
		var r: Dictionary = E.roll_elite(4)
		if r.is_empty():
			continue
		n += 1
		aff[r.affix] = int(aff.get(r.affix, 0)) + 1
		idx_ok = idx_ok and r.i >= 0 and r.i < 4
	var k := n / 5000.0
	t.ok(absf(k - 0.18) < 0.015, "camp elite roll 18 %% (got %.3f)" % k)
	t.eq(aff.size(), 6, "all six random affixes come up")
	t.ok(idx_ok, "the elite is one of the camp")
	seed(99)
	var a1 := []
	for i in 40:
		a1.append(E.roll_elite(3))
	seed(99)
	var a2 := []
	for i in 40:
		a2.append(E.roll_elite(3))
	t.ok(a1 == a2, "seeded rolls repeat")
	# a leader camp: wilds_pack's first wolf is the pack elite
	var wp := _by_id(E.camps, "wilds_pack")
	E.spawn_camp(wp)
	t.eq(wp.alive.size(), 4, "wilds_pack: four wolves")
	if wp.alive.size() > 0:
		var w0 = wp.alive[0]
		t.ok(w0.elite and w0.affixes == ["pack"], "the first is its leader (affix pack)")
		t.ok(w0.data.get("pack_leader", false), "who howls and calls the pack (web data.leader)")
	E.despawn_group(wp)
	# a plain camp never rolls an elite
	var plain := _group("plain_camp", 50.0, -20.0)
	plain["plain"] = true
	var any_elite := false
	for i in 12:
		E.spawn_camp(plain)
		for e in plain.alive:
			any_elite = any_elite or e.elite
		E.despawn_group(plain)
	t.ok(not any_elite, "plain camps never roll an elite")
	# a named elite: greymane, wolf hp ×7 (foe_roles.json NAMED: he has a move of his own now, not twelve lives), three wolves with him, remembered once beaten
	var gm := _by_id(E.elites, "greymane")
	E.spawn_elite(gm)
	var boss = null
	var escorts := 0
	for e in gm.alive:
		if e.named == "greymane":
			boss = e
		else:
			escorts += 1
	t.ok(boss != null, "greymane is out")
	if boss == null:
		E.despawn_group(gm)
		return
	t.eq(boss.max_hp, roundf(240.0 * 7.0), "greymane hp ×7")
	t.ok(boss.elite and boss.affixes == ["pack", "frenzy"] and boss.data.get("pack_leader", false), "pack + frenzy, leads the pack")
	t.eq(escorts, 3, "three wolves with him")
	t.ok(gm.spawned and E.stats().elites.has("greymane"), "stats list him")
	var heard := []
	var fn := func(ev): heard.append(ev.id)
	g.on("combat:elite", fn)
	C.kill(boss, "test")
	g.off("combat:elite", fn)
	t.ok(float(E.state.elites.get("greymane", 0.0)) > 0.0, "beaten: remembered")
	t.eq(heard, ["greymane"], "combat:elite {id}")
	E.despawn_group(gm)
	var gx: float = gm.x
	var gz: float = gm.z
	gm.x = base.x + 40.0
	gm.z = base.z
	await _ticks(40)
	t.ok(not gm.spawned, "a beaten elite never comes back")
	gm.x = gx
	gm.z = gz
	E.state.elites.erase("greymane")


# ---- gates -------------------------------------------------------------------------------------------------------------

func _gates() -> void:
	var q = g.sys("quests")
	if q != null and q.has_method("is_done"):
		C.force_armed = false
		t.eq(E.armed(), bool(q.is_done("apprentice")), "armed follows quest apprentice (web G.quests)")
		C.force_armed = true
	t.ok(E.armed(), "force_armed: armed")
	C.story_calm = true
	await _ticks(2)
	t.ok(C.calm and E.stats().calm, "story_calm: calm")
	var c := _group("gate_camp", 50.0, 0.0)
	E.camps.append(c)
	await _ticks(40)
	t.ok(not c.spawned, "calm: nothing new spawns")
	C.story_calm = false
	C.camps_enabled = false
	await _ticks(40)
	t.ok(not C.calm and not c.spawned, "camps_enabled off: still nothing")
	C.camps_enabled = true
	await _ticks(40)
	t.ok(c.spawned, "both on: the camp comes")
	E.despawn_group(c)
	E.camps.erase(c)
	# first meetings
	E.state.seen.erase("paper")
	var met := []
	var fn := func(ev): met.append(ev.type)
	g.on("combat:firstMeet", fn)
	var e: Foe = C.spawn("paper", _at(0, 30))
	g.emit("enemy:aggro", {"enemy": e})
	g.emit("enemy:aggro", {"enemy": e})
	g.off("combat:firstMeet", fn)
	t.eq(met, ["paper"], "a first meeting is told once")
	t.ok(E.state.seen.get("paper", false), "and remembered")
	C.despawn(e)
	# ambush / pickpocket gates: on foot at home neither comes
	t.eq(E.force_ambush("bats"), null, "no air ambush on foot")
	t.eq(E.force_thief(), null, "no pickpocket at home")


# ---- waves -------------------------------------------------------------------------------------------------------------

func _wave_members() -> Array:
	return C.enemies.filter(func(x): return x.wave is Dictionary and not x.dead)


func _waves() -> void:
	var res := {"done": false, "v": null}
	var go := func():
		res.v = await C.spawn_wave(["paper", ["blob", 2]], _at(0, 16), {"stagger": 0.1})
		res.done = true
	go.call()
	await _ticks(30)
	var mem := _wave_members()
	t.eq(mem.size(), 3, "three foes in the ring (one now, two staggered)")
	var fine := true
	for e in mem:
		fine = fine and e.persistent and e.aggro and Vector2(e.pos.x - base.x, e.pos.z - base.z - 16.0).length() < 8.0
	t.ok(fine, "persistent, aggro, within the 7 m ring")
	t.ok(not res.done, "not over while they stand")
	if mem.size() == 3:
		C.kill(mem[0], "test")
		C.kill(mem[1], "test")
		await _ticks(2)
		t.ok(not res.done, "one still stands")
		C.kill(mem[2], "test")
		await _ticks(2)
	t.ok(res.done and res.v == true, "spawn_wave → true when every member is down")
	var res2 := {"done": false, "v": null}
	var go2 := func():
		res2.v = await C.spawn_wave(["wolf", ["paper", 3]], _at(0, 16), {"stagger": 0.5})
		res2.done = true
	go2.call()
	await _ticks(10)
	t.eq(_wave_members().size(), 1, "the first is out, three to come")
	C.clear()
	await _ticks(2)
	t.ok(res2.done and res2.v == false, "→ false when combat clears it")
	t.eq(C.spawner.waves.size(), 0, "no wave left")
	await _ticks(100)
	t.eq(_wave_members().size(), 0, "the staggered ones never come")
	var r3: bool = await C.spawn_wave([], _at(0, 16))
	t.ok(r3, "an empty wave is over at once")


# ---- the clearing trial ------------------------------------------------------------------------------------------------

func _start_trial(at: Vector3) -> Dictionary:
	var res := {"done": false, "v": {}}
	var go := func():
		res.v = await C.start_trial({"pos": at})
		res.done = true
	go.call()
	return res


func _trial() -> void:
	E.state.trials = {"best": 0.0, "clears": 0}
	var sp: Vector3 = C.trials.spot()
	t.ok(sp.distance_to(Vector3(2100.0 - 7.0, 0.0, -84.0 + 6.0)) < 0.01, "the ring sits 7 m W, 6 m S of franTrial")
	var ends := []
	var fe := func(ev): ends.append(ev)
	g.on("trial:end", fe)
	var res := _start_trial(Vector3(base.x, NAN, base.z + 12.0))
	t.ok(C.trials.active and C.trial != null, "the trial runs")
	t.eq(P.damage_floor, 1.0, "her damage floor is 1 hp")
	t.eq(P.hp, P.max_hp, "she starts whole")
	var hp_seen := {}
	var flags_ok := true
	var guard := 0
	while not res.done and guard < 60 * 40:
		guard += 1
		for e in C.trials.members.duplicate():
			if e.dead:
				continue
			var key := "%d:%s" % [C.trials.round_n, e.type]
			if not hp_seen.has(key):
				hp_seen[key] = e.max_hp
			flags_ok = flags_ok and e.phantom and e.no_drop and e.camp == null
			C.kill(e, "test")
		await t.physics_frame
	t.ok(res.done, "the trial finished")
	var v: Dictionary = res.v
	print("  trial: %s, phantom hp %s" % [str(v), str(hp_seen)])
	t.eq(v.get("result"), "clear", "five rounds beaten: clear")
	t.ok(bool(v.get("best", false)), "a first clear is a best")
	t.eq(int(v.get("clears", 0)), 1, "clears 1")
	t.eq(int(v.get("reward", 0)), 80, "first clear: 80 stardust")
	var time := float(v.get("time", 0.0))
	t.ok(time > 3.0 + 4.0 * 2.2, "it took the five rounds and their breathers (%.1f s)" % time)
	t.eq(float(E.state.trials.best), roundf(time * 10.0) / 10.0, "best time kept to 0.1 s")
	t.eq(int(E.state.trials.clears), 1, "clears recorded in the state")
	t.ok(flags_ok, "phantoms: no drops, no camp")
	t.eq(hp_seen.get("1:paper"), roundf(110.0 * 0.9), "round 1 pages at hp ×0.9")
	t.eq(hp_seen.get("2:wolf"), roundf(240.0 * 0.95), "round 2 wolves ×0.95")
	t.eq(hp_seen.get("4:froststag"), roundf(520.0 * 1.05), "round 4 frost stag ×1.05")
	t.eq(hp_seen.get("5:golem"), roundf(950.0 * 1.1), "round 5 stone guard ×1.1")
	for ty in ["caster", "raider"]:
		if not C.TYPES.has(ty):
			print("  pending: " + ty + " (trial rounds 3 / 5)")
	t.ok(P.damage_floor == null and C.trial == null and not C.trials.active, "floor given back, trial over")
	t.eq(ends.size(), 1, "one trial:end")
	if ends.size() > 0:
		t.eq(ends[0].result, "clear", "trial:end clear")
	# leaving the ring ends it
	var res2 := _start_trial(Vector3(base.x + 60.0, NAN, base.z))
	await _ticks(3)
	t.ok(res2.done and res2.v.get("result") == "left", "out of the ring (> 34 m): left")
	t.eq(int(E.state.trials.clears), 1, "and no clear")
	# abort
	var res3 := _start_trial(Vector3(base.x, NAN, base.z + 12.0))
	await _ticks(5)
	C.trials.abort()
	await _ticks(1)
	t.ok(res3.done and res3.v.get("result") == "left" and not C.trials.active, "abort ends it quietly")
	# her floor: at 1 hp Fran calls it 0.4 s later
	var res4 := _start_trial(Vector3(base.x, NAN, base.z + 12.0))
	await _ticks(3)
	P.hp = 1.0
	await _ticks(40)
	t.ok(res4.done and res4.v.get("result") == "fail", "at 1 hp the trial fails")
	t.ok(P.hp >= P.max_hp * 0.6, "and she gets 60 % back")
	g.off("trial:end", fe)
	t.eq(ends.size(), 3, "clear, left, fail told (abort is quiet)")
	P.hp = P.max_hp


# ---- save ----------------------------------------------------------------------------------------------------------------

func _save() -> void:
	E.state.cleared["moor_pages"] = 123.5
	E.state.elites["greymane"] = 77.0
	E.state.seen["wolf"] = true
	var best := float(E.state.trials.best)
	var d: Dictionary = C.save_state()
	var js := JSON.stringify(d)
	C.clear()
	E.load_state({})
	t.ok(E.state.cleared.is_empty() and E.state.elites.is_empty() and int(E.state.trials.clears) == 0, "wiped")
	C.load_state(JSON.parse_string(js))
	t.eq(float(E.state.cleared.get("moor_pages", 0.0)), 123.5, "cleared camps come back")
	t.eq(float(E.state.elites.get("greymane", 0.0)), 77.0, "beaten elites come back")
	t.eq(E.state.seen.get("wolf"), true, "first meetings come back")
	t.eq(int(E.state.trials.clears), 1, "trial clears come back")
	t.eq(float(E.state.trials.best), best, "the best time comes back")
	t.eq(JSON.stringify(C.save_state()), js, "save → load → save is stable")
