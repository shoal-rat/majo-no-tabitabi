extends RefCounted
## The nine regions' places (systems/regions, docs/systems/regions.md): what stands in them stands on the ground, costs
## what it may, and can be done and saved.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	t.ok(R.places.size() >= 1, "places are built (%d)" % R.places.size())
	for r: Dictionary in R.rows:
		var id := str(r.id)
		t.ok(g.has_text("regions.name." + id) and g.has_text("regions.sub." + id), id + " has a name and a line under it")
		t.eq(R.at(float(r.centre[0]), float(r.centre[1])), id, id + ": its centre is its own ground")
	for id: String in R.places:
		var p = R.places[id]
		var c: Array = p.row.centre
		var before: Vector2i = Vector2i(p.draws, p.tris)
		t.ok(p.draws <= 6 and p.tris <= 60000, "%s from afar: %d draws, %d triangles" % [id, p.draws, p.tris])
		R.settle(Vector3(float(c[0]), 60.0, float(c[1])))
		t.ok(p.near_state == 2 and p.awake, id + " wakes when she comes")
		var fixed := 0
		var most := 0
		for mi in p.near_root.get_children():
			if mi is MeshInstance3D and mi.mesh:
				fixed += 1
				most += mi.mesh.surface_get_array_index_len(0) / 3
		t.ok(fixed <= 20 and most <= 170000, "%s up close: %d single meshes, %d triangles" % [id, fixed, most])
		var shapes := 0
		for b in p.near_root.find_children("*", "CollisionShape3D", true, false):
			shapes += 1
		t.ok(shapes > 0, "%s has solid ground and walls (%d shapes)" % [id, shapes])
		R.settle(Vector3(float(c[0]) + 2400.0 * (1.0 if float(c[0]) < 0.0 else -1.0), 60.0, float(c[1])))
		t.ok(p.near_state == 0 and p.near_root == null, id + " goes when she has left")
		t.eq(Vector2i(p.draws, p.tris), before, id + " leaves nothing behind")
	if R.places.has("sky_stair"):
		_stair(t, g, R)


func _stair(t, g, R) -> void:
	var p = R.places.sky_stair
	var W = g.sys("world")
	var c := Vector3(-868, 90, 78)
	R.settle(c)
	var T = p.T
	t.ok(T.hi - T.lo >= 22, "the stair has its rows of paddies (%d)" % (T.hi - T.lo + 1))
	# the ground stays under every paddy that is cut in full
	var bad := []
	for j in range(2, T.nz - 2, 3):
		for i in range(2, T.nx - 2, 3):
			if T.w[j * T.nx + i] < 0.98:
				continue
			var x: float = T.x0 + i * T.C
			var z: float = T.z0 + j * T.C
			var floor: float = T.floor_at(x, z)
			if W.terrain_top_at(x, z) > floor - 0.1:
				bad.append("%d,%d %.2f" % [int(x), int(z), W.terrain_top_at(x, z) - floor])
			if absf(W.height_at(x, z) - floor) > 0.01:
				bad.append("%d,%d stands %.2f off" % [int(x), int(z), W.height_at(x, z) - floor])
	t.ok(bad.is_empty(), "no ground shows through the paddies, and who asks for the ground gets the paddy (%s)" % [bad.slice(0, 5)])
	for a: Array in p._axles:
		t.ok(a[0].y - a[1] < p._deck(a[0].x, a[0].z) + 0.5, "a wheel reaches down into its basin")
	t.eq(p.gates.size(), 5, "five sluices stand on the stair")
	# the water can be brought to stand full everywhere, and stays
	var full := 0
	for q in 5:
		full += 1 if p.course_full(q) else 0
	t.ok(full < 5, "it begins with empty courses (%d of 5 full)" % full)
	for q in [1, 2, 3]:
		p.turn_sluice(q)
	t.ok(bool(p.state().done), "three sluices fill all five courses")
	p.turn_sluice(0)
	for q in 5:
		t.ok(p.course_full(q), "course %d stays full" % q)
	p.state().erase("done")
	p.state().erase("turned")
