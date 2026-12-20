extends RefCounted
## Close-range costume work, in the supplied outfits' bind space. Each outfit gets one batch
## of raised trim and one of hair offshoots. The same meshes are shared by wardrobe changes.
## Nothing here edits the source GLBs, expressions, collision hulls or the seated drape.

const GOLD := Color("e7a85c")
const LIGHT := Color("ffe5a1")
const DARK := Color("694051")
const INK := Color("392950")
const ENAMEL := Color("4288be")
const SILVER := Color("e0dced")
const UNDER := Color("9f9abd")
const OUTFITS := ["char_elaina", "char_elaina_apprentice", "char_elaina_voile", "char_fran"]
static var _cache := {}

var _pos := PackedVector3Array()
var _normal := PackedVector3Array()
var _uv := PackedVector2Array()
var _col := PackedColorArray()
var _tri := PackedInt32Array()
var _joints := PackedInt32Array()
var _weights := PackedFloat32Array()
var _skin: Skin
var _bind := 0
var _hair: Array
var _bands := {}   # centimetre slices of the source locks for weight transfer


## Two sleeves in the apprentice asset are tubes with seven bone-weighted sections.
## Resample the profile, normals and weights together, easing through shoulder and elbow.
## UV layout identifies the controls even when the importer reorders the vertices.
static func tailor(root: Node, id: String) -> void:
	if id != "char_elaina_apprentice" or G.quality.get("name") == "low":
		return
	var mi := root.find_child("apprentice_blouse", true, false) as MeshInstance3D
	if not mi or not mi.mesh or mi.mesh.get_surface_count() != 1 or mi.mesh.get_blend_shape_count():
		return
	if not _cache.has("sleeves"):
		var work = new()
		_cache.sleeves = work._sleeves(mi.mesh)
	if _cache.sleeves:
		mi.mesh = _cache.sleeves


func _sleeves(source: Mesh) -> ArrayMesh:
	var a := source.surface_get_arrays(0)
	const COLS := 37  # 36 angular intervals plus the UV seam
	const ROWS := 7
	const STEPS := 24
	var count := 2 * ROWS * COLS
	var ctrl := PackedInt32Array()
	ctrl.resize(count)
	ctrl.fill(-1)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if p.size() != count or not a[Mesh.ARRAY_TEX_UV] or not a[Mesh.ARRAY_BONES] or a[Mesh.ARRAY_BONES].size() != 4 * count:
		return null
	for i in count:
		var uv: Vector2 = a[Mesh.ARRAY_TEX_UV][i]
		var u := roundi(uv.x * (COLS - 1))
		var v := roundi(uv.y * (ROWS - 1))
		if u < 0 or u >= COLS or v < 0 or v >= ROWS:
			return null
		var slot := (ROWS * int(p[i].x > 0.0) + v) * COLS + u
		if ctrl[slot] >= 0:
			return null
		ctrl[slot] = i
	for side in 2:
		for step in STEPS + 1:
			var v := float(step) / STEPS
			var row := v * (ROWS - 1)
			var mid := roundi(row)
			var t := row - mid
			var factors := Vector3(0.5 * (0.5 - t) * (0.5 - t), 0.75 - t * t, 0.5 * (0.5 + t) * (0.5 + t))
			if step == 0 or step == STEPS:
				factors = Vector3.UP
			# The entire section has the same weights in the supplied asset.
			var bone_mix := {}
			var offsets := PackedInt32Array()
			for j in 3:
				var offset := (side * ROWS + clampi(mid + j - 1, 0, ROWS - 1)) * COLS
				offsets.append(offset)
				for k in 4:
					var index := 4 * ctrl[offset] + k
					var bone: int = a[Mesh.ARRAY_BONES][index]
					var w: float = factors[j] * a[Mesh.ARRAY_WEIGHTS][index]
					if w > 0.0:
						bone_mix[bone] = float(bone_mix.get(bone, 0.0)) + w
			if bone_mix.is_empty() or bone_mix.size() > 4:
				return null
			var bones := bone_mix.keys()
			var start := _pos.size()
			for col in COLS:
				var pt := Vector3.ZERO
				var n := Vector3.ZERO
				for j in 3:
					var idx := ctrl[offsets[j] + col]
					pt += p[idx] * factors[j]
					n += (a[Mesh.ARRAY_NORMAL][idx] as Vector3) * factors[j]
				# Turn the open seam into the bodice, where the original cap protruded by the collar.
				var seam := (1.0 - smoothstep(0.068, 0.112, absf(pt.x))) * smoothstep(1.246, 1.29, pt.y)
				pt.y -= 0.034 * seam
				# Linen gathers between the sleeve ties. Ease to zero at the
				# wrist and shoulder and leave room for the elbow to bend.
				var fullness := smoothstep(0.16, 0.30, v) * (1.0 - smoothstep(0.36, 0.49, v))
				fullness += smoothstep(0.50, 0.65, v) * (1.0 - smoothstep(0.70, 0.84, v))
				var phase := 6.0 * atan2(n.y, n.z) + 2.7 * v
				pt += n.normalized() * fullness * (0.0032 + 0.0026 * cos(phase))
				n += Vector3(0, n.z, -n.y) * (0.29 * fullness * sin(phase))
				_pos.append(pt)
				_normal.append(n.normalized())
				_uv.append(Vector2(float(col) / (COLS - 1), v))
				for k in 4:
					_joints.append(bones[k] if k < bones.size() else 0)
					_weights.append(bone_mix[bones[k]] if k < bones.size() else 0.0)
				if step > 0 and col > 0:
					var end := start + col
					_triangle(end - COLS - 1, end - 1, end)
					_triangle(end - COLS - 1, end, end - COLS)
	var dst := []
	dst.resize(Mesh.ARRAY_MAX)
	dst[Mesh.ARRAY_VERTEX] = _pos
	dst[Mesh.ARRAY_NORMAL] = _normal
	dst[Mesh.ARRAY_TEX_UV] = _uv
	dst[Mesh.ARRAY_BONES] = _joints
	dst[Mesh.ARRAY_WEIGHTS] = _weights
	dst[Mesh.ARRAY_INDEX] = _tri
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dst)
	mesh.surface_set_material(0, source.surface_get_material(0))
	return mesh


