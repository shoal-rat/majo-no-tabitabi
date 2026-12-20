extends RefCounted
## Combat round 2, rogues and guild: the web numbers and brains of src/combat/rogues.js and antiquarians.js hold.
##   rogues  hp / speed / poise / sight / drops; a bandit mage aggroes and her bolts land; her guard blocks and
##           reflects them; the raider's broom (wind, stagger, heavy knock him off; he lands, fights on foot, remounts);
##           the thief's grab (22 % of 100 stardust), flight, a hit shaking 30 % loose, the catch (+15)
##   guild   tools/acceptance/guild-logic.mjs L28-42 1:1 (cast 22 m vs 4 m, outfit + height gate, traps [0, 10], calm,
##           leash), every asset on disk, no costume / broom leaks into a pooled body (guild-play L53-58)
## Runs in the baked world: offsets from her spawn point, brains called by hand where the web test does.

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
	await _ticks(3)
	await _caster_fight()
	await _guard_vs_bolts()
	await _raider()
	await _thief()
	await _guild_logic()
	await _guild_leak()
	C.clear()
	P.hp = P.max_hp
	g.params.erase("god")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _at(x: float, z: float) -> Vector3:
	return Vector3(base.x + x, NAN, base.z + z)


func _place(x: float, z: float, yaw := 0.0) -> void:
	I.sim_release_all()
	var px := base.x + x
	var pz := base.z + z
	P.teleport(Vector3(px, P.ground_y_at(px, pz, base.y + 60.0), pz))
	P.vel = Vector3.ZERO
	P.yaw = yaw
	P.guarding = false
	await _ticks(3)
	P.set("invuln", 0.0)


func _spawn(type: String, at: Vector3, o := {}) -> Foe:
	var e: Foe = C.spawn(type, at, o)
	t.ok(e != null, "spawned " + type)
	return e


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---- numbers ---------------------------------------------------------------------------------------------------------

func _numbers() -> void:
	# [hp, speed, poise, sight, stagger_t]
	var want := {"caster": [440, 3.8, 175, 22, 1.3], "raider": [640, 3.6, 130, 30, 1.3], "thief": [64, 4.4, 22, 0, -1.0]}
	for k in want:
		var d: Dictionary = C.TYPES.get(k, {})
		t.eq(int(d.get("hp", -1)), want[k][0], k + " hp")
		t.eq(float(d.get("speed", -1)), want[k][1], k + " speed")
		t.eq(int(d.get("poise", -1)), want[k][2], k + " poise")
		t.eq(int(d.get("sight", -1)), want[k][3], k + " sight")
		t.eq(float(d.get("stagger_t", -1.0)), want[k][4], k + " stagger_t")
		t.eq(d.get("humanoid"), true, k + " is a humanoid")
	var R: Dictionary = C.TYPES.get("raider", {})
	t.ok(R.get("fly") == true and float(R.get("hover", 0)) == 1.2, "raider flies, hover 1.2")
	t.eq(R.get("cfg", {}).get("range"), [7.0, 12.0], "raider on foot keeps 7–12 m")
	t.eq(C.TYPES.get("caster", {}).get("drops"), {"stardust": [5, 8], "heart": 0.4}, "caster drops")
	t.eq(C.TYPES.get("thief", {}).get("rally"), false, "the thief never rallies")
	# [hp, toss damage, speed]
	var gw := {"antiquarian": [95, 10, 3.25], "antiquarian_guard": [125, 12, 3.45], "antiquarian_lead": [175, 15, 3.35]}
	for k in gw:
		var d: Dictionary = C.TYPES.get(k, {})
		t.eq(int(d.get("hp", -1)), gw[k][0], k + " hp")
		t.eq(int(d.get("toss_damage", -1)), gw[k][1], k + " toss damage")
		t.eq(float(d.get("speed", -1)), gw[k][2], k + " speed")
		t.ok(d.get("faction") == "antiquarian" and d.get("disguise") == true and float(d.get("sight", 0)) == 10.2
			and int(d.get("poise", 0)) == 30, k + " guild disguise, sight 10.2, poise 30")
	# every def asset exists as a file
	for k in ["caster", "raider", "thief", "antiquarian", "antiquarian_guard", "antiquarian_lead"]:
		var a := str(C.TYPES.get(k, {}).get("asset", ""))
		t.ok(ResourceLoader.exists("res://assets/web/models/chars/%s.glb" % a), "%s body %s on disk" % [k, a])


