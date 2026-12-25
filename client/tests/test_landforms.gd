extends RefCounted
## Round 20's landforms (docs/systems/map-design.md): the height patch (systems/world/map_patch.gd) and the landform
## layer (systems/world/landforms.gd) from data/map (tools/map/gen-map.mjs). The patch is laid on, fixed gameplay points
## keep their baked ground, the new rock stands and is solid, the water bodies hold, the data texture follows.


# marks of the web engine that no system of this client reads, under ground that has been redrawn since: the Mirror Lake
# lies over the first, the Lampwick Fen over the others (docs/systems/regions.md)
const UNUSED := ["lake_lantern", "ema_shrine", "ring_start", "village_elder", "village_farmer", "village_dango", "village_save"]


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	if w == null or not w.ready_ok:
		t.fail("world not ready")
		return
	var mp = w._mp
	t.ok(mp != null, "the round-20 height patch loaded")
	if mp == null:
		return
	var L: Dictionary = mp.L
	var names: Array = mp.regions.map(func(r: Dictionary): return r.name)
	for id in ["frostwatch", "pillar_bay", "tepui", "south_cliffs", "waytree", "cinder_crown", "hollow_cedars", "calf_water",
			"organ_shore", "painted_downs", "white_combs", "glass_flats", "lampwick_fen", "sky_stair"]:
		t.ok(names.has(id), "the patch lists the shaped place %s" % id)
	t.ok(mp._d.size() >= int(L.patch.tiles), "every tile of the patch is in (%d of %d)" % [mp._d.size(), int(L.patch.tiles)])

	# the landforms' heights
	var s: Dictionary = L.summit
	var peak: float = w.height_at(float(s.x), float(s.z))
	t.ok(absf(peak - 1088.4) < 0.3, "the summit rises 1,000 m above the tarn (%.1f)" % peak)
	t.ok(absf(w.height_at(-970, 600) - 120.0) < 0.2, "the central cliff is 120 m above the ocean")
	t.ok(absf(w.height_at(85.9, -725.5) - 431.0) < 0.2, "the snowmelt drops from a solid rock sill")
	t.ok(w.height_at(960.0, -1000.0) < 0.0 or w.height_at(940.0, -980.0) < 0.0, "the Pillar Bay is sea")
	t.ok(absf(w.height_at(1296.0, -575.0) - 675.7) < 2.5, "the tepui's table top at ~675.7 m (%.1f)" % w.height_at(1296.0, -575.0))
	t.ok(w.height_at(1640.0, -318.0) - w.base_height_at(1640.0, -318.0) < 0.01, "base_height_at sees the patched ground")

	# every gameplay point keeps its baked ground: anchors, wilds sites
	var moved := []
	var an: Dictionary = w._anchors
	for k in an:
		if k in UNUSED:
			continue
		var a: Dictionary = an[k]
		if a.has("x") and absf(mp.delta_at(float(a.x), float(a.z))) > 0.05:
			moved.append(k)
	var ws = g.data("wilds_sites", {})
	for kind in ["stars", "cairns", "puzzles"]:
		for site: Dictionary in ws.get(kind, []):
			var p = site.get("pos", site.get("p"))
			if str(site.id).begins_with("pk_"):
				var found := false
				for star in g.sys("wilds").star_list:
					if star.id == site.id:
						var pos: Vector3 = star.pos
						var up: float = pos.y - maxf(w.height_at(pos.x, pos.z), 0.0)
						found = pos.x == float(p[0]) and pos.z == float(p[2]) and up > 1.0 and up < 2.6
				t.ok(found, "the hilltop star %s stays within reach on the new ground" % site.id)
				continue
			if p is Array and absf(mp.delta_at(float(p[0]), float(p[2]))) > 0.05:
				moved.append(str(site.id))
	t.eq(moved.size(), 0, "no fixed anchor or wilds site moved (%s)" % str(moved))

	# the data texture's height channel follows the grid (the grass, the water's depth, the terrain shader read it)
	var img: Image = w._data_tex.get_image()
	var x := 960.0
	var z := -1000.0
	var tx := int((x + 2560.0) / 2.0)
	var tz := int((z + 2560.0) / 2.0)
	var th := img.get_pixel(tx, tz).r
	t.ok(absf(th - w.height_at(-2560.0 + (tx + 0.5) * 2.0, -2560.0 + (tz + 0.5) * 2.0)) < 0.3, "the data texture carries the new heights (%.2f)" % th)

	# terrain tiles under the landforms keep LOD 2 from afar
	t.ok(mp.lod_tiles.size() > 0, "landform tiles keep their silhouettes (%d tiles)" % mp.lod_tiles.size())

	# the landform layer: built, solid, watered
	var lf = w.landforms
	t.ok(lf != null, "the landform layer exists")
	if lf == null:
		return
	lf.settle()
	t.ok(lf.ready_ok, "landforms built (%s)" % str(lf.stats))
	t.ok(int(lf.stats.get("groups", 0)) > 5 and int(lf.stats.get("instances", 0)) > 200, "rock groups and trees placed")
	# a draw is as near as its middle: what lies far apart is not one draw
	var rows := PackedFloat32Array()
	for i in 40:
		rows.resize(rows.size() + 20)
		rows[i * 20 + 3] = -1150.0 + i * 37.0
		rows[i * 20 + 11] = 640.0 - i * 41.0
	var squares: Array = lf.get_script()._squares(rows)
	t.ok(squares.size() > 10 and squares.reduce(func(n: int, q: PackedFloat32Array) -> int: return n + q.size(), 0) == rows.size()
		and squares.all(func(q: PackedFloat32Array) -> bool: return range(0, q.size(), 20).all(func(o: int) -> bool:
			return absf(q[o + 3] - q[3]) <= lf.SQUARE and absf(q[o + 11] - q[11]) <= lf.SQUARE)), "fallen blocks far apart are drawn apart, none is lost")
	var hero: Dictionary = {}
	for tw: Dictionary in L.towers:
		if tw.kind == "stack" and tw.x == -905.0:
			t.ok(tw.top == 51.0, "the needle by the arch is 51 m high")
		if hero.is_empty() or float(tw.top) > float(hero.top):
			hero = tw
	t.ok(absf(float(hero.top) - 350.0) < 0.1, "the tallest karst tower rises 350 m above the bay")
	await t.frames(3)
	var space: PhysicsDirectSpaceState3D = w.root.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(float(hero.x), 400.0, float(hero.z)), Vector3(float(hero.x), -20.0, float(hero.z)))
	var hit := space.intersect_ray(q)
	t.ok(not hit.is_empty() and absf(hit.position.y - float(hero.top)) < 6.0, "the tallest tower is solid, its top at %.0f m (%s)" % [float(hero.top), str(hit.get("position"))])
	_arch_clearance(t, space, L.arches[0])
	_hewn(t, lf, space, hero)
	_walls(t, w, lf, space)
	var water = g.sys("water")
	for p: Dictionary in L.pools:
		t.ok(absf(water.level_at(float(p.x), float(p.z)) - float(p.level)) < 0.1, "pool %s holds water at %.1f m" % [p.id, float(p.level)])
	t.eq(L.falls.size(), 5, "five falls (Frostwatch, two isles, tepui, South Cliffs)")
	t.ok(absf(mp.streams.outlets.cliff_fall0.y - 30.0) < 0.03, "30 m waterfall at the chalk coast")
	var sv = g.sys("save")
	var old: Dictionary = sv.state
	sv.state = old.duplicate(true)
	sv.state.player = {"x":1310.0, "z":-580.0, "y":114.6}
	sv.restore_player()
	var p = g.sys("player")
	t.ok(absf(p.pos.y - w.height_at(1310,-580)) < 0.45, "older saves stand on top of the rebuilt plateau")
	sv.state = old
	await t.settle_crowds()


