@tool
extends RefCounted
## The supporting cast also supplies the baker, herder and porter.
## Cut the garments in their shared bind space so that their creases,
## contact envelope, crowd LODs and visible actors get the same fit.
const KEY := &"household_cut"
const NEAR := &"household_fine"      # the same cut woven finer, for every tier but low
const Folds := preload("res://actors/cloth_folds.gd")
const Neckwear := preload("res://actors/neckwear.gd")
const Mantle := preload("res://actors/mantle_fit.gd")
const Waistcoat := preload("res://actors/waistcoat.gd")
const Hair := preload("res://actors/cast_hair.gd")
const Hat := preload("res://actors/cast_hat.gd")
const LOCKS := [
	&"exam_hair", &"exam_hairShade", &"exam_hairGlint",
	&"fran_hair", &"fran_hairShade", &"fran_hairGlint",
	&"saya_hair", &"saya_hairShade", &"saya_hairGlint", &"saya_accent",
]
const PALETTE := {
	&"father_hair": Color("504454"), &"father_hairShade": Color("584b59"),
	&"father_blouse": Color("e3e0d6"), &"father_collar": Color("f8edd0"),
	&"father_coat": Color("3a4956"), &"father_skirt": Color("373040"),
	&"father_leather": Color("553343"), &"father_sole": Color("291f33"),
	&"mother_hair": Color("ada7c1"), &"mother_hairShade": Color("c4bed0"),
	&"mother_hairGlint": Color("ffe4cf"), &"mother_blouse": Color("ae7c8b"),
	&"mother_collar": Color("ffedcb"), &"mother_skirt": Color("523662"),
	&"mother_sash": Color("ebc9a9"), &"mother_metal": Color("eedcc0"),
	&"innkeeper_hair": Color("663e33"), &"innkeeper_hairShade": Color("7b5347"),
	&"innkeeper_hairGlint": Color("c49164"), &"innkeeper_blouse": Color("c28a57"),
	&"innkeeper_collar": Color("ffe2b4"), &"innkeeper_skirt": Color("245057"),
	&"innkeeper_sash": Color("eadab9"), &"innkeeper_metal": Color("e2bf62"),
	&"exam_collar": Color("e3d3c0"), &"exam_edge": Color("bf986b"),
	&"fran_collar": Color("b5c4de"), &"fran_edge": Color("d4b575"),
	&"saya_blouse": Color("fde6c6"), &"saya_collar": Color("637294"),
	&"saya_coat": Color("354466"), &"saya_edge": Color("a1815d"),
	&"saya_sash": Color("d9c4be"),
}


static func fit(root: Node, fine := false) -> void:
	var layers := {}
	var key := NEAR if fine else KEY
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.name == &"akari_body" and part.get_node_or_null("../father_blouse") and part.mesh.get_surface_count() == 1 and part.mesh.get_blend_shape_count() == 0:
			if not part.mesh.has_meta(key):
				part.mesh.set_meta(key, Waistcoat.slim(part.mesh))
			part.mesh = part.mesh.get_meta(key)
			continue
		var hat := str(part.name).get_slice("_", 1) in ["hat", "hatRibbon", "hatUnder", "starDust"]
		if not hat and not PALETTE.has(part.name) and not LOCKS.has(part.name) and not Folds.takes(part.name):
			continue
		var src := part.mesh as ArrayMesh
		if not src or src.get_surface_count() != 1 or src.get_blend_shape_count():
			continue
		if not src.has_meta(key):
			if hat and layers.is_empty():
				layers = Hat.layers(part)
			src.set_meta(key, _panel(src, part, layers, fine))
		part.mesh = src.get_meta(key)


