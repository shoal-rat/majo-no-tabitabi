extends "res://systems/byways/props_beasts.gd"
## props_town — things of the byways in the City of Magic: Lotta's sewing table, the line for what the magpie brings,
## a job board, pictures in their frames, a jeweller's tray.

const Lens := preload("res://systems/camera/conversation.gd")
const SLATE_BLUE := Color("4f6fa0")
const ROSE := Color("c86f77")
const BRASS := Color("d9a653")


# ---- 9: the seamstress -----------------------------------------------------------------------------------------------

## A table under a striped shade: a sewing machine with its hand wheel, a dress half done, spools, a coin with a dent in it.
static func sewing_table() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("sewing_table", func(k):
		for x in [-0.74, 0.74]:
			for z in [-0.30, 0.30]:
				k.beam(Vector3(x, 0, z), Vector3(x * 0.96, 0.76, z * 0.9), 0.05, BEAM.darkened(0.12), WOOD)
			k.beam(Vector3(x, 0.20, -0.28), Vector3(x, 0.20, 0.28), 0.035, BEAM.darkened(0.2), WOOD)
		k.beam(Vector3(-0.72, 0.20, 0), Vector3(0.72, 0.20, 0), 0.035, BEAM.darkened(0.2), WOOD)
		for i in 4:
			k.block(Vector3(0, 0.785, -0.27 + 0.18 * i), Vector3(1.72, 0.045, 0.176), BEAM.lightened(0.05 * (i % 2)), Basis.IDENTITY, WOOD)
		# the machine: bed, pillar, arm, head with the needle, wheel
		k.block(Vector3(-0.34, 0.835, -0.02), Vector3(0.52, 0.055, 0.22), Color("3a3548"))
		k.lathe(Vector3(-0.14, 0.86, -0.02), PackedVector2Array([Vector2(0.070, 0.0), Vector2(0.050, 0.10), Vector2(0.055, 0.24), Vector2(0.004, 0.27)]), Color("3a3548"), 12)
		k.cord(PackedVector3Array([Vector3(-0.14, 1.07, -0.02), Vector3(-0.30, 1.105, -0.02), Vector3(-0.46, 1.095, -0.02), Vector3(-0.53, 1.06, -0.02)]), 0.046, Color("3a3548"), k.BASE, 10)
		k.lathe(Vector3(-0.53, 0.90, -0.02), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.032, 0.02), Vector2(0.036, 0.17), Vector2(0.004, 0.18)]), Color("3a3548"), 10)
		k.beam(Vector3(-0.53, 0.855, -0.02), Vector3(-0.53, 0.92, -0.02), 0.006, Color("eef2f6"), k.BRASS)
		k.hoop(Vector3(-0.055, 1.055, -0.02), 0.080, 0.014, BRASS, Basis(F, PI * 0.5), 18)
		for i in 4:
			var a := i * PI * 0.5 + 0.4
			k.beam(Vector3(-0.055, 1.055, -0.02), Vector3(-0.055, 1.055 + cos(a) * 0.075, -0.02 + sin(a) * 0.075), 0.010, BRASS, k.BRASS)
		for i in 5:
			k.bead(Vector3(-0.44 + 0.07 * i, 0.888, 0.095), 0.010, 0.006, BRASS, k.BRASS)
		# cloth over the edge
		for i in 9:
			var x0 := 0.08 + 0.075 * i
			var x1 := x0 + 0.075
			var w0 := 0.028 * sin(i * 1.9)
			var w1 := 0.028 * sin((i + 1) * 1.9)
			var tint: Color = SLATE_BLUE.lightened(0.10 if i % 2 else 0.0)
			k.face(Vector3(x0, 0.822 + absf(w0) * 0.5, -0.22), Vector3(x1, 0.822 + absf(w1) * 0.5, -0.22), Vector3(x1, 0.826, 0.375), Vector3(x0, 0.826, 0.375), tint)
			k.face(Vector3(x0, 0.826, 0.375), Vector3(x1, 0.826, 0.375), Vector3(x1, 0.36 - 0.05 * sin(i * 1.3), 0.40 + w1), Vector3(x0, 0.36 - 0.05 * sin((i - 1) * 1.3), 0.40 + w0), tint, k.SILK, 0.0, 0.05)
		k.cord(PackedVector3Array([Vector3(0.08, 0.50, 0.408), Vector3(0.30, 0.47, 0.42), Vector3(0.52, 0.50, 0.41), Vector3(0.755, 0.47, 0.42)]), 0.006, Color("fff3d6"))
		for i in 5:
			var c: Color = [ROSE, Color("e8b54a"), Color("6fa07a"), Color("f2e9d8"), Color("8b6fa8")][i]
			var p := Vector3(0.62 + 0.085 * (i % 2), 0.81, -0.24 + 0.085 * i)
			k.lathe(p, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.030, 0.0), Vector2(0.030, 0.010), Vector2(0.024, 0.012), Vector2(0.024, 0.060), Vector2(0.030, 0.062), Vector2(0.030, 0.072), Vector2(0.004, 0.072)]), c, 10)
		k.lathe(Vector3(0.18, 0.832, 0.20), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.026, 0.0), Vector2(0.026, 0.006), Vector2(0.004, 0.007)]), Color("c98a4c"), 12, k.BRASS)
		# the shade
		for x in [-0.80, 0.80]:
			k.beam(Vector3(x, 0, -0.40), Vector3(x, 2.25, -0.40), 0.05, BEAM.darkened(0.2), WOOD)
		for i in 10:
			var a := Vector3(-0.90 + 0.18 * i, 2.24, -0.44)
			var b := a + R * 0.18
			var c := Vector3(b.x, 1.98, 0.62)
			var e := Vector3(a.x, 1.98, 0.62)
			var col: Color = ROSE if i % 2 else k.CREAM
			k.face(a, b, c, e, col)
			k.face(e, c, c - U * (0.15 + 0.03 * (i % 2)) + R * -0.02, e - U * (0.15 + 0.03 * (i % 2)) + R * 0.02, col, k.SILK, 0.0, 0.04)
		for x in [-0.86, 0.86]:
			k.beam(Vector3(x, 1.72, -0.40), Vector3(x, 1.99, 0.58), 0.026, k.IRON), 110.0))
	# its posts are no wider than a hand: the lens of a talk is told of them
	for x in [-0.80, 0.80]:
		Lens.keep_off(n, Vector3(x, 1.28, -0.40))
	return n


