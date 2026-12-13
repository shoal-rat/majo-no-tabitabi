extends RefCounted
## Worker output, mesh bounds, detail tiers and the visible water route.
const FALLS := preload("res://render/falls.gdshader")
const SITES := ["alpine", "bay", "isle", "mesa", "chalk", "blossom"]


func run(t) -> void:
	await t.boot()
	var w = t.root.get_node("G").sys("world")
	var lf = w.landforms
	lf.settle()
	var tri: Dictionary = lf.stats.get("wonder_tris", {})
	var totals := {}
	var tree_parts := 0
	var count := 0
	var sum_tris := 0
	var large := 0
	var small := 0
	var water := [0,0,0,0,0]
	var cliff_drops := []
	var site_limits := {"alpine":float(w._mp.L.summit.y) + 2.0, "mesa":721.0, "bay":389.0,
		"isle":245.0, "chalk":150.0, "blossom":51.0}
	var coastal_drop := 0.0
	var impact := Vector3.INF
	var runnel := Vector3.INF
	var outlet := Vector3.INF
	for node in lf.root.get_children():
		if node is MultiMeshInstance3D and node.name.begins_with("waytree_"):
			tree_parts += 1
			t.ok(node.multimesh.instance_count == 1 and node.visibility_range_end >= lf._wonders.far_range(),
				"the tree supporting the blossom stays visible beyond the added branches")
		if not node is MeshInstance3D:
			continue
		var m := node as MeshInstance3D
		if m.name.begins_with("wonder_"):
			count += 1
			var site := str(m.name).get_slice("_",1)
			for surface in m.mesh.get_surface_count():
				var arrays := m.mesh.surface_get_arrays(surface)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var valid := not verts.is_empty() and not indices.is_empty() and indices.size() % 3 == 0
				for i in indices:
					if i < 0 or i >= verts.size():
						valid = false
						break
				for p in verts:
					if not p.is_finite() or p.y < -15.0 or p.y > float(site_limits.get(site, 330.0)):
						valid = false
						break
				var box := m.mesh.get_aabb()
				t.ok(valid and box.size.x < 260 and box.size.z < 260 and m.mesh.surface_get_material(surface) != null, str(m.name) + " finite, local and shaded")
				sum_tris += indices.size() / 3
				totals[site] = int(totals.get(site,0)) + indices.size() / 3
			if m.name.ends_with("_small"):
				small += 1
				t.ok(m.visibility_range_end < 260 and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "small accents fade early")
			else:
				large += 1
				t.ok(m.visibility_range_end > 560, "profile survives the first rock LOD")
		elif m.material_override is ShaderMaterial and m.material_override.shader == FALLS:
			var mode := int(m.material_override.get_shader_parameter("mode"))
			water[mode] += 1
			if mode != 0 and mode != 3:
				continue
			var verts: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			if mode == 0 and (verts[0].x > 1400.0 or verts[0].x < 120.0):
				_free_fall(t, w, verts, 11 if lf._q == "low" else 25)
			if mode == 0 and verts[0].x < -1000.0:
				coastal_drop = m.mesh.get_aabb().size.y
			if mode == 0 and verts[0].x > 1400.0:
				cliff_drops.append(m.mesh.get_aabb().size.y)
			if verts[0].x < 50.0 or verts[0].x > 120.0:
				continue
			if mode == 0:
				var n := 11 if lf._q == "low" else 25
				impact = verts[verts.size() - 1 - n/2]
				t.ok(absf(m.mesh.get_aabb().size.y - 300.0) < 1.0, "snow falls 300 m to the bench")
				var colors: PackedColorArray = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
				t.ok(colors[0].b > 0.5 and colors[-1].b < 0.5, "fringes and main curtain share one surface")
			elif mode == 3:
				runnel = verts[3]
				outlet = verts[-4]
	t.ok(absf(coastal_drop - 30.0) < 0.1, "visible 30 m chalk plunge")
	t.ok(cliff_drops.size() == 2 and absf(cliff_drops.max() - 674.0) < 1.0, "the taller of the two coastal falls has 674 m of free fall")
	t.ok(tree_parts >= 2, "the waytree crown and trunk have their own bounds")
	for key in SITES:
		t.ok(int(tri.get(key,0)) > 400 and tri.get(key) == totals.get(key), key + " includes its landscape forms")
	t.ok(totals.size() == SITES.size() and small > 0 and large > 0 and count < 60, "bounded static draws at two distances")
	t.ok(sum_tris < (150000 if lf._q == "low" else 660000), "worldwide detail geometry budget")
	t.ok(lf._wonders.groups.is_empty(), "worker buffers released")
	t.ok(water[0] >= 6 and water[1] >= 5 and water[3] >= 5, "spray and brooks accompany the strands")
	print("[wonders] impact ", impact, " channel ", runnel, " outlet ", outlet)
	t.ok(impact.is_finite() and impact.distance_to(runnel) < 0.1, "frost fall reaches the exposed head of the brook")
	if impact.is_finite():
		t.ok(absf(impact.y - w.height_at(impact.x,impact.z)) < 0.6, "impact stays on the hill")
	t.ok(outlet.is_finite() and outlet.distance_to(Vector3(92,88.4,-648)) < 16.8, "brook runs into the tarn")


func _free_fall(t, w, verts: PackedVector3Array, cols: int) -> void:
	# Walk up the main sheet from its final row, excluding the splash
	# and the crest. The leading filaments use a different vertex layout.
	var foot := verts.size() - 1 - cols / 2
	var drop := verts[0].y - verts[foot].y
	var clear := INF
	var samples := 0
	for k in range(foot, 0, -cols):
		var p := verts[k]
		var fraction := (verts[0].y - p.y) / drop
		if fraction < 0.04:
			break
		if fraction > 0.96:
			continue
		clear = minf(clear, p.y - w.height_at(p.x, p.z))
		samples += 1
	print("[survey] drop %.2f m, centre clearance %.2f m, %d rows" % [drop, clear, samples])
	t.ok(samples > 5 and clear > 0.0, "water clears the cliff for the full %.1f m plunge" % drop)
