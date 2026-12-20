extends Node
## One palette per Skin on GLES3. Keep native skinning on Forward+,
## overlays and assets outside the fitted four-weight character format.
## A controller reads Godot's final mapped skin, *after* all animation,
## garment corrections and spring substeps, once before each drawn frame.
const Shapes := preload("res://actors/skin_shapes.gd")
const Bench := preload("res://actors/bench_cloth.gd")
const WIDTH := 256
const SLOT := &"live_panel"
const FIRST := &"live_first"
static var _variants := {}

var _ref: SkinReference
var _pose := Image.create(WIDTH, 4, false, Image.FORMAT_RGBAF)
var _texture := ImageTexture.create_from_image(_pose)
var _total := 0
var _dirty := true
var _materials := {}


# Only the player and story actors opt in. A combatant using an external
# damage overlay must keep the built-in path for that additional pass.
static func install(sk: Skeleton3D, cel: Shader, cloth: Shader, ink: Shader) -> void:
	if not MvDrawParam.local or not sk:
		return
	var palettes := {}
	for item in sk.get_children():
		var mi := item as MeshInstance3D
		if not mi or not _supports(mi, cel, cloth, ink):
			continue
		var panel := Shapes.panel(mi)
		if not panel:
			continue
		var bind := mi.skin
		if not palettes.has(bind):
			var writer = new()
			writer._ref = sk.register_skin(bind)
			sk.add_child(writer)
			palettes[bind] = writer
		palettes[bind]._replace(mi, panel)


static func _supports(mi: MeshInstance3D, cel: Shader, cloth: Shader, ink: Shader) -> bool:
	# Fran's bench panels are recut with new targets when she sits.
	if not mi.skin or mi.skin.get_bind_count() > WIDTH or mi.name in Bench.CLOTH \
			or mi.material_override or mi.material_overlay or not mi.mesh is ArrayMesh:
		return false
	var m := mi.mesh as ArrayMesh
	const USED := Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS | Mesh.ARRAY_FORMAT_NORMAL
	const BAD := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FORMAT_CUSTOM0
	for i in m.get_surface_count():
		var fmt := m.surface_get_format(i)
		var src := mi.get_active_material(i) as ShaderMaterial
		if fmt & USED != USED or fmt & BAD or not src or (src.shader != cel and src.shader != cloth):
			return false
		if src.next_pass and (not src.next_pass is ShaderMaterial or src.next_pass.shader != ink):
			return false
	return true


static func _variant(original: Shader, morph: bool) -> Shader:
	var key := original.get_instance_id() * 2 + int(morph)
	if not _variants.has(key):
		var shader := Shader.new()
		var prefix := "#define MV_DRAW_SKIN\n"
		if morph:
			prefix += "#define MV_EXPRESS\n"
		shader.code = prefix + original.code
		_variants[key] = shader
	return _variants[key]


func _copy(src: ShaderMaterial, sheet: Texture2D) -> ShaderMaterial:
	if not sheet and _materials.has(src):
		return _materials[src]
	var m := src.duplicate() as ShaderMaterial
	m.shader = _variant(src.shader, sheet != null)
	m.set_shader_parameter(&"mv_pose", _texture)
	if sheet:
		m.set_shader_parameter(&"mv_shape", sheet)
		m.set_shader_parameter(&"mv_first", _total)
	else:
		_materials[src] = m
	if src.next_pass:
		m.next_pass = _copy(src.next_pass, sheet)
	return m


func _replace(mi: MeshInstance3D, panel: ArrayMesh) -> void:
	var count := mi.get_blend_shape_count()
	if _total + count > WIDTH:
		return
	var sheet: Texture2D = panel.get_meta(&"pose_sheet") if count else null
	var materials: Array[ShaderMaterial] = []
	for i in panel.get_surface_count():
		materials.append(_copy(mi.get_active_material(i), sheet))
	if count:
		mi.set_meta(SLOT, self)
		mi.set_meta(FIRST, _total)
		for j in count:
			_weight(_total + j, mi.get_blend_shape_value(j))
		_total += count
		mi.mesh = panel
	mi.skeleton = NodePath()
	mi.skin = null
	# No automatic skinned bounds after unbinding. Cover crouching, the
	# flying lean and a full arm span even for a small animated button.
	mi.custom_aabb = panel.get_aabb().merge(AABB(Vector3(-1.05, -0.48, -1.05), Vector3(2.1, 2.64, 2.1)))
	for i in materials.size():
		mi.set_surface_override_material(i, materials[i])


static func morph(mi: MeshInstance3D, index: int, weight: float) -> void:
	if mi.has_meta(SLOT):
		mi.get_meta(SLOT)._weight(int(mi.get_meta(FIRST)) + index, weight)
	else:
		mi.set_blend_shape_value(index, weight)


func _weight(index: int, weight: float) -> void:
	_pose.set_pixel(index, 3, Color(weight, 0, 0, 0))
	_dirty = true


func _enter_tree() -> void:
	(get_parent() as Skeleton3D).skeleton_updated.connect(_changed)
	RenderingServer.frame_pre_draw.connect(_upload)
	_dirty = true


func _exit_tree() -> void:
	(get_parent() as Skeleton3D).skeleton_updated.disconnect(_changed)
	RenderingServer.frame_pre_draw.disconnect(_upload)


func _changed() -> void:
	_dirty = true


func _upload() -> void:
	if not _dirty or not (get_parent() as Skeleton3D).is_visible_in_tree():
		return
	var slot := _ref.get_skeleton()
	var count := RenderingServer.skeleton_get_bone_count(slot)
	if count == 0 or count > WIDTH:
		return
	for i in count:
		var b := RenderingServer.skeleton_bone_get_transform(slot, i)
		_pose.set_pixel(i, 0, Color(b.basis.x.x, b.basis.y.x, b.basis.z.x, b.origin.x))
		_pose.set_pixel(i, 1, Color(b.basis.x.y, b.basis.y.y, b.basis.z.y, b.origin.y))
		_pose.set_pixel(i, 2, Color(b.basis.x.z, b.basis.y.z, b.basis.z.z, b.origin.z))
	_texture.update(_pose)
	_dirty = false
