extends RefCounted
## The compatibility path needs the deltas from a fitted, normalized
## blend shape. Never walk hundreds of thousands of keys on first sight
## of an actor. A replacement mesh can keep using Godot's own skin.
const Sheet := preload("res://systems/look/actor_light.gd")
const FILE := "res://data/skin_shapes.bin"
const REV := 1
const WIDTH := 512
const CACHE := &"draw_faces"
static var _loaded := false
static var _index := {}
static var _sheets := {}


static func key(mi: MeshInstance3D) -> String:
	var m := mi.mesh as ArrayMesh
	if not m or m.blend_shape_mode != Mesh.BLEND_SHAPE_MODE_NORMALIZED:
		return ""
	var signature := PackedStringArray([Sheet.layout([mi])])
	for k in m.get_blend_shape_count():
		signature.append(m.get_blend_shape_name(k))
	return "\n".join(signature).sha256_text()


static func read(source: PackedByteArray) -> Dictionary:
	if source.size() < 32:
		return {}
	var data := source.slice(32)
	if Sheet.digest(data) != source.slice(0, 32).hex_encode():
		return {}
	var bank = bytes_to_var(data)
	if not bank is Dictionary or bank.get("rev") != REV or not bank.get("keys") is Dictionary \
			or not bank.get("blocks") is Dictionary:
		return {}
	return bank


static func unpack(bank: Dictionary, id: String) -> Array:
	var block = bank.get("blocks", {}).get(id)
	if not block is PackedByteArray or block.size() < 5:
		return []
	var length: int = block.decode_u32(0)
	if length <= 0 or length > 4194304:
		return []
	var bytes: PackedByteArray = block.slice(4).decompress(length, FileAccess.COMPRESSION_ZSTD)
	if bytes.size() != length or Sheet.digest(bytes) != id:
		return []
	var value = bytes_to_var(bytes)
	return value if value is Array else []


static func _sheet(id: String) -> Array:
	if _sheets.has(id):
		return _sheets[id]
	var info := unpack(_index, id)
	if info.size() < 2 or not info.back() is PackedByteArray:
		return []
	var texels: PackedByteArray = info.pop_back()
	var rows := texels.size() / (WIDTH * 8)
	if rows < 1 or rows > 2048 or texels.size() != rows * WIDTH * 8:
		return []
	var image := Image.create_from_data(WIDTH, rows, false, Image.FORMAT_RGBAH, texels)
	info.append(ImageTexture.create_from_image(image))
	_sheets[id] = info
	return info


## Normalized shape targets would cause a separate transform feedback
## pass even without a skeleton. Keep only the neutral vertices here.
## Every surface still addresses the original UV, weighting and crease
## samples in vertex order. CUSTOM0.xy points into a sparse delta list.
static func panel(mi: MeshInstance3D) -> ArrayMesh:
	var m := mi.mesh as ArrayMesh
	if not m or m.get_blend_shape_count() == 0:
		return m
	if m.has_meta(CACHE):
		return m.get_meta(CACHE)
	if not _loaded:
		_loaded = true
		if FileAccess.file_exists(FILE):
			_index = read(FileAccess.get_file_as_bytes(FILE))
	var id: String = _index.get("keys", {}).get(key(mi), "")
	if id.is_empty():
		return null
	var rows := _sheet(id)
	if rows.size() != m.get_surface_count() + 1:
		return null
	var out := ArrayMesh.new()
	out.resource_name = m.resource_name
	for i in m.get_surface_count():
		if not rows[i] is PackedFloat32Array or rows[i].size() != m.surface_get_array_len(i) * 2:
			return null
		var a := m.surface_get_arrays(i)
		a[Mesh.ARRAY_CUSTOM0] = rows[i]
		var flags := Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		out.add_surface_from_arrays(m.surface_get_primitive_type(i), a, [], {}, flags)
		out.surface_set_material(i, m.surface_get_material(i))
		out.surface_set_name(i, m.surface_get_name(i))
	out.set_meta(&"pose_sheet", rows.back())
	m.set_meta(CACHE, out)
	return out
