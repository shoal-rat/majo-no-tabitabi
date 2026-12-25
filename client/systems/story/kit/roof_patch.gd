extends "res://systems/story/kit/handwork.gd"
## The piece of roof two people go through in chapter two (systems/story/scenes.gd `_roof`). In the baked land the house lies
## open there for good: bare plaster. Here is what stands on it, everything round the anchor `repair`, 9 cm under the tiles:
##   RoofPatch.open()   the boards and battens the tiles lay on, one board stove in, broken tiles along the rim
##   RoofPatch.loose(i) one tile that came off · lay(x, z, yaw, lift) → where and how a thing lies on that slope
##   RoofPatch.whole(chunk, at)   the tiles laid again, cut out of the same roof four courses further north: the pattern of its
##                                tones repeats there, so the seam cannot be seen (null: no such roof in this land)

const PITCH := 0.6547                       # of the plaster
const RIDGE := -0.09                        # its ridge under the anchor (m)
const ALONG := Vector2(-1.53, 1.12)         # the hole, along the ridge (z)
const DOWN := 1.36                          # and down each slope
const COURSE := 0.898                       # from one course of tiles to the next, along the ridge
const BATTEN := 0.074                       # the battens' upper side over the plaster
const WOOD := [Color("8a6048"), Color("9b7050"), Color("7a5440"), Color("a87c58"), Color("845a48")]
const TONES := [Color("1f8384"), Color("2b9891"), Color("176d76"), Color("38a59b"), Color("23787f")]

static var _made := {}


static func open() -> ArrayMesh:
	if not _made.has("open"):
		_made.open = new()._open()
	return _made.open


static func loose(i: int) -> ArrayMesh:
	var k := "loose%d" % (i % TONES.size())
	if not _made.has(k):
		var h := new()
		h._slate(Vector3.ZERO, Basis.IDENTITY, TONES[i % TONES.size()], Vector3(0.36, 0.034, 0.25))
		_made[k] = h.build()
	return _made[k]


## Down the slope of its side, out of it, along the ridge.
static func slope(side: float) -> Basis:
	var a := atan(PITCH)
	return Basis(Vector3(side * cos(a), -sin(a), 0.0), Vector3(side * sin(a), cos(a), 0.0), Vector3(0.0, 0.0, side))


static func lay(x: float, z: float, yaw := 0.0, lift := BATTEN) -> Transform3D:
	var f := slope(-1.0 if x < 0.0 else 1.0)
	return Transform3D(f * Basis(Vector3.UP, yaw), Vector3(x, RIDGE - PITCH * absf(x), z) + f.y * lift)


