extends RefCounted
## The footpaths of the island and the floors of the regions' places, as the ground sees them: distances written into the
## distance-to-a-path channel of the terrain's data texture (g of RGBAH), so the shaders wear the ground there and no grass
## grows. Made by tools/map/gen-trails.mjs (docs/systems/regions.md, "Footpaths").
##   T.load_all() -> bool · T.stamp(bytes, dn) · T.cleared(x, z) -> bool   nothing baked may stand here
##   T.banks(bytes, dn)                  the distance to a river (b) where the valleys have moved (tools/map/gen-banks.mjs)
##   T.lines: [{id, len, over, pts: PackedVector2Array}]   for the chart and whatever stands beside a path

const DIR := "res://data/map/"
const HALF := 2560.0
const SHARES := 8            # worker jobs for the stamp
const CLEAR := 170           # cm: less than this from a path or on a floor

var lines: Array = []
var posts: Array = []       # finger posts: [{x, z, boards: [[place, yaw, paces], …]}] (systems/regions/paths.gd)
var _at := PackedInt32Array()
var _cm := PackedByteArray()      # int16 per texel
var _kept := PackedByteArray()    # a bit per texel of cleared ground
var _dn := 2560
var _benches := 0


func load_all() -> bool:
	if not FileAccess.file_exists(DIR + "trails.json"):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "trails.json"))
	if not d is Dictionary:
		return false
	for row: Dictionary in d.trails:
		var p := PackedVector2Array()
		for q: Array in row.pts:
			p.append(Vector2(q[0], q[1]))
		lines.append({"id": str(row.id), "len": float(row.len), "over": bool(row.get("over", false)), "pts": p})
	posts = d.get("signs", [])
	_benches = int(d.get("benches", 0))
	var raw := FileAccess.get_file_as_bytes(DIR + "trails.bin").decompress(int(d.bytes), FileAccess.COMPRESSION_DEFLATE)
	var n := int(d.texels)
	if raw.size() != n * 6:
		return false
	_at = raw.slice(0, n * 4).to_int32_array()
	_cm = raw.slice(n * 4)
	_kept.resize(_dn * _dn / 8)
	for i in n:
		if _cm.decode_s16(i * 2) < CLEAR:
			var k := _at[i]
			_kept[k >> 3] |= 1 << (k & 7)
	# the trees that would hang their boughs across a path (tools/map/gen-boughs.py)
	var b = JSON.parse_string(FileAccess.get_file_as_string(DIR + "boughs.json")) if FileAccess.file_exists(DIR + "boughs.json") else null
	for q: Array in (b.at if b is Dictionary else []):
		var k := int((float(q[1]) + HALF) * 0.5) * _dn + int((float(q[0]) + HALF) * 0.5)
		_kept[k >> 3] |= 1 << (k & 7)
	return true


## Where a path crosses a flank it is cut into it (gen-trails.mjs, "benches"): [grid index (2561 a row), cm] pairs for
## map_patch.gd's tiles.
func benches(mp) -> void:
	if not FileAccess.file_exists(DIR + "bench.bin") or _benches <= 0:
		return
	var raw := FileAccess.get_file_as_bytes(DIR + "bench.bin").decompress(_benches * 6, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != _benches * 6:
		return
	mp.add_cells(raw.slice(0, _benches * 4).to_int32_array(), raw.slice(_benches * 4))


func banks(bytes: PackedByteArray, dn: int) -> void:
	if dn != _dn or not FileAccess.file_exists(DIR + "banks.bin"):
		return
	var file := FileAccess.get_file_as_bytes(DIR + "banks.bin")
	var n := file.decode_s32(0)
	var raw := file.slice(4).decompress(n * 5, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != n * 5:
		return
	var at := raw.slice(0, n * 4).to_int32_array()
	_in_shares(func(s: int) -> void:
		for i in range(n * s / SHARES, n * (s + 1) / SHARES):
			bytes.encode_half(at[i] * 8 + 4, raw[n * 4 + i] * 0.25))


func _in_shares(job: Callable) -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, SHARES, -1, true, "ground marks"))


func stamp(bytes: PackedByteArray, dn: int) -> void:
	if _at.is_empty() or dn != _dn:
		return
	var n := _at.size()
	_in_shares(func(s: int) -> void:
		for i in range(n * s / SHARES, n * (s + 1) / SHARES):
			var o := _at[i] * 8 + 2
			var v := _cm.decode_s16(i * 2) * 0.01
			if v < bytes.decode_half(o):
				bytes.encode_half(o, v))
	_at = PackedInt32Array()
	_cm = PackedByteArray()


func cleared(x: float, z: float) -> bool:
	var i := int((x + HALF) * 0.5)
	var j := int((z + HALF) * 0.5)
	if _kept.is_empty() or i < 0 or j < 0 or i >= _dn or j >= _dn:
		return false
	var k := j * _dn + i
	return _kept[k >> 3] & (1 << (k & 7)) != 0


## The nearest footpath: {id, d (m), at: Vector2, dir: Vector2}, or {} beyond reach. For placing things; walks every line.
func nearest(p: Vector2, reach := 60.0) -> Dictionary:
	var out := {}
	for l: Dictionary in lines:
		var pts: PackedVector2Array = l.pts
		for i in range(1, pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i])
			var d := q.distance_to(p)
			if d < reach:
				reach = d
				out = {"id": l.id, "d": d, "at": q, "dir": (pts[i] - pts[i - 1]).normalized()}
	return out
