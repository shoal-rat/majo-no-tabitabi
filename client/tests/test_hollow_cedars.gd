extends RefCounted
## The Hollow Cedars and what belongs to them (docs/systems/regions.md): the Thousand-Ring, the light carried from stone to
## stone, the moss spring with its buried jar, the hammock wood.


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
	for id in ["thousand_ring", "hollow_cedars", "moss_spring", "hammocks"]:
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
		t.ok(p.tris < 170000 and single <= 20, "%s near by: %d single meshes, %d triangles" % [id, single, p.tris])
		t.ok(p._body != null and p._body.get_child_count() > 0, "%s is solid" % id)
		match id:
			"thousand_ring": await _tree(t, g, W, p)
			"hollow_cedars": await _relay(t, g, W, R, p)
			"moss_spring": await _jar(t, g, W, p)
			"hammocks": await _beds(t, g, W, p)
		p.state().clear()
		p.begin()
	R.set_process(true)


func _down(g, from: Vector3, long := 6.0) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * long)
	return g.sys("world").root.get_world_3d().direct_space_state.intersect_ray(q)


func _tree(t, g, W, p) -> void:
	for i in 4:
		await t.physics_frame
	var y: float = p._y
	t.ok(p.outer(1.0, 0.0) > p.inner(1.0, 0.0) + 0.8, "its wall is thick at the foot")
	# in through the door, on the level
	var way := Vector3(cos(p.DOOR), 0, sin(p.DOOR))
	var c := Vector3(p.C.x, y, p.C.y)
	var space: PhysicsDirectSpaceState3D = g.sys("world").root.get_world_3d().direct_space_state
	for side in [-0.7, 0.0, 0.7]:
		var off := Vector3(-way.z, 0, way.x) * float(side)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(c + way * 15.0 + off + Vector3(0, 1.2, 0), c + way * 3.2 + off + Vector3(0, 1.2, 0)))
		t.ok(hit.is_empty(), "nothing stands in its door (%.1f m aside)" % side)
	t.ok(not space.intersect_ray(PhysicsRayQueryParameters3D.create(c - way * 15.0 + Vector3(0, 1.2, 0), c + Vector3(0, 1.2, 0))).is_empty(), "its back is closed")
	# up the steps, each reachable from the one before, to the sill of the knot-hole
	var last := y
	var most := 0.0
	for i in 23:
		var u := (i + 0.5) / 23.0
		var s: Vector2 = p.stair(u)
		var at: Vector3 = p._on(s.x, p.inner(s.x, s.y) - 0.75, s.y + 1.4)
		var hit := _down(g, at, 3.0)
		if hit.is_empty():
			most = 9.0
			break
		most = maxf(most, absf(hit.position.y - y - s.y))
		last = hit.position.y
	t.ok(most < 0.45, "the steps carry her all the way (off by %.2f m at most)" % most)
	var low := 9.0
	for i in 40:                                             # and nothing hangs in her way
		var s: Vector2 = p.stair((i + 0.5) / 40.0)
		var foot: Vector3 = p._on(s.x, p.inner(s.x, s.y) - 0.75, s.y + 0.3)
		var over := space.intersect_ray(PhysicsRayQueryParameters3D.create(foot, foot + Vector3.UP * 4.0))
		low = minf(low, 4.0 if over.is_empty() else over.position.y - foot.y + 0.3)
	t.ok(low > 2.0, "with room over her head (%.2f m at least)" % low)
	var sill := _down(g, p._on(p.KNOT, p.inner(p.KNOT, p.DECK) - 0.75, p.DECK + 1.4), 3.0)
	t.ok(not sill.is_empty() and absf(sill.position.y - y - p.DECK) < 0.1 and sill.position.y - last < 0.6, "and end at the sill")
	var out: Vector3 = p._on(p.KNOT, p.outer(p.KNOT, p.DECK) + 1.7, p.DECK + 1.5)
	var hit := _down(g, out, 4.0)
	t.ok(not hit.is_empty() and absf(hit.position.y - y - p.DECK) < 0.35, "outside lies the fungus one can stand on")
	t.ok(p._hung or W.grove == null, "trees grow on its limbs")
	for i in p.READ.size():
		t.ok(g.has_text("regions.thousand_ring.ring%d" % i), "ring %d has a story" % i)
	var was: int = p._read
	p._ring()
	t.eq(p._read, (was + 1) % p.READ.size(), "the next ring comes after it")
	p.light()
	for i in 14 * 30:
		p.tick(1.0 / 30.0, c)
	t.ok(p.lit(), "the light stays in it")
	t.ok((p.bark.get_shader_parameter("lit") as Vector2).x > 1.0, "up to its tip")


