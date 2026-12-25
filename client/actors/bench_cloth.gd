extends RefCounted
## A long, open coat over a long skirt. The rig binds both hems straight
## to the thighs. In a seat that wraps the back of the coat *through* the
## boards. Fit two corrective shapes once, in the space of the actual
## retargeted clips. The cuffs, boot laces and the standing skin stay as
## authored. No vertex uploads during play.
const CLOTH := [&"fran_coat", &"fran_edge", &"fran_skirt", &"fran_lining", &"fran_metal",
	&"mother_skirt", &"mother_sash", SHORT, &"saya_coat", &"saya_edge", &"saya_sash"]
const SHORT := &"saya_skirt"
## On the grass the tails of her jacket, their piping and the ends of her belt lie out on that skirt: how thick each lies on it (m), from
## the belt down (bind heights), and the share of the bell their length takes up. On a chair they hang beside her as they do in the clip.
const OVER := {&"saya_coat": 0.009, &"saya_edge": 0.013, &"saya_sash": 0.017}
const TAILS := [0.985, 0.930, 0.50, 0.47]
const CLIPS := ["sit", "sit_ground"]
const CACHE := &"cottage_seats"
const SOLE := 0.034
# Coordinates in metres on the dressed figure: height of the fabric in
# the bind pose, half width, front and back Z, height over the knees,
# height under the lap. The rear rolls over the nose of the bench before
# falling. On the grass the right knee is tucked up higher than the left.
const BENCH := [
	[1.13, 0.139, 0.122, -0.118, 0.775, 0.767],
	[0.992, 0.172, 0.185, -0.149, 0.676, 0.610],
	[0.859, 0.216, 0.322, -0.137, 0.646, 0.497],
	[0.684, 0.245, 0.466, 0.225, 0.588, 0.506],
	[0.464, 0.268, 0.504, 0.267, 0.409, 0.351],
	[0.218, 0.301, 0.541, 0.246, 0.206, 0.183],
	[0.088, 0.313, 0.531, 0.226, 0.124, 0.102],
]
const GROUND := [
	[1.13, 0.14, 0.122, -0.118, 0.313, 0.294],
	[0.992, 0.175, 0.142, -0.169, 0.254, 0.143],
	[0.859, 0.228, 0.231, -0.198, 0.408, 0.056],
	[0.684, 0.264, 0.38, -0.124, 0.442, 0.047],
	[0.464, 0.279, 0.506, 0.074, 0.322, 0.039],
	[0.218, 0.302, 0.635, 0.155, 0.191, 0.044],
	[0.088, 0.35, 0.689, 0.146, 0.106, 0.049],
]
## Saya's short skirt, and the flower girl's, who wears the same cut, hung down through the seat and left the thighs bare. Sitting down
## it is drawn over the lap and the knees and tucked in round the shins: from no side can one look under it. On the figure itself,
## unscaled: height of the cloth in the bind pose, half width, front and back Z, how far it has fallen from the lap to the seat, how
## square it lies round the legs (1 round).
const SHORT_BENCH := [[1.016, 0.115, 0.080, -0.100, 0.0, 1.0], [0.974, 0.150, 0.100, -0.125, 0.0, 0.80], [0.932, 0.168, 0.150, -0.145, 0.0, 0.70],
	[0.890, 0.174, 0.265, -0.160, 0.0, 0.65], [0.849, 0.170, 0.386, -0.172, 0.06, 0.62], [0.807, 0.172, 0.418, -0.186, 0.62, 0.62],
	[0.765, 0.182, 0.428, -0.205, 1.0, 0.62]]
## the lap under it from the knees back: Z, height over the right leg, over the left
const LAP_BENCH := [[0.42, 0.519, 0.519], [0.30, 0.547, 0.547], [0.22, 0.558, 0.558], [0.12, 0.564, 0.564], [0.06, 0.562, 0.562], [-0.02, 0.549, 0.549],
	[-0.14, 0.470, 0.470], [-0.21, 0.418, 0.418]]
