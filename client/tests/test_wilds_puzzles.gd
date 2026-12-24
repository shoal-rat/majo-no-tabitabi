extends RefCounted
## The web's 17 landmark puzzles (systems/wilds/puzzles.gd; web tools/acceptance/journey-activities.mjs part 1; the six
## chains of this client have a test of their own, test_chains.gd): each one
## solved by a real spell cast (spells.cast, the path her casts take) and the element system's own reactions, never a
## scripted key; every chest then opened through the interact key, its loot paid, and the states saved. The web
## test's side checks too: a dry stone circle takes no lightning, the drifting chest slips away from her hand, the sky
## lantern rises on the wind before she catches it. Manual 50 ms steps of elements / spells / wilds / collect.

var t
var g
var Wl
var PZ
var E
var S
var C
var P
var W
var I
var sv
var side := {}


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	Wl = g.sys("wilds")
	E = g.sys("elements")
	S = g.sys("spells")
	C = g.sys("collect")
	P = g.sys("player")
	W = g.sys("world")
	I = g.sys("interact")
	sv = g.sys("save")
	t.ok(Wl != null and E != null and S != null, "wilds, elements and spells registered")
	if Wl == null or E == null or S == null or P == null or sv == null:
		return
	await sv.flow.start_journey("new")
	await t.frames(4)
	# a clear field: nothing left burning, raining, frozen or flying from the test files before this one
	E.clear()
	S.clear()
	C.clear()
	PZ = Wl.puzzles
	var webs: Array = PZ.list.filter(func(q): return q.kind != "chain")
	t.eq(webs.size(), 17, "17 puzzles")
	var kinds := {}
	for p in webs:
		kinds[p.kind] = int(kinds.get(p.kind, 0)) + 1
	t.eq(kinds, {"beacon": 2, "bramble": 3, "rubble": 3, "drift": 2, "ember": 1, "circle": 1, "wheel": 2, "lantern": 3},
		"the web's kinds: 2 beacon, 3 bramble, 3 rubble, 2 drift, 1 ember, 1 circle, 2 wheel, 3 lantern")
	var hint_ok := true
	for k in kinds:
		if not g.has_text("gameplay.wilds.hint." + k):
			hint_ok = false
	t.ok(hint_ok, "every kind has its hint and solved words (gameplay.wilds.hint.*)")
	var dust0: int = sv.item_count("stardust")
	var want_items := {}
	for p in webs:
		var li = p.def.loot.get("items", {})
		for id in li:
			want_items[id] = int(want_items.get(id, 0)) + int(li[id])
	var have0 := {}
	for id in want_items:
		have0[id] = sv.item_count(id)
	for p in webs:
		var ok: bool = await call("_" + p.kind, p)
		if ok and p.kind != "lantern":
			await _open(p)
		C.flush()
		t.eq(PZ.state(p.id), "open", "%s (%s) at 「%s」: solved with a real spell, chest opened" % [p.id, p.kind, Wl.lm_name(p.lm)])
		await _listen()
	C.flush()
	t.eq(PZ.counts().open, 17, "all 17 chests opened")
	t.ok(S.knows("sun"), "the second of the two fires brought her the sun magic")
	var want := 0
	for p in webs:
		want += int(p.def.loot.get("dust", 0))
	t.ok(sv.item_count("stardust") - dust0 >= want, "the chests paid their stardust (%d ≥ %d)" % [sv.item_count("stardust") - dust0, want])
	var items_ok := true
	for id in want_items:
		if sv.item_count(id) - int(have0[id]) < int(want_items[id]):
			items_ok = false
			t.fail("chest loot %s: %d < %d" % [id, sv.item_count(id) - int(have0[id]), want_items[id]])
	t.ok(items_ok, "the chests paid their food: %d kinds, every food ITEMS id the journey has (%s)" % [want_items.size(), ", ".join(PackedStringArray(want_items.keys()))])
	t.eq(want_items.size(), 12, "12 food kinds come out of the chests")
	t.ok(side.get("dry", -1) == 0, "a dry stone circle takes no lightning (wet stones conduct)")
	t.ok(float(side.get("slipped", 0.0)) >= 0.5, "the drifting chest slips away from her hand (%.2f m)" % float(side.get("slipped", 0.0)))
	t.ok(float(side.get("rose", 0.0)) > 3.0, "the warmed sky lantern rises on the wind (%.1f m)" % float(side.get("rose", 0.0)))
	t.ok(bool(side.get("burning", false)), "the thicket burns before it falls")
	t.ok(bool(side.get("beacon_lit", false)), "the beacon flame shows")
	# opened chests stay open; the markers forget them (the boxes at the cords, not played here, are still to be had)
	for d: Dictionary in Wl.puzzle_defs():
		if d.kind == "chain":
			Wl.wstate().seen.erase(d.id)
	var mk: Array = Wl.markers()
	t.ok(not mk.any(func(m): return m.icon == "chest"), "opened chests leave the map")
	# saved: write, wipe, load: all 17 open again, the frozen pools and spun wheels restored
	var old_dir: String = sv.dir
	var old_dis: bool = sv.disabled
	sv.dir = "user://test_wilds_puzzles_save"
	sv.disabled = false
	t.ok(sv.write(true), "save written")
	# A closure on the old circle used to retain its MultiMesh on every load.
	var old_runes: WeakRef
	for puzzle in PZ.list:
		if puzzle.has("runes"):
			old_runes = weakref(puzzle.runes)
			break
	t.ok(old_runes != null, "the circle has a runtime rune mesh")
	sv.reset()
	Wl.start(false)
	t.eq(PZ.counts().open, 0, "a reset closes every chest")
	t.ok(sv.load_save(), "save loaded")
	Wl.start(true)
	t.eq(PZ.counts().open, 17, "all 17 chests stay open after a load")
	var ch_ok := true
	webs = PZ.list.filter(func(q): return q.kind != "chain")
	for p in webs:
		if p.get("chest") != null and p.chest.hinge.rotation.x > -0.5:
			ch_ok = false
	t.ok(ch_ok, "every opened lid stays up after a load")
	await t.frames(2)  # allow queue_free on the old root to run
	t.ok(old_runes != null and old_runes.get_ref() == null, "a second journey releases the previous rune mesh")
	sv.erase()
	sv.dir = old_dir
	sv.disabled = old_dis
	C.clear()
	E.clear()
	S.clear()


