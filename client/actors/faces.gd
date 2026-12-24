extends RefCounted
## Whose face it is. All the people wear one head; data/faces.json holds a row per person (shape, eyes, lashes, brows,
## skin, colours) that render/cel.gdshader draws (render/face_shape.gdshaderinc, render/face_paint.gdshaderinc) and the ink
## hull follows. `wear` puts a row on an actor: the materials of its head, one set per person, shared by every copy.
## No mesh is touched, so the dialogue shapes, the bakes and the seam at the neck stay as they are.
const TABLE := "res://data/faces.json"
const LINES := "res://render/tex/face_lines.png"
## the surfaces of the head by their material (render/cel.gdshader face_part)
const PARTS := {"Face": 1, "EyeWhite": 2, "EyeIris": 3, "EyeHighlight": 4, "FaceEyelash": 5, "FaceMouth": 6}
const SHAPE := {"eye": "shape_eye", "lid": "shape_lid", "mid": "shape_mid", "jaw": "shape_jaw", "lip": "shape_lip", "grow": "shape_grow"}
const DRAW := {"lash": "lash_k", "brow": "brow_k", "more": "face_more", "skin": "face_k", "smile": "shape_smile"}
const TINT := {"deep": "iris_deep", "clear": "iris_clear", "pool": "iris_pool", "lash_col": "lash_col", "brow_col": "brow_col", "tone": "skin_col"}

static var _table := {}
static var _worn := {}   # "material:person" -> ShaderMaterial


## A new journey: whoever still wears a face keeps it, the others go with the journey they were made for.
static func let_go() -> void:
	_worn.clear()


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	return _table


## The row of a person (or of a rig's own person), completed from "base"; {} when nobody has that name. "a+b" is a third
## person between two: the shape halfway, the eyes of the first, the brows of the second.
static func row(who: String) -> Dictionary:
	var t := table()
	if t.folk.has(who):
		var mix := row(t.folk[who].of)
		mix.merge(t.folk[who], true)
		return _fitted(mix)
	var ids := str(t.rigs.get(who, who)).split("+")
	var out := {}
	for i in ids.size():
		if not t.faces.has(ids[i]):
			return {}
		var r: Dictionary = t.faces.base.duplicate()
		r.merge(t.faces[ids[i]], true)
		if i == 0:
			out = r
			continue
		for k in r:
			if r[k] is Array:
				out[k] = range(4).map(func(n: int): return lerpf(out[k][n], r[k][n], 0.5))
		out.brow_col = r.brow_col
	return _fitted(out)


## What a face takes from the rig that wears it: the line between its lips, and where its upper lid lies on the iris (in the
## iris' own chart, -1 top .. 1 foot; table "lids": lid over the middle of the iris, half the iris' height, in metres).
static func _fitted(r: Dictionary) -> Dictionary:
	if r.has("rig"):   # the base row belongs to nobody
		var lid: Array = table().lids[r.rig]
		r.smile = table().smiles[r.rig]
		r.more = [r.more[0], r.more[1], r.more[2], (0.0264 * r.lid[0] - lid[0]) / (lid[1] * (1.0 + r.lid[2]))]
	return r


## Somebody the story does not name, always the same face for the same name: between two people of that rig.
static func passer(rig: String, called: String) -> String:
	var own: Array = table().faces.keys().filter(func(id: String): return str(table().faces[id].get("rig", "")) == rig)
	if own.size() < 3:
		return rig
	var h := absi(called.hash())
	var i := h % own.size()
	return "%s+%s" % [own[i], own[(i + 1 + (h / 7) % (own.size() - 1)) % own.size()]]


