extends RefCounted
## Check the actual Jolt scene, not a second copy of the town plan.
const Neighbours := preload("res://systems/life/neighbours.gd")
const U := Vector3.UP


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	var d = w.districts
	t.ok(d.active and d.counts.size() == 6, "the six extensions were built")
	if not d.active:
		return
	t.ok(d.counts.East + d.counts.West + d.counts.North >= 160, "the three wings of the capital")
	t.ok(d.counts.Home >= 55 and d.counts.Vine + d.counts.Rose >= 22, "two smaller towns grew")
	t.ok(d.chart.mesh != null and d.chart.mesh.get_surface_count() == 1, "town plan built in one canvas mesh")
	t.ok(d.routes.size() >= 18 and d.counters.size() >= 16, "pedestrian journeys and selling spots")
	t.ok(d.cleared(-1794, -612) and w.carve_guard(-1794, -612) == 1.0, "tree- and crater-free square")
	_planters(t, d._root)
	# Sample the path channel that the terrain shader actually receives.
	for pt in [Vector2(-2241, -671), Vector2(-1251, 415), Vector2(-1209, 455)]:
		var ij := Vector2i((pt + Vector2(2560, 2560)) * 0.5)
		var tile: int = (ij.y >> 7) * 20 + (ij.x >> 7)
		var cells: PackedByteArray = w.understory._fields[tile].decompress(128 * 128 * 8, FileAccess.COMPRESSION_FASTLZ)
		var dist := cells.decode_half(((ij.y % 128) * 128 + ij.x % 128) * 8 + 2)
		t.ok(dist < -1.0, "wall footing gets flagstones at %s" % str(pt))
	var combat = g.sys("combat")
	if combat and combat.encounters:
		for pt: Vector2 in [Vector2(-1794, -612), Vector2(2296, 107), Vector2(-1345, 463)]:
			t.ok(combat.encounters.in_no_foes(pt.x, pt.y) and not combat.encounters.spot_ok(pt.x, pt.y),
				"no ambushes on the new squares")
	var space: PhysicsDirectSpaceState3D = w.root.get_world_3d().direct_space_state
	var player = g.sys("player")
	var excluded: Array[RID] = [player.body.get_rid()]
	var missed := []
	var obstructed := []
	var overlaps := []
	for body: StaticBody3D in d._root.get_children():
		var plots := []
		for id in body.get_shape_owners():
			var shape := body.shape_owner_get_shape(id, 0)
			var xf := body.shape_owner_get_transform(id)
			var tower: bool = shape is CylinderShape3D and shape.radius > 2.5 \
				and is_equal_approx(xf.origin.y - shape.height * 0.5, -4.0)
			var house: bool = shape is BoxShape3D and shape.size.z > 6.0 and shape.size.y > 5.0 \
				and is_equal_approx(xf.origin.y - shape.size.y * 0.5, -0.42)
			if not house and not tower:
				continue
			var ext: Vector2 = Vector2.ONE * shape.radius * 0.86 if tower else Vector2(shape.size.x, shape.size.z) * 0.48
			var polygon := PackedVector2Array()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var q := xf * Vector3(corner.x * ext.x, 0, corner.y * ext.y)
				polygon.append(Vector2(q.x, q.z))
			var pos := Vector2(xf.origin.x, xf.origin.z).round()
			for plot in plots:
				if pos.distance_to(plot[0]) < 29 and not Geometry2D.intersect_polygons(plot[1], polygon).is_empty():
					overlaps.append([body.name, pos, plot[0]])
			plots.append([pos, polygon])
	t.eq(overlaps.size(), 0, "separate wall and tower footprints %s" % str(overlaps.slice(0, 12)))
	var missed_roofs := []
	var old := ""
	for route in d.routes:
		var path: PackedVector3Array = route.points
		if route.city != old:
			old = route.city
			var at := path[0] + U * 18
			player.teleport(at, false)
			g.sys("camera").snap()
			await t.frames(2)
			w.settle(at)
			await t.frames(2)
		for i in range(1, path.size()):
			var a := path[i - 1]
			var b := path[i]
			if not w.ground_ready(b.x, b.z, true) or not w.ground_ready(a.x, a.z, true):
				w.settle((a + b) * 0.5)
				await t.frames(2)
			var side := (b - a).normalized().cross(U)
			var steps := ceili(a.distance_to(b) / 0.73)
			for j in steps + 1:
				var p := a.lerp(b, float(j) / steps)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + U * 1.92, p - U * 0.55, 1, excluded))
				if hit.is_empty() or absf(hit.position.y - p.y) > 0.18:
					if missed.size() < 25:
						missed.append([old, p, hit.get("position")])
					break
			for sign_: int in [-1, 1]:
				var delta := side * sign_ * 1.38
				for h: float in [0.42, 1.49]:
					var up := U * h + delta
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a + up, b + up))
					if not hit.is_empty():
						obstructed.append([old, hit.position])
						break
	t.eq(missed.size(), 0, "walkable floor along every route %s" % str(missed))
	t.eq(obstructed.size(), 0, "passing space in both directions %s" % str(obstructed.slice(0, 18)))
	for p: Vector3 in d.landings:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + U * 0.85, p - U * 0.45))
		if hit.is_empty() or absf(hit.position.y - p.y) > 0.17 or d.roof(p.x, p.z) < p.y:
			missed_roofs.append(p)
	t.eq(missed_roofs.size(), 0, "solid roof ridges below flight clearance %s" % str(missed_roofs.slice(0, 10)))
	var life = g.sys("life")
	for key in ["city", "folk"]:
		var group = life.modules[key]
		await group.load_now()
		var people = group.neighbours
		var n_day := 0
		var n_night := 0
		var counters := 0
		var blocked := []
		var highest := -1
		var flight_clear := true
		var moved := false
		var flying := 0
		for street in people.streets:
			for a in street.people:
				highest = maxi(a.id, highest)
				if Neighbours.working(a, 13.0):
					n_day += 1
				if Neighbours.working(a, 1.0):
					n_night += 1
				if not moved and not (a.at_counter or a.flying):
					var before: float = people.time
					people.time = 0.0
					people._journey(a, street, Vector3.INF, 0.1)
					var start := Vector3(a.x, a.y, a.z)
					people.time = 7.0
					people._journey(a, street, Vector3.INF, 0.1)
					moved = start.distance_to(Vector3(a.x, a.y, a.z)) > 1
					people.time = before
				if a.flying:
					flying += 1
					for p: Vector3 in street.points:
						if p.y < d.roof(p.x, p.z) + 2:
							flight_clear = false
				if a.at_counter:
					counters += 1
					var p := Vector3(a.x, a.y, a.z)
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + U * 1.9, p + U * 0.18))
					if not hit.is_empty():
						blocked.append(p)
		t.ok(moved, "residents advance on the lane")
		if key == "city":
			t.ok(flight_clear and flying > 0, "couriers follow a safe circuit above the roofs")
		t.ok(n_day > n_night and n_night > 0 and counters > 0,
			"%s day/night shifts %d/%d, %d trading" % [key, n_day, n_night, counters])
		t.eq(blocked.size(), 0, "clear of the sales counters %s" % str(blocked))
		t.ok(highest < group.pool.pal_img.get_height(), "fits the shared colour table")
		print("  [districts] ", key, " day ", n_day, ", night ", n_night, ", trading ", counters)

