extends RefCounted
## The White Combs (docs/systems/regions.md): rain water between the dunes that does not run out into the sea, three
## courses a sand sledge can really sail, the wind plaited by flying through the six gaps, and the hamlet's five heaps.

const DT := 1.0 / 60.0


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)
	var W = g.sys("world")
	for id in ["white_combs", "buried_hamlet", "salt_sledges"]:
		var p = R.place(id)
		t.ok(p != null, "%s is there" % id)
		if p == null:
			R.set_process(true)
			return
		var c := Vector3(float(p.row.centre[0]), 0, float(p.row.centre[1]))
		c.y = maxf(W.height_at(c.x, c.z), 0.0) + 1.0
		R.settle(c + Vector3(-3000, 0, 0))
		var seen := Vector2i(p.draws, p.tris)
		R.settle(c)
		t.ok(p.near_state == 2 and p.awake, "%s is built" % id)
		t.ok(seen.x <= 6 and seen.y < 60000, "%s from afar: %d draws, %d triangles" % [id, seen.x, seen.y])
		for i in 400:
			if not p.settle_shape():
				break
		t.ok(p._body != null and p._body.get_child_count() > 0, "%s is solid" % id)
	var combs = R.place("white_combs")
	var home = R.place("buried_hamlet")
	combs.state().clear()
	home.state().clear()
	combs.begin()
	home.begin()
	_water(t, g, W, combs)
	_plait(t, g, combs)
	g.params["broom"] = true
	await _sail(t, g, W, combs)
	g.params.erase("broom")
	R.settle(Vector3(282, 8, 744))
	await _heaps(t, g, W, home)
	combs.state().clear()
	home.state().clear()
	combs.begin()
	home.begin()
	R.set_process(true)


## It stands at one height between the dunes, not on the beach, not in what lies open to the sea.
func _water(t, g, W, combs) -> void:
	var wet: PackedByteArray = combs.wet_cells()
	var n := 0
	var beach := 0
	for q in wet.size():
		if wet[q] == 0:
			continue
		n += 1
		var x: float = combs.X0 + (q % combs.NX) * combs.CELL
		var z: float = combs.Z0 + (q / combs.NX) * combs.CELL
		if z > 992.0 + 18.0 * sin(x / 130.0) + 12.0 * sin(x / 47.0) - 40.0:
			beach += 1
	var ha: float = n * combs.CELL * combs.CELL / 1e4
	t.ok(ha > 4.0 and ha < 14.0, "%.1f ha of rain water" % ha)
	t.eq(beach, 0, "none of it on the beach")
	var P = g.sys("player")
	t.ok(P.world_is_water(295.0, 756.0) and absf(P.water_surface_at(295.0, 756.0) - combs.LEVEL) < 0.2, "the hamlet's pool is water, %.2f m" % P.water_surface_at(295.0, 756.0))
	t.ok(not P.world_is_water(236.0, 716.0), "the dune is not")
	t.eq(combs._fins.size(), 7, "seven fins")
	for f: Dictionary in combs._fins:
		t.ok(W.height_at(f.x, f.z) < -0.5, "a fin stands in the sea")


## Seaward through one, landward through the next, from either end; whatever breaks that begins anew.
func _plait(t, g, combs) -> void:
	var P = g.sys("player")
	var was: bool = P.on_broom
	P.on_broom = true
	var heard := {"n": 0}
	var hear := func(e) -> void:
		if str(e.get("id", "")) == "white_combs":
			heard.n += 1
	g.on("region:done", hear)
	var pass_ := func(i: int, way: int) -> void:
		var p: Vector3 = combs._gaps[i].p
		var x: float = combs._lean(i, 30.0)
		combs._last = Vector3(x, 30.0, p.z - 6.0 * way)
		combs._weaving(0.2, Vector3(x, 30.0, p.z + 6.0 * way))
		combs._last = Vector3(x, 30.0, p.z + 6.0 * way)
	t.eq(combs._gaps.size(), 6, "six gaps")
	for i in 3:
		pass_.call(i, 1 if i % 2 == 0 else -1)
	t.eq(combs._woven, 3, "three strands over")
	pass_.call(3, 1)
	t.eq(combs._woven, 0, "twice the same way undoes it")
	pass_.call(5, -1)
	pass_.call(4, 1)
	pass_.call(3, -1)
	for i in 200:
		combs._last = Vector3(400, 60, 900)
		combs._weaving(0.1, Vector3(400, 60, 900))
	t.eq(combs._woven, 0, "it comes loose when she stays away")
	for i in 6:
		pass_.call(5 - i, 1 if i % 2 == 0 else -1)
	t.ok(combs._woven == 6 and heard.n == 1 and bool(combs.state().get("done", false)), "all six: plaited, told once")
	for i in 80:
		combs.drift(0.1)
	t.ok(combs._plait > 0.99, "and seen")
	P.on_broom = was
	g.off("region:done", hear)


