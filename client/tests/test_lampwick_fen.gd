extends RefCounted
## The Lampwick Fen (systems/regions/places/lampwick_fen.gd): its pools hold still water that swimmers feel, the boards
## run from shore to shore and carry her, the giants stand; and after dark five lights can each be won their own way.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)
	var p = R.place("lampwick_fen")
	t.ok(p != null, "the fen is there")
	if p:
		var W = g.sys("world")
		var c := Vector3(p.C.x, p.level + 0.6, p.C.y)
		R.settle(c + Vector3(2600, 0, 0))
		var seen := Vector2i(p.draws, p.tris)
		R.settle(c)
		t.ok(p.near_state == 2 and p.awake, "it is built")
		t.ok(seen.x <= 6 and seen.y < 60000, "from afar it costs little (%d draws, %d triangles)" % [seen.x, seen.y])
		t.ok(p.tris < 260000 and p.draws < 50, "and near it (%d draws, %d triangles)" % [p.draws, p.tris])
		_water(t, g, W, p)
		await _walk(t, W, p)
		_lights(t, g, p)
		p.state().clear()
		p.begin()
	R.set_process(true)


func _water(t, g, W, p) -> void:
	var ws = g.sys("water")
	t.ok(p._sheet != null and ws != null, "its water lies there")
	t.ok(absf(ws.level_at(p.C.x + 24.0, p.C.y + 6.0) - p.level) < 0.001, "the tarn stands at the fen's level")
	t.ok(ws.is_water(p.C.x + 24.0, p.C.y + 6.0, p.level - 0.4), "and one gets wet in it")
	t.ok(not ws.is_water(-452.0, 150.0, 13.0) or W.height_at(-452.0, 150.0) < p.level, "no water where the ground stands above it")
	t.ok(ws.level_at(-430.0, 190.0) < 1.0, "the valley south of the rim stays dry (level %.1f)" % ws.level_at(-430.0, 190.0))
	# every wet cell's shore: ground above the level somewhere next to it, or more water: nothing stands on edge in the air
	var bad := 0
	for j in range(1, p._wet.size() / p._nx - 1):
		for i in range(1, p._nx - 1):
			if p._wet[j * p._nx + i] == 0:
				continue
			var x: float = p.OPEN.position.x + (i + 0.5) * p.CELL
			var z: float = p.OPEN.position.y + (j + 0.5) * p.CELL
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if p._wet[(j + d.y) * p._nx + i + d.x] == 0 and W.height_at(x + d.x * p.CELL * 0.5, z + d.y * p.CELL * 0.5) < p.level - 0.02:
					bad += 1
	t.ok(bad == 0, "the sheet ends in the ground everywhere (%d open edges)" % bad)


func _walk(t, W, p) -> void:
	t.ok(p.line.size() > 100 and p.line[0].x < -495.0 and p.line[-1].x > -243.0, "the boards run from shore to shore (%d points)" % p.line.size())
	var steep := 0.0
	var low := INF
	for way: PackedVector3Array in [p.line, p.spur]:
		for i in range(1, way.size()):
			var flat := Vector2(way[i].x - way[i - 1].x, way[i].z - way[i - 1].z).length()
			steep = maxf(steep, absf(way[i].y - way[i - 1].y) / flat)
			if i < way.size() - 3 and i > 3:
				low = minf(low, way[i].y - maxf(W.height_at(way[i].x, way[i].z), p.level))
	t.ok(steep < 0.36, "no step in them (%.2f at most)" % steep)
	t.ok(low > 0.10, "dry all the way (%.2f m above the wet at least)" % low)
	for q in [p.line[0], p.line[-1]]:
		t.ok(absf(q.y - W.height_at(q.x, q.z)) < 0.2, "they begin on the turf")
	for i in 3:
		await t.physics_frame
	var space = W.get_viewport().world_3d.direct_space_state
	var gaps := 0
	for way: PackedVector3Array in [p.line, p.spur]:
		for i in range(0, way.size() - 1, 3):
			var at := way[i].lerp(way[i + 1], 0.5)
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 1.0, 1))
			if not hit or absf(hit.position.y - at.y) > 0.14:
				gaps += 1
	t.ok(gaps == 0, "and they carry her (%d gaps)" % gaps)
	for i in p.RUSHES.size():
		var foot: Vector3 = p.Rush.axis(p.RUSHES[i], p.bed(), 0.0)
		t.ok(W.height_at(foot.x, foot.z) < p.level - 0.8, "rush %d stands in the water" % i)
		var least := INF
		for q in p.line:
			least = minf(least, Vector2(q.x - foot.x, q.z - foot.z).length())
		t.ok(least > float(p.RUSHES[i][3]) + 1.0, "and leaves the boards free (%.1f m)" % least)


## Runs the place's clock with her standing (or walking) somewhere.
func _run(p, s: float, from: Vector3, to := Vector3.INF, until := Callable()) -> bool:
	var n := int(s * 30.0)
	p._last = from
	for i in n:
		var at := from if to == Vector3.INF else from.lerp(to, float(i) / n)
		p.tick(1.0 / 30.0, at)
		p.drift(1.0 / 30.0)
		if until.is_valid() and until.call():
			return true
	return false


