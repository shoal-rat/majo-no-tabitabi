extends Node
## Keeps the head's frame on a character's face / hair / eye meshes (render/cel.gdshader head_x/y/z), so the painted
## face key and the silver hair locks are drawn in bind space like the web edition's (which reads the unskinned
## position). Look.apply adds one to every character rig with a head bone.

const HEAD := "J_Bip_C_Head"

var _skel: Skeleton3D
var _bone := -1
var _meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	var root := get_parent()
	_skel = root.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skel == null:
		for s in root.find_children("*", "Skeleton3D", true, false):
			_skel = s
			break
	if _skel:
		_bone = _skel.find_bone(HEAD)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if _rigid(mi):
			_meshes.append(mi)
	set_process(_bone >= 0 and not _meshes.is_empty())


static func _rigid(mi: MeshInstance3D) -> bool:
	if mi.mesh == null:
		return false
	for i in mi.mesh.get_surface_count():
		var m := mi.get_active_material(i)
		if m is ShaderMaterial and bool((m as ShaderMaterial).get_shader_parameter("head_rigid")):
			return true
	return false


func _process(_dt: float) -> void:
	# posed -> bind for the head bone, in skeleton space, then in each mesh's own space
	var t := _skel.get_bone_global_rest(_bone) * _skel.get_bone_global_pose(_bone).affine_inverse()
	var sk := _skel.global_transform
	for mi in _meshes:
		if not is_instance_valid(mi) or not mi.is_visible_in_tree():
			continue
		var to_sk := sk.affine_inverse() * mi.global_transform
		var b := to_sk.affine_inverse() * t * to_sk
		mi.set_instance_shader_parameter("head_x", Vector4(b.basis.x.x, b.basis.y.x, b.basis.z.x, b.origin.x))
		mi.set_instance_shader_parameter("head_y", Vector4(b.basis.x.y, b.basis.y.y, b.basis.z.y, b.origin.y))
		mi.set_instance_shader_parameter("head_z", Vector4(b.basis.x.z, b.basis.y.z, b.basis.z.z, b.origin.z))