## Eleven thimbles in a row on a strip of felt.
static func thimble_row(o = 11) -> Node3D:
	return node("thimble_row_%d" % int(o), func(k):
		k.block(Vector3(0, 0.005, 0), Vector3(1.06, 0.010, 0.13), Color("5b4a68"))
		for i in int(o):
			_thimble(k, Vector3(-0.45 + 0.09 * i, 0.010, 0.014 * sin(i * 2.0)), 0.9), 60.0)


## A line between two poles, for whatever the bird has picked up ("Goods": today's find, in a twist of paper).
static func lost_line() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("lost_line", func(k):
		for x in [-1.25, 1.25]:
			k.lathe(Vector3(x, 0, 0), PackedVector2Array([Vector2(0.18, 0.0), Vector2(0.15, 0.06), Vector2(0.055, 0.09), Vector2(0.032, 0.14), Vector2(0.028, 1.86), Vector2(0.004, 1.90)]), BEAM.darkened(0.15), 10, WOOD)
			k.bead(Vector3(x, 1.94, 0), 0.055, 0.055, BRASS, k.BRASS)
		k.swag(Vector3(-1.25, 1.80, 0), Vector3(1.25, 1.80, 0), 0.13, 0.010, k.ROPE)
		var y := func(x: float) -> float: return 1.80 - 0.13 * (1.0 - pow(x / 1.25, 2.0))
		# a glove, a stocking, a key, a spoon, half a pair of spectacles, a letter
		var peg := func(x: float): k.block(Vector3(x, y.call(x) + 0.006, 0), Vector3(0.018, 0.075, 0.024), k.CREAM, Basis.IDENTITY, WOOD)
		for x in [-0.98, -0.90]:
			peg.call(x)
		k.face(Vector3(-1.00, y.call(-1.0), 0.004), Vector3(-0.88, y.call(-0.88), 0.004), Vector3(-0.89, 1.52, 0.02), Vector3(-1.00, 1.52, 0.02), Color("8c4f58"), k.SILK, 0.0, 0.03)
		for i in 4:
			k.beam(Vector3(-0.985 + 0.028 * i, 1.53, 0.02), Vector3(-0.990 + 0.032 * i, 1.42 + 0.012 * absf(i - 1.5), 0.025), 0.024, Color("8c4f58"))
		k.beam(Vector3(-0.885, 1.60, 0.012), Vector3(-0.845, 1.52, 0.02), 0.024, Color("8c4f58"))
		peg.call(-0.62)
		k.cord(PackedVector3Array([Vector3(-0.62, y.call(-0.62), 0), Vector3(-0.625, 1.52, 0.012), Vector3(-0.615, 1.36, 0.0), Vector3(-0.55, 1.30, 0.0)]), 0.040, Color("e9dcc4"), k.BASE, 8)
		for i in 3:
			k.hoop(Vector3(-0.622, 1.58 - 0.07 * i, 0.008), 0.043, 0.008, SLATE_BLUE, Basis.IDENTITY, 10, k.BASE)
		peg.call(-0.32)
		k.beam(Vector3(-0.32, y.call(-0.32) - 0.02, 0), Vector3(-0.32, 1.50, 0), 0.004, k.ROPE)
		k.hoop(Vector3(-0.32, 1.465, 0), 0.034, 0.008, BRASS, Basis(R, PI * 0.5), 12)
		k.beam(Vector3(-0.32, 1.43, 0), Vector3(-0.32, 1.30, 0), 0.014, BRASS, k.BRASS)
		for i in 2:
			k.beam(Vector3(-0.32, 1.315 + 0.03 * i, 0), Vector3(-0.285, 1.315 + 0.03 * i, 0), 0.012, BRASS, k.BRASS)
		peg.call(0.62)
		k.face(Vector3(0.50, y.call(0.62) - 0.01, 0.006), Vector3(0.74, y.call(0.62) - 0.01, 0.006), Vector3(0.74, 1.51, 0.014), Vector3(0.50, 1.51, 0.014), PAPER, k.SILK, 0.0, 0.03)
		k.bead(Vector3(0.62, 1.595, 0.018), 0.018, 0.010, Color("a8433f"))
		peg.call(0.95)
		for s in [-1.0, 1.0]:
			k.hoop(Vector3(0.95 + s * 0.040, 1.56, 0.0), 0.034, 0.005, BRASS, Basis(R, PI * 0.5), 14)
		k.beam(Vector3(0.95, 1.56, 0), Vector3(0.95, y.call(0.95), 0), 0.004, k.ROPE)
		k.beam(Vector3(1.02, 1.57, 0.0), Vector3(1.09, 1.50, 0.0), 0.006, BRASS, k.BRASS), 110.0))
	var g := node("lost_line_find", func(k):
		k.block(Vector3(0.18, 1.685, 0), Vector3(0.018, 0.075, 0.024), k.CREAM, Basis.IDENTITY, WOOD)
		k.lathe(Vector3(0.18, 1.42, 0), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.075, 0.03), Vector2(0.088, 0.10), Vector2(0.040, 0.17), Vector2(0.022, 0.19), Vector2(0.060, 0.245), Vector2(0.004, 0.235)]), PAPER, 9)
		k.hoop(Vector3(0.18, 1.607, 0), 0.026, 0.006, SLATE_BLUE, Basis.IDENTITY, 10, k.BASE), 80.0)
	g.name = "Goods"
	n.add_child(g)
	return n


