extends RefCounted
## Rest measurements from the actual skinned panels. Dynamic cloth and hand contact
## still run in the pose and spring modifiers. Missing or changed rigs measure live.
const Shape := preload("res://systems/look/actor_light.gd")
const PATH := "res://data/actor_clearance.bin"
const VERSION := 1

static var _checked := false
static var _patterns := {}


## No vertex readbacks here. Check every joint and bind, not just the model id.
## In the authoring tool, compare both vertex data and derived envelopes as well.
static func layout(sk: Skeleton3D, meshes: Array) -> String:
	var shape := Shape.layout(meshes)
	if shape.is_empty():
		return ""
	var bones := PackedStringArray()
	var parents := PackedInt32Array()
	var rest := PackedVector3Array()
	for i in sk.get_bone_count():
		bones.append(sk.get_bone_name(i))
		parents.append(sk.get_bone_parent(i))
		var tr := sk.get_bone_rest(i)
		rest.append(tr.origin)
		rest.append(tr.basis.x)
		rest.append(tr.basis.y)
		rest.append(tr.basis.z)
	var bind := PackedStringArray()
	var skin: Skin
	for mi: MeshInstance3D in meshes:
		if not mi.skin:
			bind.append(str(mi.name))
		elif not skin:
			skin = mi.skin
		elif skin != mi.skin:
			return ""
	if not skin:
		return ""
	for i in skin.get_bind_count():
		var bone := skin.get_bind_name(i)
		bind.append(str(bone) if bone != "" else str(skin.get_bind_bone(i)))
	return Shape.digest(var_to_bytes([shape, bones, parents, rest, bind]))


static func _load() -> void:
	_checked = true
	if not FileAccess.file_exists(PATH):
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	if not f or f.get_length() < 40 or f.get_length() > 524288:
		return
	var sum := f.get_buffer(32)
	var bytes := f.get_buffer(f.get_length() - 32)
	if Shape.digest(bytes) != sum.hex_encode():
		return
	var data = bytes_to_var(bytes)
	if data is Dictionary and data.get("version") == VERSION and data.get("patterns") is Dictionary:
		_patterns = data.patterns


static func find(id: String, sk: Skeleton3D, meshes: Array, cells: int) -> Dictionary:
	if not _checked:
		_load()
	if not _patterns.has(id):
		return {}
	var row = _patterns[id].get(layout(sk, meshes))
	if not row is Dictionary or not row.get("panels") is PackedStringArray:
		return {}
	if not row.get("reach") is PackedFloat32Array or not row.get("rest") is PackedFloat32Array:
		return {}
	if row.reach.size() != cells or row.rest.size() != cells or not row.get("hat") is Vector2 \
			or not row.get("arm") is Vector2 or not row.get("cuff") is float:
		return {}
	return row
