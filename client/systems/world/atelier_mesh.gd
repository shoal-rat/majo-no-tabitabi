extends RefCounted
## Local metre-space shapes for the town and the roadside. Indexed faces
## have hard edges, the curved pieces carry normals at the ring samples.
const U := Vector3.UP
const R := Vector3.RIGHT
const F := Vector3.BACK
const GILT := Color("dfa855")
const CREAM := Color("fff0c8")
const SLATE := Color("35455a")
const IRON := Color("393445")
const OAK := Color("80503b")
const DARK := Color("523645")
const TEAL := Color("216482")
const RED := Color("ac4350")
const CLAYS := [Color("b2664a"), Color("a87552"), Color("93604c"), Color("6d8088"), Color("b98a62")]      # flower pots, one of them glazed
const ROPE := Color("cf9a64")
const LEAF := Color("478755")
const LIME := Color("97bd50")
const STONE := Color("e4cba3")
const MOSS := Color("607743")
const WATER := Color("77ddeb")
const GLASS := Color("ffbf64")
const BASE := 0
const SILK := 1
const LAMP := 2
const SPRAY := 3
const BRASS := 4
const GREEN := 5
const LENS := 6
const TIMBER := 9          # sawn wood, its grain running the long way of every board
const BRUSH := 28          # joinery and pottery under a brush (render/ornament.gdshader)

var _p := PackedVector3Array()
var _n := PackedVector3Array()
var _uvs := PackedVector2Array()
var _colors := PackedColorArray()
var _tri := PackedInt32Array()
var _lamps := PackedVector3Array()
var _sizes := PackedFloat32Array()   # of each lamp: 1 = a hand lantern


func build() -> ArrayMesh:
	return _surface({})


func _surface(levels: Dictionary) -> ArrayMesh:
	if _p.is_empty():
		return null
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _p
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _colors
	a[Mesh.ARRAY_TEX_UV] = _uvs
	a[Mesh.ARRAY_INDEX] = _tri
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], levels)
	if not _lamps.is_empty():
		out.set_meta("lamps", _lamps)      # systems/world/lamps.gd casts their light
		out.set_meta("lamp_sizes", _sizes)
	return out


func point(p: Vector3, n: Vector3, color: Color, kind: int, v: float) -> void:
	_p.append(p)
	_n.append(n)
	_colors.append(color.srgb_to_linear())
	_uvs.append(Vector2(kind, v))


func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, kind := BASE, v0 := 0.0, v1 := 0.0) -> void:
	var n := (b - a).cross(d - a).normalized()
	var i := _p.size()
	point(a, n, col, kind, v0)
	point(b, n, col, kind, v0)
	point(c, n, col, kind, v1)
	point(d, n, col, kind, v1)
	_tri.append_array(PackedInt32Array([i, i + 2, i + 1, i, i + 3, i + 2]))


## A band with a soft transition across its width. AB and CD are the edges.
func gradient(a: Vector3, b: Vector3, c: Vector3, d: Vector3, inner: Color, outer: Color, kind := BASE) -> void:
	var n := (b - a).cross(d - a).normalized()
	var i := _p.size()
	point(a, n, inner, kind, 0.0)
	point(b, n, inner, kind, 0.0)
	point(c, n, outer, kind, 0.0)
	point(d, n, outer, kind, 0.0)
	_tri.append_array(PackedInt32Array([i, i + 2, i + 1, i, i + 3, i + 2]))


func block(p: Vector3, size: Vector3, col: Color, frame := Basis.IDENTITY, kind := BASE, v := 0.0) -> void:
	var basis := frame.scaled_local(size * 0.5)
	var first := _p.size()
	for k in 3:
		var x := basis[(k + 1) % 3]
		var y := basis[(k + 2) % 3]
		var c := p + basis[k]
		face(c - x - y, c + x - y, c + x + y, c - x + y, col, kind, v, v)
		c = p - basis[k]
		face(c + x - y, c - x - y, c - x + y, c + x + y, col, kind, v, v)
	if kind == TIMBER:
		grain(first, p, basis[size.max_axis_index()].normalized())


