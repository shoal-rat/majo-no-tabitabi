extends "res://systems/byways/props_coast.gd"
## props_west — things of the west: the ice thorn and what the stag leaves behind, a herb doctor's cart, the comb on which
## a bee tells the way, the hollow trees it may mean.

const ICE := Color("9fe2ff")
const HORN := Color("f4efe2")


# ---- the stag --------------------------------------------------------------------------------------------------------

## A splinter of ice as long as a hand, grown in at the foot of an antler ("Core" shines).
static func ice_thorn() -> Node3D:
	var n := Node3D.new()
	var core := MeshInstance3D.new()
	core.name = "Core"
	core.mesh = mesh("ice_thorn", func(k):
		for q in [[Vector3(0, 0, 0), Vector3(0.10, 0.27, -0.05), 0.050], [Vector3(-0.03, 0.02, 0.02), Vector3(-0.12, 0.17, 0.03), 0.034],
			[Vector3(0.02, 0.01, 0.03), Vector3(0.13, 0.12, 0.10), 0.030], [Vector3(-0.01, 0, -0.03), Vector3(-0.03, 0.15, -0.12), 0.026]]:
			var a: Vector3 = q[0]
			var b: Vector3 = q[1]
			var r: float = q[2]
			loft(k, [[a - (b - a) * 0.12, r * 0.6, r * 0.6, ICE, ICE], [a + (b - a) * 0.18, r, r * 0.9, ICE, ICE], [a + (b - a) * 0.7, r * 0.55, r * 0.5, ICE, ICE], [b, 0.002, 0.002, ICE, ICE]], 5, k.BRASS))
	core.material_override = lit(ICE, 0.5)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(core)
	return n


## melted 0-1, shine 0-1.
static func set_thorn(n: Node3D, melted: float, shine: float) -> void:
	var core := n.get_node("Core") as MeshInstance3D
	core.scale = Vector3.ONE * lerpf(1.0, 0.25, clampf(melted, 0.0, 1.0))
	(core.material_override as StandardMaterial3D).emission_energy_multiplier = 0.4 + 3.2 * shine


static func _tine(k, pts: Array, r0: float, r1: float) -> void:
	var rings: Array = []
	for i in pts.size():
		var t := float(i) / (pts.size() - 1)
		var c := HORN.darkened(0.16 * (1.0 - t)).lerp(Color("cfe6ee"), 0.35 * t)
		var r := lerpf(r0, r1, t)
		rings.append([pts[i], r, r * 0.9, c, c.darkened(0.12)])
	loft(k, rings, 8, k.SILK)


## A shed antler, white to the tips, a hand's breadth of frost still on it.
static func shed_antler() -> Node3D:
	return node("shed_antler", func(k):
		_tine(k, [Vector3(-0.42, 0.05, 0.02), Vector3(-0.30, 0.09, 0.0), Vector3(-0.10, 0.16, -0.06), Vector3(0.14, 0.19, -0.05), Vector3(0.36, 0.14, 0.05), Vector3(0.50, 0.05, 0.16)], 0.045, 0.012)
		_tine(k, [Vector3(-0.26, 0.10, 0.0), Vector3(-0.22, 0.17, 0.12), Vector3(-0.13, 0.20, 0.24)], 0.028, 0.006)
		_tine(k, [Vector3(-0.02, 0.18, -0.06), Vector3(0.02, 0.24, 0.07), Vector3(0.11, 0.25, 0.20)], 0.026, 0.006)
		_tine(k, [Vector3(0.18, 0.19, -0.04), Vector3(0.25, 0.27, -0.13), Vector3(0.34, 0.30, -0.22)], 0.024, 0.005)
		k.lathe(Vector3(-0.44, 0.05, 0.022), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.062, 0.004), Vector2(0.056, 0.026), Vector2(0.040, 0.034)]), HORN.darkened(0.2), 10, k.SILK, k.axis_basis(Vector3(-1, 0.3, 0).normalized())), 80.0)


