extends RefCounted
## The rehearsal wolf wears the same gold-edged iris as the wind roses.
## One skinned surface for all eight sockets. Author in the creature's
## standing frame, transform into the imported armature only at assembly.
const SKY := Color("79e5ed")
const GOLD := Color("ffc563")
const INK := Color("243059")
const PEARL := Color("fff3d4")
const BLUE := Color("4773ae")
var _st := SurfaceTool.new()
var _local := Transform3D.IDENTITY
var _rig: Skeleton3D


func fit(body: Node3D, parts: Dictionary) -> bool:
	var rigs := body.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		return false
	_rig = rigs[0]
	var frame := Transform3D.IDENTITY
	var node: Node3D = _rig
	while node and node != body:
		frame = node.transform * frame
		node = node.get_parent_node_3d()
	_local = frame.affine_inverse()
	for bone in ["Neck1", "Head", "FrontLowerLeg.L", "FrontLowerLeg.R", "BackLowerLeg.L", "BackLowerLeg.R", "Tail5", "Tail7"]:
		if _rig.find_bone(bone) < 0:
			return false
	for child in _rig.find_children("*", "MeshInstance3D", true, false):
		if child.skin and child.mesh and child.mesh.get_surface_count() == 1:
			_mooncoat(child)
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_socket("Neck1")
	_ruff()
	_socket("Head")
	_star(Vector3(-0.008, 0.648, 0.649), Vector3.RIGHT, Vector3(0, 0.52, -0.85), 0.029)
	for s in [-1, 1]:
		var suffix := ".L" if s > 0 else ".R"
		_socket("FrontLowerLeg" + suffix)
		_cuff(Vector3(s * 0.087, 0.118, 0.316), Vector3(0, 1, -0.36), s, 0.038)
		_socket("BackLowerLeg" + suffix)
		_cuff(Vector3(s * 0.091, 0.122, -0.236), Vector3(0, 1, -0.53), s, 0.031)
	_brush()
	var mesh := _st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://systems/combat/regalia.gdshader")
	mesh.surface_set_material(0, mat)
	var jewel := MeshInstance3D.new()
	jewel.name = "Windrose"
	jewel.mesh = mesh
	jewel.skin = _rig.create_skin_from_rest_transforms()
	jewel.skeleton = NodePath("..")
	jewel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig.add_child(jewel)
	parts["crest"] = jewel
	return true


## Keep the kit's vertex-painted brushwork and eyes. Never change the
## shared GLB, its cel shader, or the ink pass for the next wild pack.
func _mooncoat(mi: MeshInstance3D) -> void:
	var src := mi.mesh
	var arrays := src.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_COLOR] == null or src.get_blend_shape_count() > 0:
		return
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR].duplicate()
	for i in colors.size():
		var c := colors[i]
		var y := 0.30 * c.r + 0.60 * c.g + 0.10 * c.b
		var base := Color("151831").srgb_to_linear().lerp(Color("7e8fbe").srgb_to_linear(), smoothstep(0.012, 0.215, y))
		var moon := base.lerp(Color("e9f9ff").srgb_to_linear(), smoothstep(0.142, 0.403, y))
		if c.r > 0.24 and c.r > c.b * 2.2:
			moon = GOLD.srgb_to_linear()
		colors[i] = Color(moon.r, moon.g, moon.b, c.a)
	arrays[Mesh.ARRAY_COLOR] = colors
	var mat := mi.get_active_material(0)
	var unique := ArrayMesh.new()
	unique.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	unique.surface_set_material(0, mat)
	mi.mesh = unique


func _socket(bone: String) -> void:
	_st.set_bones(PackedInt32Array([_rig.find_bone(bone), 0, 0, 0]))
	_st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))


func _facet(a: Vector3, b: Vector3, c: Vector3, col: Color, glow: float) -> void:
	var normal := (b - a).cross(c - a).normalized()
	_st.set_normal((_local.basis * normal).normalized())
	_st.set_color(col.srgb_to_linear())
	_st.set_uv(Vector2(glow, 0.0))
	_st.add_vertex(_local * a)
	_st.add_vertex(_local * b)
	_st.add_vertex(_local * c)


