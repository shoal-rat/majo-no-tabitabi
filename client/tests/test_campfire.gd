extends RefCounted
## To sit down at a fire (systems/campfire): what two things in one kettle become, the hours that go by, what a brew
## changes, a flame of her own that is kept, and that all of it can be left in the middle.

const Brews := preload("res://systems/campfire/brews.gd")
const Thoughts := preload("res://systems/campfire/thoughts.gd")
const Guest := preload("res://systems/campfire/guest.gd")
const FLAT := Vector2(1500.0, 300.0)

var t
var g
var P
var F
var W
var B
var sv
var ui
var at := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	F = g.sys("campfire")
	W = g.sys("world")
	B = g.sys("byways")
	sv = g.sys("save")
	ui = g.sys("ui")
	_rules()
	_words()
	_who()
	var before := [g.mode, P.pos, sv.state.duplicate(true), sv.started, sv.disabled]
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	g.params["god"] = true
	at = _flat(FLAT)
	P.teleport(at + Vector3(1.6, 0.1, 0.6))
	await W.settle(P.pos)
	await _secs(0.6)
	await _sit()
	await _cook()
	await _brews()
	await _leave()
	await _own()
	_company()
	F.start()
	g.params.erase("god")
	sv.state = before[2]
	sv.started = before[3]
	sv.disabled = before[4]
	P.teleport(before[1])
	g.mode = before[0]


func _rules() -> void:
	var d: Dictionary = F.data
	t.eq(Brews.of(d, "mushroom", "glowshroom").id, "lamp", "mushroom and glowshroom make a lamp")
	t.eq(Brews.of(d, "glowshroom", "mushroom").id, "lamp", "in either order")
	t.eq(Brews.of(d, "grilled_fish", "rice").id, "warm", "a grilled fish is a fish")
	t.eq(Brews.of(d, "roasted_apple", "sunseed").id, "soft", "a roasted apple is an apple")
	t.eq(Brews.of(d, "fish", "grilled_fish").id, "plain", "two fish are only fish")
	t.eq(Brews.of(d, "apple", "carrot").id, "plain", "what does not go together fills the belly")
	var seen := {}
	for r: Dictionary in d.BREWS:
		var key: Array = r.pair.duplicate()
		key.sort()
		t.ok(not seen.has(key), "%s has a pair of its own" % r.id)
		seen[key] = true
		t.ok(r.pair.all(func(x): return g.sys("collect").ITEMS.has(x)), "%s is made of things there are" % r.id)
	t.eq(Brews.rests(20.0).map(func(r): return r[0]), ["night", "dawn", "noon", "dusk"], "the hours to come, the nearest first")
	t.eq(Brews.rests(5.6)[0][0], "noon", "less than an hour off is tomorrow's")
	t.ok(Brews.rests(5.6).all(func(r): return r[1] >= 1.0 and r[1] <= 25.0), "only forward, a day at most")


func _words() -> void:
	for r: Dictionary in F.data.BREWS + [F.data.PLAIN]:
		for k in ["name", "does", "drunk"]:
			t.ok(g.has_text("campfire.brew.%s.%s" % [r.id, k]), "%s has its words (%s)" % [r.id, k])
	var all := {}
	for s in ["any", "wayside", "camp", "own", "shore", "wet", "snow", "high", "woods", "field", "rain", "stars", "dawn", "noon", "dusk", "night"]:
		var n: int = Thoughts.many("think." + s)
		t.ok(n >= 3, "she has thoughts for %s (%d)" % [s, n])
		for i in n:
			all[g.t("campfire.think.%s.%d" % [s, i])] = true
	t.ok(all.size() >= 75, "%d thoughts, no two the same" % all.size())
	var st := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var said := {}
	for i in 40:
		said[Thoughts._pick(st, [["think.any", 1.0], ["think.night", 1.0], ["think.woods", 1.0], ["think.camp", 1.0], ["think.stars", 1.0], ["think.rain", 1.0]], rng)] = true
	t.ok(said.size() >= 35, "of 40 evenings %d bring something new" % said.size())


