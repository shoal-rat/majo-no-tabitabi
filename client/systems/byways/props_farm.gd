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
	float side = 1.0 - abs(UV.x - 0.5) * 2.0;
	float ends = smoothstep(0.0, 0.08, UV.y) * smoothstep(0.0, 0.12, 1.0 - UV.y);
	ALBEDO = vec3(0.78, 0.88, 1.0);
	ALPHA = drop * side * ends * 0.62;
}"""

static var _cloud_mat: StandardMaterial3D
static var _rain_mat: ShaderMaterial


## Round puffs grown into one body: every normal leans outwards from the middle of the whole, so the joints stay soft.
static func _puffs(k, list: Array, top: Color, under: Color) -> void:
	var lo := INF
	var hi := -INF
	for b in list:
		lo = minf(lo, b[1] - b[3] * 0.8)
		hi = maxf(hi, b[1] + b[3])
	for b in list:
		var c := Vector3(b[0], b[1], b[2])
		var r := float(b[3])
		var start: int = k._p.size()
		var nu := 14
		var nv := 9
		for j in nv + 1:
			var th := PI * j / nv
			for i in nu:
				var a := TAU * i / nu
				var n := Vector3(sin(th) * sin(a), cos(th), sin(th) * cos(a))
				var q := c + n * r * Vector3(1.0, 0.82 if n.y > 0.0 else 0.62, 1.0)
				var out := (n * 0.62 + (q - Vector3(0, (lo + hi) * 0.5, 0)).normalized() * 0.38).normalized()
				var h := smoothstep(0.02, 0.80, (q.y - lo) / (hi - lo))
				k.point(q, out, under.lerp(top, h), k.BASE, 0.0)
		for j in nv:
			for i in nu:
				var p0 := start + j * nu + i
				var p1 := start + j * nu + (i + 1) % nu
				k._tri.append_array(PackedInt32Array([p0, p1, p1 + nu, p0, p1 + nu, p0 + nu]))


static func _cloud(key: String, list: Array, top: Color, under: Color, reach: float) -> MeshInstance3D:
	if _cloud_mat == null:
		_cloud_mat = StandardMaterial3D.new()
		_cloud_mat.vertex_color_use_as_albedo = true
		_cloud_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		_cloud_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_cloud_mat.roughness = 1.0
		_cloud_mat.cull_mode = BaseMaterial3D.CULL_BACK
	var mi := node(key, func(k): _puffs(k, list, top, under), reach)
	mi.material_override = _cloud_mat
	return mi


## The tenth sheep.
static func cloudlet() -> Node3D:
	var n := Node3D.new()
	n.add_child(_cloud("cloudlet", [[0, 0, 0, 0.46], [0.44, -0.05, 0.08, 0.34], [-0.46, -0.06, 0.0, 0.33], [0.18, 0.20, -0.12, 0.33],
		[-0.20, 0.17, 0.12, 0.31], [0.74, -0.13, 0.02, 0.21], [-0.75, -0.13, 0.05, 0.20], [0.05, -0.08, 0.36, 0.26], [0.0, -0.09, -0.35, 0.25]], TOP, UNDER, 170.0))
	return n


## A rain cloud for one garden bed, with its rain (node "Rain", 4.6 m long, hidden until it falls).
static func raincloud() -> Node3D:
	var n := Node3D.new()
	n.add_child(_cloud("raincloud", [[0, 0, 0, 0.92], [0.86, -0.08, 0.16, 0.70], [-0.90, -0.10, 0.02, 0.68], [0.36, 0.40, -0.22, 0.64],
		[-0.40, 0.36, 0.20, 0.62], [1.46, -0.22, 0.05, 0.42], [-1.50, -0.24, 0.10, 0.40], [0.12, -0.12, 0.72, 0.54], [-0.05, -0.14, -0.70, 0.52]],
		Color("dfe6f4"), Color("6d76a6"), 200.0))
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


## A sheep that sat down under a tree when the rain came.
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
				k.beam(Vector3(s * 0.30, 0.0, z), Vector3(-s * 0.12, 0.66, z), 0.065, k.OAK, WOOD), 90.0)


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

## A bed of turned earth, 1.9 by 2.9 m, stones round it; "Soil" darkens as it drinks, "Sprouts" come up.
static func bed_plot() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("bed_plot", func(k):
		k.lathe(Vector3(0, -0.10, 0), PackedVector2Array([Vector2(1.0, 0.0), Vector2(0.93, 0.15), Vector2(0.72, 0.23), Vector2(0.35, 0.265), Vector2(0.002, 0.27)]), SOIL, 20, k.BASE, Basis.IDENTITY.scaled(Vector3(0.94, 1.0, 1.44)))
		for i in 5:
			var z := (i - 2) * 0.46
			k.cord(PackedVector3Array([Vector3(-0.62, 0.10, z), Vector3(-0.2, 0.185, z + 0.03), Vector3(0.25, 0.185, z - 0.02), Vector3(0.62, 0.10, z)]), 0.045, SOIL.darkened(0.14), k.BASE, 5)
		for i in 22:
			var a := TAU * i / 22.0
			var s := 0.8 + 0.35 * fposmod(sin(i * 7.3) * 9.1, 1.0)
			k.block(Vector3(sin(a) * 0.99, 0.02, cos(a) * 1.49), Vector3(0.24, 0.15, 0.17) * s, k.STONE.darkened(0.10 + 0.05 * (i % 3)), Basis(U, a + 0.3 * sin(i * 2.0)), ROCK)
		k.beam(Vector3(0.0, 0.05, 1.18), Vector3(0.0, 0.52, 1.22), 0.03, k.OAK)
		k.block(Vector3(0.0, 0.52, 1.235), Vector3(0.26, 0.16, 0.014), PAPER, Basis(R, -0.2)), 110.0))
	var soil := MeshInstance3D.new()
	soil.name = "Soil"
	soil.mesh = mesh("bed_soil", func(k):
		k.lathe(Vector3(0, -0.085, 0), PackedVector2Array([Vector2(0.95, 0.03), Vector2(0.88, 0.17), Vector2(0.68, 0.245), Vector2(0.33, 0.28), Vector2(0.002, 0.285)]), Color.WHITE, 20, k.BASE, Basis.IDENTITY.scaled(Vector3(0.94, 1.0, 1.44))))
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.23, 0.13, 0.12, 0.0)
	soil.material_override = m
	soil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	soil.visibility_range_end = 90.0
	n.add_child(soil)
	var up := node("bed_sprouts", func(k):
		for i in 20:
			var p := Vector3(((i % 4) - 1.5) * 0.33 + 0.05 * sin(i * 3.0), 0.155, (int(i / 4.0) - 2) * 0.46 + 0.05 * cos(i * 2.0))
			for s in [-1.0, 1.0]:
				k.leaf(p, Vector3(s * 0.085, 0.13, 0.02 * s), 0.035, k.LIME), 60.0, false)
	up.name = "Sprouts"
	n.add_child(up)
	return n


static func bed_flowers(col: Color) -> Node3D:
	var n := node("bed_flowers_" + col.to_html(false), func(k):
		for i in 11:
			var a := 2.39996 * i
			var r := 0.86 * sqrt((i + 0.4) / 11.0)
			k.flowers(Vector3(sin(a) * r * 0.85, 0.10, cos(a) * r * 1.35), 0.95 + 0.25 * sin(i * 2.7), i, col.lightened(0.10 * (i % 3))), 120.0)
	return n


## What comes up when it stays dry: cushions of thyme, and nobody planted them.
static func bed_thyme() -> Node3D:
	return node("bed_thyme", func(k):
		for i in 26:
			var a := 2.39996 * i
			var r := 1.05 * sqrt((i + 0.4) / 26.0)
			var p := Vector3(sin(a) * r * 0.95, 0.10, cos(a) * r * 1.45)
			k.bead(p, 0.24, 0.13, Color("5d7f52").lightened(0.06 * (i % 3)), k.GREEN, 0.05)
			for j in 9:
				var q := p + Vector3(sin(j * 2.4) * 0.15, 0.115 + 0.03 * sin(j * 1.9), cos(j * 2.4) * 0.15)
				k.bead(q, 0.032, 0.035, Color("b98adf") if (i + j) % 4 else Color("e3b6ee"), k.GREEN, 0.3), 90.0)


## The hollow that kept the water: a pond with lotus.
static func lotus_pool() -> Node3D:
	var n := Node3D.new()
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = mesh("lotus_water", func(k):
		var prof := PackedVector2Array([Vector2(6.4, -0.03), Vector2(5.6, 0.0), Vector2(0.002, 0.0)])
		k.lathe(Vector3.ZERO, prof, Color.WHITE, 40))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.13, 0.36, 0.42, 0.90)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic = 0.25
	water.material_override = m
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.visibility_range_end = 220.0
	n.add_child(water)
	n.add_child(node("lotus", func(k):
		for i in 34:
			var a := 2.39996 * i + 0.3
			var r := 5.3 * sqrt((i + 0.5) / 34.0)
			var p := Vector3(sin(a) * r, 0.025, cos(a) * r)
			var s := 0.34 + 0.22 * fposmod(sin(i * 5.1) * 17.0, 1.0)
			var start: int = k._p.size()
			k.point(p + U * 0.01, U, k.LEAF.lightened(0.10), k.BASE, 0.0)
			for j in 13:
				var b := 0.35 + (TAU - 0.7) * j / 12.0 + a
				k.point(p + Vector3(sin(b) * s, 0.028, cos(b) * s), U, k.LEAF.darkened(0.06 * (j % 2)), k.BASE, 0.0)
			for j in 12:
				k._tri.append_array(PackedInt32Array([start, start + j + 1, start + j + 2]))
			if i % 4 == 0:
				var c := p + Vector3(0.1, 0.05, 0.05)
				for ring in 3:
					for j in 7:
						var b := TAU * j / 7.0 + ring * 0.45
						var d := Vector3(sin(b), 0.55 + ring * 0.75, cos(b)).normalized()
						k.leaf(c, d * (0.27 - ring * 0.035), 0.075, Color("f7b9cf").lerp(Color("fff0f4"), ring * 0.4), d)
				k.bead(c + U * 0.07, 0.045, 0.05, k.GILT.lightened(0.2)), 130.0, false))
	return n
