extends RefCounted
## The Cinder Crown and the three places on its flanks (systems/regions/places/{cinder_crown, warmstone_bath, glass_slope,
## ink_cove}.gd): the wells take a cast's colour and the steam their mean, the three orders can be filled; the bath makes
## her whole; the glass rings blade by blade; the crab plays by the rules and can be beaten.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)
	_five(t)
	var W = g.sys("world")
	for id in ["cinder_crown", "warmstone_bath", "glass_slope", "ink_cove"]:
		var p = R.place(id)
		t.ok(p != null, "%s is there" % id)
		if p == null:
			continue
		var c := Vector3(float(p.row.centre[0]), 0, float(p.row.centre[1]))
		c.y = maxf(W.height_at(c.x, c.z), 0.0) + 1.0
		R.settle(c + Vector3(2600, 0, 0))
		var seen := Vector2i(p.draws, p.tris)
		R.settle(c)
		t.ok(p.near_state == 2 and p.awake, "%s is built" % id)
		t.ok(seen.x <= 6 and seen.y < 60000, "%s from afar: %d draws, %d triangles" % [id, seen.x, seen.y])
		var single := 0
		for mi in p.near_root.get_children():
			single += 1 if mi is MeshInstance3D else 0
		t.ok(p.tris < 230000 and single <= 26, "%s near by: %d single meshes, %d triangles" % [id, single, p.tris])
		match id:
			"cinder_crown": await _crown(t, g, W, p)
			"warmstone_bath": await _bath(t, g, W, p)
			"glass_slope": await _glass(t, g, W, p)
			"ink_cove": await _cove(t, g, W, p)
		p.state().clear()
		p.begin()
	R.set_process(true)


func _cast_at(p, i: int, spell: String) -> Dictionary:
	var l: Dictionary = p.lakes[i]
	var from: Vector3 = l.at + Vector3(l.r + 14.0, 12.0, 0.0)
	return {"spell": spell, "team": "player", "pos": from, "dir": Vector3(-1, -0.3, 0).normalized(), "form": ""}


func _live(p, her: Vector3, s: float) -> void:
	for i in int(s * 30.0):
		p.drift(1.0 / 30.0)
		p.tick(1.0 / 30.0, her)


func _crown(t, g, W, p) -> void:
	p.state().clear()
	p.begin()
	var ws = g.sys("water")
	for i in 3:
		var l: Dictionary = p.lakes[i]
		t.ok(absf(ws.level_at(l.at.x, l.at.z) - l.at.y) < 0.02, "well %d stands at its level" % i)
		var dry := 0
		for q in 48:                                         # nowhere may the painted disc end in the air
			var a := TAU * q / 48.0
			if W.height_at(l.at.x + cos(a) * (l.r + 9.0), l.at.z + sin(a) * (l.r + 9.0)) < l.at.y:
				dry += 1
		t.eq(dry, 0, "well %d is closed all round" % i)
	t.ok(p._vents.size() >= 20, "steam comes out of the ground (%d vents)" % p._vents.size())
	t.ok(p.struck({"spell": "charm", "team": "player", "pos": p.lakes[0].at, "dir": Vector3.RIGHT}).is_empty(), "only the elements colour a well")
	t.ok(p.struck({"spell": "fire", "team": "player", "pos": p.lakes[0].at + Vector3(200, 20, 0), "dir": Vector3.LEFT}).is_empty(), "too far away is too far")
	t.ok(p.struck({"spell": "fire", "team": "player", "pos": p.lakes[1].at + Vector3(46, 13, 0), "dir": Vector3.RIGHT}).is_empty(), "and so is looking the other way")
	# from the seat itself the nearest well can be reached
	var seat := Vector3(p.SEAT.x, W.height_at(p.SEAT.x, p.SEAT.y) + 1.4, p.SEAT.y)
	var way: Vector3 = p.lakes[1].at - seat
	t.eq(p.struck({"spell": "wind", "team": "player", "pos": seat, "dir": way.normalized()}).get("well", -1), 1, "from the seat a cast reaches the dawn well")
	for i in 3:
		var hit: Dictionary = p.struck(_cast_at(p, i, "fire"))
		t.eq(hit.get("well", -1), i, "a cast from its rim goes into well %d" % i)
		t.ok(Vector2(hit.at.x - p.lakes[i].at.x, hit.at.z - p.lakes[i].at.z).length() < p.lakes[i].r, "and strikes water")
	t.eq(p.answers(), -1, "the mountain's own colours fill no order")
	# every order can be filled with the spells she has early, in any order of the wells
	var from: Vector3 = seat
	var told := []
	for i in 3:
		var list: Array = p.ORDERS[i]
		for q in 3:
			g.emit("spell:cast", _cast_at(p, (q + i) % 3, list[q]))
		t.eq(p.wells.count(""), 0, "all three wells took theirs")
		t.ok(p.apart(p.mixed(), p.order(i)) < 0.01, "the mean is the colour ordered")
		_live(p, from, 16.0)
		t.eq(int(p.given[i]), 1, "order %d is filled" % i)
		told.append(p.state().given.duplicate())
	t.ok(p.apart(p.order(0), p.order(1)) > 0.15 and p.apart(p.order(1), p.order(2)) > 0.15 and p.apart(p.order(0), p.order(2)) > 0.15, "three colours nobody mixes up")
	t.ok(bool(p.state().get("done", false)), "with the third the place is done")
	t.ok(p._now.is_equal_approx(p._goal), "the steam has come to its colour")
	var had: Array = p.wells.duplicate()
	p.begin()
	t.eq(p.wells, had, "a save keeps the wells' colours")
	t.eq(p.given, [1, 1, 1], "and the orders")
	p.state()["wells"] = ["nonsense", 3, null]
	p.begin()
	t.eq(p.wells, ["", "", ""], "a save with rubbish in it is taken as untouched")