static func dress(sk: Skeleton3D, id: String) -> void:
	if not sk or not OUTFITS.has(id) or str(G.quality.get("name", "high")) == "low":
		return
	var source := sk.get_node_or_null("fran_hair" if id == "char_fran" else "akari_hair") as MeshInstance3D
	if source == null or not source.skin or not source.mesh:
		return
	var key := id  # the two outfits may reference identical hair
	if not _cache.has(key):
		var work = new()
		_cache[key] = work._make(sk, source, id)
	var mesh: ArrayMesh = _cache[key]
	if mesh == null:
		return
	var part := MeshInstance3D.new()
	part.name = "CostumeDetail"
	part.mesh = mesh
	part.skin = source.skin
	part.skeleton = source.skeleton
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visibility_range_end = 8.0 if G.quality.get("name") == "med" else 14.0
	part.visibility_range_end_margin = 1.0
	sk.add_child(part)


func _make(sk: Skeleton3D, source: MeshInstance3D, id: String) -> ArrayMesh:
	_skin = source.skin
	var mesh := ArrayMesh.new()
	var fran := id == "char_fran"
	if not fran and id != "char_elaina_voile" and _use(sk, "J_Bip_C_UpperChest"):
		_collar()
		# A brass frame on the centre knot, a little blue glass and a drop below it.
		_badge(Vector3(0, 1.224, 0.140), Vector3.BACK, 0.015, ENAMEL)
		_jewel(Vector3(0, 1.201, 0.142), Vector3.BACK, 0.004, 0.0075, LIGHT)
	if id == "char_elaina_apprentice":
		for side in [-1, 1]:
			if _use(sk, "J_Bip_L_LowerArm" if side == 1 else "J_Bip_R_LowerArm"):
				_cuff(side)
	elif _use(sk, "J_Bip_C_Head"):
		var hat := sk.get_node_or_null("fran_hat" if fran else "akari_witch_hat") as MeshInstance3D
		if hat and hat.mesh:
			_brim(hat.mesh.surface_get_arrays(0))
			var centre := Vector3(-0.042, 1.589, 0.048) if fran else Vector3(0.060, 1.589, 0.055)
			var n := Vector3(-0.5 if fran else 0.68, 0.28, 0.75).normalized()
			_badge(centre + n * 0.003, n, 0.034, Color("e65258") if fran else Color("9462b8"))
			# Two unequal, swept enamel leaves rising out of the setting.
			var side := Vector3.UP.cross(n).normalized() * (-1.0 if fran else 1.0)
			for i in 2:
				var h := centre + n * 0.003
				var end := h + side * (0.082 - 0.046 * i) + Vector3.UP * (0.085 + 0.038 * i)
				_lock(h, h + side * 0.044, end - Vector3.UP * 0.027, end, 0.014 - 0.004 * i, n,
					LIGHT if i == 0 else Color("c0878c"), false)
	_flush(mesh, "cloth_detail_silk", false)
	if not fran:
		_hair = source.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
		if _hair[Mesh.ARRAY_BONES] != null and _hair[Mesh.ARRAY_BONES].size() == 4 * vertices.size():
			for i in vertices.size():
				var band := roundi(vertices[i].y * 100.0)
				if not _bands.has(band):
					_bands[band] = []
				_bands[band].append(i)
			_tresses()
			_flush(mesh, "Hair_fine", true)
	return mesh if mesh.get_surface_count() > 0 else null


