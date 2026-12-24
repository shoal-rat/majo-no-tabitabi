extends RefCounted
## The height patch (docs/systems/map-design.md, docs/systems/regions.md): data/map/patch.bin, the whole island's new
## ground as signed deltas on the baked height grid, in tiles of 64 x 64 cells (tools/map/gen-map.mjs). It is laid on the
## world's heights and its data texture at load, before any terrain tile, heightfield or grass reads them, on worker
## threads. Everything that stands on the baked ground keeps it (the generator leaves the ground alone round every
## gameplay point and structure); flora and stones are set down on the new ground, or dropped where it is now rock face,
## under water or above the tree line.
##
##   load_data() -> bool                 reads landforms.json + patch.bin (false: no patch, the bake as it is)
##   apply_heights(h, n, fl)             adds the deltas to the height grid (and to the flooded patch where it overlaps)
##   apply_data(bytes, dn, h, n)         rewrites the data texture's height channel (RGBAH texel centres) where it moved
##   add_cells(at, cm)     single points of the grid (the footpaths' benches)
##   register_region(name, i0, j0, nx, nz, d, fine, keep)   a later edit of the ground (town terraces, brooks, stone roads)
##   delta_at(x, z) -> float             how far the ground moved there (m)
##   bare(x, z) -> bool                  a brook, a stone road, water terraces or a pillar of a great wall are here: no baked
##                                       plant stands on it
##   under_rock(x, z) -> bool            ... a pillar (crags.gd; landforms.gd fills in `rock`)
##   touches(key) -> bool                a 256 m chunk overlaps the patch
##   ground_block(buf, stride, W)        one instance block set down on the new ground (drops removed)
##   ground_cyl(c, W) -> Array           a flora trunk collider moved with its tree ([] = dropped)
##   drape(mesh, xf, W) -> ArrayMesh     a baked mesh that lies on the ground (the crop parcels) laid on the new ground
##   lod_tiles                           Vector2i -> true: terrain tiles kept at LOD 2 or finer at any distance
##   snow / snow_at(x, z)                the Frostwatch's snow mask (where the snow lies, 0..1)

const DATA := "res://data/map/"
const HALF := 2560.0
const STEP := 2.0
const Crags := preload("res://systems/world/crags.gd")
const TREE_LINE := 178.0   # no tree above this on the new ground (the Frostwatch's alpine meadow)

var streams := preload("res://systems/world/catchments.gd").new()
var L: Dictionary = {}
var regions: Array = []        # [{name, i0, j0, nx, nz, kept}] the shaped places, as the generator lists them
const CELLS := 64              # cells of a patch tile's side (128 m)
const TILES := 40              # tiles of the map's side
var _slot := PackedInt32Array()   # tile -> its place in _d, or -1
var _tile := PackedInt32Array()   # place in _d -> tile
var _d: Array[PackedFloat32Array] = []   # the deltas (m), CELLS x CELLS, row = z
var _raw := PackedByteArray()
var lod_tiles: Dictionary = {}
var snow: Image                # the Frostwatch's snow mask (R8, L.snow_mask's rect), or null
var _keys: Dictionary = {}


var roads := preload("res://systems/windbells/roads.gd").new()
var trails = preload("res://systems/world/trails.gd").new()   # footpaths and the floors of the regions' places
var rock := PackedByteArray()  # a bit per 4 m
var cuts: Array = []           # hills cut into paddies (systems/regions/terraces.gd), from regions.json rows with a cut


