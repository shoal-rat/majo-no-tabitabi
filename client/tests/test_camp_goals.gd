extends RefCounted
## Camps that are about something (systems/combat/goals.gd): each goal is played on open ground: what helps, what does not,
## who comes, how it ends, what it pays, and the quiet afterwards. Then the save, and the places of the camps it adds.

const Props := preload("res://systems/combat/goal_props.gd")

var t
var g
var C
var P
var W
var E          # elements
var Enc        # encounters
var Go         # goals
var sv
var base := Vector3.ZERO
var done: Array = []
var steps := 0


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	P = g.sys("player")
	W = g.sys("world")
	E = g.sys("elements")
	sv = g.sys("save")
	Enc = C.encounters
	Go = C.goals
	var before := [g.mode, C.camps_enabled, C.story_calm, g.params.has("god"), P.pos, C.force_armed]
	g.mode = "play"
	C.camps_enabled = false
	C.force_armed = true
	C.story_calm = false
	g.params["nohitstop"] = true
	var fn := func(ev): done.append(ev)
	var fs := func(_ev): steps += 1
	g.on("camp:goal", fn)
	g.on("camp:step", fs)
	base = Vector3(1240.0, C.land_at(1240.0, -120.0), -120.0)
	P.teleport(base)
	await W.settle(base)
	await _ticks(20)
	_data()
	await _burn()
	await _free()
	await _cub()
	await _steal()
	await _hold()
	await _silence()
	await _topple()
	await _calm()
	await _quiet()
	_save()
	await _places()
	g.off("camp:goal", fn)
	g.off("camp:step", fs)
	C.clear()
	_strike()
	Enc.load_state({})
	g.params.erase("god")
	if before[3]:
		g.params["god"] = true
	g.params.erase("nohitstop")
	g.mode = before[0]
	C.camps_enabled = before[1]
	C.story_calm = before[2]
	C.force_armed = before[5]
	P.teleport(before[4])
	await W.settle(before[4])


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _secs(s: float) -> void:
	var until: float = C.time + s
	while C.time < until:
		await t.physics_frame


## Our own camps go again.
func _strike() -> void:
	for i in range(Enc.camps.size() - 1, -1, -1):
		var id := str(Enc.camps[i].id)
		if id.begins_with("test_"):
			Enc.camps.remove_at(i)
			Go.rows.erase(id)


## A camp of our own on the open moor with goal `row`; her place is 9 m south of its middle.
func _camp(row: Dictionary, kinds: Array, r := 11.0) -> Dictionary:
	C.clear()
	E.clear()
	done.clear()
	steps = 0
	g.params["god"] = true
	var id := "test_" + str(row.goal)
	Enc.state.goals.erase(id)
	Enc.state.cleared.erase(id)
	_strike()
	Go.rows[id] = row
	var c: Dictionary = Enc.make_group({"id": id, "x": base.x, "z": base.z, "r": r, "kinds": kinds, "respawn": 200.0, "plain": true})
	Enc.camps.append(c)
	P.teleport(base + Vector3(0, 0.1, r + 7.0))
	P.vel = Vector3.ZERO
	P.hp = P.max_hp
	P.guarding = false
	Enc.spawn_camp(c)
	for e: Foe in c.alive:
		_still(e)
	await _ticks(4)
	return Go.set_of(id)


func _still(e: Foe) -> void:
	e.data["trick_t"] = 999.0
	e.cd = 999.0
	for k in ["cd", "big_cd", "swoop_cd"]:
		if e.data.has(k):
			e.data[k] = 999.0


func _cast(el: String, at: Vector3, damage := 14.0, power := 1.0, o := {}) -> void:
	var info := {"team": "player", "source": "player", "damage": damage, "quiet": true}
	info.merge(o, true)
	E.apply(el, at, 1.1, power, info)


## What she could do here: the nearest hotspot with this prompt.
func _hot(prompt: String):
	var found = null
	var near := 6.0
	for it in g.sys("interact").list:
		if str(it.get("prompt")) != g.t(prompt) or it.has("enabled") and not it.enabled.call():
			continue
		var at = it.pos.call() if it.pos is Callable else it.pos
		if at is Vector3 and at.distance_to(P.pos) <= near:
			near = at.distance_to(P.pos)
			found = it
	return found


