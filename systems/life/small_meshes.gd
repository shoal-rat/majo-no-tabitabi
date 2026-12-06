extends RefCounted
## small life — the instanced bodies (port of web src/world/life/meshes.js). Each body is ONE MultiMesh (one draw, no
## shadow), its motion done in the vertex shader from per-instance data written by small.gd:
##   bird   (lit look)   songbirds, swallows, crows, geese, gulls, eagles, cranes, bats, finches, starlings
##   insect (lit look)   butterflies, moths, glow-moths, dragonflies, bees — wing shapes cut in the fragment
##   frog   (lit look)   river-bank frogs + the leaping fish (web body `leaper`, merged here so the draws stay ≤ 5:
##                       the frog parts or the leaper parts collapse per instance)
##   fish   (unlit)      fish shadows by day, light-fish (HDR) — after the water
##   jelly  (unlit add)  lantern-jellies
## Vertex layout (every body): VERTEX, NORMAL, UV (web aUV), CUSTOM0 = (toward colour B, painted shade, warm accent,
## part id) — the web `color` attribute + `aPart`. No vertex COLOR, so the shader's COLOR is the instance colour.
## Per-instance layout (MultiMesh TRANSFORM_3D + colours + custom data, 20 floats): see each shader's header.
## Geometry is built in three.js order (CCW) with three-compatible primitives, then wound for Godot (CW front).

const SHADERS := {
	"bird": preload("res://systems/life/small_bird.gdshader"),
	"insect": preload("res://systems/life/small_insect.gdshader"),
	"frog": preload("res://systems/life/small_frog.gdshader"),
	"fish": preload("res://systems/life/small_fish.gdshader"),
	"jelly": preload("res://systems/life/small_jelly.gdshader"),
}
const FMT := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT


## Triangle soup in three's winding (non-indexed): positions, normals, uvs.
class Geo:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
		p.append(a); p.append(b); p.append(c)
		n.append(na); n.append(nb); n.append(nc)
		uv.append(ua); uv.append(ub); uv.append(uc)

	## indexed arrays → triangles
	func add_indexed(P: PackedVector3Array, N: PackedVector3Array, UV: PackedVector2Array, I: PackedInt32Array) -> void:
		for k in range(0, I.size(), 3):
			var a := I[k]
			var b := I[k + 1]
			var c := I[k + 2]
			tri(P[a], P[b], P[c], N[a], N[b], N[c], UV[a], UV[b], UV[c])

	func apply(xf: Transform3D) -> Geo:
		var nb := xf.basis.inverse().transposed()
		for i in p.size():
			p[i] = xf * p[i]
			n[i] = (nb * n[i]).normalized()
		return self

	## mirror across x, keeping the winding (web mirrorX + flip)
	func mirror_x() -> Geo:
		var g := Geo.new()
		g.p = p.duplicate()
		g.n = n.duplicate()
		g.uv = uv.duplicate()
		for i in g.p.size():
			g.p[i].x = -g.p[i].x
			g.n[i].x = -g.n[i].x
		g.swap_winding()
		return g

	func swap_winding() -> void:
		for i in range(0, p.size(), 3):
			var t := p[i + 1]; p[i + 1] = p[i + 2]; p[i + 2] = t
			var m := n[i + 1]; n[i + 1] = n[i + 2]; n[i + 2] = m
			var u := uv[i + 1]; uv[i + 1] = uv[i + 2]; uv[i + 2] = u


# ---- three.js-compatible primitives ---------------------------------------------------------------------------------
static func sphere(r: float, ws: int, hs: int) -> Geo:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var UV := PackedVector2Array()
	var I := PackedInt32Array()
	var grid := []
	for iy in hs + 1:
		var row := []
		var v := float(iy) / hs
		for ix in ws + 1:
			var u := float(ix) / ws
			var q := Vector3(-r * cos(u * TAU) * sin(v * PI), r * cos(v * PI), r * sin(u * TAU) * sin(v * PI))
			P.append(q)
			N.append(q.normalized() if q.length() > 0.0 else Vector3.UP)
			UV.append(Vector2(u, 1.0 - v))
			row.append(P.size() - 1)
		grid.append(row)
	for iy in hs:
		for ix in ws:
			var a: int = grid[iy][ix + 1]
			var b: int = grid[iy][ix]
			var c: int = grid[iy + 1][ix]
			var d: int = grid[iy + 1][ix + 1]
			if iy != 0:
				I.append_array([a, b, d])
			if iy != hs - 1:
				I.append_array([b, c, d])
	var g := Geo.new()
	g.add_indexed(P, N, UV, I)
	return g


