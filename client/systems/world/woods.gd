extends RefCounted
## Where trees and shrubs stand (docs/systems/woods.md). tools/map/gen-woods.mjs replants the island land by land; this
## lays its plan over the bake while a chunk is read: baked plants go where a 4 m cell says so, the plan's own are set
## on the ground as it is now. Drawing, colliders, felling, the far woods and the map picture all come through here
## (world.fix_block, world.placed_cylinders), so they agree on every stem.
##
##   goes(x, z, bush)                    a baked tree (or shrub) at this spot is gone
##   thin(proto, buf, stride, ids)       one baked block without them
##   grow(W, key, proto, buf, ids)       the plan's plants of that kind in the chunk, appended; ids count from OWN
##   cylinders(W, key, out)              their trunks
##   enlist(protos, tables)              rows for species a chunk (or the whole bake) did not have
##   floor_image()                       the forest floor under the crowns (R8), in place of the bake's

const HEAD := "res://data/flora/woods.json"
const BIN := "res://data/flora/woods.bin"
const SITES := "res://data/regions.json"
const TreeKit := preload("res://systems/world/tree_kit.gd")
const Lands := preload("res://systems/world/lands.gd")
const HALF := 2560.0
const TILE := 256.0
const STRIDE := 20
const OWN := 100000        # the plan's plants are numbered from here in their chunk, whatever the bake holds
const BUSH := ["flora_bush1", "flora_bush3", "flora_bushBerry"]
const FLOOR := ["flora_flower1", "flora_flower2", "flora_flower4", "flora_fern1", "flora_fern2", "flora_logMoss", "flora_log1", "flora_stump", "flora_fallen1", "flora_mushSmall1", "flora_moss1", "flora_moss2"]
const NEW := ["stonepine", "poplar", "cherry", "cedar"]   # species the bake does not know

static var _head := {}
static var _raw: PackedByteArray
static var _chosen := {}   # Vector2i (decimetres): the trees a place asked for, one by one (data/regions.json "trees")

var ok := false
var _n := 0
var _cell := 4.0
var _bush_at := 0
var _plants_at := 0
var _chunks := {}          # chunk -> {prototype -> [first, count]}
var _sites := {}           # chunk -> [Vector3(x, z, radius)]: clear ground of sites that came after the plan


static func _open() -> bool:
	if _raw.is_empty():
		var v = JSON.parse_string(FileAccess.get_file_as_string(HEAD)) if FileAccess.file_exists(HEAD) else null
		if not v is Dictionary:
			return false
		_head = v
		var places = JSON.parse_string(FileAccess.get_file_as_string("res://data/regions.json"))
		for id: String in (places if places is Dictionary else {}):
			if places[id] is Dictionary:
				for t: Array in places[id].get("trees", []):
					_chosen[Vector2i(roundi(t[0] * 10.0), roundi(t[1] * 10.0))] = true
		_raw = FileAccess.get_file_as_bytes(BIN).decompress(int(_head.bytes), FileAccess.COMPRESSION_DEFLATE)
	return _raw.size() == int(_head.get("bytes", -1))


func load_data() -> bool:
	if not _open():
		return false
	_n = int(_head.n)
	_cell = float(_head.cell)
	_bush_at = _n * _n / 8
	_plants_at = int(_head.plants)
	for key: String in _head.chunks:
		var kinds := {}
		for row: Array in _head.chunks[key]:
			kinds[str(row[0])] = [int(row[1]), int(row[2])]
		_chunks[key] = kinds
	_keep_clear()
	ok = true
	return true


