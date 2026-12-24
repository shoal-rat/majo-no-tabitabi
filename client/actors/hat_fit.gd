@tool
extends RefCounted
## Her witch's hat, cut anew in bind space on the model's own panels (their charts tell them apart, vertex numbers may change):
## a brim 62 cm across with her left side turned up and the front dipped, its lining closed over her hair, a broad crown that folds
## over to her right, two wide silk bands laid on the finished crown. The crown takes a patch of its own on the sheet
## (tools/look/dye.gd CROWN_V), where its folds are painted along CREASES. The charm at the tip stays where it hangs.
const Islands := preload("res://actors/cloth_islands.gd")
## the rim's height round the head, 0 in front, + over her left: mean, cos, sin, cos 2, sin 2 (m)
const RIM := [1.4915, 0.00085, 0.06439, -0.02275, -0.00625]
## soft folds of the crown: degrees and row where one begins, where it runs out, depth (m), half width (rows)
const CREASES := [[-92.0, 11.5, 45.0, 16.0, 0.0065, 1.15], [-80.0, 15.5, 70.0, 20.0, 0.0045, 1.1],
	[-100.0, 11.0, -210.0, 14.5, 0.0060, 1.2], [75.0, 9.6, -40.0, 11.2, 0.0032, 1.0]]
const CROWN_V := Vector2(0.762, 0.988)
const ROWS := 33
const COLS := 48

var _p: PackedVector3Array
var _n: PackedVector3Array
var _uv: PackedVector2Array


static func fit(root: Node) -> void:
	var mi := root.find_child("akari_witch_hat", true, false) as MeshInstance3D
	if not mi or not mi.mesh is ArrayMesh or mi.mesh.get_surface_count() != 1:
		return
	if not mi.mesh.has_meta(&"cut"):
		mi.mesh.set_meta(&"cut", new()._cut(mi.mesh))
	mi.mesh = mi.mesh.get_meta(&"cut")


func _cut(src: ArrayMesh) -> ArrayMesh:
	var a := src.surface_get_arrays(0)
	_p = a[Mesh.ARRAY_VERTEX]
	_n = a[Mesh.ARRAY_NORMAL]
	_uv = a[Mesh.ARRAY_TEX_UV]
	var crown := []
	var bands := []
	for panel: Array in Islands.panels(a):
		var g := _grid(panel)
		if g.is_empty():
			continue
		var low := _uv[g[-1][0]].y
		if g.size() == ROWS and g[0].size() == COLS + 1:
			crown = g
		elif g[0].size() != 73:
			continue
		elif g.size() == 9:
			_brim(g, low > 0.12)
		elif g.size() == 5 and low < 0.37:
			_roll(g)
		else:
			bands.append(g)
	if crown.is_empty():
		return src
	_crown(crown)
	for g: Array in bands:
		_band(g, crown)
	for i: int in range(ROWS * (COLS + 1)):
		var at: int = crown[i / (COLS + 1)][i % (COLS + 1)]
		_uv[at].y = lerpf(CROWN_V.x, CROWN_V.y, float(i / (COLS + 1)) / (ROWS - 1))
	a[Mesh.ARRAY_VERTEX] = _p
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TANGENT] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	out.surface_set_name(0, src.surface_get_name(0))
	out.surface_set_material(0, src.surface_get_material(0))
	return out


## A panel's vertices row by row (its chart's v), each from u 0 to 1; empty when it is no full grid.
func _grid(panel: Array) -> Array:
	var rows := {}
	for i: int in panel:
		var key := roundi(_uv[i].y * 2000.0)
		if not rows.has(key):
			rows[key] = []
		rows[key].append(i)
	var keys := rows.keys()
	keys.sort()
	var out := []
	for k in keys:
		var row: Array = rows[k]
		if row.size() * keys.size() != panel.size():
			return []
		row.sort_custom(func(i, j): return _uv[i].x < _uv[j].x)
		out.append(row)
	return out