func _data() -> void:
	for id in Go.rows.keys():
		if str(id).begins_with("test_"):
			Go.rows.erase(id)
	var ids := {}
	for c in Enc.camps:
		ids[c.id] = c
	t.ok(Go.rows.size() == 21, "twenty-one camps are about something")
	var kinds := {}
	for id in Go.rows:
		var row: Dictionary = Go.rows[id]
		kinds[row.goal] = true
		t.ok(ids.has(id), "the goal's camp exists: " + id)
		t.ok(Go.COL.has(row.goal) and float(row.pay) >= 25.0 and float(row.pay) <= 60.0, id + ": pays 25 to 60")
		for k in ["combat.goal.", "combat.goal.tip.", "combat.goal.won."]:
			t.ok(g._text.has(k + str(row.goal)), "its text is there: " + k + str(row.goal))
		for w in row.get("waves", []):
			t.ok(C.TYPES.has(w[1]), id + ": a wave of real foes")
	t.ok(kinds.size() == 8, "of eight kinds")


func _burn() -> void:
	var S := await _camp({"goal": "burn", "pay": 25, "hatch": "paper"}, [["paper", 2]])
	t.ok(S.props.size() == 3 and S.need == 3, "burn: three nests stand")
	var free := true
	for q in S.props:
		free = free and absf(g.sys("world").terrain_top_at(q.at.x, q.at.z) - q.at.y) < 0.05 and C.is_water(q.at.x, q.at.z) == false
	t.ok(free, "burn: on dry ground")
	var ln: Dictionary = Go.line()
	t.ok(ln.get("text", "") == g.t("combat.goal.burn") and ln.need == 3 and ln.have == 0, "burn: the HUD says what to do")
	var q: Dictionary = S.props[0]
	_cast("water", q.at + Vector3.UP * 0.5)
	_cast("fire", q.at + Vector3.UP * 0.5)
	await _ticks(2)
	t.ok(q.burn_t < 0.0, "burn: a wet nest does not catch at once")
	_cast("fire", q.at + Vector3.UP * 0.5)
	await _ticks(2)
	t.ok(q.burn_t >= 0.0 and q.fire != null, "burn: dry, it does, and the flames are its own")
	await _secs(2.8)
	t.ok(q.done and S.have == 1 and steps == 1 and q.fire == null, "burn: one of three is ash")
	var c: Dictionary = S.camp
	C.kill(c.alive[0])
	await _secs(1.8)
	var n := 0
	for e in c.alive:
		n += int(not e.dead)
	t.ok(n == 2, "burn: a nest that stands sends one page after the fallen one")
	var had: int = sv.item_count("stardust")
	for k in [1, 2]:
		_cast("fire", S.props[k].at + Vector3.UP * 0.5)
	await _secs(2.9)
	t.ok(S.won and done.size() == 1 and done[0].goal == "burn" and done[0].pay == 25, "burn: all three burnt, the goal is met")
	t.ok(sv.item_count("stardust") == had + 25, "burn: and paid, once")
	await _secs(5.5)
	t.ok(c.alive.is_empty() or c.alive.all(func(e): return e.dead), "burn: the pages have given up")
	t.ok(Go.line().is_empty(), "burn: the line is gone")
	E.destruction.note_burn(S.x, S.z, 3.0, 1.0)
	S.t = 28.0
	await _secs(3.6)
	t.ok(not E.destruction.burns.any(func(b): return Vector2(b.x - S.x, b.z - S.z).length() < S.r), "burn: half a minute later the meadow is green again")
	# all of them at once: the place is not beaten before the last page has come
	S = await _camp({"goal": "burn", "pay": 25, "hatch": "paper"}, [["paper", 2]])
	c = S.camp
	for e in c.alive.duplicate():
		C.kill(e)
	await _secs(0.8)
	t.ok(Go.owes(c.id) and c.spawned and not Enc.state.cleared.has(c.id), "burn: both down, but a nest has one more")
	await _secs(1.4)
	t.ok(c.alive.size() == 1 and not Go.owes(c.id), "burn: here it is")
	for e in c.alive.duplicate():
		C.kill(e)
	await _secs(0.8)
	t.ok(not c.spawned and Enc.state.cleared.has(c.id) and not S.won, "burn: they are beaten, the nests can still be burnt")
	Enc.state.cleared.erase(c.id)