func _bath(t, g, W, p) -> void:
	var P = g.sys("player")
	t.eq(p._level.size(), 3, "three basins")
	t.ok(p._level[0].x > p._level[1].x + 0.8 and p._level[1].x > p._level[2].x + 0.8, "each lower than the last (%.1f, %.1f, %.1f)" % [p._level[0].x, p._level[1].x, p._level[2].x])
	for i in 3:
		var q: Array = p.BASINS[i]
		t.ok(absf(p._level[i].x - W.height_at(q[0], q[1])) < 0.9, "basin %d sits on its ground" % i)
	P.teleport(p._seat + Vector3(0, 0.3, 0))
	for i in 20:
		p.settle_shape()
		await t.physics_frame
	t.ok(absf(P.pos.y - p._seat.y) < 0.35, "the boards carry her (%.2f m off)" % (P.pos.y - p._seat.y))
	P.hp = P.max_hp * 0.3
	P.mana = P.max_mana * 0.2
	p._soak()
	t.ok(p._in > 0.0, "she sits down by the water")
	_live(p, P.pos, p.SOAK + 2.0)
	t.ok(P.hp > P.max_hp * 0.98 and P.mana > P.max_mana * 0.98, "a quarter of a minute makes her whole (%.0f, %.0f)" % [P.hp, P.mana])
	t.ok(p._whole and bool(p.state().get("done", false)), "and it is told once")
	P.teleport(p._seat + Vector3(9, 1.0, 9))
	_live(p, P.pos, 0.2)
	t.eq(p._in, 0.0, "it ends when she goes")
	for i in 3:
		t.ok(p._capy[i][0] != null and p._capy[i][0].position.distance_to(p._capy[i][1]) < 0.1, "bather %d is in its place" % i)


