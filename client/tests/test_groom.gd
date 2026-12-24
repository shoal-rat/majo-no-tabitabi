extends RefCounted
## Combed hair (actors/groom.gd, written by tools/look/gen-hair.mjs): sound skins on the models' own nodes, inside the
## hats, clear of the eyes, and no heavier than the shells it stands for.
const Groom := preload("res://actors/groom.gd")
const FOLDER := "res://assets/web/models/journey/"
## the share of each iris that locks may cover: her right eye, her left eye
const FREE := {"char_fran": [0.05, -1.0], "char_exam_witch": [0.05, 0.75]}
## (the men had 4,800 before: 8,978 make the whole man 15 % dearer)
const TRIANGLES := {"akari_hair": 22000, "fran_hair": 17500, "father_hair": 8978}
## the model a cut of one's own is made for
const SKULL := {"bun": "char_exam_witch", "knot": "char_innkeeper", "points": "char_elaina_mother"}
const CENTRE := Vector3(0.0, 1.412, -0.008)

var _sheet: Image


## Covered share of an iris seen from in front: the locks' triangles where the strand sheet is whole.
func _covered(eye: Vector3, parts: Array) -> float:
	var hits := 0
	const N := 7
	for i in N * N:
		var from := eye + Vector3((i % N - 3) * 0.0022, (i / N - 3) * 0.0030, 0.002)
		var to := from + Vector3(0.0, 0.0, 0.16)
		var hit := false
		for mi: MeshInstance3D in parts:
			var a := mi.mesh.surface_get_arrays(0)
			var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for t in range(0, idx.size(), 3):
				var u := p[idx[t]]
				if u.z < 0.04 or absf(u.x - from.x) > 0.06 or absf(u.y - from.y) > 0.06:
					continue
				var v := p[idx[t + 1]]
				var w := p[idx[t + 2]]
				var at = Geometry3D.segment_intersects_triangle(from, to, u, v, w)
				if at == null:
					continue
				var k := Geometry3D.get_triangle_barycentric_coords(at, u, v, w)
				var s := uv[idx[t]] * k.x + uv[idx[t + 1]] * k.y + uv[idx[t + 2]] * k.z
				var x := clampi(int(s.x * _sheet.get_width()), 0, _sheet.get_width() - 1)
				var y := clampi(int(s.y * _sheet.get_height()), 0, _sheet.get_height() - 1)
				if _sheet.get_pixel(x, y).a > 0.35:
					hit = true
					break
			if hit:
				break
		hits += int(hit)
	return float(hits) / (N * N)


## Middles of the irises, her right eye first.
func _eyes(a: Actor) -> Array:
	var face := a.skeleton.get_node("akari_face") as MeshInstance3D
	for i in face.mesh.get_surface_count():
		if str(face.mesh.surface_get_material(i).resource_name) != "EyeIris":
			continue
		var box := [AABB(), AABB()]
		var seen := [false, false]
		for p: Vector3 in face.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var side := int(p.x > 0.0)
			box[side] = box[side].expand(p) if seen[side] else AABB(p, Vector3.ZERO)
			seen[side] = true
		return [box[0].get_center() + Vector3(0, 0, box[0].size.z * 0.5), box[1].get_center() + Vector3(0, 0, box[1].size.z * 0.5)]
	return []


## Every seventh vertex under the crown: the straight line to it from the middle of the head must not meet the hat.
func _inside_hat(a: Actor, parts: Array) -> int:
	var hat: PackedVector3Array = []
	for mi in a.skeleton.get_children():
		if mi is MeshInstance3D and (str(mi.name).ends_with("_hat") or str(mi.name).ends_with("_hatUnder")):
			for v: Vector3 in mi.mesh.get_faces():
				hat.append(v)
	var out := 0
	for mi: MeshInstance3D in parts:
		var p: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, p.size(), 7):
			var to := p[i] - CENTRE
			if to.y < 0.075:
				continue
			for t in range(0, hat.size(), 3):
				if Geometry3D.segment_intersects_triangle(CENTRE, p[i], hat[t], hat[t + 1], hat[t + 2]) != null:
					out += 1
					break
	return out


