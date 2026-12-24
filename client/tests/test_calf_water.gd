extends RefCounted
## The Calf Water (docs/systems/regions.md): the arch one can walk and fly under, the five lost things from the water to
## the shelf, a tower that falls, the seals' rink with its stones and its rival.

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
	for id in ["calf_water", "seal_rink"]:
		var p = R.place(id)
		t.ok(p != null, "%s is there" % id)
		if p == null:
			R.set_process(true)
			return
		var c := Vector3(float(p.row.centre[0]), 0, float(p.row.centre[1]))
		c.y = maxf(W.height_at(c.x, c.z), 0.0) + 1.0
		R.settle(c + Vector3(0, 0, 3000))
		var seen := Vector2i(p.draws, p.tris)
		R.settle(c)
		t.ok(p.near_state == 2 and p.awake, "%s is built" % id)
		t.ok(seen.x <= 6 and seen.y < 60000, "%s from afar: %d draws, %d triangles" % [id, seen.x, seen.y])
		var single := 0
		var most := 0
		for mi in p.near_root.get_children():
			if mi is MeshInstance3D:
				single += 1
				most += mi.mesh.surface_get_array_index_len(0) / 3
		t.ok(most < 90000 and single <= 20, "%s near by: %d single meshes, %d triangles" % [id, single, most])
		for i in 600:
			if not p.settle_shape():
				break
		t.ok(p._body != null and p._body.get_child_count() > 0, "%s is solid" % id)
		p.state().clear()
		p.begin()
	for key in ["book_0", "book_1", "book_2", "book_3", "book_4", "book_5", "book_her", "book_left", "book_last", "book_last_her", "answer_0", "answer_1", "answer_2", "answer_her", "ledger", "stove", "answer", "cradle", "not_here", "winch_unread", "arch", "got_bag", "got_watch", "got_lamp", "got_sledge", "got_bell", "all_home"]:
		t.ok(g.has_text("regions.calf_water." + key), "text regions.calf_water.%s" % key)
	for key in ["play", "push", "rules", "rival", "end", "blank", "won", "lost", "draw", "left"]:
		t.ok(g.has_text("regions.seal_rink." + key), "text regions.seal_rink.%s" % key)
	await t.physics_frame
	await t.physics_frame
	var calf = R.place("calf_water")
	_arch(t, W, calf)
	_waters(t, W, calf)
	_finds(t, g, W, calf)
	_tower(t, calf)
	_rink(t, g, R.place("seal_rink"))
	calf.state().clear()
	R.place("seal_rink").state().clear()
	calf.begin()
	R.set_process(true)


