extends RefCounted
## The ten knots as cords: one curve each (two where rings hang in each other), laid over and under by turns the way a
## tied cord lies. The same curve is drawn on paper (page, sign on the screen) and pulled into a small mesh (broom).
##   draw(ci, id, centre, half, tint, k)   k 0..1 = how much of it is tied already
##   mesh(id, tint, half) -> ArrayMesh     flat in x/y, a cord as thick as it is drawn

const Kit := preload("res://systems/world/wonder_mesh.gd")
const THICK := 0.158           # of the cord, in half widths

static var _all := {}          # id -> [strands, crossings]


static func _spline(p: Array, closed := false, per := 12) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := p.size()
	for i in (n if closed else n - 1):
		var q := []
		for j in range(i - 1, i + 3):
			var c: Array = p[posmod(j, n) if closed else clampi(j, 0, n - 1)]
			q.append(Vector2(c[0], c[1]))
		for j in per:
			out.append((q[1] as Vector2).cubic_interpolate(q[2], q[0], q[3], float(j) / per))
	out.append(out[0] if closed else Vector2(p[-1][0], p[-1][1]))
	return out


static func _round(n: int, f: Callable) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		out.append(f.call(TAU * i / n))
	return out


static func _strands(id: String) -> Array:
	match id:
		"return_wind":         # comes round twice and leaves over its own back
			return [_spline([[-0.98, -0.52], [-0.1, -0.8], [0.72, -0.52], [0.82, 0.2], [0.3, 0.74], [-0.42, 0.62], [-0.68, 0.02], [-0.25, -0.42],
				[0.28, -0.3], [0.36, 0.16], [0.02, 0.32], [-0.22, 0.08], [0.04, -0.1], [0.5, -0.02], [1.0, 0.3]], false, 8)]
		"thin_ice":            # two triangles, a crystal of six points
			return [_spline([[0, 0.98], [-0.17, 0.3], [-0.85, -0.49], [0, -0.34], [0.85, -0.49], [0.17, 0.3]], true),
				_spline([[0, -0.98], [0.17, -0.3], [0.85, 0.49], [0, 0.34], [-0.85, 0.49], [-0.17, -0.3]], true)]
		"heron":               # beak, neck, body, one leg
			return [_spline([[-0.98, 0.5], [-0.5, 0.86], [-0.1, 0.62], [-0.24, 0.2], [0.06, -0.1], [0.6, -0.06], [0.8, -0.4], [0.4, -0.6],
				[0.1, -0.2], [0.24, -1.0]])]
		"borrowed_flame":
			return [_spline([[0, 1], [-0.36, 0.42], [-0.7, -0.18], [-0.42, -0.82], [0.14, -0.7], [0.26, -0.18], [-0.06, 0.2], [-0.3, -0.2],
				[-0.08, -0.76], [0.46, -0.8], [0.7, -0.16], [0.34, 0.42]], true, 9)]
		"skimmer":             # a stone that hops over water
			return [_round(96, func(a): return Vector2(0.92 * (a / PI - 1.0) - 0.28 * sin(a * 3.0), -0.05 - 0.34 * cos(a * 3.0)))]
		"goose":
			return [_spline([[-1, 0.62], [-0.62, 0.5], [-0.2, 0.02], [0.3, -0.55], [0, -0.92], [-0.3, -0.55], [0.2, 0.02], [0.62, 0.5], [1, 0.62]])]
		"stitch":
			return [_round(44, func(a): return Vector2(-0.32 + 0.5 * cos(a), 0.1 + 0.56 * sin(a))),
				_round(44, func(a): return Vector2(0.32 + 0.5 * cos(a), -0.1 + 0.56 * sin(a)))]
		"long_night":
			return [_spline([[0.42, 0.86], [-0.3, 0.86], [-0.86, 0.3], [-0.86, -0.34], [-0.3, -0.86], [0.42, -0.82], [-0.06, -0.46],
				[-0.3, 0.02], [-0.06, 0.5]], true), _round(36, func(a): return Vector2(-0.04 + 0.42 * cos(a), 0.02 + 0.42 * sin(a)))]
		"empty_purse":
			return [_spline([[-0.62, 1], [-0.2, 0.62], [0.2, 0.3], [0.72, -0.2], [0.52, -0.8], [0, -0.95], [-0.52, -0.8], [-0.72, -0.2],
				[-0.2, 0.3], [0.2, 0.62], [0.62, 1]], false, 9), _round(30, func(a): return Vector2(0.46 * cos(a), 0.36 + 0.17 * sin(a)))]
	return [_round(80, func(a):            # echo: a ring inside a ring, one cord
		var r := 0.2 + 0.76 * cos(a)
		return Vector2(r * cos(a) - 0.44, r * sin(a) * 1.35))]


## Its strands and where they cross: [strand, place on it, whether the first of the two lies on top].
static func shape(id: String) -> Array:
	if not _all.has(id):
		var s := _strands(id)
		_all[id] = [s, _crossings(s)]
	return _all[id]