## three CylinderGeometry(radiusTop, radiusBottom, height, radialSegments, heightSegments), capped
static func cylinder(rt: float, rb: float, h: float, rs: int, hsg := 1) -> Geo:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var UV := PackedVector2Array()
	var I := PackedInt32Array()
	var half := h * 0.5
	var slope := (rb - rt) / h
	var idx := []
	for y in hsg + 1:
		var row := []
		var v := float(y) / hsg
		var rad := v * (rb - rt) + rt
		for x in rs + 1:
			var u := float(x) / rs
			var th := u * TAU
			P.append(Vector3(rad * sin(th), -v * h + half, rad * cos(th)))
			N.append(Vector3(sin(th), slope, cos(th)).normalized())
			UV.append(Vector2(u, 1.0 - v))
			row.append(P.size() - 1)
		idx.append(row)
	for x in rs:
		for y in hsg:
			var a: int = idx[y][x]
			var b: int = idx[y + 1][x]
			var c: int = idx[y + 1][x + 1]
			var d: int = idx[y][x + 1]
			I.append_array([a, b, d, b, c, d])
	for top in [true, false]:
		var rad := rt if top else rb
		if rad <= 0.0:
			continue
		var sg := 1.0 if top else -1.0
		var c0 := P.size()
		for x in rs:
			P.append(Vector3(0.0, half * sg, 0.0)); N.append(Vector3(0.0, sg, 0.0)); UV.append(Vector2(0.5, 0.5))
		var e0 := P.size()
		for x in rs + 1:
			var th := float(x) / rs * TAU
			P.append(Vector3(rad * sin(th), half * sg, rad * cos(th))); N.append(Vector3(0.0, sg, 0.0))
			UV.append(Vector2(cos(th) * 0.5 + 0.5, sin(th) * 0.5 * sg + 0.5))
		for x in rs:
			var c := c0 + x
			var i := e0 + x
			if top:
				I.append_array([i, i + 1, c])
			else:
				I.append_array([i + 1, i, c])
	var g := Geo.new()
	g.add_indexed(P, N, UV, I)
	return g


static func cone(r: float, h: float, rs: int, hsg := 1) -> Geo:
	return cylinder(0.0, r, h, rs, hsg)


## three LatheGeometry(points, segments) around y (normals as three's profile normals)
static func lathe(pts: Array, segs: int) -> Geo:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var UV := PackedVector2Array()
	var I := PackedInt32Array()
	var nrm: Array[Vector2] = []
	var prev := Vector2.ZERO
	var cur := Vector2.ZERO
	for j in pts.size():
		if j == 0:
			var d0: Vector2 = pts[1] - pts[0]
			prev = Vector2(d0.y, -d0.x)
			nrm.append(prev.normalized())
		elif j == pts.size() - 1:
			nrm.append(cur.normalized())
		else:
			var d: Vector2 = pts[j + 1] - pts[j]
			cur = Vector2(d.y, -d.x)
			nrm.append((cur + prev).normalized())
			prev = cur
	for i in segs + 1:
		var phi := float(i) / segs * TAU
		var s := sin(phi)
		var c := cos(phi)
		for j in pts.size():
			var q: Vector2 = pts[j]
			P.append(Vector3(q.x * s, q.y, q.x * c))
			N.append(Vector3(nrm[j].x * s, nrm[j].y, nrm[j].x * c))
			UV.append(Vector2(float(i) / segs, float(j) / (pts.size() - 1)))
	for i in segs:
		for j in pts.size() - 1:
			var base := j + i * pts.size()
			var a := base
			var b := base + pts.size()
			var c := base + pts.size() + 1
			var d := base + 1
			I.append_array([a, b, d, c, d, b])
	var g := Geo.new()
	g.add_indexed(P, N, UV, I)
	return g


