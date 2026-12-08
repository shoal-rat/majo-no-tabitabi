class_name PlayerProps
extends RefCounted
## Her procedural props (web src/actors/journey-props.js, src/player/wings.js): the birch broom, the wand and the
## light wings. The broom and wand are cel "cloth" like the web (makeCelMaterial(pbr, 'cloth')); the wings glow unlit.

static func _mat(c: Color, unshaded := false, add := false) -> Material:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
	if not unshaded and not add:
		return Look.cel(m, "cloth")   # a plain material takes no ambient (the look carries it): black against the sun
	return m


const SHAFT_LEN := 1.37   # the shaft mesh's length (m), centred 0.05 m ahead of the holder


## The broom along +Z (her facing): the shaft (-0.64 … +0.73), the twig bundle behind (-0.46 … -1.17), one
## vertex-coloured mesh like the web's (BroomMesh: separate twigs in six bark tones, so the bundle reads as bristles).
static func broom() -> Node3D:
	var root := Node3D.new()
	root.name = "broom"
	var mi := MeshInstance3D.new()
	mi.name = "birch_broom"
	mi.mesh = BroomMesh.mesh()
	var m := StandardMaterial3D.new()
	m.resource_name = "cloth_Journey_birch_broom"
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	mi.material_override = Look.cel(m, "cloth")
	root.add_child(mi)
	return root


## The wand (a slim rod, tip light at +Y 0.267).
static func wand() -> Node3D:
	var root := Node3D.new()
	root.name = "wand"
	var rod := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.006
	cm.bottom_radius = 0.011
	cm.height = 0.29
	cm.radial_segments = 8
	rod.mesh = cm
	rod.position.y = 0.12
	rod.material_override = _mat(Color("5b3a2a"))
	root.add_child(rod)
	return root


## Seven feather blades per side, additive glow; unfolded by wings_update while she glides.
static func wings() -> Node3D:
	var root := Node3D.new()
	root.name = "wings"
	root.position = Vector3(0, 1.28, -0.2)
	root.visible = false
	var mat := _mat(Color(1.0, 0.86, 0.58, 0.55), true, true)
	for side in [1, -1]:
		var wing := Node3D.new()
		wing.name = "wing_%s" % ("l" if side > 0 else "r")
		root.add_child(wing)
		for i in 7:
			var f := i / 6.0
			var ln := 0.75 + 0.55 * sin(PI * (0.25 + 0.6 * f))
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(ln, 0.14)
			q.mesh = qm
			q.material_override = mat
			var pivot := Node3D.new()
			pivot.rotation = Vector3(0, 0, side * lerpf(0.75, -0.35, f))
			q.position = Vector3(side * ln * 0.5, 0, 0)
			pivot.add_child(q)
			wing.add_child(pivot)
	root.set_meta("open", 0.0)
	return root


static func wings_update(w: Node3D, dt: float, on: bool, bank: float, lift: float) -> void:
	var o: float = w.get_meta("open", 0.0)
	o = clampf(o + (dt / 0.35 if on else -dt / 0.25), 0.0, 1.0)
	w.set_meta("open", o)
	w.visible = o > 0.01
	if not w.visible:
		return
	var t := Time.get_ticks_msec() * 0.001
	var flap := sin(t * (3.0 + 2.0 * lift)) * 0.12 * (1.0 - 0.5 * lift)
	var e := 1.0 - pow(1.0 - o, 3.0)
	for i in w.get_child_count():
		var wing: Node3D = w.get_child(i)
		var side := 1.0 if i == 0 else -1.0
		wing.scale = Vector3.ONE * maxf(0.01, e)
		wing.rotation = Vector3(0, side * (0.35 - 0.2 * e), side * (flap + bank * 0.4 * side))
