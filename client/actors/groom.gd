extends RefCounted
## Combed hair (tools/look/gen-hair.mjs, data/hair/<style>.bin) in place of the shells the models carry: ribbon locks over
## the same skull, on the same bones, cut from the strand sheet by the cel shader's combed variant (Look.cel extras
## "combed"). The parts keep the model's own nodes and material names, so the cast's dyes, the tests and the skins go on
## working: the locks sit on the hair, what lies under them on the "shade" part, the single hairs on the "glint" part.
## Low and the swim outfits keep the models' own hair. The crowd wears the cuts near by, as bare geometry (crowd()).

const DIR := "res://data/hair/"
## asset → its style and the model's parts: the locks, what lies under them, the single hairs, a tied band, and what goes
## (the older model of her hair; the stars under Fran's brim, at any distance white specks: her portrait has a plain one)
const WORN := {
	"char_elaina": {"style": "her_hat", "locks": "akari_hair"},
	"char_elaina_apprentice": {"style": "her", "locks": "akari_hair", "gone": ["apprentice_hair", "apprentice_hairGlint"]},
	"char_elaina_voile": {"style": "her", "locks": "akari_hair", "gone": ["apprentice_hair", "apprentice_hairGlint"]},
	"char_fran": {"style": "fran", "locks": "fran_hair", "under": "fran_hairShade", "fine": "fran_hairGlint", "gone": ["fran_starDust"]},
	"char_saya": {"style": "saya", "locks": "saya_hair", "under": "saya_hairShade", "fine": "saya_hairGlint", "tie": "saya_accent"},
	"char_exam_witch": {"style": "bob_hat", "locks": "exam_hair", "under": "exam_hairShade", "fine": "exam_hairGlint"},
	"char_elaina_mother": {"style": "bob", "locks": "mother_hair", "under": "mother_hairShade", "fine": "mother_hairGlint"},
	"char_innkeeper": {"style": "bob", "locks": "innkeeper_hair", "under": "innkeeper_hairShade", "fine": "innkeeper_hairGlint"},
	"char_elaina_father": {"style": "short", "locks": "father_hair", "under": "father_hairShade"},
}
## people with a cut of their own on a shared model (systems/cast/cast.gd)
const OWN := {
	"oldWitch": "bun", "resident1": "knot", "bookseller": "knot", "clerk": "points",
	"brother": "crop", "youngGuard": "crop", "tomas": "crop",
	"seniorGuard": "senior", "gateGuard": "short_left", "otto": "short_left", "e2Hatchman": "short_left",
	"e3Farmer": "short_left", "e3OldB": "short_left", "c_e1_gardener": "short_left",
	"jeweller": "back", "e2OldMage": "back", "e2Mender": "back",
	"resident2": "spikes", "e2Sweeper": "spikes",
}
const NEAR := 14.0
static var _files := {}    # style → its header and arrays
static var _meshes := {}   # asset/style/part → ArrayMesh
static var _fringes := {}  # style → Texture2D


static func comb(root: Node, id: String, own := "") -> void:
	if not WORN.has(id) or G == null or str(G.quality.get("name", "high")) == "low":
		return
	var row: Dictionary = WORN[id]
	var style: String = own if own else row.style
	var face := root.find_child("akari_face", true, false)
	if face:
		face.set_meta(&"cut", style)   # whose shade lies on it (actors/faces.gd)
	for part in ["locks", "under", "fine", "tie"]:
		var mi := root.find_child(row.get(part, ""), true, false) as MeshInstance3D if row.has(part) else null
		if mi == null or mi.skin == null or mi.mesh == null:
			continue
		var key := "%s/%s/%s" % [id, style, part]
		if not _meshes.has(key):
			_meshes[key] = _build(mi, style, part)
		if _meshes[key]:
			mi.mesh = _meshes[key]
			if part == "fine":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = NEAR
				mi.visibility_range_end_margin = 1.0
		elif not _read(style).is_empty():
			mi.get_parent().remove_child(mi)   # a cut without this part: the model's own would stand off it like needles
			mi.queue_free()
	for name in row.get("gone", []):
		var part := root.find_child(name, true, false)
		if part:
			part.get_parent().remove_child(part)
			part.queue_free()


