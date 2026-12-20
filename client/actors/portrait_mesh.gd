@tool
extends RefCounted
## Bind-space proportion edits for the supplied, shared head. The transformed mesh is
## cached on its source. Skin, UV seams, surface order and expression indices stay intact.
const CACHE := &"atelier_portrait"
const STEP := 0.00035
const Household := preload("res://actors/household_face.gd")
# Width, cheek drop and depth of the original cast edits. See
# tools/journey/build-cast.mjs. Their body mesh retained the base skull.
const TRAVELLER := ["char_elaina", "char_elaina_apprentice", "char_elaina_swim_a", "char_elaina_swim_b", "char_elaina_voile"]
const NECK := {
	"char_fran": Vector3(-0.032, -0.0035, 0), "char_saya": Vector3(0.045, 0, 0),
	"char_elaina_mother": Vector3(0.025, 0, 0), "char_innkeeper": Vector3(0.084, 0, 0.004),
	"char_exam_witch": Vector3(-0.004, 0, 0)
}


static func fit(root: Node, id: String) -> void:
	var traveller := id in TRAVELLER
	if traveller or NECK.has(id):
		var body := root.find_child("akari_body", true, false) as MeshInstance3D
		if body and body.mesh is ArrayMesh and not body.mesh.get_blend_shape_count():
			var source := body.mesh as ArrayMesh
			if not source.has_meta(CACHE):
				var rounded := traveller or id == "char_fran"
				var profile: Vector3 = Vector3.ZERO if traveller else NECK[id]
				source.set_meta(CACHE, _shape(source, _neck.bind(profile, rounded), false))
			body.mesh = source.get_meta(CACHE)
	if not traveller and id not in ["char_fran", "char_elaina_father"]:
		return
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var face := mi.name == &"akari_face"
		var temple := id == "char_fran" and mi.name in [&"fran_hair", &"fran_hairShade", &"fran_hairGlint"]
		if not face and not temple and (mi.name != &"akari_hair" or id == "char_elaina_father"):
			continue
		var src := mi.mesh as ArrayMesh
		if src == null or (src.get_blend_shape_count() > 0 and src.blend_shape_mode != Mesh.BLEND_SHAPE_MODE_NORMALIZED):
			continue
		if face and (src.get_blend_shape_count() != 13 or src.get_surface_count() != 6):
			continue
		if not src.has_meta(CACHE):
			var household := id == "char_elaina_father"
			var form := Household.sculpt if household else (_face if face else _fringe)
			if temple:
				form = _temple
			src.set_meta(CACHE, _shape(src, form, household))
		mi.mesh = src.get_meta(CACHE)


## Continue the face warp onto the other side of its shared 228-point
## boundary. Return to the unmodified body inside the collar and behind
## the scalp. The restored householder already tapers at this boundary.
static func _neck(p: Vector3, shape: Vector3, rounded: bool) -> Vector3:
	if p.y <= 1.278 or p.z <= -0.086 or absf(p.x) >= 0.16:
		return p
	var cheek := maxf(0.0, 1.0 - absf(p.y - 1.355) / 0.076)
	var q := p
	q.x *= 1.0 + shape.x * (0.42 + 0.58 * cheek)
	q.y += shape.y * cheek
	q.z += shape.z * cheek
	if rounded:
		q = _face(q)
	return p.lerp(q, smoothstep(1.278, 1.328, p.y) * smoothstep(-0.086, -0.036, p.z))


## Sweep the two temple pieces away from the lash line without moving the
## part, the long curls or their shared highlights. Larger on the side
## where the original forelock ends right over the near iris.
static func _temple(p: Vector3) -> Vector3:
	var band := 1.0 - smoothstep(0.005, 0.066, absf(p.y - 1.395))
	var front := smoothstep(0.043, 0.080, p.z)
	var taper := 1.0 - smoothstep(0.043, 0.112, absf(p.x))
	var turn := lerpf(-0.122, 0.215, smoothstep(-0.024, 0.020, p.x))
	return p.rotated(Vector3.UP, turn * band * front * taper)