## Every point of a board from `first` on says where it lies on it: UV.y metres along, alpha half metres across (0.5 its
## middle). Each board begins at another spot of the wood.
func grain(first: int, middle: Vector3, along: Vector3) -> void:
	var own := 40.0 + fposmod(middle.dot(Vector3(7.31, 3.17, 5.13)), 40.0)      # (below 0 is bark: a beam may be 80 m long)
	for i in range(first, _p.size()):
		var at := _p[i] - middle
		var across := along.cross(_n[i])
		if across.length_squared() < 0.05:                       # the sawn end
			across = axis_basis(along).x
		_uvs[i].y = own + at.dot(along)
		_colors[i].a = clampf(0.5 + 0.5 * at.dot(across.normalized()), 0.0, 1.0)


func axis_basis(y: Vector3) -> Basis:
	var x := y.cross(R if absf(y.z) > 0.92 else F).normalized()
	return Basis(x, y, x.cross(y))


func beam(a: Vector3, b: Vector3, width: float, col: Color, kind := BASE, depth := 0.0) -> void:
	var d := b - a
	if d.length_squared() < 0.0000001:
		return
	block((a + b) * 0.5, Vector3(width, d.length() + 0.005, depth if depth > 0.0 else width),
		col, axis_basis(d.normalized()), kind)


func radial(a: float) -> Vector3:
	return Vector3(sin(a), 0.0, cos(a))


## Sweep a profile of (radius, height) pairs. Closed caps use another
## profile segment with a narrow inner radius, avoiding overlapping discs.
func lathe(p: Vector3, profile: PackedVector2Array, col: Color, n := 12, kind := BASE, frame := Basis.IDENTITY, v := 0.0) -> void:
	for j in range(1, profile.size()):
		var start := _p.size()
		var slope := (profile[j] - profile[j - 1]).normalized()
		for i in n:
			var dir := radial(TAU * i / n)
			var normal := frame * (dir * slope.y - U * slope.x)
			for k in [j - 1, j]:
				var q := profile[k]
				point(p + frame * (dir * q.x + U * q.y), normal, col, kind, v)
		for i in n:
			var a := start + 2 * i
			var b := start + 2 * ((i + 1) % n)
			_tri.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))


func bead(p: Vector3, r: float, h: float, col: Color, kind := BASE, v := 0.0) -> void:
	lathe(p, PackedVector2Array([Vector2(0.002, -h), Vector2(r, -h * 0.12), Vector2(r * 0.8, h * 0.5),
		Vector2(0.002, h)]), col, 6, kind, Basis.IDENTITY, v)


## Parallel rings make a continuous curved pipe with no block joints.
func cord(path: PackedVector3Array, radius: float, col: Color, kind := BASE, sides := 5) -> void:
	var last := path.size() - 1
	var x := axis_basis((path[1] - path[0]).normalized()).x
	for j in path.size():
		var tangent := (path[mini(j + 1, last)] - path[maxi(j - 1, 0)]).normalized()
		x = x.slide(tangent).normalized()
		var z := x.cross(tangent)
		var start := _p.size()
		for i in sides:
			var a := TAU * i / sides
			var normal := x * cos(a) + z * sin(a)
			point(path[j] + normal * radius, normal, col, kind, float(j) / last)
			if j:
				var k := start + i
				var b := start + (i + 1) % sides
				_tri.append_array(PackedInt32Array([k - sides, b, k, k - sides, b - sides, b]))


func hoop(p: Vector3, r: float, w: float, col: Color, frame := Basis.IDENTITY, n := 16, kind := BRASS) -> void:
	var path := PackedVector3Array()
	for i in n + 1:
		path.append(p + frame * radial(TAU * i / n) * r)
	cord(path, w, col, kind)


func swag(a: Vector3, b: Vector3, sag: float, w: float, col: Color) -> void:
	var path := PackedVector3Array()
	for j in 11:
		var t := j * 0.1
		path.append(a.lerp(b, t) - U * (4.0 * sag * t * (1.0 - t)))
	cord(path, w, col)