## On the grass she sits on her heels (clip_lib.gd SEATS) and it is spread round her like a bell: height of the cloth in the bind
## pose, then how far out and how high it lies before her, at her sides, behind her, and how deep its folds go.
const SPREAD := [[1.016, 0.055, 0.355, 0.115, 0.355, -0.120, 0.355, 0.0], [0.974, 0.128, 0.226, 0.158, 0.290, -0.162, 0.292, 0.001],
	[0.932, 0.218, 0.182, 0.188, 0.218, -0.196, 0.230, 0.004], [0.890, 0.302, 0.142, 0.216, 0.148, -0.232, 0.176, 0.008],
	[0.849, 0.362, 0.092, 0.246, 0.084, -0.274, 0.128, 0.012], [0.807, 0.394, 0.042, 0.276, 0.036, -0.318, 0.074, 0.016],
	[0.765, 0.420, 0.008, 0.300, 0.008, -0.346, 0.012, 0.020]]
var _pieces: Array[MeshInstance3D] = []
var _sole := SOLE                    # m, how much higher the figure sits so that her boots stand on the boards …
var _turf := 1.0                     # … and whether her heels are lifted out of the grass
var _amount := Vector2.ZERO
var _hill := Vector3.INF
var _tilt := Quaternion.IDENTITY


## Take the grade once at a seated anchor. Use a short chord rather
## than the normal of any single bumpy triangle under the hip.
func on_hill(world, p: Vector3, yaw: float) -> Basis:
	if p != _hill:
		_hill = p
		var x: float = world.height_at(p.x - 0.48, p.z) - world.height_at(p.x + 0.48, p.z)
		var z: float = world.height_at(p.x, p.z - 0.48) - world.height_at(p.x, p.z + 0.48)
		var normal := (Vector3.UP * 0.96 + Vector3(x, 0, z).limit_length(0.27)).normalized()
		_tilt = Quaternion(Vector3.UP, normal)
	return Basis(Quaternion.IDENTITY.slerp(_tilt, smoothstep(0.0, 1.0, _amount.y))) * Basis(Vector3.UP, yaw)


## Sample the library's lower-body transforms. Skin a posed point by the
## weighted matrix, or inverse-skin it to make an ordinary corrective key.
static func _clip(actor, clip: String) -> Array[Transform3D]:
	var sk: Skeleton3D = actor.skeleton
	var anim: Animation = actor.tree.get_animation(actor._anim_of(clip))
	var transforms: Array[Transform3D] = []
	for b in sk.get_bone_count():
		transforms.append(sk.get_bone_rest(b))
	for i in anim.get_track_count():
		if anim.track_get_key_count(i) == 0:
			continue
		var bn := anim.track_get_path(i).get_concatenated_subnames()
		var b := sk.find_bone(bn)
		if b < 0:
			continue
		var p := transforms[b]
		if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			p.basis = Basis(anim.track_get_key_value(i, 0) as Quaternion)
		elif anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
			p.origin = anim.track_get_key_value(i, 0)
		transforms[b] = p
	for b in transforms.size():
		var parent := sk.get_bone_parent(b)
		if parent >= 0:
			transforms[b] = transforms[parent] * transforms[b]
	return transforms


func install(actor) -> void:
	var poses := []
	var sk: Skeleton3D = actor.skeleton
	for id in CLOTH:
		var part := sk.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not part or not part.mesh is ArrayMesh or not part.skin:
			continue
		var mesh := part.mesh as ArrayMesh
		if mesh.get_surface_count() != 1 or mesh.get_blend_shape_count():
			continue
		if not mesh.has_meta(CACHE):
			if poses.is_empty():
				for clip in CLIPS:
					if actor._anim_of(clip) == "":
						return
					poses.append(_clip(actor, clip))
			mesh.set_meta(CACHE, _shape(part, sk, poses, actor.model.scale.x))
		part.mesh = mesh.get_meta(CACHE)
		_pieces.append(part)
		if id == SHORT:
			_sole = 0.0
			_turf = 0.0


