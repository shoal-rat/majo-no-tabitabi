extends RefCounted
## All expressions must retain their original skin, UV seams and surface indexing.
const Portrait := preload("res://actors/portrait_mesh.gd")


func run(t) -> void:
	await t.boot()
	var neutral := {}
	for id in ["elaina_apprentice", "elaina", "elaina_swim_a", "elaina_swim_b", "elaina_voile", "fran"]:
		var path := "res://assets/web/models/journey/%s.glb" % id
		var root := (load(path) as PackedScene).instantiate()
		var mi := root.find_child("akari_face", true, false) as MeshInstance3D
		var hair := root.find_child("akari_hair", true, false) as MeshInstance3D
		var previous := hair.mesh as ArrayMesh if hair else null
		var strands := {}
		if id == "fran":
			for name in ["fran_hair", "fran_hairShade", "fran_hairGlint"]:
				var part := root.find_child(name, true, false) as MeshInstance3D
				strands[part] = part.mesh
		var source := mi.mesh as ArrayMesh
		var skin := mi.skin
		Portrait.fit(root, "char_" + id)
		var fitted := mi.mesh as ArrayMesh
		t.ok(source != fitted and mi.skin == skin, id + " keeps the rig and source mesh")
		t.ok(fitted.get_surface_count() == 6 and fitted.get_blend_shape_count() == 13, id + " six surfaces, 13 shapes")
		var same_person := true
		var topology := true
		var finite := true
		var expressions := true
		var changed := 0
		for k in source.get_blend_shape_count():
			expressions = expressions and source.get_blend_shape_name(k) == fitted.get_blend_shape_name(k)
		for s in source.get_surface_count():
			var before := source.surface_get_arrays(s)
			var after := fitted.surface_get_arrays(s)
			topology = topology and source.surface_get_material(s) == fitted.surface_get_material(s)
			for field in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
				topology = topology and before[field] == after[field]
			if id.begins_with("elaina"):
				var name := fitted.surface_get_material(s).resource_name
				if not neutral.has(name):
					neutral[name] = after[Mesh.ARRAY_VERTEX]
				same_person = same_person and (neutral[name] == after[Mesh.ARRAY_VERTEX])
			var old := source.surface_get_blend_shape_arrays(s)
			var shapes := fitted.surface_get_blend_shape_arrays(s)
			for k in range(-1, shapes.size()):
				var data: Array = after if k < 0 else shapes[k]
				var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
				var prev: PackedVector3Array = before[Mesh.ARRAY_VERTEX] if k < 0 else old[k][Mesh.ARRAY_VERTEX]
				topology = topology and points.size() == prev.size()
				for i in points.size():
					finite = finite and points[i].is_finite() and normals[i].is_normalized()
					if points[i] != prev[i]:
						changed += 1
						expressions = expressions and points[i].distance_to(Portrait._face(prev[i])) < 0.00001
		t.ok(topology, id + " material, UVs, indices and weights unchanged")
		t.ok(finite, id + " all normals and positions finite")
		t.ok(expressions and changed > 5000, id + " expressions use the same continuous field as the base face")
		if id.begins_with("elaina"):
			t.ok(same_person and neutral.size() == 6, id + " same features after changing clothes")
			if previous and hair:
				_fringe(t, id, previous, hair.mesh)
			else:
				t.fail("missing hair " + id)
		for part in strands:
			_fringe(t, part.name, strands[part], part.mesh, true)
		var copy := (load(path) as PackedScene).instantiate()
		Portrait.fit(copy, "char_" + id)
		t.eq(copy.find_child("akari_face", true, false).mesh, fitted, id + " wardrobes reuse the derived face")
		copy.free()
		root.free()


func _fringe(t, id: String, previous: ArrayMesh, hair: ArrayMesh, temple := false) -> void:
	var a := previous.surface_get_arrays(0)
	var b := hair.surface_get_arrays(0)
	var before: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var after: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = b[Mesh.ARRAY_NORMAL]
	var seams := {}
	var valid := before.size() == after.size()
	var count := 0
	var tip := Vector3.ZERO
	var clear := true
	var warp := Portrait._temple if temple else Portrait._fringe
	for i in before.size():
		var p := before[i]
		var q := after[i]
		if seams.has(p):
			valid = valid and q == seams[p]
		seams[p] = q
		valid = valid and q.is_finite() and normals[i].is_normalized()
		if p.z > 0.079 and absf(p.x) < 0.018 and p.y > 1.38 and (tip == Vector3.ZERO or q.y < tip.y):
			tip = q
		if p != q:
			count += 1
			valid = valid and q.distance_to(warp.call(p)) < 0.00001
		if temple and p.z > 0.075 and absf(p.y - 1.395) < 0.007 and absf(p.x) < 0.043:
			clear = clear and absf(q.x) > absf(p.x) + 0.006
		if p.z < 0.036 or p.y > 1.49 or p.y < 1.32:
			valid = valid and p == q
	t.ok(valid and count > (24 if temple else 100), id + " forelocks keep split seams, crown and long hair")
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var flipped := 0
	for k in range(0, indices.size(), 3):
		var i := indices[k]
		var j := indices[k + 1]
		var z := indices[k + 2]
		if before[i] == after[i] and before[j] == after[j] and before[z] == after[z]:
			continue
		var src := (before[j] - before[i]).cross(before[z] - before[i])
		var dst := (after[j] - after[i]).cross(after[z] - after[i])
		if src.length_squared() > 1e-16 and src.dot(dst) <= 0.0:
			flipped += 1
	t.eq(flipped, 0, id + " no folded or collapsed forelock walls")
	if temple:
		t.ok(clear, id + " leave the lash line in view")
	else:
		t.ok(tip.y > 1.38 and tip.y < 1.402 and absf(tip.x) < 0.015, id + " tip tapers between the pupils")
	for field in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
		t.ok(a[field] == b[field], id + " original hair bindings and UVs")
