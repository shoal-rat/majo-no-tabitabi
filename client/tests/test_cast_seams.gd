extends RefCounted
## The head and body share a ring of vertices along the nape, jaw and
## scalp. Verify it from the actual open edges, independent of UV order.
const Rest := preload("res://actors/rest_fit.gd")


func _rim(body: Array) -> Dictionary:
	var v: PackedVector3Array = body[Mesh.ARRAY_VERTEX]
	var tri: PackedInt32Array = body[Mesh.ARRAY_INDEX]
	var edges := {}
	for i in tri.size():
		var a := tri[i]
		var b := tri[i + 1 if i % 3 < 2 else i - 2]
		if v[a].y <= 1.32 or v[b].y <= 1.32:
			continue
		var key := Vector2i(mini(a, b), maxi(a, b))
		edges[key] = 1 + edges.get(key, 0)
	var points := {}
	for edge in edges:
		if edges[edge] == 1:
			points[edge.x] = true
			points[edge.y] = true
	return points


func _seam(node: Node3D) -> Array:
	var face := (node.find_child("akari_face", true, false) as MeshInstance3D).mesh as ArrayMesh
	var body := (node.find_child("akari_body", true, false) as MeshInstance3D).mesh.surface_get_arrays(0)
	var rim := _rim(body)
	var panel := -1
	for s in face.get_surface_count():
		if face.surface_get_material(s).resource_name == "Face":
			panel = s
	if panel < 0:
		return []
	var data := face.surface_get_arrays(panel)
	var keys := face.surface_get_blend_shape_arrays(panel)
	var p: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var max_gap := 0.0
	var matching_skin := true
	# Bucket vertical slices to keep this check cheap across all ten rigs.
	var slices := {}
	for i in p.size():
		var key := roundi(p[i].y * 1000)
		if not slices.has(key):
			slices[key] = []
		slices[key].append(i)
	for i in rim:
		var a: Vector3 = body[Mesh.ARRAY_VERTEX][i]
		var mid := roundi(a.y * 1000)
		var best := -1
		var err := INF
		for band in range(mid - 1, mid + 2):
			if not slices.has(band):
				continue
			for j in slices[band]:
				var delta := p[j].distance_squared_to(a)
				if delta < err:
					err = delta
					best = j
		if best == -1:
			return []
		max_gap = maxf(max_gap, sqrt(err))
		for shape in keys:
			max_gap = maxf(max_gap, a.distance_to(shape[Mesh.ARRAY_VERTEX][best]))
		for k in 4:
			for field in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
				if body[field][4 * i + k] != data[field][4 * best + k]:
					matching_skin = false
	return [rim.size(), max_gap, matching_skin]


func _skin_ok(src: MeshInstance3D, a: Array) -> bool:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	if p.size() != n.size() or uv.size() != p.size() or b.size() != 4 * p.size() or b.size() != w.size():
		return false
	var size := src.skin.get_bind_count()
	for i in p.size():
		if not p[i].is_finite() or not uv[i].is_finite() or not n[i].is_finite() or n[i].length_squared() < 0.985:
			return false
		var sum := 0.0
		for k in 4:
			var j := 4 * i + k
			if not is_finite(w[j]) or w[j] < 0.0 or b[j] < 0 or b[j] >= size:
				return false
			sum += w[j]
		if absf(sum - 1.0) > 0.0001:
			return false
	return true


func _ribbon_over_brim(t, tag: String, silk: Array, brim: Array) -> void:
	var p: PackedVector3Array = brim[Mesh.ARRAY_VERTEX]
	var tri: PackedInt32Array = brim[Mesh.ARRAY_INDEX]
	var hits := 0
	var margin := INF
	for knot: Vector3 in silk[Mesh.ARRAY_VERTEX]:
		var from := Vector3(knot.x, 2.0, knot.z)
		for i in range(0, tri.size(), 3):
			var a := p[tri[i]]
			if absf(a.x - knot.x) > 0.08 or absf(a.z - knot.z) > 0.08:
				continue
			var hit = Geometry3D.ray_intersects_triangle(from, Vector3.DOWN, a, p[tri[i + 1]], p[tri[i + 2]])
			if hit != null:
				hits += 1
				margin = minf(margin, knot.y - hit.y)
				break
	t.ok(hits > 10 and margin > 0.003, tag + " band and bow clear the underside " + str([hits, margin]))


func _mantle(t, tag: String, edge: Array, collar: Array) -> void:
	# Both lines of piping must stay just above the actual shirt, even
	# when the importer renumbers vertices and the adjacent trim.
	var points: PackedVector3Array = collar[Mesh.ARRAY_VERTEX]
	var grid := {}
	var uv: PackedVector2Array = collar[Mesh.ARRAY_TEX_UV]
	for i in points.size():
		grid[Vector2i(roundi(uv[i].x * 64), roundi(uv[i].y * 9))] = points[i]
	var matching := 0
	for chart in preload("res://actors/cloth_islands.gd").panels(edge):
		if chart.size() != 130:
			continue
		for i in chart:
			var u := roundi(edge[Mesh.ARRAY_TEX_UV][i].x * 64)
			var q: Vector3 = edge[Mesh.ARRAY_VERTEX][i]
			var best := INF
			for k in 2:
				var a := Vector2i(u, k)
				var b := Vector2i(u, k + 1)
				if grid.has(a) and grid.has(b):
					var near := Geometry3D.get_closest_point_to_segment(q, grid[a], grid[b])
					best = minf(best, near.distance_to(q))
			if absf(best - 0.0025) < 0.0003:
				matching += 1
	t.ok(matching == 260, tag + " two fitted bands " + str(matching))