static func _face(p: Vector3) -> Vector3:
	var x := absf(p.x)
	var y := p.y
	if p.z < 0.006 or y > 1.47:
		return p
	var front := smoothstep(0.006, 0.053, p.z)
	var cheek := (1.0 - smoothstep(0.0, 0.043, absf(y - 1.362))) * smoothstep(0.004, 0.041, x)
	var jaw := 1.0 - smoothstep(1.313, 1.362, y)
	var eye := smoothstep(1.367, 1.387, y) * (1.0 - smoothstep(1.414, 1.452, y))
	eye *= smoothstep(0.0, 0.01, x) * (1.0 - smoothstep(0.05, 0.074, x))
	var lips := (1.0 - smoothstep(0.012, 0.031, x)) * (1.0 - smoothstep(0.007, 0.024, absf(y - 1.345)))
	var nose := (1.0 - smoothstep(0.0, 0.014, x)) * (1.0 - smoothstep(0.0, 0.016, absf(y - 1.374)))
	# Widen each eye around its own centre, lower the inner lid a fraction, lift the
	# outer corner. The sclera, moving lid, lash, iris and highlights get the same field.
	var core := 1.0 - smoothstep(0.010, 0.025, absf(x - 0.033))
	var dx := eye * ((x - 0.033) * (0.043 + 0.124 * core) - 0.00072)
	var dy := eye * ((y - 1.396) * -0.092 + (x - 0.033) * 0.044 - 0.0025)
	# Ease the cheek into the chin. A small roll under the lip keeps a
	# readable side plane during open vowels and the closed smile.
	var roll := jaw * (1.0 - smoothstep(1.321, 1.353, y)) * smoothstep(0.003, 0.025, x)
	dx += x * (-0.028 * cheek + 0.024 * jaw + 0.229 * lips)
	dy += 0.0045 * jaw - 0.0019 * roll + lips * (0.0018 + smoothstep(0.003, 0.014, x) * 0.00128)
	var outer := smoothstep(0.036, 0.055, x) * (1.0 - smoothstep(0.055, 0.074, x))
	dy -= 0.00072 * eye * (1.0 - outer) * smoothstep(1.395, 1.405, y)
	# Carry the lash corner up and slightly outward. The endpoint stays
	# attached to the closing lid in every expression, including a wink.
	var flick := smoothstep(0.046, 0.059, x) * (1.0 - smoothstep(0.059, 0.071, x))
	flick *= 1.0 - smoothstep(0.001, 0.013, absf(y - 1.395))
	dx += flick * 0.0015
	dy += flick * 0.0021
	var dz := 0.0022 * cheek + 0.00135 * lips - 0.00062 * nose - 0.00155 * jaw
	dz -= eye * outer * 0.0016
	return p + front * Vector3(signf(p.x) * dx, dy, dz)


static func _fringe(p: Vector3) -> Vector3:
	# Draw the long central forelock in towards the bridge, bevel its blunt tip,
	# and pull the cheek curls out of the profile. Roots and the back mass stay put.
	if p.z <= 0.036 or p.y < 1.32 or p.y > 1.49:
		return p
	var x := absf(p.x)
	var bang := smoothstep(0.074, 0.099, p.z) * (1.0 - smoothstep(0.02, 0.046, x))
	bang *= (1.0 - smoothstep(1.393, 1.456, p.y)) * smoothstep(1.366, 1.39, p.y)
	var curl := smoothstep(0.036, 0.067, p.z) * smoothstep(0.033, 0.055, x)
	curl *= smoothstep(1.32, 1.355, p.y) * (1.0 - smoothstep(1.366, 1.425, p.y))
	var dx := -(0.006 + p.x * 0.14) * bang + 0.011 * signf(p.x) * curl
	var dy := (0.007 + 0.14 * absf(p.x - 0.01)) * bang - 0.0017 * curl
	# Pull the ends of three broad, flat-tipped ribbons into unequal
	# points. Side walls and backs use the same field across split UVs.
	var tip := smoothstep(0.073, 0.091, p.z) * (1.0 - smoothstep(1.397, 1.425, p.y))
	tip *= smoothstep(1.377, 1.393, p.y)
	var middle := 1.0 - smoothstep(0.012, 0.027, absf(p.x - 0.012))
	var side := smoothstep(0.033, 0.048, x) * (1.0 - smoothstep(0.064, 0.081, x))
	dx += tip * (middle * (-0.002 + 0.095 * (0.012 - p.x)) + side * 0.0025 * signf(p.x))
	dy -= tip * (middle * 0.008 + side * (0.0035 if p.x < 0.0 else 0.0072))
	# Taper the thick end cap in depth as well. A flat cap is visible
	# even from the front because the head rests slightly turned.
	var end := (1.0 - smoothstep(1.397, 1.410, p.y)) * middle * smoothstep(0.080, 0.089, p.z)
	var taper := (0.094 - p.z) * end * 0.43
	# The two outer wall vertices are above the tip. A broad falloff
	# keeps their winding on both sides of the lock as it narrows.
	dx += end * (0.011 - p.x) * 0.18
	dy -= end * 0.0012
	return p + Vector3(dx, dy, taper - 0.006 * bang - 0.011 * curl + 0.0015 * tip)