func load_data() -> bool:
	if not FileAccess.file_exists(DATA + "landforms.json") or not FileAccess.file_exists(DATA + "patch.bin"):
		return false
	var v = JSON.parse_string(FileAccess.get_file_as_string(DATA + "landforms.json"))
	if not (v is Dictionary) or not (v.get("patch") is Dictionary):
		return false
	L = v
	var want := int(L.patch.bytes)
	_raw = FileAccess.get_file_as_bytes(DATA + str(L.patch.file)).decompress(want, FileAccess.COMPRESSION_DEFLATE)
	var count := int(L.patch.get("tiles", 0))
	if _raw.size() != want or int(L.patch.get("cells", 0)) != CELLS or count * (4 + CELLS * CELLS * 2) != want:
		push_error("[map] patch.bin: %d bytes after inflate, want %d in %d tiles" % [_raw.size(), want, count])
		return false
	regions = L.get("regions", [])
	_slot.resize(TILES * TILES)
	_slot.fill(-1)
	for t in count:
		_new_tile(_raw[t * 4], _raw[t * 4 + 1])
	_each_tile(_decode)
	_raw = PackedByteArray()
	var sm: Dictionary = L.get("snow_mask", {})
	if not sm.is_empty() and FileAccess.file_exists(DATA + str(sm.file)):
		var sb := FileAccess.get_file_as_bytes(DATA + str(sm.file)).decompress(int(sm.bytes), FileAccess.COMPRESSION_DEFLATE)
		if sb.size() == int(sm.n) * int(sm.n):
			snow = Image.create_from_data(int(sm.n), int(sm.n), false, Image.FORMAT_R8, sb)
	for t in L.get("lod_tiles", []):
		lod_tiles[Vector2i(int(t[0]), int(t[1]))] = true
	if trails.load_all():
		trails.benches(self)
	var rj = JSON.parse_string(FileAccess.get_file_as_string(DATA + "regions.json")) if FileAccess.file_exists(DATA + "regions.json") else null
	if rj is Dictionary:
		for row: Dictionary in rj.get("regions", []):
			if row.has("cut"):
				var c = preload("res://systems/regions/terraces.gd").new()
				if c.load_cut(row):
					cuts.append(c)
	return true


func under_rock(x: float, z: float) -> bool:
	if rock.is_empty():
		return false
	var k := int((z + HALF) / Crags.CELL) * int(2.0 * HALF / Crags.CELL) + int((x + HALF) / Crags.CELL)
	return k >= 0 and k >> 3 < rock.size() and rock[k >> 3] >> (k & 7) & 1 == 1


func bare(x: float, z: float) -> bool:
	if under_rock(x, z) or streams.submerged(x, z) or roads.cleared(x, z) or trails.cleared(x, z):
		return true
	for c in cuts:
		if c.w_at(x, z) > 0.08:
			return true
	return false


## The paddy's floor at (x, z), or -INF where no hill is cut there.
func deck_at(x: float, z: float) -> float:
	for c in cuts:
		if x > c.x0 and z > c.z0 and x < c.x0 + (c.nx - 1) * c.C and z < c.z0 + (c.nz - 1) * c.C:
			return c.floor_at(x, z)
	return -INF


## The cut of a region's hill (systems/regions/terraces.gd), or null.
func cut_of(region: String):
	for c in cuts:
		if c.id == region:
			return c
	return null


## Grass and flowers keep off the paddies: the ground under them is a road to the shaders (data texture, g).
func _stamp_cuts(bytes: PackedByteArray, dn: int) -> void:
	for c in cuts:
		var i0 := maxi(0, int((c.x0 + HALF) / STEP))
		var j0 := maxi(0, int((c.z0 + HALF) / STEP))
		for j in range(j0, mini(dn, j0 + int(c.nz * c.C / STEP))):
			for i in range(i0, mini(dn, i0 + int(c.nx * c.C / STEP))):
				var w: float = c.w_at(-HALF + (i + 0.5) * STEP, -HALF + (j + 0.5) * STEP)
				if w > 0.01:
					var o := (j * dn + i) * 8 + 2
					bytes.encode_half(o, minf(bytes.decode_half(o), lerpf(3.0, -1.6, smoothstep(0.01, 0.10, w))))


## Runs job(place in _d) for every tile, on the worker threads.
func _each_tile(job: Callable) -> void:
	if _d.is_empty():
		return
	var id := WorkerThreadPool.add_group_task(job, _d.size(), -1, true, "map patch")
	WorkerThreadPool.wait_for_group_task_completion(id)


func _new_tile(ti: int, tj: int) -> int:
	var d := PackedFloat32Array()
	d.resize(CELLS * CELLS)
	_slot[tj * TILES + ti] = _d.size()
	_tile.append(tj * TILES + ti)
	_d.append(d)
	mark_tile(ti >> 1, tj >> 1)
	return _d.size() - 1