func _free() -> void:
	var S := await _camp({"goal": "free", "pay": 35, "held": ["fox", "sheep"]}, [["blob", 1]])
	t.ok(S.props.size() == 2 and S.props[0].pet != null, "free: two cages, somebody in them")
	var q: Dictionary = S.props[0]
	P.teleport(q.at + (q.node.global_basis.z as Vector3) * 1.7 + Vector3.UP * 0.2)
	await _ticks(20)
	var it = _hot("combat.goal.do.free")
	t.ok(it != null, "free: there is something to do at the lock")
	if it != null:
		it.on_interact.call()
		await _secs(0.8)
		t.ok(not Go.work.is_empty() and Go.line().k > 0.2, "free: her hands are busy, the HUD shows how far")
		P.hp -= 5.0
		await _ticks(3)
		t.ok(Go.work.is_empty() and not q.done, "free: a blow breaks it off")
		_hot("combat.goal.do.free").on_interact.call()
		await _secs(2.4)
		t.ok(q.done and S.have == 1, "free: left in peace she opens it")
	var q2: Dictionary = S.props[1]
	var lock: Vector3 = q2.lock.global_position
	_cast("sun", lock)
	await _ticks(2)
	t.ok(not q2.done, "free: a plain bolt does not break a lock")
	_cast("ice", lock)
	await _ticks(2)
	_cast("sun", lock)
	await _ticks(2)
	t.ok(q2.done and S.won, "free: a frozen lock shatters at the next hit")
	await _secs(2.0)
	var pet = q2.pet
	t.ok(pet != null and pet.global_position.distance_to(q2.at) > 3.0, "free: and the prisoner runs")
	await _secs(6.0)
	t.ok(q2.pet == null, "free: until it is out of sight")


func _cub() -> void:
	var S := await _camp({"goal": "cub", "pay": 35, "held": ["cub"]}, [["wolf", 3]])
	var c: Dictionary = S.camp
	for i in 6:
		_cast("earth", S.props[0].lock.global_position, 20.0)
		await _ticks(2)
	t.ok(S.won, "cub: stone breaks the lock too")
	var her: float = P.hp
	g.params.erase("god")
	await _secs(6.5)
	t.ok(c.alive.all(func(e): return e.dead), "cub: the pack goes home with it")
	t.ok(P.hp >= her - 0.5, "cub: and bites nobody on the way")
	g.params["god"] = true
	# half way through the lock she flies off, and the place is cleared away behind her
	S = await _camp({"goal": "free", "pay": 35, "held": ["cub", "hare"]}, [["wolf", 1]])
	var cage: Dictionary = S.props[0]
	P.teleport(cage.at + Vector3(0, 0.2, 1.6))
	await _ticks(4)
	Go._begin_work(S, cage.at, 3.0, func(): Go._unlock(S, cage))
	await _ticks(2)
	t.ok(not Go.work.is_empty(), "cub: she is at the lock")
	Enc.despawn_group(S.camp)
	Go._close(S)
	await _ticks(2)
	t.ok(Go.work.is_empty() and not cage.done, "cub: the set goes, and her hands are free")
	t.eq(_locks(), 0, "free: no prompt hangs in the air where the cages were")
	S = await _camp({"goal": "free", "pay": 35, "held": ["cub", "hare"]}, [["wolf", 1]])
	t.eq(_locks(), 2, "free: when she comes back there is one prompt a lock")


func _locks() -> int:
	return g.sys("interact").list.filter(func(it): return str(it.get("prompt")) == g.t("combat.goal.do.free") and it.pos.distance_to(base) < 30.0).size()


