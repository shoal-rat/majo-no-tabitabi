extends RefCounted
## One head, many people (actors/faces.gd, data/faces.json): everybody the story names has a row of their own, wears it on the
## six surfaces of the head and on the ink hull, and the head they are cut from stays as it was.
const Faces := preload("res://actors/faces.gd")
const Rest := preload("res://actors/rest_fit.gd")
const DIR := "res://assets/web/models/journey/"


func run(t) -> void:
	await t.boot()
	var table := Faces.table()
	var numbers := true
	for id: String in table.faces.keys() + table.folk.keys().filter(func(k): return k != "_"):
		var r := Faces.row(id)
		numbers = numbers and not r.is_empty()
		for k: String in r:
			numbers = numbers and (k in ["rig", "of"] or (r[k] is Array and r[k].size() == 4) or (r[k] is String and Color.html_is_valid(r[k])))
	t.ok(numbers, "every row is made of fours of numbers and colours")
	var strangers := []
	var twins := []
	var seen := {}
	for n in t.root.get_node("/root/G").sys("cast").list:
		if not table.rigs.has(n.asset):
			continue
		var r := Faces.row(n.id)
		if r.is_empty():
			strangers.append(n.id)
			continue
		var look := str([r.eye, r.lid, r.mid, r.jaw, r.brow, r.clear])
		if seen.has(look):
			twins.append(n.id)
		seen[look] = true
	t.ok(strangers.is_empty(), "everybody in the cast has a face (%s)" % [strangers])
	t.ok(twins.is_empty() and seen.size() >= 45, "no two of them the same (%d faces, twins %s)" % [seen.size(), twins])

	# the shape fades out before the open edge of the head (render/face_shape.gdshaderinc)
	var code := FileAccess.get_file_as_string("res://render/face_shape.gdshaderinc")
	t.ok(code.contains("front = smoothstep(0.024, 0.056, p.z)") and code.contains("return p + front * vec3(") and code.contains("p.z - mix(0.024, -0.020, smoothstep(0.034, 0.055, x))"), "the shape is nothing at z 24 mm and behind")
	var rigs := ["elaina", "fran", "saya", "elaina_mother", "elaina_father", "innkeeper", "exam_witch"]
	t.ok(rigs.all(func(r: String): return table.smiles.has("char_" + r)), "every rig knows the line between its lips")
	var moved := []
	for rig: String in rigs:
		var root := (load(DIR + rig + ".glb") as PackedScene).instantiate()
		Rest.apply(root, "char_" + rig)
		var mesh: ArrayMesh = (root.find_child("akari_face", true, false) as MeshInstance3D).mesh
		var edges := _open_edges(mesh)
		var ring := {}
		for p in edges:
			if p.z < 0.05:
				ring[p] = p.z
		t.ok(ring.size() == 228 and ring.values().max() <= 0.0241, "%s: the seam at the neck (%d points) stays put, foremost at %.4f m" % [rig, ring.size(), ring.values().max()])
		var eye := _lid(mesh, edges)
		var kept: Array = table.lids.get("char_" + rig, [0.0, 0.0])
		if absf(eye.x - kept[0]) > 0.0003 or absf(eye.y - kept[1]) > 0.0003:
			moved.append("%s [%.5f, %.5f]" % [rig, eye.x, eye.y])
		root.free()
	t.ok(moved.is_empty(), "the table knows where the upper lid of every rig lies on its iris (%s)" % [moved])

	# worn: six parts, the hull with the same shape, one set of materials per person, none of them on the source
	var held: PackedScene = load(DIR + "elaina_father.glb")   # as the cast holds it, or every copy fits its mesh anew
	var a := _made("char_elaina_father", "elaina_father")
	var b := _made("char_elaina_father", "elaina_father")
	var c := _made("char_elaina_father", "elaina_father")
	Faces.wear(b, "gateGuard")
	Faces.wear(c, "gateGuard")
	var parts := {}
	var hull := true
	var odd := []
	var other := true
	for i in 6:
		var ma := _mat(a, i)
		var mb := _mat(b, i)
		parts[int(ma.get_shader_parameter("face_part"))] = true
		var want := Faces._v4(Faces.row("gateGuard").jaw)
		hull = hull and mb.get_shader_parameter("shape_jaw") == want \
			and (mb.next_pass == null or mb.next_pass.get_shader_parameter("shape_jaw") == want)
		if mb != _mat(c, i):
			odd.append("%s bare %s" % [mb.resource_name, mb.get_meta(&"bare", mb) == _mat(c, i).get_meta(&"bare", _mat(c, i))])
		other = other and ma != mb and ma.get_shader_parameter("shape_jaw") == Faces._v4(Faces.row("father").jaw)
	t.eq(parts.size(), 6, "skin, white, iris, lights, lashes and mouth are told apart")
	t.ok(hull, "the ink hull takes the shape of the face it runs round")
	t.ok(odd.is_empty(), "two of the same person share their materials (%s)" % [odd])
	t.ok(other, "the rig's own person keeps his face")
	for x in [a, b, c]:
		x.free()
	held = null

	# weathered skin: neck and hands lose the same share of colour as the face, and the head keeps its size on the bone
	var d := _made("char_elaina_father", "elaina_father")
	Faces.wear(d, "seniorGuard")
	var skins := {}
	for part: MeshInstance3D in d.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count() if part.mesh else 0:
			var m := part.get_surface_override_material(i) as ShaderMaterial
			if m and m.has_meta(&"bare") and m.get_shader_parameter("albedo") is Color:
				var was = m.get_meta(&"bare").get_shader_parameter("albedo")
				if m.get_shader_parameter("kind") == 1 or m.get_shader_parameter("face_part") == 1:
					var now: Color = m.get_shader_parameter("albedo").srgb_to_linear()
					var old: Color = (was if was is Color else Color.WHITE).srgb_to_linear()
					skins["%.3f %.3f %.3f" % [now.r / old.r, now.g / old.g, now.b / old.b]] = part.name
	t.ok(skins.size() == 1, "face, neck and hands are browned alike (%s)" % [skins])
	var sk := d.find_child("Skeleton3D", true, false) as Skeleton3D
	var bone := sk.find_bone("J_Bip_C_Head")
	t.ok(is_equal_approx(sk.get_bone_pose_scale(bone).x, Faces.row("seniorGuard").head[0]) and Faces.row("elaina").head[0] == 1.0, "a grown man's head is smaller for his body, hers is not")
	d.free()

	# passers-by: the same name the same face, and one that lies between two
	var who := Faces.passer("char_elaina_father", "a farmer")
	t.eq(who, Faces.passer("char_elaina_father", "a farmer"), "a passer-by keeps his face")
	var mix := Faces.row("father+brother")
	t.ok(who.contains("+") and is_equal_approx(mix.jaw[0], (Faces.row("father").jaw[0] + Faces.row("brother").jaw[0]) * 0.5), "between two people")
	t.ok(Faces.row("nobody").is_empty(), "an unknown name changes nothing")