# ---- the bandit mage ---------------------------------------------------------------------------------------------------

func _caster_fight() -> void:
	await _place(0, 20, PI)
	var e := _spawn("caster", _at(0, 10), {"element": "ice"})
	if e == null:
		return
	t.eq(e.max_hp, 440.0, "caster spawns with 440 hp")
	t.eq(e.poise_max, 175.0, "caster poise 175")
	t.eq(e.data.get("el"), "ice", "opts.element names her element")
	var parts: Array = e.parts.get("costume", {}).get("caster", [])
	t.ok(CombatRogues.rig(e) == null or (parts.size() == 4 and parts.all(func(p): return p.visible)),
		"cloak, hat, scarf and wand on the mage (%d parts)" % parts.size())
	if CombatRogues.rig(e) and parts.size() == 4:
		var w = parts.back()
		var other := CombatRogues.wear(e, "raider", CombatRogues.LOOKS.raider)
		t.ok(other.back() == w and w.visible, "a pooled body keeps one attachment across costumes")
		CombatRogues.strip(e)
		t.ok(not w.visible, "stripping a disguise hides its wand too")
		CombatRogues.wear(e, "caster", CombatRogues.LOOKS.caster)
		t.ok(w.visible and CombatRogues.rig(e).pose._held[0] == w, "the visible wand still owns the right grip")
	var auto: Foe = C.spawn("caster", _at(30, 10), {})
	t.ok(auto != null and CombatRogues.MAGE_ELS[(auto.id * 5) % 6] == auto.data.get("el"), "an unnamed mage takes MAGE_ELS[id·5 mod 6]")
	if auto:
		C.despawn(auto)
	g.params.erase("god")
	P.hp = P.max_hp
	var hp0: float = P.hp
	for i in 60 * 8:
		await t.physics_frame
		if P.hp < hp0:
			break
	t.ok(e.aggro, "the mage sees her at 10 m (sight 22)")
	t.ok(P.hp < hp0, "the bandit mage's bolts land on her (%.0f → %.0f)" % [hp0, P.hp])
	P.hp = P.max_hp
	g.params["god"] = true
	C.clear()


func _guard_vs_bolts() -> void:
	await _place(0, 20, PI)
	var e := _spawn("caster", _at(0, 10), {"aggro": true, "element": "fire"})
	if e == null:
		return
	g.params.erase("god")
	P.hp = P.max_hp
	var res := {"block": 0, "reflect": 0}
	var cb := func(ev):
		if ev is Dictionary and res.has(ev.get("result")):
			res[ev.result] += 1
	g.on("spell:clash", cb)
	# a raised guard facing the mage blocks her bolts (she takes ×0.2)
	P.yaw = PI
	P.guarding = true
	for i in 60 * 8:
		await t.physics_frame
		P.yaw = PI
		if res.block > 0:
			break
	t.ok(res.block > 0, "her guard blocks the bandit's bolts")
	P.guarding = false
	await _ticks(2)
	# raised just as a bolt arrives (≤ 0.25 s): it flies back at the mage
	var hp_e := e.hp
	for i in 60 * 10:
		await t.physics_frame
		P.yaw = PI
		if res.reflect > 0:
			break
		if P.guarding and C.guard_age() > 0.35:
			P.guarding = false
		elif not P.guarding:
			for s in C.shots:
				if s.alive and s.team == "enemy" and s.owner == e and _flat(s.pos, P.pos) < 3.8 and s.pos.z < P.pos.z:
					P.guarding = true
					break
	P.guarding = false
	t.ok(res.reflect > 0, "a guard raised as the bolt comes in reflects it")
	for i in 90:
		await t.physics_frame
		if e.hp < hp_e:
			break
	t.ok(e.hp < hp_e or e.dead, "the reflected bolt hits the mage (%.0f → %.0f)" % [hp_e, e.hp])
	g.off("spell:clash", cb)
	P.hp = P.max_hp
	g.params["god"] = true
	C.clear()


# ---- the broom raider --------------------------------------------------------------------------------------------------

