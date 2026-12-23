extends RefCounted
## Columns of basalt: one irregular honeycomb of prisms over a stretch of ground, each with a height of its own
## (systems/regions/places/organ_shore.gd, docs/systems/regions.md). Three cells share a corner, and a corner moves for all
## three, so no gap ever opens between them; a side is built only where the neighbour is lower.
##
##   var C := Columns.new(2.2, Rect2(x, z, w, d))      m across a column, the ground it covers
##   for n in C.count(): C.at(n) -> Vector2            its middle; the lattice is the world's, so two fields of the same
##       C.top[n] = …                                  width meet corner to corner
##       C.kind[n] = …                                 0 no column (top = the ground there), else the number of its mesh
##       C.lean[n], C.wear[n], C.group[n], C.birds[n]  how far its top may lean (rad) · 0..255 …
##   C.settle()                                        once all are set
##   C.build(kind) -> arrays, C.faces                  for surface(…, {finish: basalt}) and solid_faces(…)
## fan(…) is the same honeycomb bent round an axis: columns that stand out from an arch like the ribs of a fan.
## What the vertices say to the shader: render/basalt.gdshader.

const ROOT3 := 1.7320508

var s := 2.2                         # m across a column, side to side
var r := 1.27                        # to its corners
var i0 := 0
var j0 := 0
var nx := 0
var nz := 0
var top := PackedFloat32Array()
var kind := PackedByteArray()
var lean := PackedFloat32Array()
var wear := PackedByteArray()
var group := PackedByteArray()
var birds := PackedByteArray()
var wave := 0.0                      # m: how uneven the tops are; every corner is as high for all that share it, so equal tops stay closed
var faces := PackedVector3Array()    # what build() made, for a solid
var _cx := PackedFloat32Array()
var _cz := PackedFloat32Array()
var _lx := PackedFloat32Array()      # the slope of its top
var _lz := PackedFloat32Array()
var _sky := PackedFloat32Array()
var _lift := PackedFloat32Array()    # of the corners asked for last, -0.5..0.5


func _init(width: float, over: Rect2) -> void:
	s = width
	r = width / ROOT3
	i0 = floori(over.position.x / s) - 1
	j0 = floori(over.position.y / (1.5 * r)) - 1
	nx = ceili(over.size.x / s) + 3
	nz = ceili(over.size.y / (1.5 * r)) + 3
	var many := nx * nz
	top = _floats(many)
	lean = _floats(many)
	_cx = _floats(many)
	_cz = _floats(many)
	_lx = _floats(many)
	_lz = _floats(many)
	_sky = _floats(many)
	kind = _bytes(many)
	wear = _bytes(many)
	group = _bytes(many)
	birds = _bytes(many)
	for n in many:
		var j := n / nx + j0
		_cx[n] = (n % nx + i0 + 0.5 * (j & 1)) * s
		_cz[n] = j * 1.5 * r


static func _floats(n: int) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n)
	return a


static func _bytes(n: int) -> PackedByteArray:
	var a := PackedByteArray()
	a.resize(n)
	return a


func count() -> int:
	return nx * nz


func at(n: int) -> Vector2:
	return Vector2(_cx[n], _cz[n])


## A number 0..1 that belongs to a cell for good (which: several of them).
func chance(n: int, which := 0) -> float:
	return (_mix(n % nx + i0 + which * 977, n / nx + j0 - which * 613) & 4095) / 4095.0