## Each course, sailed by a hand that only steers for the next pair of poles.
func _sail(t, g, W, combs) -> void:
	var P = g.sys("player")
	var cam = g.sys("camera")
	var was: Vector3 = P.pos
	for c in combs.COURSES.size():
		var row: Dictionary = combs.COURSES[c]
		var from: Vector2 = row.from
		t.ok(W.ground_normal(from.x, from.y).y > 0.8, "course %s starts on ground she can stand on" % row.id)
		await t.frames(2)
		await t.physics_frame                        # the body moves by the step of the frame it is asked in
		combs._board(c)
		var s = combs.sail
		t.ok(s.riding and P.on_broom and P.broom.reins.is_valid(), "course %s: she sits on the sledge" % row.id)
		var hidden := 0
		var highest := 0.0
		var time := 0.0
		while s.riding and time < 130.0 and combs._on >= 0:
			var gate: Vector2 = row.way[mini(combs._next, row.way.size() - 1)]
			var want := atan2(gate.x - s._at.x, gate.y - s._at.z)
			var off := angle_difference(s._heading, want)
			combs._last = P.pos
			s.steer(DT, {"mx": clampf(-off * 2.4, -1.0, 1.0), "my": 1.0, "up": false, "down": false})
			combs._sailing(DT, P.pos)
			time += DT
			if P.pos.y < W.height_at(P.pos.x, P.pos.z) - 0.05:
				hidden += 1
			highest = maxf(highest, s.speed)
		var best := float(combs.state().get("best_" + str(row.id), 0.0))
		t.ok(best > 0.0, "course %s: she arrives (%.1f s, gate %d of %d, %d leaps, at most %.0f m/s)" % [row.id, best, combs._next, row.way.size(), s.leaps, highest])
		t.ok(best < float(row.par) * 1.35 and best > float(row.par) * 0.6, "course %s: its time to beat, %.0f s, is fair (%.1f)" % [row.id, row.par, best])
		var line: float = from.distance_to(row.way[-1])
		t.ok(highest < 26.0 and line / maxf(best, 1.0) < 15.0, "no short cut: %.1f m/s as the crow flies, the broom cruises at 15" % (line / maxf(best, 1.0)))
		t.eq(hidden, 0, "never under the sand")
		s.stop("ground")
		t.ok(not P.on_broom and not P.broom.reins.is_valid(), "and she gets off")
		combs._sailing(DT, P.pos)
	P.teleport(was)
	await t.frames(2)
	if cam:
		cam.snap()


func _heaps(t, g, W, home) -> void:
	t.eq(home._heap.size(), 5, "five heaps")
	for i in home.HEAPS.size():
		var h: Vector2 = home.HEAPS[i]
		var y: float = W.height_at(h.x, h.y)
		t.ok(y > home.RAIN + 0.1, "heap %d is dry (%.1f m)" % [i, y])
		t.ok(W.ground_normal(h.x, h.y).y > cos(0.75), "heap %d lies where she can stand" % i)
		t.ok(home._heap[i].node.visible and home._heap[i].solid != null, "heap %d is whole" % i)
	# from the sand into the belfry
	var best := -99.0
	for i in 48:
		var a := TAU * i / 48.0
		best = maxf(best, W.height_at(home.TOWER.x + sin(a) * 3.2, home.TOWER.z + cos(a) * 3.2))
	t.ok(best > home.SILL - 0.5, "the slope reaches the belfry's sill: %.2f of %.2f" % [best, home.SILL])
	# a wind cast at the first heap, hands for the others
	var h0 := Vector3(home.HEAPS[0].x, W.height_at(home.HEAPS[0].x, home.HEAPS[0].y), home.HEAPS[0].y)
	home._cast({"spell": "fire", "pos": h0 + Vector3(-6, 1, 0), "dir": Vector3(1, 0, 0)})
	t.ok(not home._found(0), "fire does not move sand")
	home._cast({"spell": "wind", "pos": h0 + Vector3(-6, 1, 0), "dir": Vector3(1, 0, 0)})
	t.ok(home._found(0) and home._heap[0].solid.disabled, "wind does")
	for i in range(1, 5):
		home._dig(i)
		home._dig(i)
	t.eq(home._count(), 5, "five things found")
	for i in 300:
		home.tick(0.02, h0)
	t.ok(not home._heap[0].node.visible and not home._heap[4].node.visible, "the sand has gone")
	home.state()["found"] = float(home.state()["found"])
	t.ok(home._found(4), "it is still so after a save")
	for key in ["dig", "look", "knock", "ring", "hello_1", "hello_2", "me_1", "hello_3", "hello_4", "none", "some_1", "some_2", "all_1", "me_2", "all_2", "again_1", "again_2", "lit",
			"about0", "about1", "about2", "about3", "about4", "found0", "found1", "found2", "found3", "found4"]:
		t.ok(g.has_text("regions.buried_hamlet." + key), "text " + key)
	t.ok(g.has_text("story.name.attic"), "the voice has a name")
	home._finish_it()
	t.ok(bool(home.state().get("done", false)) and home._vane.visible, "the whale is back on its tower")
	for i in 300:
		home.tick(0.02, h0)
	t.ok(home._lit > 0.99, "the lamps under water can burn")
	await t.frames(1)
