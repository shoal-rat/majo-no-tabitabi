extends RefCounted
## The open country's discovery loop (systems/wilds, systems/collect; web tools/acceptance/journey-activities.mjs part 1
## without the puzzles, which tests/test_wilds_puzzles.gd solves): the web numbers, stray stars by touch (on foot and
## from the broom) with the n/48 toast, the every-6 rewards and their note lines, landmark discovery (banner / toast,
## map pin, regions), a cairn lookout through the interact key, a high perch, pickups that fly into the purse, foe
## drops, growth levels, eating, the exploration economy over a scripted full run, and the save round trip.

var t
var g
var Wl
var C
var P
var sv
var I
var ui


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	Wl = g.sys("wilds")
	C = g.sys("collect")
	P = g.sys("player")
	sv = g.sys("save")
	I = g.sys("interact")
	ui = g.sys("ui")
	t.ok(Wl != null, "wilds system registered")
	t.ok(C != null, "collect system registered")
	if Wl == null or C == null or P == null or sv == null:
		return
	await sv.flow.start_journey("new")
	await t.frames(4)
	_numbers()
	await _stars()
	await _rewards()
	await _landmarks()
	await _lookouts()
	await _pickups()
	await _economy()
	await _save_round_trip()
	C.clear()


func _step(sec: float, dt := 0.05) -> void:
	for i in int(ceil(sec / dt)):
		Wl._process(dt)
		C._process(dt)


func _numbers() -> void:
	var D: Dictionary = Wl.D
	t.eq(Wl.star_total(), 48, "48 stray stars (39 on landmarks + 9 on peaks)")
	t.eq(D.get("STARS", []).size(), 39, "STARS: 39 (web)")
	t.eq(D.get("PEAK_STARS", []).size(), 9, "PEAK_STARS: 9 (web)")
	t.eq(int(D.STAR_STEP), 6, "STAR_STEP 6 (web)")
	t.eq(D.STAR_REWARDS.size(), 8, "8 star rewards (web)")
	t.eq(int(D.STAR_DUST), 3, "STAR_DUST 3 (web)")
	t.eq(int(D.FIND_DUST), 5, "FIND_DUST 5 (web)")
	t.eq(int(D.CAIRN_DUST), 10, "CAIRN_DUST 10 (web)")
	t.eq(int(D.CAIRN_REACH), 700, "CAIRN_REACH 700 m (web)")
	t.eq(D.CAIRNS.size(), 5, "5 cairns (web)")
	t.eq(D.PERCHES.size(), 4, "4 high perches (web)")
	t.eq(Wl.lms.size(), 45, "45 landmarks over 6 regions")
	t.eq([D.PUZZLES.size(), Wl.puzzles.list.size()], [17, 23], "the web's 17 landmark puzzles built, and six chains (data/wilds_extra.json)")
	var regions := {}
	for e in Wl.lms:
		regions[e.region] = true
	t.eq(regions.size(), 6, "landmarks fall in all 6 discovery regions")
	t.eq(Wl.region_of(2000, 0), "coast", "regionOf: coast east of 1850")
	t.eq(Wl.region_of(-800, -400), "crags", "regionOf: crags north of z -150")
	t.eq(Wl.region_of(-800, 300), "vale", "regionOf: vale south")
	# the exported web positions: every star sits near the ground / landmark the web put it on
	var W = g.sys("world")
	var bad := []
	for s in Wl.stars():
		var gy: float = W.height_at(s.pos.x, s.pos.z)
		if s.pos.y < gy - 2.0 or s.pos.y > gy + 60.0:
			bad.append(s.id)
	t.eq(bad, [], "every star is placed between the ground and 60 m over it (web resolveAt export)")
	var it: Dictionary = C.ITEMS
	var road: Dictionary = g.data("byways/goods", {}).get("items", {})
	t.eq(it.size() - road.size(), 19, "19 ITEMS (web items.js) besides the %d of the byways" % road.size())
	t.eq(int(C.UPGRADES.hp.max), 5, "growth levels max 5 (web UPGRADES)")


func _toasted(sub: String) -> bool:
	for e in Wl.last_toasts:
		if str(e).contains(sub):
			return true
	return false


func _touch(id: String, broom := false) -> void:
	var s: Dictionary = {}
	for x in Wl.stars():
		if x.id == id:
			s = x
	if s.is_empty():
		t.fail("no star " + id)
		return
	if broom and not P.on_broom:
		P.mount_broom()
	P.set_pos(s.pos - Vector3(0, 0.9, 0))
	_step(0.1)