## three PlaneGeometry(w, h, ws, hs): XY plane facing +z
static func plane(w: float, h: float, ws: int, hs: int) -> Geo:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var UV := PackedVector2Array()
	var I := PackedInt32Array()
	for iy in hs + 1:
		var y := iy * h / hs - h * 0.5
		for ix in ws + 1:
			P.append(Vector3(ix * w / ws - w * 0.5, -y, 0.0)); N.append(Vector3(0, 0, 1))
			UV.append(Vector2(float(ix) / ws, 1.0 - float(iy) / hs))
	for iy in hs:
		for ix in ws:
			var a := ix + (ws + 1) * iy
			var b := ix + (ws + 1) * (iy + 1)
			var c := (ix + 1) + (ws + 1) * (iy + 1)
			var d := (ix + 1) + (ws + 1) * iy
			I.append_array([a, b, d, b, c, d])
	var g := Geo.new()
	g.add_indexed(P, N, UV, I)
	return g


## a flat wing / fin surface from span stations [s, zLead, zTrail] in the XZ plane (y = y0), side +x (web wingGeo)
static func wing(st: Array, x0: float, y0: float) -> Geo:
	var g := Geo.new()
	var s_max: float = st[st.size() - 1][0]
	for i in st.size() - 1:
		var s0: float = st[i][0]
		var s1: float = st[i + 1][0]
		var a := Vector3(x0 + s0, y0, st[i][1])
		var b := Vector3(x0 + s0, y0, st[i][2])
		var c := Vector3(x0 + s1, y0, st[i + 1][1])
		var d := Vector3(x0 + s1, y0, st[i + 1][2])
		var u0 := s0 / s_max
		var u1 := s1 / s_max
		g.tri(a, b, c, Vector3.UP, Vector3.UP, Vector3.UP, Vector2(u0, 1), Vector2(u0, 0), Vector2(u1, 1))
		g.tri(c, b, d, Vector3.UP, Vector3.UP, Vector3.UP, Vector2(u1, 1), Vector2(u0, 0), Vector2(u1, 0))
	return g


## one feather: a flat tapered blade from root to tip in the y = y0 plane (web featherGeo)
static func feather(root: Vector2, tip: Vector2, w0: float, y0: float, segs := 3) -> Geo:
	var g := Geo.new()
	var dx := tip.x - root.x
	var dz := tip.y - root.y
	var L := sqrt(dx * dx + dz * dz)
	var nx := -dz / L
	var nz := dx / L
	var at := func(t: float, side: float) -> Vector3:
		var w := w0 * (1.0 - pow(t, 1.6)) * 0.5 * side
		return Vector3(root.x + dx * t + nx * w, y0 + 0.004 * t, root.y + dz * t + nz * w)
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var a: Vector3 = at.call(t0, 1.0)
		var b: Vector3 = at.call(t0, -1.0)
		var c: Vector3 = at.call(t1, 1.0)
		var d: Vector3 = at.call(t1, -1.0)
		g.tri(a, b, c, Vector3.UP, Vector3.UP, Vector3.UP, Vector2(t0, 1), Vector2(t0, 0), Vector2(t1, 1))
		g.tri(c, b, d, Vector3.UP, Vector3.UP, Vector3.UP, Vector2(t1, 1), Vector2(t0, 0), Vector2(t1, 0))
	return g


static func _sm(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func M(x := 0.0, y := 0.0, z := 0.0, sx := 1.0, sy := 1.0, sz := 1.0, rx := 0.0, ry := 0.0, rz := 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(rx, ry, rz), EULER_ORDER_XYZ) * Basis.from_scale(Vector3(sx, sy, sz)), Vector3(x, y, z))


