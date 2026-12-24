extends RefCounted
## A hill cut into level paddies (docs/systems/regions.md): the ground's height grid holds a plain hill one step lower,
## data/map/stair.bin holds the cut. This turns it into geometry for render/paddy.gdshader, on any thread:
##
##   load_cut(row) -> bool                       row = the region's row of data/map/regions.json with step and cut
##   t_at(x, z), w_at(x, z)                      the height the terraces follow; how deep they are cut (0..1)
##   floor_at(x, z) -> float                     the paddy's level there (m), or -INF where there is none
##   mesh(rect, stride) -> Array                 surface arrays of paddies, banks and walls (rect in cells)
##   dykes(fields) -> Array                      the low banks that part a paddy into fields, the falls from field to field
##   faces(stride) -> PackedVector3Array         the same surface for collision
##
## Vertex data: UV = (kind, height over the lower paddy in m, or how far along a fall), UV2 = (level, a random number).

const WATER := 0.0
const WALL := 1.0
const FALL := 2.0
const BANK := 3.0
const BRIM := 0.20             # m the banks stand over the water

var S := 2.8                   # m a step
var x0 := 0.0
var z0 := 0.0
var C := 4.0                   # m a cell
var nx := 0
var nz := 0
var t := PackedFloat32Array()
var w := PackedFloat32Array()
var gx := PackedFloat32Array() # the slope at each node
var gz := PackedFloat32Array()
var hub := Vector2.ZERO
var id := ""                   # the region it belongs to
var hole := 0.0                # m round the hub that something else covers: nothing is built there …
var cap := 0.0                 # … and the ground there is this high
var lo := 0                    # the lowest and the highest paddy
var hi := 0
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _i := PackedInt32Array()


func load_cut(row: Dictionary) -> bool:
	var c: Dictionary = row.cut
	S = float(row.step)
	x0 = float(c.x0)
	z0 = float(c.z0)
	C = float(c.cell)
	nx = int(c.nx)
	nz = int(c.nz)
	hub = Vector2(float(row.centre[0]), float(row.centre[1]))
	id = str(row.get("id", ""))
	hole = float(c.get("hole", 0.0))
	var b := FileAccess.get_file_as_bytes("res://data/map/" + str(c.file)).decompress(nx * nz * 4, FileAccess.COMPRESSION_DEFLATE)
	if b.size() != nx * nz * 4:
		push_error("[regions] %s: %d bytes, want %d" % [c.file, b.size(), nx * nz * 4])
		return false
	t.resize(nx * nz)
	w.resize(nx * nz)
	gx.resize(nx * nz)
	gz.resize(nx * nz)
	var top := 0.0
	var low := INF
	for k in nx * nz:
		t[k] = b.decode_s16(k * 4) * 0.01
		w[k] = b.decode_s16(k * 4 + 2) * 0.001
		if w[k] > 0.5:
			top = maxf(top, t[k])
			low = minf(low, t[k])
	for j in nz:
		for i in nx:
			var k := j * nx + i
			gx[k] = (t[j * nx + mini(i + 1, nx - 1)] - t[j * nx + maxi(i - 1, 0)]) / (2.0 * C)
			gz[k] = (t[mini(j + 1, nz - 1) * nx + i] - t[maxi(j - 1, 0) * nx + i]) / (2.0 * C)
	lo = floori(low / S)
	hi = floori(top / S)
	cap = floorf(t_at(hub.x, hub.y) / S) * S + 0.4
	return true


func _mix(a: PackedFloat32Array, x: float, z: float) -> float:
	var u := clampf((x - x0) / C, 0.0, nx - 1.001)
	var v := clampf((z - z0) / C, 0.0, nz - 1.001)
	var i := int(u)
	var j := int(v)
	var k := j * nx + i
	return lerpf(lerpf(a[k], a[k + 1], u - i), lerpf(a[k + nx], a[k + nx + 1], u - i), v - j)


func t_at(x: float, z: float) -> float:
	return _mix(t, x, z)


func inside(x: float, z: float) -> bool:
	return x > x0 and z > z0 and x < x0 + (nx - 1) * C and z < z0 + (nz - 1) * C


func w_at(x: float, z: float) -> float:
	return _mix(w, x, z) if inside(x, z) else 0.0


## Down the hill at (x, z), unit length.
func down(x: float, z: float) -> Vector3:
	var d := Vector3(-_mix(gx, x, z), 0.0, -_mix(gz, x, z))
	return d.normalized() if d.length_squared() > 1e-9 else Vector3.BACK