static func _panel(src: ArrayMesh, part: MeshInstance3D, layers: Dictionary, fine: bool) -> ArrayMesh:
	var piece := part.name
	var source := src.surface_get_material(0) as StandardMaterial3D
	if not source:
		return src
	var mat := source.duplicate() as StandardMaterial3D
	mat.resource_name = source.resource_name
	mat.albedo_color = PALETTE.get(piece, source.albedo_color)
	var a := src.surface_get_arrays(0)
	if piece in [&"mother_collar", &"innkeeper_collar"]:
		a = Neckwear.yoke(a, part.skin, fine)
	elif piece == &"father_collar":
		a = Neckwear.points(a, part.skin)
	elif piece in [&"fran_accent", &"exam_accent"]:
		var before: PackedVector3Array = a[Mesh.ARRAY_VERTEX].duplicate()
		Folds.lay(piece, a)               # its bands go with the sleeves
		_normals(a, before, true)
		mat.vertex_color_use_as_albedo = true
		return _mesh(src, Neckwear.ribbon(a, part.skin, Neckwear.OVER_BLOUSE if piece == &"fran_accent" else Neckwear.OVER_JABOT, fine), mat)
	elif piece in [&"mother_metal", &"innkeeper_metal"]:
		a = Neckwear.arrays(part.skin, fine, -1.0 if piece == &"innkeeper_metal" else 1.0)
		if a.is_empty():
			return src
		mat.resource_name = "cloth_shawl_wool"
		mat.set_meta(&"extras", {"finish": "wool"})      # the row of beads it stands for was brass
		mat.set_meta(&"outline", {"deep": 0.012})        # one line round it; slivers of it stood like a row of dots along the hem
		mat.vertex_color_use_as_albedo = true
		return _mesh(src, a, mat)
	var original: PackedVector3Array = a[Mesh.ARRAY_VERTEX].duplicate()
	if layers.has(piece):
		a = layers[piece]
	if piece == &"saya_blouse":
		if not preload("res://actors/blouse_neck.gd").close(a):
			return src
		if fine:
			a = Neckwear.shirt(a, part.skin)
			mat.vertex_color_use_as_albedo = true
		original = a[Mesh.ARRAY_VERTEX].duplicate()
	var hair := LOCKS.has(piece)
	if hair and not Hair.fit(part, a):
		return src
	var cape := piece in [&"exam_collar", &"exam_edge", &"fran_collar", &"fran_edge"]
	if cape and not Mantle.lay(part, a, piece.ends_with("_edge")):
		return src
	if cape and fine:                     # the band on the skirt's hem goes with its finer cloth
		a = Folds.finer(piece, a)
		var q: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in q.size():                # a little lower at the neck, for the stand collar
			q[i].y -= 0.006 * smoothstep(0.110, 0.060, Vector2(q[i].x, q[i].z + 0.008).length())
		a[Mesh.ARRAY_VERTEX] = q
		original = a[Mesh.ARRAY_VERTEX].duplicate()
	var shaped := cape or hair or layers.has(piece)
	if not shaped:
		if fine and Folds.takes(piece):
			a = Folds.finer(piece, a)
			if piece == &"saya_edge":
				a = Folds.piped(a, part.get_node_or_null("../saya_collar"))
		if piece == &"exam_blouse":
			a = Neckwear.jabot(a, part.skin, fine)
		if fine and piece in [&"exam_blouse", &"fran_blouse"]:
			a = Neckwear.stand(a, part.skin)
		original = a[Mesh.ARRAY_VERTEX].duplicate()
		shaped = _shape(piece, a, mat) or piece == &"saya_blouse"
	if Folds.takes(piece):
		shaped = true
		Folds.lay(piece, a)
		if a[Mesh.ARRAY_COLOR] != null:
			mat.vertex_color_use_as_albedo = true
	if shaped:
		_normals(a, original, Folds.takes(piece))
	if fine and piece == &"father_coat":
		var shirt := part.get_node_or_null("../father_blouse") as MeshInstance3D
		a = Waistcoat.cut(a, shirt.mesh.surface_get_arrays(0), _binds(shirt.skin, part.skin)) if shirt and shirt.skin and part.skin else Waistcoat.cut(a)
	elif fine and piece == &"father_skirt":
		a = Waistcoat.trousers(a)
	return _mesh(src, a, mat)


## The binds of one skin as another numbers them (0 for a bone the other has not).
static func _binds(from: Skin, to: Skin) -> PackedInt32Array:
	var of := {}
	for i in to.get_bind_count():
		of[to.get_bind_name(i) if to.get_bind_name(i) != &"" else to.get_bind_bone(i)] = i
	var out := PackedInt32Array()
	for i in from.get_bind_count():
		out.append(of.get(from.get_bind_name(i) if from.get_bind_name(i) != &"" else from.get_bind_bone(i), 0))
	return out


