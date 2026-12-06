extends RefCounted
## Combat round 2, wildlife (web src/combat/wildlife.js): the world's animals hold the web numbers and rules.
##   kinds      the 12 kinds' shy / walk / run / flags; SPAWN_R 85, DESPAWN_R 115, CAP 22; every kind has its model
##   streaming  near a camps.json WILDLIFE spot its n animals come (on land, on the ground), far away they go, never more
##              than 22 alive; C.wildlife_enabled false spawns none; clear() takes every one back
##   brains     her cast (spell:cast {team: player}) sends a sheep off (its distance grows within 2 s); a cow ignores
##              scares but not her at its feet; a dog never shies from her and trots up to her
##   targets    never in C.enemies; nearest / within / ray_foe / lock never see them
## Runs in the baked world: she is teleported to the real spots.

var t
var g
var C
var P
var I
var W
var base := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	P = g.sys("player")
	I = g.sys("input")
	t.ok(C != null, "combat system registered")
	if C == null or P == null:
		return
	W = C.wildlife
	t.ok(W != null, "wildlife.gd loaded by combat")
	if W == null:
		return
	g.mode = "play"   # plain headless runs start no journey (save flow); combat updates only out of boot
	g.params["god"] = true
	C.story_calm = true   # no camp or ambush wakes round her while she visits the spots
	base = P.pos
	W.start()
	_numbers()
	_events()
	await _stream()
	await _scare_sheep()
	await _calm_cow()
	await _her_threat()
	await _never_targets()
	await _despawn()
	await _friendly_dog()
	await _cap()
	await _disabled()
	W.clear()
	C.clear()
	await _go(base.x, base.z)
	C.story_calm = false
	g.params.erase("god")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


## Game time (C.time) passes by sec.
func _wait(sec: float) -> void:
	var t0: float = C.time
	var guard := 0
	while C.time - t0 < sec and guard < int(sec * 120.0) + 30:
		await t.physics_frame
		guard += 1


func _go(x: float, z: float) -> void:
	I.sim_release_all()
	P.teleport(Vector3(x, C.land_at(x, z) + 2.0, z))
	P.vel = Vector3.ZERO
	await _ticks(3)
	P.set("invuln", 0.0)


func _spot(kind: String, x: float, z: float) -> Dictionary:
	for s in W.spots:
		if s.kind == kind and is_equal_approx(s.x, x) and is_equal_approx(s.z, z):
			return s
	t.fail("spot %s (%d, %d) in camps WILDLIFE" % [kind, x, z])
	return {}


func _xz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---- numbers -----------------------------------------------------------------------------------------------------------

