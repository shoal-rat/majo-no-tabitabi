extends Node
## Keeps the head's frame on a character's face / hair / eye meshes (render/cel.gdshader head_x/y/z), so the painted
## face key and the silver hair locks are drawn in bind space like the web edition's (which reads the unskinned
## position). Look.apply adds one to every character rig with a head bone.

const HEAD := "J_Bip_C_Head"

var _skel: Skeleton3D
var _bone := -1
var _meshes: Array[MeshInstance3D] = []
var _paint: Array[Array] = []
var _who: Node             # the actor: its joy arches the closed eyes and warms the cheeks (face_mood)


func _ready() -> void:
	var root := get_parent()
	_who = root.get_parent()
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
			if MvDrawParam.local:
				# Only rigid surfaces need individual matrices. Preserve the other materials
				# on multi-surface meshes and the cached originals shared across actors.
				var copies: Array[ShaderMaterial] = []
				for i in mi.mesh.get_surface_count():
					var src := mi.get_active_material(i) as ShaderMaterial
					if src and src.get_shader_parameter("head_rigid"):
						var m := src.duplicate() as ShaderMaterial
						mi.set_surface_override_material(i, m)
						copies.append(m)
						# the ink hull of a face follows its shape in the same frame (actors/faces.gd)
						if m.next_pass is ShaderMaterial and m.next_pass.get_shader_parameter("face_part"):
							m.next_pass = m.next_pass.duplicate()
							copies.append(m.next_pass)
				_paint.append(copies)
	var live := _bone >= 0 and not _meshes.is_empty()
	set_process(live)
	if live:
		# The animation pose returned to _process excludes skeleton modifiers. Sample
		# the final head instead, so paint follows the actual nod, lean and mantle.
		_skel.skeleton_updated.connect(_sync_paint)
		_sync_paint()


static func _rigid(mi: MeshInstance3D) -> bool:
	if mi.mesh == null:
		return false
	for i in mi.mesh.get_surface_count():
		var m := mi.get_active_material(i)
		if m is ShaderMaterial and bool((m as ShaderMaterial).get_shader_parameter("head_rigid")):
			return true
	return false


func _process(_dt: float) -> void:
	if not is_instance_valid(_skel) or not _skel.is_inside_tree() or not _skel.is_visible_in_tree():
		return
	var c := get_viewport().get_camera_3d()
	if c and c.fov < 45.0 and not c.attributes:
		var sky = G.sys("sky")
		if sky and sky.has_method("offer_portrait"):
			sky.offer_portrait(c, _skel.global_transform * _skel.get_bone_global_pose(_bone).origin)


func _sync_paint() -> void:
	if not is_instance_valid(_skel) or not _skel.is_inside_tree() or not _skel.is_visible_in_tree():
		return
	var pose := _skel.get_bone_global_pose(_bone)
	var t := _skel.get_bone_global_rest(_bone) * pose.affine_inverse()
	var sk := _skel.global_transform
	var mood := Vector4()
	if _who and "_face_w" in _who:
		# joy, how far the eye at -x and the eye at +x are closed (a closed eye is ink, no white), surprise (render/cel.gdshader)
		var w: Dictionary = _who._face_w
		var lid: float = _who._shut + w.joy + w.fun * 0.36 + w.sorrow * 0.37 + w.angry * 0.22
		mood = Vector4(w.joy, lid + w.blink_r, lid + w.blink_l, w.surprised)
	for index in _meshes.size():
		var mi := _meshes[index]
		if not is_instance_valid(mi) or not mi.is_inside_tree() or not mi.is_visible_in_tree():
			continue
		var to_sk := sk.affine_inverse() * mi.global_transform
		var b := to_sk.affine_inverse() * t * to_sk
		if MvDrawParam.local:
			for mat: ShaderMaterial in _paint[index]:
				mat.set_shader_parameter("head_x", Vector4(b.basis.x.x, b.basis.y.x, b.basis.z.x, b.origin.x))
				mat.set_shader_parameter("head_y", Vector4(b.basis.x.y, b.basis.y.y, b.basis.z.y, b.origin.y))
				mat.set_shader_parameter("head_z", Vector4(b.basis.x.z, b.basis.y.z, b.basis.z.z, b.origin.z))
				mat.set_shader_parameter("face_mood", mood)
			continue
		mi.set_instance_shader_parameter("head_x", Vector4(b.basis.x.x, b.basis.y.x, b.basis.z.x, b.origin.x))
		mi.set_instance_shader_parameter("head_y", Vector4(b.basis.x.y, b.basis.y.y, b.basis.z.y, b.origin.y))
		mi.set_instance_shader_parameter("head_z", Vector4(b.basis.x.z, b.basis.y.z, b.basis.z.z, b.origin.z))
		mi.set_instance_shader_parameter("face_mood", mood)