func _steal() -> void:
	var told: Array = []
	var fn := func(ev): told.append(ev.id)
	g.on("combat:campCleared", fn)
	var S := await _camp({"goal": "steal", "pay": 28}, [["antiquarian", 1], ["antiquarian_guard", 1]])
	var q: Dictionary = S.props[0]
	P.teleport(q.at + Vector3(1.3, 0.2, 0.9))
	await _ticks(10)
	var it = _hot("combat.goal.do.steal")
	t.ok(it != null, "steal: the crate can be taken")
	if it != null:
		it.on_interact.call()
		await _secs(1.4)
	t.ok(S.won and done.size() == 1 and done[0].how == "unseen" and done[0].pay == 42, "steal: nobody the wiser, half as much again")
	t.ok(S.camp.alive.size() == 2 and not S.camp.alive[0].data.has("quits"), "steal: and nobody runs, they have not noticed")
	for e in S.camp.alive.duplicate():
		C.kill(e)
	await _secs(0.8)
	g.off("combat:campCleared", fn)
	t.ok(told == ["test_steal"], "steal: the camp counts as settled, once")
	S = await _camp({"goal": "steal", "pay": 28}, [["antiquarian", 1]])
	CombatGuild.expose(S.camp.alive[0])
	Go._take(S, S.props[0])
	t.ok(done.size() == 1 and done[0].how == "" and done[0].pay == 28, "steal: under their eyes it is worth what it is worth")


func _hold() -> void:
	var S := await _camp({"goal": "hold", "pay": 42, "waves": [[0.2, "wisp", 1], [0.6, "wisp", 2]]}, [["blob", 1]])
	t.ok(S.props.size() == 5, "hold: five stones round a ring")
	await _secs(1.0)
	t.ok(S.charge == 0.0, "hold: nothing happens while she stands outside")
	P.teleport(S.mid + Vector3.UP * 0.2)
	await _secs(5.4)
	t.ok(int(S.charge / Go.HOLD_SEC * 5.0) == 1 and S.wave == 1 and S.camp.alive.size() == 2, "hold: the first stone is lit and the first wave is here")
	t.ok(S.props[0].rune.visible and not S.props[1].rune.visible, "hold: its sign glows, the next one's does not yet")
	var lit: Vector3 = S.props[0].at - S.mid
	var rays: float = S.mat.get_shader_parameter("turn")
	t.ok(absf(angle_difference(rays, atan2(lit.x, lit.z))) < 0.05, "hold: the first ray points at the first stone")
	P.teleport(S.mid + Vector3(0, 0.2, 9.0))
	await _secs(6.0)
	t.ok(is_equal_approx(S.charge, Go.HOLD_SEC / 5.0), "hold: outside it sinks, but a lit stone stays lit")
	P.teleport(S.mid + Vector3.UP * 0.2)
	for i in 40:
		if S.won:
			break
		await _secs(0.5)
		for e in S.camp.alive:
			_still(e)
	t.ok(S.won and S.wave == 2 and S.props.all(func(x): return x.rune.visible), "hold: held to the end, all five signs glow")
	var hurt := true
	for e in S.camp.alive:
		hurt = hurt and (e.dead or e.hp < e.max_hp or e.pos.distance_to(S.mid) > 14.0)
	t.ok(hurt, "hold: and it throws them all down")


func _silence() -> void:
	var S := await _camp({"goal": "silence", "pay": 30, "calls": 1}, [["moth", 2]])
	t.ok(S.props.size() == 3, "silence: three bells")
	var q: Dictionary = S.props[0]
	var at: Vector3 = q.hang - Vector3(0, 0.45, 0)
	t.ok(at.y - q.at.y > 4.5, "silence: they hang high")
	_cast("sun", at, 12.0)
	await _ticks(2)
	t.ok(not q.done and q.hp < 40.0 and absf(q.speed) > 1.0, "silence: one hit makes it swing")
	_cast("earth", at, 24.0)
	await _ticks(2)
	t.ok(q.done, "silence: a stone brings it down")
	await _secs(1.4)
	t.ok(q.bell.global_position.y - C.land_at(q.hang.x, q.hang.z) < 0.6, "silence: it lies in the grass")
	C.kill(S.camp.alive[0])
	await _secs(1.8)
	t.ok(S.camp.alive.filter(func(e): return not e.dead).size() == 2, "silence: the next bell calls another moth, and at once")
	for k in [1, 2]:
		_cast("thunder", S.props[k].hang - Vector3(0, 0.45, 0), 30.0)
		await _ticks(2)
	t.ok(S.won, "silence: all three down, it is quiet")
	await _secs(1.6)
	t.ok(S.props.all(func(q): return q.bell.global_position.y - C.land_at(q.hang.x, q.hang.z) < 0.6), "silence: the last one falls too")