func _numbers() -> void:
	var K: Dictionary = W.KINDS
	t.eq(K.size(), 12, "12 animal kinds")
	var want := {
		"fox": [6.0, 1.2, 7.0, 1.15], "deer": [9.0, 1.1, 8.0, 1.0], "stag": [9.0, 1.1, 8.0, 0.9], "chicken": [2.5, 0.8, 3.4, 1.3],
		"cow": [2.0, 0.6, 2.6, 1.0], "dog": [0.0, 1.4, 6.0, 1.1], "sheep": [4.0, 0.7, 4.0, 1.0], "koi": [3.0, 1.0, 4.0, 1.1],
		"frog": [3.0, 0.9, 3.0, 1.4], "raccoon": [5.0, 1.0, 5.0, 1.2], "cat": [3.0, 0.9, 5.0, 1.3], "hedgehog": [2.0, 0.4, 1.2, 1.4],
	}
	for k in want:
		var d: Dictionary = K.get(k, {})
		t.eq([float(d.get("shy", -1)), float(d.get("walk", -1)), float(d.get("run", -1)), float(d.get("scale", -1))], want[k],
			k + " shy / walk / run / scale")
		t.ok(W._scene(k)[0] != null, k + " model on disk")
	# every kind's body: a model, its clips found (web findClip), shown where asked; clear() takes the showcases back
	var i := 0
	for k in K:
		var n: Node3D = W.showcase(k, base.x + 3.0 + i * 1.5, base.z + 6.0, 0.0, "idle")
		i += 1
		var cl: Dictionary = W._clips.get(k, {})
		var ok: bool = n != null and n.visible and cl.has("idle") and cl.has("move") and cl.has("run") \
			and cl.has("eat") == K[k].clips.has("eat")
		t.ok(ok, k + " body + idle / move / run" + (" / eat" if K[k].clips.has("eat") else "") + " clips " + str(cl.values()))
	W.clear()
	var shown := 0
	for n in W._root.get_children():
		shown += 1 if n.visible else 0
	t.eq(shown, 0, "clear() takes the showcases back")
	t.eq(float(K.chicken.move_speed), 1.4, "chicken pecks about at 1.4 m/s")
	t.ok(K.cow.get("calm", false) and K.dog.get("friendly", false) and K.koi.get("swim", false) and K.hedgehog.get("curl", false),
		"cow calm, dog friendly, koi swim, hedgehog curls")
	t.ok(not K.frog.clips.has("eat") and not K.hedgehog.clips.has("eat"), "frogs and hedgehogs never graze")
	t.eq(W._scene("chicken")[1], "sculpt_ani_chicken", "the chicken wears the sculpt-kit hen (web KIT_BODY)")
	t.eq([W.SPAWN_R, W.DESPAWN_R, W.CAP], [85.0, 115.0, 22], "SPAWN_R 85 / DESPAWN_R 115 / CAP 22")
	t.eq(W.spots.size(), 13, "13 WILDLIFE spots from camps.json")
	var n := 0
	for s in W.spots:
		n += int(s.n)
	t.eq(n, 33, "33 animals listed in all")


func _events() -> void:
	W.scares.clear()
	W._on_element({"element": "fire", "pos": Vector3(1, 0, 2), "radius": 2.5})
	W._on_element({"element": "water", "pos": Vector3(1, 0, 2), "radius": 2.5})
	W._on_element({"element": "thunder", "pos": Vector3(1, 0, 2)})
	W._on_meteor({"pos": Vector3(3, 0, 4)})
	W._on_killed({"pos": Vector3(5, 0, 6)})
	g.emit("spell:cast", {"team": "enemy", "caster": "enemy", "spell": "fire", "pos": Vector3(7, 0, 8), "form": ""})
	g.emit("spell:cast", {"team": "player", "caster": "player", "spell": "wind", "pos": Vector3(7, 0, 8), "form": "big"})
	var got := []
	for s in W.scares:
		got.append([s.r, s.t])
	t.eq(got, [[12.5, 4.0], [12.0, 4.0], [35.0, 6.0], [10.0, 3.5], [22.0, 3.5]],
		"scares: fire r+10 4 s, thunder (no radius → 2) r 12, meteor 35 / 6 s, kill 10, big cast 22; water / foe casts none")
	for i in 10:
		W.scare(0.0, 0.0, 1.0)
	t.eq(W.scares.size(), 12, "at most 12 scares")
	t.ok(g._listeners.get("game:start", []).size() > 0, "a new journey clears the animals (game:start)")
	W.scares.clear()


# ---- streaming ---------------------------------------------------------------------------------------------------------