func _use(sk: Skeleton3D, bone: String) -> bool:
	var idx := sk.find_bone(bone)
	if idx < 0:
		return false
	for i in _skin.get_bind_count():
		var name := _skin.get_bind_name(i)
		if name == bone or (name == &"" and _skin.get_bind_bone(i) == idx):
			_bind = i
			return true
	return false


func _point(p: Vector3, n: Vector3, c: Color, uv := Vector2.ZERO, src := -1) -> void:
	_pos.append(p)
	_normal.append(n.normalized())
	_col.append(c.srgb_to_linear())
	_uv.append(uv)
	for k in 4:
		_joints.append(_hair[Mesh.ARRAY_BONES][4 * src + k] if src >= 0 else _bind)
		_weights.append(_hair[Mesh.ARRAY_WEIGHTS][4 * src + k] if src >= 0 else (1.0 if k == 0 else 0.0))


func _flush(mesh: ArrayMesh, label: String, is_hair: bool, shapes: Array = []) -> void:
	if _tri.is_empty():
		return
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _pos
	a[Mesh.ARRAY_NORMAL] = _normal
	a[Mesh.ARRAY_COLOR] = _col
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_BONES] = _joints
	a[Mesh.ARRAY_WEIGHTS] = _weights
	a[Mesh.ARRAY_INDEX] = _tri
	var index := mesh.get_surface_count()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, shapes)
	var mat := StandardMaterial3D.new()
	mat.resource_name = label
	mat.vertex_color_use_as_albedo = true
	if is_hair:
		mat.set_meta("extras", {"hairStyle": "silver-witch"})
	var cel := Look.cel(mat, "hair" if is_hair else "cloth",
		{"head_c": Vector3(0.0, 1.410, 0.0265), "head_rigid": is_hair, "hair_top": 0.115})
	mesh.surface_set_material(index, cel)
	_pos.clear()
	_normal.clear()
	_col.clear()
	_uv.clear()
	_tri.clear()
	_joints.clear()
	_weights.clear()


func _triangle(a: int, b: int, c: int) -> void:
	var normal := (_pos[b] - _pos[a]).cross(_pos[c] - _pos[a])
	var flip := normal.dot(_normal[a] + _normal[b] + _normal[c]) > 0.0
	_tri.append(a)
	_tri.append(c if flip else b)
	_tri.append(b if flip else c)


func _bridge(base: int, count: int) -> void:
	for j in count:
		var a := base + j
		var b := base + (j + 1) % count
		_triangle(a, b, b + count)
		_triangle(a, b + count, a + count)


func _jewel(center: Vector3, n: Vector3, width: float, height: float, tint: Color, star := false) -> void:
	var right := Vector3.UP.cross(n).normalized()
	var up := n.cross(right)
	var start := _pos.size()
	var steps := 16 if star else 10
	_point(center + n * width * 0.38, n, tint.lightened(0.48))
	for i in steps:
		var a := TAU * i / steps
		var ratio := 1.0
		if star:
			ratio = 1.0 if i % 4 == 0 else (0.63 if i % 2 == 0 else 0.38)
		var radial := right * cos(a) + up * sin(a)
		var p := center + (right * (cos(a) * width) + up * (sin(a) * height)) * ratio
		_point(p, radial + n * 0.52, tint.lerp(LIGHT, 0.35 * maxf(0.0, sin(a))))
	for i in steps:
		_triangle(start, start + 1 + i, start + 1 + (i + 1) % steps)


