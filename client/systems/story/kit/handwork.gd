extends "res://systems/world/atelier_mesh.gd"
## What the stories hold up to the camera (flowers, cloth, paper, books, ironwork), modelled with the atelier's shapes and
## three more: a curved sheet with soft normals, a turned piece with rounded shoulders, a board with planed edges. Shade is
## painted into the corners (COLOR). Every point also knows which way "out" is (CUSTOM0: a direction, and 1 for a solid piece
## or 0 for a free edge), so that the ink line (render/prop_ink.gdshader) follows a petal or a page as well as a jug.
##   var k := Handwork.new() · k.sheet(…) · k.put(parent, "Name") → MeshInstance3D      one surface: its paint and its ink
##   (parent null: for a hand or a head, Actor.attach() hangs it there)
## Models are built once on the main thread; share the mesh (build()) and stand() it as often as it is needed.

const INK := preload("res://render/prop_ink.gdshader")
const SHADE := Color(0.40, 0.37, 0.56)      # what a corner's shade does to a colour (linear)

static var _ink: ShaderMaterial
var _o := PackedVector4Array()


static func ink() -> ShaderMaterial:
	if not _ink:
		_ink = ShaderMaterial.new()
		_ink.shader = INK
	return _ink


static func paint() -> Material:
	var W = G.sys("world")
	return W.details.material() if W else null


func build() -> ArrayMesh:
	if _p.is_empty():
		return null
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _p
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _colors
	a[Mesh.ARRAY_TEX_UV] = _uvs
	a[Mesh.ARRAY_CUSTOM0] = _o.to_byte_array().to_float32_array()
	a[Mesh.ARRAY_INDEX] = _tri
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out


func put(parent: Node3D, title: String, inked := true) -> MeshInstance3D:
	return stand(parent, build(), title, inked)


static func stand(parent: Node3D, mesh: Mesh, title: String, inked := true) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.name = title
	o.mesh = mesh
	o.material_override = paint()
	if inked:
		o.material_overlay = ink()
	if parent:
		parent.add_child(o)
	return o


func point(p: Vector3, n: Vector3, color: Color, kind: int, v: float) -> void:
	super.point(p, n, color, kind, v)
	_o.append(Vector4(n.x, n.y, n.z, 1.0))


func _out(i: int, d: Vector3, solid: float) -> void:
	_o[i] = Vector4(d.x, d.y, d.z, solid)


## Paint on a board, thread on cloth: no line round what was made since point `first`.
func unlined(first: int) -> void:
	for i in range(first, _o.size()):
		_o[i] = Vector4.ZERO


func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, kind := BASE, v0 := 0.0, v1 := 0.0) -> void:
	super.face(a, b, c, d, col, kind, v0, v1)
	_corners(a, b, c, d)


func gradient(a: Vector3, b: Vector3, c: Vector3, d: Vector3, inner: Color, outer: Color, kind := BASE) -> void:
	super.gradient(a, b, c, d, inner, outer, kind)
	_corners(a, b, c, d)