## The brim's middle surface: t 0 inside the crown, 1 at the rim.
static func brim(th: float, t: float) -> Vector3:
	var s := sin(th)
	var c := cos(th)
	var r := 0.289 + 0.004 * c - 0.0225 * cos(2.0 * th)
	var rim: float = RIM[0] + RIM[1] * c + RIM[2] * s + RIM[3] * cos(2.0 * th) + RIM[4] * sin(2.0 * th)
	var y := 1.488 + 0.011 * c
	y += (rim - y) * pow(t, 1.8 + 0.5 * maxf(s, 0.0)) - 0.010 * sin(PI * pow(t, 0.85)) + 0.0045 * sin(3.0 * th + 0.9) * t * t
	return Vector3(s * lerpf(0.085, r, t), y, -0.008 + c * lerpf(0.081, r, t) + 0.004 * t)


static func _up(th: float, t: float) -> Vector3:
	var n := (brim(th, t) - brim(th, t - 0.01)).cross(brim(th + 0.01, t) - brim(th - 0.01, t)).normalized()
	return n if n.y > 0.0 else -n


func _brim(g: Array, under: bool) -> void:
	for r in g.size():
		var t := float(r) / (g.size() - 1)
		for j in g[r].size():
			var i: int = g[r][j]
			var th: float = TAU * j / (g[r].size() - 1)
			var up := _up(th, maxf(t, 0.02))
			_p[i] = brim(th, t) - up * ((0.0034 - 0.0018 * t) if under else 0.0)
			_n[i] = -up if under else up
			if not under or r > 1:
				continue
			# the lining: a dome over her hair that closes the crown, so nobody looks up into it
			var out := Vector3(sin(th), 0.0, cos(th))
			if r == 0:
				_p[i] = out * 0.002 + Vector3(0.0, 1.565, -0.010)
			else:                     # its foot lies under the crown's, and comes down behind, where the hair ends lower than the scalp
				var down := smoothstep(0.0, 0.55, -cos(th - 0.26))
				var foot := brim(th, 0.0)
				_p[i] = Vector3(foot.x * 0.985, foot.y - 0.0045, lerpf(-0.008, foot.z, 0.985)).lerp(out * 0.097 + Vector3(0.0, 1.4530, -0.010), down)
				_n[i] = _n[i].lerp(out, 0.6 * down).normalized()
				_uv[i].y = _uv[g[0][j]].y


## The rim, 1.6 mm thick and round.
func _roll(g: Array) -> void:
	for j in g[0].size():
		var th: float = TAU * j / (g[0].size() - 1)
		var up := _up(th, 1.0)
		var out := (brim(th, 1.0) - brim(th, 0.99)).normalized()
		for r in g.size():
			var a := PI * r / (g.size() - 1)
			_n[g[r][j]] = up * cos(a) + out * sin(a)
			_p[g[r][j]] = brim(th, 1.0) - up * 0.0008 + up * (cos(a) * 0.0008) + out * (sin(a) * 0.0011)