func tick(actor, dt: float) -> float:
	var state: String = actor.current
	var goal := Vector2.RIGHT if state == "sit" else (Vector2.DOWN if state == "sit_ground" else Vector2.ZERO)
	if goal != _amount:
		_amount = _amount.move_toward(goal, dt * 5.0)
		var a := smoothstep(0.0, 1.0, _amount.x)
		var b := smoothstep(0.0, 1.0, _amount.y)
		actor.pose.seated_lap = a
		actor.pose.seated_grass = b * _turf
		if actor.pose.panels:
			actor.pose.panels.weight = 1.0 - maxf(a, b)   # these shapes are cut for chains on the thighs …
		actor.hold_skirts(maxf(a, b))                     # … that lie still there
		for n in _pieces:
			n.set_blend_shape_value(0, a)
			n.set_blend_shape_value(1, b)
	return _sole * _amount.x


static func _shape(part: MeshInstance3D, sk: Skeleton3D, poses: Array, unit: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape(&"bench")
	mesh.add_blend_shape(&"meadow")
	var source := part.mesh.surface_get_arrays(0)
	var skin := part.skin
	var lower := PackedByteArray()
	var bindings := PackedInt32Array()
	var hung := PackedInt32Array()     # the cloth chains: long skirts hang on them since they fold (actor.gd _drape_long_cloth)
	for ids in Actor.cloth_chains(sk):
		hung.append_array(ids)
	for i in skin.get_bind_count():
		var bone := skin.get_bind_name(i)
		var n := sk.find_bone(bone) if bone != "" else skin.get_bind_bone(i)
		bindings.append(n)
		lower.append(int(n >= 0 and (sk.get_bone_name(n) in ["J_Bip_C_Hips", "J_Bip_L_UpperLeg", "J_Bip_R_UpperLeg"] or n in hung)))
	var keys: Array = []
	for clip in 2:
		var matrices: Array[Transform3D] = []
		for i in bindings.size():
			var index := bindings[i]
			var m: Transform3D = poses[clip][index] * skin.get_bind_pose(i) if index >= 0 else Transform3D.IDENTITY
			matrices.append(m.scaled(Vector3.ONE * unit))
		keys.append(_fit(source, part.name, matrices, lower, unit, clip == 1))
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source, keys)
	mesh.surface_set_name(0, part.mesh.surface_get_name(0))
	mesh.surface_set_material(0, part.mesh.surface_get_material(0))
	return mesh


static func _fit(a: Array, item: StringName, frames: Array[Transform3D], lower: PackedByteArray, unit: float, grass: bool) -> Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX].duplicate()
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var posed := PackedVector3Array()
	posed.resize(v.size())
	posed.fill(Vector3.INF)
	var inverses: Array[Basis] = []
	inverses.resize(v.size())
	var stride := b.size() / v.size()
	var over: float = OVER.get(item, 0.0)
	for i in v.size():
		var p := v[i] * unit
		if p.y > 1.128 or over > 0.0 and (not grass or v[i].y > TAILS[0] or v[i].y < TAILS[2]):
			continue
		var x := Vector3.ZERO
		var y := Vector3.ZERO
		var z := Vector3.ZERO
		var offset := Vector3.ZERO
		var amount := 0.0
		for j in range(i * stride, (i + 1) * stride):
			if w[j] <= 0.0:
				continue
			var mat := frames[b[j]]
			x += mat.basis.x * w[j]
			y += mat.basis.y * w[j]
			z += mat.basis.z * w[j]
			offset += mat.origin * w[j]
			amount += lower[b[j]] * w[j]
		if amount < 0.10:
			continue
		var matrix := Basis(x, y, z)
		if absf(matrix.determinant()) < 0.06:
			continue
		var to := Vector3.ZERO
		var k := 1.0 - smoothstep(0.99, 1.128, p.y)
		if over > 0.0:
			k = 1.0 - smoothstep(TAILS[1], TAILS[0], v[i].y)
			to = _short(Vector3(v[i].x, TAILS[0] - (TAILS[0] - v[i].y) * TAILS[3], v[i].z), true, over) * unit
		else:
			to = _wrap(p, item, grass) if item != SHORT else _short(v[i], grass) * unit
		inverses[i] = matrix.inverse()
		v[i] = v[i].lerp(inverses[i] * (to - offset), k)
		posed[i] = matrix * v[i] + offset
	var key := []
	key.resize(Mesh.ARRAY_MAX)
	key[Mesh.ARRAY_VERTEX] = v
	key[Mesh.ARRAY_NORMAL] = _creases(a, posed, inverses)
	key[Mesh.ARRAY_TANGENT] = a[Mesh.ARRAY_TANGENT]
	return key