func _run(sec: float, dt := 0.05) -> void:
	for i in int(ceil(sec / dt)):
		E._process(dt)
		S._process(dt)
		Wl._process(dt)
		C._process(dt)


## Both fires lit, she has a moment of her own (systems/spells/sources.gd): it is heard out before she goes on.
func _listen() -> void:
	var A = S.sources
	var story = g.sys("story")
	var ui = g.sys("ui")
	for n in 900:
		if A.due.is_empty() and not A.busy:
			return
		if ui.screens.ceremony.L != null:
			ui.screens.ceremony._finish_reveal(ui.screens.ceremony.L)
		elif story.dialogue.active:
			story.dialogue.skip()
			ui.cancel_dialogue()
		await t.physics_frame
	t.fail("a learning scene that does not end")


func _settle(at: Vector3) -> void:
	W.settle(at)
	for i in 3:
		await t.physics_frame


## stand her at `from` (her feet) and cast at `point` from her hand height, as her own casts do
func _cast(id: String, form: String, point: Vector3, from: Vector3) -> void:
	P.teleport(from, false)
	P.mana = P.max_mana
	var o := from + Vector3(0, 1.25, 0)
	var d := point - o
	S.cast(id, form, {"caster": "player", "team": "player", "origin": o, "dir": d.normalized() if d.length() > 0.01 else Vector3.FORWARD, "point": point})


func _side(p: Dictionary, dist := 7.0) -> Vector3:
	var x: float = p.pos.x
	var z: float = p.pos.z + dist
	return Vector3(x, W.height_at(x, z) + 0.05, z)


func _open(p: Dictionary) -> void:
	var c: Vector3 = p.chest.group.global_position
	await _settle(c)
	P.teleport(c + Vector3(0, 0.25, 1.5))
	for i in 3:
		await t.physics_frame
	var prompt := ""
	if I.current != null:
		var v = I.current.get("prompt")
		prompt = str(v.call() if v is Callable else v)
	t.ok(prompt == g.t("gameplay.wilds.prompt.open"), "%s: the chest offers 「打开匣子」 (%s)" % [p.id, prompt])
	I.trigger()
	_run(3.0)   # the loot hops out, settles and runs to her (60 s later it would fade, as on the web)
	C.flush()


