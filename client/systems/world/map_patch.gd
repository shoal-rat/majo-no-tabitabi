extends RefCounted
## Round 20's height patch (docs/systems/map-design.md): the regions of data/map/patch.bin (signed 16/32-bit cm deltas, zlib) that
## tools/map/gen-map.mjs writes from the bake, laid on the world's height grid and its data texture at load, before any
## terrain tile, heightfield or grass reads them. Everything that stands on the baked ground keeps it (the generator
## fades the patch to zero round every gameplay point and structure); flora inside a region is set down on the new
## ground, or dropped where it is now rock face, under water or above the tree line.
##
##   load_data() -> bool                 reads landforms.json + patch.bin (false: no patch, the bake as it is)
##   apply_heights(h, n, fl)             adds the deltas to the height grid (and to the flooded patch where it overlaps)
##   apply_data(bytes, dn)               rewrites the data texture's height channel (RGBAH texel centres) in the regions
##   touches(key) -> bool                a 256 m chunk overlaps a region
##   ground_block(buf, stride, W)        one instance block set down on the new ground (drops removed)
##   ground_cyl(c, W) -> Array           a flora trunk collider moved with its tree ([] = dropped)
##   lod_tiles                           Vector2i -> true: terrain tiles kept at LOD 2 or finer at any distance
##   snow / snow_at(x, z)                the Frostwatch's snow mask (where the snow lies, 0..1)

const DATA := "res://data/map/"
const HALF := 2560.0
const STEP := 2.0
const TREE_LINE := 178.0   # no tree above this on the new ground (the Frostwatch's alpine meadow)

var streams := preload("res://systems/world/catchments.gd").new()
var L: Dictionary = {}
var regions: Array = []        # [{name, i0, j0, nx, nz, d: PackedFloat32Array (m)}]
var _all: Array = []          # baked regions plus runtime town grading
var lod_tiles: Dictionary = {}
var snow: Image                # the Frostwatch's snow mask (R8, L.snow_mask's rect), or null
var _keys: Dictionary = {}


var roads := preload("res://systems/windbells/roads.gd").new()