func _lights(t, g, p) -> void:
	var sky = g.sys("sky")
	var hour: float = sky.hour()
	p.state().clear()
	p.begin()
	sky.set_hour(12.0)
	p.begin()
	_run(p, 1.0, Vector3(p.C.x, p.level + 0.6, p.C.y))
	t.ok(p.wisps.all(func(w): return w.mode == "away"), "by day the lights are away")
	t.eq(p.lit[p.WICKS[0]], 0.0, "and five wicks are dark")
	p._pat(1)
	t.ok(p.singing.max() == 0.0, "nor do the frogs sing by day")
	sky.set_hour(21.0)
	p.begin()
	t.ok(p.wisps.all(func(w): return w.mode == "home"), "after dark all five are about")
	# caught: gusts in its own time
	var w: Dictionary = p.wisps[p.CAUGHT]
	var by := Vector3(p.WHIRL.x, p.level + 1.4, p.WHIRL.y + 12.0)
	var gust := {"spell": "wind", "team": "player", "pos": by, "dir": Vector3(0, 0, -1), "form": "small"}
	p._cast(gust)
	t.ok(not _run(p, 9.0, by, Vector3.INF, func(): return w.mode != "home"), "one gust does not free the caught one")
	var many := 0
	while w.mode == "home" and many < 12:
		if w.vel.z <= 0.3:
			p._cast(gust)
			many += 1
		_run(p, 0.5, by, Vector3.INF, func(): return w.mode != "home")
	t.ok(w.mode == "with" and many >= 2 and many <= 9, "a few in its own time do (%d)" % many)
	_run(p, 3.0, by)
	t.ok(w.at.distance_to(by) < 4.0, "and it stays with her")
	# playful: she runs, it comes
	w = p.wisps[p.PLAYFUL]
	var here := Vector3(p.HAUNT.x + 8.0, p.level + 0.6, p.HAUNT.y - 3.0)
	_run(p, 2.5, here, Vector3(p.HAUNT.x + 1.0, here.y, p.HAUNT.y))
	t.ok(w.mode == "home" and Vector2(w.at.x - p.HAUNT.x - 1.0, w.at.z - p.HAUNT.y).length() > 4.0, "the playful one flees from one who follows it")
	var from := Vector3(w.at.x + 6.0, here.y, w.at.z)
	t.ok(_run(p, 9.0, from, from + Vector3(46, 0, 0), func(): return w.mode == "with"), "and follows one who runs")
	# shy: nobody looks (headless has no view)
	w = p.wisps[p.SHY]
	var gate: Vector3 = p._gate_at()[0]
	t.ok(_run(p, 14.0, gate, Vector3.INF, func(): return w.mode == "with"), "the shy one comes while nobody looks")
	# afraid: lantern by lantern
	w = p.wisps[p.AFRAID]
	_run(p, 2.0, p._lamp_at[0])
	t.ok(w.mode == "home" and int(w.on) == 0, "the frightened one stays in its lantern")
	p._light(1)
	_run(p, 3.0, p._lamp_at[1])
	t.eq(int(w.on), 1, "a light ahead, and it goes there")
	_run(p, 24.0, p._lamp_at[1])
	t.eq(int(w.on), 0, "left alone in the dark it runs back")
	for i in range(1, p.LAMPS.size()):
		if i == 2:                                           # this one with a spell
			var o: Vector3 = p._lamp_at[1] + Vector3(0, 0.1, 0.4)
			p._cast({"spell": "fire", "team": "player", "pos": o, "dir": (p._lamp_at[2] - o).normalized(), "form": "small"})
			t.ok(p._burn[2] > 0.0, "a fire cast lights a lantern too")
		else:
			p._light(i)
		_run(p, 2.4, p._lamp_at[i])
	t.ok(w.mode == "up" or w.mode == "lit", "lit to the end it goes up by itself")
	# sleepy: three lodgings at once
	w = p.wisps[p.SLEEPY]
	var raft: Vector3 = p._raft_basis().origin
	p._pat(0)
	_run(p, 10.0, raft)
	p._pat(1)
	t.ok(p._choir < 0.0, "one after the other is no choir")
	p._pat(2)
	p._pat(0)
	t.ok(p._choir >= 0.0, "all three together are")
	t.ok(_run(p, 12.0, raft, Vector3.INF, func(): return w.mode == "with"), "the choir wakes the sleeper")
	# home
	t.eq(p.wisps.filter(func(q): return q.mode == "with").size(), 4, "four follow her")
	var mist: float = p._want_thick()
	_run(p, 18.0, p.on_line(p.C.x))
	t.ok(p.wisps.all(func(q): return q.mode == "lit"), "at the round they all go up")
	t.ok(bool(p.state().get("done", false)), "and it is done")
	t.ok(p._want_thick() < mist, "the mist sinks")
	_run(p, 4.0, p.on_line(p.C.x))
	t.ok(Array(p.lit).min() >= 1.0, "eleven wicks burn")
	sky.set_hour(12.0)
	p.begin()
	t.ok(Array(p.lit).min() >= 1.0, "and still do when the save comes back")
	# the gate
	p._tell()
	_run(p, 3.0, gate)
	t.ok(p._bar_up > 0.9, "a story lifts the bar")
	_run(p, 6.0, gate + Vector3(60, 0, 20))
	t.ok(p._bar_up < 0.05, "which comes down behind her")
	sky.set_hour(hour)