func _badge(center: Vector3, n: Vector3, r: float, gem: Color) -> void:
	_jewel(center, n, r, 1.18 * r, DARK, true)
	_jewel(center + n * r * 0.08, n, 0.92 * r, 1.07 * r, LIGHT, true)
	_jewel(center + n * r * 0.31, n, 0.50 * r, 0.57 * r, GOLD)
	_jewel(center + n * r * 0.38, n, 0.35 * r, 0.44 * r, gem)
	_jewel(center + n * r * 0.51 + Vector3.UP * (r * 0.15), n, r * 0.095, r * 0.09, Color.WHITE)


## The blouse and this folded edge share the upper-chest bind. The last three
## rings turn inwards to cover the gap behind the neck when she looks up.
func _collar() -> void:
	# 28 sides keep even the travelling outfit under the existing 6,000 triangle cap.
	const SIDES := 28
	var start := _pos.size()
	var fabric := Color("f4ebea")
	var levels := [
		Vector4(1.278, 0.053, 0.056, 0.068), Vector4(1.287, 0.051, 0.052, 0.065),
		Vector4(1.289, 0.051, 0.052, 0.065), Vector4(1.291, 0.051, 0.051, 0.064),
		Vector4(1.298, 0.049, 0.047, 0.061), Vector4(1.300, 0.0495, 0.047, 0.061),
		Vector4(1.3015, 0.0495, 0.047, 0.061), Vector4(1.305, 0.047, 0.045, 0.059),
		Vector4(1.306, 0.042, 0.038, 0.055), Vector4(1.303, 0.030, 0.023, 0.043)]
	var colors := [fabric, fabric, GOLD, INK, INK, LIGHT, GOLD, fabric, fabric, Color("a994ad")]
	for i in levels.size():
		var r: Vector4 = levels[i]
		for j in SIDES:
			var a := TAU * j / float(SIDES)
			var z := cos(a)
			var petal := 0.0013 * cos(a * 8.0) * smoothstep(3.0, 7.0, float(i))
			var p := Vector3(sin(a) * r.y, r.x + petal, z * (r.z if z >= 0.0 else r.w))
			var n := Vector3(sin(a), 0.34, z).normalized()
			n = n.lerp(Vector3.UP, smoothstep(6.0, 9.0, float(i)))
			_point(p, n, colors[i], Vector2(j / float(SIDES), i / 9.0))
		if i:
			_bridge(start + (i - 1) * SIDES, SIDES)


func _cuff(side: int) -> void:
	# Narrow satin with a rolled warm edge. The cuff tapers away from the linen.
	var start := _pos.size()
	var colors := [GOLD, LIGHT, INK, Color("735278"), INK, LIGHT, GOLD]
	for i in colors.size():
		var x: float = [0.466, 0.468, 0.470, 0.474, 0.478, 0.480, 0.482][i]
		for j in 28:
			var a := TAU * j / 28.0
			var n := Vector3(0.0, cos(a), sin(a))
			var radius := 0.049 + (0.001 if i == 1 or i == 5 else 0.0)
			_point(Vector3(x * side, 1.219, 0.005) + n * radius, n, colors[i])
		if i > 0:
			_bridge(start + 28 * (i - 1), 28)
	_badge(Vector3(side * 0.474, 1.219, 0.055), Vector3.BACK, 0.009, ENAMEL)


