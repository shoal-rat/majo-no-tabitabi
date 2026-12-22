extends RefCounted
## The land map (docs/systems/lands.md): twenty lands, each with its own ground colours, grass and flowers.
## data/map/lands.json holds the table one edits, data/map/lands.bin what tools/map/gen-lands.mjs draws from it: LAYERS
## layers of size x size x RGBA8. The shaders read all of it as one texture array (global mv_land, render/look.gdshaderinc);
## the scatterers ask here which land a place belongs to. Loaded once on the main thread, read from any.

const JSON_PATH := "res://data/map/lands.json"
const BIN_PATH := "res://data/map/lands.bin"
const LAYERS := 8
const HALF := 2560.0

static var table: Array = []            # the rows of lands.json, by land number
static var texture: Texture2DArray      # what mv_land holds
static var _own := PackedByteArray()    # layer 0: land, neighbour, share, swell
static var _size := 0
static var _step := 1.0
static var _tried := false


## Reads the map and hands it to the shaders; false without the files.
static func publish() -> bool:
	if not _tried:
		_tried = true
		_load()
	if texture:
		RenderingServer.global_shader_parameter_set("mv_land", texture)
	return texture != null


static func _load() -> void:
	if not FileAccess.file_exists(JSON_PATH) or not FileAccess.file_exists(BIN_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH))
	if not d is Dictionary:
		return
	var n := int(d.size)
	var bytes := n * n * 4
	var raw := FileAccess.get_file_as_bytes(BIN_PATH).decompress(bytes * LAYERS, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != bytes * LAYERS:
		push_error("[lands] lands.bin: %d bytes after inflate, want %d" % [raw.size(), bytes * LAYERS])
		return
	var img: Array[Image] = []
	for k in LAYERS:
		img.append(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, raw.slice(k * bytes, (k + 1) * bytes)))
	texture = Texture2DArray.new()
	texture.create_from_images(img)
	table = d.lands
	_own = raw.slice(0, bytes)
	_size = n
	_step = float(d.step)


static func _cell(x: float, z: float) -> int:
	return (clampi(int((z + HALF) / _step), 0, _size - 1) * _size + clampi(int((x + HALF) / _step), 0, _size - 1)) * 4


## The land at (x, z): its number, or -1 without a map. pick 0..1: along a border the neighbour's number comes up as
## often as its share, so two lands' plants mix there instead of stopping at a line.
static func at(x: float, z: float, pick := 0.0) -> int:
	if _size == 0:
		return -1
	var k := _cell(x, z)
	return _own[k] if pick * 255.0 <= _own[k + 2] else _own[k + 1]


static func id_at(x: float, z: float) -> String:
	var k := at(x, z)
	return str(table[k].id) if k >= 0 else ""