## Down, the hours go by before her eyes, up again.
func _sit() -> void:
	var hour: float = B.hour()
	var h = F.add({"id": "test", "kind": "camp", "pos": at})
	t.ok(F.can_sit(h.spot), "she may sit down here")
	P.hp = P.max_hp * 0.4
	P.mana = 5.0
	F.cstate()["cup"] = F.now()
	var stood: Vector3 = P.pos
	var slept: float = B.bstate().slept
	F.sit(h.spot)
	t.eq(g.mode, "cutscene", "at once the world leaves her alone")
	await _until(func(): return ui.scr("dialogue").choosing, 6.0)
	t.ok(ui.scr("dialogue").choosing and P._bench.is_finite(), "she sits and may choose")
	t.ok(P.pos.distance_to(stood) < 0.1, "her place on the ground is where she stood")
	t.ok(absf(F._scene.seat.y - W.height_at(F._scene.seat.x, F._scene.seat.z)) < 0.05, "she sits on the ground")
	_press(1)
	await _until(func(): return ui.scr("dialogue").choosing and ui.scr("dialogue").cur.choices.size() == 5, 4.0)
	var first: Array = Brews.rests(hour)[0]
	_press(1)
	await _secs(1.4)
	var mid: float = B.hour()
	await _until(func(): return ui.scr("dialogue").choosing, 14.0)
	var want: float = {"dawn": 6.0, "noon": 12.0, "dusk": 18.0, "night": 22.0}[first[0]]
	t.ok(absf(angle_difference(B.hour() / 24.0 * TAU, want / 24.0 * TAU)) < 0.05, "it is %s (%.2f h, from %.2f, on the way %.2f)" % [first[0], B.hour(), hour, mid])
	t.ok(absf(mid - hour) > 0.05 and absf(mid - B.hour()) > 0.05, "the hours went by before her eyes")
	t.ok(absf(B.bstate().slept - slept - first[1] * 60.0) < 1.5, "the byways' clock knows")
	t.ok(P.hp == P.max_hp and P.mana > P.max_mana * 0.98, "she is rested")
	# once more, slept through
	_press(1)
	await _until(func(): return ui.scr("dialogue").choosing and ui.scr("dialogue").cur.choices.size() == 5, 4.0)
	var next: Array = Brews.rests(B.hour())[0]
	_press(1)
	await _secs(1.2)
	ui.input.press("Space")
	await _secs(1.4)
	want = {"dawn": 6.0, "noon": 12.0, "dusk": 18.0, "night": 22.0}[next[0]]
	t.ok(absf(angle_difference(B.hour() / 24.0 * TAU, want / 24.0 * TAU)) < 0.05, "any key and the rest is slept through (%s, %.2f h)" % [next[0], B.hour()])
	await _until(func(): return ui.scr("dialogue").choosing, 6.0)
	_press(ui.scr("dialogue").cur.choices.size())
	await _until(func(): return F.sitting.is_empty(), 4.0)
	t.eq(g.mode, "play", "up again the world is hers")
	t.ok(not P._bench.is_finite() and g.sys("camera").rig == null and ui.top_modal() == null, "nothing is left of it")
	h.remove()
	t.ok(F.spots.is_empty(), "a fire that is gone is gone")


func _cook() -> void:
	var h = F.add({"id": "test", "kind": "camp", "pos": at})
	sv.add_item("mushroom", 1)
	sv.add_item("glowshroom", 2)
	await _secs(0.3)
	F.sit(h.spot)
	await _until(func(): return ui.scr("dialogue").choosing, 6.0)
	_press(2)
	await _secs(0.5)
	t.ok(ui.top_modal() != null, "the kettle's page is open")
	var ids: Array = F.larder().map(func(r): return r.id)
	for id in ["mushroom", "glowshroom"]:
		await _to(ids.find(id))
		ui.input.press("KeyE")
		await _secs(0.1)
	ui.input.press("KeyE")
	await _until(func(): return ui.scr("dialogue").choosing, 4.0)
	t.ok(F.has("lamp") and F.left() > 590.0, "it is a lamp for ten minutes")
	t.ok(sv.item_count("mushroom") == 0 and sv.item_count("glowshroom") == 1 and F.knows("lamp"), "what went in is gone, the pair is known")
	# the save is left while she sits
	F.start()
	await _secs(0.3)
	t.ok(F.sitting.is_empty() and g.mode == "play" and not P._bench.is_finite(), "a save loaded in the middle finds her on her feet")
	t.ok(F.has("lamp"), "and the brew still in her")
	h.remove()


