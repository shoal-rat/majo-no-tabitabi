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


## A single, shared light mesh. Two strips and nine small faceted stars,
## encoded separately from the actual grip so they cannot move the springs.
static var _wand_light: ArrayMesh


static func wand_light() -> MeshInstance3D:
	if _wand_light == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const N := 32
		for j in 2:
			st.set_color(Color(0, j, 0))
			for i in N + 1:
				var u := float(i) / N
				for side in 2:
					st.set_uv(Vector2(u, side))
					st.add_vertex(Vector3(0, u, side))
				if i > 0:
					var n := (j * (N + 1) + i) * 2
					for v in [-2, -1, 0, 0, -1, 1]:
						st.add_index(n + v)
		for j in 9:
			st.set_color(Color(1, j / 9.0, 0))
			var n := (N + 1) * 4 + j * 6
			st.add_vertex(Vector3.UP)
			st.add_vertex(Vector3.DOWN)
			for i in 4:
				st.add_vertex(Vector3.RIGHT.rotated(Vector3.UP, i * PI * 0.5) * 0.43)
			for i in 4:
				var a := 2 + i
				var b := 2 + (i + 1) % 4
				for v in [0, a, b, 1, b, a]:
					st.add_index(n + v)
		_wand_light = st.commit()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://render/wand_light.gdshader")
		_wand_light.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Filaments"
	mi.mesh = _wand_light
	mi.custom_aabb = AABB(Vector3(-0.1, -0.14, -0.1), Vector3(0.2, 0.25, 0.2))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi


## A single turned profile for the traveller's hand prop. Keep the 29 cm
## reference length, the two attachment endpoints and the 11 mm envelope.
static var _turned: ArrayMesh


static func travel_wand() -> Node3D:
	var holder := Node3D.new()
	holder.name = "wand"
	var shaft := MeshInstance3D.new()
	shaft.name = "InlaidWood"
	if _turned == null:
		var wood := Color("754133")
		var dark := Color("422134")
		var gilt := Color("f6c67b")
		var rim := Color("fff0bc")
		var stone := Color("73d6dc")
		var rings := [
			[-25, 0, dark], [-24, 8, dark], [-22, 10.5, gilt], [-20, 10.8, rim], [-18, 9.5, dark],
			[-15, 9.2, wood], [39, 9.1, dark], [41, 10.1, gilt], [43, 10.3, rim], [45, 9.4, dark],
			[48, 9.1, gilt], [49, 9.6, rim], [52, 8.6, wood], [78, 7.6, wood],
			[165, 6.3, wood], [226, 4.9, dark], [228, 5.7, gilt], [231, 5.4, rim], [232, 4.7, wood],
			[247, 4.0, dark], [249, 5.5, gilt], [252, 5.8, rim], [254, 4.8, gilt],
			[255, 3.6, stone], [258, 4.8, stone], [263, 2.8, Color("c6fff6")], [265, 0, rim]
		]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const N := 12
		for i in rings.size():
			var r: Array = rings[i]
			var a: Array = rings[maxi(i - 1, 0)]
			var b: Array = rings[mini(i + 1, rings.size() - 1)]
			for j in N:
				var theta := TAU * j / N
				var ray := Vector3(cos(theta), 0.0, sin(theta))
				var n: Vector3 = (ray * (b[0] - a[0]) - Vector3.UP * (b[1] - a[1])).normalized()
				var col: Color = r[2]
				st.set_normal(n)
				st.set_color(col.darkened(0.055 if j % 3 == 1 else 0.0).srgb_to_linear())
				st.add_vertex((ray * r[1] + Vector3.UP * r[0]) * 0.001)
				if i == 0:
					continue
				var p := i * N + j
				var q := i * N + (j + 1) % N
				if i > 1:
					st.add_index(p - N)
					st.add_index(q - N)
					st.add_index(p)
				if i < rings.size() - 1:
					st.add_index(p)
					st.add_index(q - N)
					st.add_index(q)
		_turned = st.commit()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.72
		var finish := Look.cel(mat, "cloth")
		finish.set_shader_parameter("carried", true)
		_turned.surface_set_material(0, finish)
	shaft.mesh = _turned
	holder.add_child(shaft)
	return holder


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