## A site may keep a circle clear of trunks (data/regions.json `open`). The generator sees to it; for a site younger than the
## plan this does. The plan knows its circles to a cell, so a fifth less is asked for; a site with `trees` of its own has
## them in the plan.
func _keep_clear() -> void:
	var rows = JSON.parse_string(FileAccess.get_file_as_string(SITES)) if FileAccess.file_exists(SITES) else null
	for r in (rows.values() if rows is Dictionary else []):
		if not r is Dictionary or not r.has("open") or not r.has("site") or r.has("trees"):
			continue
		var s := Vector3(float(r.site[0]), float(r.site[1]), float(r.open) * 0.8)
		for i in range(floori((s.x - s.z + HALF) / TILE), floori((s.x + s.z + HALF) / TILE) + 1):
			for j in range(floori((s.y - s.z + HALF) / TILE), floori((s.y + s.z + HALF) / TILE) + 1):
				var key := "%d_%d" % [i, j]
				if not _sites.has(key):
					_sites[key] = []
				_sites[key].append(s)


static func _taken(sites: Array, x: float, z: float) -> bool:
	for s: Vector3 in sites:
		if (x - s.x) * (x - s.x) + (z - s.y) * (z - s.y) < s.z * s.z:
			return true
	return false


static func floor_image() -> Image:
	if not _open():
		return null
	var n := int(_head.n)
	return Image.create_from_data(n, n, false, Image.FORMAT_R8, _raw.slice(int(_head.floor), int(_head.floor) + n * n))


## Colliders come in whole millimetres; both sides round to them, so a stem on a cell's edge gets one answer.
func goes(x: float, z: float, bush := false) -> bool:
	var i := int((snappedf(x, 0.001) + HALF) / _cell)
	var j := int((snappedf(z, 0.001) + HALF) / _cell)
	if i < 0 or j < 0 or i >= _n or j >= _n:
		return false
	var k := j * _n + i
	return _raw[(_bush_at if bush else 0) + (k >> 3)] >> (k & 7) & 1 == 1