func _topple() -> void:
	var S := await _camp({"goal": "topple", "pay": 48}, [["golem", 1]])
	t.ok(S.props.size() == 3, "topple: three old columns")
	var q: Dictionary = S.props[0]
	var gm: Foe = S.camp.alive[0]
	gm.persistent = true
	gm.pos = q.at + Vector3(0, 0, 4.2)
	gm.pos.y = C.land_at(gm.pos.x, gm.pos.z)
	gm.home = gm.pos
	gm.freeze(6.0) if gm.has_method("freeze") else gm.stun(6.0)
	P.teleport(q.at + Vector3(0, 0.3, -5.0))
	await _ticks(3)
	var hp: float = gm.hp
	_cast("water", q.at + Vector3.UP * 1.5, 10.0)
	await _ticks(2)
	t.ok(not q.done and q.hp < 70.0, "topple: every blow counts")
	_cast("earth", q.at + Vector3.UP * 1.5, 46.0, 2.0, {"heavy": true, "dir": Vector3(0.1, 0, 1)})
	await _ticks(2)
	t.ok(q.done and q.dir.z > 0.9, "topple: it goes the way she pushed")
	t.ok(gm.hp == hp, "topple: a shadow first")
	await _secs(1.2)
	t.ok(gm.hp <= hp - 0.55 * gm.max_hp, "topple: 60 % of a golem's life")
	t.ok(gm.stun_t > 0.0 or gm.dead, "topple: and it is down")
	t.ok(S.get("struck", false), "topple: noted")
	C.kill(gm)
	await _secs(0.4)
	t.ok(S.won and done.size() == 1 and done[0].how == "", "topple: the golem falls, the goal is met")
	# she turns away in the middle of it: the golem is gone, not beaten
	S = await _camp({"goal": "topple", "pay": 48}, [["golem", 1]])
	await _secs(0.3)
	var had: int = sv.item_count("stardust")
	Enc.despawn_group(S.camp)
	await _secs(0.5)
	t.ok(not S.won and done.is_empty() and sv.item_count("stardust") == had, "topple: she leaves, and nothing is won by that")
	Enc.spawn_camp(S.camp)
	_still(S.camp.alive[0])
	await _secs(0.3)
	C.kill(S.camp.alive[0])
	await _secs(0.4)
	t.ok(S.won and done.size() == 1 and done[0].how == "beaten", "topple: back again, she beats it without a column")
	# she can be under it herself
	S = await _camp({"goal": "topple", "pay": 48}, [["golem", 1]])
	g.params.erase("god")
	q = S.props[1]
	gm = S.camp.alive[0]
	gm.pos = q.at + Vector3(-7.0, 0, 0)       # a golem on her side would draw the column to itself
	gm.pos.y = C.land_at(gm.pos.x, gm.pos.z)
	P.teleport(q.at + Vector3(2.5, 0.2, 0))
	P.iframes = 0.0
	await _ticks(2)
	var her: float = P.hp
	Go._column_hit(S, q, "earth", 3.0, {"damage": 200.0, "heavy": true, "dir": Vector3(1, 0, 0)})
	await _secs(1.25)
	t.ok(P.hp < her, "topple: it falls on her as well")
	g.params["god"] = true
	P.hp = P.max_hp


func _calm() -> void:
	var S := await _camp({"goal": "calm", "pay": 48, "herd": "deer"}, [["froststag", 2]])
	t.ok(S.props.size() == 3 and not S.props[0].coals.visible, "calm: three cold braziers")
	_cast("fire", S.props[0].at + Vector3.UP * 0.8)
	await _ticks(2)
	t.ok(S.props[0].done and S.have == 1, "calm: fire lights one")
	_cast("water", S.props[0].at + Vector3.UP * 0.8)
	await _ticks(2)
	t.ok(not S.props[0].done and S.have == 0, "calm: water puts it out again")
	for q in S.props:
		_cast("fire", q.at + Vector3.UP * 0.8)
	await _ticks(2)
	t.ok(S.won and S.props.all(func(q): return q.coals.visible), "calm: three fires")
	await _ticks(4)
	t.ok(S.camp.alive.all(func(e): return e.dead), "calm: the stags are themselves again")


