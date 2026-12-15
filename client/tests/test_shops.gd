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
	var trade := [0, 0, 0, 0, 0, 0]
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
		w.settle(visit)
		await t.frames(2)
		var chunk = w._static.get(key)
		var fronts = chunk.get_node_or_null("chunk_" + key + "/ShopFronts") if chunk is Node3D else null
		t.ok(fronts and not fronts.get_meta("climb", true), key + " shop window protects both the glass and the climber")
		if not fronts:
			print("[shops] missing ", key, " ", chunk, " ", visit, " ", g.camera.global_position, " ", g.mode, " ", p.pos)
			continue
		chunks += 1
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
	t.eq(solid, count, "outside face of every display")
	t.eq(roofs, count, "all awnings face out and take a landing")
	t.eq(open, count, "no wall across the pavement")
	t.eq(full, 96, "51 lighter fronts have no hanging fringe")
	t.eq(hems, full, "rolled edges on full awnings")
	p.teleport(start, false)
	g.sys("camera").snap()
	w.settle(start)
	await t.settle_crowds()