func _stars() -> void:
	var w: Dictionary = Wl.wstate()
	var n0: int = Wl.star_count()
	t.eq(n0, 0, "a new journey has no stars")
	Wl.discover("farm_well", {"silent": true})   # its find dust is not the star's
	var dust0: int = sv.item_count("stardust")
	Wl.last_toasts.clear()
	_touch("st_well_mouth")
	t.eq(Wl.star_count(), 1, "touching a star on foot collects it")
	t.ok(w.stars.has("st_well_mouth"), "the star is in the save state")
	t.ok(_toasted("1/48"), "toast shows n/48")
	t.ok(C.live_count() > 0, "the star still arcs into the purse")
	t.eq(sv.item_count("stardust") - dust0, 3, "the star is banked before its arc, safe across a reload")
	_step(3.0)
	t.eq(C.live_count(), 0, "the stardust flies to her")
	t.eq(sv.item_count("stardust") - dust0, 3, "+3 stardust per star (STAR_DUST)")
	# from the broom, at the top of the watch tower (146 m)
	_touch("st_tower_top", true)
	t.eq(Wl.star_count(), 2, "a star high on a tower is collected from the broom")
	if P.on_broom:
		P.dismount_broom("test")
	var got := 0
	for s in Wl.stars():
		if s.got:
			got += 1
	t.eq(got, 2, "collected stars are hidden (near look + glint off)")
	t.ok(not Wl.collect_star("st_well_mouth"), "a star is collected once")
	C.flush()


func _rewards() -> void:
	var w: Dictionary = Wl.wstate()
	var up0: int = C.level("broom")
	Wl.last_toasts.clear()
	# four more stars → the first step (6): +30 stardust and a line of the note
	for id in ["st_mill_cap", "st_light_finial", "st_pier_end", "st_bridge_under"]:
		_touch(id)
	t.eq(Wl.star_count(), 6, "six stars collected")
	t.eq(int(w.steps), 1, "every 6 stars the stars recognise each other (step 1)")
	var j: Dictionary = Wl.journal()
	t.eq(j.stars.lines.size(), 1, "the journal shows the first line of 「漏星魔女的手记」")
	t.ok(str(j.stars.lines[0]) == g.t("gameplay.wilds.note.1") and str(j.stars.lines[0]) != "gameplay.wilds.note.1", "note line 1 is the web text")
	t.eq(int(j.stars.next), 12, "next reward at 12 stars")
	# the next six: step 2 gives a free broom level (STAR_REWARDS[1])
	var ids := []
	for s in Wl.stars():
		if not s.got and ids.size() < 6:
			ids.append(s.id)
	for id in ids:
		Wl.collect_star(id, {"silent": true})
	t.eq(int(w.steps), 2, "12 stars → step 2")
	t.eq(C.level("broom"), up0 + 1, "step 2 raises the broom one growth level (web STAR_REWARDS)")
	C.flush()