func _decode(t: int) -> void:
	var unit := _raw[t * 4 + 2] * 0.01
	var o := _tile_count_bytes() + t * CELLS * CELLS * 2
	var d := _d[t]
	var up := PackedInt32Array()
	up.resize(CELLS)
	var k := 0
	for b in CELLS:
		var left := 0
		var corner := 0
		for a in CELLS:
			var above := up[a]
			left += _raw.decode_s16(o) + above - corner
			corner = above
			up[a] = left
			d[k] = left * unit
			k += 1
			o += 2


func _tile_count_bytes() -> int:
	return int(L.patch.tiles) * 4


## A later edit of the ground, already made in the height grid: d (m) over nx x nz cells from (i0, j0). fine: its tiles
## keep their silhouettes from afar (keep_silhouette).
func register_region(_label: String, i0: int, j0: int, nx: int, nz: int, d: PackedFloat32Array, fine := false,
		keep_silhouette := true) -> void:
	for b in nz:
		for a in nx:
			var v := d[b * nx + a]
			if v == 0.0:
				continue
			var i := i0 + a
			var j := j0 + b
			var s := _slot[(j >> 6) * TILES + (i >> 6)]
			if s < 0:
				s = _new_tile(i >> 6, j >> 6)
			_d[s][((j & 63) << 6) | (i & 63)] += v
	for cj in range(floori(j0 / 128.0), floori((j0 + nz - 1) / 128.0) + 1):
		for ci in range(floori(i0 / 128.0), floori((i0 + nx - 1) / 128.0) + 1):
			mark_tile(ci, cj)
			if fine and keep_silhouette:
				lod_tiles[Vector2i(ci, cj)] = true


## Single points of the grid (index in rows of 2561) and by how much each moves (int16, cm).
func add_cells(at: PackedInt32Array, cm: PackedByteArray) -> void:
	for n in at.size():
		var i := at[n] % 2561
		var j := at[n] / 2561
		if i >= TILES * CELLS or j >= TILES * CELLS:
			continue
		var s := _slot[(j >> 6) * TILES + (i >> 6)]
		if s < 0:
			s = _new_tile(i >> 6, j >> 6)
		_d[s][((j & 63) << 6) | (i & 63)] += cm.decode_s16(n * 2) * 0.01


func mark_tile(ci: int, cj: int) -> void:
	_keys["%d_%d" % [ci, cj]] = true


## h: the world's height grid (n x n); fl: [patch, i0, j0, nx, nz] of the flooded lake (its heights replace the grid's
## in the flooded state, so the deltas go on them too).
func apply_heights(h: PackedFloat32Array, n: int, fl: Array) -> void:
	_each_tile(func(t: int) -> void:
		var d := _d[t]
		var at := (_tile[t] / TILES) * CELLS * n + (_tile[t] % TILES) * CELLS
		var k := 0
		for b in CELLS:
			for a in CELLS:
				h[at + a] += d[k]
				k += 1
			at += n)
	var fp: PackedFloat32Array = fl[0]
	if not fp.is_empty():
		var k := 0
		for j in range(int(fl[2]), int(fl[2]) + int(fl[4])):
			for i in range(int(fl[1]), int(fl[1]) + int(fl[3])):
				fp[k] += _cell(i, j)
				k += 1
	_summit(h,n)
	streams.build(self, h, n)
	_skerry(h, n)
	preload("res://systems/world/skerries.gd").sink(self, h, n)
	preload("res://systems/world/dykes.gd").wear_rim(self, h, n)
	roads.grade_banks(self, h, n)


## The data texture's height channel (r of RGBAH, texel centres at -HALF + (i + 0.5) * 2: the mean of the four grid
## samples round it) over every tile that moved; h is the finished grid.
func apply_data(bytes: PackedByteArray, dn: int, h: PackedFloat32Array, n: int) -> void:
	trails.banks(bytes, dn)
	streams.paint(bytes, dn)
	roads.stamp(self, bytes, dn)
	trails.stamp(bytes, dn)
	_stamp_cuts(bytes, dn)
	_each_tile(func(t: int) -> void:
		var i0 := (_tile[t] % TILES) * CELLS
		var j0 := (_tile[t] / TILES) * CELLS
		for j in range(maxi(j0 - 1, 0), mini(j0 + CELLS, dn)):
			for i in range(maxi(i0 - 1, 0), mini(i0 + CELLS, dn)):
				var k := j * n + i
				bytes.encode_half((j * dn + i) * 8, (h[k] + h[k + 1] + h[k + n] + h[k + n + 1]) * 0.25))