# The great walls wear pillars (crags.gd), solid ones, and none of them stands on a path or on what the data has put there.
func _walls(t, w, lf, space: PhysicsDirectSpaceState3D) -> void:
	t.ok(int(lf.stats.get("pillars", 0)) > 600 and int(lf.stats.get("crag_blocks", 0)) > 200, "pillars stand against the great walls (%s)" % str(lf.stats.get("pillars")))
	var body: StaticBody3D = lf.root.get_node("landform_solid")
	var under := func(p: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60.0, p + Vector3.UP * 0.6)
		var hit := space.intersect_ray(q)
		return not hit.is_empty() and hit.collider == body and str(body.shape_owner_get_owner(body.shape_find_owner(hit.shape)).name).begins_with("crag_")
	var solid := 0
	for mi in lf.root.find_children("crag_*_near", "MeshInstance3D", true, false):
		var c: Vector3 = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][0]
		solid += int(under.call(Vector3(c.x, maxf(w.height_at(c.x, c.z), 0.0), c.z)))
	t.ok(solid > 0, "and are solid")
	var blocked := PackedStringArray()
	for l: Dictionary in w._mp.trails.lines:
		for i in l.pts.size() - 1:
			for u in 3:
				var q: Vector2 = l.pts[i].lerp(l.pts[i + 1], u / 3.0)
				if under.call(Vector3(q.x, w.height_at(q.x, q.y), q.y)):
					blocked.append("%s %s" % [l.id, q])
	var kept: Dictionary = lf.Crags.kept(w)
	for cell: Vector2i in kept:
		for p: Vector4 in kept[cell]:
			if under.call(Vector3(p.x, p.y, p.z)):
				blocked.append(str(p))
	t.ok(blocked.is_empty(), "every path and place lies open (%s)" % ", ".join(blocked.slice(0, 6)))
	var trunks := 0
	for key: String in w._cols:
		if w._mp.touches(key) and w._cols[key].has("file"):
			var raw = JSON.parse_string(FileAccess.get_file_as_string(w.DIR + "colliders/" + str(w._cols[key].file)))
			for c: Array in w.placed_cylinders(key, raw.get("cyls", []) if raw is Dictionary else []):
				trunks += int(w._mp.under_rock(c[0], c[3]) and int(c[5]) == w._flora_tag)
	t.eq(trunks, 0, "no tree stands inside a pillar")
	# before the cliffs the grid's cones are gone, and hewn stacks stand there
	var Skerries := preload("res://systems/world/skerries.gd")
	var left := 0
	for r: Array in Skerries.ROCKS + Skerries.CHIPS:
		left += int(w.height_at(r[0], r[1]) > 0.5)
	t.eq(left, 0, "no cone of the height grid is left in the sea")
	var standing := 0
	for r: Dictionary in Skerries.towers():
		var q := PhysicsRayQueryParameters3D.create(Vector3(r.x, 200.0, r.z), Vector3(r.x, 1.0, r.z))
		var hit := space.intersect_ray(q)
		standing += int(not hit.is_empty() and hit.collider == body and absf(hit.position.y - float(r.top)) < 8.0)
	var due := Skerries.ROCKS.size() + Skerries.NEEDLES.size()
	t.ok(standing == due, "%d of %d stacks and needles stand in their place, solid" % [standing, due])


