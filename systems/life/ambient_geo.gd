extends RefCounted
## Small flat-shaded mesh builder for the City of Magic's ambient props (port of the parts of web
## src/world/builders/city-geo.js GeoBuilder that city-ambient.js uses: colour, tri, box, lathe, tube, append).
## Triangles are written in the web's counter-clockwise order and flipped once in mesh() (Godot's front faces are
## clockwise). Colours are linear rgb (the web's THREE.Color values), read by the shaders as COLOR.

var p := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var col := Color(1, 1, 1)


## Linear colour of a web hex (THREE.Color(hex) under colour management).
static func hex(h: int) -> Color:
	return Color8((h >> 16) & 255, (h >> 8) & 255, h & 255).srgb_to_linear()


## Current vertex colour for the following triangles.
func colour(k: Color) -> void:
	col = k


func _v(a: Vector3, nn: Vector3) -> void:
	p.append(a)
	n.append(nn)
	c.append(col)


## Flat triangle, wound so its normal points along `out` (when not zero).
func tri(a: Vector3, b: Vector3, cc: Vector3, out := Vector3.ZERO) -> void:
	var nn := (b - a).cross(cc - a)
	if out != Vector3.ZERO and nn.dot(out) < 0.0:
		var t := b
		b = cc
		cc = t
		nn = -nn
	nn = nn.normalized()
	_v(a, nn)
	_v(b, nn)
	_v(cc, nn)


## Smooth quad a-b-c-d (counter-clockwise seen from outside) with per-corner normals.
func squad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
	_v(a, na)
	_v(b, nb)
	_v(cc, nc)
	_v(a, na)
	_v(cc, nc)
	_v(d, nd)


## Axis-aligned box from min to max corner (all six faces).
func box(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float) -> void:
	var cs := [Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0),
		Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)]
	for f in [[1, 2, 6, 5, Vector3.RIGHT], [4, 7, 3, 0, Vector3.LEFT], [3, 7, 6, 2, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN],
			[4, 5, 6, 7, Vector3.BACK], [0, 3, 2, 1, Vector3.FORWARD]]:
		tri(cs[f[0]], cs[f[1]], cs[f[2]], f[4])
		tri(cs[f[0]], cs[f[2]], cs[f[3]], f[4])


## Surface of revolution round +y: profile = [[r, y], …] bottom to top, seg sides (web lathe without caps).
func lathe(profile: Array, seg: int) -> void:
	var m := profile.size()
	var nrm: Array = []
	for i in m:
		var a: Array = profile[maxi(0, i - 1)]
		var b: Array = profile[mini(m - 1, i + 1)]
		var dr: float = b[0] - a[0]
		var dy: float = b[1] - a[1]
		var l := sqrt(dr * dr + dy * dy)
		if l == 0.0:
			l = 1.0
		nrm.append(Vector2(dy / l, -dr / l))
	for s in seg:
		var t0 := float(s) / seg * TAU
		var t1 := float(s + 1) / seg * TAU
		var c0 := cos(t0)
		var s0 := sin(t0)
		var c1 := cos(t1)
		var s1 := sin(t1)
		for i in m - 1:
			var r0: float = profile[i][0]
			var y0: float = profile[i][1]
			var r1: float = profile[i + 1][0]
			var y1: float = profile[i + 1][1]
			if r0 < 1e-4 and r1 < 1e-4:
				continue
			var n0: Vector2 = nrm[i]
			var n1: Vector2 = nrm[i + 1]
			squad(Vector3(r0 * s0, y0, r0 * c0), Vector3(r0 * s1, y0, r0 * c1), Vector3(r1 * s1, y1, r1 * c1), Vector3(r1 * s0, y1, r1 * c0),
				Vector3(n0.x * s0, n0.y, n0.x * c0), Vector3(n0.x * s1, n0.y, n0.x * c1), Vector3(n1.x * s1, n1.y, n1.x * c1), Vector3(n1.x * s0, n1.y, n1.x * c0))


## Round tube of radius r (seg sides) along pts.
func tube(pts: Array, r: float, seg: int) -> void:
	var m := pts.size()
	var rings: Array = []
	for i in m:
		var a: Vector3 = pts[maxi(0, i - 1)]
		var b: Vector3 = pts[mini(m - 1, i + 1)]
		var t := (b - a).normalized()
		var u := (Vector3(1, 0, 0) if absf(t.y) > 0.95 else Vector3.UP).cross(t).normalized()
		var w := t.cross(u)
		var ring: Array = []
		for s in seg:
			var q := float(s) / seg * TAU
			var nn := u * cos(q) + w * sin(q)
			ring.append([pts[i] + nn * r, nn])
		rings.append(ring)
	for i in m - 1:
		for s in seg:
			var j := (s + 1) % seg
			var A: Array = rings[i][s]
			var B: Array = rings[i][j]
			var C: Array = rings[i + 1][j]
			var D: Array = rings[i + 1][s]
			squad(A[0], B[0], C[0], D[0], A[1], B[1], C[1], D[1])


## Append another (plain) builder's triangles through transform xf, in this builder's current colour (web append of
## a colourless GeoBuilder).
func append(o, xf: Transform3D) -> void:
	var nb := xf.basis.inverse().transposed()
	for i in o.p.size():
		p.append(xf * o.p[i])
		n.append((nb * o.n[i]).normalized())
		c.append(col)


func tris() -> int:
	return p.size() / 3


## The ArrayMesh (VERTEX, NORMAL, COLOR), triangles flipped to Godot's clockwise front faces.
func mesh() -> ArrayMesh:
	var pp := PackedVector3Array()
	var nn := PackedVector3Array()
	var cc := PackedColorArray()
	pp.resize(p.size())
	nn.resize(p.size())
	cc.resize(p.size())
	for i in range(0, p.size(), 3):
		for k in 3:
			var src: int = i + (0 if k == 0 else 3 - k)   # a, c, b
			pp[i + k] = p[src]
			nn[i + k] = n[src]
			cc[i + k] = c[src]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pp
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = cc
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am
