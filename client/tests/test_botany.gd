extends RefCounted
## Standalone 60 Hz contact probes plus the real streamed meadow and tree.
## Run once with the offscreen renderer too: the dummy driver doesn't store
## MultiMesh transforms, so only a real renderer can verify felling / tint.
const Motion := preload("res://systems/world/meadow_motion.gd")
const GROVE := Vector3(-439.18, 18.222, 144.447)
const FIELD := Vector3(-452.979, 15.258, 148.592)


func _sample(m, p: Vector3) -> Color:
	return m._image.get_pixel(floori(p.x / Motion.CELL) & 63, floori(p.z / Motion.CELL) & 63)


func _foot(t) -> void:
	var m := Motion.new()
	var dummy := Node3D.new()
	m.setup(dummy, null)
	dummy.free()
	var p := Vector3(0.08, 13.0, 0.08)
	var l := p + Vector3.LEFT * 0.16
	var r := p + Vector3.RIGHT * 0.16
	m.advance(Motion.STEP, p, true, 0.0)
	var a := _sample(m, l)
	var b := _sample(m, r)
	t.ok(a.r < -0.5 and b.r > 0.5, "the two sides of the foot part")
	t.ok(absf(b.a / b.b - p.y) < 0.015, "height rejects contact through an upper floor")
	t.eq(_sample(m, p + Vector3.RIGHT).b, 0.0, "undisturbed distant blades")
	m.advance(0.0, p, false, 0.0)
	t.eq(_sample(m, r), b, "no elapsed play time, no spring motion")
	for i in 108:
		m.advance(Motion.STEP, p, true, 0.0)
	t.ok(m._idle > 1.6 and _sample(m, r).b > 0.5, "a stationary stance settles while holding the blades down")
	var normal: int = m._count
	for i in 5:
		m.advance(Motion.STEP, p, false, 0.0)
	t.ok(_sample(m, r).b > 0.12 and _sample(m, r).b < b.b, "release is not instant")
	for i in 19:
		m.advance(Motion.STEP, p, false, 0.0)
	t.ok(_sample(m, r).r < -0.01, "small reverse flick")
	for i in 90:
		m.advance(Motion.STEP, p, false, -9.0)
	t.eq(m._count, 0, "airborne or mounted, nothing stamps the ground")
	t.eq(_sample(m, r).b, 0.0, "released pixels clear")
	m.advance(Motion.STEP, p, true, 0.0)
	t.ok(m._count > normal * 2, "hard landing expands the footprint")
	m.advance(Motion.STEP, p + Vector3.RIGHT * 50.0, true, 0.0)
	t.ok(m._count < normal * 2 and _sample(m, l).b == 0.0, "teleport clears history without dragging a stripe")
	m.advance(Motion.STEP, p, true, 0.0)
	m.advance(Motion.STEP, p + Vector3.RIGHT * 1.6, true, 0.0)
	t.ok(_sample(m, p + Vector3.RIGHT * 0.8).b > 0.43, "the swept sole has no gaps")
	var values := []
	for rate in [30, 60, 120]:
		m.advance(Motion.STEP, p + Vector3.RIGHT * 10.0, false, 0.0)
		m.advance(Motion.STEP, p, true, 0.0)
		for i in rate / 2:
			m.advance(1.0 / rate, p + Vector3.RIGHT * (3.0 * (i + 1) / rate), true, 0.0)
		values.append(_sample(m, p + Vector3(0.8, 0.0, 0.32)).b)
	t.ok(values[0] > 0.01 and absf(values[0] - values[1]) < 0.009 and absf(values[1] - values[2]) < 0.009, "30 / 60 / 120 Hz trail %s" % [values])


func _mesh(t, batch, name: String) -> void:
	var mesh: ArrayMesh = batch.mm.mesh
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var buds: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM0]
	var veins: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM1]
	var ok := idx.size() % 3 == 0 and normals.size() == verts.size()
	for i in idx:
		ok = ok and i >= 0 and i < verts.size()
	for i in verts.size():
		ok = ok and verts[i].is_finite() and normals[i].length() > 0.95
	print("  [botany] ", name, " ", idx.size() / 3, " triangles, ", verts.size(), " vertices")
	t.ok(ok, name + " valid triangle indices, positions and normals")
	t.ok(idx.size() >= 1800 and idx.size() < 250000, name + " geometry budget")
	t.eq([buds.size(), veins.size()], [verts.size() * 4, verts.size() * 2], name + " per-vertex pivot, phase and vein coordinates")
	t.ok(mesh.get_aabb().size.z > 0.21, name + " has depth")
	t.eq(batch.view.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, name + " no second caster")