# ---- day work: the jeweller's tray -----------------------------------------------------------------------------------

const GEM := preload("res://systems/byways/gem.gdshader")
const CUTS := [[8, 1.0, 1.0], [4, 1.12, 0.86], [6, 0.92, 1.08], [12, 1.0, 0.82], [3, 1.12, 1.12]]      # sides, how wide, how deep
const TRAY := 0.92             # m above the ground
const LOOKS: Array[StringName] = [&"heat", &"wet", &"frost", &"dust", &"spark", &"gleam"]
## element → what it leaves on them (heat, wet, frost, dust, spark) and the burst it makes
const TEMPER := {"fire": [1.0, 0.0, 0.0, 0.0, 0.0, "embers"], "water": [0.0, 1.0, 0.0, 0.0, 0.0, "steam"], "wind": [0.0, 0.0, 0.0, 0.0, 0.0, "hit_wind"],
	"ice": [0.0, 0.2, 1.0, 0.0, 0.0, "hit_ice"], "thunder": [0.15, 0.3, 0.0, 0.0, 0.0, "spark"], "earth": [0.0, 0.0, 0.0, 1.0, 0.0, "earth"]}


## One cut stone: a point below, a girdle, a crown and a flat table (n sides, so wide, so deep).
static func _gem(i: int, tint: Color) -> MeshInstance3D:
	var cut: Array = CUTS[i]
	var n: int = cut[0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ring := func(j: int, s: int) -> Vector3:
		var p: Vector2 = [Vector2(0.0, -0.052), Vector2(0.074, 0.0), Vector2(0.070, 0.012), Vector2(0.044, 0.038), Vector2(0.0, 0.038)][j]
		var a := TAU * (s + 0.5) / n
		return Vector3(sin(a) * p.x * cut[1], p.y, cos(a) * p.x * cut[2])
	for j in 4:
		for s in n:
			for v in [ring.call(j, s), ring.call(j + 1, s), ring.call(j + 1, s + 1), ring.call(j, s), ring.call(j + 1, s + 1), ring.call(j, s + 1)]:
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Stone%d" % i
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = GEM
	m.set_shader_parameter("tint", Color.from_ok_hsl(tint.ok_hsl_h, tint.ok_hsl_s, clampf(tint.ok_hsl_l + 0.05 * sin(i * 2.4), 0.0, 1.0)))
	mi.material_override = m
	mi.visibility_range_end = 45.0
	return mi


## A jeweller's tray on a folding stand: black velvet in a brass rim, five stones of one kind in their claws ("Stone0" … "Stone4"),
## five price tags with nothing on them yet, his glass beside them. The origin is on the ground, the tray TRAY m above it.
static func stone_tray(tint := "#e0932e") -> Node3D:
	var n := Node3D.new()
	var tray := Node3D.new()
	tray.name = "Tray"
	tray.position.y = TRAY
	n.add_child(tray)
	n.add_child(node("stone_stand", func(k):
		for s in [-1.0, 1.0]:
			for q in [-1.0, 1.0]:
				k.beam(Vector3(0.50 * s - 0.03 * q, 0.0, 0.25 * q), Vector3(0.50 * s - 0.03 * q, TRAY - 0.05, -0.21 * q), 0.036, Color("6b4a36").lightened(0.05 * q), WOOD)
			k.bead(Vector3(0.50 * s, 0.45, 0.0), 0.022, 0.03, BRASS, k.BRASS)
			k.beam(Vector3(-0.57, TRAY - 0.045, 0.215 * s), Vector3(0.57, TRAY - 0.045, 0.215 * s), 0.040, Color("7a5640"), WOOD)
		k.beam(Vector3(-0.50, 0.24, 0.13), Vector3(0.50, 0.24, 0.13), 0.026, Color("6b4a36"), WOOD)
		k.block(Vector3(0, TRAY - 0.012, 0), Vector3(1.18, 0.024, 0.50), Color("8a6248"), Basis.IDENTITY, WOOD), 60.0))
	tray.add_child(node("stone_tray", func(k):
		k.block(Vector3(0, 0.016, 0), Vector3(1.10, 0.032, 0.40), Color("3a2a2e"), Basis.IDENTITY, WOOD)
		k.block(Vector3(0, 0.035, 0), Vector3(1.04, 0.010, 0.34), Color("241d2b"))
		for s in [-1.0, 1.0]:
			k.beam(Vector3(-0.55, 0.040, 0.20 * s), Vector3(0.55, 0.040, 0.20 * s), 0.016, BRASS, k.BRASS)
			k.beam(Vector3(0.55 * s, 0.040, -0.20), Vector3(0.55 * s, 0.040, 0.20), 0.016, BRASS, k.BRASS)
		for i in 5:
			var p := Vector3(-0.40 + 0.20 * i, 0.040, -0.04)
			k.hoop(p + U * 0.018, 0.036, 0.007, BRASS, Basis.IDENTITY, 14)
			for j in 4:
				var d: Vector3 = k.radial(TAU * j / 4.0 + 0.4)
				k.beam(p + d * 0.034 + U * 0.018, p + d * 0.062 + U * 0.056, 0.006, BRASS, k.BRASS)
			var tag := Basis(U, 0.10 * sin(i * 2.3)) * Basis(R, -0.42)
			k.block(p + Vector3(0, 0.026, 0.135), Vector3(0.105, 0.003, 0.058), PAPER, tag)
			k.beam(p + Vector3(0, 0.034, 0.110), p + Vector3(0.0, 0.026, 0.055), 0.003, Color("a8433f"))
		k.hoop(Vector3(0.69, 0.030, 0.06), 0.052, 0.010, BRASS, Basis(F, 0.10), 20)
		k.beam(Vector3(0.73, 0.026, 0.09), Vector3(0.83, 0.014, 0.17), 0.016, Color("4a3230"), WOOD), 60.0))
	for i in 5:
		var g := _gem(i, Color(tint))
		tray.add_child(g)
		g.position = Vector3(-0.40 + 0.20 * i, 0.100, -0.04)
		g.rotation = Vector3(0.10, 0.4 * i, 0.06 * sin(i * 2.0))
	return n


## How the stones of a tray look: all of them alike, only `false_one` can crack.
static func set_stones(tray: Node3D, look: PackedFloat32Array, false_one: int, crack: float) -> void:
	for i in 5:
		var m := (tray.get_node(NodePath("Tray/Stone%d" % i)) as MeshInstance3D).material_override as ShaderMaterial
		for j in LOOKS.size():
			m.set_shader_parameter(LOOKS[j], look[j])
		if i == false_one:
			m.set_shader_parameter("crack", crack)
			if crack > 0.0:
				m.set_shader_parameter("gleam", 0.0)