## Restore cloth shading over the folded panels. An undeformed, flat
## skirt normal would still catch the light as if she were standing.
static func _creases(a: Array, posed: PackedVector3Array, inverses: Array[Basis]) -> PackedVector3Array:
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL].duplicate()
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var sums := PackedVector3Array()
	sums.resize(posed.size())
	for tri in range(0, indices.size(), 3):
		var i := indices[tri]
		var j := indices[tri + 1]
		var k := indices[tri + 2]
		if posed[i] == Vector3.INF or posed[j] == Vector3.INF or posed[k] == Vector3.INF:
			continue
		var face := (posed[j] - posed[i]).cross(posed[k] - posed[i])
		var rest := (points[j] - points[i]).cross(points[k] - points[i])
		if rest.dot(normals[i] + normals[j] + normals[k]) < 0:
			face = -face
		sums[i] += face
		sums[j] += face
		sums[k] += face
	for i in sums.size():
		if sums[i].length_squared() > 0.0000000001:
			var turned := (inverses[i] * sums[i]).normalized()
			normals[i] = normals[i].lerp(turned, 0.86).normalized()
	return normals


static func _wrap(p: Vector3, item: StringName, ground: bool) -> Vector3:
	var curve := GROUND if ground else BENCH
	var ix := 1
	while ix + 1 < curve.size() and p.y < curve[ix][0]:
		ix += 1
	var a: Array = curve[ix - 1]
	var b: Array = curve[ix]
	var t := clampf((a[0] - p.y) / (a[0] - b[0]), 0.0, 1.0)
	var width := lerpf(a[1], b[1], t)
	var front := lerpf(a[2], b[2], t)
	var back := lerpf(a[3], b[3], t)
	var lap := lerpf(a[4], b[4], t)
	var underside := lerpf(a[5], b[5], t)
	var d := Vector2(p.x, (p.z + 0.013) * 1.18).normalized()
	var phase := atan2(d.x, d.y)
	var fold := (1.0 - smoothstep(0.264, 0.946, p.y)) * (0.008 * sin(13.0 * phase) + 0.006 * cos(8.0 * phase))
	var layer := 0.0
	match item:
		&"mother_sash": layer = 0.022
		&"fran_lining": layer = 0.017
		&"fran_coat": layer = 0.024
		&"fran_edge": layer = 0.030 if p.y > 0.229 or p.z > 0.13 and p.z < 0.23 else 0.005
		&"fran_metal": layer = 0.034
	var out := layer + fold
	var u := clampf(0.5 + 0.5 * d.y, 0.0, 1.0)
	var z := lerpf(back - out, front + out, u)
	var h := lerpf(underside, lap, smoothstep(0.022, 0.885, u))
	h += out * (2.0 * u - 1.0) * (1.0 - smoothstep(0.16, 0.42, absf(p.y - 0.80)))
	if ground:
		var knee := smoothstep(0.475, 0.87, u) * (1.0 - smoothstep(0.0, 0.323, absf(p.y - 0.773)))
		var raised := 1.0 - smoothstep(0.08, 0.73, absf(d.x + 0.419))
		var low := 1.0 - smoothstep(0.1, 0.6, absf(d.x - 0.32))
		h += (0.117 * raised - 0.051 + 0.010 * low) * knee
		z += 0.062 * d.x * u - 0.041 * raised * knee
		# The straight leg props up the hem over the stiff boot cuff.
		var arch := (1.0 - smoothstep(0.047, 0.145, absf(d.x * width - 0.09))) * smoothstep(0.41, 0.536, z)
		h += 0.071 * arch + fold * u
		z += 0.045 * arch + 0.93 * fold * u
	else:
		# Give the diagonals crossing the front edge of the boards
		# clearance as well, including the longer rear panel.
		h = maxf(h, 0.488 * maxf(smoothstep(0.53, 0.595, p.y), 1.0 - smoothstep(0.201, 0.247, z))) - SOLE
		# The shorter dress has one ring fewer than the long coat. Take
		# its rear seam down onto the seat instead of bridging it in air.
		if item == &"mother_skirt":
			var seam := 1.0 - smoothstep(0.016, 0.127, absf(p.y - 0.885))
			h = lerpf(h, 0.482 - SOLE, seam * (1.0 - smoothstep(0.05, 0.24, u)))
	return Vector3(d.x * (width + out), h, z)


