extends RefCounted
## The lookout on the Long Edge (systems/regions/places/long_edge.gd): paper planes that fly for real. Any throw gets
## somewhere, a well-timed one farther, one towards the warm rock farthest; three flags are there to be passed.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)
	var p = R.place("long_edge")
	t.ok(p != null, "the lookout is there")
	if p:
		var W = g.sys("world")
		R.settle(p.foot + Vector3(1500, 0, 0))
		var seen := Vector2i(p.draws, p.tris)
		R.settle(p.foot)
		t.ok(p.near_state == 2 and p.awake, "it is built")
		t.ok(seen.x <= 2 and seen.y < 30000, "from afar it costs little (%d draws, %d triangles)" % [seen.x, seen.y])
		t.ok(p.tris < 90000 and p.draws < 20, "and near it too (%d draws, %d triangles)" % [p.draws, p.tris])
		t.ok(p.tip.y - W.height_at(p.tip.x - 14.0, p.tip.z) > 26.0, "the slab's end hangs over %d m of air" % int(p.tip.y - W.height_at(p.tip.x - 14.0, p.tip.z)))
		for i in 60:
			p.settle_shape()
			if i % 10 == 9:
				await t.physics_frame
		await t.physics_frame
		await t.physics_frame
		var q := PhysicsRayQueryParameters3D.create(p.tip + Vector3(0.6, 3, 0), p.tip + Vector3(0.6, -3, 0), 1)
		var hit: Dictionary = W.get_viewport().world_3d.direct_space_state.intersect_ray(q)
		t.ok(hit and absf(hit.position.y - p.tip.y) < 0.35, "one can stand on its end")
		for i in 3:
			var f: Vector3 = p.rival(i)
			t.ok(f.y > 2.0 and p.tip.y - f.y > 20.0, "flag %d stands in the meadow below" % i)
		_fly(t, g, R, p)
		p.state().clear()
		p.begin()
	R.set_process(true)


## Throws one and lets it fly; the clock of the wind is at `at` when it leaves the hand.
func _one(p, at: float, aside: float, up := 0.1) -> float:
	p.mode = p.FOLDED
	p._t = at
	p.launch(p.tip + Vector3(0, 1.5, 0), aside, up)
	for i in 60 * 70:
		p.tick(1.0 / 60.0, p.foot)
		if p.mode == p.DOWN:
			break
	return p.flown


func _fly(t, g, _R, p) -> void:
	var sky = g.sys("sky")
	var hour: float = sky.hour()
	sky.set_hour(13.0)
	p.state().clear()
	p.begin()
	p._fold()
	t.ok(p.mode == p.FOLDED and p._plane.visible, "folded, it is in her hand")
	var plain: Array = []
	var warm: Array = []
	for i in 9:
		plain.append(_one(p, i * 1.05, 0.0))
	var to := atan2(p.WARM.y, p.WARM.x)
	for i in 9:
		warm.append(_one(p, i * 1.05, to))
	print("    straight out ", plain.map(func(x): return int(x)), "  to the warm rock ", warm.map(func(x): return int(x)))
	t.ok(plain.min() > float(p.RIVALS[0][0]) * 0.8, "every throw gets somewhere (%d m at least)" % int(plain.min()))
	t.ok(plain.max() > float(p.RIVALS[1][0]) and plain.min() < float(p.RIVALS[1][0]), "the second flag takes a good moment (%d to %d m)" % [int(plain.min()), int(plain.max())])
	t.ok(plain.max() < float(p.RIVALS[2][0]), "the third one is out of reach that way")
	t.ok(warm.max() > float(p.RIVALS[2][0]) and warm.max() < 340.0, "but not over the warm rock (%d to %d m)" % [int(warm.min()), int(warm.max())])
	t.ok(p.state().get("done", false) and int(p.state().beaten) == 3, "all three flags passed")
	t.ok(p._best.visible and absf(Vector2(p._best.position.x - p.tip.x, p._best.position.z - p.tip.z).length() - float(p.state().best)) < 0.1, "her flag stands where the farthest came down")
	sky.set_hour(23.0)
	t.ok(_one(p, 0.0, to) < float(p.RIVALS[2][0]), "at night the rock gives nothing")
	sky.set_hour(hour)
	var v0: float = p.v
	t.ok(is_finite(v0) and p.pos.is_finite(), "nothing runs away")
	for up: float in [-0.6, 0.8]:
		t.ok(_one(p, 3.0, 0.0, up) > 60.0, "thrown steeply it still flies")
