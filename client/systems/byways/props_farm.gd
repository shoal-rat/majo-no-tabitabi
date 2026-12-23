extends "res://systems/byways/props.gd"
## props_farm — the byways' things of the fields: a cloud as small as a sheep, a rain cloud for a garden, a lamb caught in
## the wet, the six beds of the flower valley and what may grow in them, the mills' torn sailcloth. (props.gd: how.)

const TOP := Color("fffaf2")
const UNDER := Color("b9b6dc")
const SOIL := Color("8a5a3e")

const RAIN := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
varying float seed;
void vertex() { seed = COLOR.r; }
void fragment() {
	float run = fract(UV.y * 2.2 + TIME * (1.7 + seed * 0.6) + seed * 7.0);
	float drop = smoothstep(0.0, 0.08, run) * (1.0 - smoothstep(0.16, 0.42, run));
	float side = clamp(1.0 - abs(UV.x - 0.5) * 2.0, 0.0, 1.0);   // seen on edge the uv runs far out
	float ends = smoothstep(0.0, 0.08, UV.y) * smoothstep(0.0, 0.12, 1.0 - UV.y);
	ALBEDO = vec3(0.78, 0.88, 1.0);
	ALPHA = drop * side * ends * 0.62;
}"""

static var _cloud_mat: ShaderMaterial
static var _rain_mat: ShaderMaterial
static var _dirt := PackedVector3Array()      # the earth of a bed: a point, its normal, the next point …


## Round puffs grown into one body: where two of them meet, each takes over the other's normal and both darken towards
## the seam, so it reads as a fold and no edge shows. What lies inside a neighbour is left out.
static func _puffs(k, list: Array, top: Color, under: Color) -> void:
	var lo := INF
	var hi := -INF
	for b in list:
		lo = minf(lo, b[1] - b[3] * 0.8)
		hi = maxf(hi, b[1] + b[3])
	var mid := Vector3(0, (lo + hi) * 0.5, 0)
	for b in list:
		var c := Vector3(b[0], b[1], b[2])
		var r := float(b[3])
		var nu := 14 if r > 0.30 else 10
		var nv := 9 if r > 0.30 else 7
		var near := PackedVector3Array()       # its neighbours: centres, radii, how far each is felt (squared)
		var big := PackedFloat32Array()
		var felt := PackedFloat32Array()
		for o in list:
			var e := Vector3(o[0], o[1], o[2])
			if e != c and e.distance_to(c) < r * 1.25 + o[3]:
				near.append(e)
				big.append(o[3])
				felt.append(pow(o[3] + 0.544 * r, 2.0))
		var start: int = k._p.size()
		var inside := PackedByteArray()
		for j in nv + 1:
			var th := PI * j / nv
			for i in nu:
				var a := TAU * i / nu
				var n := Vector3(sin(th) * sin(a), cos(th), sin(th) * cos(a))
				var q := c + n * r * Vector3(1.0, 0.82 if n.y > 0.0 else 0.62, 1.0)
				var sum := n
				var open := 1.0
				for m in near.size():
					var to := q - near[m]
					to.y *= 1.22 if to.y > 0.0 else 1.613
					var dd := to.length_squared()
					if dd < felt[m]:
						dd = sqrt(dd)
						var gap := (dd - big[m]) / (0.34 * r)
						sum += to * (clampf(1.0 - gap * 0.62, 0.0, 1.0) / maxf(dd, 0.001))
						open = minf(open, gap)
				inside.append(1 if open < -0.25 else 0)
				var h := smoothstep(0.02, 0.80, (q.y - lo) / (hi - lo)) * (0.62 + 0.38 * smoothstep(-0.1, 1.0, open))
				k.point(q, (sum.normalized() * 0.82 + (q - mid).normalized() * 0.18).normalized(), under.lerp(top, h), k.BASE, 0.0)
		for j in nv:
			for i in nu:
				var p0 := j * nu + i
				var p1 := j * nu + (i + 1) % nu
				if inside[p0] + inside[p1] + inside[p0 + nu] + inside[p1 + nu] < 4:
					k._tri.append_array(PackedInt32Array([start + p0, start + p1, start + p1 + nu, start + p0, start + p1 + nu, start + p0 + nu]))


static func _cloud(key: String, list: Array, top: Color, under: Color, reach: float) -> MeshInstance3D:
	if _cloud_mat == null:
		_cloud_mat = ShaderMaterial.new()
		_cloud_mat.shader = preload("res://systems/byways/wool.gdshader")
	var mi := node(key, func(k): _puffs(k, list, top, under), reach)
	mi.material_override = _cloud_mat
	return mi


## The tenth sheep.
static func cloudlet() -> Node3D:
	var n := Node3D.new()
	n.add_child(_cloud("cloudlet", [[0, 0, 0, 0.46], [0.44, -0.05, 0.08, 0.34], [-0.46, -0.06, 0.0, 0.33], [0.18, 0.20, -0.12, 0.33],
		[-0.20, 0.17, 0.12, 0.31], [0.74, -0.13, 0.02, 0.21], [-0.75, -0.13, 0.05, 0.20], [0.05, -0.08, 0.36, 0.26], [0.0, -0.09, -0.35, 0.25]], TOP, UNDER, 170.0))
	return n


## A rain cloud for one garden bed, a heap of puffs on a flat grey foot, with its rain (node "Rain", 4.6 m long, hidden
## until it falls).
static func raincloud() -> Node3D:
	var n := Node3D.new()
	var heap := [[0, 0.10, 0, 0.86], [0.10, 0.62, -0.05, 0.62], [-0.42, 0.48, 0.10, 0.50], [0.52, 0.44, 0.06, 0.48], [0.02, 0.98, 0.0, 0.36]]
	for i in 9:
		var a := TAU * i / 9.0
		heap.append([sin(a) * (1.10 + 0.22 * sin(i * 2.4)), -0.06 + 0.07 * sin(i * 3.1), cos(a) * (0.72 + 0.12 * sin(i * 1.7)), 0.46 + 0.10 * sin(i * 4.3)])
	for i in 7:
		var a := TAU * i / 7.0 + 0.4
		heap.append([sin(a) * 0.72, 0.36 + 0.10 * sin(i * 2.9), cos(a) * 0.50, 0.34 + 0.07 * sin(i * 5.1)])
	for i in 14:
		var a := 2.39996 * i
		var up := i / 13.0
		heap.append([0.08 + sin(a) * lerpf(1.02, 0.30, up), lerpf(0.34, 1.16, up), cos(a) * lerpf(0.74, 0.26, up) - 0.02, 0.25 + 0.05 * sin(i * 2.2)])
	n.add_child(_cloud("raincloud", heap, Color("ffffff"), Color("9fb0d8"), 200.0))
	if _rain_mat == null:
		_rain_mat = ShaderMaterial.new()
		_rain_mat.shader = Shader.new()
		_rain_mat.shader.code = RAIN
	var rain := MeshInstance3D.new()
	rain.name = "Rain"
	if not _meshes.has("cloud_rain"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 64:
			var a := 2.39996 * i
			var r := 1.75 * sqrt((i + 0.5) / 64.0)
			var p := Vector3(cos(a) * r, 0, sin(a) * r)
			var w := Vector3(cos(a * 1.7), 0, sin(a * 1.7)) * 0.017
			var q := [p - w, p + w, p + w + Vector3(0, -4.5, 0), p - w + Vector3(0, -4.5, 0)]
			var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			for t in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(fposmod(sin(i * 12.9) * 43.7, 1.0), 0, 0))
				st.set_uv(uv[t])
				st.set_normal(Vector3.UP)
				st.add_vertex(q[t])
		_meshes["cloud_rain"] = st.commit()
	rain.mesh = _meshes["cloud_rain"]
	rain.material_override = _rain_mat
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.position.y = -0.25
	n.add_child(rain)
	return n


## A straw hat, worn over the eyes by those who count sheep.
static func straw_hat() -> Node3D:
	return node("straw_hat", func(k):
		var straw := Color("e6c679")
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.255, -0.012), Vector2(0.24, 0.004), Vector2(0.135, 0.012), Vector2(0.125, 0.075), Vector2(0.095, 0.115), Vector2(0.004, 0.122)]), straw, 20)
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.13, -0.004), Vector2(0.255, -0.014)]), straw.darkened(0.25), 20)
		k.hoop(Vector3(0, 0.030, 0), 0.129, 0.014, Color("a4566a"), Basis.IDENTITY, 20, k.BASE)
		for i in 14:
			var a := TAU * i / 14.0
			var d := Vector3(sin(a), 0, cos(a))
			k.beam(d * 0.24 - U * 0.004, d * (0.272 + 0.012 * (i % 3)) - U * 0.014, 0.008, straw.lightened(0.12)), 60.0)


## What is left of a rain, in a jar: glazed, a cloth tied over it, a label with a date, now and then a light inside.
static func rain_jar() -> Node3D:
	return node("rain_jar", func(k):
		var glaze := Color("5c86a8")
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, 0), Vector2(0.17, 0.0), Vector2(0.27, 0.16), Vector2(0.285, 0.32), Vector2(0.22, 0.48), Vector2(0.15, 0.54)]), glaze, 20)
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.276, 0.36), Vector2(0.288, 0.32), Vector2(0.284, 0.29)]), Color("e9f3f7"), 20)
		k.lathe(Vector3(0, 0.54, 0), PackedVector2Array([Vector2(0.21, -0.075), Vector2(0.185, -0.03), Vector2(0.158, 0.0), Vector2(0.15, 0.035), Vector2(0.09, 0.055), Vector2(0.004, 0.058)]), LINEN, 18, k.SILK)
		k.hoop(Vector3(0, 0.535, 0), 0.168, 0.016, k.ROPE, Basis.IDENTITY, 18, k.BASE)
		k.block(Vector3(0, 0.30, 0.29), Vector3(0.20, 0.12, 0.006), PAPER, Basis(R, -0.08))
		for i in 2:
			k.block(Vector3(0, 0.322 - i * 0.045, 0.296), Vector3(0.14, 0.010, 0.003), INK, Basis(R, -0.08))
		k.cord(PackedVector3Array([Vector3(-0.10, 0.355, 0.275), Vector3(-0.13, 0.42, 0.21), Vector3(-0.15, 0.52, 0.08)]), 0.006, k.ROPE), 90.0)


## A birch log on two trestles, for sheep to be counted over (it lies along z).
static func hurdle() -> Node3D:
	return node("hurdle", func(k):
		var bark := Color("efe6d8")
		k.beam(Vector3(0, 0.46, -1.7), Vector3(0, 0.46, 1.7), 0.15, bark, WOOD)
		for i in 9:
			k.block(Vector3(0.071, 0.47 + 0.03 * sin(i * 2.3), -1.5 + i * 0.37), Vector3(0.012, 0.018, 0.07 + 0.03 * (i % 3)), Color("5a4a48"))
		for z in [-1.35, 1.35]:
			for s in [-1.0, 1.0]:
				k.beam(Vector3(s * 0.30, 0.0, z), Vector3(-s * 0.12, 0.66, z), 0.065, BEAM, WOOD), 90.0)


## A sheep that sat down under a tree when the rain came.
static func lamb() -> Node3D:
	var n := Node3D.new()
	n.add_child(_cloud("lamb_wool", [[0, 0.30, 0, 0.30], [0, 0.31, 0.24, 0.26], [0, 0.29, -0.25, 0.27], [0.14, 0.24, 0.05, 0.24], [-0.14, 0.24, -0.04, 0.24], [0, 0.47, 0.40, 0.14]],
		Color("fbf3e6"), Color("b7a9b4"), 80.0))
	n.add_child(node("lamb_face", func(k):
		k.lathe(Vector3(0, 0.38, 0.50), PackedVector2Array([Vector2(0.002, -0.06), Vector2(0.075, -0.03), Vector2(0.095, 0.08), Vector2(0.07, 0.17), Vector2(0.002, 0.19)]), Color("5a4550"), 10, k.BASE, Basis(R, 1.15))
		for s in [-1.0, 1.0]:
			k.leaf(Vector3(s * 0.08, 0.47, 0.44), Vector3(s * 0.16, -0.045, 0.0), 0.05, Color("6b5460"))
			k.bead(Vector3(s * 0.062, 0.445, 0.59), 0.013, 0.013, Color("fff6e2"))
			k.beam(Vector3(s * 0.15, 0.05, 0.22), Vector3(s * 0.15, 0.05, 0.42), 0.055, Color("5a4550"))
		k.hoop(Vector3(0, 0.36, 0.40), 0.13, 0.012, Color("a8433f"), Basis(R, 0.9), 12, k.BASE)
		k.bead(Vector3(0, 0.23, 0.51), 0.034, 0.04, k.GILT, k.BRASS), 60.0))
	return n


# ---- 3: the mills ----------------------------------------------------------------------------------------------------

## A strip of sailcloth that has had enough.
static func sail_cloth() -> Node3D:
	return node("sail_cloth", func(k):
		var w := 1.7
		for i in 7:
			var x0 := w * (i / 7.0 - 0.5)
			var x1 := w * ((i + 1) / 7.0 - 0.5)
			var h0 := 0.52 - 0.09 * absf(sin(i * 2.1))
			var h1 := 0.52 - 0.09 * absf(sin((i + 1) * 2.1))
			var col: Color = Color("f4e6cb") if i % 3 else Color("7ea6c4")
			k.face(Vector3(x0, h0, 0), Vector3(x1, h1, 0), Vector3(x1, -0.44 - 0.10 * sin(i * 1.7), 0), Vector3(x0, -0.44 - 0.10 * sin((i - 1) * 1.7), 0), col, k.SILK, 0.10 + 0.06 * (i % 2), 0.55)
		for i in 5:
			k.bead(Vector3(-0.68 + i * 0.34, 0.42, 0.0), 0.022, 0.012, k.GILT, k.BRASS), 140.0)


# ---- 8: the garden ---------------------------------------------------------------------------------------------------

static func _still(tone: Color, gloss: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://systems/byways/still.gdshader")
	m.set_shader_parameter("tone", tone)
	m.set_shader_parameter("gloss", gloss)
	return m


const ROW := 0.46              # m between the ridges of a bed


## Where the point (u, v) of a bed lies, both -1 to 1: a rectangle of 1.8 by 2.8 m with its corners rounded off.
static func _bed(u: float, v: float) -> Vector2:
	return Vector2(0.92 * u * sqrt(1.0 - 0.27 * v * v), 1.40 * v * sqrt(1.0 - 0.27 * u * u))


## The height of its earth there: ridges across it, crumbled by hand, falling off to the edge.
static func _tilth(x: float, z: float, u: float, v: float) -> float:
	var ridge := pow(0.5 + 0.5 * cos(z / ROW * TAU), 0.8)
	var crumb := 0.016 * sin(x * 21.0 + z * 9.0) * sin(z * 27.0 - x * 12.0) + 0.012 * sin(x * 43.0) * cos(z * 39.0)
	return 0.03 + (0.05 + 0.11 * ridge + crumb) * (1.0 - smoothstep(0.80, 1.0, maxf(absf(u), absf(v))))


static func _earth(k, lift: float, col: Callable) -> void:
	var start: int = k._p.size()
	if _dirt.is_empty():
		for j in 37:
			for i in 14:
				var u := i / 6.5 - 1.0
				var v := j / 18.0 - 1.0
				var p := _bed(u, v)
				var h := _tilth(p.x, p.y, u, v)
				_dirt.append(Vector3(p.x, h, p.y))
				_dirt.append(Vector3(h - _tilth(p.x + 0.04, p.y, u, v), 0.04, h - _tilth(p.x, p.y + 0.04, u, v)).normalized())
	for j in 37:
		for i in 14:
			var p := _dirt[2 * (j * 14 + i)]
			k.point(p + U * lift, _dirt[2 * (j * 14 + i) + 1], col.call(p.y, i, j), k.BASE, 0.0)
	for j in 36:
		for i in 13:
			var a := start + j * 14 + i
			k._tri.append_array(PackedInt32Array([a, a + 1, a + 15, a, a + 15, a + 14]))


## A bed of turned earth in a low hurdle of woven hazel: ridges and furrows; "Soil" darkens as it drinks, "Pond" is what
## stands in the furrows when it has drunk too much, "Sprouts" come up.
static func bed_plot() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("bed_plot", func(k):
		_earth(k, 0.0, func(h: float, i: int, j: int): return SOIL.darkened(0.46).lerp(SOIL.lightened(0.16), smoothstep(0.05, 0.18, h)).lightened(0.035 + 0.035 * sin(i * 7.1 + j * 3.7)))
		for i in 46:
			var u := 0.84 * sin(i * 2.7 + 0.4)
			var v := 0.88 * sin(i * 1.9 + 1.1)
			var p := _bed(u, v)
			var s := 0.020 + 0.016 * absf(sin(i * 5.3))
			k.bead(Vector3(p.x, _tilth(p.x, p.y, u, v) + s * 0.3, p.y), s, s * 0.7, SOIL.lightened(0.10 + 0.12 * sin(i * 3.1)))
		var hazel := [Color("b08a5c"), Color("94704a"), Color("a57c50")]
		var stakes := 28
		for y in 3:
			var path := PackedVector3Array()
			for i in stakes * 2 + 1:
				var a := TAU * i / (stakes * 2.0)
				var c := Vector2(clampf(sin(a) * 1.30, -1.0, 1.0), clampf(cos(a) * 1.30, -1.0, 1.0))
				var p := _bed(c.x, c.y) * (1.0 + 0.030 * sin(PI * 0.5 * i + PI * y))
				path.append(Vector3(p.x, 0.045 + 0.062 * y + 0.010 * sin(i * 1.3 + y), p.y))
			k.cord(path, 0.030, hazel[y], k.BASE, 5)
		for i in stakes:
			var a := TAU * (i + 0.5) / stakes
			var p := _bed(clampf(sin(a) * 1.30, -1.0, 1.0), clampf(cos(a) * 1.30, -1.0, 1.0))
			k.beam(Vector3(p.x, -0.15, p.y), Vector3(p.x, 0.25 + 0.03 * sin(i * 2.7), p.y), 0.038, Color("7d5b40"))
		k.beam(Vector3(0.52, 0.0, 1.50), Vector3(0.52, 0.56, 1.54), 0.032, BEAM)
		k.block(Vector3(0.52, 0.56, 1.555), Vector3(0.27, 0.17, 0.016), PAPER, Basis(R, -0.2))
		for i in 2:
			k.block(Vector3(0.52, 0.585 - 0.045 * i, 1.569 - 0.009 * i), Vector3(0.18 - 0.05 * i, 0.012, 0.004), INK, Basis(R, -0.2)), 110.0))
	var soil := MeshInstance3D.new()
	soil.name = "Soil"
	soil.mesh = mesh("bed_soil", func(k): _earth(k, 0.006, func(_h: float, _i: int, _j: int): return Color.WHITE))
	soil.material_override = _still(Color(0.16, 0.09, 0.08, 0.0), 0.0)
	var pond := MeshInstance3D.new()
	pond.name = "Pond"
	pond.mesh = mesh("bed_pond", func(k):
		for i in 32:
			var a := TAU * i / 32.0
			var b := TAU * (i + 1) / 32.0
			var p := _bed(clampf(sin(a) * 1.30, -1.0, 1.0), clampf(cos(a) * 1.30, -1.0, 1.0)) * 0.97
			var q := _bed(clampf(sin(b) * 1.30, -1.0, 1.0), clampf(cos(b) * 1.30, -1.0, 1.0)) * 0.97
			k.face(Vector3(p.x, 0, p.y), Vector3(q.x, 0, q.y), Vector3.ZERO, Vector3.ZERO, Color.WHITE))
	pond.material_override = _still(Color(0.24, 0.17, 0.12, 0.82), 0.55)     # muddy: it stands on dug earth
	pond.visible = false
	for m in [soil, pond]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = 90.0
		n.add_child(m)
	var up := node("bed_sprouts", func(k):
		for i in 35:
			var p := Vector3(((i % 7) - 3) * 0.225 + 0.04 * sin(i * 3.0), 0.165, (int(i / 7.0) - 2) * ROW + 0.03 * cos(i * 2.0))
			var turn: Vector3 = k.radial(i * 1.9)
			for s in [-1.0, 1.0]:
				k.leaf(p, turn * (s * 0.085) + U * 0.075, 0.034, k.LIME.lightened(0.10 * (i % 2)), U)
				k.leaf(p + U * 0.03, turn.cross(U) * (s * 0.045) + U * 0.125, 0.026, k.LEAF.lightened(0.16), U), 60.0, false)
	up.name = "Sprouts"
	n.add_child(up)
	return n


## One tall cup of a flower: a stalk, two blades, six petals round a golden heart.
static func _bloom(k, p: Vector3, h: float, col: Color, seed: int) -> void:
	var lean: Vector3 = k.radial(seed * 2.4) * 0.05
	var c := p + U * h + lean
	for v in [R, F]:
		var w: Vector3 = v * 0.007
		k.face(p - w, p + w, c + w, c - w, k.LEAF, k.GREEN, 0.0, 0.30)
	for s in [-1.0, 1.0]:
		var d: Vector3 = k.radial(seed * 1.7 + s * 1.4)
		k.leaf(p + U * 0.02, d * 0.12 + U * h * 0.62, 0.030, k.LEAF.lightened(0.05 * (seed % 3)), d)
	var axis := (U + lean * 4.0).normalized()
	var frame: Basis = k.axis_basis(axis)
	for i in 6:
		var o: Vector3 = frame * k.radial(TAU * i / 6.0 + seed)
		k.leaf(c - axis * 0.015, o * 0.105 + axis * (0.075 if i % 2 else 0.055), 0.047, col.darkened(0.06) if i % 2 else col, axis)
	k.bead(c + axis * 0.035, 0.020, 0.034, k.GILT.lightened(0.2), k.GREEN, 0.3)


static func bed_flowers(col: Color) -> Node3D:
	return node("bed_flowers_" + col.to_html(false), func(k):
		for i in 45:
			var p := Vector3(((i % 9) - 4) * 0.185 + 0.045 * sin(i * 3.7), 0.15, (int(i / 9.0) - 2) * ROW + 0.06 * cos(i * 2.3))
			_bloom(k, p, 0.40 + 0.11 * sin(i * 1.9) + 0.05 * sin(int(i / 9.0) * 2.0), col.lightened(0.16 * float(i % 4) / 3.0), i), 100.0)


## What comes up when it stays dry: cushions of thyme, and nobody planted them.
static func bed_thyme() -> Node3D:
	return node("bed_thyme", func(k):
		for i in 26:
			var a := 2.39996 * i
			var r := 1.05 * sqrt((i + 0.4) / 26.0)
			var p := Vector3(sin(a) * r * 0.82, 0.13, cos(a) * r * 1.24)
			k.bead(p, 0.22, 0.12, Color("6b8f5c").lightened(0.06 * (i % 3)), k.GREEN, 0.05)
			for j in 9:
				var q := p + Vector3(sin(j * 2.4) * 0.14, 0.105 + 0.03 * sin(j * 1.9), cos(j * 2.4) * 0.14)
				k.bead(q, 0.034, 0.037, Color("c394ea") if (i + j) % 4 else Color("ecc2f4"), k.GREEN, 0.3), 90.0)


## The hollow that kept the water: a pond with lotus. `shore` is how far the water goes in 32 directions (0 = +z, then
## towards +x), as the land has it; stones and rushes stand along it.
static func lotus_pool(shore = []) -> Node3D:
	var n := Node3D.new()
	var edge := func(a: float) -> float:
		var t := fposmod(a / TAU, 1.0) * 32.0
		return 5.5 if shore.size() < 32 else lerpf(shore[int(t) % 32], shore[(int(t) + 1) % 32], t - floorf(t))
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = mesh("lotus_water", func(k):
		for i in 48:
			var a := TAU * i / 48.0
			var b := TAU * (i + 1) / 48.0
			k.face(k.radial(a) * (edge.call(a) + 0.7), k.radial(b) * (edge.call(b) + 0.7), Vector3.ZERO, Vector3.ZERO, Color.WHITE))
	water.material_override = _still(Color(0.07, 0.30, 0.36, 0.84), 1.0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.visibility_range_end = 220.0
	n.add_child(water)
	n.add_child(node("lotus_shore", func(k):
		for i in 30:
			var a := TAU * i / 30.0 + 0.06 * sin(i * 5.0)
			var o: Vector3 = k.radial(a)
			var r: float = edge.call(a)
			var pick := fposmod(sin(i * 4.7) * 23.0, 1.0)
			if pick < 0.52:
				var s := 0.24 + 0.30 * fposmod(sin(i * 9.1) * 7.0, 1.0)
				k.lathe(o * (r + 0.18) - U * 0.10, PackedVector2Array([Vector2(1.12, 0.0) * s, Vector2(1.0, 0.42) * s, Vector2(0.62, 0.66) * s, Vector2(0.004, 0.72) * s]),
					k.STONE.darkened(0.04 + 0.05 * (i % 3)), 7, ROCK, Basis(U, i * 1.3).scaled(Vector3(1.25, 1.0, 0.9)))
			elif pick > 0.62:
				var p := o * (r - 0.12) - U * 0.08
				for j in 11:
					var d: Vector3 = k.radial(j * 2.4 + i)
					k.leaf(p + d * 0.12, d * 0.26 + U * (0.72 + 0.34 * sin(j * 1.7 + i)), 0.030, k.LEAF.lightened(0.10 * (j % 3)), d)
				for j in 3:
					var d: Vector3 = k.radial(j * 2.1 + i * 0.7) * 0.10
					var top := p + d + U * (1.02 + 0.14 * j)
					k.beam(p + d * 0.5, top, 0.013, k.LEAF, k.GREEN)
					if i % 2:
						k.bead(top + U * 0.09, 0.033, 0.12, Color("7a4f35"))
					else:
						for v in 3:
							k.leaf(top, k.radial(v * 2.1 + j) * 0.10 + U * (0.02 if v else 0.10), 0.045, Color("f4cf4e"), U), 160.0))
	n.add_child(node("lotus", func(k):
		for i in 40:
			var a := 2.39996 * i + 0.3
			var r: float = (edge.call(a) - 0.75) * sqrt((i + 0.5) / 40.0)
			var p := Vector3(sin(a) * r, 0.025, cos(a) * r)
			var s := 0.30 + 0.24 * fposmod(sin(i * 5.1) * 17.0, 1.0)
			var start: int = k._p.size()
			k.point(p + U * 0.01, U, k.LEAF.lightened(0.16), k.BASE, 0.0)
			for j in 13:
				var b := 0.35 + (TAU - 0.7) * j / 12.0 + a
				k.point(p + Vector3(sin(b) * s, 0.028, cos(b) * s), U, k.LEAF.lightened(0.06 * (j % 2)), k.BASE, 0.0)
			for j in 12:
				k._tri.append_array(PackedInt32Array([start, start + j + 1, start + j + 2]))
			if i % 3 == 0:
				var c := p + Vector3(0.1, 0.10, 0.05)
				var pink := Color("f59fc0") if i % 2 else Color("fbe3ea")
				for ring in 3:
					for j in 8:
						var b := TAU * j / 8.0 + ring * 0.4
						var d := Vector3(sin(b), 0.42 + ring * 0.75, cos(b)).normalized()
						k.leaf(c, d * (0.36 - ring * 0.05), 0.095, pink.lerp(Color("fff6f8"), ring * 0.4), d)
				k.bead(c + U * 0.10, 0.055, 0.06, k.GILT.lightened(0.2)), 130.0, false))
	n.add_child(node("lotus_motes", func(k):
		for i in 14:
			var a := 2.39996 * i
			var r: float = edge.call(a) * (0.25 + 0.8 * fposmod(sin(i * 3.3) * 11.0, 1.0))
			k.bead(Vector3(sin(a) * r, 0.55 + 0.9 * fposmod(sin(i * 7.7) * 5.0, 1.0), cos(a) * r), 0.020, 0.024, Color("ffe9a0"), 8, i * 1.7), 60.0, false))
	return n