## parts [{geo, m?, part, col: Vector3 | Callable(Vector3) -> Vector3}] → ArrayMesh (Godot winding)
static func build(parts: Array, body_uv := false) -> ArrayMesh:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var UV := PackedVector2Array()
	var C := PackedFloat32Array()
	for pt in parts:
		var g: Geo = pt.geo
		if pt.has("m"):
			g.apply(pt.m)
		var col = pt.col
		for i in g.p.size():
			var q := g.p[i]
			var c: Vector3 = col.call(q) if col is Callable else col
			C.append_array([c.x, c.y, c.z, float(pt.part)])
			P.append(q)
			N.append(g.n[i])
			# insect body: uv.y along the length for the bee stripes
			UV.append(Vector2(0.0, (q.z + 0.42) / 0.84) if body_uv and pt.part == 0 else g.uv[i])
	for i in range(0, P.size(), 3):   # three's CCW front → Godot's CW front
		var t := P[i + 1]; P[i + 1] = P[i + 2]; P[i + 2] = t
		var m := N[i + 1]; N[i + 1] = N[i + 2]; N[i + 2] = m
		var u := UV[i + 1]; UV[i + 1] = UV[i + 2]; UV[i + 2] = u
		for k in 4:
			var o := (i + 1) * 4 + k
			var s := C[o]; C[o] = C[o + 4]; C[o + 4] = s
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_TEX_UV] = UV
	arr[Mesh.ARRAY_CUSTOM0] = C
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, FMT)
	return mesh


# ---- bird -----------------------------------------------------------------------------------------------------------
## the sculpted songbird body: a lathe along z, deeper below (the breast); tips welded, smooth normals (web birdBody)
static func bird_body(lo: bool) -> Geo:
	var st := [[0.36, 0.0], [0.33, 0.06], [0.26, 0.1], [0.16, 0.128], [0.04, 0.135], [-0.08, 0.118], [-0.18, 0.09], [-0.26, 0.06], [-0.31, 0.04], [-0.34, 0.0]]
	var NS := 8 if lo else 12
	var P := PackedVector3Array()
	var weld := {}
	var ids := PackedInt32Array()
	for i in st.size():
		for k in NS:
			var z: float = st[i][0]
			var r: float = st[i][1]
			var a := float(k) / NS * TAU
			var c := cos(a)
			var s := sin(a)
			var down := (1.12 - 0.15 * (1.0 if z < -0.1 else 0.0)) if s < 0.0 else 0.9
			var q := Vector3(c * r * 0.92, s * r * down + (-0.012 if z > 0.1 else 0.0) + (0.02 if z < -0.2 else 0.0), z)
			var key := "%.4f,%.4f,%.4f" % [q.x, q.y, q.z]
			if not weld.has(key):
				weld[key] = P.size()
				P.append(q)
			ids.append(weld[key])
	var I := PackedInt32Array()
	for i in st.size() - 1:
		for k in NS:
			var a := ids[i * NS + k]
			var b := ids[(i + 1) * NS + k]
			var c := ids[i * NS + (k + 1) % NS]
			var d := ids[(i + 1) * NS + (k + 1) % NS]
			I.append_array([a, b, c, c, b, d])
	var N := PackedVector3Array()
	N.resize(P.size())
	for k in range(0, I.size(), 3):
		var fn := (P[I[k + 2]] - P[I[k + 1]]).cross(P[I[k]] - P[I[k + 1]])   # three computeVertexNormals: (c - b) × (a - b)
		for j in 3:
			N[I[k + j]] += fn
	for i in N.size():
		N[i] = N[i].normalized() if N[i].length() > 0.0 else Vector3.UP
	var UV := PackedVector2Array()
	UV.resize(P.size())
	var g := Geo.new()
	g.add_indexed(P, N, UV, I)
	return g