## A seated speaker keeps her body side-on (up to 60 degrees at
## the upper chest). Skin the front curls in the frame of the face
## and ray-test the two irises, nose and lips after that turn.
func _listen(t, part: MeshInstance3D, a: Array) -> void:
	var sk := part.get_parent() as Skeleton3D
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var socket := sk.get_bone_global_rest(sk.find_bone("J_Bip_C_Head")).origin
	var probes := [Vector3(-0.032,1.394,0.075),Vector3(0.032,1.394,0.075),
		Vector3(0,1.344,0.072),Vector3(0,1.373,0.092)]
	var contacts := 0
	for yaw: float in [-0.71,0.0,0.73,1.04]:
		var points := v.duplicate()
		var joints: Array[Transform3D] = []
		for i in part.skin.get_bind_count():
			var joint := part.skin.get_bind_name(i)
			if joint == &"":
				joint = sk.get_bone_name(part.skin.get_bind_bone(i))
			var angle := yaw if joint == &"J_Bip_C_UpperChest" else (0.33*yaw if joint == &"J_Bip_C_Neck" else 0.0)
			var turn := Basis(Vector3.UP,angle)
			joints.append(Transform3D(turn,socket - turn * socket))
		for i in v.size():
			var q := Vector3.ZERO
			for c in range(i*4,i*4+4):
				q += (joints[b[c]] * v[i]) * w[c]
			points[i] = q
		for i in range(0,ix.size(),3):
			var x := points[ix[i]]
			var y := points[ix[i+1]]
			var z := points[ix[i+2]]
			if maxf(x.y,maxf(y.y,z.y)) < 1.31 or maxf(x.z,maxf(y.z,z.z)) < 0.065:
				continue
			for p: Vector3 in probes:
				if Geometry3D.segment_intersects_triangle(p,p + Vector3.BACK*0.3,x,y,z)!=null:
					contacts += 1
	t.eq(contacts,0,str(part.name) + " leaves her eyes and mouth visible as she turns")


func _fitting(t, tag: String, root: Node3D) -> void:
	var pieces := {}
	var role := "exam" if tag == "exam_witch" else tag
	for part in ["blouse", "coat", "edge", "collar", "hat", "hatRibbon", "hatUnder", "hair", "hairGlint", "hairShade"]:
		var node := root.find_child(role + "_" + part, true, false) as MeshInstance3D
		var a := node.mesh.surface_get_arrays(0)
		t.ok(_skin_ok(node, a), tag + " normalized finite " + part)
		pieces[part] = a
		if part.begins_with("hair"):
			if tag == "fran":
				_listen(t, node, a)
			var r := 0.0
			for q: Vector3 in a[Mesh.ARRAY_VERTEX]:
				if q.y >= 1.508:
					r = maxf(r, Vector2(q.x, q.z + 0.013).length())
			t.ok(r < 0.070, tag + " roots stay inside hat " + part)
	_ribbon_over_brim(t, tag, pieces.hatRibbon, pieces.hatUnder)
	if tag == "saya":
		for h: float in [1.26, 1.275, 1.29, 1.301]:
			var shirt: Array = pieces.blouse
			var p: PackedVector3Array = shirt[Mesh.ARRAY_VERTEX]
			var tri: PackedInt32Array = shirt[Mesh.ARRAY_INDEX]
			var covered := false
			for i in range(0, tri.size(), 3):
				if Geometry3D.segment_intersects_triangle(Vector3(0.002, h, 0.14), Vector3(0.002, h, 0.0),
						p[tri[i]], p[tri[i + 1]], p[tri[i + 2]]) != null:
					covered = true
					break
			t.ok(covered, "continuous folded shirt front " + str(h))
	else:
		_mantle(t, tag, pieces.edge, pieces.collar)


func run(t) -> void:
	for tag in Rest.RIGS:
		var path := "res://assets/web/models/journey/%s.glb" % tag
		var node := (load(path) as PackedScene).instantiate() as Node3D
		Rest.apply(node, "char_" + tag)
		var seam := _seam(node)
		t.ok(seam.size() == 3 and seam[0] == 228, tag + " full neck and scalp rim")
		t.ok(seam.size() == 3 and seam[1] < 0.00001, tag + " all shapes remain closed " + str(seam))
		t.ok(seam.size() == 3 and seam[2], tag + " same weights when the head turns")
		if tag in ["saya", "exam_witch", "fran"]:
			_fitting(t, tag, node)
		node.free()