func _glass(t, g, W, p) -> void:
	t.eq(p._blade.size(), p.BLADES, "the wave has its blades")
	var tight := INF
	for i in p.BLADES:
		var c: Vector3 = p._blade[i][0]
		tight = minf(tight, c.y - W.height_at(c.x, c.z + 2.0))
	t.ok(tight > 3.0, "room to walk and fly under all of it (%.1f m)" % tight)
	t.eq(p.under(p._blade[4][0]), 4, "it knows which blade she is under")
	t.eq(p.under(p._blade[4][0] + Vector3(0, 40, 0)), -1, "and that she is over it")
	var her: Vector3 = p._blade[0][0]
	for i in p.BLADES * 4:                                   # through it at a broom's pace
		her = p._blade[mini(i / 4, p.BLADES - 1)][0]
		p.tick(1.0 / 30.0, her)
	t.ok(bool(p.state().get("done", false)), "flown through from end to end it is done")
	g.emit("spell:cast", {"spell": "wind", "team": "player", "pos": p._blade[3][0], "dir": Vector3.RIGHT, "form": ""})
	t.ok(p._run >= 0.0, "a gust plays it")
	_live(p, her, 2.5)
	t.ok(p._run < 0.0, "and is through")
	var c: Vector3 = p._blade[17][0]
	g.emit("spell:cast", {"spell": "fire", "team": "player", "pos": c, "dir": Vector3(0.2, 0, -1).normalized(), "form": ""})
	t.ok(p._warm > 0.9, "fire warms it")
	_live(p, her, p.COOLS + 1.0)
	t.eq(p._warm, 0.0, "it cools again")


func _cove(t, g, W, p) -> void:
	var P = g.sys("player")
	var low := INF
	var high := -INF
	for q: Vector3 in p._lie:
		low = minf(low, q.y)
		high = maxf(high, q.y)
	t.ok(low > 0.8 and high - low < 0.7, "the board lies dry and nearly level (%.2f to %.2f m)" % [low, high])
	p._clear()
	P.teleport(p._lie[40] + Vector3(0, 0.4, 0))
	P.yaw = 0.0
	for i in 5:
		await t.physics_frame
	_live(p, P.pos, 0.3)
	t.ok(p._aim >= 0, "a point lies before her feet")
	p._play()
	t.eq(p.board.count(1), 1, "a shell lies on the board")
	_live(p, P.pos, 9.0)
	t.eq(p.board.count(2), 1, "and the crab has answered")
	t.eq(p.turn, p.HERS, "it is her turn again")
	# a game she wins
	p.board = p.Five.fresh()
	for i in 4:
		p.board[3 * 9 + 1 + i] = 1
	p._aim = 3 * 9 + 5
	p.turn = p.HERS
	p._play()
	t.eq(p.turn, p.OVER, "five in a row ends the game")
	t.eq(int(p.state().get("wins", 0)), 1, "and it is counted")
	t.ok(bool(p.state().get("done", false)), "the first one is remembered")
	_live(p, P.pos, 10.0)
	t.eq(p.board.count(0), 81, "a wave has cleared the board")
	t.eq(p.turn, p.HERS, "for another")
	p.board[5] = 1
	p.board[6] = 2
	p._keep()
	p._restore()
	t.ok(p.board[5] == 1 and p.board[6] == 2 and p.board.count(0) == 79, "a game left lying is found as it was")


func _five(t) -> void:
	var Five = load("res://systems/regions/five.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var b: PackedByteArray = Five.fresh()
	t.ok(Five.won(b).is_empty(), "an empty board has no winner")
	for i in 5:
		b[(2 + i) * 9 + 6 - i] = 2
	t.eq(Five.won(b).size(), 5, "a slanting five counts")
	b = Five.fresh()
	for i in 4:
		b[4 * 9 + 2 + i] = 1
	b[4 * 9 + 1] = 2
	t.eq(Five.think(b, 2, 0.0, rng), 4 * 9 + 6, "even a careless crab stops a four")
	b = Five.fresh()
	for i in 4:
		b[7 * 9 + 2 + i] = 2
		b[1 * 9 + 2 + i] = 1
	t.ok(Five.think(b, 2, 1.0, rng) / 9 == 7, "and takes the win when it has one")
	# played out against somebody who takes care: the games end, and the careless crab loses some
	var lost := 0
	for n in 14:
		b = Five.fresh()
		var who := 1
		while Five.won(b).is_empty() and not Five.full(b):
			b[Five.think(b, who, 1.0 if who == 1 else 0.42, rng)] = who
			who = 3 - who
		if not Five.won(b).is_empty() and who == 2:
			lost += 1
	t.ok(lost >= 3, "a careful player beats the crab now and then (%d of 14)" % lost)
	print("  five in a row: the careful side won %d of 14" % lost)