func _landmarks() -> void:
	var w: Dictionary = Wl.wstate()
	Wl.last_toasts.clear()
	var W = g.sys("world")
	var l: Dictionary = Wl.LM["moor_circle"]
	var at := Vector3(float(l.x) + 6.0, W.height_at(float(l.x) + 6.0, float(l.z)) + 0.1, float(l.z))
	P.set_pos(at)
	Wl._scan_t = 0.0
	_step(0.1)
	t.ok(Wl.is_found("moor_circle"), "walking into a landmark discovers it")
	t.ok(_toasted(Wl.lm_name("moor_circle")), "a small landmark: the found toast with its name")
	# a large landmark gets the banner (ui stage); it is found once
	var dust: int = sv.item_count("stardust")
	var before: int = C.collected
	if not P.on_broom:
		P.mount_broom()
	t.ok(Wl.discover("ancient_tree"), "discover by id")
	t.eq(sv.item_count("stardust") - dust, 5, "a discovery pays during the same tick, before the next flight frame")
	for n in 14:
		P.set_pos(at + Vector3(n * 1.35, 18, 0))
		C._process(0.05)
	C.flush()
	t.eq(C.collected - before, 1, "one collection event, independent of the number of visible pieces")
	if P.on_broom:
		P.dismount_broom("test")
	t.ok(not Wl.discover("ancient_tree"), "found once")
	t.eq(sv.item_count("stardust") - dust, 5, "flight, flush and duplicate discovery never change the amount")
	var mk: Array = Wl.markers()
	var pins := mk.filter(func(m): return m.icon == "pin")
	t.eq(pins.size(), w.lm.size(), "a map pin per found landmark")
	t.ok(pins.any(func(m): return m.label == Wl.lm_name("ancient_tree")), "large landmarks carry their name on the map")
	var j: Dictionary = Wl.journal()
	t.eq(j.regions.size(), 6, "Travel Sights: 6 regions")
	t.eq(int(j.foundOf), 45, "Travel Sights tally: n/45 places")
	var heart: Dictionary = j.regions.filter(func(r): return r.id == "heart")[0]
	t.ok(heart.found >= 1 and heart.places.any(func(p): return p.id == "ancient_tree"), "the heart region lists the ancient tree")
	var sum := 0
	for r in j.regions:
		sum += int(r.starsOf)
	t.eq(sum, 48, "regions share the 48 stars")
	var ch := 0
	for r in j.regions:
		ch += int(r.chestsOf)
	t.eq(ch, 23, "regions share the 17 puzzle chests and those of the six chains")
	# the journal page reads it
	var WP = load("res://ui/screens/menu/wilds.gd")
	var ent: Array = WP.entries(ui)
	t.ok(ent.size() >= 8, "the 旅途见闻 page has the stars, 6 regions and the rings (%d entries)" % ent.size())


func _lookouts() -> void:
	var w: Dictionary = Wl.wstate()
	Wl.last_toasts.clear()
	# cairn_southhill through the interact key, as the web test
	var top: Vector3 = Wl._cairn_top("cairn_southhill")
	var W = g.sys("world")
	W.settle(top)
	P.set_pos(Vector3(top.x, W.height_at(top.x, top.z + 1.6) + 0.05, top.z + 1.6))
	for i in 4:
		await t.physics_frame
	var cur = I.current
	t.ok(cur != null and str(cur.prompt.call()) == g.t("gameplay.wilds.prompt.cairn"), "the cairn offers 「添一块石头」")
	var s0: int = w.sighted.size()
	I.trigger()
	t.ok(w.cairns.has("cairn_southhill"), "the stone is added (saved)")
	await t.create_timer(1.6).timeout
	t.ok(w.sighted.size() > s0, "the cairn marks the stars within 700 m (%d)" % (w.sighted.size() - s0))
	var mk: Array = Wl.markers()
	t.ok(mk.any(func(m): return m.icon == "star"), "sighted stars are on the map")
	for i in 2:
		await t.physics_frame
	t.ok(I.current == null or I.current != cur, "a cairn takes one stone")
	# the other four cairns, the same way
	var d0: int = sv.item_count("stardust")
	for cid in Wl.D.CAIRNS:
		if w.cairns.has(str(cid)):
			continue
		var ct: Vector3 = Wl._cairn_top(str(cid))
		W.settle(ct)
		P.teleport(Vector3(ct.x, W.height_at(ct.x, ct.z + 1.6) + 0.05, ct.z + 1.6), false)
		for i in 4:
			await t.physics_frame
		if I.current != null and str(I.current.prompt.call()) == g.t("gameplay.wilds.prompt.cairn"):
			I.trigger()
	C.flush()
	t.eq(w.cairns.size(), 5, "all 5 cairns take her stone")
	t.ok(sv.item_count("stardust") - d0 >= 4 * int(Wl.D.CAIRN_DUST), "each pays %d stardust" % int(Wl.D.CAIRN_DUST))
	# the four perches: `above` metres over the ground beside the landmark (the watch tower 18 m, …)
	for pv in Wl.D.PERCHES:
		var l: Dictionary = Wl.LM[str(pv.lm)]
		var gy: float = W.height_at(float(l.x), float(l.z))
		P.teleport(Vector3(float(l.x) + 1.0, gy + float(pv.above) + 1.0, float(l.z)), false)
		Wl._perch_t = 0.0
		_step(0.06)
		t.ok(w.perches.has(str(pv.id)), "standing high on 「%s」 (%s) marks the stars in sight" % [Wl.lm_name(str(pv.lm)), pv.id])
	C.flush()