static func _mix(a: int, b: int) -> int:
	var h := (a * 374761393 + b * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return h ^ (h >> 16)


## The six cells round n, in the order of its sides; -1 beyond the edge.
func around(n: int) -> PackedInt32Array:
	var i := n % nx
	var j := n / nx
	var o := (j + j0) & 1
	return PackedInt32Array([_cell(i + o, j + 1), _cell(i + o - 1, j + 1), _cell(i - 1, j), _cell(i + o - 1, j - 1), _cell(i + o, j - 1), _cell(i + 1, j)])


func _cell(i: int, j: int) -> int:
	return j * nx + i if i >= 0 and j >= 0 and i < nx and j < nz else -1


## The six corners of cell n (x, z), moved a little: the same for every cell that has them.
func corners(n: int) -> PackedVector2Array:
	var i := n % nx + i0
	var j := n / nx + j0
	var a := 2 * i + (j & 1)                                 # corners counted in half widths and half radii
	var b := 3 * j
	var out := PackedVector2Array()
	_lift.clear()
	for q: Vector2i in [Vector2i(a + 1, b + 1), Vector2i(a, b + 2), Vector2i(a - 1, b + 1), Vector2i(a - 1, b - 1), Vector2i(a, b - 2), Vector2i(a + 1, b - 1)]:
		var h := _mix(q.x, q.y)
		var turn := (h & 1023) * (TAU / 1024.0)
		var far_ := sqrt(((h >> 10) & 1023) / 1023.0) * 0.21 * s
		out.append(Vector2(q.x * 0.5 * s + cos(turn) * far_, q.y * 0.5 * r + sin(turn) * far_))
		_lift.append((h >> 21) / 1023.0 - 0.5)
	return out


## The cell over a spot: the nearest middle (its true edge is up to a fifth of a column off).
func cell(p: Vector2) -> int:
	var best := -1
	var least := 1e9
	var j := roundi(p.y / (1.5 * r))
	for jj in range(j - 1, j + 2):
		var i := roundi(p.x / s - 0.5 * (jj & 1))
		for ii in range(i - 1, i + 2):
			var n := _cell(ii - i0, jj - j0)
			if n >= 0:
				var d := Vector2(_cx[n], _cz[n]).distance_squared_to(p)
				if d < least:
					least = d
					best = n
	return best


## Where `may` says so, no cell stays more than `most` over a neighbour: the higher ones come down, the lower ones go up.
func ease(may: Callable, most: float, floor_: PackedFloat32Array, rounds := 24) -> void:
	var list := PackedInt32Array()
	for n in count():
		if kind[n] > 0 and may.call(n):
			list.append(n)
	for turn in rounds:
		var worst := 0.0
		for n in list:
			for m in around(n):
				if m < 0 or kind[m] == 0 or not may.call(m):
					continue
				var over := top[n] - top[m] - most
				if over > 0.001:
					worst = maxf(worst, over)
					var down := minf(over * 0.5, maxf(0.0, top[n] - floor_[n]))
					top[n] -= down
					top[m] += over - down
		if worst < 0.004:
			break


## How each top leans and how much sky it sees.
func settle() -> void:
	for n in count():
		if kind[n] == 0:
			continue
		var h := _mix(n % nx + i0 + 51, n / nx + j0 - 77)
		_lx[n] = ((h & 1023) / 511.5 - 1.0) * lean[n]
		_lz[n] = (((h >> 10) & 1023) / 511.5 - 1.0) * lean[n]
	for n in count():
		var under := 0.0
		for m in around(n):
			if m >= 0:
				under += clampf((top[m] - top[n]) / 4.0, 0.0, 1.0)
		_sky[n] = 1.0 - under / 6.0 * 0.85


## The mesh of every column of this kind; `faces` holds its triangles afterwards.
func build(which: int) -> Array:
	var p := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var u2 := PackedVector2Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	faces = PackedVector3Array()
	for n in count():
		if kind[n] != which:
			continue
		var c := corners(n)
		var mid := Vector2(_cx[n], _cz[n])
		var h := top[n]
		var sl := Vector2(_lx[n], _lz[n])
		var id := chance(n, 3) * 0.97
		var a_ := birds[n] / 255.0
		var g_ := group[n] / 16.0
		var w_ := wear[n] / 255.0
		var up := Vector3(-sl.x, 1.0, -sl.y).normalized()
		var y := PackedFloat32Array()
		for k in 6:
			y.append(h + sl.dot(c[k] - mid) + wave * _lift[k])
		var hollow := group[n] > 0
		var f := p.size()
		var tone := Color(w_, _sky[n], g_, a_)
		if hollow:                                             # an open pipe: its rim, and a throat that goes dark
			for k in 6:
				p.append(Vector3(c[k].x, y[k], c[k].y))
			for k in 6:
				var q := mid.lerp(c[k], 0.70)
				p.append(Vector3(q.x, lerpf(h, y[k], 0.7) - 0.04, q.y))
			for k in 12:
				nn.append(up)
				uv.append(Vector2(1.0 if k < 6 else 0.72, 0.0))
				u2.append(Vector2(1.0 + id, h))
				col.append(tone)
			for k in 6:
				var l := (k + 1) % 6
				ix.append_array(PackedInt32Array([f + 6 + k, f + k, f + l, f + 6 + k, f + l, f + 6 + l]))
			f = p.size()
			for k in 6:
				var l := (k + 1) % 6
				var a := mid.lerp(c[k], 0.70)
				var b := mid.lerp(c[l], 0.70)
				var inward := Vector3(mid.x - (a.x + b.x) * 0.5, 0.0, mid.y - (a.y + b.y) * 0.5).normalized()
				for q in [Vector3(a.x, h, a.y), Vector3(b.x, h, b.y), Vector3(b.x, h - 1.7, b.y), Vector3(a.x, h - 1.7, a.y)]:
					p.append(q)
					nn.append(inward)
					uv.append(Vector2(0.0, q.y))
					u2.append(Vector2(2.0 + id, h))
					col.append(Color(0.0, 0.30 if q.y > h - 1.0 else 0.0, g_, 0.0))
				ix.append_array(PackedInt32Array([f, f + 1, f + 2, f, f + 2, f + 3]))
				f += 4
			for k in 6:
				var q := mid.lerp(c[k], 0.70)
				p.append(Vector3(q.x, h - 1.7, q.y))
				nn.append(Vector3.UP)
				uv.append(Vector2.ZERO)
				u2.append(Vector2(2.0 + id, h))
				col.append(Color(0.0, 0.0, g_, 0.0))
			ix.append_array(PackedInt32Array([f, f + 1, f + 2, f, f + 2, f + 3, f, f + 3, f + 4, f, f + 4, f + 5]))
		else:
			p.append(Vector3(mid.x, h - 0.045, mid.y))           # worn to a shallow cup
			nn.append(up)
			uv.append(Vector2.ZERO)
			u2.append(Vector2(1.0 + id, h))
			col.append(tone)
			for k in 6:
				p.append(Vector3(c[k].x, y[k], c[k].y))
				nn.append(up)
				uv.append(Vector2(1.0, 0.0))
				u2.append(Vector2(1.0 + id, h))
				col.append(tone)
			for k in 6:
				ix.append_array(PackedInt32Array([f, f + 1 + k, f + 1 + (k + 1) % 6]))
		var o := Vector3(c[0].x, y[0], c[0].y)
		for k in range(1, 5):
			faces.append_array(PackedVector3Array([o, Vector3(c[k].x, y[k], c[k].y), Vector3(c[k + 1].x, y[k + 1], c[k + 1].y)]))
		var side := around(n)
		for k in 6:
			var m := side[k]
			if m < 0:
				continue
			var l := (k + 1) % 6
			var ya: float
			var yb: float
			if kind[m] == 0:
				ya = top[m] - 0.9
				yb = ya
			else:
				var o2 := Vector2(_cx[m], _cz[m])
				var s2 := Vector2(_lx[m], _lz[m])
				ya = top[m] + s2.dot(c[k] - o2) + wave * _lift[k]
				yb = top[m] + s2.dot(c[l] - o2) + wave * _lift[l]
			if y[k] - ya < 0.02 and y[l] - yb < 0.02:
				continue
			ya = minf(ya, y[k])
			yb = minf(yb, y[l])
			f = p.size()
			var A := Vector3(c[k].x, y[k], c[k].y)
			var B := Vector3(c[l].x, y[l], c[l].y)
			var D := Vector3(c[k].x, ya, c[k].y)
			var E := Vector3(c[l].x, yb, c[l].y)
			p.append_array(PackedVector3Array([B, A, D, E]))
			var out := Vector3(c[l].y - c[k].y, 0.0, c[k].x - c[l].x).normalized()
			nn.append_array(PackedVector3Array([out, out, out, out]))
			uv.append_array(PackedVector2Array([Vector2(-1.0, B.y), Vector2(1.0, A.y), Vector2(1.0, D.y), Vector2(-1.0, E.y)]))
			var t2 := Vector2(id, h)
			u2.append_array(PackedVector2Array([t2, t2, t2, t2]))
			var light := Color(w_, minf(1.0, _sky[n] + 0.08), g_, a_)
			var deep := Color(w_, (_sky[m] if kind[m] > 0 else 1.0) * (0.92 - 0.30 * clampf((h - top[m]) / 5.0, 0.0, 1.0)), g_, a_)
			col.append_array(PackedColorArray([light, light, deep, deep]))
			ix.append_array(PackedInt32Array([f, f + 1, f + 2, f, f + 2, f + 3]))
			faces.append_array(PackedVector3Array([B, A, D, B, D, E]))
	return arrays(p, nn, uv, u2, col, ix)


static func arrays(p: PackedVector3Array, nn: PackedVector3Array, uv: PackedVector2Array, u2: PackedVector2Array, col: PackedColorArray, ix: PackedInt32Array) -> Array:
	if ix.is_empty():
		return []
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = nn
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = u2
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = ix
	return a


## Columns standing out from an arch. foot: the middle of the arch at the water, across: along its wall, through: the way
## through it (both level, of length 1). rings: [[from, to, m across a column at its lower end] …] from the arch outward;
## reach(turn) -> m: how far the stone goes in that direction (turn 0: straight up, PI / 2: along `across`); half(turn, out) -> m:
## half its thickness there. Returns [arrays, faces].
static func fan(foot: Vector3, across: Vector3, through: Vector3, rings: Array, reach: Callable, half: Callable) -> Array:
	var p := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var u2 := PackedVector2Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	var solid := PackedVector3Array()
	for q in rings.size():
		var a0 := float(rings[q][0])
		var a1 := float(rings[q][1])
		var w := float(rings[q][2])
		var rr := w / ROOT3
		var most := 1.72                                      # rad: down past the level on both sides
		var ni := ceili(most * a0 / w) + 1
		var nj := ceili(17.0 / (1.5 * rr)) + 1
		var wide := 2 * ni + 1
		var from := _floats(wide * (2 * nj + 1))
		var to := _floats(from.size())
		var mid_s := _floats(from.size())
		var mid_w := _floats(from.size())
		for n in from.size():                                # which columns there are, and from where to where
			var i := n % wide - ni
			var j := n / wide - nj
			var sx := (i + 0.5 * (j & 1)) * w
			var sw := j * 1.5 * rr
			mid_s[n] = sx
			mid_w[n] = sw
			var turn := sx / a0
			var h := _mix(i + 131 * q, j + 57 * q)
			var c1 := (h & 1023) / 1023.0
			var c2 := ((h >> 10) & 1023) / 1023.0
			var c3 := ((h >> 20) & 1023) / 1023.0
			var far_: float = reach.call(turn) * (0.93 + 0.12 * c1)
			var last := far_
			if q < rings.size() - 1:
				last = minf(far_, a1 * (1.0 + 0.10 * c2))
			var first := a0 * (0.97 - 0.05 * c3) if q > 0 else a0 * (0.94 + 0.11 * c3)
			if absf(turn) < most and last > first + 2.0 and absf(sw) < half.call(turn, (a0 + minf(a1, far_)) * 0.5) + w * (c2 - 0.5) * 1.6:
				from[n] = first
				to[n] = last
		for n in from.size():
			if to[n] <= 0.0:
				continue
			var i := n % wide - ni
			var j := n / wide - nj
			var o := j & 1
			var id := (_mix(i * 3 + q, j * 5 - q) & 1023) / 1023.0 * 0.97
			var c := PackedVector2Array()                       # its corners: turn, through
			for e: Vector2i in [Vector2i(2 * i + o + 1, 3 * j + 1), Vector2i(2 * i + o, 3 * j + 2), Vector2i(2 * i + o - 1, 3 * j + 1), Vector2i(2 * i + o - 1, 3 * j - 1), Vector2i(2 * i + o, 3 * j - 2), Vector2i(2 * i + o + 1, 3 * j - 1)]:
				var h := _mix(e.x + 1009 * q, e.y)
				var turn := (h & 1023) * (TAU / 1024.0)
				var far_ := sqrt(((h >> 10) & 1023) / 1023.0) * 0.20 * w
				c.append(Vector2((e.x * 0.5 * w + cos(turn) * far_) / a0, e.y * 0.5 * rr + sin(turn) * far_))
			var ii := i + ni
			var jj := j + nj
			var open := 0
			for k in 6:
				var mi: int = [ii + o, ii + o - 1, ii - 1, ii + o - 1, ii + o, ii + 1][k]
				var mj: int = [jj + 1, jj + 1, jj, jj - 1, jj - 1, jj][k]
				var m := mj * wide + mi if mi >= 0 and mj >= 0 and mi < wide and mj <= 2 * nj else -1
				var there: bool = m >= 0 and to[m] > 0.0
				var l := (k + 1) % 6
				var spans := [[from[n], to[n]]]
				if there:
					spans = []
					if from[m] > from[n] + 0.05:
						spans.append([from[n], from[m]])
					if to[n] > to[m] + 0.05:
						spans.append([maxf(from[n], to[m]), to[n]])
				else:
					open += 1
				for span: Array in spans:
					var parts := maxi(1, ceili((span[1] - span[0]) / 13.0))
					var f := p.size()
					for t in parts + 1:
						var out_ := lerpf(span[0], span[1], t / float(parts))
						for e in 2:
							var cc := c[k] if e == 0 else c[l]
							p.append(foot + across * sin(cc.x) * out_ + Vector3.UP * cos(cc.x) * out_ + through * cc.y)
							uv.append(Vector2(1.0 - 2.0 * e, out_))
							u2.append(Vector2(id, to[n]))
							col.append(Color(0.0, 1.0, 0.0, 0.0))
					var side := (p[f + 1] - p[f]).cross(p[f + 2] - p[f]).normalized()
					var turn := (c[k].x + c[l].x) * 0.5
					var here: Vector3 = across * sin(mid_s[n] / a0) * span[0] + Vector3.UP * cos(mid_s[n] / a0) * span[0] + through * mid_w[n]
					var face: Vector3 = across * sin(turn) * float(span[0]) + Vector3.UP * cos(turn) * float(span[0]) + through * (c[k].y + c[l].y) * 0.5
					var flip := side.dot(face - here) < 0.0
					if flip:
						side = -side
					for t in 2 * (parts + 1):
						nn.append(side)
						col[f + t] = Color(0.0, clampf(0.72 + 0.40 * side.y, 0.35, 1.0), 0.0, 0.0)
					for t in parts:
						var g := f + 2 * t
						# front faces run clockwise: (b - a) x (c - a) points away from the one who sees them
						var tri := PackedInt32Array([g, g + 2, g + 1, g + 1, g + 2, g + 3]) if not flip else PackedInt32Array([g, g + 1, g + 2, g + 1, g + 3, g + 2])
						ix.append_array(tri)
						for v in tri:
							solid.append(p[v])
			for end in 2:                                        # its two ends
				if end == 0 and q > 0 and open == 0:
					continue
				if end == 1 and open == 0 and to[n] < reach.call(mid_s[n] / a0) * 0.92:
					continue
				var out_ := from[n] if end == 0 else to[n]
				var f := p.size()
				var turn := mid_s[n] / a0
				var ray := across * sin(turn) + Vector3.UP * cos(turn)
				var face := ray if end == 1 else -ray
				var tone := Color(0.0, 1.0 if end == 1 else 0.45, 0.0, 0.0)
				p.append(foot + ray * (out_ + (-0.06 if end == 1 else 0.06)) + through * mid_w[n])
				uv.append(Vector2.ZERO)
				for k in 6:
					p.append(foot + across * sin(c[k].x) * out_ + Vector3.UP * cos(c[k].x) * out_ + through * c[k].y)
					uv.append(Vector2(1.0, 0.0))
				for k in 7:
					nn.append(face)
					u2.append(Vector2(1.0 + id, to[n]))
					col.append(tone)
				for k in 6:
					var a := f + 1 + k
					var b := f + 1 + (k + 1) % 6
					var away := (p[a] - p[f]).cross(p[b] - p[f]).dot(face) < 0.0
					var tri := PackedInt32Array([f, a, b]) if away else PackedInt32Array([f, b, a])
					ix.append_array(tri)
					for v in tri:
						solid.append(p[v])
	return [arrays(p, nn, uv, u2, col, ix), solid]