func lamp(p: Vector3, s: float) -> void:
	_lamps.append(p)
	_sizes.append(s)
	lathe(p, PackedVector2Array([Vector2(0.10, -0.17) * s, Vector2(0.15, 0.12) * s, Vector2(0.09, 0.17) * s]),
		GLASS, 6, LAMP)
	lathe(p, PackedVector2Array([Vector2(0.20, 0.14) * s, Vector2(0.19, 0.18) * s, Vector2(0.025, 0.30) * s]),
		SLATE, 6)
	for i in 6:
		var d := radial(i * TAU / 6)
		beam(p + (d * 0.104 - U * 0.18) * s, p + (d * 0.155 + U * 0.15) * s, 0.018 * s, IRON)
	bead(p - U * 0.18 * s, 0.14 * s, 0.092 * s, GILT, BRASS)


func leaf(p: Vector3, d: Vector3, width: float, col: Color, facing := F) -> void:
	var across := d.cross(facing).normalized()
	if across.length_squared() < 1e-8:
		across = d.cross(U if absf(d.normalized().y) < 0.95 else R).normalized()
	var n := across.cross(d).normalized()
	var x := across * width
	var ridge := n * width * 0.32
	# Share the midrib and shade each hem separately. The margin turns
	# back at the shoulder to keep the outline rounded along the street.
	var i := _p.size()
	point(p, n, col.darkened(0.24), GREEN, 0.0)
	point(p + d * 0.46 + ridge, n, col.lightened(0.06), GREEN, 0.42)
	point(p + d - ridge * 0.28, n, col.lightened(0.17), GREEN, 0.82)
	for s in [-1.0, 1.0]:
		var j := _p.size()
		var side: Vector3 = x * s
		var norm := (n + across * float(s) * 0.58).normalized()
		point(p + d * 0.33 + side, norm, col.darkened(0.08), GREEN, 0.29)
		point(p + d * 0.71 + side * 0.79 + ridge * 0.41, norm, col, GREEN, 0.64)
		if s < 0.0:
			_tri.append_array(PackedInt32Array([i,j,i+1, i+1,j,j+1, i+1,j+1,i+2]))
		else:
			_tri.append_array(PackedInt32Array([i,i+1,j, i+1,j+1,j, i+1,i+2,j+1]))


## A pot's or a bed's planting, s its size: a dome of leaves and flowers of one size, more of them the larger it is. A
## vase's bunch (s about 0.55) stands close, a quarter of s to each side.
func flowers(p: Vector3, s: float, seed: int, tint: Color) -> void:
	var wide := lerpf(0.5, 1.0, smoothstep(0.55, 1.0, s))
	for j in 7 + int(4.0 * s):
		var d := radial(2.4 * j + seed)
		var k := fposmod(j * 0.618 + seed * 0.37, 1.0)
		leaf(p + d * 0.04 * s * wide, (d * lerpf(0.09, 0.26, k) * wide + U * lerpf(0.35, 0.15, k)) * s, minf(0.088 * s, 0.12),
			LIME if j % 4 == 0 else (MOSS if j % 4 == 2 else LEAF), d)
	var heads := 4 + int(4.0 * s)
	for j in heads:
		var k := sqrt((j + 0.5) / heads)
		var d := radial(2.4 * j + seed + 0.9)
		var c := p + (d * 0.23 * k * wide + U * (0.43 - 0.17 * k * k + 0.03 * sin(seed + 51.0 * j))) * s
		var tone: Color = tint if j % 3 else (tint.lerp(CREAM, 0.55) if j % 2 else tint.darkened(0.14))
		blossom(c, (U * 0.75 + d * k).normalized(), minf(0.080, 0.1 * s) * (1.0 + 0.2 * sin(j * 2.1 + seed)), tone, j + seed)
		face(c - d * 0.006 - U * 0.14, c + d * 0.006 - U * 0.14, c + d * 0.006, c - d * 0.006, LEAF, GREEN, 0.1, 0.29)