func _pickups() -> void:
	var W = g.sys("world")
	var l: Dictionary = Wl.LM["farm_well"]
	var at := Vector3(float(l.x) + 8.0, W.height_at(float(l.x) + 8.0, float(l.z)), float(l.z))
	P.set_pos(at + Vector3(0, 0.05, 0))
	var dust0: int = sv.item_count("stardust")
	for i in 20:
		C.spawn_pickup("stardust", at, 8)
	t.ok(C.grant_reward("stardust", at, 5), "a full pool still grants a discovery")
	t.eq(sv.item_count("stardust") - dust0, 5, "full pool credits exactly five")
	C.flush()
	t.eq(sv.item_count("stardust") - dust0, 165, "no physical drop evicted by a cosmetic receipt")
	C.grant_reward("stardust", at, 3)
	C.clear()
	t.eq(sv.item_count("stardust") - dust0, 168, "unloading the scene cannot lose a star")
	var d0: int = sv.item_count("stardust")
	t.eq(C.spawn_pickup("stardust", at + Vector3(2, 0, 0), 50), 8, "50 stardust hop out as 8 pieces")
	_step(4.0)
	t.eq(sv.item_count("stardust") - d0, 50, "all 50 reach the purse")
	# a foe drop goes through combat's fallback event
	var a0: int = sv.item_count("apple")
	g.emit("combat:drop", {"kind": "apple", "pos": at + Vector3(1, 0, 0), "n": 2})
	_step(4.0)
	t.eq(sv.item_count("apple") - a0, 2, "foe drops (combat:drop) land in the inventory")
	# hearts only fly to her when she is hurt
	P.hp = P.max_hp
	C.spawn_pickup("heart", at + Vector3(1.5, 0, 0), 1)
	_step(2.0)
	t.eq(C.live_count(), 1, "a heart waits while she is at full health")
	P.hp = P.max_hp - 30.0
	_step(2.0)
	t.ok(C.live_count() == 0 and P.hp > P.max_hp - 30.0, "a hurt witch takes the heart (+20)")
	# every ITEMS food / ingredient id can be dropped and picked up
	var miss := []
	for id in C.ITEMS:
		var k := str(C.ITEMS[id].kind)
		if k != "food" and k != "ingredient":
			continue
		var b: int = sv.item_count(id)
		C.spawn_pickup(id, at + Vector3(1, 0, 1), 1)
		C.flush()
		if sv.item_count(id) != b + 1:
			miss.append(id)
	t.eq(miss, [], "every food / ingredient item can be obtained as a pickup")
	# Cooked models reuse the raw GLBs. Consecutive pickups should share
	# one tinted variant without mutating their uncooked counterparts.
	for couple in [["apple", "roasted_apple"], ["fish", "grilled_fish"]]:
		var raw := _food_look(couple[0])
		var cooked := _food_look(couple[1])
		t.ok(not cooked.is_empty() and _food_look(couple[1]) == cooked, "cooked materials are reused: " + couple[1])
		t.ok(raw == _food_look(couple[0]) and raw != cooked, "the raw item retains its own colour: " + couple[0])
	# eating
	P.hp = P.max_hp - 20.0
	var r0: int = sv.item_count("rice")
	t.ok(C.use_item("rice") and sv.item_count("rice") == r0 - 1 and P.hp > P.max_hp - 20.0, "eating rice heals her")
	P.hp = P.max_hp
	P.mana = P.max_mana
	t.ok(not C.use_item("apple"), "not hungry: nothing eaten")
	# growth levels
	var hp0: int = C.level("hp")
	var mh: float = P.max_hp
	t.eq(C.apply_upgrade("hp"), hp0 + 1, "apply_upgrade raises hp one level")
	t.ok(P.max_hp > mh, "her max hp grows (%d → %d)" % [mh, P.max_hp])
	for i in 6:
		C.apply_upgrade("hp")
	t.eq(C.level("hp"), 5, "hp caps at 5")
	t.eq(C.apply_upgrade("hp"), 0, "a capped level returns 0")


func _food_look(id: String) -> Array:
	var food: Node3D = C._food_node(id)
	var mats := []
	for mesh: MeshInstance3D in food.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.get_surface_override_material_count():
			var m = mesh.get_active_material(i)
			if m is ShaderMaterial:
				mats.append([m, m.get_shader_parameter("albedo")])
	food.free()
	return mats