func _crown(g: Array) -> void:
	# its foot follows the brim, which rises on one side: no gap above it, no edge hanging out below
	for j in COLS + 1:
		var foot := _p[g[0][j]]
		var th := atan2(foot.x, foot.z + 0.008)
		var side := brim(th, 0.0)
		var far := brim(th, 1.0)
		var t := clampf((Vector2(foot.x, foot.z + 0.008).length() - Vector2(side.x, side.z + 0.008).length())
			/ (Vector2(far.x, far.z + 0.008).length() - Vector2(side.x, side.z + 0.008).length()), 0.0, 1.0)
		var drop := brim(th, t).y - 0.0015 - foot.y
		for r in 6:
			_p[g[r][j]].y += drop * (1.0 - r / 6.0)
	# the model's dents are smoothed away above the bands
	for pass_ in 5:
		var was := _p.duplicate()
		for r in range(7, ROWS - 1):
			var k := smoothstep(6.5, 11.0, float(r))
			for j in COLS:
				var q := Vector3.ZERO
				for d in 3:
					var w := 0.5 if d == 1 else 0.25
					for e in 3:
						q += was[g[r + e - 1][posmod(j + d - 1, COLS)]] * w * (0.5 if e == 1 else 0.25)
				_p[g[r][j]] = was[g[r][j]].lerp(q, k)
			_p[g[r][COLS]] = _p[g[r][0]]
	# a broad shoulder before the bend, then the tip falls over
	for r in range(8, ROWS):
		var mid := Vector3.ZERO
		for j in COLS:
			mid += _p[g[r][j]] / COLS
		var full := 1.0 + 0.20 * smoothstep(8.0, 13.0, r) * (1.0 - smoothstep(20.0, 29.0, r))
		var lift := smoothstep(9.0, 15.0, r) * (1.0 - smoothstep(16.0, 26.0, r))
		for i: int in g[r]:
			_p[i] = mid + (_p[i] - mid) * full + Vector3(0.012, 0.008, 0.0) * lift
	_smooth_normals(g)
	var fold := _p.duplicate()
	for r in range(8, ROWS):
		for j in COLS + 1:
			fold[g[r][j]] += _n[g[r][j]] * crease(float(j % COLS) / COLS * 360.0, float(r))
	_p = fold
	_smooth_normals(g)


## How far the felt lies over (+) or under (-) at this angle and row of the crown (m).
static func crease(deg: float, row: float) -> float:
	var out := 0.0
	for f: Array in CREASES:
		var span: float = f[2] - f[0]
		var t := fposmod((deg - f[0]) * signf(span), 360.0) / absf(span)
		if t <= 0.0 or t >= 1.0:
			continue
		var s: float = (row - lerpf(f[1], f[3], t)) / f[5]
		out += f[4] * smoothstep(0.0, 0.10, t) * pow(sin(PI * (t * 0.86 + 0.14)), 0.7) * (0.55 * exp(-pow((s - 1.7) / 1.3, 2.0)) - exp(-s * s))
	return out


func _smooth_normals(g: Array) -> void:
	for r in g.size():
		var a: Array = g[maxi(r - 1, 0)]
		var b: Array = g[mini(r + 1, g.size() - 1)]
		for j in g[r].size():
			var k: int = j % COLS
			var n := (_p[b[k]] - _p[a[k]]).cross(_p[g[r][posmod(k + 1, COLS)]] - _p[g[r][posmod(k - 1, COLS)]])
			if n.length_squared() > 1e-16:
				n = n.normalized()
				_n[g[r][j]] = n if n.dot(_n[g[r][j]]) > 0.0 else -n


## Silk laid round the finished crown: the wide band below (six rows), the upper one (five) and the cords along the lower one's edges.
func _band(g: Array, crown: Array) -> void:
	var top := _p[g[0][0]].y > 1.53
	for r in g.size():
		var t := float(r) / (g.size() - 1)
		for j in g[r].size():
			var u: float = float(j) / (g[r].size() - 1)
			var wave := sin(TAU * u + 0.5)
			var row := 4.95 + 2.95 * t + 0.25 * wave
			var off := 0.0022 + 0.0016 * sin(PI * t)
			if g.size() == 6:
				row = 1.55 + 2.75 * t + 0.30 * wave
			elif g.size() == 4:
				row = (4.30 if top else 1.55) + 0.30 * wave + (0.5 - t) * 0.10
				off = 0.0022 + 0.0012 * sin(PI * t)
			var i: int = g[r][j]
			var x := u * COLS
			var c := mini(int(x), COLS - 1)
			var k := int(row)
			var lo: Array = crown[k]
			var hi: Array = crown[k + 1]
			var n := _n[lo[c]].lerp(_n[lo[c + 1]], x - c).lerp(_n[hi[c]].lerp(_n[hi[c + 1]], x - c), row - k).normalized()
			_p[i] = _p[lo[c]].lerp(_p[lo[c + 1]], x - c).lerp(_p[hi[c]].lerp(_p[hi[c + 1]], x - c), row - k) + n * off
			if g.size() != 4:
				_n[i] = n