## Fit the rolled edge to the actual waved brim, including the upturned side.
func _brim(a: Array) -> void:
	if not a[Mesh.ARRAY_TEX_UV]:
		return
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	# Follow the UV row of the outermost vertex. Polar bins can jump onto the
	# underside where the brim curves sharply or when a narrow angle has no sample.
	var edge := 0.0
	var radius := 0.04
	for i in verts.size():
		var r := verts[i].x * verts[i].x + verts[i].z * verts[i].z
		if r > radius:
			edge = uv[i].y
			radius = r
	var row := []
	for i in verts.size():
		var p := verts[i]
		if absf(uv[i].y - edge) < 0.0005 and p.x * p.x + p.z * p.z > 0.04:
			row.append(i)
	if row.size() < 24:
		return
	row.sort_custom(func(i, j): return uv[i].x < uv[j].x)
	var filled := PackedVector3Array()
	for i in row:
		if filled.is_empty() or filled[-1].distance_squared_to(verts[i]) > 0.000001:
			filled.append(verts[i])
	if filled.size() < 24:
		return
	if filled[0].distance_squared_to(filled[-1]) < 0.000001:
		filled.resize(filled.size() - 1)
	if filled[0].cross(filled[1]).y > 0.0:
		filled.reverse()
	var start := _pos.size()
	for i in filled.size():
		var p := filled[i]
		var d := (filled[(i + 1) % filled.size()] - filled[i - 1]).normalized()
		var outward := Vector3.UP.cross(d).normalized()
		var up := d.cross(outward)
		for j in 6:
			var angle := TAU * j / 6.0
			var n := cos(angle) * outward + sin(angle) * up
			_point(p + n * 0.0027, n, GOLD if j < 3 else DARK)
		if i:
			_bridge(start + 6 * (i - 1), 6)
	var last := _pos.size() - 6
	for j in 6:
		var k := (j + 1) % 6
		_triangle(last + j, last + k, start + k)
		_triangle(last + j, start + k, start + j)


## Four-influence skin copied from the parent lock per cross-section. Search only the nearest
## height bands so a tip stays with its own lock. Also handles the hair tied over one shoulder.
func _nearest(p: Vector3) -> int:
	var pts: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
	var key := clampi(roundi(p.y * 100.0), 98, 151)
	var best := 0
	var dist := INF
	for k in range(key - 1, key + 2):
		if not _bands.has(k):
			continue
		for i in _bands[k]:
			var d := p.distance_squared_to(pts[i])
			if d < dist:
				dist = d
				best = i
	return best


## A flattened, convex section swept down a cubic, tapered to a sharp end. The root starts
## inside the source mass, fine offshoots separate toward their ends. Width is a half-width.
func _lock(a: Vector3, b: Vector3, c: Vector3, d: Vector3, width: float, normal: Vector3, tint: Color, hair := true) -> void:
	var start := _pos.size()
	# Spend more rings on long curls. Fine split ends are shorter than
	# the cheek and share the same draw and skin as the other tresses.
	var fine := hair and width <= 0.005
	var steps := (11 if width >= 0.002 else 10) if fine else (16 if hair else 10)
	var section := 6 if fine else 8
	for i in steps + 1:
		var t := float(i) / steps
		var center := a.bezier_interpolate(b, c, d, t)
		var tangent := a.bezier_derivative(b, c, d, t).normalized()
		var side := tangent.cross(normal).normalized()
		var outside := side.cross(tangent)
		var radius := width * (0.016 + pow(maxf(sin(t * PI), 0.0), 0.68) * (1.32 - 0.62 * t))
		var anchor := _nearest(center) if hair else -1
		for j in section:
			var phase := TAU * j / section
			var p := center + (side * cos(phase) + outside * (sin(phase) * 0.36)) * radius
			var n := side * cos(phase) * 0.62 + outside * sin(phase)
			var col := tint if j != 1 else tint.lightened(0.18)
			_point(p, n, col, Vector2(cos(phase) * 0.48 + 0.5, 0.22 - 0.09 * sin(phase)), anchor)
		if i:
			_bridge(start + section * (i - 1), section)