static func _short(p: Vector3, ground: bool, over := 0.0) -> Vector3:
	var turn := atan2(p.x, p.z + 0.013)
	var side := sin(turn)
	var ahead := cos(turn)
	if ground:
		var at := _row(SPREAD, p.y)
		var wave := 0.55 * sin(7.0 * turn + 0.9) + 0.45 * sin(4.0 * turn + 2.3)
		var far := at[0] if ahead > 0.0 else at[4]
		var out := 1.0 + at[6] * wave / 0.30
		var lie := lerpf(at[3], at[1] if ahead > 0.0 else at[5], ahead * ahead) + at[6] * 0.45 * (1.0 - wave) * smoothstep(0.02, 0.10, at[3])
		var q := Vector3(at[2] * signf(side) * pow(absf(side), 0.80) * out, lie, far * pow(absf(ahead), 0.80) * out)
		q.y -= 0.014 * exp(-pow(q.x / 0.036, 2.0)) * smoothstep(0.07, 0.16, q.z) * smoothstep(0.40, 0.34, q.z)      # between her knees
		return q + Vector3(side, 1.0, ahead) * (0.72 * over)
	var cut := _row(SHORT_BENCH, p.y)
	var fold := (0.0045 * sin(13.0 * turn) + 0.0035 * cos(8.0 * turn)) * smoothstep(0.93, 0.80, p.y)
	var x := cut[0] * signf(side) * pow(absf(side), cut[4]) + side * fold
	var z := (cut[1] if ahead > 0.0 else cut[2]) * pow(absf(ahead), cut[4]) + ahead * fold
	var lap := _row(LAP_BENCH, z)
	var h := lerpf(lap[0], lap[1], smoothstep(-0.045, 0.055, x)) - 0.012 * exp(-pow((x - 0.01) / 0.035, 2.0)) * smoothstep(0.05, 0.15, z)
	h -= smoothstep(0.105, 0.165, absf(x)) * 0.021 * smoothstep(0.96, 0.88, p.y)      # it falls over the side of the thigh
	h = lerpf(h, lerpf(0.416, 0.360, smoothstep(0.20, 0.27, z)), cut[3])
	return Vector3(x, lerpf(0.653, h, smoothstep(1.0, 0.945, p.y)), z)


## A row between two of a table whose first column falls.
static func _row(table: Array, at: float) -> PackedFloat32Array:
	var k := 1
	while k + 1 < table.size() and at < table[k][0]:
		k += 1
	var t := clampf((table[k - 1][0] - at) / (table[k - 1][0] - table[k][0]), 0.0, 1.0)
	var out := PackedFloat32Array()
	for i in range(1, table[k].size()):
		out.append(lerpf(table[k - 1][i], table[k][i], t))
	return out