func _raider() -> void:
	await _place(0, 20, PI)
	var e := _spawn("raider", _at(0, 10))
	if e == null:
		return
	t.eq(e.max_hp, 640.0, "raider spawns with 640 hp")
	t.eq(e.poise_max, 130.0, "raider poise 130")
	t.ok(e.data.get("mounted") == true and e.fly, "a raider spawns on his broom")
	t.ok(e.data.get("el") == "wind" or e.data.get("el") == "thunder", "a raider's element is wind or thunder")
	var b = e.parts.get("rogue_broom")
	t.ok(CombatRogues.rig(e) == null or (b is Node3D and b.visible), "his broom shows")
	g.params.erase("god")
	P.hp = P.max_hp
	var hp0: float = P.hp
	var high := 0.0
	for i in 60 * 10:
		await t.physics_frame
		high = maxf(high, e.pos.y - C.ground_at(e.pos.x, e.pos.z, e.pos.y + 0.5))
		if P.hp < hp0 and i > 120:
			break
	t.ok(e.aggro, "the raider sees her (sight 30)")
	t.ok(P.hp < hp0, "his bolts / swoop land on her (%.0f → %.0f)" % [hp0, P.hp])
	t.ok(high > 3.0, "he circles above a walker (%.1f m up)" % high)
	P.hp = P.max_hp
	g.params["god"] = true
	var knocked := [0]
	var cb := func(_ev): knocked[0] += 1
	g.on("enemy:knocked", cb)
	# wind knocks him off the broom: stunned 2.2 s, open 3.5 s
	C.hit(e, {"amount": 5.0, "element": "wind", "source": P})
	t.ok(e.data.mounted == false and e.data.down == 1 and not e.fly, "a wind hit throws him off the broom")
	t.ok(e.stun_t > 2.1 and e.exposed_t > 3.4, "stunned 2.2 s, open 3.5 s (%.2f, %.2f)" % [e.stun_t, e.exposed_t])
	t.eq(knocked[0], 1, "enemy:knocked")
	t.ok(CombatRogues.rig(e) == null or not e.parts.get("rogue_broom").visible, "the broom is gone")
	for i in 60 * 6:
		await t.physics_frame
		if e.dead or e.data.down == 2:
			break
	t.eq(e.data.get("down"), 2, "he lands and fights on foot")
	t.ok(float(e.data.get("remount_t", 0)) > 0.0 and float(e.data.get("remount_t", 0)) <= 11.0, "the broom comes back within 8–11 s")
	e.data.remount_t = 0.01
	for i in 60 * 3:
		await t.physics_frame
		if e.data.mounted:
			break
	t.ok(e.data.mounted == true and e.data.down == 0 and e.fly, "he calls his broom back")
	# a stagger throws him off too
	g.emit("enemy:stagger", {"enemy": e, "interrupted": false})
	t.ok(e.data.mounted == false and e.data.down == 1, "a stagger knocks him off")
	await _ticks(2)
	e.stun_t = 0.0
	for i in 60 * 4:
		await t.physics_frame
		if e.data.down == 2:
			break
	e.data.remount_t = 0.01
	for i in 60 * 3:
		await t.physics_frame
		if e.data.mounted:
			break
	t.ok(e.data.mounted == true, "back on the broom")
	# a heavy blow of any element too; fire alone does not
	C.hit(e, {"amount": 5.0, "element": "fire", "source": P})
	t.ok(e.data.mounted == true, "a light fire hit leaves him seated")
	C.hit(e, {"amount": 5.0, "element": "fire", "heavy": true, "source": P})
	t.ok(e.data.mounted == false, "a heavy hit knocks him off")
	t.eq(knocked[0], 3, "three knock-offs")
	g.off("enemy:knocked", cb)
	C.clear()


# ---- the stardust thief ------------------------------------------------------------------------------------------------

func _fake_inventory(items: Dictionary):
	var s := GDScript.new()
	s.source_code = "extends Node\nvar items := {}\nfunc item_count(id: String) -> int:\n\treturn int(items.get(id, 0))\n" + \
		"func add_item(id: String, n: int = 1) -> int:\n\titems[id] = maxi(0, int(items.get(id, 0)) + n)\n\treturn items[id]\n"
	s.reload()
	var n = Node.new()
	n.set_script(s)
	n.set("items", items.duplicate())
	g._systems["inventory"] = n
	return n


