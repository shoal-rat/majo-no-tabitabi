extends RefCounted
## Pale moths: two pairs of wings on one little mesh, as many as asked for in one draw.


static func make(n: int) -> MultiMeshInstance3D:
	var p := PackedVector3Array()
	var c := PackedColorArray()
	var tri := PackedInt32Array()
	for s: float in [-1.0, 1.0]:
		for w: Array in [[0.0, 0.035, 0.075, 0.030, Color("f7ecc8")], [-0.012, 0.0, 0.052, -0.045, Color("d9c79a")]]:
			var o := p.size()
			p.append_array(PackedVector3Array([Vector3(0, 0, w[0] - 0.012), Vector3(s * w[2], 0, w[3]), Vector3(s * w[2] * 0.75, 0, w[3] - 0.045), Vector3(0, 0, w[0] - 0.045)]))
			for k in 4:
				c.append(w[4] if k in [1, 2] else (w[4] as Color).darkened(0.25))
			tri.append_array(PackedInt32Array([o, o + 1, o + 2, o, o + 2, o + 3]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = tri
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.25, 1.25, 1.15)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.name = "campfire_moths"
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -1.4, Vector3.ONE * 2.8)
	return mi