func _open() -> ArrayMesh:
	var long := ALONG.y - ALONG.x
	var mid := (ALONG.x + ALONG.y) * 0.5
	for s: float in [-1.0, 1.0]:
		var f := slope(s)
		var o := Vector3(0.0, RIDGE, 0.0)
		# the dark under everything
		var a := o + f.y * 0.006 + Vector3(0, 0, ALONG.x if s > 0.0 else ALONG.y)
		var run := Vector3(0, 0, long * s)
		face(a, a + run, a + run + f.x * DOWN, a + f.x * DOWN, Color("2c2026"))
		# six boards down the slope, each of two lengths; the third and fourth are stove in on the east side
		var w := DOWN / 6.0
		for k in 6:
			var cut := ALONG.x + long * (0.38 + 0.27 * fposmod(k * 0.618 + s * 0.21, 1.0))
			for half in 2:
				var z0 := ALONG.x if half == 0 else cut + 0.006
				var z1 := cut if half == 0 else ALONG.y
				if s > 0.0 and (k == 2 or k == 3):
					if half == 0:
						z1 = -0.36 - 0.09 * (k - 2)
					else:
						z0 = 0.17 + 0.12 * (k - 2)
				var at := o + f.x * ((k + 0.5) * w) + f.y * 0.018 + Vector3(0, 0, (z0 + z1) * 0.5)
				board(at, Vector3(w - 0.006, 0.022, z1 - z0), (WOOD[(k * 2 + half + int(s > 0.0)) % WOOD.size()] as Color).darkened(0.10), f, 0.004)
		# splinters of the two over the break
		if s > 0.0:
			for q in [[2.35, -0.30, 0.5, 0.20], [2.75, -0.33, -0.35, 0.16], [3.2, -0.42, 0.25, 0.17], [2.4, 0.10, -0.4, 0.17], [3.45, 0.20, 0.45, 0.19]]:
				board(o + f.x * (q[0] * w + 0.05) + f.y * 0.022 + Vector3(0, 0, q[1]), Vector3(0.045, 0.014, q[3]), WOOD[3], f * Basis(Vector3.UP, q[2]) * Basis(Vector3.RIGHT, 0.22), 0.003)
		# the battens the tiles hung on; two of them broken
		for k in 4:
			var d := 0.17 + 0.34 * k
			var pieces := [[ALONG.x, ALONG.y, 0.0]]
			if s > 0.0 and k == 1:
				pieces = [[ALONG.x, -0.42, 0.0], [0.24, ALONG.y, 0.0]]
			elif s > 0.0 and k == 2:
				pieces = [[ALONG.x, -0.27, 0.03], [0.33, ALONG.y, -0.02]]
			elif s < 0.0 and k == 2:
				pieces = [[ALONG.x, 0.25, 0.0], [0.42, ALONG.y, 0.05]]
			for p in pieces:
				board(o + f.x * d + f.y * (BATTEN - 0.0225) + Vector3(0, 0, (p[0] + p[1]) * 0.5), Vector3(0.05, 0.045, p[1] - p[0]), WOOD[(k + 1) % 4], f * Basis(Vector3.UP, p[2]), 0.006)
	board(Vector3(0, RIDGE + 0.030, mid), Vector3(0.12, 0.09, long), WOOD[1], Basis.IDENTITY, 0.010)      # the ridge piece
	# what is left of the tiles: a ragged rim
	for i in 15:
		var x := -1.12 + 0.16 * i
		if absf(x) < 0.12:
			continue
		for e in 2:
			var h := fposmod(i * 0.618 + e * 0.37, 1.0)
			if h < 0.22:
				continue
			var z := ALONG.x + 0.03 + 0.10 * h if e == 0 else ALONG.y - 0.03 - 0.10 * h
			var t := lay(x, z, (h - 0.5) * 0.9, BATTEN + 0.014 + 0.010 * (i % 2))
			_slate(t.origin, t.basis, TONES[(i + e * 2) % TONES.size()], Vector3(0.21, 0.030, 0.20 + 0.10 * h))
	for i in 7:
		for s: float in [-1.0, 1.0]:
			var h := fposmod(i * 0.755 + s * 0.31, 1.0)
			if h < 0.25:
				continue
			var t := lay(s * (1.07 - 0.07 * h), ALONG.x + 0.28 + 0.36 * i, (h - 0.5) * 0.7, BATTEN + 0.016)
			_slate(t.origin, t.basis, TONES[(i * 2 + int(s > 0.0)) % TONES.size()], Vector3(0.24, 0.030, 0.26))
	return build()


## A tile: a flat body and the thicker, lighter lower edge that hangs over the next one.
func _slate(p: Vector3, frame: Basis, col: Color, size: Vector3) -> void:
	board(p, size, col, frame, 0.006, BASE)
	board(p + frame * Vector3(size.x * 0.5 - 0.012, 0.004, 0.0), Vector3(0.026, size.y + 0.004, size.z * 0.985), col.lightened(0.10), frame, 0.006, BASE)


static func whole(chunk: Node, at: Vector3) -> MeshInstance3D:
	var from: MeshInstance3D = chunk.get_node_or_null("wm35") if chunk else null      # the plum tiles of that roof
	if from == null or from.mesh == null:
		return null
	var box := AABB(at + Vector3(-1.305, -1.3, -2.0 - 3.0 * COURSE - 0.49), Vector3(2.61, 1.36, 2.0 * COURSE + 0.98))
	var a := from.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var tri: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var inv := from.global_transform.affine_inverse()
	var near := inv * box
	var keep := {}
	var ix := PackedInt32Array()
	for t in range(0, tri.size(), 3):
		if not near.has_point(v[tri[t]]) or not near.has_point(v[tri[t + 1]]) or not near.has_point(v[tri[t + 2]]):
			continue
		for c in 3:
			var k := tri[t + c]
			if not keep.has(k):
				keep[k] = keep.size()
			ix.append(keep[k])
	if ix.is_empty():
		return null
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for i in Mesh.ARRAY_INDEX:
		if a[i] == null or a[i].is_empty():
			continue
		var each: int = a[i].size() / v.size()
		var some = a[i].slice(0, 0)
		for k: int in keep:
			some.append_array(a[i].slice(k * each, (k + 1) * each))
		out[i] = some
	out[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var o := MeshInstance3D.new()
	o.name = "RoofWhole"
	o.mesh = mesh
	var far := Vector3(0.0, 0.0, 4.0 * COURSE)
	var paint = from.get_active_material(0)
	if paint is ShaderMaterial:      # the roofs' paint knows the houses of the bake, and here it had an open one
		paint = paint.duplicate()
		paint.set_shader_parameter("paint_from", -far)
	o.material_override = paint
	o.transform = Transform3D(from.global_basis, from.global_position + far + Vector3(0.0, 0.004, 0.0))      # over the rim it overlaps
	return o
