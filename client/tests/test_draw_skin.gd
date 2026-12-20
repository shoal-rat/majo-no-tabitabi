extends RefCounted
## Compare the sparse GL data to the live fitted meshes, including the
## vertex addresses used by the ink and crease passes. This test also
## works with the dummy renderer, which never uses the new path in play.
const SkinDraw := preload("res://actors/draw_skin.gd")
const Shapes := preload("res://actors/skin_shapes.gd")


func _decode(t, src: ArrayMesh, baked: ArrayMesh, name: String) -> void:
	var sheet: Image = baked.get_meta(&"pose_sheet").get_image()
	var error := Vector2.ZERO
	var weights := 0.0
	var addresses := true
	var valid := true
	for i in src.get_surface_count():
		var base := src.surface_get_arrays(i)
		var copy := baked.surface_get_arrays(i)
		var shapes := src.surface_get_blend_shape_arrays(i)
		var table: PackedFloat32Array = copy[Mesh.ARRAY_CUSTOM0]
		for field in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX, Mesh.ARRAY_BONES]:
			addresses = addresses and base[field] == copy[field]
		addresses = addresses and src.surface_get_material(i) == baked.surface_get_material(i)
		var w: PackedFloat32Array = base[Mesh.ARRAY_WEIGHTS]
		for j in w.size():
			weights = maxf(weights, absf(w[j] - copy[Mesh.ARRAY_WEIGHTS][j]))
		for j in base[Mesh.ARRAY_VERTEX].size():
			var first := int(table[2 * j])
			var last := first + int(table[2 * j + 1])
			if first < 0 or first > last or last * 2 > sheet.get_width() * sheet.get_height():
				valid = false
				break
			for k in shapes.size():
				var p: Vector3 = base[Mesh.ARRAY_VERTEX][j]
				var n: Vector3 = base[Mesh.ARRAY_NORMAL][j]
				if first < last:
					var x := 2 * first % sheet.get_width()
					var y := 2 * first / sheet.get_width()
					var a := sheet.get_pixel(x, y)
					if a.a == k:
						var b := sheet.get_pixel(x + 1, y)
						p += Vector3(a.r, a.g, a.b)
						n += Vector3(b.r, b.g, b.b)
						first += 1
				error = error.max(Vector2(p.distance_to(shapes[k][Mesh.ARRAY_VERTEX][j]),
					n.distance_to(shapes[k][Mesh.ARRAY_NORMAL][j])))
			valid = valid and first == last
	t.ok(valid and addresses, name + " all shape addresses and material seams")
	t.ok(weights <= 1.0 / 65535.0 + 1e-7, name + " four UNorm16 weights")
	t.ok(error.x < 0.00025 and error.y < 0.002, name + " deltas within a quarter millimetre: " + str(error))


func _outfit(t, tag: String) -> void:
	var a := Actor.create("char_" + tag, "res://assets/web/models/journey/" + tag + ".glb")
	var face: MeshInstance3D = a._face_mesh
	var old := face.name
	face.name = "edited_face"
	t.ok(Shapes.panel(face) == null, "an unfamiliar panel keeps native shapes")
	face.name = old
	var writer := SkinDraw.new()
	var panels := 0
	var rigid := 0
	for mi in a.skeleton.get_children():
		if not mi is MeshInstance3D or not mi.skin:
			continue
		if not mi.mesh.get_blend_shape_count():
			if Shapes.panel(mi) == mi.mesh:
				rigid += 1
			continue
		var baked := Shapes.panel(mi)
		t.ok(baked and baked.get_blend_shape_count() == 0 and Shapes.panel(mi) == baked, "cached " + str(mi.name))
		if not baked:
			continue
		_decode(t, mi.mesh, baked, tag + "/" + str(mi.name))
		writer._replace(mi, baked)
		panels += 1
	t.ok(panels >= 1 and rigid > 0, tag + " reuses unmodified surfaces")
	if face.has_meta(SkinDraw.SLOT):
		var blink: int = a._face_idx.blink
		SkinDraw.morph(face, blink, 0.75)
		var slot := int(face.get_meta(SkinDraw.FIRST)) + blink
		var mat := face.get_active_material(0) as ShaderMaterial
		t.ok(mat.get_shader_parameter(&"mv_pose") == writer._texture, "own face receives the pose")
		t.ok(is_equal_approx(writer._pose.get_pixel(slot, 3).r, 0.75), "eyelid reaches its own slot")
		if a.lap:
			a.seated_fold(1.0)
			t.ok(writer._pose.get_pixel(slot, 3).r == 0.75, "fold never overwrites eyelid")
			for i in a._seat_panels.size():
				var panel: MeshInstance3D = a._seat_panels[i]
				var dst := int(panel.get_meta(SkinDraw.FIRST)) + a._seat_keys[i]
				t.ok(writer._pose.get_pixel(dst, 3).r == 1.0, "matching gathered fabric and relief")
	# Keep override RIDs alive until the dummy renderer releases its dirty
	# mesh list. The live renderer flushes that queue at the next draw.
	var hold: Array[Material] = []
	for mi in a.skeleton.get_children():
		if mi is MeshInstance3D and mi.has_meta(SkinDraw.SLOT):
			for i in mi.mesh.get_surface_count():
				hold.append(mi.get_active_material(i))
	a.free()
	writer.free()


func run(t) -> void:
	await t.boot()
	var bytes := FileAccess.get_file_as_bytes(Shapes.FILE)
	t.ok(not Shapes.read(bytes).is_empty(), "shipped pose data verifies")
	bytes[0] ^= 1
	t.ok(Shapes.read(bytes).is_empty() and Shapes.read(bytes.slice(0, 24)).is_empty(), "reject damage or truncation")
	for tag in ["elaina", "elaina_apprentice", "elaina_swim_a", "elaina_swim_b", "elaina_voile", "fran", "saya", "exam_witch", "innkeeper", "elaina_father", "elaina_mother"]:
		_outfit(t, tag)