## One flower, r across a petal: six petals, each folded along its middle, round a pollen dome.
func blossom(c: Vector3, axis: Vector3, r: float, col: Color, seed: int) -> void:
	var frame := axis_basis(axis)
	for i in 6:
		var l := frame * radial(i * TAU / 6.0 + seed)
		var side := axis.cross(l) * r * 0.36
		var lift := axis * r * (0.40 + 0.16 * sin(i * 3.7 + seed))
		var k := _p.size()
		point(c, axis, col.darkened(0.26), GREEN, 0.40)
		point(c + l * r * 0.62 + side + lift * 0.45, (axis + side.normalized() * 0.5).normalized(), col, GREEN, 0.45)
		point(c + l * r + lift, (axis + l * 0.6).normalized(), col.lightened(0.14), GREEN, 0.5)
		point(c + l * r * 0.62 - side + lift * 0.45, (axis - side.normalized() * 0.5).normalized(), col.darkened(0.07), GREEN, 0.45)
		_tri.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))
	var mid := _p.size()
	point(c + axis * r * 0.36, axis, GILT.lightened(0.24), GREEN, 0.49)
	for i in 5:
		var dir := frame * radial(i * TAU / 5.0)
		point(c + (axis * 0.10 + dir * 0.27) * r, dir, GILT.darkened(0.12), GREEN, 0.40)
		_tri.append_array(PackedInt32Array([mid, mid + 1 + (i + 1) % 5, mid + 1 + i]))


func ivy(p: Vector3, length: float, seed: int, out := F) -> void:
	var r := U.cross(out)
	var n := maxi(5, int(length * 6.5))
	var path := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / n
		var q := p + r * (0.12 * sin(t * 7.0 + seed)) + out * 0.044 - U * length * t
		path.append(q)
		var d := r * (0.19 if i % 2 else -0.19) - U * 0.21 + out * 0.115
		leaf(q, d * (1.4 - 0.63 * t), 0.125 - t * 0.028, MOSS if i % 3 else LEAF, out)
		if i % 3 == 1:
			var branch := q + r * (0.074 if i % 2 else -0.074) + out * 0.044
			leaf(branch, d * 0.69 + r * 0.14, 0.068, LIME, out)
		if (i + seed) % 4 == 0:
			bead(q + out * 0.11, 0.057, 0.084, Color("b18bd8"))
	cord(path, 0.019, MOSS, BASE, 4)


## Cut the swallow-tail into the mesh. The hem and woven borders share
## vertices along every pleat, including the free end's wind coefficient.
func banner(p: Vector3, w: float, h: float, cloth: Color, yaw := 0.0) -> void:
	var r := radial(yaw + PI * 0.5)
	var f := radial(yaw)
	var rod := r * (w * 0.61)
	beam(p - rod, p + rod, w * 0.042, IRON)
	for s in [-1.0, 1.0]:
		bead(p + rod * s, w * 0.055, w * 0.068, GILT, BRASS)
	var us := [0.0, 0.038, 0.060, 0.17, 0.30, 0.43, 0.50, 0.57, 0.70, 0.83, 0.94, 0.962, 1.0]
	var vs := [0.0, 0.052, 0.066, 0.26, 0.47, 0.66, 0.84, 0.922, 0.946, 1.0]
	for k in range(1, vs.size()):
		var low: float = vs[k - 1]
		var high: float = vs[k]
		var prev := Vector3.ZERO
		var prev_end := Vector3.ZERO
		for i in us.size():
			var u: float = us[i]
			var scallop := (0.50 - absf(u - 0.5)) * 0.32
			var x := p + r * w * (u - 0.5) + f * (w * (0.034 * sin(u * TAU * 3.0) + 0.065))
			var a := x - U * h * (low - scallop * pow(low, 4))
			var b := x - U * h * (high - scallop * pow(high, 4))
			if i:
				var col := GILT if i in [2, 11] or k in [2, 8] else cloth
				var sway := minf(0.28, 0.23 * w)
				face(prev, a, b, prev_end, col, SILK, low * sway, high * sway)
			prev = a
			prev_end = b
	var c := p - U * h * 0.37 + f * w * 0.112
	for k in 8:                                          # the star, each point of it swaying with the cloth behind
		var a := k * PI / 4.0
		var x := (r * cos(a) + U * sin(a)) * w
		var y := (U * cos(a) - r * sin(a)) * w
		var d := 0.35 if not k % 2 else 0.20
		var i := _p.size()
		for q: Vector3 in [c, c + x * 0.092 - y * 0.058, c + x * d, c + x * 0.092 + y * 0.058]:
			point(q, f, CREAM if k % 2 else GILT, SILK, minf(0.28, 0.23 * w) * (p.y - q.y) / h)
		_tri.append_array(PackedInt32Array([i, i + 2, i + 1, i, i + 3, i + 2]))