func _instance(batch, p: Vector3) -> int:
	for i in batch.used:
		if batch.mm.get_instance_transform(i).origin.distance_to(p) < 0.05:
			return i
	return -1


func _live_tree(t, g, batch) -> void:
	var w = g.sys("world")
	var trees = g.sys("craft").trees
	var tree: Dictionary = trees.find(GROVE, 0.5)
	t.ok(not tree.is_empty(), "cuttable broadleaf from the same chunk")
	if tree.is_empty():
		return
	var i := _instance(batch, GROVE)
	t.ok(i >= 0, "near batch retains the trunk's transform")
	if i < 0:
		return
	var pivot: Node3D = trees._tree_node(tree, false)
	var moving := false
	for c in pivot.get_children():
		if c is MultiMeshInstance3D and c.multimesh.mesh == batch.mm.mesh:
			moving = c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.ok(moving, "the physical tree takes the near leaf mesh on its pivot")
	pivot.free()
	var before: Color = batch.mm.get_instance_color(i)
	trees._tint_k(tree, 0.0)
	w.botany.follow(GROVE)
	t.ok(batch.mm.get_instance_color(i).g < before.g, "scorch changes the real foliage tint")
	trees._hide(tree, true)
	w.botany.follow(GROVE)
	t.eq(_instance(batch, GROVE), -1, "no floating foliage after a cut")
	trees._hide(tree, false)
	trees._tint_k(tree, 1.0)
	w.botany.follow(GROVE)
	var j := _instance(batch, GROVE)
	t.ok(j >= 0 and batch.mm.get_instance_color(j).is_equal_approx(before), "restored transform and colour")


# Exercise the complete imported catalogue, including plants outside the
# initial stream radius and separate site meshes. Register secondary parts
# first to catch dependencies on GLB node or chunk order.
func _catalogue(t, w) -> void:
	var green = w.botany
	var expected := {}
	var parts := []
	var buf := PackedFloat32Array([1,0,0,0, 0,1,0,0, 0,0,1,0, 1,1,1,1, 1,1,1,1])
	var species := 0
	var sites := 0
	var overlays := 0
	for id: String in w._protos:
		var row: Dictionary = w._protos[id]
		var site := id.begins_with("im_siteTree_")
		var overlay := id.ends_with("_detail")
		var kind := str(row.def.kind) if row.get("def") is Dictionary else ""
		if not site and not overlay and not kind in ["tree", "plant"] and not id in ["flora_stump", "flora_log1", "flora_logMoss", "flora_fallen1"]:
			continue
		if row.parts.is_empty():   # a species the bake never had: only the grove draws it (world/woods.gd)
			t.ok(load("res://systems/world/tree_kit.gd").has(id.trim_prefix("flora_")), id + " has a body in the tree kit")
			continue
		var name := "site_" + id.get_slice("_", 2) if site else id.trim_prefix("flora_").trim_suffix("_detail")
		var owner_count := 0
		var required := 0 if overlay or (site and not row.parts[0].card) else 1
		if site:
			sites += required
		elif overlay:
			overlays += 1
		else:
			species += 1
		if name in ["gorse", "bushBerry", "apple"]:
			required += 1
		var model: Array = w._proto(id).duplicate()
		if kind == "plant" and model.size() > 1:
			# Force heads, pads or caps to arrive before their parent stem.
			var primary := int(row.parts[0].wm)
			model.sort_custom(func(a, b): return int(a[1]) != primary and int(b[1]) == primary)
		for part in model:
			var m := MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = part[0]
			mm.instance_count = 1
			mm.buffer = buf
			m.multimesh = mm
			m.material_override = w._inst_material(int(part[1]), bool(part[2]), int(part[3]), str(part[4]), float(part[5]))
			parts.append(m)
			green.index_block("catalogue", id, part, m, buf, w._protos)
			if m.has_meta("spray_batch"):
				owner_count += 1
				expected[m.get_meta("spray_batch")] = true
			if kind == "plant" and not overlay:
				t.ok(m.has_meta("botanical_reach"), id + " all coarse plant parts have a handoff")
		t.eq(owner_count, required, id + " one owner per plant or fruit layer")
	green.prepare(true)
	var group := preload("res://systems/world/botany.gd").Group.new()
	group.xyz.append(Vector3.ZERO)
	group.vertical.append(0.5)
	t.eq(group.distance_squared(Vector3.UP * 16.0, 0), 64.0, "tall crowns stay detailed on overflight")
	t.eq(group.distance_squared(Vector3.RIGHT * 16.0, 0), 256.0, "a tall tree keeps its horizontal budget")
	for name in expected:
		var batch = green._batches[name]
		var mesh: ArrayMesh = batch.mm.mesh
		t.eq(mesh.get_surface_count(), 1, str(name) + " publishes a surface")
		if not mesh.get_surface_count():
			continue
		var arr := mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		# The landmark tree has 348 baked crown cards, almost twice
		# the other broadleaf variants. Its mesh is shared separately.
		var limit := 96000 if name == "ancient" else 83000
		var ok := indices.size() > 0 and indices.size() % 3 == 0 and indices.size() < limit * 3
		var extent := mesh.get_aabb().size
		t.ok(extent.is_finite() and extent.x > 0.0 and extent.y > 0.0 and extent.z > 0.0,
			str(name) + " has a three-dimensional silhouette")
		t.eq([arr[Mesh.ARRAY_CUSTOM0].size(), arr[Mesh.ARRAY_CUSTOM1].size()],
			[verts.size() * 4, verts.size() * 2], str(name) + " supplies pivots and vein coordinates")
		if str(name).begins_with("lily"):
			var pad: Dictionary = w._protos["flora_" + str(name)].crown
			t.ok(mesh.get_aabb().size.x >= pad.rx * 1.81, "pads extend to their original outer ring")
		for i in verts.size():
			ok = ok and verts[i].is_finite() and normals[i].length_squared() > 0.89
		for i in indices:
			ok = ok and i >= 0 and i < verts.size()
		if name in ["beech", "birch", "maple1", "pine1", "broad3", "ancient", "willow1", "oak"]:
			var paint: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM1]
			var tints: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
			var colour := Vector2.ZERO
			var count := 0
			for i in verts.size():
				if paint[2 * i] >= -0.5:
					continue
				count += 1
				colour += tints[i]
			colour /= maxf(1.0, count)
			t.ok(count >= 200 and count < 700, str(name) + " fluted continuous root collar within budget")
			t.ok(colour.x > 0.012 and colour.y > 0.006, str(name) + " live root pigment")
			if name in ["beech", "birch"]:
				t.ok(colour.y > 0.135 and colour.y / colour.x > 0.8, str(name) + " silver bark carries into the roots")
			if name == "maple1":
				t.ok(colour.y < 0.069 and colour.y / colour.x < 0.7, "maple keeps its warm dark root wood")
			print("  [collar] ", name, " ", count, " ", colour)
		t.ok(ok, str(name) + " finite, bounded indexed geometry")
		print("  [specimen] ", name, " ", indices.size() / 3)
	for m in parts:
		if m.has_meta("botanical_reach"):
			t.eq(m.material_override.get_shader_parameter("botanical_reach"), m.get_meta("botanical_reach"), "mask enabled only on publication")
		m.free()
	green.drop("catalogue")
	print("  [catalogue] ", species, " species and wood, ", sites, " site crowns, ", overlays, " overlays")
	t.ok(species >= 46 and sites >= 6 and overlays >= 10, "full flora catalogue available")


