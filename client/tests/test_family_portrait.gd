extends RefCounted
## A hole below an eye was visible in the neutral pose and remained after
## blinking. Cast a grid from in front of each socket through the two
## opaque surfaces. Eyelashes, highlights and hair cannot hide a miss.
const Actor := preload("res://actors/actor.gd")
const Rest := preload("res://actors/rest_fit.gd")


func _holes(mesh: ArrayMesh, shape: int) -> int:
	var rays := PackedVector2Array()
	for side: int in [-1, 1]:
		for x in range(22, 51, 4):
			for y in range(1375, 1411, 2):
				rays.append(Vector2(side * x, y) * 0.001)
	for s in mesh.get_surface_count():
		if mesh.surface_get_material(s).resource_name not in ["Face", "EyeWhite"]:
			continue
		var base := mesh.surface_get_arrays(s)
		var indices: PackedInt32Array = base[Mesh.ARRAY_INDEX]
		var src: Array = base if shape < 0 else mesh.surface_get_blend_shape_arrays(s)[shape]
		var pts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		for i in range(0, indices.size(), 3):
			var a := pts[indices[i]]
			if a.z < 0.037 or a.y < 1.355 or a.y > 1.43:
				continue
			var b := pts[indices[i + 1]]
			var c := pts[indices[i + 2]]
			var p := Vector2(a.x, a.y)
			var q := Vector2(b.x, b.y)
			var r := Vector2(c.x, c.y)
			var lo := p.min(q).min(r)
			var hi := p.max(q).max(r)
			if hi.y < 1.375 or lo.y > 1.411 or lo.x > 0.051 or hi.x < -0.051:
				continue
			for k in range(rays.size() - 1, -1, -1):
				var dot := rays[k]
				if dot.y < lo.y or dot.y > hi.y or dot.x < lo.x or dot.x > hi.x:
					continue
				if Geometry2D.point_is_inside_triangle(dot, p, q, r):
					rays.remove_at(k)
			if not rays.size():
				return 0
	return rays.size()


func _seams(t, tag: String) -> void:
	var path := "res://assets/web/models/journey/%s.glb" % tag
	var a := Actor.create("char_" + tag, path)
	var trim := a.skeleton.get_node_or_null("GarmentRelief") as MeshInstance3D
	var light: bool = G.quality.get("name") == "low"
	t.ok((trim == null) == light, tag + " close-up detail follows quality")
	if trim:
		t.ok(trim.mesh.get_surface_count() == 1 and trim.mesh.surface_get_array_index_len(0) <= 18000, "one small garment batch")
		t.ok(trim.visibility_range_end <= 18.0 and trim.skin.get_bind_count() > 0, "limited range and an active skin")
		var detail := trim.mesh.surface_get_arrays(0)
		var joints: PackedInt32Array = detail[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = detail[Mesh.ARRAY_WEIGHTS]
		var valid := true
		for i in detail[Mesh.ARRAY_VERTEX].size():
			var sum := 0.0
			for j in 4:
				var k: int = 4 * i + j
				valid = valid and joints[k] >= 0 and joints[k] < trim.skin.get_bind_count()
				sum += weights[k]
			valid = valid and absf(sum - 1.0) < 0.0001 and detail[Mesh.ARRAY_VERTEX][i].is_finite()
		t.ok(valid, "all details stay attached and finite")
		var b := Actor.create("char_" + tag, path)
		t.ok(trim.mesh == b.skeleton.get_node("GarmentRelief").mesh, "repeated actors share the pattern")
		b.free()
	a.free()


func run(t) -> void:
	await t.boot()
	var path := "res://assets/web/models/journey/elaina_father.glb"
	var node := (load(path) as PackedScene).instantiate() as Node3D
	var part := node.find_child("akari_face", true, false) as MeshInstance3D
	var src := part.mesh as ArrayMesh
	var raw := src.surface_get_arrays(0)
	Rest.apply(node, "char_elaina_father")
	var mesh := part.mesh as ArrayMesh
	t.ok(src != mesh and raw == src.surface_get_arrays(0), "keep the imported face untouched")
	t.ok(mesh.get_surface_count() == 6 and mesh.get_blend_shape_count() == 13, "all expression channels")
	for k in range(-1, mesh.get_blend_shape_count()):
		var label := str(mesh.get_blend_shape_name(k)) if k >= 0 else "rest"
		var gaps := _holes(mesh, k)
		t.ok(gaps == 0, "closed eye socket " + label + " missing " + str(gaps))
	Rest.apply(node, "char_elaina_father")
	t.ok(part.mesh == mesh, "apply only once")
	node.free()
	for tag in ["elaina_father", "elaina_mother", "innkeeper"]:
		_seams(t, tag)