## What the old bake grew in woods and meadows, taken off the sand, the clay and the ice that lie there now.
func swept(buf: PackedFloat32Array, stride: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var from := 0
	var n := buf.size() / stride
	for i in n + 1:
		if i == n or Lands.bare(buf[i * stride + 3], buf[i * stride + 11]):
			if i > from:
				out.append_array(buf.slice(from * stride, i * stride))
			from = i + 1
	return out


func thin(proto: String, buf: PackedFloat32Array, stride: int, ids: PackedInt32Array) -> PackedFloat32Array:
	var bush := BUSH.has(proto)
	var out := PackedFloat32Array()
	var kept := 0
	for i in buf.size() / stride:
		var o := i * stride
		if goes(buf[o + 3], buf[o + 11], bush):
			continue
		out.append_array(buf.slice(o, o + stride))
		if not ids.is_empty():
			ids[kept] = ids[i]
		kept += 1
	if not ids.is_empty():
		ids.resize(kept)
	return out


func has(key: String, proto: String) -> bool:
	return _chunks.has(key) and _chunks[key].has(proto)


## x, z and scale of the plan's plants of one kind in a chunk, their yaw and tint in the last two (0..1); z NAN where a
## later work (a district, a brook, a paved road, a pillar of a great wall, a site) took the ground.
func _rows(W, key: String, proto: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	var span: Array = _chunks[key][proto]
	var ij := key.split("_")
	var x0 := int(ij[0]) * TILE - HALF
	var z0 := int(ij[1]) * TILE - HALF
	var sites: Array = _sites.get(key, [])
	for i in int(span[1]):
		var o := _plants_at + (int(span[0]) + i) * 8
		var x := snappedf(x0 + _raw.decode_u16(o) * 0.005, 0.001)
		var z := snappedf(z0 + _raw.decode_u16(o + 2) * 0.005, 0.001)
		if _taken(sites, x, z) or W._mp and (W.districts.cleared(x, z) or W._mp.streams.submerged(x, z) or W._mp.roads.cleared(x, z) or W._mp.under_rock(x, z)):
			z = NAN
		var given := proto.ends_with("cedar") or _chosen.has(Vector2i(roundi(x * 10.0), roundi(z * 10.0)))
		if not given and W._mp and W._mp.trails.cleared(x, z):
			z = NAN
		out.append(Vector3(x, _raw.decode_u16(o + 4) * 0.001 * (1.0 if given else _stand(x, z)), z))
	return out


## A wood stands in groups: here the tall ones together, thirty metres on the low ones, never one even hem. (The giants
## of the old forest and the trees a place asked for keep the height they were given.)
static func _stand(x: float, z: float) -> float:
	return 0.95 + 0.21 * sin(x * 0.071 + 1.7 * sin(z * 0.043)) * cos(z * 0.067 + 1.3 * sin(x * 0.037))


func grow(W, key: String, proto: String, buf: PackedFloat32Array, ids: PackedInt32Array) -> void:
	var rows := _rows(W, key, proto)
	var base := _plants_at + int(_chunks[key][proto][0]) * 8
	var tree := not BUSH.has(proto)
	var trunk := float(W._protos[proto].def.trunkR) if tree else 0.0
	for i in rows.size():
		var p := rows[i]
		if is_nan(p.z):
			continue
		var a := _raw[base + i * 8 + 6] / 256.0 * TAU
		var hue := _raw[base + i * 8 + 7] / 255.0
		var c := cos(a) * p.y
		var s := sin(a) * p.y
		# a stem leans by a degree or two, never enough to leave its collider
		var lx := (fposmod(hue * 7.0, 1.0) - 0.5) * 0.05 * p.y if tree else 0.0
		var lz := (fposmod(hue * 13.0, 1.0) - 0.5) * 0.05 * p.y if tree else 0.0
		buf.append_array(PackedFloat32Array([c, lx, s, p.x, 0.0, p.y, 0.0, _foot(W, p, trunk) if tree else W.height_at(p.x, p.z) - 0.04, -s, lz, c, p.z,
			0.14 + 0.16 * hue, 0.34 + 0.12 * hue, 0.10, 0.0, 1.0, 1.0, 1.0, 0.0]))
		if tree:
			ids.append(OWN + i)


## Where a stem starts: the ground at its middle less what the slope falls away under its lower side.
static func _foot(W, p: Vector3, trunk: float) -> float:
	var n: Vector3 = W.ground_normal(p.x, p.z)
	return W.height_at(p.x, p.z) - 0.11 - clampf(sqrt(maxf(0.0, 1.0 - n.y * n.y)) / maxf(n.y, 0.4) - 0.25, 0.0, 1.4) * trunk * p.y * 1.3


func cylinders(W, key: String, out: Array) -> void:
	for proto: String in _chunks.get(key, {}):
		if BUSH.has(proto):
			continue
		var pr: Dictionary = W._protos[proto]
		for p in _rows(W, key, proto):
			if not is_nan(p.z):
				var y := _foot(W, p, float(pr.def.trunkR))
				out.append([p.x, y - 1.0, y + float(pr.height) * p.y, p.z, float(pr.def.trunkR) * p.y, W._flora_tag, 0])


static func proto_row(species: String) -> Dictionary:
	var body := TreeKit.row(species)
	return {"id": "flora_" + species, "parts": [], "kind": "flora", "key": species, "height": body.height,
		"def": {"kind": "tree", "far": "cone" if species == "cedar" else "blob", "flex": 0.04, "dist": 150, "trunkR": body.trunkR},
		"crown": {"rx": body.R[0], "ry": body.R[1], "rz": body.R[2], "cy": body.C[1]},
		"box": {"min": [body.C[0] - body.R[0], 0.0, body.C[2] - body.R[2]], "max": [body.C[0] + body.R[0], body.height, body.C[2] + body.R[2]]}}


## Every reader walks the blocks of a chunk's row, so a kind that is new to a chunk gets an empty block there.
func enlist(protos: Dictionary, tables: Array) -> void:
	for species: String in NEW:
		if TreeKit.has(species):
			protos["flora_" + species] = proto_row(species)
	for table: Dictionary in tables:
		for key: String in _chunks:
			if not table.has(key):
				continue
			var blocks: Array = table[key].blocks
			for proto: String in _chunks[key]:
				if not blocks.any(func(b: Dictionary) -> bool: return str(b.proto) == proto):
					blocks.append({"proto": proto, "kind": "flora", "count": 0, "offset": 0, "stride": STRIDE})