## Grass frozen in a ring as wide as a turning stag, the hoofs still in it.
static func frost_ring() -> Node3D:
	return node("frost_ring", func(k):
		for i in 30:
			var a := TAU * i / 30.0
			var b := TAU * (i + 1) / 30.0
			var w := 0.18 + 0.10 * sin(i * 2.7)
			var w1 := 0.18 + 0.10 * sin((i + 1) * 2.7)
			var c := ICE.lerp(Color.WHITE, 0.55 + 0.2 * sin(i * 1.3))
			k.face(k.radial(a) * (1.05 - w) + U * 0.015, k.radial(b) * (1.05 - w1) + U * 0.015, k.radial(b) * (1.05 + w1) + U * 0.02, k.radial(a) * (1.05 + w) + U * 0.02, c, k.SILK)
		for i in 26:
			var a := i * 2.399
			var r := 0.95 + 0.24 * sin(i * 1.7)
			var p: Vector3 = k.radial(a) * r
			var h := 0.10 + 0.12 * absf(sin(i * 3.1))
			k.lathe(p, PackedVector2Array([Vector2(0.022, 0.0), Vector2(0.015, h * 0.6), Vector2(0.001, h)]), ICE.lightened(0.45), 5, k.BRASS, k.axis_basis((U + k.radial(a + 0.6) * 0.35).normalized()))
		for i in 7:
			var a := TAU * i / 7.0 + 0.2
			var p: Vector3 = k.radial(a) * 0.98 + U * 0.028
			for s in [-0.035, 0.035]:
				k.bead(p + k.radial(a + PI * 0.5) * 0.0 + k.radial(a) * s, 0.036, 0.008, Color("6f8aa0"), k.SILK), 60.0, false)


## A dead stem as high as a stag can reach, polished on one side, with ice where it rubbed.
static func rubbed_snag() -> Node3D:
	return node("rubbed_snag", func(k):
		var bark := Color("6d5f55")
		var rings: Array = []
		for i in 9:
			var t := i / 8.0
			rings.append([Vector3(0.10 * sin(t * 2.4), 2.55 * t - 0.15, 0.06 * t), lerpf(0.27, 0.13, t) + (0.16 * (1.0 - t * 7.0) if i == 0 else 0.0), lerpf(0.25, 0.12, t) + (0.15 if i == 0 else 0.0), bark, bark.darkened(0.12)])
		loft(k, rings, 12, WOOD, func(col: Color, j: int, w: float) -> Color:
			return Color("d9c19b") if j >= 3 and j <= 5 and absf(wrapf(w + 1.57, -PI, PI)) < 1.0 else col.darkened(0.10 * absf(sin(w * 4.0 + j))))
		for q in [[Vector3(0.12, 2.1, 0.02), Vector3(0.62, 2.62, 0.10)], [Vector3(0.05, 1.75, 0.0), Vector3(-0.46, 2.18, -0.16)]]:
			k.beam(q[0], q[1], 0.07, bark, WOOD)
		for i in 9:
			var y := 0.95 + 0.085 * i
			var x := 0.09 * sin(i * 2.1)
			k.lathe(Vector3(x + 0.07, y, 0.185 - 0.006 * i), PackedVector2Array([Vector2(0.020, 0.0), Vector2(0.012, 0.09), Vector2(0.001, 0.15 + 0.05 * sin(i * 1.7))]), ICE.lightened(0.3), 5, k.BRASS, k.axis_basis(Vector3(0.25 * sin(i), -0.8, 0.6).normalized())), 110.0)


# ---- the herb doctor -------------------------------------------------------------------------------------------------