## Fluted, dark-backed feathers with a raised rachis and a polar light
## along one barb. The seam follows the bend, without transparent cards.
func _quill(base: Vector3, tip: Vector3, wing: Vector3, out: Vector3, col: Color) -> void:
	var guide := base.lerp(tip, 0.54) + Vector3.DOWN * 0.017 + out * 0.013
	var stem := base
	var a := base
	var b := base
	var vein := base
	for i in range(1, 6):
		var f := i / 5.0
		var m := base.bezier_interpolate(guide, guide.lerp(tip, 0.35), tip, f)
		var r: float = pow(sin(f * PI), 0.73) * (1.0 - 0.4 * f) if i < 5 else 0.0
		var u := m + wing * (r + 0.075 * r * r)
		var v := m - wing * (r * 0.85)
		var spine := m + out * wing.length() * r * 0.62
		var trim := spine.lerp(u, 0.14 + 0.07 * f)
		var coat := INK.lerp(col, smoothstep(0.0, 0.85, f))
		var foil := GOLD if i <= 2 else PEARL
		if i > 1:
			_facet(a, u, vein, coat, 0.07)
			_facet(vein, trim, stem, foil, 0.26)
			_facet(stem, spine, b, coat.lerp(BLUE, 0.32), 0.045)
			_facet(b, v, a, INK, 0.0)
		if i < 5:
			_facet(vein, u, trim, coat, 0.13)
			_facet(stem, trim, spine, foil, 0.42)
			_facet(b, spine, v, coat.lerp(BLUE, 0.37), 0.12)
			_facet(a, v, u, BLUE, 0.04)
		a = u
		b = v
		stem = spine
		vein = trim


func _star(at: Vector3, x: Vector3, y: Vector3, r: float) -> void:
	var n := x.cross(y).normalized()
	var tip := at + n * r * 0.32
	for i in 8:
		var t := i * TAU / 8.0
		var u := (i + 1) * TAU / 8.0
		var a := (x * cos(t) * 0.82 + y * sin(t)) * r * (0.41 if i % 2 else 1.0)
		var b := (x * cos(u) * 0.82 + y * sin(u)) * r * (1.0 if i % 2 else 0.41)
		_facet(at, at + a, at + b, INK, 0.02)
		var p := at + a * 0.81 + n * r * 0.052
		var q := at + b * 0.81 + n * r * 0.052
		_facet(tip, p, q, GOLD if i % 2 else PEARL, 0.49)
		_facet(at + a, at + b, p, GOLD, 0.1)
		_facet(at + b, q, p, GOLD, 0.13)


func _ruff() -> void:
	for s in [-1, 1]:
		var out: Vector3 = Vector3.RIGHT * s
		for i in 6:
			var rise := float(i) / 5.0
			var base := Vector3(0.094 * s, 0.402 + 0.212 * rise, 0.421 - 0.033 * rise)
			var tip := Vector3(s * (0.158 + 0.046 * sin(rise * PI)), 0.344 + rise * 0.377, 0.201 - sin(rise * PI) * 0.093)
			var wing := (tip - base).cross(out).normalized() * (0.043 + 0.018 * sin(PI * rise))
			_quill(base, tip, wing, out, SKY if i % 2 == 0 else Color("afccef"))
		var at := Vector3(s * 0.146, 0.514, 0.36)
		_star(at, Vector3(0.38, 0, -s * 0.92), Vector3.UP, 0.072)
	_star(Vector3(0, 0.401, 0.472), Vector3.RIGHT, Vector3(0, 0.92, 0.38), 0.049)


func _cuff(at: Vector3, axis: Vector3, side: int, radius: float) -> void:
	var up := axis.normalized()
	var out := Vector3.RIGHT * side
	var front := out.cross(up)
	for i in 12:
		var t := i * TAU / 12.0
		var u := (i + 1) * TAU / 12.0
		var a := at + (out * cos(t) + front * sin(t)) * radius
		var b := at + (out * cos(u) + front * sin(u)) * radius
		var h := up * radius
		_facet(a - h * 0.39, b - h * 0.39, a, INK, 0.04)
		_facet(a, b - h * 0.39, b, INK, 0.04)
		_facet(a, b, a + h * 0.24, SKY, 0.66)
		_facet(a + h * 0.24, b, b + h * 0.24, SKY, 0.66)
		_facet(a + h * 0.24, b + h * 0.24, a + h * 0.49, BLUE, 0.12)
		_facet(a + h * 0.49, b + h * 0.24, b + h * 0.49, BLUE, 0.12)
	_star(at + out * radius * 1.02, -front, up, radius * 0.91)


func _brush() -> void:
	_socket("Tail5")
	for s in [-1, 1]:
		_quill(Vector3(s * 0.033, 0.375, -0.365), Vector3(s * 0.083, 0.243, -0.533),
			Vector3(0, 0.041, -0.024), Vector3.RIGHT * s, BLUE)
	_socket("Tail7")
	for s in [-1, 1]:
		_quill(Vector3(s * 0.019, 0.275, -0.491), Vector3(s * 0.043, 0.202, -0.695),
			Vector3(0, 0.048, -0.017), Vector3.RIGHT * s, SKY)
	_quill(Vector3(0, 0.299, -0.517), Vector3(0, 0.285, -0.644), Vector3.RIGHT * 0.052, Vector3.UP, PEARL)