func _corners(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var mid := (a + b + c + d) * 0.25
	var i := _p.size() - 4
	for q: Vector3 in [a, b, c, d]:
		_out(i, (q - mid).normalized(), 0.0)
		i += 1


## Every point of a box is a corner of it: "out" is away from its middle, the line closes round it.
func block(p: Vector3, size: Vector3, col: Color, frame := Basis.IDENTITY, kind := BASE, v := 0.0) -> void:
	var first := _p.size()
	super.block(p, size, col, frame, kind, v)
	for i in range(first, _p.size()):
		var at := frame.inverse() * (_p[i] - p)
		_out(i, (frame * Vector3(signf(at.x), signf(at.y), signf(at.z))).normalized(), 1.0)


## A sawn and planed board: its long edges broken and lighter where the hand goes over them, its grain along the long side.
func board(p: Vector3, size: Vector3, col: Color, frame := Basis.IDENTITY, bevel := 0.008, kind := TIMBER) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.6)
	var first := _p.size()
	var edge := col.lightened(0.16)
	for k in 3:
		var i := (k + 1) % 3
		var j := (k + 2) % 3
		for s: float in [-1.0, 1.0]:
			var c := Vector3.ZERO
			c[k] = h[k] * s
			var x := Vector3.ZERO
			x[i] = (h[i] - b) * s
			var y := Vector3.ZERO
			y[j] = h[j] - b
			face(p + frame * (c - x - y), p + frame * (c + x - y), p + frame * (c + x + y), p + frame * (c - x + y), col, kind)
		for si: float in [-1.0, 1.0]:                        # the four long edges along axis k
			for sj: float in [-1.0, 1.0]:
				var a := Vector3.ZERO
				a[i] = h[i] * si
				a[j] = (h[j] - b) * sj
				var d := Vector3.ZERO
				d[i] = (h[i] - b) * si
				d[j] = h[j] * sj
				var run := Vector3.ZERO
				run[k] = (h[k] - b) * si * sj
				face(p + frame * (a - run), p + frame * (d - run), p + frame * (d + run), p + frame * (a + run), edge, kind)
	for sx: float in [-1.0, 1.0]:                            # the corners
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var g := Vector3(sx, sy, sz)
				var a := p + frame * (Vector3(h.x, h.y - b, h.z - b) * g)
				var c := p + frame * (Vector3(h.x - b, h.y, h.z - b) * g)
				var d := p + frame * (Vector3(h.x - b, h.y - b, h.z) * g)
				var n := (frame * g).normalized()
				var i := _p.size()
				for q: Vector3 in [a, c, d]:
					point(q, n, edge, kind, 0.0)
				_tri.append_array(PackedInt32Array([i, i + 2, i + 1] if sx * sy * sz > 0.0 else [i, i + 1, i + 2]))
	for i in range(first, _p.size()):
		var at := frame.inverse() * (_p[i] - p)
		_out(i, (frame * Vector3(signf(at.x), signf(at.y), signf(at.z))).normalized(), 1.0)
	if kind == TIMBER:
		var long := Vector3.ZERO
		long[size.max_axis_index()] = 1.0
		grain(first, p, (frame * long).normalized())


## A board let into a wall or lying on one: its face (+z of `frame`), its sides and the broken edges between them, no back.
func plate(p: Vector3, size: Vector3, col: Color, frame := Basis.IDENTITY, bevel := 0.008, kind := TIMBER) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.6)
	var first := _p.size()
	var edge := col.lightened(0.16)
	var x := frame.x * h.x
	var y := frame.y * h.y
	var x1 := frame.x * (h.x - b)
	var y1 := frame.y * (h.y - b)
	var back := p - frame.z * h.z
	var rim := p + frame.z * (h.z - b)
	var top := p + frame.z * h.z
	face(top - x1 - y1, top + x1 - y1, top + x1 + y1, top - x1 + y1, col, kind)
	face(back + x - y, back + x + y, rim + x + y1, rim + x - y1, col, kind)
	face(back - x + y, back - x - y, rim - x - y1, rim - x + y1, col, kind)
	face(back + x + y, back - x + y, rim - x1 + y, rim + x1 + y, col, kind)
	face(back - x - y, back + x - y, rim + x1 - y, rim - x1 - y, col, kind)
	face(rim + x - y1, rim + x + y1, top + x1 + y1, top + x1 - y1, edge, kind)
	face(rim - x + y1, rim - x - y1, top - x1 - y1, top - x1 + y1, edge, kind)
	face(rim + x1 + y, rim - x1 + y, top - x1 + y1, top + x1 + y1, edge, kind)
	face(rim - x1 - y, rim + x1 - y, top + x1 - y1, top - x1 - y1, edge, kind)
	for i in range(first, _p.size()):
		var at := frame.inverse() * (_p[i] - p)
		_out(i, (frame * Vector3(signf(at.x), signf(at.y), signf(at.z))).normalized(), 1.0)
	if kind == TIMBER:
		grain(first, p, frame.x if size.x > size.y else frame.y)