func _thief() -> void:
	var inv = _fake_inventory({"stardust": 100})
	await _place(0, 20, PI)
	var evs := []
	var cb := func(ev): evs.append(ev)
	g.on("enemy:thief", cb)
	var drops := [0]
	var dcb := func(_ev): drops[0] += 1
	g.on("combat:drop", dcb)
	# she faces −z; the thief comes from behind
	var e := _spawn("thief", _at(0, 24))
	if e == null:
		g._systems.erase("inventory")
		inv.free()
		return
	t.eq(e.max_hp, 64.0, "thief spawns with 64 hp")
	t.eq(e.poise_max, 22.0, "thief poise 22")
	t.ok(e.persistent and e.data.state == "sneak" and not e.fly, "she sneaks up on foot")
	for i in 60 * 4:
		await t.physics_frame
		if e.data.state != "sneak":
			break
	t.eq(e.data.state, "grabbed", "she reaches her and grabs")
	t.eq(int(inv.items.get("stardust", -1)), 78, "she lifts 22 % of 100 stardust")
	t.eq(int(e.data.loot), 22, "22 in her purse")
	for i in 60:
		await t.physics_frame
		if evs.size() > 0:
			break
	t.ok(evs.size() > 0 and evs[0].get("state") == "flee" and evs[0].get("enemy") == e, "enemy:thief {state: flee} 0.6 s after the grab")
	t.ok(e.data.mounted == true and e.fly, "she flees on a broom")
	var d0 := _flat(e.pos, P.pos)
	await _ticks(90)
	var d1 := _flat(e.pos, P.pos)
	t.ok(d1 > d0 + 12.0, "and gets away (%.1f → %.1f m in 1.5 s)" % [d0, d1])
	# a hit shakes ceil(22 × 0.3) = 7 loose; wind throws her off the broom
	C.hit(e, {"amount": 5.0, "element": "wind", "source": P})
	t.eq(int(inv.items.stardust), 85, "a hit shakes 7 stardust loose")
	t.eq(int(e.data.loot), 15, "15 left in the purse")
	t.ok(e.data.state == "down" and e.data.mounted == false, "wind knocks her off the broom")
	# brought down: 30 % of 15 (5) on the blow, then the purse (10) + 15
	C.hit(e, {"amount": 200.0, "element": "fire", "source": P})
	t.ok(e.dead, "caught")
	t.eq(int(inv.items.stardust), 115, "the purse comes back with 15 more (100 → 115)")
	await _ticks(2)
	t.eq(drops[0], 0, "no loot drop on a catch")
	g.off("enemy:thief", cb)
	g.off("combat:drop", dcb)
	g._systems.erase("inventory")
	inv.free()
	C.clear()


# ---- the guild: web guild-logic.mjs L28-42 ------------------------------------------------------------------------------

## Put her at the merchant's spot + (x, y, z) (y > 0: in the air), straight away (the web test moves G.player.pos).
func _her(o: Vector3, x: float, y: float, z: float) -> void:
	var px := o.x + x
	var pz := o.z + z
	if y > 0.0:
		P.teleport(Vector3(px, o.y + y, pz), false)
	else:
		P.teleport(Vector3(px, P.ground_y_at(px, pz, o.y + 30.0), pz))
	P.vel = Vector3.ZERO
	P.set("invuln", 0.0)
	P.set("iframes", 0.0)


func _think(e: Foe) -> void:
	e.def.think.call(e, 0.1)


func _shown(e: Foe) -> int:
	var n := 0
	var reg = e.parts.get("costume")
	if reg is Dictionary:
		for k in reg:
			for p in reg[k]:
				if is_instance_valid(p) and p.visible:
					n += 1
	for k in ["rogue_broom", "hat"]:
		var p = e.parts.get(k)
		if is_instance_valid(p) and p.visible:
			n += 1
	return n