func _to(i: int) -> void:
	for n in F.larder().size():
		ui.input.press("ArrowLeft")
		await _secs(0.03)
	for n in i:
		ui.input.press("ArrowRight")
		await _secs(0.05)


func _brews() -> void:
	var E = g.sys("elements")
	var C = g.sys("combat")
	for r: Dictionary in F.data.BREWS:
		F.drink(r)
		t.ok(F.has(r.id), "%s is in her" % r.id)
		t.eq([P.mana_night > 3.0, E.player_r.immune.has("frozen"), P.sure_foot, C.hush, C.fed_beasts],
			[r.id == "night", r.id == "warm", r.id == "road", r.id == "soft", r.id == "feed"], "%s changes its own and nothing else" % r.id)
	F.drink(F.data.PLAIN)
	t.ok(F.has("feed"), "a plain stew washes nothing away")
	sv.state["playTime"] = F._till + 1.0
	await _secs(0.8)
	t.ok(not F.has("feed") and not C.fed_beasts, "ten minutes and it is over")
	F.drink(Brews.row(F.data, "lamp"))
	g.sys("sky").set_hour(23.0)
	await _secs(1.0)
	t.ok(E.light_at(P.pos + Vector3(3, 1, 0)) > 0.25, "at night it is light three metres from her (%.2f)" % E.light_at(P.pos + Vector3(3, 1, 0)))
	g.sys("sky").set_hour(12.0)
	await _secs(1.0)
	t.ok(F.effects._lamp == null, "by day nobody needs it")
	sv.state.erase("campfire")
	F.start()
	t.ok(not F.has("lamp") and F.left() == 0.0, "a save from before all this")


## Taken away under her, and in a fight.
func _leave() -> void:
	var h = F.add({"id": "test", "kind": "camp", "pos": at})
	F.sit(h.spot)
	await _until(func(): return ui.scr("dialogue").choosing, 6.0)
	h.remove()
	await _secs(0.3)
	t.ok(F.sitting.is_empty() and g.mode == "play" and g.sys("camera").rig == null, "a fire taken away puts her back on her feet")
	h = F.add({"id": "test", "kind": "camp", "pos": at})
	var foe = g.sys("combat").spawn("wolf", at + Vector3(6, 0, 0))
	foe.aggro = true
	await _secs(0.4)
	t.ok(not F.can_sit(h.spot), "nobody sits down in a fight")
	g.sys("combat").clear()
	await _secs(0.4)
	h.remove()


## A flame of hers on level ground.
func _own() -> void:
	var E = g.sys("elements")
	g.sys("combat").clear()
	var sky = g.sys("sky")
	sky.set_weather({"rain": 0.0})
	await _secs(0.4)
	E.note_own_fire(at)
	await _secs(0.8)
	t.ok(F.own.at.is_finite(), "a flame on level ground could be kept")
	t.ok(F.own.root == null, "nothing is built for it before she says so")
	F.own.keep()
	await _secs(0.7)
	t.ok(F.own.root != null and F.spots.size() == 1 and F.spots[0].kind == "own", "it burns in a ring of stones")
	t.ok(F.can_sit(F.spots[0]), "and she can sit down at it")
	P.teleport(at + Vector3(F.own.LEFT + 12.0, 0.2, 0.0))
	await _secs(0.8)
	t.ok(F.own.root == null and F.spots.is_empty(), "left behind it goes out")
	var steep := _steep()
	t.ok(not F.own.good(steep), "not on a slope")