func _hit(W, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.hit_back_faces = true
	return W.root.get_world_3d().direct_space_state.intersect_ray(q)


## Its deck is one walk from the glacier to the tower at the end, and a broom goes through below.
func _arch(t, W, calf) -> void:
	var line: PackedVector3Array = calf.arch_line()
	var last := Vector3.ZERO
	var worst := 0.0
	var holes := 0
	for i in 60:
		var u := 1.0 + 8.4 * i / 59.0
		var c := line[int(u)].lerp(line[int(u) + 1], u - int(u))
		var hit := _hit(W, c + Vector3.UP * 14.0, c - Vector3.UP * 2.0)
		if hit.is_empty():
			holes += 1
			continue
		if i and last != Vector3.ZERO:
			worst = maxf(worst, absf(hit.position.y - last.y) / maxf(0.2, Vector2(hit.position.x - last.x, hit.position.z - last.z).length()))
		last = hit.position
	t.eq(holes, 0, "the arch bears her all the way")
	t.ok(worst < 1.2, "nowhere too steep to walk (%.2f)" % worst)
	var foot := line[1]
	var hit := _hit(W, foot + Vector3.UP * 14.0, foot - Vector3.UP * 2.0)
	t.ok(not hit.is_empty() and absf(hit.position.y - W.height_at(foot.x, foot.z)) < 0.55, "one steps onto it from the ice (%.2f m)" % (hit.position.y - W.height_at(foot.x, foot.z) if not hit.is_empty() else 99.0))
	for y in [6.0, 14.0, 22.0]:
		t.ok(_hit(W, Vector3(70, y, -1303), Vector3(-20, y, -1303)).is_empty(), "the way through under it is open at %d m" % int(y))


func _waters(t, W, calf) -> void:
	for b: Array in calf.BERGS:
		t.ok(W.height_at(b[0], b[1]) < -4.0, "a berg floats at %d, %d (%.1f m)" % [b[0], b[1], W.height_at(b[0], b[1])])
		t.ok(absf(b[0] - 30.0) > b[2] + 14.0 or b[1] > -1270.0 or b[1] < -1340.0 - b[2], "none stands under the arch")
	for f: Dictionary in calf.FINDS:
		t.ok(W.height_at(f.at.x, f.at.y) < -calf.DRY and not calf._in_berg(f.at, 1.8), "%s drifts in open water" % f.id)
	t.ok(W.height_at(calf.SLIP[1].x, calf.SLIP[1].z) < -1.0 and W.height_at(calf.SLIP[0].x, calf.SLIP[0].z) > 1.0, "the slip reaches from the shore into the water")
	var desk: Vector3 = calf._hut_at()
	t.ok(W.ground_normal(desk.x, desk.z).y > 0.9, "the hut stands on level sand")


## Pushed about at random they keep to the water; pushed the right way they come home.
func _finds(t, g, W, calf) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var away := Vector3(0, 60, -1600)
	var bad := 0
	var where := ""
	for step in 60 * 50:
		if step % 70 == 0:
			for f: Dictionary in calf.finds:
				f.v += Vector2.from_angle(rng.randf() * TAU) * 7.0
		calf.tick(DT, away)
		for f: Dictionary in calf.finds:
			if f.state == "drift" and (W.height_at(f.at.x, f.at.y) > -0.5 or calf._in_berg(f.at, -2.0)):
				bad += 1
				where = "%s at %.0f, %.0f, %.1f m deep" % [f.id, f.at.x, f.at.y, -W.height_at(f.at.x, f.at.y)]
	t.eq(bad, 0, "whichever way they are pushed, they stay in the water %s" % where)
	calf.state().clear()
	calf.begin()
	var told := {"n": 0}
	var hear := func(e) -> void:
		if e is Dictionary and str(e.get("id", "")) == "calf_water":
			told.n += 1
	g.on("region:done", hear)
	var slip := Vector2(calf.SLIP[1].x, calf.SLIP[1].z)
	for i in calf.FINDS.size():
		var f: Dictionary = calf.finds[i]
		var time := 0.0
		var next := 0.0
		while f.state == "drift" and time < 150.0:
			if time >= next:
				next = time + 1.6
				var to: Vector2 = (slip - f.at).normalized()
				var at: Vector2 = f.at - to * 6.0
				calf._cast({"spell": "wind", "team": "player", "pos": Vector3(at.x, 1.5, at.y), "dir": Vector3(to.x, 0, to.y), "form": "small"})
			calf.tick(DT, away)
			time += DT
		t.eq(f.state, "haul", "%s: the hook catches it after %.0f s of wind" % [f.id, time])
		for n in 260:
			calf.tick(DT, away)
		t.eq(f.state, "cradle", "%s: hauled up the slip" % f.id)
		var top: Vector3 = f.node.position
		t.ok(top.y > W.height_at(top.x, top.z) + 0.6, "%s: lies in the cradle, not in the sand" % f.id)
		calf._cast({"spell": "fire", "team": "player", "pos": top + Vector3(6, 0.5, 0), "dir": Vector3(-1, 0, 0), "form": "small"})
		for n in 170:
			calf.tick(DT, away)
		t.ok(f.state == "home" and calf._home(i) and calf._shelf[i].visible and not f.node.visible, "%s: thawed, on the shelf" % f.id)
	t.ok(calf._all_home() and told.n == 1 and calf._song.size() > 20, "all five: told once, and the ice sings")
	calf.state()["posted"] = calf.today()
	t.ok(not calf._answer_there(), "no answer on the same day")
	calf.state()["posted"] = calf.today() - 1
	t.ok(calf._answer_there(), "an answer on the next")
	for i in 700:
		calf.drift(DT)
	t.ok(calf._show > 0.9, "northern lights once they are home")
	g.off("region:done", hear)


func _tower(t, calf) -> void:
	var l: Dictionary = calf._loose[0]
	l.t = 0.0
	l.said = 0
	var low := 1e9
	var high := -1e9
	for i in 60 * 56:
		if l.t >= 0.0:
			calf._fall_on(l, DT)
		if l.t > 8.0 and l.t < 30.0:
			var up: Vector3 = l.node.transform * Vector3(0, l.high * 0.5, 0)
			low = minf(low, up.y)
			high = maxf(high, up.y)
	t.ok(low > -7.0 and high < 7.0, "a fallen tower lies in the water (%.1f to %.1f m)" % [low, high])
	t.ok(not l.node.visible, "and melts away")


func _rink(t, g, rink) -> void:
	var clear := true
	for i in 47:
		for s in [-3.6, 0.0, 3.6]:
			var p: Vector2 = rink.off_sheet(Vector2(i - 1.0, s))
			clear = clear and rink._wet(p.x, p.y)
	t.ok(clear, "the whole sheet is ice")
	var s: Dictionary = rink.stones[0]
	var run_one := func(far_: float, gust: bool) -> float:
		for o: Dictionary in rink.stones:
			o.live = false
		s.live = true
		s.at = rink.off_sheet(Vector2(0.55, 0.0))
		rink._let_go(s, rink.way(), far_)
		var n := 0
		while rink.slide(DT) and n < 3000:
			n += 1
			if gust and n == 60:
				rink._gust({"spell": "wind", "team": "player", "pos": Vector3(s.at.x, 1, s.at.y), "dir": Vector3(rink.way().x, 0, rink.way().y), "form": "small"})
		return rink.on_sheet(s.at).x - 0.55
	var plain: float = run_one.call(33.0, false)
	t.ok(absf(plain - 33.0) < 0.6, "a stone goes as far as the ring said (%.1f of 33 m)" % plain)
	var blown: float = run_one.call(33.0, true)
	t.ok(blown > plain + 1.0 and blown < plain + 9.0, "a gust carries it on (%.1f m more)" % (blown - plain))
	# two of them knock
	var o: Dictionary = rink.stones[1]
	s.live = true
	o.live = true
	s.at = rink.off_sheet(Vector2(10, 0))
	o.at = rink.off_sheet(Vector2(12, 0.1))
	s.v = rink.way() * 4.0
	o.v = Vector2.ZERO
	rink.phase = rink.RUN
	var before := 4.0
	for i in 40:
		rink.slide(DT)
	t.ok(o.v.length() + s.v.length() < before and o.v.length() > 1.5 and s.v.length() < 1.2, "the struck stone takes the way over (%.1f, %.1f)" % [s.v.length(), o.v.length()])
	# how well the seal throws
	rink._dice.seed = 9
	var sum := 0.0
	var inside := 0
	for i in 40:
		for q: Dictionary in rink.stones:
			q.live = false
		o.live = true
		o.at = rink.off_sheet(Vector2(0.55, 0.0))
		rink._first = 1
		rink.thrown = 0
		rink._seal_throws()
		var n := 0
		while rink.slide(DT) and n < 3000:
			n += 1
		var d: float = o.at.distance_to(rink.HOUSE) if o.live else 5.0
		sum += minf(d, 5.0)
		inside += 1 if d < 2.4 else 0
	t.ok(sum / 40.0 > 0.6 and sum / 40.0 < 2.0 and inside > 24, "the seal is good, not perfect: %.2f m on average, %d of 40 in the rings" % [sum / 40.0, inside])
	# a whole game: she throws straight to the middle
	rink.phase = rink.IDLE
	rink.state().clear()
	rink.use()
	t.eq(rink.phase, rink.AIM, "she begins")
	var time := 0.0
	var here := Vector3(rink.HACK.x + 1.0, 0.5, rink.HACK.y)
	while rink.phase != rink.IDLE and time < 400.0:
		if rink.phase == rink.AIM:
			rink._let_go(rink._running(), (rink.HOUSE - rink.off_sheet(Vector2(0.55, 0))).normalized(), 33.2)
		rink.tick(DT, here)
		time += DT
	t.ok(rink.phase == rink.IDLE and int(rink.state().get("played", 0)) == 1, "a game of three ends comes to its end (%.0f s, %d to %d)" % [time, rink.score[0], rink.score[1]])
	t.ok(rink.score[0] + rink.score[1] > 0, "somebody has scored")
	t.ok(rink.seals.size() == 5, "five seals")