func _beacon(p: Dictionary) -> bool:
	var b: Vector3 = p.pos
	await _settle(b)
	_cast("fire", "small", b - Vector3(0, 0.3, 0), b + Vector3(3.0, -1.6, 3.0))
	_run(2.5)
	side["beacon_lit"] = p.get("lit", false) and p.flame.visible
	return PZ.state(p.id) == "solved"


func _bramble(p: Dictionary) -> bool:
	await _settle(p.pos)
	# the fire may land a step short and creeps the rest of the way: a player does not light it against the wind either
	for i in 2000:
		if E.weather.breeze.z < -0.8:
			break
		E.time += 4.0
		E.weather.update(0.0)
	_cast("fire", "small", p.pos + Vector3(0, 0.8, 0), _side(p))
	_run(1.5)
	if p.reactor != null and p.reactor.burning > 0.0:
		side["burning"] = true
	# once lit the thicket burns 6 s; it can catch a little later from the fire the spell starts around it (spread
	# timing is dice), so step until it burns out, up to 20 s
	var waited := 0.0
	while PZ.state(p.id) != "solved" and waited < 20.0:
		_run(0.5)
		waited += 0.5
	if PZ.state(p.id) != "solved":
		var r = p.reactor
		print("  [diag] %s not solved: burning=%s wet=%s frozen=%s rain=%s active=%s pos=%s her=%s mode=%s rains=%d stats=%s" % [p.id,
			r.burning if r else "-", r.wet if r else "-", r.frozen if r else "-", E.is_raining_at(p.pos.x, p.pos.z),
			r.active if r else "-", p.pos, P.pos, g.mode, S.fusions.rains.size(), E.stats()])
	return PZ.state(p.id) == "solved"


func _rubble(p: Dictionary) -> bool:
	await _settle(p.pos)
	_cast("thunder", "small", p.pos + Vector3(0, 0.5, 0), _side(p, 8.0))
	_run(1.5)
	return PZ.state(p.id) == "solved"


func _drift(p: Dictionary) -> bool:
	var c: Vector3 = p.center
	await _settle(c)
	var a0: Vector3 = p.chest.group.global_position
	P.teleport(Vector3(a0.x, c.y + 0.8, a0.z), false)
	_run(1.2)
	side["slipped"] = maxf(float(side.get("slipped", 0.0)), a0.distance_to(p.chest.group.global_position))
	var from := Vector3(c.x, 0, c.z + 10.0)
	from.y = maxf(W.height_at(from.x, from.z), c.y) + 1.0
	_cast("ice", "big", c, from)
	_run(1.5)
	return p.frozen and PZ.state(p.id) == null


func _ember(p: Dictionary) -> bool:
	await _settle(p.pos)
	_cast("water", "small", p.pos + Vector3(0, 0.5, 0), _side(p))
	_run(1.5)
	return PZ.state(p.id) == "solved"


func _circle(p: Dictionary) -> bool:
	var c: Vector3 = p.pos
	await _settle(c)
	var s0: Dictionary = p.stones[0]
	var st := Vector3(s0.x, s0.g + 1.0, s0.z)
	var from := _side(p, 16.0)
	_cast("thunder", "small", st, from)
	_run(1.5)
	var dry := 0
	for s in p.stones:
		if s.charged > 0.0:
			dry += 1
	side["dry"] = dry
	if dry > 0 or PZ.state(p.id) != null:
		return false
	_cast("water", "big", c, from)
	_run(5.0)
	_cast("thunder", "small", st, from)
	_run(1.5)
	var ok: bool = PZ.state(p.id) == "solved"
	_run(2.2)
	return ok


func _wheel(p: Dictionary) -> bool:
	await _settle(p.pos)
	for k in 3:
		_cast("wind", "small", p.pos + Vector3(0, 2.5, 0), _side(p))
		_run(0.9)
	return PZ.state(p.id) == "solved"


func _lantern(p: Dictionary) -> bool:
	await _settle(p.home)
	_cast("fire", "small", p.home + Vector3(0, 0.7, 0), _side(p))
	_run(0.2)
	P.teleport(_side(p, 30.0), false)   # step back so she does not catch it on the way up
	_run(4.8)
	if p.phase != "rise":
		t.fail("%s: the sky lantern did not rise (%s)" % [p.id, p.phase])
		return false
	side["rose"] = maxf(float(side.get("rose", 0.0)), p.pos.y - p.home.y)
	P.teleport(p.pos - Vector3(0, 1.2, 0), false)
	_run(0.2)
	return PZ.state(p.id) == "open"
