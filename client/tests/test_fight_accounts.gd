extends RefCounted
## What a fight owes her and whom it counts (systems/combat, systems/spells): the thief's purse, a spell that never left her
## hand, an element that was stolen, foes that are born or called in the middle of it, and a raider on foot.

var t
var g
var C
var P
var S
var E
var base := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	P = g.sys("player")
	S = g.sys("spells")
	E = C.encounters
	var before := [g.mode, C.camps_enabled, C.story_calm, P.pos, S.selected]
	g.mode = "play"
	C.camps_enabled = false
	C.story_calm = false
	g.params["god"] = true
	g.params["nohitstop"] = true
	S.learn_all()
	base = Vector3(1240.0, C.land_at(1240.0, -120.0), -120.0)      # open grass
	P.teleport(base)
	await g.sys("world").settle(base)
	await _ticks(4)
	await _purse()
	await _cut_spells()
	await _beam()
	await _stolen()
	await _halves()
	await _called()
	await _on_foot()
	C.clear()
	g.sys("input").sim_release_all()
	g.mode = before[0]
	C.camps_enabled = before[1]
	C.story_calm = before[2]
	g.params.erase("god")
	g.params.erase("nohitstop")
	P.teleport(before[3])
	S.selected = before[4]


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _at(x: float, z: float) -> Vector3:
	return Vector3(base.x + x, NAN, base.z + z)


## A foe that does nothing by itself.
func _still(e: Foe) -> Foe:
	for k in ["trick_t", "cd", "big_cd", "swoop_cd", "ccd"]:
		e.data[k] = 999.0
	e.cd = 999.0
	return e


# ---- the pickpocket ------------------------------------------------------------------------------------------------------

func _dust() -> int:
	return CombatRogues.item_count("stardust")


func _purse() -> void:
	CombatRogues.add_item("stardust", 100 - _dust())
	CombatRogues.add_item("dango", 1 - CombatRogues.item_count("dango"))
	var e: Foe = C.spawn("thief", _at(0, 10))
	CombatRogues._grab(e)
	t.eq([_dust(), int(e.data.loot)], [78, 22], "the thief has 22 of her 100")
	C.kill(e, "water")                                       # foe.gd: deep water washes ground foes away
	t.eq(_dust(), 115, "a thief who falls into deep water leaves the purse, as one who is caught")
	CombatRogues.add_item("stardust", -_dust())
	e = C.spawn("thief", _at(0, 10))
	CombatRogues._grab(e)
	t.eq(CombatRogues.item_count("dango"), 0, "a poor purse costs her the dango")
	C.kill(e, "water")
	t.eq([_dust(), CombatRogues.item_count("dango")], [15, 2], "and it comes back with one more")
	CombatRogues.add_item("stardust", 100 - _dust())
	e = C.spawn("thief", _at(0, 10))
	CombatRogues._grab(e)
	C.story_calm = true
	for i in 90:
		await t.physics_frame
		if e.dead:
			break
	C.story_calm = false
	t.ok(e.dead, "the story sends the thief away")
	t.eq(_dust(), 100, "but not with the purse")
	t.ok(g.has_text("combat.thief.let_go"), "and says so")
	CombatRogues.add_item("dango", -CombatRogues.item_count("dango"))
	C.clear()
	await _ticks(2)


# ---- what a spell costs --------------------------------------------------------------------------------------------------

## A talk opens between the gesture and the spell.
func _cut_spells() -> void:
	S._cd.clear()
	P.mana = P.max_mana
	S.gauge = 1.0
	for q: Array in [["fire", "big"], ["kinkan", "small"]]:
		P.mana = P.max_mana
		var h = S.try_cast(q[0], q[1])
		t.ok(h is Dictionary and h.get("pending", false), "%s is in the gesture" % q[0])
		g.mode = "cutscene"
		for i in 120:
			await t.physics_frame
			if S._pending.is_empty():
				break
		g.mode = "play"
		t.ok(P.mana >= P.max_mana - 0.01, "%s swallowed by a talk costs no mana (%.1f of %.1f)" % [q[0], P.mana, P.max_mana])
		t.ok(S.cooldown(q[0], q[1]) == 0.0 and S.gauge == 1.0, "nor its cooldown, nor the gauge")
	# a gust that was hers for nothing (systems/knots, the return wind)
	S.free_gust = true
	S.try_cast("wind", "big")
	t.ok(not S.free_gust and not S._pending.is_empty(), "the free gust is in the gesture")
	g.mode = "cutscene"
	for i in 120:
		await t.physics_frame
		if S._pending.is_empty():
			break
	g.mode = "play"
	t.ok(S.free_gust, "cut off, it is still hers")
	S.free_gust = false


func _lit() -> bool:
	var inp = g.sys("input")
	inp.sim_release_all()
	S._cd.clear()
	P.mana = P.max_mana
	await _ticks(3)
	S.select("sun")
	inp.sim_down("cast")
	for i in 60 * 4:
		await t.physics_frame
		if S.beaming:
			return true
	return false