## A lee beach, a flat landing under the beacon and a wave-cut rim. Bake this
## into the same heightfield, collision and water mask as the coast, even in fog.
func _skerry(h: PackedFloat32Array, n: int) -> void:
	const SIDE := 45
	var i0 := roundi((HALF - 120) / STEP) - 22
	var j0 := roundi((HALF + 866) / STEP) - 22
	var d := PackedFloat32Array()
	d.resize(SIDE * SIDE)
	for j in SIDE:
		for i in SIDE:
			var x := float(i - 22) * STEP
			var z := float(j - 22) * STEP
			var a := atan2(z, x)
			var r := Vector2(x, z * 1.13).length() + 1.7 * sin(a * 5.0) + 1.03 * cos(a * 9.0)
			var k := (j0 + j) * n + i0 + i
			# Bed the lighthouse in the rock. Keep the undulating strand, but
			# leave a small, truly level footing beneath the entry and steps.
			var rough := 11.4 - 10.1 * smoothstep(5.5, 23.0, r) + 0.58 * sin(x * 0.54) * sin(z * 0.45)
			var beach := lerpf(11.4, rough, smoothstep(5.24, 9.16, Vector2(x, z).length()))
			var y := lerpf(beach, h[k], smoothstep(23.0, 39.0, r))
			d[j * SIDE + i] = maxf(0, y - h[k])
			h[k] += d[j * SIDE + i]
	register_region("Tide Lantern", i0, j0, SIDE, SIDE, d, true)


## A wind-packed shoulder on the sheltered side of the final arete.
## Keep the surveyed high point and the cliff on its west side. The
## landing and two lower steps are part of the same collision grid.
func _summit(h: PackedFloat32Array,n: int) -> void:
	if not L.has("summit"):
		return
	var peak: Dictionary = L.summit
	var x := roundi((float(peak.x)+HALF)/STEP)
	var z := roundi((float(peak.z)+HALF)/STEP)
	var d := PackedFloat32Array()
	d.resize(11*15)
	for j in 15:
		for i in 11:
			var k := (z+j-5)*n+x+i-5
			if h[k] < float(peak.y)-41.0:
				continue
			var shift := Vector2(i-5,j-5)*STEP
			var delta := 0.0
			for pad: Vector4 in [Vector4(0.62,-0.6,0,2.72), Vector4(0.4,6.3,-7.9,3.5), Vector4(-1.9,13,-12.1,3.1)]:
				var pos := shift - Vector2(pad.x,pad.y)
				var falloff := 1.0-smoothstep(pad.w-0.28,pad.w+5.9,pos.length())
				var y := float(peak.y)+pad.z-0.083*pos.length_squared()
				delta = maxf(delta, (y-h[k])*falloff)
			d[i+j*11] = delta
			h[k] += delta
	register_region("cornice",x-5,z-5,11,15,d,true)


