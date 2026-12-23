extends RefCounted
## The island's ground (docs/systems/regions.md): the lake, the brooks, the gorge, the Long Edge, the coast and the nine
## regions are there; roads and flight rings are where they were.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	if w == null or not w.ready_ok:
		t.fail("world not ready")
		return
	var R = JSON.parse_string(FileAccess.get_file_as_string("res://data/map/regions.json"))
	t.ok(R is Dictionary and R.get("regions") is Array, "regions.json reads")
	if not (R is Dictionary):
		return
	var h := func(x: float, z: float) -> float: return w.height_at(x, z)

	# the Mirror Lake: open water with an isle, under the Frostwatch
	var lake: Dictionary = R.lakes[0]
	t.ok(h.call(120.0, 400.0) < -4.0, "the Mirror Lake is deep in the middle (%.1f m)" % h.call(120.0, 400.0))
	t.ok(h.call(float(lake.isle.x), float(lake.isle.z)) > 3.0, "its isle stands out of the water")
	t.ok(float(lake.area) > 60000.0, "it covers %.1f ha" % (float(lake.area) / 10000.0))
	t.ok(h.call(330.0, 330.0) > 30.0, "the cairn's headland stands over it")
	# from its south shore nothing hides the peak or its reflection
	var eye := Vector3(130.0, 3.0, 480.0)
	var top := Vector3(24.0, h.call(24.0, -992.0), -992.0)
	var hidden := 0
	for k in range(1, 60):
		var p := eye.lerp(top, k / 60.0)
		if p.z < -420.0:
			break   # the mountain itself
		if h.call(p.x, p.z) > p.y:
			hidden += 1
	t.eq(hidden, 0, "the Frostwatch is in full view from the lake's south shore")

	# the brooks: water all the way, no straight ditch
	for r: Dictionary in R.rivers:
		var dry := 0
		var bends := 0.0
		var P: Array = r.pts
		for i in P.size():
			if h.call(float(P[i][0]), float(P[i][1])) > -0.05:
				dry += 1
			if i > 1:
				var a := Vector2(float(P[i - 1][0]) - float(P[i - 2][0]), float(P[i - 1][1]) - float(P[i - 2][1]))
				var b := Vector2(float(P[i][0]) - float(P[i - 1][0]), float(P[i][1]) - float(P[i - 1][1]))
				bends += absf(a.angle_to(b))
		t.ok(dry <= 1, "%s holds water all along its bed (%d dry of %d)" % [r.id, dry, P.size()])
		t.ok(bends > 3.0, "%s bends (%.1f rad in all)" % [r.id, bends])

	# the gorge: walls close to the stream on both sides
	var tall := 0
	var seen := 0
	for q: Array in R.rivers[1].pts:
		if float(q[1]) > -880.0 or float(q[1]) < -1130.0:
			continue
		seen += 1
		var left := -1e9
		var right := -1e9
		for d in range(12, 72, 4):
			left = maxf(left, h.call(float(q[0]) - d, float(q[1])))
			right = maxf(right, h.call(float(q[0]) + d, float(q[1])))
		if minf(left, right) > 28.0:
			tall += 1
	t.ok(seen > 5 and tall >= seen * 0.7, "the Hollow Cedars are a gorge (%d of %d places walled on both sides)" % [tall, seen])

	# the Long Edge: a drop of tens of metres within a few steps
	var best := 0.0
	for z in range(-480, -260, 10):
		for x in range(460, 700, 4):
			best = maxf(best, h.call(float(x) + 14.0, float(z)) - h.call(float(x), float(z)))
	t.ok(best > 20.0, "the Long Edge is a wall (%.0f m within 14 m)" % best)

	# the coves: one can wade out from a beach
	for c: Dictionary in R.coves:
		var sand := 0
		for k in range(-140, 140, 4):
			var y: float = h.call(clampf(float(c.x) - float(c.inland[0]) * k, -2555.0, 2555.0), clampf(float(c.z) - float(c.inland[1]) * k, -2555.0, 2555.0))
			if y > -2.0 and y < 2.0:
				sand += 1
		t.ok(sand >= 5, "%s has a shore to walk on (%d m of it between -2 and +2 m)" % [c.id, sand * 4])

	# the regions: named places stand on their ground (the hill itself: height_at gives a cut hill's paddies)
	t.eq(R.regions.size(), 9, "nine shaped regions")
	for r: Dictionary in R.regions:
		var off := []
		for s: Dictionary in r.get("spots", []):
			if absf(w.terrain_top_at(float(s.x), float(s.z)) - float(s.y)) > 1.5 or float(s.y) < 0.3:
				off.append(s.id)
		t.eq(off, [], "%s: its places lie on the ground as written" % r.id)

	# the crop parcels lie on the ground they are drawn on
	var parcels := 0
	var lifted := []
	for key in ["13_7", "14_10", "18_8", "3_11"]:
		if not w._chunks.has(key):
			continue
		var n: Node3D = (load("res://assets/world/" + str(w._chunks[key].file)) as PackedScene).instantiate()
		var fields: Array = []
		w._fields(n, Transform3D.IDENTITY, fields)
		w._lay_fields(fields)
		w._hang_fields(fields)
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var mat := mi.get_surface_override_material(0) if mi.mesh else null
			if mat == null or mat != w.material(0):
				continue
			var to := Transform3D.IDENTITY
			var up: Node = mi
			while up is Node3D:
				to = (up as Node3D).transform * to
				up = up.get_parent()
			var arr := mi.mesh.surface_get_arrays(0)
			for i: int in arr[Mesh.ARRAY_INDEX]:
				var q: Vector3 = to * arr[Mesh.ARRAY_VERTEX][i]
				var over: float = q.y - h.call(q.x, q.z)
				parcels += 1
				if over < 0.03 or over > 0.6:
					lifted.append("%d,%d %.2f" % [int(q.x), int(q.z), over])
		n.free()
	t.ok(parcels > 1000 and lifted.size() < parcels / 200, "the crop parcels lie on the new ground (%d of %d corners do not: %s)" % [lifted.size(), parcels, lifted.slice(0, 4)])

	# the roads keep their ground, the race's rings hang free
	var off_road := []
	var AN = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/anchors.json"))
	for road: Dictionary in AN.roads:
		var P: Array = road.pts
		for i in P.size() - 1:
			var p := Vector2(float(P[i][0]), float(P[i][1])).lerp(Vector2(float(P[i + 1][0]), float(P[i + 1][1])), 0.5)
			# where a wind-bell stone road or a town terrace meets a road, that layer grades the ground (their own tests)
			if absf(w._mp.delta_at(p.x, p.y)) > 0.35:
				off_road.append("%s %d,%d %.2f" % [road.id, int(p.x), int(p.y), w._mp.delta_at(p.x, p.y)])
	t.eq(off_road, [], "the roads keep their ground")
	await t.settle_crowds()