## For the town's bodies (tools/life/bake_people.gd): the locks beside the model's own hair, which stays for the far levels.
## Their shader has no sheet to cut from, so what the sheet and the cel shader paint goes into the vertices: a value for
## every lock, dark seams, the depth under others, one broken band of light round the crown.
static func crowd(root: Node, id: String) -> void:
	var row: Dictionary = WORN.get(id, {})
	for part: String in ["locks", "under", "tie"]:
		var mi := root.find_child(row.get(part, ""), true, false) as MeshInstance3D if row.has(part) else null
		var a := arrays(mi, row.style, part) if mi and mi.skin and mi.mesh else []
		if a.is_empty():
			continue
		var old := mi.get_active_material(0)
		var mesh := ArrayMesh.new()
		if part == "tie":
			a[Mesh.ARRAY_COLOR] = null
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			mesh.surface_set_material(0, old)
			mi.mesh = mesh
			continue
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var lock: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for i in p.size():
			var c := lock[i]
			var seam := absf(fposmod(uv[i].x * 8.0, 1.0) * 2.0 - 1.0)
			var v := lerpf(lerpf(1.20, 0.84, clampf(0.25 + (0.55 - c.r) * 0.8, 0.0, 1.0)), 0.56, 0.75 * (1.0 - c.g)) * (1.0 + (c.r - 0.55) * 0.8)
			v *= 1.0 - 0.24 * smoothstep(0.55, 1.0, seam)
			var turn := atan2(p[i].x, p[i].z + 0.008)
			var off := (p[i].y - 1.410 - 0.062 - 0.004 * sin(turn * 3.0) - 0.012 * (c.b - 0.5)) / 0.011
			v *= 1.0 + 0.55 * exp(-off * off) * c.g * smoothstep(0.10, 0.40, fposmod(c.b * 7.3, 1.0))
			lock[i] = Color(v, v, v)
		a[Mesh.ARRAY_COLOR] = lock
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mat := dye(old)
		mat.resource_name = "hair_%s_%s" % [id.trim_prefix("char_"), "combed" if part == "locks" else "combedShade"]
		mesh.surface_set_material(0, mat)
		var twin := MeshInstance3D.new()
		twin.name = mat.resource_name
		twin.mesh = mesh
		twin.skin = mi.skin
		mi.get_parent().add_child(twin)
		twin.transform = mi.transform
		twin.skeleton = mi.skeleton


static func _read(style: String) -> Dictionary:
	if not _files.has(style):
		_files[style] = {}
		var raw := FileAccess.get_file_as_bytes(DIR + style + ".bin")
		if raw.size() > 8:
			var n := raw.decode_u32(0)
			var head = JSON.parse_string(raw.slice(4, 4 + n).get_string_from_utf8())
			if head is Dictionary:
				head["raw"] = raw.slice(4 + n).decompress(int(head.size), FileAccess.COMPRESSION_DEFLATE)
				_files[style] = head
	return _files[style]


## Where a style hangs before the face, seen from the front (1 open, 0 covered; tools/look/gen-hair.mjs, fringe).
static func fringe(style: String) -> Texture2D:
	if not _fringes.has(style):
		var file := _read(style)
		var at = file.get("fringe")
		_fringes[style] = null
		if at is Dictionary:
			var n := int(at.n)
			_fringes[style] = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_L8, file.raw.slice(int(at.at), int(at.at) + n * n)))
	return _fringes[style]


static func _build(mi: MeshInstance3D, style: String, part: String) -> ArrayMesh:
	var a := arrays(mi, style, part)
	if a.is_empty():
		return null
	var mesh := ArrayMesh.new()
	mesh.resource_name = mi.mesh.resource_name
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var old := mi.mesh.surface_get_material(0)
	mesh.surface_set_material(0, old if part == "tie" else dye(old, part == "fine"))   # the band is cloth
	return mesh


## One part of a style as mesh arrays on the skin of mi.
static func arrays(mi: MeshInstance3D, style: String, part: String) -> Array:
	var file := _read(style)
	var at = file.get("batches", {}).get(part)
	if not at is Dictionary:
		return []
	var raw: PackedByteArray = file.raw
	var nv := int(at.v)
	var pos := int(at.at)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = raw.slice(pos, pos + nv * 12).to_vector3_array()
	pos += nv * 12
	a[Mesh.ARRAY_NORMAL] = raw.slice(pos, pos + nv * 12).to_vector3_array()
	pos += nv * 12
	a[Mesh.ARRAY_TEX_UV] = raw.slice(pos, pos + nv * 8).to_vector2_array()
	pos += nv * 8
	a[Mesh.ARRAY_COLOR] = raw.slice(pos, pos + nv * 16).to_color_array()
	pos += nv * 16
	var bones := raw.slice(pos, pos + nv * 16).to_int32_array()
	pos += nv * 16
	a[Mesh.ARRAY_WEIGHTS] = raw.slice(pos, pos + nv * 16).to_float32_array()
	pos += nv * 16
	a[Mesh.ARRAY_INDEX] = raw.slice(pos, pos + int(at.i) * 4).to_int32_array()
	# the style's bones by name → this model's own skin
	var binds := {}
	var sk := mi.get_parent() as Skeleton3D
	for i in mi.skin.get_bind_count():
		var label := mi.skin.get_bind_name(i)
		if label == &"" and sk and mi.skin.get_bind_bone(i) >= 0:
			label = sk.get_bone_name(mi.skin.get_bind_bone(i))
		binds[str(label)] = i
	var map := PackedInt32Array()
	for name in file.bones:
		map.append(binds.get(name, binds.get("J_Bip_C_Head", 0)))
	for i in bones.size():
		bones[i] = map[bones[i]]
	a[Mesh.ARRAY_BONES] = bones
	return a


## The model's hair colour on a material of its own, marked for the combed shader.
static func dye(old: BaseMaterial3D, wisps := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var extras := {"combed": true, "wisps": wisps}
	if old:
		mat.resource_name = old.resource_name
		mat.albedo_color = Look._mean_albedo(old) if old.albedo_texture else old.albedo_color
		if old.has_meta("extras") and old.get_meta("extras") is Dictionary:
			extras.merge(old.get_meta("extras"))
	mat.set_meta("extras", extras)
	return mat