func _guild_logic() -> void:
	C.clear()
	await _place(0, 20, PI)
	var wr = P.get("wardrobe")
	var outfit0: String = wr.outfit if wr else ""
	if wr:
		wr.outfit = "apprentice"
	var revealed := [0]
	var resolved := []
	var on_rev := func(_ev): revealed[0] += 1
	var on_trap := func(ev): resolved.append(float(ev.hit))
	g.on("encounter:revealed", on_rev)
	g.on("encounter:trapResolved", on_trap)
	var a := _spawn("antiquarian", _at(0, 6))
	if a == null:
		return
	await _ticks(1)
	g.params.erase("god")
	P.hp = P.max_hp
	# from here on no frame passes: the brain and the timers are stepped by hand, as the web test does
	var o: Vector3 = a.pos
	_her(o, 4, 0, 0)
	_think(a)
	t.ok(not a.data.revealed, "apprentice robe 4 m away: still a merchant")
	t.ok(not a.aggro, "a disguised merchant is not hostile")
	g.emit("spell:cast", {"caster": "player", "spell": "wind", "form": "small", "pos": o + Vector3(22, 0, 0), "dir": Vector3(0, 0, 1), "team": "player"})
	t.ok(not a.data.revealed, "a cast 22 m away does not give her away")
	g.emit("spell:cast", {"caster": P, "spell": "wind", "form": "small", "pos": o + Vector3(4, 0, 0), "dir": Vector3(0, 0, 1), "team": "player"})
	t.ok(a.data.revealed and a.aggro, "a cast 4 m away reveals the merchant")
	t.eq(revealed[0], 1, "encounter:revealed once")
	var parts: Array = a.data.costume
	t.ok(CombatRogues.rig(a) == null or (parts.size() == 2 and parts.all(func(p): return p.visible)), "the guild's cloak and scarf on")
	# b on a's (pooled) body: a's costume does not show
	var body = a.node
	C.despawn(a)
	var b := _spawn("antiquarian", Vector3(o.x, NAN, o.z))
	if b == null:
		return
	t.ok(b.node == body, "b wears a's pooled body")
	t.eq(_shown(b), 0, "a's revealed costume is hidden on b")
	t.ok(not b.data.revealed, "b starts disguised")
	if wr:
		wr.outfit = "elaina"
	_her(o, 4, 5, 0)
	_think(b)
	t.ok(not b.data.revealed, "elaina's robe 5 m above: the 2.8 m height gate")
	_her(o, 4, 0, 0)
	_think(b)
	t.ok(b.data.revealed and b.aggro, "elaina's robe within 10.2 m reveals")
	b.data.cooldown = 0.0
	_think(b)
	_her(o, 4, 0, 4)
	C._update_timers(1.0)
	t.eq(resolved, [0.0], "a trap she stepped out of misses")
	_her(o, 4, 0, 0)
	b.data.cooldown = 0.0
	_think(b)
	C._update_timers(1.0)
	t.eq(resolved.size(), 2, "second trap resolved")
	t.eq(resolved[1] if resolved.size() > 1 else -1.0, 10.0, "a trap she stands in hits for 10")
	b.data.cooldown = 0.0
	_think(b)
	C.calm = true
	_think(b)
	C._update_timers(1.0)
	t.eq(resolved.size(), 2, "calm stops a trap in the air")
	t.ok(not b.aggro, "calm stands the merchant down")
	C.calm = false
	_her(o, 4, 0, 0)
	_think(b)
	t.ok(b.aggro, "approached again, a revealed merchant resumes")
	_her(o, 100, 0, 0)
	_think(b)
	t.ok(not b.aggro, "100 m away: the 18 m leash drops aggro")
	g.off("encounter:revealed", on_rev)
	g.off("encounter:trapResolved", on_trap)
	if wr:
		wr.outfit = outfit0
	P.hp = P.max_hp
	g.params["god"] = true
	C.clear()


## guild-play L53-58: a body that streams out and back in never carries a costume into the fresh encounter; and the
## rogues and the guild share two rigs (char_town_a, char_villager_b): no hat, cloak or broom crosses over.
func _guild_leak() -> void:
	C.clear()
	await _place(0, 12, PI)
	var r := _spawn("raider", _at(0, 8))
	if r == null:
		return
	await _ticks(2)
	var body = r.node
	t.ok(_shown(r) > 0, "the raider wears his look")
	C.despawn(r)
	var lead := _spawn("antiquarian_lead", _at(0, 8))
	t.ok(lead.node == body, "the guild lead takes the raider's pooled body")
	t.eq(_shown(lead), 0, "no raider hat, cloak or broom on a disguised merchant")
	t.ok(lead.actor != null, "the rig is back on the body")
	await _ticks(1)
	g.emit("spell:cast", {"caster": "player", "spell": "fire", "form": "small", "pos": lead.pos, "dir": Vector3(0, 0, 1), "team": "player"})
	t.ok(lead.data.revealed, "a cast at the lead reveals him")
	var on := _shown(lead)
	t.ok(CombatRogues.rig(lead) == null or on == 3, "the lead wears cloak, banded hat and scarf (%d parts)" % on)
	await _ticks(2)
	C.despawn(lead)
	var again := _spawn("antiquarian_lead", _at(0, 8))
	t.ok(again.node == body, "streamed back in on the same pooled body")
	t.ok(not again.data.revealed and _shown(again) == 0, "the previous reveal did not leak into the pooled actor")
	C.despawn(again)
	var th := _spawn("thief", _at(0, 30))
	var mer := _spawn("antiquarian", _at(6, 8))
	t.ok(th != null and mer != null and _shown(mer) == 0, "a merchant next to a thief stays plain")
	C.clear()