# Match the detail directly to the district's actual planter transforms.
func _planters(t, root: Node3D) -> void:
	var total := 0
	var species := {}
	var mats := {}
	var budget := true
	var aligned := true
	var tiers := true
	for body in root.get_children():
		var at := {}
		for m in body.get_children():
			if m is MultiMeshInstance3D and str(m.name).begins_with("tree"):
				var a: MultiMesh = m.multimesh
				species[a.mesh] = true
				budget = budget and a.mesh.surface_get_array_index_len(0) <= 1650 * 3
				for i in a.instance_count:
					var xf: Transform3D = m.get_meta("placements")[i] if m.has_meta("placements") else a.get_instance_transform(i)
					at[xf.origin] = [xf, m.layers, m.material_override, []]
					total += 1
		for m in body.get_children():
			if not m is MeshInstance3D or not at.has(m.position):
				continue
			var row: Array = at[m.position]
			aligned = aligned and m.transform.is_equal_approx(row[0]) and m.layers == row[1] and m.material_override == row[2]
			tiers = tiers and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and m.visibility_range_end_margin > 1
			row[3].append(m.visibility_range_end / m.transform.basis.x.length())
			mats[m.mesh] = true
		for row in at.values():
			var ends: Array = row[3]
			ends.sort()
			tiers = tiers and ends.size() == 2 and ends[0] >= 32 and ends[0] < ends[1] and ends[1] <= 150
	t.ok(total > 30 and species.size() == 4 and mats.size() == 8, "one shared set of three meshes per cultivar")
	t.ok(budget, "shadow casters exclude subpixel details")
	t.ok(aligned and tiers, "every pot has two independently culled, aligned foliage layers")