static func bird_mesh(lo := false) -> ArrayMesh:
	var parts := []
	parts.append({"geo": bird_body(lo), "part": 0, "col": func(q: Vector3) -> Vector3: return Vector3(0.15 * _sm(0.0, 0.1, q.y) + 0.1 * _sm(-0.15, -0.3, q.z), 0.76 + 0.24 * _sm(-0.12, 0.1, q.y), 0.5 * _sm(0.0, -0.1, q.y) * _sm(-0.25, 0.0, q.z))})
	parts.append({"geo": sphere(1.0, 8 if lo else 12, 6 if lo else 9), "m": M(0, 0.1, 0.36, 0.1, 0.098, 0.105), "part": 3, "col": func(q: Vector3) -> Vector3: return Vector3(0.0, 0.88 + 0.12 * _sm(0.04, 0.17, q.y), 0.3 * _sm(0.08, 0.02, q.y))})
	# beak: upper and lower mandible
	parts.append({"geo": cone(0.034, 0.12, 5 if lo else 7), "m": M(0, 0.085, 0.49, 1, 0.8, 1, PI / 2), "part": 3, "col": Vector3(0, 1, 1)})
	parts.append({"geo": cone(0.024, 0.08, 5), "m": M(0, 0.066, 0.47, 1, 0.7, 1, PI / 2 + 0.25), "part": 3, "col": Vector3(0, 0.85, 1)})
	for s in [1.0, -1.0]:
		parts.append({"geo": sphere(0.03, 6, 5), "m": M(s * 0.07, 0.125, 0.41, 0.5, 1, 1), "part": 3, "col": Vector3(0, 1, 0.55)})
		parts.append({"geo": sphere(0.022, 6, 5), "m": M(s * 0.082, 0.126, 0.413), "part": 3, "col": Vector3(0, 0.06, 0)})
	# tail: a fan of feathers, the middle ones longest
	var NT := 5 if lo else 7
	for i in NT:
		var f := (i - (NT - 1) / 2.0) / ((NT - 1) / 2.0)
		var a := f * 0.62
		var len := 0.2 - absf(f) * 0.04
		parts.append({"geo": feather(Vector2.ZERO, Vector2(sin(a) * len, -cos(a) * len), 0.065, 0.0, 2),
			"m": M(0, 0.03 + absf(f) * 0.004, -0.28, 1, 1, 1, 0.12), "part": 0, "col": func(q: Vector3) -> Vector3: return Vector3(0.85, 0.78 + 0.1 * _sm(-0.5, -0.36, q.z), 0.0)})
	# wings: the arm (coverts) as one panel, secondaries along its trailing edge, the hand split into primaries
	var wcol := func(q: Vector3) -> Vector3:
		var s := absf(q.x)
		return Vector3(0.55 + 0.45 * _sm(0.1, 0.6, s), 1.0 - 0.3 * _sm(0.45, 0.95, s), 0.0)
	var wing_parts: Array[Geo] = []
	wing_parts.append(wing([[0, 0.14, -0.15], [0.16, 0.14, -0.2], [0.32, 0.11, -0.22], [0.44, 0.07, -0.2]], 0.06, 0.04))
	for i in (3 if lo else 5):
		var s0 := 0.03 + i * (0.13 if lo else 0.08)
		var zt := -0.2 - 0.02 * sin(i)
		wing_parts.append(feather(Vector2(0.06 + s0 + 0.03, zt + 0.03), Vector2(0.06 + s0 + 0.02, zt - 0.07), 0.075, 0.039, 1))
	var NP := 3 if lo else 5
	for i in NP:
		var f := float(i) / (NP - 1)
		var root := Vector2(0.06 + 0.42 + 0.02 * f, 0.07 - 0.1 * f)
		var tip := Vector2(0.06 + 0.98 - 0.16 * (1.0 - f) - 0.05 * f, 0.06 - 0.3 * f - 0.02)
		wing_parts.append(feather(root, tip, 0.085 - 0.012 * f, 0.039 - 0.004 * f, 3))
	for g in wing_parts:
		parts.append({"geo": g, "part": 1, "col": wcol})
		parts.append({"geo": g.mirror_x(), "part": 2, "col": wcol})
	# legs (unit long, scaled by the leg length) and neck (unit tall, scaled by the neck length)
	for s in [1.0, -1.0]:
		parts.append({"geo": cylinder(0.014, 0.012, 1.0, 4, 1), "m": M(s * 0.045, -0.58, 0.02), "part": 4, "col": Vector3(0, 0.9, 1)})
	parts.append({"geo": cylinder(0.045, 0.06, 1.0, 6, 4), "m": M(0, 0.5, 0.27), "part": 5, "col": Vector3(0, 0.92, 0.1)})
	return build(parts)