func _tresses() -> void:
	# Fine strands split from the main fringe. Keep the tips off the pupils.
	_lock(Vector3(-0.033, 1.478, 0.077), Vector3(-0.047, 1.441, 0.110),
		Vector3(0.009, 1.431, 0.115), Vector3(-0.005, 1.398, 0.100), 0.0039, Vector3.BACK, SILVER)
	_lock(Vector3(-0.022, 1.475, 0.079), Vector3(-0.005, 1.456, 0.109),
		Vector3(0.025, 1.426, 0.113), Vector3(0.011, 1.409, 0.099), 0.0023, Vector3.BACK, SILVER)
	_lock(Vector3(0.014, 1.481, 0.078), Vector3(0.022, 1.447, 0.096),
		Vector3(0.073, 1.445, 0.097), Vector3(0.061, 1.404, 0.081), 0.0043, Vector3.BACK, SILVER)
	_lock(Vector3(-0.050, 1.47, 0.055), Vector3(-0.068, 1.431, 0.098),
		Vector3(-0.044, 1.437, 0.099), Vector3(-0.047, 1.412, 0.086), 0.0035, Vector3.BACK, SILVER)
	# One larger curled bevel on the main fringe and a loose long lock
	# which catches the light on the back of the walking silhouette.
	_lock(Vector3(-0.041, 1.482, 0.071), Vector3(-0.035, 1.442, 0.115),
		Vector3(0.008, 1.431, 0.110), Vector3(-0.003, 1.399, 0.096), 0.0048, Vector3.BACK, Color("d3cfe8"))
	_lock(Vector3(-0.019, 1.488, -0.064), Vector3(-0.114, 1.379, -0.145),
		Vector3(-0.034, 1.196, -0.224), Vector3(-0.128, 1.062, -0.192), 0.0049, Vector3.FORWARD, Color("efedfa"))
	# Counter-curves split away before the temple. The two sides have
	# different lengths and colour so the silhouette survives a turn.
	_lock(Vector3(-0.027, 1.471, 0.086), Vector3(-0.033, 1.438, 0.115),
		Vector3(0.009, 1.416, 0.110), Vector3(0.002, 1.398, 0.098), 0.0018, Vector3.BACK, Color("f5efff"))
	_lock(Vector3(0.015, 1.469, 0.075), Vector3(0.033, 1.437, 0.101),
		Vector3(0.066, 1.431, 0.098), Vector3(0.051, 1.408, 0.087), 0.0017, Vector3.BACK, Color("dad9f7"))
	_lock(Vector3(-0.058, 1.463, 0.062), Vector3(-0.073, 1.432, 0.092),
		Vector3(-0.052, 1.419, 0.091), Vector3(-0.060, 1.400, 0.083), 0.0016, Vector3.BACK, Color("edeaff"))
	_lock(Vector3(0.058, 1.424, 0.055), Vector3(0.088, 1.402, 0.071),
		Vector3(0.078, 1.359, 0.080), Vector3(0.046, 1.357, 0.079), 0.0019, Vector3.BACK, Color("b5bade"))
	for sign_x in [-1.0, 1.0]:
		var s: float = sign_x
		var outward := Vector3(0.78 * s, 0.0, -0.63)
		_lock(Vector3(0.064 * s, 1.458, -0.045), Vector3(0.093 * s, 1.292, -0.112),
			Vector3(0.206 * s, 1.238, -0.133), Vector3(0.145 * s, 1.035 + 0.014 * s, -0.181), 0.015, outward, UNDER)
		_lock(Vector3(0.088 * s, 1.401, -0.06), Vector3(0.144 * s, 1.258, -0.113),
			Vector3(0.181 * s, 1.188, -0.142), Vector3(0.188 * s, 1.11 - 0.024 * s, -0.148), 0.0065, outward, SILVER)
		_lock(Vector3(0.037 * s, 1.421, -0.113), Vector3(0.082 * s, 1.333, -0.164),
			Vector3(0.153 * s, 1.158, -0.219), Vector3(0.064 * s, 0.984 - 0.012 * s, -0.216), 0.013, Vector3.FORWARD, SILVER)
		_lock(Vector3(0.044 * s, 1.459, 0.038), Vector3(0.113 * s, 1.413, 0.045),
			Vector3(0.091 * s, 1.366, 0.078), Vector3(0.067 * s, 1.353 + 0.005 * s, 0.064), 0.005, Vector3.BACK, SILVER)
		_lock(Vector3(0.053 * s, 1.437, 0.025), Vector3(0.126 * s, 1.367, 0.037),
			Vector3(0.122 * s, 1.303, 0.092), Vector3(0.1 * s, 1.237, 0.139), 0.0065, Vector3.BACK, SILVER)
	_lock(Vector3(0.014, 1.437, -0.111), Vector3(0.043, 1.274, -0.191),
		Vector3(-0.055, 1.102, -0.226), Vector3(0.012, 1.012, -0.223), 0.012, Vector3.FORWARD, SILVER)
	_lock(Vector3(0.092, 1.222, 0.143), Vector3(0.102, 1.169, 0.18),
		Vector3(0.133, 1.145, 0.168), Vector3(0.17, 1.123, 0.145), 0.006, Vector3.BACK, SILVER)
