@tool
extends RefCounted
## The household figures are also used by the baker, herder and porter.
## Cut the garments in their shared bind space so that their creases,
## contact envelope, crowd LODs and visible actors get the same fit.
const KEY := &"household_cut"
const PALETTE := {
	&"father_hair": Color("504454"), &"father_hairShade": Color("584b59"),
	&"father_blouse": Color("e3e0d6"), &"father_collar": Color("f8edd0"),
	&"father_coat": Color("3a4956"), &"father_skirt": Color("373040"),
	&"father_leather": Color("553343"), &"father_sole": Color("291f33"),
	&"mother_hair": Color("ada7c1"), &"mother_hairShade": Color("c4bed0"),
	&"mother_hairGlint": Color("ffe4cf"), &"mother_blouse": Color("ae7c8b"),
	&"mother_collar": Color("ffedcb"), &"mother_skirt": Color("523662"),
	&"mother_sash": Color("ebc9a9"), &"mother_metal": Color("d19d43"),
}


static func fit(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if not PALETTE.has(part.name):
			continue
		var src := part.mesh as ArrayMesh
		if not src or src.get_surface_count() != 1 or src.get_blend_shape_count():
			continue
		if not src.has_meta(KEY):
			src.set_meta(KEY, _panel(src, part.name))
		part.mesh = src.get_meta(KEY)


static func _panel(src: ArrayMesh, piece: StringName) -> ArrayMesh:
	var source := src.surface_get_material(0) as StandardMaterial3D
	if not source:
		return src
	var mat := source.duplicate() as StandardMaterial3D
	mat.resource_name = source.resource_name
	mat.albedo_color = PALETTE[piece]
	var a := src.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var colors := PackedColorArray()
	colors.resize(p.size())
	colors.fill(Color.WHITE)
	var dye := false
	var changed := false
	for i in p.size():
		var point := _fit(piece, p[i], uv[i])
		if point != p[i]:
			changed = true
			p[i] = point
		if piece == &"father_coat":
			# Darkened facing on both sides of the button band.
			var v := minf(uv[i].x, 1.0 - uv[i].x)
			var edge := 1.0 - smoothstep(0.0, 0.025, v)
			colors[i] = Color.WHITE.lerp(Color("8e7399").srgb_to_linear(), edge)
			dye = true
		elif piece == &"mother_sash":
			var low := 1.0 - smoothstep(0.438, 0.57, point.y)
			var edge := 1.0 - smoothstep(0.0, 0.036, minf(uv[i].x, 1.0 - uv[i].x))
			colors[i] = Color.WHITE.lerp(Color("de958c").srgb_to_linear(), maxf(low * 0.83, edge * 0.71))
			dye = true
	if dye:
		mat.vertex_color_use_as_albedo = true
		a[Mesh.ARRAY_COLOR] = colors
	if changed:
		a[Mesh.ARRAY_VERTEX] = p
		_normals(a)
	var mesh := ArrayMesh.new()
	mesh.resource_name = src.resource_name
	mesh.add_surface_from_arrays(src.surface_get_primitive_type(0), a)
	mesh.surface_set_name(0, src.surface_get_name(0))
	mesh.surface_set_material(0, mat)
	return mesh


static func _fit(piece: StringName, p: Vector3, uv: Vector2) -> Vector3:
	var x := absf(p.x)
	match piece:
		&"father_coat":
			# Rows run from hem to neckline. The top now goes over the
			# shoulder instead of ending in the middle of the shirt.
			var row := roundi(uv.y * 6.0)
			var wing := smoothstep(0.047, 0.107, x)
			if row == 6:
				p.x *= 0.62
				p.z = (p.z + 0.006) * 0.85 - 0.008
				p.y += 0.022
			elif row == 5:
				p.x *= 0.78
				p.y += 0.037 + 0.001 * wing
				p.z *= 1.125
			elif row == 4:
				p.z *= 1.07 + 0.166 * wing
				p.x *= 0.888
				p.y += wing * 0.023
			elif row == 3:
				p.z *= 1.045
				p.x *= 0.935
			elif row == 0:
				p.y -= 0.017 - 0.006 * wing
				p.x *= 1.085
				p.z *= 1.094
			if p.z > 0.0 and row > 2:
				var facing := 1.0 - smoothstep(0.0, 0.076, minf(uv.x, 1.0 - uv.x))
				p.z += 0.009 * facing
		&"father_blouse":
			var inset := 1.0 - smoothstep(0.134, 0.179, x)
			var yoke := smoothstep(1.079, 1.194, p.y)
			p.z *= 1.0 - 0.30 * yoke * inset * smoothstep(0.055, 0.101, x)
			p.y -= yoke * inset * smoothstep(0.065, 0.1, x) * 0.017
			if p.y < 0.991:
				p.x *= 0.90
				p.z *= 0.947
		&"father_skirt":
			if p.y > 0.929:
				p.x *= 0.915
				p.z *= 0.86
		&"father_collar":
			p.z += (1.0 - smoothstep(1.208, 1.291, p.y)) * 0.011
		&"father_hair", &"father_hairShade":
			var top := smoothstep(1.45, 1.52, p.y)
			var curl := smoothstep(0.050, 0.079, p.z)
			var tip := 1.0 - smoothstep(1.447, 1.491, p.y)
			var wave := sin((p.x + 0.019) * 96.0)
			var front := smoothstep(1.404, 1.432, p.y)
			p.y -= (0.019 + 0.005 * wave - p.x * 0.064) * tip * curl * front
			p.z += (0.008 + 0.003 * wave) * tip * curl * front
			p.x += curl * front * (0.006 * top - 0.009 * tip)
			# The hairline at the nape follows the skull over the neck.
			p.y -= (1.0 - smoothstep(-0.034, 0.003, p.z)) * (1.0 - smoothstep(1.36, 1.438, p.y)) * 0.019
			if p.z < 0.0:
				p.z *= 1.0 - 0.238 * (1.0 - smoothstep(1.356, 1.414, p.y))
		&"mother_hair", &"mother_hairShade", &"mother_hairGlint":
			var front := smoothstep(0.058, 0.089, p.z) * smoothstep(1.335, 1.392, p.y)
			var bangs := 1.0 - smoothstep(1.421, 1.481, p.y)
			p.x += 0.008 * signf(p.x + 0.008) * front * bangs
			p.y += 0.009 * front * bangs * (1.0 - smoothstep(0.014, 0.065, x))
		&"mother_blouse":
			# Ease the high puff of the sleeve into the upper arm.
			var shoulder := smoothstep(0.079, 0.126, x) * (1.0 - smoothstep(0.126, 0.217, x))
			p.y -= shoulder * smoothstep(1.238, 1.311, p.y) * 0.022
			p.z *= 1.0 - 0.049 * shoulder
		&"mother_collar":
			if x < 0.12:
				p.x *= 1.045
				p.z += 0.012 * (1.0 - smoothstep(1.24, 1.293, p.y))
		&"mother_sash":
			# The bib and the short belt have independent UV charts.
			if p.z > 0.02 and p.y > 0.848:
				p.z += (0.005 + 0.010 * smoothstep(1.096, 1.134, p.y)) * smoothstep(0.848, 0.976, p.y)
			if p.y > 1.02 and p.y < 1.06 and absf(p.z) < 0.1 and x > 0.067:
				p.x *= 1.06
		&"mother_metal":
			p.z += 0.018
			p.x *= 1.35
	return p


static func _normals(a: Array) -> void:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var summed := PackedVector3Array()
	summed.resize(n.size())
	for j in range(0, indices.size(), 3):
		var i := indices[j]
		var b := indices[j + 1]
		var c := indices[j + 2]
		var face := (p[b] - p[i]).cross(p[c] - p[i])
		if face.dot(n[i] + n[b] + n[c]) < 0.0:
			face = -face
		summed[i] += face
		summed[b] += face
		summed[c] += face
	for i in n.size():
		if summed[i].length_squared() > 1e-13:
			n[i] = n[i].lerp(summed[i].normalized(), 0.85).normalized()
	a[Mesh.ARRAY_NORMAL] = n
	if a[Mesh.ARRAY_TANGENT] != null:
		var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		for i in n.size():
			var j := 4 * i
			var along := Vector3(t[j], t[j + 1], t[j + 2]).slide(n[i]).normalized()
			if along.is_zero_approx():
				continue
			t[j] = along.x
			t[j + 1] = along.y
			t[j + 2] = along.z
		a[Mesh.ARRAY_TANGENT] = t
