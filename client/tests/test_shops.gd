extends RefCounted
## Check real streamed surfaces, including three split across material tiles.
const U := Vector3.UP


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var p = g.sys("player")
	var w = g.sys("world")
	await t.frames(6)
	var start: Vector3 = p.pos
	var count := 0
	var doors := [0, 0]
	var dressed := 0
	var backed := 0
	var trade := [0, 0, 0, 0, 0, 0]
	var shown := 0
	var solid := 0
	var roofs := 0
	var open := 0
	var hems := 0
	var full := 0
	var chunks := 0
	for key in w.trim._rows:
		var windows: Array = w.trim._rows[key].get("shop_fronts", [])
		if windows.is_empty():
			continue
		var mid: Array = w._chunks[key].centre
		var visit := Vector3(mid[0] + windows[0][0], 30.11, mid[1] + windows[0][2])
		visit += Vector3(sin(windows[0][3]), 0, cos(windows[0][3])) * 2.4
		p.teleport(visit, false)
		g.sys("camera").snap()
		# A corner shop can be 280 m from the opposite door. Settle
		# the middle too, so the physics radius includes both edges.
		w.settle(Vector3(mid[0], 30.11, mid[1]))
		w.settle(visit)
		await t.frames(2)
		var chunk = w._static.get(key)
		var fronts = chunk.get_node_or_null("chunk_" + key + "/ShopFronts") if chunk is Node3D else null
		t.ok(fronts and not fronts.get_meta("climb", true), key + " shop window protects both the glass and the climber")
		if not fronts:
			print("[shops] missing ", key, " ", chunk, " ", visit, " ", g.camera.global_position, " ", g.mode, " ", p.pos)
			continue
		chunks += 1
		var leaves = chunk.get_node_or_null("chunk_" + key + "/DoorLeaves")
		if leaves:
			for child in leaves.get_children():
				var amount: int = child.multimesh.instance_count
				if child.name == &"Transoms":
					doors[0] += amount
				elif child.name == &"Arches":
					doors[1] += amount
				else:
					dressed += amount
		for row in w.trim._rows[key].get("doors", []):
			var center := Vector3(mid[0] + row[0], row[1] + 1.328, mid[1] + row[2])
			var outside := Vector3(sin(row[3]), 0, cos(row[3]))
			var contact: Dictionary = p.ray(center + outside * 0.44, center - outside * 0.28, false)
			if contact and absf(outside.dot(contact.position - center)) < 0.038:
				backed += 1
			else:
				print("[doors] missed ", key, " ", center, " ", contact.get("collider"))
		for view in fronts.get_children():
			if view is MeshInstance3D and view.mesh and view.mesh.get_aabb().size.z > 0.19:
				shown += 1
		for row in windows:
			count += 1
			trade[int(row[5])] += 1
			var at := Vector3(mid[0] + row[0], row[1], mid[1] + row[2])
			var out := Vector3(sin(row[3]), 0, cos(row[3]))
			var eye := at + U * 1.83
			var hit: Dictionary = p.ray(eye + out * 0.39, eye, false)
			if hit.get("collider") == fronts:
				solid += 1
			else:
				print("[shops] masked ", key, " ", at, " yaw ", row[3], " ", hit.get("collider"), " ", hit.get("position"))
			var mid_roof := at + out * 0.695
			hit = p.ray(mid_roof + 3.37 * U, mid_roof + 2.64 * U, false)
			if hit.get("collider") == fronts and hit.normal.y > 0.90 and hit.normal.dot(out) > 0.36:
				roofs += 1
			var lip := at + out * 1.167
			hit = p.ray(lip + U * 2.46, lip + U * 0.79, false)
			if hit.get("collider") != fronts:
				open += 1
			if row[6]:
				full += 1
				hit = p.ray(lip + U * 2.54, lip + U * 2.82, false)
				if hit.get("collider") == fronts:
					hems += 1
	print("[shops] tiles, sites, display, shade, headroom, hems ", [chunks, count, solid, roofs, open, hems])
	t.eq(trade, [31, 21, 24, 34, 18, 19], "six kinds of shops, even when the neighbours hold the matching stripe")
	t.eq(chunks, 6, "shop-only tile gets relief without ordinary panes")
	t.eq(doors, [262, 251], "flat and arched fanlights on solid street walls")
	t.eq(dressed, 513, "one set of fittings on every door")
	t.eq(backed, dressed, "all leaves on walls rather than portals")
	t.eq(w.trim._doors.size(), 4, "four shared door meshes for the whole city")
	for mesh in w.trim._doors:
		var limit: AABB = mesh.get_aabb()
		t.ok(limit.end.z <= 0.219 and limit.end.x < 0.59, "ironwork stays inside its surround")
		t.ok(mesh.surface_get_array_index_len(0) < 3000, "door or dressing remains below 1000 triangles")
	t.eq(shown, count, "each shop has one three-dimensional display, including the corner shops")
	t.ok(w.trim.shops._jobs.is_empty() and w.trim.shops._waiting.is_empty(), "settle drains in one pass")
	t.eq(w.trim.shops._windows.size(), 24, "shared variations, independent of storefront count")
	for kind in 6:
		var sample: ArrayMesh = w.trim.shops._windows[kind * 10 + 5]
		var limits := sample.get_aabb()
		t.ok(limits.position.z >= -0.015 and limits.end.z <= 0.268 and limits.position.x >= -0.01 and limits.end.x < 3.511,
			"each display fits its jambs and front contact " + str(kind))
		t.ok(sample.surface_get_array_index_len(0) < 31000, "largest display remains below 10,334 triangles")
	t.eq(solid, count, "outside face of every display")
	t.eq(roofs, count, "all awnings face out and take a landing")
	t.eq(open, count, "no wall across the pavement")
	t.eq(full, 96, "51 lighter fronts have no hanging fringe")
	t.eq(hems, full, "rolled edges on full awnings")
	p.teleport(start, false)
	g.sys("camera").snap()
	w.settle(start)
	await t.settle_crowds()