## The mark of a camp on her map.
func _pin(c: Dictionary) -> Dictionary:
	for m in g.sys("wilds").markers():
		if is_equal_approx(m.x, float(c.x)) and is_equal_approx(m.z, float(c.z)):
			return m
	return {}


## Afterwards: nobody comes back, the fire burns, a cup of tea, half the pay the second time.
func _quiet() -> void:
	var S := await _camp({"goal": "burn", "pay": 30, "herd": "rabbit", "then": {"goal": "free", "pay": 40, "held": ["fox"]}}, [["paper", 1]])
	P.teleport(base + Vector3(0, 0.2, 14.0))
	await _secs(0.7)
	t.ok(_pin(S.camp).get("icon") == "flag", "after: a camp she has come near is on her map")
	Go._win(S)
	await _secs(4.0)
	t.ok(S.after and Go.resting(S.id), "after: the place is at rest")
	t.ok(_pin(S.camp).get("icon") == "fire", "after: her map knows the fire")
	t.ok(S.hearth.fire != null and S.hearth.fire.is_visible_in_tree(), "after: a fire burns")
	P.teleport(S.hearth.at + Vector3(1.5, 0.2, 0.0))
	await _ticks(20)
	var F = g.sys("campfire")
	var sv = g.sys("save")
	var kept := [sv.started, sv.disabled]
	sv.disabled = true
	sv.started = true          # nobody sits down before there is a journey
	t.ok(_hot("campfire.do.sit") != null and F.spots.any(func(s): return s.id == S.id), "after: she can sit down at it")
	sv.started = kept[0]
	sv.disabled = kept[1]
	F.cstate().erase("cup")
	P.hp = P.max_hp * 0.3
	t.ok(F.cup() and P.hp > P.max_hp * 0.6, "after: a cup of tea helps")
	P.hp = P.max_hp * 0.3
	t.ok(not F.cup() and P.hp < P.max_hp * 0.31, "after: the second has to boil first")
	P.hp = P.max_hp
	await _secs(4.0)
	C.camps_enabled = true
	var c: Dictionary = S.camp
	Enc.state.cleared.erase(c.id)
	await _secs(1.2)
	t.ok(not c.spawned, "after: nobody moves in")
	for q in Go.list():
		if q.id == c.id:
			t.ok(q.quiet and q.left > 4000.0 and q.goal == "burn", "after: a map can say so")
	# she goes and comes back: the set stands as she left it
	Go.clear()
	await _secs(0.8)
	S = Go.set_of(c.id)
	t.ok(not S.is_empty() and S.after and S.won and S.props.all(func(q): return q.done), "after: still there when she returns")
	Enc.state.goals[c.id].t = Enc.now() - Go.rest - 5.0
	P.teleport(base + Vector3(0, 0.2, 76.0))
	await _secs(1.4)
	t.ok(c.spawned and not Go.set_of(c.id).is_empty() and not Go.set_of(c.id).won, "after: three days on somebody has moved in again")
	t.ok(Go.set_of(c.id).goal == "free" and Go.goal_of(c.id) == "free", "after: and the trouble is another one")
	C.camps_enabled = false
	done.clear()
	Go._win(Go.set_of(c.id))
	t.ok(done.size() == 1 and done[0].pay == 20 and Enc.state.goals[c.id].n == 2, "after: the second time so soon pays half")
	t.ok(Go.goal_of(c.id) == "free", "after: while it is quiet it stays what she made of it")
	Enc.state.goals[c.id].t = Enc.now() - Go.rest - 5.0
	t.ok(Go.goal_of(c.id) == "burn", "after: the third time it is the first trouble again")


func _save() -> void:
	var d: Dictionary = C.save_state()
	t.ok(d.has("goals") and d.goals.has("test_burn"), "save: what she has done is kept")
	Enc.load_state({"cleared": {"moor_pages": 3.0}, "seen": {"wolf": true}})
	t.ok(Enc.state.goals.is_empty() and Enc.state.seen.has("wolf") and not Go.resting("moor_pages"), "save: an older save has none, and nothing breaks")
	Enc.load_state(d)
	t.ok(Enc.state.goals.has("test_burn"), "save: and it comes back")


