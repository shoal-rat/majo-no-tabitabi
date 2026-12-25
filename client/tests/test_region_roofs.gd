extends RefCounted
## The huts of the regions (forms.gd hut, roof_on): what is drawn of a roof is what holds her. One landed on the straw and
## sank through it to the walls or to the floor.

## place, its hut's floor in the world (local x along the ridge), half its depth
var _huts := {
	"calf_water": [func(p): return Transform3D(p.F.basis(p.HUT_YAW), p._hut_at()), 2.4],
	"glass_flats": [func(p): return p.hut_at() * Transform3D(Basis(), Vector3(-1.3, 0, -1.6)), 1.8],
	"home_cove": [func(p): return Transform3D(p.F.basis(p.seaward()), p.beach(0.815, 25.0)), 2.3],
	"sky_stair": [func(p): return Transform3D(Basis(), p._house()), 2.4],
	"dye_yard": [func(p): return Transform3D(p.F.basis(p._house_at()[1]), p._house_at()[0]), 2.2],
	"lampwick_fen": [func(p): return p._raft_basis() * Transform3D(Basis(Vector3.UP, 0.1), Vector3(2.35, 0, -1.7)), 1.0],
	"stone_bothy": [func(p): return Transform3D(p._b(), p.on_ground(p.HUT.x, p.HUT.y)), 1.85],
	"warmstone_bath": [func(p): return p._xf(), 1.85],
}


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	R.settle()
	R.set_process(false)
	for id: String in _huts:
		var p = R.place(id)
		t.ok(p != null, "%s is there" % id)
		if p == null:
			continue
		R.settle(Vector3(float(p.row.centre[0]), 30.0, float(p.row.centre[1])))
		for i in 900:
			if not p.settle_shape():
				break
		await t.physics_frame
		await t.physics_frame
		var xf: Transform3D = _huts[id][0].call(p)
		var deep: float = _huts[id][1]
		for at: Vector2 in [Vector2(0.9, 0.5), Vector2(0.9, -0.5), Vector2(-0.6, 0.8), Vector2(-0.6, -0.8)]:
			var from := xf * Vector3(at.x, 9.0, at.y * deep)
			var seen := _drawn(p, from)
			var hit: Dictionary = t.root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 12.0, 1))
			var holds: float = hit.position.y if hit else -INF
			t.ok(seen > xf.origin.y + 1.6, "%s: there is a roof over (%.1f, %.1f)" % [id, at.x, at.y])
			t.ok(absf(seen - holds) < 0.15, "%s: and it holds her (drawn at %.2f, solid at %.2f)" % [id, seen, holds])
	await _bridge(t, R)
	R.set_process(true)
	await t.settle_crowds()


## The covered bridge: the tiles over the walk and the towers' two and three roofs.
func _bridge(t, R) -> void:
	var p = R.place("rain_bridge")
	R.settle(Vector3(p.X, 30.0, p.PIERS[1]))
	for i in 900:
		if not p.settle_shape():
			break
	await t.physics_frame
	await t.physics_frame
	var off := 0.0
	var n := 0
	for pier: float in p.PIERS:
		for at: Vector2 in [Vector2(2.6, 0.8), Vector2(-2.6, -1.4), Vector2(0.7, 2.6), Vector2(-0.9, -3.7), Vector2(3.4, 0.3), Vector2(1.6, 9.0), Vector2(-2.7, 10.5)]:
			var from := Vector3(p.X + at.x, p.DECK + 18.0, pier + at.y)
			var seen := _drawn(p, from)
			var hit: Dictionary = t.root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 20.0, 1))
			n += 1
			off = maxf(off, absf(seen - (hit.position.y if hit else -INF)))
	t.ok(n == 21 and off < 0.35, "rain_bridge: every tile holds her where it is drawn (worst %.2f m)" % off)


## The highest thing drawn under a point.
func _drawn(p, from: Vector3) -> float:
	var best := -INF
	for holder: Node3D in [p.root, p.near_root]:
		for mi in holder.get_children():
			if not mi is MeshInstance3D or mi.mesh == null or not (mi.global_transform * mi.get_aabb()).has_point(Vector3(from.x, (mi.global_transform * mi.get_aabb()).get_center().y, from.z)):
				continue
			var faces: PackedVector3Array = mi.mesh.get_faces()
			var at: Vector3 = mi.global_transform.affine_inverse() * from
			for i in range(0, faces.size(), 3):
				var hit = Geometry3D.ray_intersects_triangle(at, Vector3.DOWN, faces[i], faces[i + 1], faces[i + 2])
				if hit != null:
					best = maxf(best, (mi.global_transform * hit).y)
	return best
