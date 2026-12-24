extends RefCounted

var E
var g
var t

func _talk() -> void:
	E.talk("nera")
	await t.frames(2)
	for i in 300:
		if not E.talking:
			break
		g.sys("ui").input.press("Space")
		await t.frames(3)
	t.ok(not E.talking, "the story conversation returns control")


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	E = g.sys("errands")
	var f = E.ferry
	var p = g.sys("player")
	var sv = g.sys("save")
	var c = g.sys("craft")
	var old := [sv.state.duplicate(true), sv.started, sv.disabled, g.mode, p.pos, p.on_broom]
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	sv.flags().erase(f.KEY)
	p.on_broom = false
	p.teleport(f.home + Vector3.LEFT)
	p.vel = Vector3.ZERO
	E.start()
	for i in 600:
		await t.process_frame
		if E.travellers.is_present("nera"):
			break
	t.ok(E.travellers.is_present("nera") and f.scene != null and f.boat != null, "boat and witness stream in together")
	var land = g.sys("world")
	t.ok(f.home.y > 0.0 and f.home.y < 0.6, "she stands on the shore, a step below the boards (%.2f)" % f.home.y)
	t.ok(land.height_at(f.boat.position.x, f.boat.position.z) < -0.8 and land.height_at(f.LOST.x, f.LOST.z) < 0.0, "the boat and the lamp are afloat")
	var middle: Vector2 = (f.HOME + f.ACROSS) * 0.5
	t.ok(land.height_at(middle.x, middle.y) < -1.5 and land.height_at(f.ACROSS.x, f.ACROSS.y) > 0.0, "open water, and a dry bank for the lamp that answers")
	t.eq(f.stage(), "seen", "a visit is not a promise")
	await _talk()
	t.eq(f.stage(), "promise", "conversation, no checklist")
	var snapshot = JSON.parse_string(JSON.stringify(sv.state))
	var origin: Vector3 = f.home + Vector3.UP * 1.2
	var dir: Vector3 = origin.direction_to(f.thread_point())
	for args in [["enemy", dir, false], ["player", -dir, false], ["player", dir, true]]:
		g.emit("spell:cast", {"caster": args[0], "pos": origin, "dir": args[1], "spell": "wind", "failed": args[2]})
		t.eq(f.route, "", "reject a miss / a failed cast / an enemy")
	g.sys("spells").cast("wind", "small", {"origin": origin, "dir": dir})
	t.eq(f.route, "wind", "a real gust reaches the light")
	await t.frames(35)
	t.ok(f.lamp.position.x < f.LOST.x and f.lamp.position.x > f.BOW.x and not f.done, "the light moves on water before its arrival")
	await t.frames(142)
	t.ok(f.done and f.reply.visible and f.stage() == "wind", "the opposite bank answers")
	var entry: Array = g.sys("travel_notes").journal()
	t.ok(entry.any(func(n): return n.id == f.KEY), "a memory, no additional main quest")
	sv.state = snapshot.duplicate(true)
	E.start(true)
	t.ok(f.available() and not f.reply.visible, "a save from before the gust restores the lamp")
	c.set_aim(origin + dir * 45.0)
	c.mode = "aim"
	c._update_aim()
	c.reel = c._find_reel()
	t.ok(c._pull_reel(), "a star thread catches a small object with open water beyond it")
	c._draw(0.01)
	t.ok(c._beam.visible, "a taut line follows it")
	await t.frames(122)
	t.eq(f.stage(), "thread", "the shorter aerial return is remembered separately")
	c.clear_aim()
	c.drop()
	sv.state = snapshot.duplicate(true)
	E.start(true)
	var w = g.sys("world")
	for i in 17:
		var x: float = f.HOME.x + i
		var z: float = f.HOME.y - 0.7
		var h: float = w.height_at(x, z)
		t.ok(h > 0.0 and absf(h - w.height_at(x + 0.5, z)) < 0.35, "dry shallow edge at %d" % i)
		t.ok(w.fit(Vector3(x, h, z)), "nothing in the way at %d" % i)
	p.teleport(Vector3(f.LOST.x, 0.25, f.LOST.z - 2.15))
	await t.frames(4)
	var it = g.sys("interact").current
	t.ok(it != null and it.prompt == g.t("client.ferry.pick"), "the actual dry footpath has a pickup")
	if it != null:
		it.on_interact.call()
	t.eq(f.stage(), "held", "walkers carry the lamp")
	sv.state = sv.sanitize_merge(sv.default_state(), JSON.parse_string(JSON.stringify(sv.state)))
	E.start(true)
	t.ok(not f.lamp.visible and not f.available(), "load with the lamp, no duplicate pickup")
	p.teleport(f.home + Vector3.LEFT)
	await t.frames(6)
	await _talk()
	t.ok(f.stage() == "walk" and f.done and f.reply.visible, "return by hand completes the same vignette")
	t.ok(not f.gust(origin, dir), "no repeated reward")
	sv.flags()[f.KEY] = "seen"
	E.start(true)
	f.take()
	sv.state = sv.sanitize_merge(sv.default_state(), JSON.parse_string(JSON.stringify(sv.state)))
	E.start(true)
	var leaf: Dictionary = load("res://ui/screens/menu/bookmark.gd").page()
	t.ok(f.carrying and leaf.aside == g.t("client.book.found") and leaf.side_at == null, "an unclaimed light gives only a clue")
	t.eq(leaf.things, g.t("client.book.carry", {"things": g.t("client.book.stray")}), "the owner is still a stranger")
	await _talk()
	t.ok(f.stage() == "walk" and not f.carrying, "the owner recognizes the light even without a prior promise")
	sv.state = old[0]
	sv.started = old[1]
	sv.disabled = old[2]
	g.mode = old[3]
	p.on_broom = old[5]
	p.teleport(old[4])
	E.start()
	await t.settle_crowds()