static func wear(root: Node, who: String) -> void:
	var mi := root.find_child("akari_face", true, false) as MeshInstance3D
	var r := row(who)
	if mi == null or mi.mesh == null or r.is_empty():
		return
	for i in mi.mesh.get_surface_count():
		var m := mi.get_surface_override_material(i) as ShaderMaterial
		if m:
			mi.set_surface_override_material(i, _dress(m, who, r, str(mi.get_meta(&"cut", ""))))
	if r.has("tan"):
		for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for i in part.mesh.get_surface_count() if part.mesh else 0:
				var skin := part.get_surface_override_material(i) as ShaderMaterial
				if skin and skin.get_shader_parameter("kind") == 1:
					part.set_surface_override_material(i, _tanned(skin, who, r))
	# a grown man's head is smaller for his body: hair, hat and the skin of the neck follow the bone, clips never scale it
	var sk := root.find_child("Skeleton3D", true, false) as Skeleton3D
	var head := sk.find_bone("J_Bip_C_Head") if sk else -1
	if head >= 0:
		sk.set_bone_pose_scale(head, Vector3.ONE * float(r.head[0]))
		sk.set_bone_pose_position(head, sk.get_bone_rest(head).origin + Vector3(0.0, r.head[1], 0.0))


## cut: the hair that hangs before it (actors/groom.gd), "" for the model's own
static func _dress(m: ShaderMaterial, who: String, r: Dictionary, cut: String) -> ShaderMaterial:
	var part := int(PARTS.get(m.resource_name, 0))
	if part == 0:
		return m
	var bare: ShaderMaterial = m.get_meta(&"bare", m)
	var key := "%d:%s:%s" % [bare.get_instance_id(), who, cut if part == 1 else ""]
	if _worn.has(key):
		return _worn[key]
	var out := bare.duplicate() as ShaderMaterial
	out.set_meta(&"bare", bare)
	if part == 1 and cut:
		out.set_shader_parameter("strand_tex", preload("res://actors/groom.gd").fringe(cut))   # the skin has no strands: the place is free
		out.set_shader_parameter("fringe_k", 1.0)
	if part == 5:
		out.shader = Look._cel_strands()   # its lashes are painted on a ribbon and cut out like the locks of the hair
	paint(out, part, r)
	if out.next_pass is ShaderMaterial:
		var ink := out.next_pass.duplicate() as ShaderMaterial
		_give(ink, part, r, SHAPE)
		out.next_pass = ink
	_worn[key] = out
	return out


## Neck and hands of somebody the weather has browned: the same share off their colour as off the face.
static func _tanned(m: ShaderMaterial, who: String, r: Dictionary) -> ShaderMaterial:
	var bare: ShaderMaterial = m.get_meta(&"bare", m)
	var key := "%d:%s" % [bare.get_instance_id(), who]
	if not _worn.has(key):
		var out := bare.duplicate() as ShaderMaterial
		out.set_meta(&"bare", bare)
		_brown(out, Color(str(r.tan)))
		_worn[key] = out
	return _worn[key]


static func _brown(m: ShaderMaterial, tan: Color) -> void:
	var c = m.get_shader_parameter("albedo")
	var base: Color = c if c is Color else Color.WHITE
	m.set_shader_parameter("albedo", (base.srgb_to_linear() * tan.srgb_to_linear()).linear_to_srgb())


static func paint(m: ShaderMaterial, part: int, r: Dictionary) -> void:
	_give(m, part, r, SHAPE)
	for k in DRAW:
		m.set_shader_parameter(DRAW[k], _v4(r[k]))
	for k in TINT:
		if r.has(k):
			m.set_shader_parameter(TINT[k], Color(str(r[k])))
	if part == 1:
		m.set_shader_parameter("face_lines", load(LINES))
		if r.has("tan"):
			_brown(m, Color(str(r.tan)))
	if part < 6:
		m.set_shader_parameter("alpha_scissor", 0.0)   # drawn shapes with real edges, nothing to cut out


static func _give(m: ShaderMaterial, part: int, r: Dictionary, names: Dictionary) -> void:
	m.set_shader_parameter("face_part", part)
	for k in names:
		m.set_shader_parameter(names[k], _v4(r[k]))


static func _v4(a: Array) -> Vector4:
	return Vector4(a[0], a[1], a[2], a[3])
