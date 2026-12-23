extends "res://systems/byways/props_beasts.gd"
## props_night — what the two keepers across the valley talk with: a lamp with a shutter, the board of its words, the light
## as it is seen from the other mountain, an oil can, the deaf keeper's hut; and the fishing things of the cliff above the
## clouds.

const Flash := preload("res://systems/byways/flash.gd")
const SEA_IRON := Color("4f6f72")
const BRASS := Color("d8a24a")

const FAR := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.70, 0.34, 1.0);
uniform float k = 0.0;
void vertex() {
	// it never gets smaller on the screen than a lamp one can still read
	float far = length(MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD);
	VERTEX *= clamp(far * 0.021, 0.34, 26.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float core = smoothstep(0.20, 0.06, r);
	float halo = pow(max(0.0, 1.0 - r), 2.8);
	float cross_ = pow(max(0.0, 1.0 - abs(p.y) * 9.0), 2.0) * pow(max(0.0, 1.0 - abs(p.x)), 2.0);
	ALBEDO = (mix(color.rgb, vec3(1.0, 0.95, 0.82), core) * (core * 1.5 + halo * 0.55) + color.rgb * cross_ * 0.22) * k;
}"""

static var _far_shader: Shader


## A light as it is seen from across a valley: a point with a glow, the same size on the screen however far it is.
static func far_light() -> MeshInstance3D:
	if _far_shader == null:
		_far_shader = Shader.new()
		_far_shader.code = FAR
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = _far_shader
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -14.0, Vector3.ONE * 28.0)
	return mi


static func set_far(n: MeshInstance3D, k: float) -> void:
	n.visible = k > 0.01
	(n.material_override as ShaderMaterial).set_shader_parameter("k", k)


## The lamp: a drum on three legs, a glass towards +z behind five slats ("Slats"), a lever at its side ("Lever").
static func signal_lamp() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("signal_lamp", func(k):
		for i in 3:
			var a := TAU * i / 3.0 + PI * 0.5
			k.beam(k.radial(a) * 0.52, Vector3(0, 1.10, 0) + k.radial(a) * 0.10, 0.055, k.IRON)
			k.bead(k.radial(a) * 0.52, 0.045, 0.03, k.IRON)
		k.hoop(U * 0.52, 0.30, 0.025, k.IRON, Basis.IDENTITY, 14)
		k.lathe(U * 1.06, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.17, 0.0), Vector2(0.13, 0.08), Vector2(0.004, 0.09)]), BRASS, 14, k.BRASS)
		var along := Basis(R, PI * 0.5)       # the drum lies along z
		k.lathe(Vector3(0, 1.42, -0.26), PackedVector2Array([Vector2(0.004, -0.03), Vector2(0.20, -0.02), Vector2(0.27, 0.05), Vector2(0.285, 0.46), Vector2(0.315, 0.48), Vector2(0.315, 0.54), Vector2(0.262, 0.54), Vector2(0.255, 0.36)]), SEA_IRON, 24, k.BASE, along)
		for z in [-0.18, 0.12]:
			k.hoop(Vector3(0, 1.42, z), 0.287, 0.018, BRASS, along, 24, k.BRASS)
		k.hoop(Vector3(0, 1.42, 0.27), 0.318, 0.022, BRASS, along, 24, k.BRASS)
		k.lathe(Vector3(0, 1.66, -0.05), PackedVector2Array([Vector2(0.09, 0.0), Vector2(0.08, 0.14), Vector2(0.13, 0.17), Vector2(0.10, 0.22), Vector2(0.004, 0.25)]), SEA_IRON.darkened(0.12), 14)
		k.lathe(Vector3(-0.20, 1.14, -0.10), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.075, 0.0), Vector2(0.085, 0.13), Vector2(0.03, 0.17), Vector2(0.004, 0.17)]), BRASS.darkened(0.1), 12, k.BRASS), 90.0))
	var glass := MeshInstance3D.new()
	glass.name = "Glass"
	glass.mesh = mesh("signal_glass", func(k):
		k.lathe(Vector3(0, 1.42, 0.13), PackedVector2Array([Vector2(0.255, 0.0), Vector2(0.20, 0.035), Vector2(0.10, 0.055), Vector2(0.001, 0.062)]), Color.WHITE, 20, k.BASE, Basis(R, PI * 0.5)))
	glass.material_override = TrialSculpt.glow_material(Color("#ffb75e"), 0.3)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(glass)
	var slats := Node3D.new()
	slats.name = "Slats"
	for i in 5:
		var y := -0.20 + 0.10 * i
		var half := sqrt(maxf(0.0, 0.255 * 0.255 - y * y))
		var s := node("signal_slat_%d" % i, func(k): k.block(Vector3.ZERO, Vector3(half * 2.0, 0.108, 0.008), SEA_IRON.darkened(0.25)), 90.0)
		s.position = Vector3(0, 1.42 + y, 0.245)
		slats.add_child(s)
	n.add_child(slats)
	var lever := node("signal_lever", func(k):
		k.beam(Vector3.ZERO, Vector3(0, -0.34, -0.05), 0.024, BRASS, k.BRASS)
		k.bead(Vector3(0, -0.36, -0.052), 0.034, 0.040, Color("8a5a3c")), 60.0)
	lever.name = "Lever"
	lever.position = Vector3(0.33, 1.46, 0.10)
	n.add_child(lever)
	return n


## Its shutter: 0 shut … 1 open.
static func set_lamp(n: Node3D, k: float) -> void:
	var slats := n.get_node_or_null("Slats")
	if slats == null:
		return
	for s in slats.get_children():
		(s as Node3D).rotation.x = k * 1.42
	(n.get_node("Lever") as Node3D).rotation.x = k * 0.7
	TrialSculpt.set_glow((n.get_node("Glass") as MeshInstance3D).material_override, lerpf(0.35, 2.4, k))


## The slate with the eight words the lamps know: each with its long and short lights. "soup": somebody has added a ninth.
static func sign_board(more = "") -> Node3D:
	var n := Node3D.new()
	n.add_child(node("sign_board", func(k):
		for x: float in [-0.58, 0.58]:
			k.beam(Vector3(x, -0.1, 0), Vector3(x, 1.72, 0), 0.07, BEAM.darkened(0.12), WOOD)
			k.beam(Vector3(x, 0.72, -0.02), Vector3(x, 0.0, -0.42), 0.05, BEAM.darkened(0.18), WOOD)
		k.block(Vector3(0, 1.16, 0.0), Vector3(1.10, 0.98, 0.045), Color("46545c"), Basis.IDENTITY, ROCK)
		for q in [[Vector3(0, 1.67, 0), Vector3(1.24, 0.07, 0.085)], [Vector3(0, 0.65, 0), Vector3(1.24, 0.07, 0.085)]]:
			k.block(q[0], q[1], BEAM, Basis.IDENTITY, WOOD)
		k.block(Vector3(-0.40, 0.70, 0.075), Vector3(0.10, 0.018, 0.018), Color("f4efe2"))
		for i in Flash.ORDER.size():
			var y := 1.555 - 0.112 * i
			var x := 0.0
			for c in Flash.WORDS[Flash.ORDER[i]]:
				var w := 0.115 if c == "-" else 0.036
				k.block(Vector3(x + w * 0.5, y, 0.027), Vector3(w, 0.034, 0.006), Color("f4efe2"))
				x += w + 0.045, 60.0))
	if str(more) == "soup":
		n.add_child(node("sign_soup", func(k):
			var x := 0.06
			for w: float in [0.026, 0.026, 0.080, 0.026]:
				k.block(Vector3(x + w * 0.5, 0.708, 0.027), Vector3(w, 0.024, 0.006), Color("ffe3a8"), Basis(F, 0.03))
				x += w + 0.032, 40.0))
		var s := word(G.t("byways.sign.soup"), 0.060, Color("ffe3a8"), "title", 14.0)
		s.position = Vector3(-0.30, 0.710, 0.028)
		n.add_child(s)
	for i in Flash.ORDER.size():
		var l := word(G.t("byways.sign." + str(Flash.ORDER[i])), 0.082, Color("f4efe2"), "title", 16.0)
		l.position = Vector3(-0.47, 1.555 - 0.112 * i, 0.028)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		n.add_child(l)
	return n


## A can of lamp oil with a long spout.
static func oil_can() -> Node3D:
	return node("oil_can", func(k):
		var tin := Color("b8503f")
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.13, 0.0), Vector2(0.135, 0.22), Vector2(0.05, 0.32), Vector2(0.045, 0.37), Vector2(0.004, 0.37)]), tin, 16, k.BRASS)
		k.cord(PackedVector3Array([Vector3(0.11, 0.08, 0), Vector3(0.22, 0.16, 0), Vector3(0.27, 0.34, 0), Vector3(0.33, 0.40, 0)]), 0.017, tin.lightened(0.1), k.BRASS, 7)
		k.cord(PackedVector3Array([Vector3(-0.12, 0.20, 0), Vector3(-0.20, 0.30, 0), Vector3(-0.12, 0.40, 0), Vector3(-0.03, 0.36, 0)]), 0.012, k.IRON, k.BASE, 6)
		k.hoop(U * 0.12, 0.136, 0.03, Color("f0dfba"), Basis.IDENTITY, 16, k.BASE), 60.0)


## The deaf keeper's hut: stone to the sill, boards above, turf on the roof; its door and lit window look to +z.
static func far_hut() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("far_hut", func(k):
		var stone := Color("9c968a")
		for j in 9:                          # the foot reaches down the slope
			var y := -1.9 + 0.36 * j
			for i in 16:
				var side := i / 4
				var t := (i % 4 + 0.5 + (0.25 if j % 2 else -0.25)) / 4.0 - 0.5
				var p: Vector3 = [Vector3(t * 2.9, y, 1.16), Vector3(t * 2.9, y, -1.16), Vector3(1.42, y, t * 2.4), Vector3(-1.42, y, t * 2.4)][side]
				if side == 0 and j > 4 and p.x > 0.05 and p.x < 1.0:
					continue
				k.block(p, Vector3(0.74 if side < 2 else 0.34, 0.35, 0.34 if side < 2 else 0.62), stone.darkened(0.16 * absf(sin(i * 2.7 + j * 1.9))).lerp(k.MOSS, 0.25 if j < 6 and (i + j) % 5 == 0 else 0.0), Basis(U, 0.05 * sin(i * 3.1 + j)), ROCK, 0.10)
		for s: float in [-1.0, 1.0]:
			for i in 11:
				var x := -1.36 + 0.272 * i
				if s > 0.0 and x > 0.10 and x < 0.96:
					continue
				var hi := 2.05
				k.block(Vector3(x, 1.24 + (hi - 1.24) * 0.5, 1.10 * s), Vector3(0.265, hi - 1.20, 0.07), GREYED.darkened(0.10 * absf(sin(i * 1.7))), Basis.IDENTITY, WOOD)
			for i in 9:                      # gables
				var z := -1.0 + 0.25 * i
				var hi := 2.05 + 0.78 * (1.0 - absf(z) / 1.18)
				k.block(Vector3(1.36 * s, 1.20 + (hi - 1.20) * 0.5, z), Vector3(0.07, hi - 1.20, 0.245), GREYED.darkened(0.10 * absf(sin(i * 2.3))), Basis.IDENTITY, WOOD)
		k.block(Vector3(0.53, 0.86, 1.13), Vector3(0.80, 1.90, 0.07), Color("5f7f86"), Basis.IDENTITY, WOOD)     # the door
		for y in [0.35, 1.45]:
			k.block(Vector3(0.53, y, 1.175), Vector3(0.70, 0.08, 0.03), k.IRON)
		k.bead(Vector3(0.24, 0.90, 1.20), 0.035, 0.035, BRASS, k.BRASS)
		for x: float in [0.05, 1.01]:
			k.block(Vector3(x, 0.90, 1.13), Vector3(0.18, 2.00, 0.20), BEAM.darkened(0.1), Basis.IDENTITY, WOOD)
		k.block(Vector3(0.53, 1.90, 1.14), Vector3(1.14, 0.12, 0.22), BEAM.darkened(0.1), Basis.IDENTITY, WOOD)
		k.block(Vector3(0.53, -0.16, 1.45), Vector3(1.15, 0.14, 0.62), stone.lightened(0.08), Basis.IDENTITY, ROCK)
		k.block(Vector3(-0.72, 1.18, 1.17), Vector3(0.88, 0.07, 0.16), BEAM, Basis.IDENTITY, WOOD)             # the sill
		for q in [[Vector3(-0.72, 1.92, 1.16), Vector3(0.88, 0.07, 0.10)], [Vector3(-1.13, 1.55, 1.16), Vector3(0.07, 0.72, 0.10)], [Vector3(-0.31, 1.55, 1.16), Vector3(0.07, 0.72, 0.10)], [Vector3(-0.72, 1.55, 1.17), Vector3(0.04, 0.68, 0.05)], [Vector3(-0.72, 1.55, 1.17), Vector3(0.80, 0.04, 0.05)]]:
			k.block(q[0], q[1], BEAM, Basis.IDENTITY, WOOD)
		for s: float in [-1.0, 1.0]:              # turf: a thick soft roof with grass along the eaves
			var tilt := Basis(R, 0.60 * s)
			k.block(Vector3(0, 2.44, 0.66 * s), Vector3(3.22, 0.07, 1.62), BEAM.darkened(0.2), tilt, WOOD)
			for i in 7:
				k.block(Vector3(-1.38 + 0.46 * i, 2.54 + 0.01 * (i % 2), 0.66 * s), Vector3(0.47, 0.15, 1.60), Color("7f9a55").darkened(0.10 * absf(sin(i * 2.2 + s))), tilt, k.BASE)
			for i in 26:
				var p := Vector3(-1.55 + 0.124 * i, 2.06, 1.36 * s)
				k.leaf(p, Vector3(0.05 * sin(i * 1.9), 0.16 + 0.08 * absf(sin(i * 2.7)), 0.05 * s), 0.05, Color("93ad5e").lightened(0.1 * (i % 3)), Vector3(0, 0, s))
		k.block(Vector3(0, 2.96, 0), Vector3(3.26, 0.12, 0.30), Color("73904c"))
		k.lathe(Vector3(-0.85, 2.55, -0.45), PackedVector2Array([Vector2(0.20, 0.0), Vector2(0.17, 0.95), Vector2(0.21, 0.98), Vector2(0.21, 1.08), Vector2(0.10, 1.08)]), stone.darkened(0.1), 9, ROCK), 260.0))
	var win := MeshInstance3D.new()
	win.name = "Window"
	win.mesh = mesh("far_hut_window", func(k): k.block(Vector3(-0.72, 1.55, 1.12), Vector3(0.78, 0.68, 0.02), Color.WHITE))
	win.material_override = TrialSculpt.glow_material(Color("#ffb75e"), 0.9)
	win.visibility_range_end = 400.0
	win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(win)
	var sheet := node("far_hut_note", func(k): k.block(Vector3.ZERO, Vector3(0.44, 0.34, 0.008), PAPER, Basis(F, -0.04)), 40.0)
	sheet.position = Vector3(0.55, 1.28, 1.20)
	n.add_child(sheet)
	var l := word(G.t("byways.good_night.notice"), 0.052, INK, "title", 14.0)
	l.position = Vector3(0.55, 1.28, 1.208)
	l.rotation.z = -0.04
	n.add_child(l)
	return n


## A crate with a teapot made from an oil can and two tin cups; "Goods" is the full one.
static func keeper_tray() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("keeper_tray", func(k):
		for i in 4:
			k.block(Vector3(0, 0.05 + 0.115 * i, 0), Vector3(0.62, 0.095, 0.44), BEAM.darkened(0.10 * absf(sin(i * 2.0))), Basis.IDENTITY, WOOD)
		k.block(Vector3(0, 0.47, 0), Vector3(0.68, 0.03, 0.50), BEAM.lightened(0.08), Basis.IDENTITY, WOOD)
		var tin := Color("b8503f")
		k.lathe(Vector3(-0.15, 0.485, -0.02), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.095, 0.0), Vector2(0.100, 0.15), Vector2(0.045, 0.22), Vector2(0.050, 0.25), Vector2(0.004, 0.27)]), tin, 16, k.BRASS)
		k.cord(PackedVector3Array([Vector3(-0.06, 0.53, -0.02), Vector3(0.02, 0.59, -0.02), Vector3(0.05, 0.70, -0.02)]), 0.013, tin.lightened(0.1), k.BRASS, 7)
		k.cord(PackedVector3Array([Vector3(-0.24, 0.62, -0.02), Vector3(-0.31, 0.68, -0.02), Vector3(-0.27, 0.76, -0.02), Vector3(-0.19, 0.74, -0.02)]), 0.010, k.IRON, k.BASE, 6)
		k.lathe(Vector3(0.24, 0.485, 0.14), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.038, 0.0), Vector2(0.044, 0.085), Vector2(0.038, 0.085), Vector2(0.034, 0.01), Vector2(0.004, 0.01)]), Color("cfd6d4"), 12, k.BRASS), 50.0))
	var cup := node("keeper_cup", func(k):
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.038, 0.0), Vector2(0.044, 0.085), Vector2(0.040, 0.085), Vector2(0.038, 0.070), Vector2(0.004, 0.070)]), Color("cfd6d4"), 12, k.BRASS)
		k.lathe(U * 0.071, PackedVector2Array([Vector2(0.039, 0.0), Vector2(0.002, 0.001)]), Color("9a5a34"), 12, k.BRASS), 40.0)
	cup.name = "Goods"
	cup.position = Vector3(0.12, 0.485, 0.06)
	n.add_child(cup)
	return n


# ---- the cliff above the clouds --------------------------------------------------------------------------------------

## A rod in a forked branch, its tip out over the edge (+z). "Rod" leans about x, "Rod/Tip" is where the line starts.
static func rod_rest() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("rod_rest", func(k):
		var bark := Color("7a6656")
		loft(k, [[Vector3(0, -0.4, 0), 0.075, 0.075, bark, bark], [Vector3(0.02, 0.45, 0), 0.055, 0.055, bark, bark], [Vector3(0, 0.80, 0), 0.050, 0.050, bark, bark]], 8, WOOD)
		for s: float in [-1.0, 1.0]:
			k.beam(Vector3(0, 0.76, 0), Vector3(0.13 * s, 1.00, 0), 0.040, bark, WOOD)
		k.lathe(Vector3(0, -0.02, -1.02), PackedVector2Array([Vector2(0.30, -0.1), Vector2(0.26, 0.10), Vector2(0.12, 0.20), Vector2(0.004, 0.22)]), Color("a59d90"), 9, ROCK), 70.0))
	var rod := Node3D.new()
	rod.name = "Rod"
	rod.position = Vector3(0, 0.88, 0)
	rod.add_child(node("rod_pole", func(k):
		var cane := Color("c79a56")
		k.cord(PackedVector3Array([Vector3(0, -0.62, -1.05), Vector3(0, 0, 0), Vector3(0, 0.62, 1.05), Vector3(0, 1.02, 1.85), Vector3(0, 1.22, 2.45)]), 0.021, cane, WOOD, 7)
		for t in [0.0, 0.28, 0.62, 1.05]:
			k.hoop(Vector3(0, 0.59 * t, t), 0.024, 0.030, Color("8a5a3c"), Basis(Quaternion(U, Vector3(0, 0.51, 0.86).normalized())), 8)
		k.lathe(Vector3(0.05, -0.34, -0.60), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.085, 0.0), Vector2(0.085, 0.012), Vector2(0.04, 0.016), Vector2(0.04, 0.05), Vector2(0.085, 0.054), Vector2(0.085, 0.066), Vector2(0.004, 0.07)]), BRASS, 14, k.BRASS, Basis(F, -PI * 0.5))
		k.cord(PackedVector3Array([Vector3(0, 1.22, 2.45), Vector3(0, 1.17, 2.50)]), 0.004, INK, k.BASE, 4)
		k.lathe(Vector3(0, 1.09, 2.50), PackedVector2Array([Vector2(0.042, 0.0), Vector2(0.034, 0.03), Vector2(0.020, 0.070), Vector2(0.004, 0.080)]), BRASS, 12, k.BRASS), 90.0))
	var tip := Node3D.new()
	tip.name = "Tip"
	tip.position = Vector3(0, 1.22, 2.45)
	rod.add_child(tip)
	n.add_child(rod)
	return n


## A left glove, wet.
static func lost_glove() -> Node3D:
	return node("lost_glove", func(k):
		var wool := Color("5c86a8")
		loft(k, [[Vector3(0, 0.0, 0), 0.075, 0.045, wool.darkened(0.2), wool.darkened(0.2)], [Vector3(0, -0.10, 0), 0.080, 0.048, wool, wool], [Vector3(0, -0.24, 0), 0.105, 0.050, wool, wool], [Vector3(0, -0.34, 0), 0.090, 0.040, wool, wool]], 12, k.SILK)
		for i in 4:
			var x := -0.066 + 0.044 * i
			k.cord(PackedVector3Array([Vector3(x, -0.31, 0), Vector3(x * 1.2, -0.43 - 0.03 * sin(PI * (i + 0.5) / 4.0), 0.01)]), 0.024, wool.darkened(0.04 * i), k.SILK, 7)
		k.cord(PackedVector3Array([Vector3(0.09, -0.20, 0), Vector3(0.15, -0.27, 0.01), Vector3(0.16, -0.33, 0.01)]), 0.026, wool, k.SILK, 7)
		k.hoop(Vector3(0, -0.02, 0), 0.080, 0.045, Color("f0dfba"), Basis.IDENTITY, 12), 60.0)


## An open umbrella, handle up: it does not want to come.
static func lost_umbrella() -> Node3D:
	return node("lost_umbrella", func(k):
		var red := Color("c9473f")
		var top := Vector3(0, -1.05, 0)
		k.cord(PackedVector3Array([Vector3(0.10, -0.10, 0), Vector3(0.09, -0.02, 0), Vector3(0.04, 0.0, 0), Vector3(0, -0.06, 0), Vector3(0, -1.16, 0)]), 0.013, Color("6a4a34"), WOOD, 7)
		for i in 8:
			var a := TAU * i / 8.0
			var b := TAU * (i + 1) / 8.0
			var c := red if i % 2 else red.lightened(0.22)
			for j in 4:
				var u := j / 4.0
				var v := (j + 1) / 4.0
				var pt := func(t: float, w: float) -> Vector3: return top + k.radial(w) * (0.66 * sin(t * PI * 0.5)) + U * (0.40 * (1.0 - cos(t * PI * 0.5)))
				k.face(pt.call(u, a), pt.call(u, b), pt.call(v, b), pt.call(v, a), c.darkened(0.05 * j), k.SILK)
				k.face(pt.call(u, b), pt.call(u, a), pt.call(v, a), pt.call(v, b), c.darkened(0.16 + 0.03 * j), k.SILK)
			k.cord(PackedVector3Array([Vector3(0, -0.72, 0), top + k.radial(a) * 0.46 + U * 0.17]), 0.006, k.IRON, k.BASE, 4), 90.0)


## A sentence that was said once: its words hang on a string, with what the sea has grown on them.
static func said(key := "") -> Node3D:
	var n := Node3D.new()
	var t := G.t(key)
	var w := 0.27
	var wide := w * (t.length() - 1)
	n.add_child(node("said_string_%d" % t.length(), func(k):
		k.cord(PackedVector3Array([Vector3(-wide * 0.5 - 0.12, -0.28, 0), Vector3(0, 0.0, 0), Vector3(wide * 0.5 + 0.12, -0.28, 0)]), 0.006, Color("ece2cc"), k.BASE, 5)
		k.cord(PackedVector3Array([Vector3(-wide * 0.5 - 0.12, -0.28, 0), Vector3(0, -0.33, 0), Vector3(wide * 0.5 + 0.12, -0.28, 0)]), 0.006, Color("ece2cc"), k.BASE, 5)
		for i in 9:
			k.bead(Vector3(wide * (0.5 * sin(i * 2.7)), -0.42 - 0.07 * absf(sin(i * 1.3)), 0.014), 0.016, 0.012, Color("d9d2c0").darkened(0.1 * (i % 3)), ROCK)
		for i in 3:
			k.leaf(Vector3(wide * (0.4 * sin(i * 4.1 + 1.0)), -0.52, 0.0), Vector3(0.03 * sin(i * 3.0), -0.20, 0), 0.03, Color("5f7f4a"), F), 60.0))
	for i in t.length():
		for s: float in [1.0, -1.0]:
			var l := word(t[i], 0.27, Color("3f5f7a"), "title", 60.0)
			l.outline_size = 10
			l.outline_modulate = Color("f8eed8")
			l.position = Vector3((-wide * 0.5 + w * i) * s, -0.47 - 0.02 * sin(i * 2.1), 0.012 * s)
			l.rotation = Vector3(0, 0.0 if s > 0.0 else PI, 0.06 * sin(i * 1.7) * s)
			n.add_child(l)
	return n


## The old man's shelf: a plank on two stones with what came up and has not been fetched, each with its label.
static func lost_shelf() -> Node3D:
	return node("lost_shelf", func(k):
		for x: float in [-0.72, 0.72]:
			for j in 3:
				k.block(Vector3(x + 0.02 * sin(j * 2.0 + x), 0.08 + 0.17 * j, 0), Vector3(0.34 - 0.03 * j, 0.165, 0.30), Color("a59d90").darkened(0.08 * j), Basis(U, 0.2 * sin(j * 3.0 + x)), ROCK, 0.12)
		k.block(Vector3(0, 0.60, 0), Vector3(1.92, 0.05, 0.36), GREYED, Basis.IDENTITY, WOOD)
		var at := [-0.80, -0.48, -0.14, 0.22, 0.54, 0.82]
		k.lathe(Vector3(at[0], 0.625, 0), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.055, 0.0), Vector2(0.075, 0.09), Vector2(0.068, 0.09), Vector2(0.05, 0.01), Vector2(0.004, 0.01)]), Color("e8d8c0"), 12, k.BRASS)   # a cup without a handle
		k.block(Vector3(at[1], 0.665, 0.0), Vector3(0.24, 0.08, 0.17), Color("8a4f3d"), Basis(U, 0.3))                                         # a book
		k.block(Vector3(at[1], 0.665, 0.004), Vector3(0.225, 0.062, 0.175), PAPER, Basis(U, 0.3))
		k.hoop(Vector3(at[2], 0.632, 0.02), 0.05, 0.014, BRASS, Basis.IDENTITY, 12, k.BRASS)                                                   # a key
		k.beam(Vector3(at[2] + 0.05, 0.632, 0.02), Vector3(at[2] + 0.17, 0.632, 0.05), 0.015, BRASS, k.BRASS)
		loft(k, [[Vector3(at[3] - 0.13, 0.665, 0), 0.02, 0.02, k.DARK, k.DARK], [Vector3(at[3] - 0.08, 0.665, 0), 0.055, 0.042, Color("6a4a3a"), Color("6a4a3a")], [Vector3(at[3] + 0.06, 0.675, 0), 0.05, 0.05, Color("6a4a3a"), Color("6a4a3a")], [Vector3(at[3] + 0.12, 0.70, 0), 0.05, 0.075, Color("6a4a3a"), Color("6a4a3a")]], 10, k.SILK)   # a shoe
		k.lathe(Vector3(at[4], 0.625, 0), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.04, 0.0), Vector2(0.045, 0.13), Vector2(0.018, 0.19), Vector2(0.018, 0.23), Vector2(0.004, 0.23)]), Color("7fb0a6"), 12, k.BRASS)       # a bottle
		k.lathe(Vector3(at[5], 0.625, 0), PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.10, 0.012), Vector2(0.06, 0.016), Vector2(0.055, 0.08), Vector2(0.004, 0.10)]), Color("5f6f8a"), 14, k.SILK)                   # a small hat
		for i in 6:                 # the labels
			k.cord(PackedVector3Array([Vector3(at[i], 0.62, 0.15), Vector3(at[i] + 0.02, 0.50, 0.19)]), 0.003, INK, k.BASE, 4)
			k.block(Vector3(at[i] + 0.02, 0.45, 0.19), Vector3(0.085, 0.11, 0.004), PAPER, Basis(F, 0.12 * sin(i * 2.0))), 80.0)


## His stool: three legs, let into the ground a little, for it stands on a slope.
static func stool() -> Node3D:
	return node("stool", func(k):
		for i in 3:
			var a := TAU * i / 3.0
			k.beam(Vector3(0, -0.15, 0) + k.radial(a) * 0.22, Vector3(0, 0.44, 0) + k.radial(a) * 0.11, 0.045, BEAM, WOOD)
		k.lathe(Vector3(0, 0.44, 0), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.20, 0.0), Vector2(0.20, 0.045), Vector2(0.004, 0.05)]), BEAM.lightened(0.08), 14, WOOD), 80.0)


## Small things that come up: "paper" | "hat" | "watch" | "spoon" | "tooth"; the origin is where the line holds them.
static func lost_small(kind = "paper") -> Node3D:
	return node("lost_" + str(kind), func(k):
		var what := str(kind)
		if what == "paper":
			k.block(Vector3(0, -0.24, 0), Vector3(0.40, 0.46, 0.012), PAPER, Basis(F, 0.06))
			k.block(Vector3(0, -0.09, 0.008), Vector3(0.32, 0.06, 0.003), INK, Basis(F, 0.06))
			for i in 6:
				k.block(Vector3(-0.09 if i % 2 else 0.09, -0.17 - 0.055 * (i / 2), 0.008), Vector3(0.15, 0.012, 0.003), INK.lightened(0.3), Basis(F, 0.06))
		elif what == "hat":
			k.lathe(Vector3(0, -0.30, 0), PackedVector2Array([Vector2(0.30, 0.0), Vector2(0.30, 0.015), Vector2(0.15, 0.035), Vector2(0.14, 0.14), Vector2(0.09, 0.19), Vector2(0.004, 0.20)]), Color("e3c878"), 18, WOOD)
			k.hoop(Vector3(0, -0.25, 0), 0.150, 0.035, Color("c9473f"), Basis.IDENTITY, 18)
			for s: float in [-1.0, 1.0]:       # the lodger
				k.cord(PackedVector3Array([Vector3(0.05 * s, -0.33, 0.04), Vector3(0.12 * s, -0.37, 0.10), Vector3(0.09 * s, -0.33, 0.16)]), 0.013, Color("d9653f"), k.BASE, 6)
				k.bead(Vector3(0.08 * s, -0.32, 0.17), 0.030, 0.024, Color("d9653f"))
			k.bead(Vector3(0, -0.33, 0.03), 0.075, 0.040, Color("d9653f"))
		elif what == "watch":
			k.lathe(Vector3(0, -0.24, -0.02), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.13, 0.0), Vector2(0.145, 0.02), Vector2(0.13, 0.045), Vector2(0.115, 0.045), Vector2(0.004, 0.046)]), BRASS, 22, k.BRASS, Basis(R, PI * 0.5))
			k.lathe(Vector3(0, -0.24, 0.027), PackedVector2Array([Vector2(0.112, 0.0), Vector2(0.004, 0.002)]), PAPER, 22, k.BASE, Basis(R, PI * 0.5))
			k.beam(Vector3(0, -0.24, 0.034), Vector3(-0.05, -0.18, 0.034), 0.012, INK)
			k.beam(Vector3(0, -0.24, 0.034), Vector3(0.0, -0.33, 0.034), 0.008, INK)
			k.hoop(Vector3(0, -0.07, 0), 0.030, 0.010, BRASS, Basis(R, PI * 0.5), 10, k.BRASS)
		elif what == "spoon":
			k.beam(Vector3(0, 0, 0), Vector3(0, -0.41, 0), 0.030, Color("b8875a"), WOOD)
			k.lathe(Vector3(0, -0.46, -0.01), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.07, 0.015), Vector2(0.085, 0.045), Vector2(0.07, 0.04), Vector2(0.004, 0.02)]), Color("b8875a"), 14, WOOD, Basis(R, PI * 0.5))
		else:
			k.lathe(Vector3(0, -0.26, 0), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.07, 0.02), Vector2(0.09, 0.08), Vector2(0.03, 0.15), Vector2(0.06, 0.20), Vector2(0.004, 0.17)]), Color("e8eef2"), 9, k.SILK)
			k.bead(Vector3(0.05, -0.19, 0.06), 0.022, 0.026, Color("fffdf4"), k.BRASS), 50.0)
