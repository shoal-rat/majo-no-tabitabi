extends RefCounted
## A short skirt needs a lap, while the cloak on the same spring chains
## must continue trailing behind the seat. Duplicate only the skirt's
## moving binds. On foot each child inherits its spring or leg unchanged.
const Fit := preload("res://actors/garment_fit.gd")
var weight := 0.0
var _hip := -1
var _copies := PackedInt32Array()
var _rest: Array[Transform3D] = []


func install(sk: Skeleton3D, skirt: MeshInstance3D, festival: bool) -> void:
	_hip = sk.find_bone("J_Bip_C_Hips")
	if _hip < 0 or not skirt.skin or not skirt.mesh is ArrayMesh:
		return
	var source := skirt.mesh as ArrayMesh
	if source.get_surface_count() < (2 if festival else 3):
		return
	var skin := skirt.skin.duplicate() as Skin
	var hp := sk.get_bone_global_rest(_hip)
	var remap := {}
	var pieces := [0] if festival else [1, 2]
	for s in pieces:
		var a := source.surface_get_arrays(s)
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		for i in b.size():
			if w[i] > 0.0:
				remap[b[i]] = b[i]
	for slot in remap:
		var name := skin.get_bind_name(slot)
		var parent := sk.find_bone(name) if name != &"" else skin.get_bind_bone(slot)
		if parent < 0:
			continue
		var label := sk.get_bone_name(parent)
		if not label.contains("Hakama") and not label.ends_with("UpperLeg"):
			continue
		var child := sk.add_bone("Pleat_%d" % slot)
		sk.set_bone_parent(child, parent)
		sk.set_bone_rest(child, Transform3D.IDENTITY)
		_copies.append(child)
		_rest.append(hp.affine_inverse() * sk.get_bone_global_rest(parent))
		remap[slot] = skin.get_bind_count()
		skin.add_named_bind(sk.get_bone_name(child), skin.get_bind_pose(slot))
	if not source.has_meta(&"lap_mesh"):
		var mesh := ArrayMesh.new()
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		for k in source.get_blend_shape_count():
			mesh.add_blend_shape(source.get_blend_shape_name(k))
		mesh.add_blend_shape(Fit.TUCK)
		for s in source.get_surface_count():
			var a := source.surface_get_arrays(s)
			var keys := source.surface_get_blend_shape_arrays(s)
			var shape := []
			shape.resize(Mesh.ARRAY_MAX)
			for field in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]:
				if a[field] != null:
					shape[field] = a[field].duplicate()
			if s in pieces:
				var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
				for i in b.size():
					b[i] = remap.get(b[i], b[i])
				_cut(a, shape, hp.origin.y, 6 if festival else (8 if s == 1 else 4), festival)
			keys.append(shape)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, keys)
			mesh.surface_set_name(s, source.surface_get_name(s))
			mesh.surface_set_material(s, source.surface_get_material(s))
		source.set_meta(&"lap_mesh", mesh)
	skirt.mesh = source.get_meta(&"lap_mesh")
	skirt.skin = skin


## Leave the waistband with the torso. Fan the front over the two thighs,
## fall away on either side and fold the back up clear of the broom.
func _cut(a: Array, shape: Array, y: float, count: int, festival: bool) -> void:
	var rows := Fit._chart(a, count)
	if rows.is_empty():
		return
	var v: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var span := 0.158 if festival else 0.255
	for i in v.size():
		var p := v[i]
		var t := maxf(0.0, (y + 0.075 - p.y) / span)
		if t <= 0.0:
			continue
		var d := Vector2(p.x, p.z).normalized()
		var front := smoothstep(-0.15, 0.68, d.y)
		var folds := cos(atan2(p.x, p.z) * (12.0 if festival else 16.0))
		# The rear wrist comes closer to the seat under acceleration.
		# Gather the left side into the waist, leaving the front spread.
		var gather := smoothstep(0.26, 0.83, d.x) * (1.0 - smoothstep(0.02, 0.62, d.y))
		var drop := lerpf(0.148, 0.046, front) + 0.005 * folds
		v[i].y = y + 0.075 - t * (drop - gather * 0.064)
		v[i].x += (d.x * (0.017 if festival else 0.006) + 0.011 * front - 0.060 * gather) * t
		v[i].z += ((0.069 if festival else 0.096) * front + 0.012 * gather) * t
	Fit._refresh_frame(shape, rows)


## Called after the real cloth chains finish avoiding the shaft. Override
## only their pleat children, which the skeleton restores after rendering.
func drape(sk: Skeleton3D) -> void:
	if weight <= 0.0 or _hip < 0:
		return
	var hips := sk.get_bone_global_pose(_hip)
	for j in _copies.size():
		var b := _copies[j]
		var to := hips * _rest[j]
		if weight < 1.0:
			to = sk.get_bone_global_pose(b).interpolate_with(to, weight)
		sk.set_bone_global_pose(b, to)
