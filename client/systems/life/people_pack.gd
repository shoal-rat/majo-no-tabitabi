extends RefCounted
## One immutable rest mesh per detail level, one shared motion atlas. Load
## each figure when its first neighbourhood comes into range, as before.
const DIR := "res://data/life/people/"
const MOTION := DIR + "motion.bin"
const REV := 2
static var _motion: ImageTexture
static var _atlas_id := ""
const LIMIT := 8 * 1024 * 1024
const Vat := preload("res://systems/life/vat.gd")
const FORMAT := (Vat.FMT & ~Mesh.ARRAY_FORMAT_COLOR) | Mesh.ARRAY_FORMAT_TEX_UV2


static func path(id: String) -> String:
	return DIR + id.trim_prefix("char_") + ".bin"


static func digest(data: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(data)
	return h.finish()


## Neither an old clip layout nor an incomplete download may be used as a
## bone lookup table. A missing pack takes the original live bake path.
static func unpack(file: String) -> PackedByteArray:
	if not FileAccess.file_exists(file):
		return PackedByteArray()
	var f := FileAccess.open(file, FileAccess.READ)
	if not f or f.get_length() < 40 or f.get_length() > LIMIT:
		return PackedByteArray()
	var length := f.get_32()
	if length < 1 or length > LIMIT:
		return PackedByteArray()
	var expected := f.get_buffer(32)
	var packed := f.get_buffer(f.get_length() - f.get_position())
	if digest(packed) != expected:
		return PackedByteArray()
	var data := packed.decompress(length, FileAccess.COMPRESSION_ZSTD)
	return data if data.size() == length else PackedByteArray()


static func read(id: String, index: int, states: Array) -> Dictionary:
	var data := unpack(path(id))
	if data.is_empty():
		return {}
	var obj = bytes_to_var(data)
	if not obj is Dictionary or obj.get("rev") != REV or obj.get("id") != id or obj.get("index") != index:
		return {}
	if obj.get("clips") != states or obj.get("layers", []).size() != 3:
		return {}
	if obj.get("atlas", "").length() != 64 or int(obj.get("n_bones", 0)) <= 0 or int(obj.get("rows", 0)) <= 0:
		return {}
	return obj


static func _texture(b: Dictionary) -> ImageTexture:
	var shared := b.has("atlas")
	if shared and _motion != null and _atlas_id == b.atlas:
		return _motion
	var bytes: PackedByteArray = unpack(MOTION) if shared else b.poses
	if bytes.size() != b.rows * b.n_bones * 48 or (shared and digest(bytes).hex_encode() != b.atlas):
		return null
	var img := Image.create_from_data(b.n_bones * 3, b.rows, false, Image.FORMAT_RGBAF, bytes)
	var tex := ImageTexture.create_from_image(img)
	if shared:
		_motion = tex
		_atlas_id = b.atlas
	return tex


## The dictionary belongs to this one load. Drop the CPU arrays as we
## upload them. The city and home pools subsequently share the result.
static func realize(b: Dictionary) -> Dictionary:
	if b.is_empty():
		return {}
	var texture := _texture(b)
	if texture == null:
		return {}
	var levels := []
	for arrays in b.layers:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, FORMAT)
		levels.append(mesh)
	b.erase("layers")
	b.meshes = levels
	b.tex = texture
	b.erase("poses")
	return b