func _stream() -> void:
	var sh := _spot("sheep", 1260, -103)
	var cw := _spot("cow", 1244, -95)
	if sh.is_empty() or cw.is_empty():
		return
	await _go(1252.0, -73.0)
	await _wait(1.0)
	t.ok(sh.on and cw.on, "the sheep and cow spots near her are on")
	t.eq(sh.live.size(), 4, "4 sheep at their spot")
	t.eq(cw.live.size(), 2, "2 cows at their spot")
	t.ok(W.count() >= 6 and W.count() <= W.CAP, "count %d (6 near her)" % W.count())
	var on_land := true
	var shown := true
	var near := true
	for an in sh.live + cw.live:
		on_land = on_land and not C.is_water(an.pos.x, an.pos.z) and absf(an.pos.y - C.land_at(an.pos.x, an.pos.z)) < 2.0
		shown = shown and an.node != null and an.node.visible and an.node.is_inside_tree() and an.ap != null
		near = near and _xz(an.pos, Vector3(an.spot.x, 0, an.spot.z)) < float(an.spot.r) + 18.0
	t.ok(on_land, "on dry land, on the ground")
	t.ok(shown, "bodies shown, animated")
	t.ok(near, "within spot r + 18 m")
	var st: Array = []
	for an in sh.live:
		st.append(an.anim)
	t.ok(st.size() == 4 and not st.has(""), "a clip on every sheep " + str(st))


func _scare_sheep() -> void:
	var sh := _spot("sheep", 1260, -103)
	if sh.live.is_empty():
		t.fail("no sheep to scare")
		return
	var an = sh.live[0]
	t.ok(_xz(an.pos, P.pos) > 4.0 * 1.8, "she stands out of the sheep's reach")
	var c := Vector3(sh.x, 0, sh.z)
	var out := Vector3(an.pos.x - c.x, 0, an.pos.z - c.z)
	out = out.normalized() if out.length() > 0.3 else Vector3(1, 0, 0)
	var at: Vector3 = an.pos - out * 2.0
	var d0 := _xz(an.pos, at)
	g.emit("spell:cast", {"team": "player", "caster": "player", "spell": "fire", "pos": at, "dir": Vector3(0, 0, 1), "form": ""})
	var seen := {}
	var t0: float = C.time
	while C.time - t0 < 2.0:
		await t.physics_frame
		seen[W.mode_name(an)] = true
	var d1 := _xz(an.pos, at)
	t.ok(seen.has("alert") and seen.has("flee"), "startled, then bolts " + str(seen.keys()))
	t.ok(d1 > d0 + 2.0, "the sheep moved away from her cast (%.1f → %.1f m)" % [d0, d1])
	await _wait(3.0)


func _calm_cow() -> void:
	var cw := _spot("cow", 1244, -95)
	if cw.live.is_empty():
		t.fail("no cow")
		return
	var an = cw.live[0]
	t.ok(_xz(an.pos, P.pos) > 2.0 * 1.8, "she stands out of the cow's reach")
	g.emit("spell:cast", {"team": "player", "caster": "player", "spell": "fire", "pos": an.pos + Vector3(1.5, 0, 0), "form": ""})
	var shy := false
	var t0: float = C.time
	while C.time - t0 < 1.0:
		await t.physics_frame
		shy = shy or W.mode_name(an) in ["alert", "flee"]
	t.ok(not shy, "a cow never minds a cast (calm)")
	await _wait(3.0)


func _her_threat() -> void:
	var sh := _spot("sheep", 1260, -103)
	var cw := _spot("cow", 1244, -95)
	if sh.live.is_empty() or cw.live.is_empty():
		return
	for pair in [[sh.live[1], "sheep"], [cw.live[1], "cow"]]:
		var an = pair[0]
		await _go(an.pos.x + 1.2, an.pos.z)
		var fled := false
		var t0: float = C.time
		while C.time - t0 < 1.0 and not fled:
			await t.physics_frame
			fled = W.mode_name(an) == "flee"
		t.ok(fled, "a %s bolts from her at its feet" % pair[1])
	await _go(1252.0, -73.0)