# ---- insect ---------------------------------------------------------------------------------------------------------
## unit: wing span ±1. parts: 0 body, 1 fore-L, 2 fore-R, 3 hind-L, 4 hind-R
static func insect_mesh() -> ArrayMesh:
	var parts := []
	parts.append({"geo": sphere(1.0, 8, 6), "m": M(0, 0, 0, 0.06, 0.06, 0.42), "part": 0, "col": func(q: Vector3) -> Vector3: return Vector3(0.0, 0.8 + 0.2 * _sm(-0.05, 0.05, q.y), 0.0)})
	parts.append({"geo": sphere(0.075, 6, 5), "m": M(0, 0.01, 0.42), "part": 0, "col": Vector3(0, 0.7, 0)})
	var fore := wing([[0, 0.55, -0.05], [0.5, 0.6, -0.08], [1.0, 0.62, -0.06]], 0.02, 0.0)
	var hind := wing([[0, 0.02, -0.55], [0.4, 0.0, -0.6], [0.8, -0.02, -0.55]], 0.02, -0.005)
	parts.append({"geo": fore, "part": 1, "col": Vector3(1, 1, 0)})
	parts.append({"geo": fore.mirror_x(), "part": 2, "col": Vector3(1, 1, 0)})
	parts.append({"geo": hind, "part": 3, "col": Vector3(1, 0.92, 0)})
	parts.append({"geo": hind.mirror_x(), "part": 4, "col": Vector3(1, 0.92, 0)})
	return build(parts, true)


# ---- frog + leaper --------------------------------------------------------------------------------------------------
## frog: unit body ~1 long, parts 0 body, 1 hind legs. leaper (web map round): unit length along +z, parts 2 body, 3 tail
static func frog_mesh() -> ArrayMesh:
	var parts := []
	parts.append({"geo": sphere(1.0, 12, 8), "m": M(0, 0.18, 0, 0.36, 0.22, 0.46, -0.25), "part": 0, "col": func(q: Vector3) -> Vector3: return Vector3(0.0, 0.8 + 0.2 * _sm(0.05, 0.35, q.y), 0.7 * _sm(0.14, 0.02, q.y))})
	for s in [1.0, -1.0]:
		parts.append({"geo": sphere(0.1, 8, 6), "m": M(s * 0.16, 0.36, 0.26), "part": 0, "col": Vector3(0, 0.95, 0)})
		parts.append({"geo": sphere(0.06, 6, 5), "m": M(s * 0.2, 0.39, 0.32), "part": 0, "col": Vector3(0, 0.05, 0)})
		parts.append({"geo": sphere(1.0, 8, 6), "m": M(s * 0.32, 0.08, -0.22, 0.12, 0.08, 0.28, 0, s * 0.4), "part": 1, "col": Vector3(0.6, 0.8, 0)})
		parts.append({"geo": sphere(1.0, 6, 5), "m": M(s * 0.22, 0.05, 0.3, 0.06, 0.1, 0.06), "part": 0, "col": Vector3(0.3, 0.85, 0)})
	# leaper
	parts.append({"geo": sphere(1.0, 12, 8), "m": M(0, 0, 0.05, 0.11, 0.16, 0.45), "part": 2, "col": func(q: Vector3) -> Vector3: return Vector3(_sm(0.02, -0.08, q.y), 0.85 + 0.15 * _sm(-0.1, 0.12, q.y), 0.0)})
	var tail := cone(0.16, 0.3, 4, 1).apply(Transform3D(Basis.from_scale(Vector3(0.25, 1, 1)) * Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO))
	parts.append({"geo": tail, "m": M(0, 0, -0.48), "part": 3, "col": Vector3(0, 0.8, 0)})
	for s in [1.0, -1.0]:
		parts.append({"geo": sphere(0.03, 5, 4), "m": M(s * 0.075, 0.04, 0.38), "part": 2, "col": Vector3(0, 0.1, 0)})
	return build(parts)


# ---- fish (unlit decal on the water surface) -------------------------------------------------------------------------
## flat in XZ, unit long; uv.y = 0 on the spine, 1 at the rim (soft edge)
static func fish_mesh() -> ArrayMesh:
	var g := Geo.new()
	var prof := func(z: float) -> float: return 0.17 * sqrt(maxf(0.0, 1.0 - pow((z - 0.08) / 0.42, 2.0)))
	var zs: Array[float] = []
	for i in 11:
		zs.append(0.5 - i * 0.084)
	for i in zs.size() - 1:
		var z0 := zs[i]
		var z1 := zs[i + 1]
		var w0: float = prof.call(z0)
		var w1: float = prof.call(z1)
		for s in [1.0, -1.0]:
			_ftri(g, [Vector3(0, 0, z0), Vector3(s * w0, 0, z0), Vector3(0, 0, z1)], [0.0, 1.0, 0.0])
			_ftri(g, [Vector3(0, 0, z1), Vector3(s * w0, 0, z0), Vector3(s * w1, 0, z1)], [0.0, 1.0, 1.0])
	for s in [1.0, -1.0]:
		_ftri(g, [Vector3(0, 0, -0.32), Vector3(s * 0.16, 0, -0.55), Vector3(0, 0, -0.48)], [0.0, 0.9, 0.5])
	return build([{"geo": g, "part": 0, "col": Vector3(0, 1, 0)}])