# The bay's rock is cut in flat faces with edges between them, steps back in ledges, and is solid where it is drawn.
func _hewn(t, lf, space: PhysicsDirectSpaceState3D, tower: Dictionary) -> void:
	var mesh: ArrayMesh = null
	for mi in lf.root.find_children("rock_*_near", "MeshInstance3D", true, false):
		var box: AABB = mi.mesh.get_aabb()
		if box.has_point(Vector3(tower.x, float(tower.top) * 0.5, tower.z)):
			mesh = mi.mesh
			break
	t.ok(mesh != null, "the tallest tower's near mesh")
	if mesh == null:
		return
	var a := mesh.surface_get_arrays(0)
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var flat := 0
	for k in range(0, idx.size(), 3):
		if n[idx[k]].dot(n[idx[k + 1]]) > 0.9995 and n[idx[k]].dot(n[idx[k + 2]]) > 0.9995:
			flat += 1
	t.ok(flat > 0.6 * idx.size() / 3.0, "its rock is flat faces with edges between them (%d of %d)" % [flat, idx.size() / 3])
	# (all but the roots under the isles, v_col.r = 0, which one can brush aside)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var drawn := PackedVector3Array()
	for k in idx:
		if c[k].r > 0.0:
			drawn.append(v[k])
	var solid := false
	for cs: CollisionShape3D in lf.root.get_node("landform_solid").get_children():
		if cs.shape is ConcavePolygonShape3D and (cs.shape as ConcavePolygonShape3D).get_faces() == drawn:
			solid = true
	t.ok(solid, "it is solid exactly where it is drawn")
	var ledges := []
	for side in 8:
		var d := Vector3(sin(side * TAU / 8.0 + 0.13), 0.0, cos(side * TAU / 8.0 + 0.13))
		var before := -1.0
		var steps := 0
		for j in 60:
			var from := Vector3(tower.x, 8.0 + float(tower.top) * 0.88 * j / 60.0, tower.z) + d * (float(tower.r) + 9.0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - d * (float(tower.r) + 9.0)))
			var out := -1.0 if hit.is_empty() else float(tower.r) + 9.0 - from.distance_to(hit.position)
			if before > 0.0 and before - out > 0.9 and before - out < 12.0:
				steps += 1
			before = out
		ledges.append(steps)
	ledges.sort()
	t.ok(ledges[4] >= 2, "a wall steps back at least twice on its way up (%s)" % str(ledges))


func _arch_clearance(t, space: PhysicsDirectSpaceState3D, arch: Dictionary) -> void:
	var a := Vector3(arch.a[0], 3.0, arch.a[2])
	var b := Vector3(arch.b[0], 3.0, arch.b[2])
	var centre := a.lerp(b, 0.53)
	var normal := (b - a).normalized().cross(Vector3.UP)
	var left := space.intersect_ray(PhysicsRayQueryParameters3D.create(centre, a))
	var right := space.intersect_ray(PhysicsRayQueryParameters3D.create(centre, b))
	var span := 0.0
	if not left.is_empty() and not right.is_empty():
		span = left.position.distance_to(right.position)
	print("[survey] arch at 3 m: ", span)
	t.ok(absf(span - 30.0) < 1.0, "a 30 m passage between the eroded feet")
	for level in [3.0, 17.0]:
		centre.y = level
		var cross := PhysicsRayQueryParameters3D.create(centre - normal * 17.0, centre + normal * 17.0)
		t.ok(space.intersect_ray(cross).is_empty(), "a clear line of flight at %.1f m" % level)