func pot(p: Vector3, s: float, seed: int, tint: Color) -> void:
	lathe(p, PackedVector2Array([Vector2(0.15, 0) * s, Vector2(0.245, 0.26) * s, Vector2(0.215, 0.35) * s,
		Vector2(0.25, 0.36) * s, Vector2(0.25, 0.4) * s, Vector2(0.005, 0.39) * s]), CLAYS[absi(seed * 7 + int(p.x * 3.0)) % 5], 9, BRUSH)
	hoop(p + U * (0.33 * s), 0.23 * s, 0.018 * s, CREAM, Basis.IDENTITY, 9, BASE)
	flowers(p + U * (0.38 * s), s * 1.12, seed, tint)


## Narrow window gardens beside the lane, and small striped canvas shades
## over a subset of shopfronts. Build one local mesh per pattern.
func window_piece(awning: bool) -> ArrayMesh:
	if awning:
		for i in 9:
			var a := Vector3((i - 4.5) * 0.156, 0.546, 0.13)
			var b := a + R * 0.156
			var prev := a
			var col := RED if i % 2 else CREAM
			for j in 5:
				var t := (j + 1) * 0.2
				var q := a + F * (0.71 * t) - U * (0.266 * t * t)
				face(prev, prev + (b - a), q + (b - a), q, col)
				face(prev + (b - a), prev, q, q + (b - a), col.darkened(0.22))       # from the street one looks up at it
				prev = q
			face(prev, prev + R * 0.156, prev + R * 0.15 - U * 0.068, prev + R * 0.006 - U * 0.068, col)
			face(prev + R * 0.006 - U * 0.068, prev + R * 0.15 - U * 0.068, prev + R * 0.11 - U * 0.097, prev + R * 0.046 - U * 0.097, col)
		for s in [-1, 1]:
			beam(Vector3(s * 0.58, 0.08, 0.06), Vector3(s * 0.58, 0.272, 0.8), 0.032, OAK)
			bead(Vector3(s * 0.58, 0.237, 0.79), 0.044, 0.051, GILT, BRASS)
	else:
		var q := Vector3(0, -0.558, 0.231)
		block(q, Vector3(0.94, 0.143, 0.224), TEAL)
		for h in [-0.054, 0.067]:
			block(q + U * h + F * 0.111, Vector3(0.966, 0.021, 0.031), GILT)
		for i in 4:
			var c := q + R * (i * 0.216 - 0.324) + U * 0.066
			for j in 5:
				var d := radial(j * 2.39 + i)
				leaf(c, d * 0.135 + U * 0.11, 0.067, LIME if j % 2 else LEAF, d)
			for j in 3:
				var d := radial(j * 2.08 + i)
				bead(c + d * 0.061 + U * (0.087 + 0.021 * sin(i + j * 3)), 0.052, 0.047,
					CREAM if not j else Color("f36677"))
		for s in [-1, 1]:
			beam(q + R * s * 0.32 - F * 0.181 - U * 0.21, q + R * s * 0.32 + F * 0.068 - U * 0.07, 0.05, IRON)
	return build()