static func _ftri(g: Geo, q: Array, v: Array) -> void:
	g.tri(q[0], q[1], q[2], Vector3.UP, Vector3.UP, Vector3.UP, Vector2(0, v[0]), Vector2(0, v[1]), Vector2(0, v[2]))


# ---- lantern-jelly (unlit, additive) ---------------------------------------------------------------------------------
## unit bell radius 0.5. parts: 0 bell, 1 tentacles. CUSTOM0.r toward the rim colour, .g brightness
static func jelly_mesh() -> ArrayMesh:
	var parts := []
	var pts := []
	for i in 9:
		var a := float(i) / 8.0 * PI * 0.5
		pts.append(Vector2(sin(a) * 0.5 * (1.0 - 0.08 * sin(a * 2.0)), cos(a) * 0.42))
	parts.append({"geo": lathe(pts, 14), "part": 0, "col": func(q: Vector3) -> Vector3: return Vector3(_sm(0.3, 0.0, q.y), 0.35 + 0.65 * _sm(0.36, 0.02, q.y), 0.0)})
	parts.append({"geo": sphere(0.16, 8, 6), "m": M(0, 0.14, 0), "part": 0, "col": Vector3(0, 1.6, 0)})
	for i in 6:
		var a := float(i) / 6.0 * TAU
		parts.append({"geo": plane(0.07, 1.3, 1, 6), "m": M(cos(a) * 0.3, -0.65, sin(a) * 0.3, 1, 1, 1, 0, a), "part": 1, "col": func(q: Vector3) -> Vector3: return Vector3(1.0, 0.5 * _sm(-1.3, -0.1, q.y), 0.0)})
	return build(parts)


# ---- materials + MultiMeshes ----------------------------------------------------------------------------------------
static func material(body: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADERS[body]
	if body == "bird" or body == "insect" or body == "frog":
		m.set_shader_parameter("look_noise", Look.noise())
		m.set_shader_parameter("look_trans", 0.5 if body == "insect" else 0.0)
	if body == "jelly":
		m.render_priority = 1
	return m


## One body: a MultiMeshInstance3D drawing up to cap instances; no shadows, never culled (web). Each frame:
## begin(), put() per instance (writes the buffer in place, no allocation), commit() (one upload).
class Body:
	var name := ""
	var node: MultiMeshInstance3D
	var mm: MultiMesh
	var cap := 0
	var n := 0
	var buf := PackedFloat32Array()

	func _init(body_name: String, mesh: ArrayMesh, capacity: int, mat: Material) -> void:
		name = body_name
		cap = maxi(1, capacity)
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = cap
		mm.visible_instance_count = 0
		node = MultiMeshInstance3D.new()
		node.name = "small_" + body_name
		node.multimesh = mm
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
		node.visible = false
		buf.resize(cap * 20)

	func begin() -> void:
		n = 0

	## one instance: rotation × scale, position, instance colour (COLOR), custom data (INSTANCE_CUSTOM)
	func put(b: Basis, p: Vector3, c: Vector4, u: Vector4) -> void:
		if n >= cap:
			return
		var o := n * 20
		buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = p.x
		buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = p.y
		buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = p.z
		buf[o + 12] = c.x; buf[o + 13] = c.y; buf[o + 14] = c.z; buf[o + 15] = c.w
		buf[o + 16] = u.x; buf[o + 17] = u.y; buf[o + 18] = u.z; buf[o + 19] = u.w
		n += 1

	func commit() -> void:
		node.visible = n > 0
		mm.visible_instance_count = n
		if n > 0:
			RenderingServer.multimesh_set_buffer(mm.get_rid(), buf)

	func clear() -> void:
		n = 0
		mm.visible_instance_count = 0
		node.visible = false