func _made(asset: String, file: String) -> Node3D:
	return load("res://actors/actor.gd").create(asset, DIR + file + ".glb")


func _mat(a: Node, i: int) -> ShaderMaterial:
	return (a.find_child("akari_face", true, false) as MeshInstance3D).get_surface_override_material(i) as ShaderMaterial


## The open edges of the skin, two points each: the ring behind the face, the lids, the lips.
func _open_edges(mesh: ArrayMesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in mesh.get_surface_count():
		if mesh.surface_get_material(s).resource_name != "Face":
			continue
		var d := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = d[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = d[Mesh.ARRAY_INDEX]
		var id := {}
		var w := PackedInt32Array()
		w.resize(v.size())
		for i in v.size():
			var k := v[i].snapped(Vector3.ONE * 1e-6)
			if not id.has(k):
				id[k] = i
			w[i] = id[k]
		var edges := {}
		for i in range(0, idx.size(), 3):
			for j in 3:
				var p := w[idx[i + j]]
				var q := w[idx[i + (j + 1) % 3]]
				var e := Vector2i(mini(p, q), maxi(p, q))
				edges[e] = int(edges.get(e, 0)) + 1
		for e: Vector2i in edges:
			if edges[e] == 1:
				out.append(v[e.x])
				out.append(v[e.y])
	return out


## The eye of a rig as table "lids" holds it: the upper lid over the middle of the iris, half the height of the iris.
func _lid(mesh: ArrayMesh, edges: PackedVector3Array) -> Vector2:
	var n := 0.0
	var sum := Vector2.ZERO   # of the chart's height and of y
	var square := 0.0
	var both := 0.0
	var x := 0.0
	for s in mesh.get_surface_count():
		if mesh.surface_get_material(s).resource_name != "EyeIris":
			continue
		var d := mesh.surface_get_arrays(s)
		for i in d[Mesh.ARRAY_VERTEX].size():
			var p: Vector3 = d[Mesh.ARRAY_VERTEX][i]
			if p.x > 0.0:
				var h: float = 1.0 - 2.0 * d[Mesh.ARRAY_TEX_UV][i].y
				n += 1.0
				sum += Vector2(h, p.y)
				square += h * h
				both += h * p.y
				x += p.x
	var half := (n * both - sum.x * sum.y) / (n * square - sum.x * sum.x)
	var middle := (sum.y - half * sum.x) / n
	x /= n
	var lid := 0.0
	for i in range(0, edges.size(), 2):
		var a := edges[i]
		var b := edges[i + 1]
		if a.z > 0.03 and minf(a.y, b.y) > 1.375 and (a.x - x) * (b.x - x) <= 0.0 and absf(a.x - b.x) > 1e-7:
			lid = maxf(lid, lerpf(a.y, b.y, (x - a.x) / (b.x - a.x)))
	return Vector2(lid - middle, half)