func floor_at(x: float, z: float) -> float:
	var deep := w_at(x, z)
	if deep < 0.12:
		return -INF
	if hole > 0.0 and Vector2(x, z).distance_squared_to(hub) < (hole + 1.0) * (hole + 1.0):
		return cap
	return floorf(t_at(x, z) / S) * S - _dive(deep)


## At the hill's foot the cut runs out (w goes to 0) and the ground comes up to the paddies: there banks and water bow down
## under the turf, or their last pieces would lie on the meadow like boards.
static func _dive(deep: float) -> float:
	return 0.95 * (1.0 - smoothstep(0.10, 0.44, deep))


## Where the ray from the hub at an angle comes down to height y, going outward from r0 (or -1).
func reach(angle: float, y: float, r0 := 2.0, r1 := 300.0) -> float:
	var d := Vector2(cos(angle), sin(angle))
	var r := r0
	var last := t_at(hub.x + d.x * r, hub.y + d.y * r)
	while r < r1:
		r += 1.5
		var now := t_at(hub.x + d.x * r, hub.y + d.y * r)
		if last >= y and now < y:
			return r - 1.5 * (y - now) / maxf(last - now, 1e-4)
		last = now
	return -1.0


func _clear() -> void:
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_uv = PackedVector2Array()
	_uv2 = PackedVector2Array()
	_i = PackedInt32Array()


func _arrays() -> Array:
	if _v.is_empty():
		return []
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _uv2
	a[Mesh.ARRAY_INDEX] = _i
	return a


func _put(p: Vector3, n: Vector3, kind: float, h: float, level: float, r: float) -> void:
	_v.append(p)
	_n.append(n)
	_uv.append(Vector2(kind, h))
	_uv2.append(Vector2(level, r))


func _quad(i: int) -> void:
	_i.append_array(PackedInt32Array([i, i + 1, i + 2, i + 2, i + 1, i + 3]))


## rect: first cell and number of cells; stride: grid cells per mesh cell (1 near, 2 or 3 from afar).
func mesh(rect: Rect2i, stride := 1, walls := true) -> Array:
	_clear()
	var X := PackedFloat32Array([0, 0, 0, 0])
	var Z := PackedFloat32Array([0, 0, 0, 0])
	var K := PackedInt32Array([0, 0, 0, 0])
	var b := rect.position.y
	while b + stride <= mini(rect.end.y, nz - 1):
		var a := rect.position.x
		while a + stride <= mini(rect.end.x, nx - 1):
			var k := b * nx + a
			K[0] = k
			K[1] = k + stride
			K[2] = k + stride * nx + stride
			K[3] = k + stride * nx
			var out := Vector2(x0 + (a + stride * 0.5) * C, z0 + (b + stride * 0.5) * C).distance_to(hub) > hole
			if out and maxf(maxf(w[K[0]], w[K[1]]), maxf(w[K[2]], w[K[3]])) > 0.05:
				X[0] = x0 + a * C
				X[1] = X[0] + stride * C
				X[2] = X[1]
				X[3] = X[0]
				Z[0] = z0 + b * C
				Z[1] = Z[0]
				Z[2] = Z[0] + stride * C
				Z[3] = Z[2]
				_cell(X, Z, K, walls, 0.95 if stride == 1 else 0.0)
			a += stride
		b += stride
	return _arrays()