func _relay(t, g, W, R, p) -> void:
	var P = g.sys("player")
	t.ok(p.at.size() >= 20 and p.at.size() <= 31, "stones all the way up (%d)" % p.at.size())
	var gap := 0.0
	for i in range(1, p.at.size()):
		gap = maxf(gap, p.at[i].distance_to(p.at[i - 1]))
	t.ok(gap < 72.0, "none too far from the last (%.0f m)" % gap)
	t.ok(p.at[-1].distance_to(p.door()) < 60.0, "the last is near the tree (%.0f m)" % p.at[-1].distance_to(p.door()))
	for i in p.IN_BROOK:
		t.ok(W.height_at(p.at[i].x, p.at[i].z) < 0.3, "stone %d stands in the brook" % i)
	for i in 3:
		await t.physics_frame
	var soft := range(p.at.size()).filter(func(i: int) -> bool: return absf(_down(g, p.at[i] + Vector3(0, 4, 0)).get("position", Vector3.ZERO).y - p.at[i].y) > 0.45)
	t.ok(soft.is_empty(), "every one of them holds her (%s do not)" % [soft])
	p.state().clear()
	p.begin()
	var tree = R.place("thousand_ring")
	tree.state().clear()
	P.teleport(p.at[0] + Vector3(0, 0.3, 0))
	var her: Vector3 = p.at[0]
	p.take()
	t.ok(p.carrying(), "the light comes along")
	# standing still it goes back
	for i in int((p.HOLD + 2.0) * 30.0):
		p.tick(1.0 / 30.0, her)
	t.ok(not p.carrying() and p.last == 0, "it does not stay for ever")
	# from stone to stone, at a run and at a walk: the banks wind, and one wades now and then
	for q: Array in [["a runner", 8.5, 1.2], ["a walker", 5.5 * 0.84, 1.35]]:
		p.state().clear()
		p.begin()
		p.take()
		var s := 0.0
		for i in range(1, p.at.size()):
			var from: Vector3 = p.at[i - 1]
			var to: Vector3 = p.at[i]
			var n := int(from.distance_to(to) * float(q[2]) / float(q[1]) * 30.0)
			for k in n:
				p.tick(1.0 / 30.0, from.lerp(to, (k + 1.0) / n) - Vector3.UP)
				s += 1.0 / 30.0
			if not p.carrying():
				break
			t.ok(p.last >= i, "stone %d has taken it" % i) if i % 5 == 0 else null
		t.ok(p.carrying() and p.last == p.at.size() - 1, "%s brings it to the last stone (%.0f s)" % [q[0], s])
	var brook: Array = p.brook()
	var missed := []
	for i in p.IN_BROOK:                                    # a stone takes it from the path along either bank
		var m: Vector3 = p.along(brook, 50.0 + i * p.GAP)
		var n: Vector3 = p.along(brook, 52.0 + i * p.GAP) - p.along(brook, 48.0 + i * p.GAP)
		n = Vector3(-n.z, 0, n.x).normalized() * (m.y + 1.5)
		for side: float in [-1.0, 1.0]:
			var walk := Vector3(m.x, 0, m.z) + n * side
			if i and Vector2(walk.x - p.at[i].x, walk.z - p.at[i].z).length() > p.REACH - 0.8:
				missed.append(i)
	t.ok(missed.is_empty(), "and none is out of reach from either bank (%s)" % [missed])
	t.ok(int(p.state().get("n", 0)) == p.at.size() - 1, "how far it came is kept")
	var last: Vector3 = p.at[-1]
	for q in 200:
		if p.state().get("done", false):
			break
		p.tick(1.0 / 30.0, last.lerp(p.door(), minf(1.0, q / 100.0)))
	t.ok(bool(p.state().get("done", false)), "and to the tree")
	for i in 14 * 30:
		tree.tick(1.0 / 30.0, p.door())
	t.ok(tree.lit(), "which keeps it")
	t.ok(p._lamps.size() == 32 and p._want(5) > 0.5, "the stones shine from now on")
	# halfway: it waits where it was let go
	p.state().clear()
	p.state()["n"] = 7
	p.begin()
	t.eq(p.last, 7, "it waits at the stone it had come to")
	tree.state().clear()
	tree.begin()
	# the fallen cedar carries her and can be looked through
	for i in 3:
		await t.physics_frame
	var mid: Vector3 = (p.LOG[0] as Vector3).lerp(p.LOG[1], 0.5)
	var hit := _down(g, mid + Vector3(0, 5.0, 0), 5.0)
	t.ok(not hit.is_empty() and hit.position.y > mid.y + 1.0, "one walks across on its back")