func _never_targets() -> void:
	var sh := _spot("sheep", 1260, -103)
	if sh.live.is_empty():
		return
	var an = sh.live[0]
	await _go(an.pos.x + 3.0, an.pos.z)
	var hidden := true
	for a in W.list:
		hidden = hidden and not C.enemies.has(a)
		var e = C.nearest(a.pos, 3.0)
		hidden = hidden and (e == null or e is Foe)
		for x in C.within(a.pos, 3.0):
			hidden = hidden and x is Foe
		var r: Dictionary = C.ray_foe(a.pos + Vector3(-3, 0.5, 0), a.pos + Vector3(3, 0.5, 0))
		hidden = hidden and (r.is_empty() or r.get("e") is Foe or r.get("foe") is Foe)
	t.ok(hidden, "never in C.enemies, nearest / within / ray_foe never see them")
	C.cycle_lock()
	t.ok(C.lock_target == null or C.lock_target is Foe, "the lock never takes an animal")
	C.lock_target = null
	await _go(1252.0, -73.0)


func _despawn() -> void:
	var sh := _spot("sheep", 1260, -103)
	var cw := _spot("cow", 1244, -95)
	var nodes: Array = []
	for an in sh.live + cw.live:
		nodes.append(an.node)
	var far := Vector3(1252.0 + 300.0, 0, -73.0)
	await _go(far.x, far.z)
	await _wait(1.0)
	t.ok(not sh.on and not cw.on and sh.live.is_empty() and cw.live.is_empty(), "far away (300 m) the spots go")
	var gone := true
	for n in nodes:
		gone = gone and is_instance_valid(n) and not n.visible
	t.ok(gone, "their bodies wait hidden in the pool")
	for an in W.list:
		t.ok(_xz(Vector3(an.spot.x, 0, an.spot.z), P.pos) - float(an.spot.r) <= W.DESPAWN_R, "only spots within 115 m stay")


func _friendly_dog() -> void:
	var dg := _spot("dog", 2193, 54)
	var ch := _spot("chicken", 2247, 78)
	if dg.is_empty():
		return
	await _go(2213.0, 54.0)
	await _wait(1.0)
	t.eq(dg.live.size(), 1, "the dog at its spot")
	t.eq(ch.live.size(), 4, "4 chickens at theirs")
	if dg.live.is_empty():
		return
	var an = dg.live[0]
	await _go(an.pos.x + 1.0, an.pos.z)
	var shy := false
	var t0: float = C.time
	while C.time - t0 < 1.0:
		await t.physics_frame
		shy = shy or W.mode_name(an) in ["alert", "flee"]
	t.ok(not shy, "the dog never shies from her (friendly)")
	await _go(an.pos.x + 8.0, an.pos.z)
	var came := false
	for i in 60:
		an.t = 0.0
		await t.physics_frame
		if W.mode_name(an) == "walk" and _xz(an.target, P.pos) < 2.2:
			came = true
			break
	t.ok(came, "the dog trots up to her")
	var sp0 := float(an.speed)
	t.ok(not came or is_equal_approx(sp0, 6.0 * 0.6), "at run × 0.6 (%.2f m/s)" % sp0)


func _cap() -> void:
	W.clear()
	for s in W.spots:
		W._spawn_spot(s)
	t.eq(W.count(), W.CAP, "never more than 22 alive (33 listed)")
	var per := 0
	for s in W.spots:
		per += s.live.size()
	t.eq(per, W.count(), "every animal belongs to a spot")
	W.clear()
	t.eq(W.count(), 0, "clear() takes them all back")
	var off := true
	for s in W.spots:
		off = off and not s.on and s.live.is_empty()
	t.ok(off, "every spot off")
	var visible := 0
	for n in W._root.get_children():
		if n.visible:
			visible += 1
	t.eq(visible, 0, "no body left shown")


func _disabled() -> void:
	C.wildlife_enabled = false
	W.clear()
	await _go(1252.0, -73.0)
	await _wait(1.0)
	t.eq(W.count(), 0, "C.wildlife_enabled false: none come")
	C.wildlife_enabled = true
	await _wait(1.0)
	t.ok(W.count() >= 6, "back on: they come again (%d)" % W.count())