## Who comes by which light, all lands, many evenings.
func _who() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var day := {}
	var dark := {}
	for i in 600:
		for land in Guest.WHO:
			if land not in ["day", "night"]:
				day[Guest.pick(land, false, rng)] = true
				dark[Guest.pick(land, true, rng)] = true
	t.ok(day.has("robin") and not day.has("owl") and not day.has("hedgehog"), "a robin by day, owl and hedgehog keep to the dark")
	t.ok(dark.has("owl") and dark.has("hedgehog") and not dark.has("robin"), "and by night the other way round")
	var known: Array = Guest.PLACE.keys()
	t.ok((day.keys() + dark.keys()).all(func(k): return k == "" or k in known), "every one of them knows how near it dares")


## Each comes from ahead, over the ground (the owl through the air), sits down by the fire looking into it, and goes again.
func _company() -> void:
	for kind: String in Guest.PLACE:
		var c = Guest.come(kind, at, Basis.IDENTITY)
		if c == null:
			t.ok(false, kind + " finds a way to the fire")
			continue
		var most := 0.0                                  # m a step: nobody jumps
		var high := 0.0
		var n := 0
		var last: Vector3 = c.node.global_position
		while not c.there and n < 3600:
			c.update(1.0 / 60.0)
			n += 1
			var p: Vector3 = c.node.global_position
			most = maxf(most, Vector2(p.x - last.x, p.z - last.z).length() if n > 1 else 0.0)
			high = maxf(high, p.y - W.height_at(p.x, p.z))
			last = p
		var to_fire: Vector3 = at - c.node.global_position
		t.ok(c.there and n < 1500, "%s is there after %.0f s" % [kind, n / 60.0])
		t.ok(absf(Vector2(to_fire.x, to_fire.z).length() - Guest.PLACE[kind][0].length()) < 0.12, "%s: as near as it dares" % kind)
		t.ok(absf(angle_difference(c.node.rotation.y, atan2(to_fire.x, to_fire.z))) < 0.1 and most < 0.09, "%s: its face to the flames, no leap on the way (%.3f m)" % [kind, most])
		t.ok(high > 1.5 if kind == "owl" else high < 0.02, "%s: %.1f m over the grass" % [kind, high])
		for i in 90:
			c.update(1.0 / 60.0)
		t.ok(absf(c.node.global_position.y - W.height_at(c.node.global_position.x, c.node.global_position.z)) < 0.02, kind + " sits on the ground")
		c.leave()
		for i in 2400:
			if c.node == null:
				break
			c.update(1.0 / 60.0)
		t.ok(c.node == null, kind + " is gone in the end")


# ---- small things ------------------------------------------------------------------------------------------------------

func _flat(near: Vector2) -> Vector3:
	for r in 40:
		for i in 12:
			var d := Vector2.from_angle(TAU * i / 12.0) * r * 6.0
			var p := Vector3(near.x + d.x, 0, near.y + d.y)
			p.y = W.height_at(p.x, p.z)
			var ok: bool = p.y > 2.0 and W.fit(p, 2.5, 2.4)
			for k in 8:
				var q := Vector2.from_angle(TAU * k / 8.0) * 2.2
				ok = ok and absf(W.height_at(p.x + q.x, p.z + q.y) - p.y) < 0.16
			if ok and not g.sys("combat").encounters.in_no_foes(p.x, p.z, 4.0):
				return p
	return Vector3(near.x, W.height_at(near.x, near.y), near.y)


func _steep() -> Vector3:
	for i in 4000:
		var p := Vector3(fmod(i * 137.0, 3000.0) - 1500.0, 0, fmod(i * 71.0, 1600.0) - 800.0)
		p.y = W.height_at(p.x, p.z)
		if p.y > 3.0 and absf(W.height_at(p.x + 1.7, p.z) - p.y) > 1.2:
			P.teleport(p + Vector3.UP)
			return p
	return Vector3.ZERO


func _press(n: int) -> void:
	ui.input.press("Digit%d" % n)


func _secs(s: float) -> void:
	for i in ceili(s * 60.0):
		await t.process_frame


func _until(f: Callable, s: float) -> void:
	for i in ceili(s * 60.0):
		if f.call():
			return
		await t.process_frame
