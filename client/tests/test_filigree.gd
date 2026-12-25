extends RefCounted

const Wardrobe := preload("res://systems/player/wardrobe.gd")
const Fire := preload("res://systems/fx/flames.gd")


func _places(t, g) -> void:
	var world = g.sys("world")
	var phone: bool = g.quality.get("compact_world", false)
	var sea := 0
	var stack_ok := true
	for item in world.root.get_children():
		if item.name.begins_with("SeaStack_"):
			var box: AABB = item.transform * item.mesh.get_aabb()
			stack_ok = stack_ok and (box.position.x > PlayerSystem.EDGE or box.end.x < -PlayerSystem.EDGE
				or box.position.z > PlayerSystem.EDGE or box.end.z < -PlayerSystem.EDGE)
			sea += 1
	t.ok(stack_ok and sea == (0 if phone else 10), "distant coasts beyond the last accessible metre")
	world.settle(world.anchor("home"))
	var grove_count := 0
	var tree_count := 0
	var good := true
	var hull := 30 if world.R.tree < 800.0 else 18        # two belts where the hulls begin nearer
	for node in world.skyline.cells.values():
		if not node:
			continue
		grove_count += 1
		tree_count += node.multimesh.instance_count
		good = good and node.multimesh.mesh.surface_get_array_index_len(0) == hull * 3
		good = good and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		good = good and node.visibility_range_end > world.R.tree
	print("[skyline] home ", grove_count, " batches, ", tree_count, " crowns")
	t.ok(good and (grove_count == 0 if phone else grove_count > 0), "%d triangles per outer tree, culled separately" % hull)
	var instances := 0
	var vertices := 0
	for key in world.details.LAYOUT:
		var row: Dictionary = world._chunks[key]
		var parent := Node3D.new()
		var holder := Node3D.new()
		holder.name = "chunk_" + key
		holder.position = Vector3(row.centre[0], 0, row.centre[1])
		parent.add_child(holder)
		world.details.attach(parent, row, world.height_at)
		var drawn := holder.get_children().filter(func(n): return not (n is StaticBody3D))   # pots and poles stop a walker too
		t.eq(drawn.size(), 0 if phone else world.details.LAYOUT[key].size(), key + " batches")
		for mi in drawn:
			var array: Array = mi.mesh.surface_get_arrays(0)
			var pos: PackedVector3Array = array[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = array[Mesh.ARRAY_NORMAL]
			var valid := true
			for i in pos.size():
				if not pos[i].is_finite() or not normals[i].is_normalized():
					valid = false
					break
			var indices: PackedInt32Array = array[Mesh.ARRAY_INDEX]
			for i in indices:
				valid = valid and i >= 0 and i < pos.size()
			vertices += pos.size()
			instances += 1
			t.ok(valid and mi.mesh.get_surface_count() == 1 and indices.size() < 72000, str(mi.name) + " valid single surface")
			var at: Vector3 = (holder.transform * mi.transform).origin
			if mi.name == "Relief_pier":
				var slot: Vector3 = (holder.transform * mi.transform) * Vector3(0, 1.66, 18)
				t.ok(slot.distance_to(Vector3(2374.967, 1.66, 360.0)) < 0.02, "matches the seaward deck bearing")
			if mi.name == "Relief_cathedral":
				t.ok(at.distance_to(Vector3(-2160, 46, -680)) < 0.01 and is_equal_approx(mi.scale.x, 1.45), "cathedral bake scale")
		parent.free()
	print("[relief] ", instances, " sites, ", vertices, " vertices")
	# Resetting FX during a scene change must not leave a dark, stale grate.
	var room = world._hearth
	room.update(Vector3(2055, 24.1, -38), 0.0)
	var first = room._fire
	var depth: float = room._coals.position.z
	t.ok(depth - 0.031 > -41.69 and depth + 0.035 < -41.6175, "flame envelope clears the fireback and grille")
	t.ok(first and first.count == 17, "grate has seven tongues and ten sparks")
	g.sys("fx").flames_mod.clear()
	room.update(Vector3(2055, 24.1, -38), 0.1)
	t.ok(first.removed and room._fire != first and room._fire.count == 17, "rebind on scene reset")
	room.update(Vector3.ZERO, 0.2)
	t.eq(room._fire.count, 0, "grate sleeps outside")
	var water = g.sys("water")
	var cam := Vector3(2444, 2, -283)
	var base: float = water.swell_at(2446, -277, 17, 18.966, cam)
	var still: float = water.swell_at(2446, -277, 17, 18.966, cam, 0.0) - base
	var gale: float = water.swell_at(2446, -277, 17, 18.966, cam, 2.0) - base
	t.ok(absf(still) > 0.0001 and absf(still * 1.36 - gale * 0.72) < 0.0001, "wind gain matches the rendered trains")
	t.eq(water.swell_at(2446, -277, 2, 18.966, cam, 2.0), 0.0, "short trains fade at the shore")


func run(t) -> void:
	var flame := Fire.combustion_mesh().surface_get_arrays(0)
	var depths := PackedFloat32Array([0, 0, 0, 0, 0])
	var edges := {}
	for i in flame[Mesh.ARRAY_VERTEX].size():
		var part := roundi(flame[Mesh.ARRAY_TEX_UV][i].x)
		depths[part] = maxf(depths[part], absf(flame[Mesh.ARRAY_VERTEX][i].z))
	var indices: PackedInt32Array = flame[Mesh.ARRAY_INDEX]
	for i in range(6, indices.size()):
		var a := indices[i]
		var b := indices[i - 2 if i % 3 == 2 else i + 1]
		var pair := Vector2i(mini(a, b), maxi(a, b))
		edges[pair] = edges.get(pair, 0) + 1
	t.ok(edges.values().all(func(v): return v == 2), "each spark and tongue is a closed mesh")
	for j in range(1, 5):
		t.ok(depths[j] > 0.1, "piece %d has a side silhouette" % j)
	await t.boot()
	var g = t.root.get_node("G")
	_places(t, g)
	for row in Wardrobe.OUTFITS:
		var actor := Actor.create(row.asset, "res://assets/web/models/" + row.file)
		var relief := actor.skeleton.get_node_or_null("GarmentRelief") as MeshInstance3D
		if g.quality.get("name") == "low":
			t.ok(not relief, "low skips fine trim")
		else:
			t.ok(relief and relief.skin != null, row.id + " skinned")
			if relief:
				var count: int = relief.mesh.get_meta("seams")
				var a := relief.mesh.surface_get_arrays(0)
				var good := true
				var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				for j in verts.size():
					var total := 0.0
					for i in 4:
						total += a[Mesh.ARRAY_WEIGHTS][4 * j + i]
						var bone: int = a[Mesh.ARRAY_BONES][4 * j + i]
						good = good and bone >= 0 and bone < relief.skin.get_bind_count()
					good = good and absf(1.0 - total) < 0.001 and verts[j].is_finite() and a[Mesh.ARRAY_NORMAL][j].is_normalized()
				for shape in relief.mesh.surface_get_blend_shape_arrays(0):
					var points: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
					for i in points.size():
						good = good and points[i].distance_to(verts[i]) < 0.64
				var n := int(a[Mesh.ARRAY_INDEX].size() / 3)
				print("[needle] ", row.id, " ", count, " seams, ", n, " triangles")
				t.eq(count, {"elaina": 10, "apprentice": 3, "swim_a": 5, "swim_b": 2, "voile": 3}[row.id], row.id + " worked edges")
				t.ok(good and n > 1500 and n < 10500, row.id + " normalised weights, shape deltas and detail budget")
				var copy := Actor.create(row.asset, "res://assets/web/models/" + row.file)
				t.eq(copy.skeleton.get_node("GarmentRelief").mesh, relief.mesh, "wardrobe reuses the fitted mesh")
				copy.free()
		actor.free()