func _cell(X: PackedFloat32Array, Z: PackedFloat32Array, K: PackedInt32Array, walls: bool, bank: float) -> void:
	var low := minf(minf(t[K[0]], t[K[1]]), minf(t[K[2]], t[K[3]]))
	var top := maxf(maxf(t[K[0]], t[K[1]]), maxf(t[K[2]], t[K[3]]))
	var k0 := floori(low / S)
	var k1 := floori(top / S)
	if k0 == k1:
		var o := _v.size()
		for c in 4:
			_put(Vector3(X[c], k0 * S - _dive(w[K[c]]), Z[c]), Vector3.UP, WATER, 0.0, k0, 0.0)
		_i.append_array(PackedInt32Array([o, o + 1, o + 2, o, o + 2, o + 3]))
		return
	for level in range(k0, k1 + 1):
		# the part of the cell between two contour lines, walking round its edges
		var from := level * S
		var to := from + S
		var o := _v.size()
		for c in 4:
			var e := (c + 1) & 3
			var ta := t[K[c]]
			var tb := t[K[e]]
			var wa := w[K[c]]
			var wb := w[K[e]]
			if ta >= from and ta < to:
				_put(Vector3(X[c], from - _dive(wa), Z[c]), Vector3.UP, WATER, 0.0, level, 0.0)
			var f0 := (from - ta) / (tb - ta) if ta != tb else -1.0
			var f1 := (to - ta) / (tb - ta) if ta != tb else -1.0
			if f1 < f0:
				var s := f0
				f0 = f1
				f1 = s
			if f0 > 0.0 and f0 < 1.0:
				_put(Vector3(lerpf(X[c], X[e], f0), from - _dive(lerpf(wa, wb, f0)), lerpf(Z[c], Z[e], f0)), Vector3.UP, WATER, 0.0, level, 0.0)
			if f1 > 0.0 and f1 < 1.0:
				_put(Vector3(lerpf(X[c], X[e], f1), from - _dive(lerpf(wa, wb, f1)), lerpf(Z[c], Z[e], f1)), Vector3.UP, WATER, 0.0, level, 0.0)
		for q in range(2, _v.size() - o):
			_i.append_array(PackedInt32Array([o, o + q - 1, o + q]))
		if walls and level > k0:
			_wall(X, Z, K, level, bank)


## The bank and the wall along one contour line of a cell. Points on a shared edge get the same slope from both cells.
func _wall(X: PackedFloat32Array, Z: PackedFloat32Array, K: PackedInt32Array, level: int, bank: float) -> void:
	var y := level * S
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	for c in 4:
		var e := (c + 1) & 3
		var ta := t[K[c]] - y
		var tb := t[K[e]] - y
		if (ta >= 0.0) == (tb >= 0.0):
			continue
		var f := ta / (ta - tb)
		p.append(Vector3(lerpf(X[c], X[e], f), y - _dive(lerpf(w[K[c]], w[K[e]], f)), lerpf(Z[c], Z[e], f)))
		var d := Vector3(-lerpf(gx[K[c]], gx[K[e]], f), 0.0, -lerpf(gz[K[c]], gz[K[e]], f))
		n.append(d.normalized() if d.length_squared() > 1e-9 else Vector3.BACK)
	for q in range(0, p.size() - 1, 2):
		# lay the segment so that the wall's face looks down the hill
		var a := q
		var b := q + 1
		if (p[b] - p[a]).cross(Vector3.UP).dot(n[a] + n[b]) < 0.0:
			a = q + 1
			b = q
		var r := fposmod(p[a].x * 0.731 + p[a].z * 0.417, 1.0)
		var o := _v.size()
		if bank > 0.0:
			for s in [a, b]:
				var m := n[s]
				_put(p[s] - m * bank + Vector3.DOWN * 0.3, (Vector3.UP - m * 0.8).normalized(), BANK, 0.0, level, r)
			for s in [a, b]:
				_put(p[s] - n[s] * 0.52 + Vector3.UP * BRIM * 0.9, Vector3.UP, BANK, 1.0, level, r)
			for s in [a, b]:
				_put(p[s] + n[s] * 0.03 + Vector3.UP * BRIM, (Vector3.UP + n[s] * 0.7).normalized(), BANK, 2.0, level, r)
			_quad(o)
			_quad(o + 2)
			o += 6
		for s in [a, b]:
			_put(p[s] + n[s] * 0.03 + Vector3.UP * BRIM, n[s], WALL, S + BRIM, level, r)
		for s in [a, b]:
			_put(p[s] + n[s] * 0.40 + Vector3.DOWN * (S + 0.12), (n[s] + Vector3.UP * 0.14).normalized(), WALL, -0.12, level, r)
		_quad(o)