## Every crossing as [[strand, t], [strand, t], which of the two is on top], over and under by turns along the cord.
static func _crossings(strands: Array) -> Array:
	var hits := []
	for a in strands.size():
		var A: PackedVector2Array = strands[a]
		for b in range(a, strands.size()):
			var B: PackedVector2Array = strands[b]
			for i in A.size() - 1:
				for j in range(i + 3 if a == b else 0, B.size() - 1):
					if a == b and A[0].is_equal_approx(A[-1]) and j - i > A.size() - 4:
						continue
					var p = Geometry2D.segment_intersects_segment(A[i], A[i + 1], B[j], B[j + 1])
					if p is Vector2 and not (p as Vector2).is_equal_approx(A[i + 1]) and not (p as Vector2).is_equal_approx(B[j + 1]):
						hits.append([[a, i + A[i].distance_to(p) / A[i].distance_to(A[i + 1])],
							[b, j + B[j].distance_to(p) / B[j].distance_to(B[j + 1])], -1])
	var walk := []
	for h in hits.size():
		for side in 2:
			walk.append([hits[h][side][0] * 1000.0 + hits[h][side][1], h, side])
	walk.sort_custom(func(x, y): return x[0] < y[0])
	var over := true
	for w: Array in walk:
		var h: Array = hits[w[1]]
		if h[2] < 0:
			h[2] = w[2] if over else 1 - int(w[2])
			over = not over
		else:
			over = h[2] != w[2]
	return hits


static func _at(s: PackedVector2Array, t: float) -> Vector2:
	var n := s.size() - 1
	t = fposmod(t, n) if s[0].is_equal_approx(s[-1]) else clampf(t, 0.0, n)
	var i := mini(int(t), n - 1)
	return s[i].lerp(s[i + 1], t - i)


## The piece of a strand round t, `span` long to each side.
static func _piece(s: PackedVector2Array, t: float, span: float) -> PackedVector2Array:
	var out := PackedVector2Array([_at(s, t)])
	for dir in [-1.0, 1.0]:
		var u := t
		var had := 0.0
		var last := out[0] if dir < 0.0 else out[-1]
		while had < span and absf(u - t) < s.size() * 0.4:
			u += dir * 0.34
			var p := _at(s, u)
			had += p.distance_to(last)
			last = p
			if dir < 0.0:
				out.insert(0, p)
			else:
				out.append(p)
	return out


static func draw(ci: CanvasItem, id: String, centre: Vector2, half: float, tint: Color, k := 1.0) -> void:
	var sh := shape(id)
	var w := maxf(1.6, THICK * half)
	var dark := tint.darkened(0.6)
	var x := Transform2D(0.0, Vector2(half, -half), 0.0, centre)
	var n: int = sh[0].size()
	for i in n:                                       # rim first, then the cord, so that no strand cuts its neighbour's
		_line(ci, _part(sh[0][i], k * n - i), x, dark, w * 1.44)
	for i in n:
		_cord(ci, _part(sh[0][i], k * n - i), x, tint, w)
	if k < 1.0:
		return
	for h: Array in sh[1]:
		var side: Array = h[h[2]]
		_line(ci, _piece(sh[0][side[0]], side[1], w * 0.95 / half), x, dark, w * 1.44, false)
		_cord(ci, _piece(sh[0][side[0]], side[1], w * 1.2 / half), x, tint, w, false)


## The same cord as a flat shape: a knot she has not got.
static func ghost(ci: CanvasItem, id: String, centre: Vector2, half: float, col: Color) -> void:
	for s in shape(id)[0]:
		_line(ci, s, Transform2D(0.0, Vector2(half, -half), 0.0, centre), col, maxf(1.0, THICK * half * 0.5))


static func _part(s: PackedVector2Array, k: float) -> PackedVector2Array:
	return s if k >= 1.0 else s.slice(0, int(clampf(k, 0.0, 1.0) * s.size()))


static func _line(ci: CanvasItem, s: PackedVector2Array, x: Transform2D, col: Color, w: float, caps := true) -> void:
	if s.size() < 2:
		return
	var p: PackedVector2Array = x * s
	ci.draw_polyline(p, col, w, true)
	if caps and not s[0].is_equal_approx(s[-1]):
		ci.draw_circle(p[0], w * 0.5, col, true, -1.0, true)
		ci.draw_circle(p[-1], w * 0.5, col, true, -1.0, true)


static func _cord(ci: CanvasItem, s: PackedVector2Array, x: Transform2D, tint: Color, w: float, caps := true) -> void:
	_line(ci, s, x, tint, w, caps)
	if s.size() > 1 and w > 2.5:
		x.origin -= Vector2(w, w) * 0.17
		ci.draw_polyline(x * s, tint.lightened(0.45), w * 0.27, true)


## The cord as a thing: it goes over and under itself by its own thickness.
static func mesh(id: String, tint: Color, half: float) -> ArrayMesh:
	var k = Kit.new()
	into(k, id, Transform3D(), half, tint)
	return k.build()


## The same, tied into something larger: k a kit (systems/world/wonder_mesh.gd), xf the middle and the plane of the knot.
static func into(k, id: String, xf: Transform3D, half: float, tint: Color) -> void:
	var sh := shape(id)
	var r := THICK * half * 0.5
	for i in sh[0].size():
		var s: PackedVector2Array = sh[0][i]
		var path := PackedVector3Array()
		for j in range(0, s.size(), 2):
			var z := 0.0
			for h: Array in sh[1]:
				for side in 2:
					if h[side][0] == i:
						var off := absf(j - float(h[side][1]))
						if s[0].is_equal_approx(s[-1]):
							off = minf(off, s.size() - 1 - off)
						z += (1.0 if h[2] == side else -1.0) * maxf(0.0, 1.0 - off / 6.0)
			path.append(xf * Vector3(s[j].x * half, s[j].y * half, clampf(z, -1.0, 1.0) * r * 1.1))
		if s[0].is_equal_approx(s[-1]) and not path[-1].is_equal_approx(path[0]):
			path.append(path[0])
		k.cord(path, r, tint, 0, 5)