## The whole exploration of the web's income table: every star, landmark, cairn and chest → about 2400 stardust in all
## (with the ring courses) and the 6 free growth levels (2 beacon chests + 4 star steps). Bookkeeping, not walking:
## the touch, discovery, interact and spell paths are proven above and in test_wilds_puzzles.
func _economy() -> void:
	sv.reset()
	Wl.start(false)
	C.clear()
	var ups := {}
	g.on("upgrade", func(e): ups[e.id] = int(ups.get(e.id, 0)) + 1)
	var D: Dictionary = Wl.D
	var inv0: Dictionary = sv.state.inventory.duplicate()
	var d0: int = sv.item_count("stardust")
	for s in Wl.stars():
		Wl.collect_star(s.id, {"silent": true})
		C.flush()   # clearing a receipt must not pay it twice
	var stars_dust: int = sv.item_count("stardust") - d0
	for e in Wl.lms:
		Wl.discover(e.l.id)
		C.flush()
	for id in Wl.D.CAIRNS:
		Wl.cairn_stone(id, {"silent": true})
	C.flush()
	var want_items := {}
	for p in Wl.puzzles.list:
		Wl.puzzles.debug_open(p.id)
		C.flush()
		var li = p.def.get("loot", {}).get("items", {})
		for id in li:
			want_items[id] = int(want_items.get(id, 0)) + int(li[id])
	var total: int = sv.item_count("stardust") - d0
	var want := 48 * int(D.STAR_DUST) + 45 * int(D.FIND_DUST) + 5 * int(D.CAIRN_DUST)
	for r in D.STAR_REWARDS:
		want += int(r.dust)
	for p in D.PUZZLES:
		want += int(p.loot.get("dust", 0))
	var chains := 0                                          # this client's own: six cords beside the way at 90 each
	for p in g.data("wilds_extra").PUZZLES:
		chains += int(p.loot.dust)
	t.eq(chains, 540, "the six chains pay 540 stardust in all")
	total -= chains
	t.eq(total, want, "stardust = the web income table: 48 × 3 + rewards + 45 × 5 + 5 × 10 + 17 chests (%d)" % want)
	var miss := []
	for id in want_items:
		if sv.item_count(id) - int(inv0.get(id, 0)) != int(want_items[id]):
			miss.append(id)
	t.eq(miss, [], "every chest's food went into the inventory")
	var rings := 0
	for k in ["gold"]:
		rings += 3 * int(Wl.D.RING_PAY[k])
	t.eq(Wl.star_count(), 48, "all 48 stars")
	t.eq(int(Wl.wstate().steps), 8, "all 8 star rewards paid")
	t.eq(Wl.journal().stars.lines.size(), 8, "the whole note is revealed")
	var free := 0
	for k in ups:
		free += int(ups[k])
	t.eq(free, 6, "6 free growth levels (4 star steps + 2 beacon chests): %s" % str(ups))
	t.eq(Wl.puzzles.counts().open, 23, "23 chests opened")
	t.ok(total + rings >= 2200 and total + rings <= 2600, "exploration income ≈ 2400 stardust (%d + rings %d)" % [total, rings])
	print("  economy: stars %d, wilds total %d (+ rings %d at gold) = %d stardust; levels %s" % [stars_dust, total, rings, total + rings, str(ups)])


func _save_round_trip() -> void:
	var tmp := "user://test_wilds_save"
	var old_dir: String = sv.dir
	var old_dis: bool = sv.disabled
	sv.dir = tmp
	sv.disabled = false
	var before := JSON.stringify(JSON.parse_string(JSON.stringify(Wl.wstate())))
	t.ok(sv.write(true), "save written")
	sv.reset()
	Wl.start(false)
	t.eq(Wl.star_count(), 0, "reset clears the stars")
	var hidden := 0
	for s in Wl.stars():
		if s.got:
			hidden += 1
	t.eq(hidden, 0, "after a reset every star shows again")
	t.ok(sv.load_save(), "save loaded")
	Wl.start(true)
	t.eq(JSON.stringify(JSON.parse_string(JSON.stringify(Wl.wstate()))), before, "state.wilds survives the round trip")
	t.eq(Wl.star_count(), 48, "48 stars after load")
	var pz = Wl.puzzles
	t.ok(not pz.get_p("pz_hermit_briar").thicket.visible, "a burnt thicket stays gone")
	t.ok(not pz.get_p("pz_pass_rubble").pile.visible, "a broken heap stays gone")
	t.ok(pz.get_p("pz_beacon_keep").get("lit", false), "a lit beacon stays lit")
	sv.erase()
	sv.dir = old_dir
	sv.disabled = old_dis
