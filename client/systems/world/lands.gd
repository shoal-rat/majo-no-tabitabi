extends RefCounted
## The land map (docs/systems/lands.md): twenty lands, each with its own ground colours, grass and flowers.
## data/map/lands.json holds the table one edits, data/map/lands.bin what tools/map/gen-lands.mjs draws from it: LAYERS
## layers of size x size x RGBA8. The shaders read all of it as one texture array (global mv_land, render/lands.gdshaderinc);
## the scatterers ask here which land a place belongs to. Loaded once on the main thread, read from any.

const JSON_PATH := "res://data/map/lands.json"
const BIN_PATH := "res://data/map/lands.bin"
const NOISE_PATH := "res://assets/world/terrain/noise_rgba8.bin"   # the bake's terrain noise, 256 x 256 RGBA8
const LAYERS := 8
const HALF := 2560.0

static var table: Array = []            # the rows of lands.json, by land number
static var texture: Texture2DArray      # what mv_land holds
static var _own := PackedByteArray()    # layer 0: land, neighbour, share, blade height
static var _flower := PackedByteArray()   # layers 6 and 7: flower a and the level of its drifts, flower b
static var _noise := PackedByteArray()  # two mips down, as the shaders read the slow noises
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
	_flower = raw.slice(6 * bytes, 8 * bytes)
	if FileAccess.file_exists(NOISE_PATH):
		var fine := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(NOISE_PATH))
		for k in 2:
			fine.shrink_x2()
		_noise = fine.get_data()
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


## Sand, clay or ice (a land with "strata"): nothing of a wood's floor or a meadow grows there.
static func bare(x: float, z: float) -> bool:
	return _size > 0 and _flower[_size * _size * 4 + _cell(x, z) + 3] < 128


static func id_at(x: float, z: float) -> String:
	var k := at(x, z)
	return str(table[k].id) if k >= 0 else ""


## One channel of the terrain noise as the shaders' repeating bilinear tap reads it at mip 2, 0..1.
static func noise(u: float, v: float, c: int) -> float:
	if _noise.size() != 16384:
		return 0.5
	u = u * 64.0 - 0.5
	v = v * 64.0 - 0.5
	var i := floori(u)
	var j := floori(v)
	var a := ((j & 63) * 64 + (i & 63)) * 4 + c
	var b := ((j & 63) * 64 + ((i + 1) & 63)) * 4 + c
	var d := (((j + 1) & 63) * 64 + (i & 63)) * 4 + c
	var e := (((j + 1) & 63) * 64 + ((i + 1) & 63)) * 4 + c
	return lerpf(lerpf(_noise[a], _noise[b], u - i), lerpf(_noise[d], _noise[e], u - i), v - j) / 255.0


## How far inside a drift of the land's flowers a place lies, 0..1: mv_drift of render/lands.gdshaderinc.
static func drift(x: float, z: float) -> float:
	if _size == 0:
		return 0.0
	var level := _flower[_cell(x, z) + 3] / 255.0
	var px := x + 26.0 * sin(z / 67.0 + 1.3)      # mv_laid
	var pz := z + 26.0 * sin(x / 73.0)
	var u := (0.83 * px + 0.56 * pz) / 215.0 + 0.2
	var v := (0.83 * pz - 0.56 * px) / 86.0 + 0.2
	return smoothstep(level - 0.02, level + 0.17, 0.6 * noise(u, v, 2) + 0.4 * noise(u, v, 0))


## The colour (linear) of a wild flower that stands at (x, z): the drift's own, or the land's other one for a few of them.
## r: the plant's own number 0..1.
static func petal(x: float, z: float, r: float) -> Color:
	var share := smoothstep(0.35, 0.49, noise(x / 270.0 + 0.31, z / 270.0 + 0.31, 1))
	var k := _cell(x, z) + (_flower.size() / 2 if r < clampf(share, 0.1, 0.9) else 0)
	var c := Color(_flower[k] / 255.0, _flower[k + 1] / 255.0, _flower[k + 2] / 255.0)
	c = Color(c.r * c.r, c.g * c.g, c.b * c.b)
	return c.lerp(Color.WHITE, 0.05 + 0.10 * c.b)      # mv_petal


## The bake's single wild flowers (rows of `stride` floats, transform then colour) gathered into the lands' drifts: those
## outside shrink to nothing but for a few strays, the others take the drift's colour.
static func gather(rows: PackedFloat32Array, stride: int) -> PackedFloat32Array:
	if _size == 0:
		return rows
	for o in range(0, rows.size(), stride):
		var x := rows[o + 3]
		var z := rows[o + 11]
		var r := fposmod(sin(x * 12.9898 + z * 78.233) * 43758.5453, 1.0)
		if r > 0.05 + 1.2 * drift(x, z):
			for k: int in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
				rows[o + k] = 0.0
			continue
		var c := petal(x, z, fposmod(r * 91.7, 1.0))
		rows[o + 12] = c.r
		rows[o + 13] = c.g
		rows[o + 14] = c.b
	return rows
