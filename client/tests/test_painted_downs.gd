extends RefCounted
## The Painted Downs (docs/systems/regions.md): eight earths to find, eight vats to pour them into, cloth that takes the
## colour everywhere at once, and the course of cloth gates for the broom.

const Dyes := preload("res://systems/regions/dyes.gd")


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
	for id in ["painted_downs", "dye_yard"]:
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
		t.ok(p._body != null and p._body.get_child_count() > 0, "%s is solid" % id)
	var downs = R.place("painted_downs")
	var yard = R.place("dye_yard")
	downs.state().clear()
	yard.state().clear()
	Dyes.show()
	_earths(t, g, W, downs, yard)
	await _course(t, g, W, downs)
	await _dye(t, g, downs, yard)
	downs.state().clear()
	yard.state().clear()
	Dyes.show()
	R.set_process(true)


## All eight can be reached on foot or from the broom, none in the water, none under a slope she slides off.
func _earths(t, g, W, downs, yard) -> void:
	t.eq(downs._pockets.size(), 8, "eight earths")
	var ledge: Array = downs.row.get("ledge", [])
	t.ok(ledge.size() > 100, "the Spindle has its ledge")
	var worst := 0.0
	for i in downs._pockets.size():
		var p: Vector3 = downs._pockets[i]
		t.ok(p.y > 0.4, "earth %d is dry (%.1f m)" % [i, p.y])
		var stand := false                                   # somewhere within reach she stands without sliding
		for q in 16:
			var a := TAU * q / 16.0
			for r in [0.0, 1.0, 1.9]:
				var x: float = p.x + cos(a) * r
				var z: float = p.z + sin(a) * r
				stand = stand or (W.ground_normal(x, z).y > cos(0.80) and absf(W.height_at(x, z) - p.y) < 1.6)
		t.ok(stand, "a place to stand by earth %d" % i)
	var clay := 0.0                                       # the slope along the Slot leaves each of them open
	for v: Vector3 in downs.near_root.get_node("talus").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		for p: Vector3 in downs._pockets:
			if Vector2(v.x - p.x, v.z - p.z).length() < 1.1:
				clay = maxf(clay, v.y - W.height_at(v.x, v.z))
	t.ok(clay < 0.3, "no fallen clay on an earth (%.2f m)" % clay)
	var from := 0
	while Vector2(float(ledge[from][0]) - 1375.0, float(ledge[from][2]) - 692.0).length() > 9.0 and from < ledge.size() - 2:
		from += 1
	t.ok(ledge.size() - from > 100, "the way joins it below its last two turns")
	for i in range(from, ledge.size() - 1):
		var a := Vector3(ledge[i][0], ledge[i][1], ledge[i][2])
		var b := Vector3(ledge[i + 1][0], ledge[i + 1][1], ledge[i + 1][2])
		worst = maxf(worst, absf(W.height_at(b.x, b.z) - W.height_at(a.x, a.z)) / maxf(0.5, Vector2(b.x - a.x, b.z - a.z).length()))
	t.ok(worst < 0.80, "the ledge can be walked: steepest %.2f" % worst)
	for i in 8:
		var v: Vector3 = yard._vat(i)
		t.ok(absf(W.height_at(v.x, v.z) - v.y) < 0.12, "vat %d stands on level ground" % i)
		for id in ["regions.painted_downs.colour%d" % i, "regions.dye_yard.hint%d" % i]:
			t.ok(g.has_text(id), id + " has its text")


## Gate to gate: none too far, none blocked by a hill, and a ride through all of them is timed.
func _course(t, g, W, downs) -> void:
	var gates: Array = downs._gates
	t.ok(gates.size() >= 14, "%d gates" % gates.size())
	var long := 0.0
	var blocked := 0
	for i in gates.size():
		var a: Vector3 = gates[i].p
		t.ok(a.y - maxf(W.height_at(a.x, a.z), 0.0) > 2.2, "gate %d has room under it" % i)
		if i:
			var b: Vector3 = gates[i - 1].p
			var d := a.distance_to(b)
			long += d
			t.ok(d > 10.0 and d < 62.0, "gate %d is %.0f m from the one before" % [i, d])
			for q in 12:
				var m := b.lerp(a, (q + 0.5) / 12.0)
				if W.height_at(m.x, m.z) > m.y - 0.8:
					blocked += 1
	t.ok(blocked == 0, "the line from gate to gate is free (%d of %d places are not)" % [blocked, gates.size() * 12])
	t.ok(long > 380.0 and long < 800.0, "the course is %.0f m long" % long)
	var P = g.sys("player")
	var was: bool = P.on_broom
	P.on_broom = true
	# a ride straight through
	downs._last = Vector3.ZERO
	var from: Vector3 = gates[0].p - gates[0].dir * 6.0
	downs.tick(0.05, from)
	for i in gates.size():
		downs.tick(0.4, gates[i].p - gates[i].dir * 1.0)
		downs.tick(0.4, gates[i].p + gates[i].dir * 1.0)
	var st: Dictionary = downs.state()
	t.ok(float(st.get("best", 0.0)) > 1.0, "the ride is timed (%.1f s)" % float(st.get("best", 0.0)))
	t.eq(downs._next, -1, "and over")
	# one that breaks off
	downs._last = Vector3.ZERO
	downs.tick(0.05, from)
	downs.tick(0.2, gates[0].p + gates[0].dir)
	t.eq(downs._next, 1, "a new ride")
	for i in 30:
		downs.tick(0.5, gates[0].p + Vector3(0, 30, 0))
	t.eq(downs._next, -1, "it ends when she flies elsewhere")
	P.on_broom = was
	await t.frames(1)


func _dye(t, g, downs, yard) -> void:
	var got := {"done": 0}
	var hear := func(e) -> void:
		if str(e.get("id", "")) == "painted_downs":
			got.done += 1
	g.on("region:done", hear)
	yard.pour(0)
	t.eq(Dyes.count("dyed"), 0, "nothing to pour yet")
	for i in 8:
		downs._take(i)
		downs._take(i)
	t.eq(Dyes.count("found"), 8, "eight found, each once")
	yard.pour(3)
	t.eq(Dyes.count("dyed"), 1, "one is dyed")
	for i in 20:
		await t.frames(1)
		Dyes.climb(0.25)
	t.ok(Dyes._have[3] > 0.6 and Dyes._have[2] == 0.0, "it climbs in the cloth, and only there")
	for i in 8:
		yard.pour(i)
	t.ok(Dyes.count("dyed") == 8 and got.done == 1 and bool(downs.state().get("done", false)), "all eight: the region is hers, told once")
	# a save keeps numbers as floats
	downs.state()["dyed"] = float(downs.state()["dyed"])
	t.ok(Dyes.has("dyed", 7), "it is still so after a save")
	g.off("region:done", hear)