func load_data() -> bool:
	if not FileAccess.file_exists(DATA + "landforms.json") or not FileAccess.file_exists(DATA + "patch.bin"):
		return false
	var v = JSON.parse_string(FileAccess.get_file_as_string(DATA + "landforms.json"))
	if not (v is Dictionary) or not (v.get("patch") is Dictionary):
		return false
	L = v
	var want := int(L.patch.bytes)
	var raw := FileAccess.get_file_as_bytes(DATA + str(L.patch.file)).decompress(want, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != want:
		push_error("[map] patch.bin: %d bytes after inflate, want %d" % [raw.size(), want])
		return false
	for r: Dictionary in L.get("regions", []):
		var nx := int(r.nx)
		var nz := int(r.nz)
		var off := int(r.offset)
		var stride := int(r.get("stride", 2))
		if stride not in [2, 4] or nx <= 0 or nz <= 0 or off < 0 or off + nx * nz * stride > raw.size():
			push_error("[map] invalid height patch region: %s" % str(r.name))
			return false
		var d := PackedFloat32Array()
		d.resize(nx * nz)
		for k in nx * nz:
			var cm := raw.decode_s32(off + 4 * k) if stride == 4 else raw.decode_s16(off + 2 * k)
			d[k] = cm * 0.01
		register_region(str(r.name), int(r.i0), int(r.j0), nx, nz, d)
	var sm: Dictionary = L.get("snow_mask", {})
	if not sm.is_empty() and FileAccess.file_exists(DATA + str(sm.file)):
		var sb := FileAccess.get_file_as_bytes(DATA + str(sm.file)).decompress(int(sm.bytes), FileAccess.COMPRESSION_DEFLATE)
		if sb.size() == int(sm.n) * int(sm.n):
			snow = Image.create_from_data(int(sm.n), int(sm.n), false, Image.FORMAT_R8, sb)
	for t in L.get("lod_tiles", []):
		lod_tiles[Vector2i(int(t[0]), int(t[1]))] = true
	return true


func register_region(label: String, i0: int, j0: int, nx: int, nz: int, d: PackedFloat32Array, fine := false,
		keep_silhouette := true) -> void:
	var row := {"name": label, "i0": i0, "j0": j0, "nx": nx, "nz": nz, "d": d}
	_all.append(row)
	if not fine:
		regions.append(row)
	for cj in range(floori(j0 / 128.0), floori((j0 + nz - 1) / 128.0) + 1):
		for ci in range(floori(i0 / 128.0), floori((i0 + nx - 1) / 128.0) + 1):
			mark_tile(ci, cj)
			if fine and keep_silhouette:
				lod_tiles[Vector2i(ci, cj)] = true


func mark_tile(ci: int, cj: int) -> void:
	_keys["%d_%d" % [ci, cj]] = true


## h: the world's height grid (n x n); fl: [patch, i0, j0, nx, nz] of the flooded lake (its heights replace the grid's
## in the flooded state, so the deltas go on them too).
func apply_heights(h: PackedFloat32Array, n: int, fl: Array) -> void:
	var fp: PackedFloat32Array = fl[0]
	for r in regions:
		var d: PackedFloat32Array = r.d
		var nx: int = r.nx
		for b in int(r.nz):
			var row := (int(r.j0) + b) * n + int(r.i0)
			var o := b * nx
			for a in nx:
				var v := d[o + a]
				if v != 0.0:
					h[row + a] += v
		if fp.is_empty():
			continue
		var fi0: int = fl[1]
		var fj0: int = fl[2]
		var fnx: int = fl[3]
		var fnz: int = fl[4]
		for b in int(r.nz):
			var j := int(r.j0) + b - fj0
			if j < 0 or j >= fnz:
				continue
			for a in nx:
				var i := int(r.i0) + a - fi0
				if i >= 0 and i < fnx:
					fp[j * fnx + i] += d[b * nx + a]
	_summit(h,n)
	streams.build(self, h, n)
	_skerry(h, n)
	roads.grade_banks(self, h, n)


## The data texture's height channel (r of RGBAH, texel centres at -HALF + (i + 0.5) * 2: the mean of the four grid
## samples round it) over each region; h is the patched grid.
func apply_data(bytes: PackedByteArray, dn: int, h: PackedFloat32Array, n: int) -> void:
	streams.paint(bytes, dn)
	roads.stamp(self, bytes, dn)
	for r in _all:
		for j in range(maxi(int(r.j0) - 1, 0), mini(int(r.j0) + int(r.nz), dn)):
			for i in range(maxi(int(r.i0) - 1, 0), mini(int(r.i0) + int(r.nx), dn)):
				var k := j * n + i
				bytes.encode_half((j * dn + i) * 8, (h[k] + h[k + 1] + h[k + n] + h[k + n + 1]) * 0.25)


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


## The patch's height change at (x, z) (bilinear; 0 outside the regions; overlapping regions each hold part of it).
func delta_at(x: float, z: float) -> float:
	var u := (x + HALF) / STEP
	var v := (z + HALF) / STEP
	var sum := 0.0
	for r in _all:
		var a := u - float(r.i0)
		var b := v - float(r.j0)
		if a < 0.0 or b < 0.0 or a >= float(r.nx) - 1.001 or b >= float(r.nz) - 1.001:
			continue
		var d: PackedFloat32Array = r.d
		var nx: int = r.nx
		var ia := int(a)
		var ib := int(b)
		var fa := a - ia
		var fb := b - ib
		var k := ib * nx + ia
		sum += lerpf(lerpf(d[k], d[k + 1], fa), lerpf(d[k + nx], d[k + nx + 1], fa), fb)
	return sum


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
		if flora and (W.districts.cleared(x, z) or streams.submerged(x, z) or roads.cleared(x, z)):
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


## c = [x, y0, y1, z, r, tag, ...] (colliders.json cyls)
func ground_cyl(c: Array, W) -> Array:
	var x := float(c[0])
	var z := float(c[3])
	if W.districts.cleared(x, z) or streams.submerged(x, z) or roads.cleared(x, z):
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