## Every goal camp, with the goal it has first and the one it comes back with: open, dry, level ground, all its things in
## the clear and everybody on his feet.
func _places() -> void:
	C.clear()
	Enc.load_state({})
	g.params["god"] = true
	for id in ["west_ring", "west_fold", "west_nests", "coast_cut"]:
		t.ok(Enc.camps.any(func(x): return x.id == id and Enc.spot_ok(x.x, x.z)), id + ": a place where foes may stand")
	var treed := false
	for id in Go.rows:
		if str(id).begins_with("test_"):
			continue
		var c: Dictionary = {}
		for x in Enc.camps:
			if x.id == id:
				c = x
		t.ok(not c.is_empty(), "place: " + id)
		if c.is_empty():
			continue
		var at := Vector3(c.x, C.land_at(c.x, c.z), c.z)
		P.teleport(at + Vector3(0, 0.5, 26.0))
		await W.settle(at)
		for i in 60:
			if W.ground_ready(at.x, at.z):
				break
			await _ticks(3)
		for turn in 2 if Go.rows[id].has("then") else 1:
			Enc.state.goals[id] = {"t": Enc.now() - Go.rest - 9.0, "n": turn}
			Enc.spawn_camp(c)
			var S: Dictionary = Go.set_of(id)
			var bad := PackedStringArray()
			for q in S.props:
				if C.is_water(q.at.x, q.at.z) or Enc.slope_at(q.at.x, q.at.z) > 0.5:
					bad.append("thing %d" % q.n)
				for tr in S.trees:
					if Vector2(tr.pos.x - q.at.x, tr.pos.z - q.at.z).length() < q.r + 0.3:
						bad.append("thing %d in a tree" % q.n)
				if W.off(S.loose, q.at.x, q.at.z) < q.r:
					bad.append("thing %d in a wall, a fence or a bush" % q.n)
			if not S.hearth.is_empty() and W.off(S.loose, S.hearth.at.x, S.hearth.at.z) < 1.2:
				bad.append("hearth in a wall, a fence or a bush")
			for e in c.alive:
				if not W.fit(e.pos, e.radius, e.height) or C.is_water(e.pos.x, e.pos.z):
					bad.append(e.type)
			if S.goal == "hold":
				if S.hearth.is_empty() or Vector2(S.hearth.at.x - S.mid.x, S.hearth.at.z - S.mid.z).length() < Go.RING_R + 0.8:
					bad.append("hearth in the ring")
				if W.off(S.loose, S.mid.x, S.mid.z) < Go.RING_R or Go._air(S, S.mid) < Go.RING_R:
					bad.append("something stands in the ring")
				for k in 7:                    # room to stand all over the ring
					var a := k * TAU / 6.0
					var p: Vector3 = S.mid + Vector3(sin(a), 0, cos(a)) * (2.6 if k < 6 else 0.0)
					p.y = C.land_at(p.x, p.z)
					if not W.fit(p, 0.4, 1.7) or C.is_water(p.x, p.z) or Enc.slope_at(p.x, p.z) > 0.5:
						bad.append("ring %d" % k)
			t.ok(S.goal == (Go.rows[id].then.goal if turn else Go.rows[id].goal) and S.props.size() >= 1 and bad.is_empty(),
				"%s, %s: everything stands well %s" % [id, S.goal, ", ".join(bad)])
			if S.goal == "burn" and S.trees.size() > 1 and not treed:
				treed = true
				await _trees_too(S)
			C.clear()
	t.ok(treed, "burn: there are nests among trees")
	Enc.load_state({})


## The fire may have gone up a tree: it goes out with the last nest, and a black crown gets its colours back.
func _trees_too(S: Dictionary) -> void:
	var cr = g.sys("craft")
	t.ok(cr.char_tree(S.trees[0].pos), "burn: one is burnt black")
	E._tree_ignite(S.trees[1], 1.0)
	await _ticks(2)
	var r = E._tree_r.get(E._tree_key(S.trees[1].pos))
	t.ok(r != null and E.st(r, "burning") > 0.0, "burn: another is on fire")
	Go._win(S)
	t.ok(r != null and E.st(r, "burning") <= 0.0, "burn: it goes out with the last nest")
	S.t = 5.0
	await _secs(9.5)
	t.ok(not cr.trees.wrecks.has(S.trees[0].id), "burn: and the black one is green again")
