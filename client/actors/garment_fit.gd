@tool
extends RefCounted
## Cut in bind space. Imported vertex numbers can change on reimport, so match
## the pieces by their actual UV charts. No work on the per-frame skinning path.
const Grid := preload("res://actors/cloth_grid.gd")
const TUCK := &"seatTuck"
const CLOAK := ["elaina_overcoat", "elaina_turnback", "elaina_hemWelt"]
const SATCHEL := Vector3(-0.83, 0.0, 0.557)              # the way the satchel's front looks
const ON_COLLAR := [0.0074, 0.0071, 0.0242, 0.0144, 0.0060, 0.0020]     # how much further out the strap's first sections lie


static func fit(root: Node, id: String) -> void:
	if id in ["char_elaina", "char_elaina_apprentice"]:
		_fit_panel(root, "elaina_ankle")
		_fit_panel(root, "traveller_skirt")
		if id == "char_elaina":
			for part in ["traveller_coat", "traveller_sleeves", "traveller_satchel", "elaina_book", "elaina_paper"] + CLOAK:
				_fit_panel(root, part)
	elif id == "char_elaina_voile":
		_full_gown(root)
	elif id == "char_saya":
		_fit_panel(root, "akari_body")
	elif id == "char_elaina_swim_a":
		_fit_panel(root, "akari_beach_shirt")
	elif id == "char_elaina_swim_b":
		_fit_panel(root, "akari_swim_neckline")
		_fit_panel(root, "akari_swim_waist")


static func _fit_panel(root: Node, label: String) -> void:
	var shirt := label == "akari_beach_shirt"
	var mi := root.find_child(label, true, false) as MeshInstance3D
	if not mi or not mi.mesh is ArrayMesh:
		return
	var src := mi.mesh as ArrayMesh
	if src.has_meta(&"fitted_panel"):
		mi.mesh = src.get_meta(&"fitted_panel")
		return
	var cloak := label in CLOAK
	var count := 6 if shirt else (8 if label == "traveller_sleeves" else (1 if label.begins_with("elaina_") else 2))
	if src.get_surface_count() < count or src.get_blend_shape_count() != (1 if shirt or cloak else 0):
		return
	if label == "akari_body" and (not src.surface_get_material(1) or src.surface_get_material(1).resource_name != "cloth_saya_stockings"):
		return
	var out := ArrayMesh.new()
	if shirt or cloak:
		if src.blend_shape_mode != Mesh.BLEND_SHAPE_MODE_NORMALIZED:
			return
		out.blend_shape_mode = src.blend_shape_mode
		out.add_blend_shape(src.get_blend_shape_name(0))
	if shirt:
		out.add_blend_shape(TUCK)
	var inner: Array
	var tights := _tights(src, _bind_like(mi.skin, "J_Bip_C_Hips")) if label == "akari_body" else []
	for s in src.get_surface_count():
		var a: Array = tights[s] if s < tights.size() else src.surface_get_arrays(s)
		var morphs: Array[Array] = []
		if shirt:
			morphs = src.surface_get_blend_shape_arrays(s)
			morphs.append(_tuck(a, s >= 4))
		elif label == "traveller_coat":
			_jacket(a)
			_swing(a, 12 if s < 2 else 0)
		elif cloak:
			morphs = src.surface_get_blend_shape_arrays(s)
			_swing(a, 8 if label != "elaina_hemWelt" else 0, morphs)
			if label == "elaina_turnback":
				_line(root.find_child("elaina_overcoat", true, false) as MeshInstance3D, a, morphs)
		elif label == "traveller_sleeves":
			if s % 4 == 0:
				inner = _sleeve_cut(a)
			var limb := "L" if s < 4 else "R"
			if s % 4 == 1:
				_shelve(a, 1.0 if s < 4 else 2.0)
			_sleeve(a, s % 4, inner, _bind_like(mi.skin, "J_Sec_Sleeve%s_2_01" % limb))
			_cap(a, _bind_like(mi.skin, "J_Bip_%s_Shoulder" % limb), _bind_like(mi.skin, "J_Bip_C_UpperChest"))
		elif label == "traveller_satchel":
			if s < 2:
				_crossing(a, inner)
				inner = a
			elif s == 4:
				_strap(a)
			elif s == 5:
				_shelve(a, 1.0)
		elif label == "elaina_ankle":
			_boot(a)
		elif label == "traveller_skirt":
			_longer(a, s)
		elif label == "elaina_book" or label == "elaina_paper":
			_book(a)
		elif s == 0:
			inner = a
		elif s == 1:
			_separate(inner, a, label == "akari_swim_waist")
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), a, morphs)
		out.surface_set_name(s, src.surface_get_name(s))
		out.surface_set_material(s, src.surface_get_material(s))
	if label == "traveller_satchel":
		out = Grid.few(out, [[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11], [10, 12, 13]])      # leather, brass
	elif label == "traveller_sleeves":
		out = Grid.few(out, [range(8)])
	src.set_meta(&"fitted_panel", out)
	mi.mesh = out


## A strip that gets a cord sewn on (needlework.gd finds its line by the chart) lies some whole sheets up in the chart: the silk sheet
## repeats, so it looks the same, and it can share a surface with the rest of its garment.
static func _shelve(a: Array, up: float) -> void:
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	for i in uv.size():
		uv[i].y += up
	a[Mesh.ARRAY_TEX_UV] = uv


