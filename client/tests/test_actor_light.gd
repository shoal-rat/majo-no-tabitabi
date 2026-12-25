extends RefCounted
## Exercise the fitted mesh and the actual material bindings. The standalone
## --check-light command additionally hashes all vertex data in every file.
const Sheet := preload("res://systems/look/actor_light.gd")


func _one(t, id: String, path: String, full: bool) -> int:
	var source := load("res://assets/web/models/" + path) as PackedScene
	t.ok(source != null, id + " imported")
	if not source:
		return 0
	var root := source.instantiate() as Node3D
	Actor.fit_rest_mesh(root, id)
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var low := Sheet.find(id, meshes, false)
	t.ok(not low.is_empty() and low.atlas == null, id + " measures alone create no texture")
	var alternate: bool = not full and Sheet._index.get(id, {}).has("low")      # another cut of the clothes, which has no creases baked
	var sheet := Sheet.find(id, meshes, not alternate)
	if alternate:
		t.ok(Sheet.find(id, meshes, true).is_empty(), id + " simpler Low clothes cannot use the high atlas")
	t.ok(not sheet.is_empty() and (alternate or sheet.atlas is ImageTexture), id + " rest model found")
	if sheet.is_empty():
		root.free()
		return 0
	var again := Sheet.find(id, meshes, not alternate)
	t.ok(again.atlas == sheet.atlas, id + " clone reuses the atlas")
	var expected := 0
	var found := 0
	var entries: Dictionary = sheet.panel
	var clean := true
	var fitted := true
	for mi: MeshInstance3D in meshes:
		for s in mi.mesh.get_surface_count():
			var k := "%d:%d" % [mi.mesh.get_instance_id(), s]
			var mat := mi.get_active_material(s)
			var kind := Look.kind_of(mat.resource_name if mat else "")
			var props := Look._base(mat)
			if kind == "cloth":
				fitted = fitted and entries.has(k) and is_equal_approx(entries[k][0], Look._uv_metres(mi.mesh, s))
			if not (kind in ["cloth", "skin"] and not props.blend and props.alpha <= 0.01):
				clean = clean and (not entries.has(k) or entries[k][1] == -1)
				continue
			found += 1
			if alternate:
				clean = clean and (not entries.has(k) or entries[k][1] == -1)
				continue
			clean = clean and entries.has(k) and entries[k][1] == expected
			expected += (mi.mesh as ArrayMesh).surface_get_array_len(s)
	t.ok(fitted and sheet.head.is_equal_approx(Look._head_centre(meshes)), id + " face centre and fabric scale")
	t.ok(clean and (expected == 0 if alternate else expected > 0 and expected == Sheet._index[id].length), id + " occlusion only on opaque skin and cloth")
	if id == "char_elaina":
		var other := meshes.duplicate()
		other.reverse()
		t.ok(Sheet.find(id, other, true).is_empty(), "a changed surface order falls back")
		var row: Dictionary = Sheet._index[id].duplicate(true)
		row.length += 1
		t.ok(Sheet.bind_layout(row, meshes, true, Sheet._data).is_empty(), "truncated or resized record falls back")
		t.ok(Sheet.find("char_unknown", meshes, true).is_empty(), "other models do not inherit the last sheet")
	Look.apply(root, id, {"character": true})
	var linked := 0
	var right := true
	for mi: MeshInstance3D in meshes:
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as ShaderMaterial
			if not mat or not mat.get_shader_parameter("has_ao"):
				continue
			linked += 1
			var k := "%d:%d" % [mi.mesh.get_instance_id(), s]
			var index := int(mat.get_shader_parameter("ao_first"))
			right = right and entries.has(k) and index == entries[k][1] and index >= 0
			right = right and mat.get_shader_parameter("ao_tex") == sheet.atlas
	t.ok(right and linked == (0 if alternate else found), id + " shared sampler with the correct offsets, on every tier")
	root.free()
	return found


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var high: bool = g.quality.get("name") != "low"
	var n := 0
	for id in ["elaina", "elaina_apprentice", "elaina_swim_a", "elaina_swim_b", "elaina_voile", "fran", "innkeeper"]:
		n += _one(t, "char_" + id, "journey/" + id + ".glb", high)
	n += _one(t, "char_villager_c", "chars/char_villager_c.glb", high)
	t.eq(n, 110 if high else 151, "representative surfaces across outfits, companions and opponents")
	t.eq(Sheet._index.size(), 20, "production creases")
	var shaded := 0
	for id in Sheet._index:
		shaded += int(Sheet._index[id].length)
	t.eq(Sheet._data.size(), shaded, "one byte per shaded vertex")
	t.ok(shaded < 256 * 1024, "shaded vertices of all figures together")