## A chest of forty small drawers on two wheels, a striped cloth over it. goods: "" none | "powder" | "moss" (child Goods).
static func doctor_cart(goods = "") -> Node3D:
	var n := Node3D.new()
	n.add_child(node("doctor_cart", func(k):
		var red := Color("a8584a")
		for x in [-0.88, 0.88]:
			k.hoop(Vector3(x, 0.44, 0), 0.43, 0.055, BEAM.darkened(0.30), Basis(F, PI * 0.5), 22, WOOD)
			for i in 8:
				var a := TAU * i / 8.0
				k.beam(Vector3(x, 0.44, 0), Vector3(x, 0.44 + sin(a) * 0.41, cos(a) * 0.41), 0.030, BEAM.darkened(0.15), WOOD)
			k.lathe(Vector3(x - 0.05, 0.44, 0), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.075, 0.0), Vector2(0.075, 0.10), Vector2(0.004, 0.10)]), BRASS, 10, k.BRASS, Basis(F, -PI * 0.5))
		k.block(Vector3(0, 0.80, 0), Vector3(1.60, 0.80, 0.60), red, Basis.IDENTITY, WOOD)
		k.block(Vector3(0, 1.225, 0), Vector3(1.72, 0.05, 0.70), BEAM.lightened(0.05), Basis.IDENTITY, WOOD)
		for j in 4:
			for i in 7:
				var p := Vector3(-0.66 + 0.22 * i, 0.52 + 0.185 * j, 0.305)
				k.block(p, Vector3(0.196, 0.160, 0.020), Color("c98a5a").lightened(0.06 * sin(i * 2.0 + j)), Basis.IDENTITY, WOOD)
				k.block(p + Vector3(0, 0.030, 0.012), Vector3(0.100, 0.050, 0.004), PAPER)
				k.bead(p + Vector3(0, -0.035, 0.020), 0.015, 0.015, BRASS, k.BRASS)
		for x in [-0.70, 0.70]:      # shafts and legs
			k.beam(Vector3(x, 0.50, -0.25), Vector3(x * 0.8, 0.86, -1.30), 0.050, BEAM.darkened(0.2), WOOD)
			k.beam(Vector3(x, 0.42, 0.26), Vector3(x, 0.0, 0.28), 0.045, BEAM.darkened(0.25), WOOD)
		for x in [-0.80, 0.80]:
			for z in [-0.30, 0.30]:
				k.beam(Vector3(x, 1.22, z), Vector3(x, 2.22, z), 0.034, BEAM.darkened(0.1), WOOD)
		for i in 10:                # the cloth, pitched over a ridge, with a scalloped edge
			var x0 := -0.95 + 0.19 * i
			var x1 := x0 + 0.19
			var c: Color = k.CREAM if i % 2 else red.lightened(0.08)
			for s in [-1.0, 1.0]:
				k.face(Vector3(x0, 2.46, 0), Vector3(x1, 2.46, 0), Vector3(x1, 2.18, 0.50 * s), Vector3(x0, 2.18, 0.50 * s), c)
				k.face(Vector3(x0, 2.18, 0.50 * s), Vector3(x1, 2.18, 0.50 * s), Vector3(x1 - 0.03, 2.03, 0.52 * s), Vector3(x0 + 0.03, 2.03, 0.52 * s), c, k.SILK, 0.0, 0.04)
		k.beam(Vector3(-0.95, 2.45, 0), Vector3(0.95, 2.45, 0), 0.030, BEAM, WOOD)
		k.beam(Vector3(-0.82, 2.10, 0.30), Vector3(0.82, 2.10, 0.30), 0.016, k.ROPE)
		for i in 6:                 # herbs drying head down
			var p := Vector3(-0.68 + 0.27 * i, 2.09, 0.30)
			var c: Color = [Color("7f9a56"), Color("8e7fb4"), Color("a8a45c"), Color("6f8f6a"), Color("c77f6e"), Color("8aa07a")][i]
			k.cord(PackedVector3Array([p, p - U * 0.06]), 0.006, k.ROPE)
			for j in 9:
				var a := j * 0.7
				k.leaf(p - U * 0.06, (-U + k.radial(a) * 0.32).normalized() * (0.22 + 0.05 * sin(j * 1.9)), 0.045, c.lightened(0.10 * (j % 3)), k.radial(a))
		# on the counter: mortar, scale, a row of jars
		k.lathe(Vector3(-0.56, 1.25, 0.06), PackedVector2Array([Vector2(0.07, 0.0), Vector2(0.05, 0.03), Vector2(0.10, 0.12), Vector2(0.11, 0.17), Vector2(0.095, 0.17), Vector2(0.06, 0.08), Vector2(0.004, 0.07)]), Color("b9b2a6"), 14)
		k.beam(Vector3(-0.56, 1.33, 0.06), Vector3(-0.42, 1.56, 0.02), 0.030, Color("d8d2c6"))
		k.beam(Vector3(-0.20, 1.25, -0.05), Vector3(-0.20, 1.62, -0.05), 0.018, BRASS, k.BRASS)
		k.beam(Vector3(-0.38, 1.60, -0.05), Vector3(-0.02, 1.57, -0.05), 0.012, BRASS, k.BRASS)
		for q in [[-0.38, 1.60], [-0.02, 1.57]]:
			for s in [-1.0, 1.0]:
				k.cord(PackedVector3Array([Vector3(q[0], q[1], -0.05), Vector3(q[0] + 0.05 * s, q[1] - 0.20, -0.05)]), 0.003, BRASS, k.BRASS, 3)
			k.lathe(Vector3(q[0], q[1] - 0.215, -0.05), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.045, 0.004), Vector2(0.065, 0.020)]), BRASS, 12, k.BRASS)
		for i in 5:
			var p := Vector3(0.18 + 0.13 * i, 1.25, -0.16)
			var c: Color = [Color("d9b45a"), Color("7fa8b8"), Color("b06a5c"), Color("8fae6b"), Color("e6dcc6")][i]
			k.lathe(p, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.050, 0.0), Vector2(0.052, 0.12), Vector2(0.036, 0.15), Vector2(0.036, 0.17), Vector2(0.004, 0.17)]), c, 10, k.BRASS)
			k.lathe(p + U * 0.165, PackedVector2Array([Vector2(0.040, 0.0), Vector2(0.040, 0.025), Vector2(0.004, 0.030)]), Color("a9784c"), 8, WOOD), 120.0))
	if str(goods) != "":
		var g := node("doctor_goods_" + str(goods), func(k):
			if str(goods) == "powder":
				for i in 6:       # twists of paper with a red dab, stuck in a rack
					var p := Vector3(0.14 + 0.115 * i, 1.26, 0.16)
					k.lathe(p + U * 0.02, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.040, 0.13), Vector2(0.034, 0.135), Vector2(0.004, 0.145)]), PAPER, 8)
					k.bead(p + Vector3(0, 0.115, 0.036), 0.012, 0.012, Color("b8473f"))
				k.block(Vector3(0.43, 1.285, 0.16), Vector3(0.74, 0.020, 0.11), BEAM.darkened(0.1), Basis.IDENTITY, WOOD)
				_tine(k, [Vector3(0.08, 1.27, 0.27), Vector3(0.24, 1.33, 0.27), Vector3(0.46, 1.36, 0.25), Vector3(0.66, 1.31, 0.25)], 0.028, 0.008)
			else:
				for i in 2:
					var p := Vector3(0.26 + 0.30 * i, 1.25, 0.16)
					k.lathe(p, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.095, 0.0), Vector2(0.100, 0.18), Vector2(0.070, 0.22), Vector2(0.070, 0.245), Vector2(0.004, 0.245)]), Color("cfe6e2"), 14, k.BRASS)
					for j in 11:
						k.bead(p + k.radial(j * 2.4) * 0.101 + U * (0.03 + 0.013 * j), 0.020, 0.018, Color("7fb59a").lightened(0.12 * (j % 3)))
					k.lathe(p + U * 0.235, PackedVector2Array([Vector2(0.076, 0.0), Vector2(0.076, 0.03), Vector2(0.004, 0.036)]), Color("a9784c"), 10, WOOD), 60.0)
		g.name = "Goods"
		n.add_child(g)
		var l := word(G.t("byways.white_crown.sign." + str(goods)), 0.12, Color("5a2f28"), "title", 34.0)
		l.position = Vector3(0, 2.105, 0.528)
		n.add_child(l)
	return n
