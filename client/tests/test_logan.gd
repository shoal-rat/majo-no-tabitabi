extends RefCounted
## The five tors with a rocking stone (systems/regions/places/logan.gd): each knocks its own number, they wake in the
## order of their numbers and only so, and at sunset the woken ones count themselves.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)                                     # she stays at home: nothing may be put away behind her back
	var five: Array = []
	for i in 5:
		five.append(R.place("logan_%d" % (i + 1)))
	t.ok(not five.has(null), "five of them")
	if not five.has(null):
		_apart(t, g, R)
		await _stand(t, g, R, five)
		_count(t, R, five)
		_wake(t, R, five)
		_sunset(t, R, five)
	for p in five:
		p.state().clear()
		p.begin()
	R.set_process(true)


## Nothing of the regions is built on a page trial: a tor stood on the earth's, its ring of stones and its marker in the rock.
func _apart(t, g, R) -> void:
	for d: Dictionary in g.data("wilds").PAGE_SITES:
		var near := INF
		var who := ""
		for id: String in R.places:
			var row: Dictionary = R.places[id].row
			if row.has("site"):
				var l := Vector2(row.site[0], row.site[1]).distance_to(Vector2(d.x, d.z))
				if l < near:
					near = l
					who = id
		t.ok(near > 20.0, "%s has its ground to itself (%s, %.0f m)" % [d.id, who, near])


func _live(p, seconds: float) -> void:
	for i in int(seconds * 30.0):
		p.drift(1.0 / 30.0)


func _floor(W, x: float, z: float, from: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, from - 90.0, z), 1)
	var hit: Dictionary = W.get_viewport().world_3d.direct_space_state.intersect_ray(q)
	return hit.position.y if hit else -1e9


func _stand(t, g, R, five: Array) -> void:
	var W = g.sys("world")
	var numbers := {}
	for p in five:
		t.ok(g.has_text("regions.name." + p.id) and g.has_text("regions.sub." + p.id), p.id + " has a name")
		numbers[int(p.COUNT[p.k_])] = true
		R.settle(p.foot + Vector3(0, 0, 1700.0))
		var seen := Vector2i(p.draws, p.tris)
		R.settle(p.foot)
		t.ok(p.near_state == 2 and p.awake, p.id + " is built")
		t.ok(seen.x == 2 and seen.y < 17000, "seen from afar it costs little (%d draws, %d triangles)" % [seen.x, seen.y])
		t.ok(p.tris < 90000, "and near it too (%d triangles)" % p.tris)
		var high := 0
		for i in 16:                                         # it stands out: the land falls away from it on most sides
			var a := TAU * i / 16.0
			if W.height_at(p.foot.x + cos(a) * 90.0, p.foot.z + sin(a) * 90.0) < p.foot.y - 1.0:
				high += 1
		t.ok(high >= 12, "on a hilltop (%d of 16 sides lie lower)" % high)
		for i in 40:
			p.settle_shape()
			if i % 8 == 7:
				await t.physics_frame
		await t.physics_frame
		await t.physics_frame
		var half: Vector3 = p.half_
		var top := _floor(W, p.pivot.x, p.pivot.z, p.pivot.y + 14.0)
		t.ok(absf(top - (p.pivot.y + half.y * 2.0)) < 0.35, "the stone holds one up (%.2f over its point, it is %.2f high)" % [top - p.pivot.y, half.y * 2.0])
		t.ok(p.pivot.y - W.height_at(p.pivot.x, p.pivot.z) < 1.6 and p.pivot.y > W.height_at(p.pivot.x, p.pivot.z) + 0.2, "a hand reaches it from the ground")
		var first: PackedVector3Array = p._boxes[0]
		var mid := Vector3.ZERO
		for v in first:
			mid += v / first.size()
		t.ok(_floor(W, mid.x, mid.z, mid.y + 30.0) > mid.y, "its blocks are solid")
	t.eq(numbers.size(), 5, "each has its own number")


func _count(t, R, five: Array) -> void:
	for p in five:
		R.settle(p.foot)
		p.state().clear()
		p.begin()
		var n := int(p.COUNT[p.k_])
		p.push(-1.0)
		var most := 0.0
		for i in int((n * p.SWING - 0.2) * 30.0):
			p.drift(1.0 / 30.0)
			most = maxf(most, absf(p.lean(p._t, n)))
		t.ok(most > 0.045 and most < 0.08, "%s leans a little (%.1f degrees)" % [p.id, rad_to_deg(most)])
		_live(p, 6.0)
		t.eq(p._hits, n, "it knocks %d times" % n)
		t.ok(p._t < 0.0 and p._stone_.transform.basis.y.dot(Vector3.UP) > 0.99999, "and lies still again")
		p.state().clear()


func _wake(t, R, five: Array) -> void:
	var by := {}
	for p in five:
		p.state().clear()
		by[int(p.COUNT[p.k_])] = p
	for n: int in [3, 5]:
		R.settle(by[n].foot)
		by[n].push()
		_live(by[n], n * 1.75 + 5.0)
	t.ok(by[1].kin() == 0, "the third and the fifth do not wake before the first")
	for n in range(1, 6):
		var p = by[n]
		R.settle(p.foot)
		p.begin()
		var bloom := 0
		for c in p.near_root.get_children():
			if str(c.name).begins_with("bloom") and c.visible:
				bloom += 1
		t.eq(bloom, 0, "no flowers yet at " + p.id)
		p._cast({"spell": "wind", "pos": p.pivot + p.turn.x * 6.0, "dir": -p.turn.x, "team": "player"})
		_live(p, n * 1.75 + 5.0)
		for c in p.near_root.get_children():
			if str(c.name).begins_with("bloom") and c.visible:
				bloom += 1
		t.ok(p.state().get("done", false) and bloom > 0, "number %d wakes in its turn, moved by the wind, and flowers come up" % n)
	t.eq(by[1].kin(), 5, "all five are awake")


func _sunset(t, R, five: Array) -> void:
	var p = five[0]
	R.settle(p.foot)
	p._t = -1.0
	p._hour = p.DUSK - 0.1
	var at: float = p.DUSK + 0.12 * (int(p.COUNT[p.k_]) - 1)
	t.ok(at > 17.5 and at < 19.5, "they count at sunset")
	p.push(1.0, true)
	_live(p, 3 * 1.75 + 5.0)
	t.ok(p._t < 0.0 and p._hits == 3, "by themselves they count the same")
