class_name PlayerProps
extends RefCounted
## Her procedural props (web src/actors/journey-props.js): the birch broom and the wand, cel "cloth" like the web
## (makeCelMaterial(pbr, 'cloth')).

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


## All the travelling rigs use the same wrist and thumb rest lengths.
## Align the handle with the palm and oppose the thumb across it.
static func equip_wand(actor) -> Node3D:
	var wood := travel_wand()
	actor.attach(wood, "handR", Vector3(-0.0565, -0.0155, -0.012), Vector3(PI / 2, 0, 0))
	return wood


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