## fields: level -> [number of fields round the hill, offset 0..1]. One low bank across the paddy at each border.
func dykes(fields: Dictionary, falls: Array) -> Array:
	_clear()
	for level: int in fields:
		var cnt: int = fields[level][0]
		for s in cnt:
			var a: float = (float(s) / cnt - float(fields[level][1]) - 0.5) * TAU
			var r1 := reach(a, level * S)
			var r0 := reach(a, (level + 1) * S)
			if r1 < 0.0 or r0 < 0.0 or r1 - r0 < 1.2 or r1 - r0 > 40.0:
				continue
			var d := Vector3(cos(a), 0.0, sin(a))
			var mid := Vector3(hub.x, level * S, hub.y) + d * (r0 + r1) * 0.5
			if w_at(mid.x, mid.z) < 0.5:
				continue
			var side := Vector3.UP.cross(d)
			var steps := maxi(1, int((r1 - r0) / 5.0))
			for q in steps:
				var A := Vector3(hub.x, level * S, hub.y) + d * lerpf(r0 - 0.2, r1 - 0.3, float(q) / steps)
				var B := Vector3(hub.x, level * S, hub.y) + d * lerpf(r0 - 0.2, r1 - 0.3, float(q + 1) / steps)
				for e in 3:
					var h: Array = [[-0.62, -0.25], [-0.27, 0.15], [0.27, 0.15], [0.62, -0.25]]
					var o := _v.size()
					var nn: Vector3 = [(Vector3.UP - side).normalized(), Vector3.UP, (Vector3.UP + side).normalized()][e]
					for at: Vector3 in [A, B]:
						_put(at + side * h[e][0] + Vector3.UP * h[e][1], nn, BANK, float(e == 1), level, 0.4)
						_put(at + side * h[e + 1][0] + Vector3.UP * h[e + 1][1], nn, BANK, float(e == 1), level, 0.4)
					_quad(o)
	for f: Array in falls:   # [point on the rim, down, level, width]
		var p: Vector3 = f[0]
		var n: Vector3 = f[1]
		var side := Vector3.UP.cross(n) * float(f[3]) * 0.5
		var last := -1
		for q in 9:      # over the lip, down, and the foam it makes in the lower paddy
			var u := q / 6.0
			var out: float = lerpf(-0.75, 0.62, sqrt(u)) if q < 7 else 0.62 + (q - 6) * 0.65
			var drop: float = BRIM + 0.05 if u < 0.3 else BRIM + 0.05 - (S + BRIM + 0.01) * pow(minf((u - 0.3) / 0.7, 1.0), 1.4)
			var o := _v.size()
			for s in [-1.0, 1.0]:
				_put(p + n * out + side * s * (1.0 + 0.25 * u + (0.35 if q > 6 else 0.0)) + Vector3.UP * drop, (n * (1.0 if q < 7 else 0.0) + Vector3.UP * (1.2 - minf(u, 1.0))).normalized(), FALL, u, int(f[2]), (0.5 + 0.5 * s) + floorf(fposmod(p.x * 3.7, 16.0)) * 2.0)
			if last >= 0:
				_quad(last)
			last = o
	return _arrays()


## Places along the banks, gap m apart: for each the point on the rim, down the hill, the level.
func rims(gap: float) -> Array:
	var out := []
	for b in nz - 1:
		for a in nx - 1:
			var k := b * nx + a
			var K := [k, k + 1, k + nx + 1, k + nx]
			var low := minf(minf(t[K[0]], t[K[1]]), minf(t[K[2]], t[K[3]]))
			var top := maxf(maxf(t[K[0]], t[K[1]]), maxf(t[K[2]], t[K[3]]))
			if w[k] < 0.4:
				continue
			for level in range(floori(low / S) + 1, floori(top / S) + 1):
				var p := PackedVector2Array()
				for c in 4:
					var e := (c + 1) & 3
					var ta: float = t[K[c]] - level * S
					var tb: float = t[K[e]] - level * S
					if (ta >= 0.0) != (tb >= 0.0):
						var A := Vector2(x0 + (a + (1 if c == 1 or c == 2 else 0)) * C, z0 + (b + (1 if c > 1 else 0)) * C)
						var B := Vector2(x0 + (a + (1 if e == 1 or e == 2 else 0)) * C, z0 + (b + (1 if e > 1 else 0)) * C)
						p.append(A.lerp(B, ta / (ta - tb)))
				for q in range(0, p.size() - 1, 2):
					var n := maxi(1, roundi(p[q].distance_to(p[q + 1]) / gap))
					for s in n:
						var at := p[q].lerp(p[q + 1], (s + 0.5) / n)
						if at.distance_to(hub) > hole:
							out.append([Vector3(at.x, level * S, at.y), down(at.x, at.y), level])
	return out


func faces(rect: Rect2i, stride := 2) -> PackedVector3Array:
	var a := mesh(rect, stride)
	var out := PackedVector3Array()
	if a.is_empty():
		return out
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	out.resize(idx.size())
	for k in idx.size():
		out[k] = v[idx[k]]
	return out
