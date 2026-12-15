extends RefCounted
## Static crease lighting on the fitted rest mesh. The same R8 atlas is
## usable on Forward+, WebGL and mobile. Never read mesh vertices back
## from a running renderer just to decide whether the atlas fits.
const PATH := "res://data/actor_light.bin"
const REV := 1
const WIDTH := 512
static var _checked := false
static var _index := {}
static var _data := PackedByteArray()
static var _hot := {}
static var _atlas := {}


static func clear() -> void:
	_hot.clear()
	_atlas.clear()
	_index.clear()
	_data.clear()
	_checked = false


static func digest(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	if bytes.size() > 0:
		h.update(bytes)
	return h.finish().hex_encode()


## Regeneration and headless verification additionally compare the bytes
## of every vertex, normal, UV and index. Even a changed vertex order with
## identical names, counts and bounds fails that comparison.
static func layout(meshes: Array) -> String:
	var summary := PackedStringArray()
	for mi: MeshInstance3D in meshes:
		var mesh := mi.mesh as ArrayMesh
		if not mesh:
			return ""
		var box := mesh.get_aabb()
		summary.append(str(mi.name))
		summary.append(mesh.resource_name)
		summary.append(str(mesh.get_blend_shape_count()))
		for p: Vector3 in [box.position, box.size]:
			summary.append("%d,%d,%d" % [roundi(p.x * 10000), roundi(p.y * 10000), roundi(p.z * 10000)])
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			summary.append("%s|%d|%d" % [mat.resource_name if mat else "",
				mesh.surface_get_array_len(i), mesh.surface_get_array_index_len(i)])
	return "\n".join(summary).sha256_text()


static func _read() -> void:
	_checked = true
	if not FileAccess.file_exists(PATH):
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	if not f or f.get_length() < 40 or f.get_length() > 4194304:
		return
	var hash_bytes := f.get_buffer(32)
	var raw := f.get_buffer(f.get_length() - 32)
	if digest(raw) != hash_bytes.hex_encode():
		return
	var header := raw.decode_u32(0)
	if header < 1 or header > raw.size() - 4:
		return
	var index = JSON.parse_string(raw.slice(4, 4 + header).get_string_from_utf8())
	if not (index is Dictionary) or index.get("revision") != REV or not (index.get("figures") is Dictionary):
		return
	_index = index.figures
	_data = raw.slice(4 + header)


## Keep only the most recent set of instance IDs per actor and tier.
## A scene reload can change IDs. It must also remap the surface table.
static func find(id: String, meshes: Array, shaded: bool) -> Dictionary:
	if id.is_empty() or meshes.is_empty():
		return {}
	if not _checked:
		_read()
	var row = _index.get(id)
	if not (row is Dictionary):
		return {}
	var ids := PackedInt64Array()
	for mi: MeshInstance3D in meshes:
		if not mi.mesh:
			return {}
		ids.append(mi.mesh.get_instance_id())
	var old: Dictionary = _hot.get(id, {})
	if old.get("shaded") == shaded and old.get("ids") == ids:
		return old
	var cut := layout(meshes)
	if cut != row.get("layout"):
		# The apprentice uses a shorter sleeve grid on Low. Keep its
		# measurements with its own layout and never attach the other atlas.
		if shaded or row.get("low", {}).get("layout") != cut:
			return {}
		row = row.low
	var packed := bind_layout(row, meshes, shaded, _data, _atlas.get(id))
	if not packed.is_empty():
		if shaded:
			_atlas[id] = packed.atlas
		packed.ids = ids
		packed.shaded = shaded
		_hot[id] = packed
	return packed


static func bind_layout(row: Dictionary, meshes: Array, shaded: bool, bank: PackedByteArray,
		ready: ImageTexture = null) -> Dictionary:
	if not (row.get("head") is Array) or row.head.size() != 3 or not (row.get("panels") is Array):
		return {}
	var first := int(row.get("start", -1))
	var span := int(row.get("length", 0))
	if first < 0 or span < 0 or (shaded and span == 0) or first + span > bank.size():
		return {}
	var panel := {}
	var offset := 0
	for entry in row.panels:
		if not (entry is Array) or entry.size() != 4:
			return {}
		var j := int(entry[0])
		if j < 0 or j >= meshes.size():
			return {}
		var shape := meshes[j].mesh as ArrayMesh
		var surface := int(entry[1])
		if not shape or surface < 0 or surface >= shape.get_surface_count():
			return {}
		var count := int(entry[2])
		if count < 0 or (count > 0 and count != shape.surface_get_array_len(surface)):
			return {}
		var key := "%d:%d" % [shape.get_instance_id(), surface]
		panel[key] = [float(entry[3]), offset if count and shaded else -1]
		offset += count
	if offset != span:
		return {}
	var atlas: ImageTexture = ready if shaded else null
	if shaded and not atlas:
		var pixels := bank.slice(first, first + span)
		var height := ceili(float(span) / WIDTH)
		pixels.resize(WIDTH * height)
		atlas = ImageTexture.create_from_image(Image.create_from_data(WIDTH, height, false, Image.FORMAT_R8, pixels))
	return {"head": Vector3(row.head[0], row.head[1], row.head[2]), "panel": panel, "atlas": atlas}