## Her pleated skirt comes down to a hand's breadth over the knee joint, the ruffle to the knee, as she is painted: the model's own ended
## in the middle of the thigh. Below the hips every pleat runs on straight down; the hem is as wide as it was.
const SKIRT_FROM := 0.957
const SKIRT_LONGER := 0.100              # m at the hem
static func _longer(a: Array, piece: int) -> void:
	if piece not in [1, 2]:
		return
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i].y -= SKIRT_LONGER * (clampf((SKIRT_FROM - v[i].y) / (SKIRT_FROM - 0.688), 0.0, 1.0) if piece == 1 else 1.0)
	a[Mesh.ARRAY_VERTEX] = v
	var chart := _chart(a, 8 if piece == 1 else 4)
	if not chart.is_empty():
		_refresh_frame(a, chart)


## Her nightdress is a soft wide gown gathered under the belt. The model's own is a smooth bell whose folds are three quarters painted: here
## its folds get deeper towards the hem and the hem wider, and every layer sewn onto it moves with the cloth it lies on.
const GOWN := ["voile_pleats", "voile_ruffle", "voile_piping", "voile_linen", "voile_sheen", "voile_ribbon"]
const GOWN_TOP := 0.93                   # m, just under the belt
const GOWN_HEM := 0.20
const GOWN_FOLD := 2.3                   # share of the model's own folds added at the hem
const GOWN_WIDER := 0.034                # m at the hem
const TURN := 90                         # the folds are read in steps of 4 degrees
const STEP := 13                         # and of 6 cm
static func _full_gown(root: Node) -> void:
	var cloth := root.find_child(GOWN[0], true, false) as MeshInstance3D
	if not cloth or not cloth.mesh is ArrayMesh:
		return
	var folds := PackedFloat32Array()
	for label: String in GOWN:
		var mi := root.find_child(label, true, false) as MeshInstance3D
		if not mi or not mi.mesh is ArrayMesh or mi.mesh.get_surface_count() != 1:
			continue
		var src := mi.mesh as ArrayMesh
		if not src.has_meta(&"fitted_panel"):
			if folds.is_empty():
				folds = _folds_of(cloth.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
			var a := src.surface_get_arrays(0)
			_gather(a, folds)
			var out := ArrayMesh.new()
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			out.surface_set_name(0, src.surface_get_name(0))
			out.surface_set_material(0, src.surface_get_material(0))
			out.surface_get_material(0).set_meta(&"outline", {"deep": 0.035})
			src.set_meta(&"fitted_panel", out)
		mi.mesh = src.get_meta(&"fitted_panel")


## How far the cloth stands out from its own mean over 50 degrees round her, by height (STEP rows) and direction (TURN).
static func _folds_of(v: PackedVector3Array) -> PackedFloat32Array:
	var sum := PackedFloat32Array()
	var n := PackedFloat32Array()
	sum.resize(STEP * TURN)
	n.resize(STEP * TURN)
	for p in v:
		if p.y > GOWN_TOP + 0.03 or p.y < GOWN_HEM - 0.03:
			continue
		var row := clampi(roundi((p.y - GOWN_HEM) / (GOWN_TOP - GOWN_HEM) * (STEP - 1)), 0, STEP - 1)
		var c := row * TURN + posmod(roundi(atan2(p.x, p.z) / TAU * TURN), TURN)
		sum[c] += Vector2(p.x, p.z).length()
		n[c] += 1.0
	var out := PackedFloat32Array()
	out.resize(STEP * TURN)
	for row in STEP:
		var r := PackedFloat32Array()
		r.resize(TURN)
		for j in TURN:                       # an empty place lies between its neighbours
			var weight := 0.0
			var here := 0.0
			for k in 5:
				if weight > 0.0:
					break
				for side in ([0] if k == 0 else [-k, k]):
					var c := row * TURN + posmod(j + side, TURN)
					if n[c] > 0.0:
						here += sum[c] / n[c]
						weight += 1.0
			r[j] = here / maxf(weight, 1.0)
		for j in TURN:
			var mean := 0.0
			for k in range(-6, 7):
				mean += r[posmod(j + k, TURN)] / 13.0
			out[row * TURN + j] = clampf(r[j] - mean, -0.012, 0.012) if r[j] > 0.0 else 0.0
	return out


static func _gathered(p: Vector3, folds: PackedFloat32Array) -> Vector3:
	var low := (GOWN_TOP - p.y) / (GOWN_TOP - GOWN_HEM)
	if low <= 0.0 or p.y < 0.13 or absf(p.x) > 0.36:                # her sleeves and slippers wear the same silks
		return p
	low = minf(low, 1.0)
	var at := (1.0 - low) * (STEP - 1)
	var round_ := fposmod(atan2(p.x, p.z) / TAU, 1.0) * TURN
	var row := mini(floori(at), STEP - 2)
	var j := floori(round_)
	var u := round_ - j
	j = j % TURN
	var next := (j + 1) % TURN
	var under := lerpf(folds[row * TURN + j], folds[row * TURN + next], u)
	var over := lerpf(folds[(row + 1) * TURN + j], folds[(row + 1) * TURN + next], u)
	var out := lerpf(under, over, at - row) * GOWN_FOLD * smoothstep(0.0, 0.7, low) + GOWN_WIDER * low * low
	return p + Vector3(p.x, 0.0, p.z).normalized() * out


static func _gather(a: Array, folds: PackedFloat32Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in v.size():
		var p := v[i]
		var to := _gathered(p, folds)
		if to == p:
			continue
		var x := n[i].cross(Vector3.UP if absf(n[i].y) < 0.9 else Vector3.RIGHT).normalized() * 0.006
		var y := n[i].cross(x)
		var turned := (_gathered(p + x, folds) - _gathered(p - x, folds)).cross(_gathered(p + y, folds) - _gathered(p - y, folds)).normalized()
		n[i] = turned if turned.dot(n[i]) > 0.0 else -turned
		v[i] = to
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n


## The cloak's lining lies straight under each point of its cloth. Set 3 mm further up, it came out through the cloth in teeth wherever
## the tail folded over in the wind.
static func _line(coat: MeshInstance3D, a: Array, morphs: Array[Array]) -> void:
	if not coat or not coat.mesh is ArrayMesh or coat.mesh.get_surface_count() != 1:
		return
	var cloth := [coat.mesh.surface_get_arrays(0)] + (coat.mesh as ArrayMesh).surface_get_blend_shape_arrays(0)
	var own := [a] + morphs
	var under := _chart(a, 8)
	var over := _chart(cloth[0], 8)
	if under.is_empty() or over.is_empty() or under[0].size() != over[0].size() or own.size() != cloth.size():
		return
	for m in own.size():
		var v: PackedVector3Array = own[m][Mesh.ARRAY_VERTEX]
		for r in under.size():
			for j in under[r].size():
				var i: int = over[r][j]
				v[under[r][j]] = cloth[m][Mesh.ARRAY_VERTEX][i] - (cloth[m][Mesh.ARRAY_NORMAL][i] as Vector3).normalized() * (0.0030 if r == 0 else 0.0042)
		own[m][Mesh.ARRAY_VERTEX] = v


## How far a point of the jacket goes in to lie under the satchel, which hangs over it at her right hip. The cloak below it,
## 4 cm further in, goes along by less.
static func _under_satchel(p: Vector3) -> Vector3:
	var side := absf(p.x * SATCHEL.z - p.z * SATCHEL.x + 0.080)
	if side > 0.150:
		return Vector3.ZERO
	var low := 0.33 * maxf(0.845 - p.y, 0.0)                     # the jacket stands out more the lower it hangs
	var outer := smoothstep(0.148, 0.206, SATCHEL.dot(p) - low)     # slow enough that no layer overtakes another
	return SATCHEL * (-(low + 0.012) * outer * smoothstep(0.150, 0.085, side) * smoothstep(0.68, 0.76, p.y) * smoothstep(0.95, 0.88, p.y))


## The book behind the satchel narrows towards its foot, or its corner comes through the jacket to the pale lining.
static func _book(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i].x = -0.234 + (v[i].x + 0.228) * lerpf(0.4, 1.0, smoothstep(0.87, 0.98, v[i].y))
	a[Mesh.ARRAY_VERTEX] = v


## The satchel's broad strap follows the shoulder, over the turned collar and the cap of the sleeve, instead of standing out before it.
static func _strap(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in v.size():
		var p := v[i]
		var out := 1.0 if n[i].y * (p.y - 1.2) + n[i].z * p.z > 0.0 else -1.0
		var z := p.z * 0.80
		var arch := 10.2
		var slope := 0.4 * smoothstep(0.035, 0.060, absf(z))
		n[i] = Vector3(slope, 1.0, 2.0 * arch * z).normalized() * out
		v[i] = Vector3(p.x, 1.3145 - arch * z * z - slope * (p.x - 0.097), z) + n[i] * 0.0011
		n[i] = (n[i] + Vector3(out * (0.75 + 0.45 * signf(p.x - 0.1025 + 1.7 * z * z)), 0.0, 0.0)).normalized()      # leans outward like the shoulder, or it shines all over


## From the shoulder the strap crosses the turned collar on the way to the blouse: its first six sections lie on it, not in it. The
## line sewn along its middle (`strap` is known by then) keeps just in front of it, down to the hip.
static func _crossing(a: Array, strap: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if v.size() != 168:
		return
	if strap:
		var on := _front(strap[Mesh.ARRAY_VERTEX])
		var own := _front(v)
		for i in 132:
			var k := _section(i)
			v[i].z += lerpf(on[maxi(k - 1, 0)], on[k], 0.42) + 0.0020 - own[k]      # its sections lie between the strap's
	else:
		for i in 24:
			v[i].z += ON_COLLAR[_section(i)]
	a[Mesh.ARRAY_VERTEX] = v


## How far forward each of the 33 sections from the shoulder to the hip reaches.
static func _front(v: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(33)
	for i in 132:
		out[_section(i)] = maxf(out[_section(i)], v[i].z)
	return out


## Strap and line have four points a section, the first two sections in mixed order.
static func _section(i: int) -> int:
	return i / 4 if i > 7 else int(i in [1, 5, 6, 7])


## Who wears the apprentice's short skirt (Saya, the flower girl, children, a rider over the city's streets) wears tights under it: the
## knit of her stockings goes up over the thighs, and short trousers of the same knit close them above, so nothing is bare from whatever
## side one looks at her.
const TIGHTS := 0.985           # m, what lies lower on the body is knit (bind pose)
const SHORTS := [[0.772, 0.012, 0.010], [0.782, 0.100, 0.066], [0.800, 0.148, 0.094], [0.836, 0.150, 0.098], [0.890, 0.134, 0.092],
	[0.945, 0.110, 0.078]]      # height, half width, half depth


static func _tights(src: ArrayMesh, hips: int) -> Array:
	var skin := src.surface_get_arrays(0)
	var knit := src.surface_get_arrays(1)
	_saya_lining(skin, 0)
	_saya_lining(knit, 1)
	var v: PackedVector3Array = skin[Mesh.ARRAY_VERTEX]
	var bare := PackedInt32Array()
	var legs := PackedInt32Array()
	var tris: PackedInt32Array = skin[Mesh.ARRAY_INDEX]
	for i in range(0, tris.size(), 3):
		var hidden := maxf(v[tris[i]].y, maxf(v[tris[i + 1]].y, v[tris[i + 2]].y)) < TIGHTS
		for k in 3:
			(legs if hidden else bare).append(tris[i + k])
	var cut := _only(skin, legs)
	var uv := PackedVector2Array()
	var thread := _thread(knit)
	for p in (cut[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		uv.append(Vector2(p.x + p.z, p.y) * thread)
	cut[Mesh.ARRAY_TEX_UV] = uv
	return [_only(skin, bare), _joined(_joined(knit, cut), _shorts(knit, hips, thread))]


static func _shorts(knit: Array, hips: int, thread: float) -> Array:
	const SIDES := 18
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for r in SHORTS.size():
		var low: Array = SHORTS[maxi(r - 1, 0)]
		var high: Array = SHORTS[mini(r + 1, SHORTS.size() - 1)]
		for k in SIDES:
			var a := TAU * k / SIDES
			var p := Vector3(sin(a) * SHORTS[r][1], SHORTS[r][0], cos(a) * SHORTS[r][2] - 0.004)
			v.append(p)
			var out := Vector3(sin(a) * SHORTS[r][2], 0.0, cos(a) * SHORTS[r][1]).normalized()
			n.append((out * (high[0] - low[0]) + Vector3.UP * (low[1] - high[1])).normalized())
			uv.append(Vector2(p.x + p.z, p.y) * thread)
			if r:
				var i := r * SIDES + k
				var j := r * SIDES + (k + 1) % SIDES
				index.append_array([i, j, i - SIDES, j, j - SIDES, i - SIDES])
	var first := PackedInt32Array()
	first.resize(v.size())
	var out := _only(knit, first)       # the other channels: as at the knit's first point
	for slot in Mesh.ARRAY_INDEX:
		if out[slot] == null:
			continue
		var one = out[slot].duplicate()
		while out[slot].size() < one.size() * v.size():
			out[slot].append_array(one)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_INDEX] = index
	var bones: PackedInt32Array = out[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = out[Mesh.ARRAY_WEIGHTS]
	bones.fill(0)
	weights.fill(0.0)
	for i in v.size():
		bones[i * (bones.size() / v.size())] = hips
		weights[i * (weights.size() / v.size())] = 1.0
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	return out


## How far the chart of a cloth goes per metre.
static func _thread(a: Array) -> float:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var tris: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var long := 0.0
	var chart := 0.0
	for i in range(0, tris.size(), 33):
		long += v[tris[i]].distance_to(v[tris[i + 1]])
		chart += uv[tris[i]].distance_to(uv[tris[i + 1]])
	return chart / maxf(long, 0.001)


## The triangles `tris` of a surface with the points they use.
static func _only(a: Array, tris: PackedInt32Array) -> Array:
	var count: int = a[Mesh.ARRAY_VERTEX].size()
	var to := PackedInt32Array()
	to.resize(count)
	to.fill(-1)
	var from := PackedInt32Array()
	var index := PackedInt32Array()
	for i in tris:
		if to[i] < 0:
			to[i] = from.size()
			from.append(i)
		index.append(to[i])
	var out := a.duplicate()
	for slot in Mesh.ARRAY_INDEX:
		if a[slot] == null:
			continue
		var per: int = a[slot].size() / count
		out[slot] = a[slot].duplicate()
		out[slot].clear()
		for i in from:
			for k in per:
				out[slot].append(a[slot][i * per + k])
	out[Mesh.ARRAY_INDEX] = index
	return out


static func _joined(a: Array, b: Array) -> Array:
	var out := a.duplicate()
	var count: int = a[Mesh.ARRAY_VERTEX].size()
	for slot in Mesh.ARRAY_INDEX:
		if a[slot] == null or b[slot] == null:
			out[slot] = null
			continue
		out[slot] = a[slot].duplicate()
		out[slot].append_array(b[slot])
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX].duplicate()
	for i in (b[Mesh.ARRAY_INDEX] as PackedInt32Array):
		index.append(count + i)
	out[Mesh.ARRAY_INDEX] = index
	return out


## The apprentice's dark knit runs all the way to the toes, under a
## separate pale boot. The overlap at the other end is only 1 mm.
## Recess the hidden layers into the boot and below the top welt.
## Keep the two visible edges, bindings, morphs and UVs untouched.
static func _saya_lining(a: Array, panel: int) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var p := v[i]
		if panel == 0 and p.y < 0.715:
			var axis := Vector3(0.065 * signf(p.x), p.y, 0.0)
			v[i] = p.lerp(axis, 0.24 * (1.0 - smoothstep(0.679, 0.715, p.y)))
		elif panel == 1 and p.y < 0.255:
			var axis := Vector3(0.052 * signf(p.x), 0.105, -0.010)
			var ease := 0.72 * (1.0 - smoothstep(0.190, 0.255, p.y))
			v[i] = p.lerp(axis, ease)
			v[i].y = lerpf(v[i].y, p.y, smoothstep(0.074, 0.159, p.y))


## Below the belt the short jacket is worn over the travelling cloak.
## Roll out the rear and take in the two front corners under the swing
## of the wrists. Apply the same cut to the facing and piping.
static func _jacket(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var p := v[i]
		var rear := smoothstep(0.005, 0.115, -p.z)
		var lower := 1.0 - smoothstep(0.956, 1.065, p.y)
		v[i] += Vector3(p.x, 0, p.z).normalized() * (rear * lower * 0.029)
		var flap := smoothstep(0.012, 0.103, p.z) * smoothstep(0.085, 0.161, absf(p.x))
		v[i].x -= signf(p.x) * flap * (1.0 - smoothstep(0.905, 0.985, p.y)) * 0.027


## Long folds in the skirts of the travelling coat, 0 at the belt, 2 cm deep at the hem. They depend only on the angle round her and
## the height, so the jacket, the cloak below it, their linings and welts keep their distances. `rows` of a chart get new normals;
## the morphs (absolute positions) take the same step as the cloth at rest.
static func _swing(a: Array, rows: int, morphs: Array[Array] = []) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var step := PackedVector3Array()
	step.resize(v.size())
	for i in v.size():
		var p := v[i]
		var th := atan2(p.x, p.z)
		var amp := 0.0045 * smoothstep(1.03, 0.90, p.y) + 0.0165 * smoothstep(0.90, 0.33, p.y)
		var turn := th + 0.20 * sin(2.0 * th + 0.6) + 0.06 * sin(5.0 * th)
		var out := pow(0.5 + 0.5 * cos(13.0 * turn + 0.8), 1.25) - 0.18
		# beside the hanging hands the folds go in instead of out
		out -= 0.95 * smoothstep(0.62, 0.72, p.y) * smoothstep(0.7, 1.0, absf(th)) * smoothstep(2.4, 1.9, absf(th))
		step[i] = Vector3(sin(th), 0.0, cos(th)) * (amp * out * smoothstep(0.49, 0.91, absf(th)))
		if not morphs.is_empty():
			# the cloak's top goes in under the jacket's waist, behind far enough for a sprint, where the jacket leans with her spine and
			# the cloak stays with the hips; its front edge comes out of the skirt (on her right the satchel is in the way)
			step[i] -= Vector3(p.x, 0.0, p.z) * ((0.09 + 0.13 * smoothstep(0.02, 0.10, -p.z)) * smoothstep(0.945, 0.985, p.y))
			if th > 0.0:
				step[i] += Vector3(sin(th), 0.0, cos(th)) * (0.024 * smoothstep(1.75, 1.15, th) * smoothstep(0.56, 0.70, p.y) * smoothstep(0.955, 0.86, p.y))
		step[i] += _under_satchel(p + step[i])
		v[i] = p + step[i]
	var was: PackedVector3Array = a[Mesh.ARRAY_NORMAL].duplicate()
	var chart := _chart(a, rows) if rows else []
	if not chart.is_empty():
		_refresh_frame(a, chart)
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for m in morphs:
		var u: PackedVector3Array = m[Mesh.ARRAY_VERTEX]
		var bent: PackedVector3Array = m[Mesh.ARRAY_NORMAL]
		for i in u.size():
			u[i] += step[i]
			bent[i] = Quaternion(was[i].normalized(), n[i].normalized()) * bent[i]
		m[Mesh.ARRAY_VERTEX] = u
		m[Mesh.ARRAY_NORMAL] = bent


## Her travelling sleeve along the arm (m from the middle): half height, half depth, centre height, centre depth. Slim to the elbow,
## then a soft bell 16 cm wide.
const SLEEVE := [[0.060, 0.0440, 0.0400, 1.2520, -0.0040], [0.086, 0.0535, 0.0485, 1.2475, -0.0030], [0.113, 0.0665, 0.0605, 1.2425, -0.0025],
	[0.139, 0.0625, 0.0570, 1.2375, -0.0020], [0.165, 0.0550, 0.0510, 1.2325, -0.0015], [0.191, 0.0495, 0.0470, 1.2290, -0.0010],
	[0.218, 0.0465, 0.0450, 1.2262, -0.0005], [0.244, 0.0450, 0.0440, 1.2242, 0.0000], [0.270, 0.0448, 0.0442, 1.2228, 0.0002],
	[0.297, 0.0458, 0.0452, 1.2218, 0.0005], [0.323, 0.0472, 0.0465, 1.2210, 0.0010], [0.349, 0.0495, 0.0485, 1.2200, 0.0015],
	[0.376, 0.0535, 0.0518, 1.2187, 0.0020], [0.402, 0.0592, 0.0565, 1.2172, 0.0025], [0.428, 0.0655, 0.0620, 1.2155, 0.0030],
	[0.454, 0.0720, 0.0675, 1.2138, 0.0035], [0.481, 0.0775, 0.0720, 1.2122, 0.0038], [0.507, 0.0815, 0.0750, 1.2110, 0.0040]]
## Where the 18 rows of the sleeve's cloth go: 14 along the outside until they are under the turned cuff, then round the hem and back
## inside as the pale lining (distance along the arm, how far under the outer cloth).
const SLEEVE_ROWS := [[0.0600, 0.0], [0.0915, 0.0], [0.1231, 0.0], [0.1546, 0.0], [0.1862, 0.0], [0.2177, 0.0], [0.2492, 0.0], [0.2808, 0.0],
	[0.3123, 0.0], [0.3438, 0.0], [0.3754, 0.0], [0.4069, 0.0], [0.4385, 0.0], [0.4700, 0.0],
	[0.5055, -0.0024], [0.4550, -0.0062], [0.4000, -0.0070], [0.3450, -0.0075]]


static func _cut_at(table: Array, x: float) -> PackedFloat32Array:
	var k := 0
	while k < table.size() - 2 and x > table[k + 1][0]:
		k += 1
	var f := clampf((x - table[k][0]) / maxf(table[k + 1][0] - table[k][0], 0.0001), 0.0, 1.0)
	var out := PackedFloat32Array()
	for j in range(1, 5):
		out.append(lerpf(table[k][j], table[k + 1][j], f))
	return out


## The model's own sleeve in the same terms, row by row.
static func _sleeve_cut(a: Array) -> Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var out := []
	for row: Array in _chart(a, 18):
		var box := AABB(v[row[0]], Vector3.ZERO)
		for i: int in row:
			box = box.expand(v[i])
		var c := box.get_center()
		out.append([absf(c.x), box.size.y * 0.5, box.size.z * 0.5, c.y, c.z])
	return out


## The new sleeve's surface at an angle round the arm (0 in front, a quarter turn on top), `off` metres over the cloth. Seven uneven
## folds deepen towards the hem, which hangs a centimetre lower under the arm.
static func _sleeve_at(angle: float, x: float, off: float) -> Vector3:
	var c := _cut_at(SLEEVE, x)
	var fold := 0.62 * cos(7.0 * angle + 0.9 * sin(angle + 0.4) + 1.2 - 5.0 * (x - 0.4)) + 0.38 * cos(4.0 * angle - 0.7 + 3.0 * (x - 0.4))
	var r := off + 0.0062 * smoothstep(0.30, 0.50, x) * fold
	var hem := smoothstep(0.40, 0.507, x) * (0.002 - 0.010 * sin(angle) + 0.003 * cos(angle))
	return Vector3(x + hem, c[2] + sin(angle) * (c[0] + r), c[3] + cos(angle) * (c[1] + r))


## Lay a piece of the old sleeve (0 its cloth, 1 the turned cuff, 2 the hem's rose facing, 3 the cuff's cord) on the new cut and let
## its hem swing from the wrist: the wide end follows the sleeve chain, more under the arm than on top.
static func _sleeve(a: Array, piece: int, old: Array, chain: int) -> void:
	if old.size() != 18:
		return
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var side := signf(v[0].x)
	var mirror := Vector3(side, 1, 1)
	var at := PackedVector3Array()       # angle, distance along the arm, offset
	at.resize(v.size())
	var chart := _chart(a, 18) if piece == 0 else []
	for r in chart.size():
		for j in chart[r].size():
			at[chart[r][j]] = Vector3(TAU * j / (chart[r].size() - 1), SLEEVE_ROWS[r][0], SLEEVE_ROWS[r][1])
			if r > 13:
				uv[chart[r][j]] = Vector2(0.51 + 0.47 * j / (chart[r].size() - 1), 0.62 + 0.06 * (17 - r))
	if not chart.is_empty():
		_reweigh(a, chart, old)
		b = a[Mesh.ARRAY_BONES]
		w = a[Mesh.ARRAY_WEIGHTS]
	for i in v.size():
		if piece:
			var x := absf(v[i].x)
			var c := _cut_at(old, x)
			var y := (v[i].y - c[2]) / c[0]
			var z := (v[i].z - c[3]) / c[1]
			at[i] = Vector3(atan2(y, z), x, (Vector2(y, z).length() - 1.0) * (c[0] + c[1]) * 0.5)
			if piece == 2 and at[i].z < -0.001:      # behind its rim the facing goes in between cloth and lining
				at[i].z = -0.0040 if x > 0.5 else -0.0015
		var q := at[i]
		v[i] = _sleeve_at(q.x, q.y, q.z) * mirror
		if piece:
			var along := (_sleeve_at(q.x, q.y + 0.001, q.z) - _sleeve_at(q.x, q.y - 0.001, q.z)).normalized()
			var up := along.cross(_sleeve_at(q.x + 0.01, q.y, q.z) - _sleeve_at(q.x - 0.01, q.y, q.z)).normalized()
			var radial := Vector3(0.0, sin(q.x), cos(q.x))
			if up.dot(radial) < 0.0:
				up = -up
			# each strip keeps the way it faced: out, in, or along the arm
			n[i] = ((up * n[i].dot(radial) + along * n[i].x * side) * mirror).normalized()
		if chain >= 0:
			var hang := 0.40 * smoothstep(0.37, 0.507, q.y) * (0.12 + 0.88 * smoothstep(0.7, -0.8, sin(q.x)))
			if hang > 0.004:
				# the lightest of the four bones makes room for the chain
				var least := 3
				for k in 3:
					if w[4 * i + k] < w[4 * i + least]:
						least = k
				var keep := (1.0 - hang) / maxf(1.0 - w[4 * i + least], 0.001)
				for k in 4:
					w[4 * i + k] *= keep
				b[4 * i + least] = chain
				w[4 * i + least] = hang
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_BONES] = b
	a[Mesh.ARRAY_WEIGHTS] = w
	if piece == 0 and not chart.is_empty():
		# the threads run on round the hem, so the lining's rows come to face the arm by themselves
		_refresh_frame(a, chart, true)


## The rows have moved along the arm: each takes the bone weights the cloth had where it lies now, so sleeve, lining and cuff bend at
## the same elbow.
static func _reweigh(a: Array, chart: Array, old: Array) -> void:
	var cols: int = chart[0].size()
	var s := Grid.Sheet.plain(chart.size(), cols, 0)
	for r in chart.size():
		var x: float = SLEEVE_ROWS[r][0]
		var k := 0
		while k < old.size() - 2 and x > old[k + 1][0]:
			k += 1
		var f := clampf((x - old[k][0]) / maxf(old[k + 1][0] - old[k][0], 0.0001), 0.0, 1.0)
		for j in cols:
			for d in 4:
				s.w[4 * (r * cols + j) + d] = 0.0
			Grid._blend(a, s, r * cols + j, [chart[k][j], chart[k + 1][j], 0, 0], [1.0 - f, f, 0.0, 0.0])
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	for r in chart.size():
		for j in cols:
			for d in 4:
				b[4 * chart[r][j] + d] = s.b[4 * (r * cols + j) + d]
				w[4 * chart[r][j] + d] = s.w[4 * (r * cols + j) + d]
	a[Mesh.ARRAY_BONES] = b
	a[Mesh.ARRAY_WEIGHTS] = w


## The cap of the sleeve lies under the turned collar and the strap, which follow the chest. It goes with them too and only lets go of
## the chest towards the arm, or it would come through them whenever she lifts a shoulder.
static func _cap(a: Array, shoulder: int, chest: int) -> void:
	if shoulder < 0 or chest < 0:
		return
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	for i in v.size():
		var share := smoothstep(0.160, 0.085, absf(v[i].x))
		v[i].y -= 0.006 * share * smoothstep(1.24, 1.28, v[i].y)
		var from := -1
		var free := -1
		for k in 4:
			if w[4 * i + k] <= 0.0:
				free = k
			elif b[4 * i + k] == shoulder:
				from = k
		if share <= 0.0 or from < 0 or free < 0:
			continue
		b[4 * i + free] = chest
		w[4 * i + free] = w[4 * i + from] * share
		w[4 * i + from] *= 1.0 - share
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_BONES] = b
	a[Mesh.ARRAY_WEIGHTS] = w


static func _bind_like(skin: Skin, bone: String) -> int:
	if skin:
		for i in skin.get_bind_count():
			if skin.get_bind_name(i) == bone:
				return i
	return -1


## The boot went directly from 100% foot to 100% shin at the ankle.
## Blend through the bend and roll the heel out just above the sole.
static func _boot(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var shin := {}
	var foot := {}
	for i in v.size():
		if v[i].y > 0.16:
			shin[signf(v[i].x)] = b[4 * i]
		elif v[i].y < 0.05 and absf(v[i].x) > 0.02:
			foot[signf(v[i].x)] = b[4 * i]
	for i in v.size():
		var p := v[i]
		var side := signf(p.x)
		if p.y < 0.06 or not shin.has(side) or not foot.has(side):
			continue
		var bend := smoothstep(0.062, 0.167, p.y)
		var back := smoothstep(0.01, 0.065, -p.z) * smoothstep(0.055, 0.11, p.y)
		v[i].z -= 0.006 * back
		b[4 * i] = foot[side]
		b[4 * i + 1] = shin[side]
		w[4 * i] = 1.0 - bend
		w[4 * i + 1] = bend


## Give the reaching arm room at the top of the right sleeve. The rear
## corner flares over the seat while the leading one clears the shaft.
## The two corners taper out before the attached shoulder and centre seam.
static func _seated(p: Vector3, panel: bool) -> Vector3:
	if not panel:
		if p.x < 0.0:
			p.x -= 0.018 * (1.0 - smoothstep(0.18, 0.235, -p.x))
	elif p.x > 0.0:
		var outer := smoothstep(0.09, 0.15, p.x) * (1.0 - smoothstep(0.88, 0.96, p.y))
		p.x += 0.036 * outer * (1.0 - smoothstep(-0.05, 0.03, p.z))
	else:
		var front := smoothstep(0.075, 0.17, -p.x) * (1.0 - smoothstep(0.915, 1.12, p.y))
		p += Vector3(-0.012, 0.045, -0.044) * front * smoothstep(-0.18, -0.02, p.z)
	return p


## Construct once per outfit. Differentiate the cut for the normal and
## tangent so a trim strand stays on the same side of each rolled edge.
static func _tuck(a: Array, panel: bool) -> Array:
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX].duplicate()
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL].duplicate()
	var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT].duplicate()
	const STEP := 0.0001
	for i in v.size():
		var p := v[i]
		v[i] = _seated(p, panel)
		if v[i] == p:
			continue
		var jac := Basis((_seated(p + Vector3.RIGHT * STEP, panel) - v[i]) / STEP,
				(_seated(p + Vector3.UP * STEP, panel) - v[i]) / STEP,
				(_seated(p + Vector3.BACK * STEP, panel) - v[i]) / STEP)
		n[i] = (jac.inverse().transposed() * n[i]).normalized()
		var tangent := jac * Vector3(t[4 * i], t[4 * i + 1], t[4 * i + 2])
		tangent = tangent.slide(n[i]).normalized()
		for k in 3:
			t[4 * i + k] = tangent[k]
	shape[Mesh.ARRAY_VERTEX] = v
	shape[Mesh.ARRAY_NORMAL] = n
	shape[Mesh.ARRAY_TANGENT] = t
	return shape


static func _chart(a: Array, rows: int) -> Array:
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var grouped := {}
	for i in uv.size():
		var key := roundi(uv[i].y * 1000.0)
		if not grouped.has(key):
			grouped[key] = []
		grouped[key].append(i)
	if grouped.size() != rows:
		return []
	var keys := grouped.keys()
	keys.sort()
	var result := []
	for key in keys:
		var row: Array = grouped[key]
		if row.size() * rows != uv.size():
			return []
		row.sort_custom(func(i, j): return uv[i].x < uv[j].x)
		result.append(row)
	return result


## Two flounces, with a common seam under the rolled top. Make the top rows
## move as one and allow the two free edges to keep their different waves.
static func _separate(inner: Array, outer: Array, waist: bool) -> void:
	var a := _chart(inner, 6)
	var b := _chart(outer, 6)
	if a.is_empty() or b.is_empty() or a[0].size() != b[0].size():
		return
	var v: PackedVector3Array = outer[Mesh.ARRAY_VERTEX]
	for r in 6:
		for j in b[r].size():
			var i: int = b[r][j]
			var ref: int = a[r][j]
			var p: Vector3 = inner[Mesh.ARRAY_VERTEX][ref]
			var radial := Vector3(p.x, 0, p.z).normalized()
			var gap := (v[i] - p).dot(radial + Vector3.UP * 0.38)
			v[i] += radial * clampf(0.0035 + 0.0007 * r - gap, 0.0, 0.007)
			# The lower flounce rolls out toward the free edge. A longer
			# return separates the silhouette from the short outer frill.
			if waist:
				var fall := smoothstep(0.0, 5.0, float(r))
				var angle := atan2(p.x, p.z)
				v[i] += (radial * 0.007 - Vector3.UP * (0.006 + 0.003 * cos(14.0 * angle))) * fall
			if r < 2:
				for field in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
					for k in 4:
						outer[field][4 * i + k] = inner[field][4 * ref + k]
	_refresh_frame(outer, b)


## Both pieces must swing about the same chains. Even the 3 mm offset of
## the facing is enough to select different bones across a chain boundary.
static func coat_reference(sk: Skeleton3D, a: Array) -> PackedVector3Array:
	var coat := sk.get_node_or_null("elaina_overcoat") as MeshInstance3D
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if not coat or not coat.mesh or coat.mesh.get_surface_count() != 1:
		return v
	var shell := coat.mesh.surface_get_arrays(0)
	var outside := _chart(shell, 8)
	var inside := _chart(a, 8)
	if inside.is_empty() or outside.is_empty() or inside[0].size() != outside[0].size():
		return v
	var refs := v.duplicate()
	for r in inside.size():
		for j in inside[r].size():
			var p: Vector3 = shell[Mesh.ARRAY_VERTEX][outside[r][j]]
			if p.distance_squared_to(v[inside[r][j]]) > 0.0001:
				return v
			refs[inside[r][j]] = p
	return refs


## Resample the swinging pleat between its actual columns. The finer lace
## has 192 intervals around 128 pleats and a different UV atlas rectangle.
## Share the two hinges at the anchor, leave the scalloped lower edge free.
static func underskirt(outer: Array, lace: Array) -> void:
	var rows := _chart(outer, 8)
	var frill := _chart(lace, 4)
	if rows.is_empty() or frill.is_empty() or rows[0].size() < 3 or frill[0].size() < 3:
		return
	var v: PackedVector3Array = lace[Mesh.ARRAY_VERTEX]
	var shell: PackedVector3Array = outer[Mesh.ARRAY_VERTEX]
	var hem: Array = rows[-1]
	for j in frill[0].size():
		var at: float = j * float(hem.size() - 1) / (frill[0].size() - 1)
		var col := mini(int(at), hem.size() - 2)
		var f := at - col
		var left: int = hem[col]
		var right: int = hem[col + 1]
		var foot := shell[left].lerp(shell[right], f)
		var knee := shell[rows[-2][col]].lerp(shell[rows[-2][col + 1]], f)
		var weights := {}
		for k in 8:
			var ix := 4 * (left if k < 4 else right) + k % 4
			var w: float = outer[Mesh.ARRAY_WEIGHTS][ix] * (1.0 - f if k < 4 else f)
			if w > 0.00001:
				var bone: int = outer[Mesh.ARRAY_BONES][ix]
				weights[bone] = weights.get(bone, 0.0) + w
		var bones := weights.keys()
		bones.sort_custom(func(x, y): return weights[x] > weights[y])
		var total := 0.0
		for k in mini(4, bones.size()):
			total += weights[bones[k]]
		if total <= 0.0:
			continue
		for r in frill.size():
			var i: int = frill[r][j]
			var ref := foot.lerp(knee, clampf((v[i].y - foot.y) / maxf(knee.y - foot.y, 0.001), 0.0, 1.0))
			var radial := Vector3(ref.x, 0, ref.z).normalized()
			var gap := (ref - v[i]).dot(radial)
			var inset := 0.006 if r < 2 else 0.002
			v[i] -= radial * maxf(0.0, inset - gap)
			for k in 4:
				lace[Mesh.ARRAY_BONES][4 * i + k] = bones[k] if k < bones.size() else 0
				lace[Mesh.ARRAY_WEIGHTS][4 * i + k] = weights[bones[k]] / total if k < bones.size() else 0.0
	_refresh_frame(lace, frill)


## New normals (and tangents) for a chart's rows. A chart whose first and last columns meet is smooth across them. Each normal keeps
## the side its old one had, or, `run_on`, the side of the first row's, for cloth that turns back on itself.
static func _refresh_frame(a: Array, rows: Array, run_on := false) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var last: int = rows[0].size() - 1
	var shut := v[rows[0][0]].distance_squared_to(v[rows[0][last]]) < 1e-6 and v[rows[-1][0]].distance_squared_to(v[rows[-1][last]]) < 1e-6
	var side := 0.0
	for r in rows.size():
		var row: Array = rows[r]
		for j in row.size():
			var i: int = row[j]
			var along := v[row[(j + 1) % last if shut else mini(j + 1, last)]] - v[row[posmod(j - 1, last) if shut else maxi(j - 1, 0)]]
			var down := v[rows[mini(r + 1, rows.size() - 1)][j]] - v[rows[maxi(r - 1, 0)][j]]
			var normal := along.cross(down).normalized()
			if normal.is_zero_approx():
				continue
			if run_on:
				if side == 0.0:
					side = signf(normal.dot(n[i]))
				n[i] = normal * side
			else:
				n[i] = normal if normal.dot(n[i]) > 0 else -normal
			if not t.is_empty():
				var tangent := Vector3(t[4 * i], t[4 * i + 1], t[4 * i + 2]).slide(n[i]).normalized()
				for k in 3:
					t[4 * i + k] = tangent[k]
	a[Mesh.ARRAY_NORMAL] = n