func run(t) -> void:
	await t.boot()
	if G.quality.get("name") == "low":
		return
	_sheet = Image.load_from_file(ProjectSettings.globalize_path("res://render/tex/hair_strands.png"))
	var slits := 0
	for y in int(_sheet.get_height() * 0.2):
		for x in _sheet.get_width():
			slits += int(_sheet.get_pixel(x, y).a < 0.6)
	t.eq(slits, 0, "the painted locks are whole above their splits: a slit there shows the skin")
	var heads := []
	for id: String in Groom.WORN:
		heads.append([id, Groom.WORN[id].style])
	for style: String in Groom.OWN.values():
		if [SKULL.get(style, "char_elaina_father"), style] not in heads:
			heads.append([SKULL.get(style, "char_elaina_father"), style])
	for head: Array in heads:
		var id: String = head[0]
		var style: String = head[1]
		var row: Dictionary = Groom.WORN[id]
		var a := Actor.create(id, FOLDER + id.trim_prefix("char_") + ".glb", style)
		var parts := []
		var count := 0
		for part in ["locks", "under", "fine", "tie"]:
			if not row.has(part):
				continue
			var mi := a.skeleton.get_node_or_null(NodePath(row[part])) as MeshInstance3D
			var want: Dictionary = Groom._read(style).get("batches", {}).get(part, {})
			if want.is_empty():   # a cut without this part: the model's own strands must not stand in the new hair
				t.ok(mi == null, "%s drops the model's %s under %s" % [id, part, style])
				continue
			t.ok(mi != null and mi.mesh.surface_get_array_len(0) == int(want.get("v", -1)), "%s wears the %s of %s" % [id, part, style])
			if mi == null:
				continue
			var arrays := mi.mesh.surface_get_arrays(0)
			var p: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var w: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var b: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var sound := true
			for i in p.size():
				var sum := w[i * 4] + w[i * 4 + 1] + w[i * 4 + 2] + w[i * 4 + 3]
				sound = sound and absf(sum - 1.0) < 0.001 and p[i].is_finite() and n[i].is_normalized()
				for k in 4:
					sound = sound and b[i * 4 + k] >= 0 and b[i * 4 + k] < mi.skin.get_bind_count()
			t.ok(sound, "%s/%s: finite points, unit normals, weights that sum to one" % [style, part])
			var mat := mi.get_active_material(0) as ShaderMaterial
			t.ok(mat != null and (mat.get_shader_parameter("combed") == true) == (part != "tie"), "%s/%s is drawn from the strand sheet, the band is cloth" % [style, part])
			count += arrays[Mesh.ARRAY_INDEX].size() / 3
			if part != "tie":
				parts.append(mi)
		for name in row.get("gone", []):
			t.ok(a.skeleton.get_node_or_null(NodePath(name)) == null, "%s: %s made room" % [id, name])
		t.ok(count > 3000 and count <= int(TRIANGLES.get(row.locks, 16200)), "%s: %d triangles of hair" % [style, count])
		var eyes := _eyes(a)
		t.ok(eyes.size() == 2, style + " has two eyes")
		if eyes.size() == 2:
			var limit: Array = FREE.get(id, [0.25, 0.25]) if style == row.style else [0.25, 0.25]
			for s in 2:
				var k := _covered(eyes[s], parts)
				print("[groom] %s %s eye %.0f %% under hair" % [style, ["right", "left"][s], k * 100.0])
				t.ok(k >= 0.8 if limit[s] < 0.0 else k <= limit[s], "%s: %s eye, %.2f covered" % [style, ["right", "left"][s], k])
		if style in ["her_hat", "fran", "saya", "bob_hat"]:
			t.eq(_inside_hat(a, parts), 0, style + ": hair under the hat")
		a.free()