static func _mesh(src: ArrayMesh, a: Array, mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.resource_name = src.resource_name
	mesh.add_surface_from_arrays(src.surface_get_primitive_type(0), a)
	mesh.surface_set_name(0, src.surface_get_name(0))
	mesh.surface_set_material(0, mat)
	return mesh


static func _shape(piece: StringName, a: Array, mat: StandardMaterial3D) -> bool:
	var inn := piece.begins_with("innkeeper_")
	if inn:
		piece = StringName("mother_" + piece.trim_prefix("innkeeper_"))
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var colors := PackedColorArray()
	if piece in [&"father_coat", &"mother_sash"]:
		colors.resize(p.size())
	var changed := false
	for i in p.size():
		var point := _fit(piece, p[i], uv[i])
		if inn and piece in [&"mother_hair", &"mother_hairShade", &"mother_hairGlint"]:
			var curl := smoothstep(0.038, 0.076, point.z) * (1.0 - smoothstep(1.406, 1.490, point.y))
			point.x += 0.010 * curl
			point.y -= (0.005 + 0.008 * signf(point.x)) * curl
		if point != p[i]:
			changed = true
			p[i] = point
		if piece == &"father_coat":
			# Darkened facing on both sides of the button band.
			var v := minf(uv[i].x, 1.0 - uv[i].x)
			var edge := 1.0 - smoothstep(0.0, 0.025, v)
			colors[i] = Color.WHITE.lerp(Color("8e7399").srgb_to_linear(), edge)
		elif piece == &"mother_sash":
			var low := 1.0 - smoothstep(0.438, 0.57, point.y)
			var edge := 1.0 - smoothstep(0.0, 0.036, minf(uv[i].x, 1.0 - uv[i].x))
			colors[i] = Color.WHITE.lerp((Color("9ea99a") if inn else Color("de958c")).srgb_to_linear(), maxf(low * 0.45, edge * 0.71))
	if not colors.is_empty():
		mat.vertex_color_use_as_albedo = true
		a[Mesh.ARRAY_COLOR] = colors
	if changed:
		a[Mesh.ARRAY_VERTEX] = p
	return changed


static func _fit(piece: StringName, p: Vector3, uv: Vector2) -> Vector3:
	var x := absf(p.x)
	match piece:
		&"saya_sash", &"saya_edge":
			# Ease both the belt and its three fine cords around the coat.
			if piece == &"saya_sash" or (p.y > 1.0 and p.y < 1.08 and x < 0.131):
				var belt := smoothstep(0.925, 1.0, p.y)
				p.x *= 1.0 + 0.096 * belt
				p.z += 0.102 * (p.z + 0.006) * belt
				# The inner tail drapes over the gathered skirt.
				p.z += 0.006 * (1.0 - smoothstep(0.90, 0.99, p.y))
			elif x < 0.004 and p.y > 1.15:                   # two buttons, on the waistcoat below its opening
				var high := p.y > 1.17
				p = Vector3(0.0, 1.137, 0.1085) + 1.5 * (p - Vector3(0.0, 1.187, 0.111)) if high else Vector3(0.0, 1.106, 0.0955) + 1.5 * (p - Vector3(0.0, 1.157, 0.111))
			elif x < 0.12 and p.y > 1.08 and p.z > 0.0:
				p.z -= _lapel(p.y) + 0.014 * smoothstep(1.256, 1.272, p.y)      # at the neck it goes in under the shirt's collar
		&"saya_collar":
			if p.z > 0.0 and x < 0.12:
				# ... and broad enough to reach the jacket's front edge.
				var wide := maxf(x - minf(0.010 + 0.35 * (p.y - 1.088), 0.058), 0.0) * 1.55
				p.x += signf(p.x) * wide * 0.355 * smoothstep(1.09, 1.13, p.y) * smoothstep(1.240, 1.195, p.y)
				p.z -= _lapel(p.y) + 0.35 * maxf(wide - 0.020, 0.0) * smoothstep(1.240, 1.195, p.y)
		&"saya_blouse", &"fran_blouse", &"exam_blouse":
			# Flat under the jacket's fronts, and Saya's tucked into her skirt.
			if p.z > 0.0:
				p.z -= (0.013 if piece == &"saya_blouse" else 0.007) * smoothstep(0.044, 0.074, x) * smoothstep(1.03, 1.08, p.y) * smoothstep(1.25, 1.21, p.y)
			if piece == &"saya_blouse":
				var tuck := smoothstep(1.000, 0.935, p.y)
				p.x *= 1.0 - 0.13 * tuck
				p.z *= 1.0 - 0.15 * tuck
		&"saya_skirt":
			var band := smoothstep(0.930, 0.985, p.y)         # its band goes up under the belt
			p.y += 0.026 * band
			p.x *= 1.0 - 0.10 * band
			p.z *= 1.0 - 0.10 * band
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
			# Behind, its hem stands off the seat of the trousers.
			var flare := smoothstep(1.06, 0.95, p.y) * smoothstep(0.02, -0.04, p.z)
			p.z -= 0.014 * flare
			p.x *= 1.0 + 0.05 * flare
			# Over the shoulder and before the arm it lies on the shirt. It stood 2-3 cm off it: a lowered arm drew the shirt away
			# below and left a hollow strap in the air.
			var out := absf(p.x)
			var lie := smoothstep(0.050, 0.085, out) * smoothstep(1.17, 1.24, p.y) * (1.0 - 0.45 * smoothstep(0.100, 0.118, out))
			p.z *= 1.0 - (0.30 if p.z > 0.0 else 0.05) * lie
			p.y -= 0.008 * smoothstep(1.235, 1.28, p.y) * smoothstep(0.045, 0.075, out)
		&"father_blouse":
			var inset := 1.0 - smoothstep(0.134, 0.179, x)
			var yoke := smoothstep(1.079, 1.194, p.y)
			p.z *= 1.0 - 0.30 * yoke * inset * smoothstep(0.055, 0.101, x)
			p.y -= yoke * inset * smoothstep(0.065, 0.1, x) * 0.005
			# Its trunk (seven rows, none wider than 16 cm) ends inside the sleeves. A lowered arm left its square corner standing on
			# the shoulder.
			if x < 0.165 and absf(uv.y * 6.0 - 3.5) < 0.6 and absf(uv.y * 6.0 - roundf(uv.y * 6.0)) < 0.05:
				p.x *= 1.0 - 0.20 * smoothstep(0.095, 0.150, x)
			if p.y < 0.991:
				p.x *= 0.90
				p.z *= 0.947
			# It stands open round the neck, lowest in front, instead of closing under the chin.
			if x < 0.12:
				var open := smoothstep(1.258, 1.300, p.y)
				p.y -= (0.019 + 0.014 * smoothstep(-0.010, 0.035, p.z)) * open
				p.x *= 1.0 + 0.27 * open
				p.z += (0.27 * (p.z + 0.010) + 0.006 * signf(p.z)) * open
		&"father_skirt":
			var seat := smoothstep(0.72, 0.86, p.y)
			if p.y > 0.929:
				p.x *= 0.915
				p.z *= 0.86
			if p.z < 0.0:
				p.z *= 1.0 - 0.10 * seat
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
			var tuck := smoothstep(1.0, 0.965, p.y) * smoothstep(0.30, 0.22, x)      # its hem goes in under the skirt's band
			p.x *= 1.0 - 0.18 * tuck
			p.z *= 1.0 - 0.18 * tuck
		&"mother_sash":
			# The bib and the short belt have independent UV charts.
			if p.z > 0.02 and p.y > 0.848:
				p.z += 0.005 * smoothstep(0.848, 0.976, p.y)
				p.y -= 0.72 * maxf(p.y - 1.10, 0.0)        # the bib ends under the shawl
				p.z -= 0.010 * smoothstep(1.06, 1.12, p.y)
			if p.y > 1.02 and p.y < 1.06 and absf(p.z) < 0.1 and x > 0.067:
				p.x *= 1.06
	return p


## How far Saya's lapels go back at a height, to lie on her blouse and jacket instead of standing out before them.
static func _lapel(y: float) -> float:
	return 0.016 * smoothstep(1.297, 1.262, y) + 0.006 * exp(-pow((y - 1.225) / 0.025, 2.0))


static func _normals(a: Array, original: PackedVector3Array, closed := false) -> void:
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
		var prior := (original[b] - original[i]).cross(original[c] - original[i])
		if prior.dot(n[i] + n[b] + n[c]) < 0.0:
			face = -face
		summed[i] += face
		summed[b] += face
		summed[c] += face
	# the first and last thread of a closed panel lie on each other: one normal for both
	var seam := {}
	for i in n.size() if closed else 0:
		var at := Vector3i((p[i] * 20000.0).round())
		if not seam.has(at):
			seam[at] = i
		elif summed[seam[at]].dot(summed[i]) > 0.0 and n[seam[at]].dot(n[i]) > 0.5:
			var both := summed[seam[at]] + summed[i]
			summed[i] = both
			summed[seam[at]] = both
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