static func _shape(src: ArrayMesh, form: Callable, household: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.resource_name = src.resource_name
	mesh.blend_shape_mode = src.blend_shape_mode
	for i in src.get_blend_shape_count():
		mesh.add_blend_shape(src.get_blend_shape_name(i))
	for surface in src.get_surface_count():
		var base := src.surface_get_arrays(surface)
		var shapes: Array[Array] = []
		if src.get_blend_shape_count():
			shapes = src.surface_get_blend_shape_arrays(surface)
		var mat := src.surface_get_material(surface)
		if household:
			Household.align(base, shapes, mat != null and "Eye" in mat.resource_name)
		# Normalized targets in these GLBs hold absolute positions. Sharing the derivative
		# across identical points also keeps the two sides of a split UV seam coincident.
		var samples := {}
		# Many absolute targets repeat the neutral surface in full. Only
		# reuse when the normals and tangent frame agree as well.
		var shared := PackedByteArray()
		shared.resize(shapes.size())
		for k in shapes.size():
			var data := shapes[k]
			shared[k] = int(data[Mesh.ARRAY_VERTEX] == base[Mesh.ARRAY_VERTEX] and
					data[Mesh.ARRAY_NORMAL] == base[Mesh.ARRAY_NORMAL] and data[Mesh.ARRAY_TANGENT] == base[Mesh.ARRAY_TANGENT])
		_deform(base, form, samples)
		for k in shapes.size():
			if shared[k]:
				for field in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]:
					shapes[k][field] = base[field]
			else:
				_deform(shapes[k], form, samples)
		if household and mat is StandardMaterial3D and mat.resource_name == "FaceEyelash":
			mat = Household.brow(base, shapes, mat)
		mesh.add_surface_from_arrays(src.surface_get_primitive_type(surface), base, shapes)
		mesh.surface_set_name(surface, src.surface_get_name(surface))
		mesh.surface_set_material(surface, mat)
	return mesh


static func _deform(data: Array, form: Callable, samples: Dictionary) -> void:
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = data[Mesh.ARRAY_TANGENT] if data[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	for i in vertices.size():
		var p := vertices[i]
		if not samples.has(p):
			var q: Vector3 = form.call(p)
			var jac := Basis.IDENTITY
			if p != q:
				for j in 3:
					var pt := p + Basis.IDENTITY[j] * STEP
					jac[j] = (form.call(pt) - q) / STEP
			samples[p] = Transform3D(jac, q)
		var xf: Transform3D = samples[p]
		if xf.origin == p:
			continue
		vertices[i] = xf.origin
		var n := (xf.basis.inverse().transposed() * normals[i]).normalized()
		normals[i] = n
		if tangents.is_empty():
			continue
		var t := xf.basis * Vector3(tangents[4 * i], tangents[4 * i + 1], tangents[4 * i + 2])
		t = t.slide(n).normalized()
		for j in 3:
			tangents[4 * i + j] = t[j]
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	if not tangents.is_empty():
		data[Mesh.ARRAY_TANGENT] = tangents