## Cloth, paper, a petal: rows[j][i] its points, tones[j][i] their colours; seen from both sides. closed: the last column is
## the first one again (a cone, a cup).
func sheet(rows: Array, tones: Array, kind := BASE, closed := false) -> void:
	var first := _p.size()
	var high := rows.size()
	var wide: int = rows[0].size()
	for j in high:
		var row: PackedVector3Array = rows[j]
		var low: PackedVector3Array = rows[maxi(j - 1, 0)]
		var top: PackedVector3Array = rows[mini(j + 1, high - 1)]
		var tone: PackedColorArray = tones[j]
		for i in wide:
			var l := row[i - 1 if i else (wide - 2 if closed else 0)]
			var r := row[i + 1 if i < wide - 1 else (1 if closed else wide - 1)]
			if l.is_equal_approx(r):                  # a row drawn together to one point
				var by := top if j < high - 1 else low
				l = by[maxi(i - 1, 0)]
				r = by[mini(i + 1, wide - 1)]
			var n := (r - l).cross(top[i] - low[i])
			n = n.normalized() if n.length_squared() > 1e-16 else U
			point(row[i], n, tone[i], kind, 0.0)
			var out := Vector3.ZERO
			if not closed and i == 0:
				out += (row[0] - row[1]).normalized()
			if not closed and i == wide - 1:
				out += (row[i] - row[i - 1]).normalized()
			if j == 0:
				out += (row[i] - top[i]).normalized()
			if j == high - 1:
				out += (row[i] - low[i]).normalized()
			if out != Vector3.ZERO:
				_out(_o.size() - 1, out.normalized(), 0.0)
	for j in high - 1:
		for i in wide - 1:
			var a := first + j * wide + i
			_tri.append_array(PackedInt32Array([a, a + wide, a + 1, a + 1, a + wide, a + wide + 1]))


## A turned piece round p's own upright: profile (radius, height), tones one colour or one for each point of it. Bands that
## meet at less than about 50 degrees share their light, so shoulders are round and rims are sharp.
func turn(p: Vector3, profile: PackedVector2Array, tones, n := 16, frame := Basis.IDENTITY, kind := BASE) -> void:
	var last := profile.size() - 1
	var side := PackedVector2Array()
	for j in last:
		var d := (profile[j + 1] - profile[j]).normalized()
		side.append(Vector2(d.y, -d.x))
	for j in last:
		var from := side[j]
		var to := side[j]
		if j > 0 and side[j].dot(side[j - 1]) > 0.62:
			from = (side[j] + side[j - 1]).normalized()
		if j < last - 1 and side[j].dot(side[j + 1]) > 0.62:
			to = (side[j] + side[j + 1]).normalized()
		var out_a := (side[j] + side[maxi(j - 1, 0)]).normalized()
		var out_b := (side[j] + side[mini(j + 1, last - 1)]).normalized()
		var start := _p.size()
		for i in n:
			var dir := radial(TAU * i / n)
			for e in 2:
				var q := profile[j + e]
				var m := from if e == 0 else to
				var w := out_a if e == 0 else out_b
				point(p + frame * (dir * q.x + U * q.y), frame * (dir * m.x + U * m.y),
					tones if tones is Color else tones[j + e], kind, 0.0)
				_out(_o.size() - 1, frame * (dir * w.x + U * w.y), 1.0)
		for i in n:
			var a := start + 2 * i
			var b := start + 2 * ((i + 1) % n)
			_tri.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))


## Paint shade into what was made since point `first`: open(place) 0 in the depth of a corner … 1 in the open.
func shade(first: int, open: Callable, deep := SHADE) -> void:
	for i in range(first, _p.size()):
		var k := clampf(open.call(_p[i]), 0.0, 1.0)
		var c := _colors[i]
		_colors[i] = Color(c.r * lerpf(deep.r, 1.0, k), c.g * lerpf(deep.g, 1.0, k), c.b * lerpf(deep.b, 1.0, k), c.a)


## Move what was made since point `first` (a piece modelled round the origin goes to its place in a larger one).
func place(first: int, at: Transform3D) -> void:
	for i in range(first, _p.size()):
		_p[i] = at * _p[i]
		_n[i] = (at.basis * _n[i]).normalized()
		var d := at.basis * Vector3(_o[i].x, _o[i].y, _o[i].z)
		_out(i, d.normalized(), _o[i].w)