func run(t) -> void:
	_foot(t)
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	var tier := str(g.quality.get("name", "high"))
	var green = w.botany
	w.settle(FIELD)
	green.follow(FIELD)
	t.ok(w.meadow._texture != null and w.meadow._materials.size() >= 3, "shared motion exists on close rings")
	var patch: ArrayMesh = w._grass.get_child(0).multimesh.mesh
	var verts: PackedVector3Array = patch.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	t.eq(verts.size() % (13 if tier in ["high", "ultra"] else 10), 0, "all tiers select ridged close blades")
	_catalogue(t, w)
	if tier == "low":
		t.ok(green._batches.broad2.reach < 16.0, "low bounds the detail radius")
	for id in ["flower1", "broad2", "bush1", "pine1", "fern1"]:
		var batch = green._batches.get(id)
		t.ok(batch != null, "prototype for " + id)
		if batch:
			_mesh(t, batch, id)
	var flowers = green._batches.get("flower1")
	var tree = green._batches.get("broad2")
	if not flowers or not tree:
		return
	t.ok(flowers.used > 0, "field camera collects local flower sprays")
	t.ok(flowers.view.material_override.get_shader_parameter("meadow_field") == w.meadow._texture, "flowers and blades sample the same field")
	green.follow(GROVE)
	if DisplayServer.get_name() != "headless":
		_live_tree(t, g, tree)
	green.follow(GROVE + Vector3.UP * 100.0)
	t.eq(tree.mm.visible_instance_count, 0, "overflight retires the near geometry")
	var key: String = w.chunk_key(GROVE.x, GROVE.z)
	w._drop_instances(key)
	t.ok(not green._chunks.has(key), "no retained block after unloading")
	w._load_instances(key)
	green.follow(GROVE)
	t.ok(green._chunks.has(key) and green._batches.broad2 == tree, "reload reuses the mesh and batch")