func _jar(t, g, W, p) -> void:
	var ws = g.sys("water")
	t.ok(absf(ws.level_at(p.C.x, p.C.y) - p.level) < 0.02, "the pool stands at its level")
	t.ok(W.height_at(p.C.x, p.C.y) < p.level - 0.25, "and has a bottom")
	for i in 3:
		await t.physics_frame
	var soft := []
	for i in 9:
		var a := lerpf(-2.9, -0.35, i / 8.0)
		var foot: Vector3 = p.on_ground(p.C.x + cos(a) * (p.R + 2.4), p.C.y + sin(a) * (p.R + 2.4))
		if _down(g, foot + Vector3(0, 5, 0)).get("position", Vector3.ZERO).y < foot.y + 0.45:
			soft.append(i)
	t.ok(soft.is_empty(), "the boulders it comes out of are solid (%s are not)" % [soft])
	for i in 4:
		p.pour()
		for q in 8 * 30:
			p.tick(1.0 / 30.0, Vector3(p.JAR.x, p.level, p.JAR.y))
		t.ok(p._t < 0.0, "ladle %d is back on its stone" % i)
	t.eq(int(p.state().get("heard", 0)), 15, "four ladles, four lines")
	t.ok(bool(p.state().get("done", false)), "the tune is whole")
	for i in 4:
		t.ok(g.sys("audio").has("jar_song_%d" % (i + 1)), "line %d has a voice" % i)


func _beds(t, g, W, p) -> void:
	var P = g.sys("player")
	t.eq(p.trees.size(), 5, "five trees")
	for i in 5:
		var q: Vector3 = p.trees[i][0]
		t.ok(absf(W.height_at(q.x, q.z) - q.y) < 0.2, "tree %d stands on the ground" % i)
	for i in 4:
		await t.physics_frame
	for i in p.beds.size():
		p.lie(i)
		await t.physics_frame
		t.ok(P.pos.distance_to(p.beds[i][0]) < 0.6, "bed %d holds her (%.2f m off)" % [i, P.pos.distance_to(p.beds[i][0])])
		p.tick(0.1, P.pos)
		t.eq(p._in, i, "and she stays")
		P.teleport(p.beds[i][0] + Vector3(6, 0, 0))
		p.tick(1.0, P.pos)
		t.eq(p._in, -1, "until she gets up")