func snow_at(x: float, z: float) -> float:
	var sm: Dictionary = L.get("snow_mask", {})
	if snow == null:
		return 0.0
	var st := float(sm.step)
	var u := clampf((x - float(sm.x0)) / st, 0.0, snow.get_width() - 1.001)
	var v := clampf((z - float(sm.z0)) / st, 0.0, snow.get_height() - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	return lerpf(lerpf(snow.get_pixel(i, j).r, snow.get_pixel(i + 1, j).r, fu), lerpf(snow.get_pixel(i, j + 1).r, snow.get_pixel(i + 1, j + 1).r, fu), fv)


func touches(key: String) -> bool:
	return _keys.has(key)


func _cell(i: int, j: int) -> float:
	if i < 0 or j < 0 or i >= TILES * CELLS or j >= TILES * CELLS:
		return 0.0
	var s := _slot[(j >> 6) * TILES + (i >> 6)]
	return 0.0 if s < 0 else _d[s][((j & 63) << 6) | (i & 63)]


## How far the patch and the later edits moved the ground at (x, z) (bilinear; 0 where nothing did).
func delta_at(x: float, z: float) -> float:
	var u := (x + HALF) / STEP
	var v := (z + HALF) / STEP
	var i := floori(u)
	var j := floori(v)
	var fa := u - i
	var fb := v - j
	var a := i & 63
	var b := j & 63
	if a < 63 and b < 63 and i >= 0 and j >= 0 and i < TILES * CELLS and j < TILES * CELLS:
		var s := _slot[(j >> 6) * TILES + (i >> 6)]
		if s < 0:
			return 0.0
		var d := _d[s]
		var k := (b << 6) | a
		return lerpf(lerpf(d[k], d[k + 1], fa), lerpf(d[k + 64], d[k + 65], fa), fb)
	return lerpf(lerpf(_cell(i, j), _cell(i + 1, j), fa), lerpf(_cell(i, j + 1), _cell(i + 1, j + 1), fa), fb)


## Whether a plant or rock at (x, z) goes: the patch moved its ground (more than half a metre) and the new ground is
## rock face (steeper than ~37 deg), water, or above the tree line.
func drops_at(x: float, z: float, W) -> bool:
	if absf(delta_at(x, z)) < 0.5:
		return false
	var y: float = W.height_at(x, z)
	if y < 0.4 or y > TREE_LINE:
		return true
	return (W.ground_normal(x, z) as Vector3).y < 0.8


func ground_block(buf: PackedFloat32Array, stride: int, W, flora := false,
		ids := PackedInt32Array()) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(buf.size())
	var n := 0
	for i in buf.size() / stride:
		var o := i * stride
		var x := buf[o + 3]
		var z := buf[o + 11]
		if not ids.is_empty():
			# The collider JSON stores millimetres. Resolve steep-slope
			# thresholds at that same sample even on a ridge boundary.
			x = snappedf(x, 0.001)
			z = snappedf(z, 0.001)
		if flora and (W.districts.cleared(x, z) or bare(x, z)):
			continue
		var dd := delta_at(x, z)
		if dd != 0.0 and drops_at(x, z, W):
			continue
		for k in stride:
			out[n + k] = buf[o + k]
		out[n + 7] += dd
		if not ids.is_empty():
			ids[n / stride] = ids[i]
		n += stride
	if not ids.is_empty():
		ids.resize(n / stride)
	out.resize(n)
	return out


## A baked mesh that lies on the ground lies on the new ground: every vertex keeps its height over it, and what would
## hang on a cliff, lie in water or far up on a landform is left out (null: nothing is left). One surface; xf: to the world.
func drape(mesh: Mesh, xf: Transform3D, W) -> ArrayMesh:
	var arr := drape_arrays(mesh.surface_get_arrays(0), xf, W)
	if arr.is_empty():
		return null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## The same on the bare arrays, on any thread ([]: nothing is left).
func drape_arrays(arr: Array, xf: Transform3D, W) -> Array:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var back := xf.affine_inverse()
	var turn := back.basis.orthonormalized()
	var gone := PackedByteArray()
	gone.resize(v.size())
	for i in v.size():
		var q := xf * v[i]
		var d := delta_at(q.x, q.z)
		if d == 0.0:
			continue
		var up: Vector3 = W.ground_normal(q.x, q.z)
		gone[i] = 1 if absf(d) > 60.0 or q.y + d < 0.6 or up.y < 0.84 else 0
		q.y += d
		v[i] = back * q
		nrm[i] = turn * up
	var keep := PackedInt32Array()
	for k in range(0, idx.size(), 3):
		if gone[idx[k]] + gone[idx[k + 1]] + gone[idx[k + 2]] == 0:
			keep.append(idx[k])
			keep.append(idx[k + 1])
			keep.append(idx[k + 2])
	if keep.is_empty():
		return []
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = keep
	return arr


## c = [x, y0, y1, z, r, tag, ...] (colliders.json cyls)
func ground_cyl(c: Array, W) -> Array:
	var x := float(c[0])
	var z := float(c[3])
	if W.districts.cleared(x, z) or bare(x, z):
		return []
	var dd := delta_at(x, z)
	if dd == 0.0:
		return c
	if drops_at(x, z, W):
		return []
	var o := c.duplicate()
	o[1] = float(c[1]) + dd
	o[2] = float(c[2]) + dd
	return o