## The beam is paid by the second; where the bill is not presented it goes out.
func _beam() -> void:
	t.ok(await _lit(), "the sun beam burns")
	g.sys("craft").rewind.mode = "aim"
	await _ticks(2)
	t.ok(not S.beaming, "the back-light in her hand puts it out")
	g.sys("craft").rewind.mode = "off"
	t.ok(await _lit(), "it burns again")
	var was: String = P.state
	P.state = "climb"
	S._physics_process(1.0 / 60.0)
	P.state = was
	t.ok(not S.beaming, "and so does a wall she climbs")
	g.sys("input").sim_release_all()
	S._cd.clear()
	await _ticks(2)


## Crowfeather has her fire: a narrow dodge does not bring it back, it only readies what she still has.
func _stolen() -> void:
	S.select("fire")
	S.hold_back("fire", 14.0)
	P.mana = 10.0
	CombatPacing.reward(C, base + Vector3(3, 0, 0), 5.0)
	t.ok(S.cooldown("fire") > 13.0 and S.cooldown("fire", "big") > 13.0, "a stolen element stays stolen (%.1f s)" % S.cooldown("fire"))
	S.select("wind")
	S._cd["wind:small"] = S.time + 5.0
	CombatPacing.reward(C, base + Vector3(3, 0, 0), 5.0)
	t.ok(S.cooldown("wind") == 0.0, "the narrow dodge readies the element in her hand")
	S.give_back("fire")
	t.ok(S.cooldown("fire") == 0.0, "till it is given back")
	P.mana = P.max_mana


# ---- born and called in the middle of it ---------------------------------------------------------------------------------

func _camp(id: String, kinds: Array) -> Dictionary:
	var c: Dictionary = E.make_group({"id": id, "x": base.x, "z": base.z + 12.0, "r": 6.0, "kinds": kinds, "respawn": 200.0, "plain": true})
	E.spawn_group(c, kinds)
	c.spawned = true
	for e: Foe in c.alive:
		_still(e)
	return c


func _split(e: Foe) -> void:
	C.damage(e, e.max_hp * 0.4, {"element": "wind", "source": P})


func _halves() -> void:
	C.clear()
	var c := _camp("test_blob", [["blob", 1]])
	_split(c.alive[0])
	E._prune(c)
	t.eq(c.alive.size(), 2, "a split blob leaves two in the camp")
	E.despawn_group(c)
	t.eq(C.enemies.size(), 0, "and they go when the camp does")
	# a wave ends with the halves
	var ended := [false]
	(func(): ended[0] = await C.spawn_wave([["blob", 1]], base + Vector3(0, 0, 10), {"stagger": 0.0})).call()
	await _ticks(2)
	var e: Foe = C.enemies[0]
	_split(e)
	await _ticks(2)
	t.ok(e.dead and C.enemies.size() == 2 and not ended[0], "a wave is not over while the halves stand")
	for h: Foe in C.enemies.duplicate():
		C.kill(h, "hit")
	await _ticks(2)
	t.ok(ended[0], "it is when they are down")
	# Fran's trial: phantoms like the one they came from, swept up at the end
	C.trials.members.clear()
	e = C.spawn("blob", _at(0, 10))
	e.no_drop = true
	e.phantom = true
	C.trials.members.append(e)
	_split(e)
	t.ok(C.trials.members.size() == 3 and C.enemies.all(func(q: Foe) -> bool: return q.no_drop and q.phantom), "the halves of a phantom are phantoms")
	C.trials._cleanup()
	t.eq(C.enemies.size(), 0, "none stays behind in the ring")
	C.clear()
	await _ticks(2)


func _called() -> void:
	var c := _camp("test_pack", [["wolf", 1]])
	var e: Foe = c.alive[0]
	e.data["pack_leader"] = true
	C.damage(e, e.max_hp * 0.6, {"element": "earth", "source": P})
	t.eq(c.alive.size(), 3, "the wolves a leader calls belong to the camp")
	E.despawn_group(c)
	t.eq(C.enemies.size(), 0, "and leave with it")
	C.clear()
	await _ticks(2)


# ---- the raider ----------------------------------------------------------------------------------------------------------

func _on_foot() -> void:
	var e: Foe = _still(C.spawn("raider", _at(0, 10), {"element": "wind"}))
	e.aggro = true
	await _ticks(2)
	CombatRogues._swoop_go(e)
	t.eq(e.rush(), "swoop", "he swoops")
	C.hit(e, {"amount": 5.0, "element": "wind", "source": P})
	t.ok(e.data.mounted == false and e.rush() == "" and float(e.data.swoop) == 0.0, "off the broom the swoop is over")
	var ctx := CombatRogues._ctx(e)
	t.ok(not ctx.alive.call(), "falling, he casts nothing")
	for i in 60 * 6:
		await t.physics_frame
		if e.data.down == 2:
			break
	t.eq(int(e.data.down), 2, "he is on his feet")
	t.ok(ctx.alive.call(), "and has his magic again")
	e.data.remount_t = 99.0
	e.data.cd = 0.0
	var before: int = C.shots.size()
	var most := before
	for i in 60 * 6:
		await t.physics_frame
		most = maxi(most, C.shots.size())
		if most > before:
			break
	t.ok(most > before, "his volley comes from the ground too")
	C.clear()
	await _ticks(2)
