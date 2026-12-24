extends RefCounted
## A short skirt needs the shape of the lap, not the long coat's
## backwards pull. A small fan of skin joints under the waistband lets
## each pleat clear the rising thigh. The same weights drive the lace,
## the binding and the seated fold. Nothing is re-meshed at runtime.
const Fit := preload("res://actors/garment_fit.gd")
const COUNT := 16
# Where the travelling coat lies when she sits: for each cloth chain from front to back the way of its three joints (degrees round
# from the front, FALL: down behind the seat) and how far under the seat's face the chain runs for its cloth to lie on it (m).
const FALL := 999.0
const ON_BENCH := [[50.0, 100.0, 150.0], [85.0, 170.0, FALL], [158.0, FALL, FALL], [FALL, FALL, FALL], [FALL, FALL, FALL]]
const ON_GROUND := [[52.0, 74.0, 84.0], [72.0, 88.0, 95.0], [100.0, 108.0, 110.0], [140.0, 143.0, 145.0], [170.0, 171.0, 172.0]]
const UNDER := [0.080, 0.095, 0.105]
const OVER := [0.045, 0.045, 0.025, 0.0, 0.0]   # and how much higher its front lies at the first joint: on the skirt, not under it
const LEVEL := preload("res://actors/panel_hang.gd").LEVEL
const SEAT := 0.123                       # m from her hips down to the board …
const FLOOR := 0.107                      # … and to the ground
# What her skirt falls over on the broom, in the frame of her hips, cruising and at full speed at once (two points, their radii): her
# thighs, her hips and waist; what stops it: the branch she sits on, and her left arm behind her.
const LEGS := [[Vector3(0.072, -0.038, -0.003), Vector3(0.085, -0.099, 0.322), 0.076, 0.060], [Vector3(-0.072, -0.038, -0.003), Vector3(-0.056, -0.052, 0.328), 0.076, 0.060],
	[Vector3(0.072, -0.038, -0.003), Vector3(0.164, -0.116, 0.306), 0.076, 0.060], [Vector3(-0.072, -0.038, -0.003), Vector3(0.004, -0.039, 0.319), 0.076, 0.060],
	[Vector3(-0.050, -0.012, -0.012), Vector3(0.050, -0.012, -0.012), 0.086, 0.086], [Vector3(-0.035, 0.055, -0.008), Vector3(0.035, 0.055, -0.008), 0.088, 0.088]]
const STOPS := [[Vector3(0.409, -0.145, -0.119), Vector3(-0.671, -0.145, 0.274), 0.036, 0.036], [Vector3(0.305, -0.185, -0.243), Vector3(-0.508, -0.072, 0.562), 0.036, 0.036],
	[Vector3(0.111, 0.105, -0.035), Vector3(0.142, -0.085, -0.094), 0.045, 0.045]]
# What the coat goes round when the wind presses it on her: thighs, shins, hips (their radius, m), and how close it comes to them.
const LIMBS := [0.078, 0.078, 0.060, 0.060, 0.100]
const SNUG := 0.022
const WAYS := 48                          # round her
const STRIDE := 0.012                     # m along the cloth
const LONG := 38                          # steps
const SPAN := 0.43                        # m of her pleated skirt from the belt to the ruffle's edge
const GATHERED := 0.73                    # on a seat the pleats are pushed together: the skirt ends at her knees, not in the air before them
var weight := 0.0
var press := 0.0       # the wind carries her (wind_step.gd): nothing hangs, all of it lies closed round her legs
var trail := Vector3.ZERO   # … and its hem lags behind them that far (m, her frame)
var on_bench := false
var on_ground := false
var frame_time := 0.0
var air := Vector3.ZERO
var _wind := Vector3.ZERO
var _t := 0.0
var _hip := -1
var _left := -1
var _right := -1
var _knee_l := -1
var _knee_r := -1
var _foot_l := -1
var _foot_r := -1
var _festival := false
var _bones := PackedInt32Array()
var _directions := PackedVector2Array()
var _fold := PackedFloat32Array()
var _coat: Array[PackedInt32Array] = []  # the chains of an open coat over the skirt, and their number from the front (< 0: her right)
var _turn := PackedInt32Array()


func install(sk: Skeleton3D, skirt: MeshInstance3D, festival: bool) -> void:
	_hip = sk.find_bone("J_Bip_C_Hips")
	_left = sk.find_bone("J_Bip_L_UpperLeg")
	_right = sk.find_bone("J_Bip_R_UpperLeg")
	_knee_l = sk.find_bone("J_Bip_L_LowerLeg")
	_knee_r = sk.find_bone("J_Bip_R_LowerLeg")
	_foot_l = sk.find_bone("J_Bip_L_Foot")
	_foot_r = sk.find_bone("J_Bip_R_Foot")
	if _hip < 0 or _left < 0 or _right < 0 or _knee_l < 0 or _knee_r < 0 or not skirt.skin or not skirt.mesh is ArrayMesh:
		return
	var source := skirt.mesh as ArrayMesh
	if source.get_surface_count() < (2 if festival else 3):
		return
	var skin := skirt.skin.duplicate() as Skin
	var hp := sk.get_bone_global_rest(_hip)
	var pieces := [0] if festival else [1, 2]
	var start := skin.get_bind_count()
	_festival = festival
	for j in COUNT:
		var b := sk.add_bone("Pleat_%d" % j)
		sk.set_bone_parent(b, _hip)
		sk.set_bone_rest(b, Transform3D.IDENTITY)
		_bones.append(b)
		var a := TAU * j / COUNT
		_directions.append(Vector2(sin(a), cos(a)))
		_fold.append(0.0)
		skin.add_named_bind(sk.get_bone_name(b), hp.affine_inverse())
	if not source.has_meta(&"lap_mesh"):
		var mesh := ArrayMesh.new()
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		for k in source.get_blend_shape_count():
			mesh.add_blend_shape(source.get_blend_shape_name(k))
		mesh.add_blend_shape(Fit.TUCK)
		var pleats := []
		if not festival:
			var a := source.surface_get_arrays(1)
			var shape := a.duplicate(true)
			_rebind(a, skin, start, hp.origin)
			_ride(a, shape, hp.origin, 8)
			pleats = [a, shape]
		for s in source.get_surface_count():
			var a := source.surface_get_arrays(s)
			var keys: Array[Array] = []
			if source.get_blend_shape_count():
				keys = source.surface_get_blend_shape_arrays(s)
			var shape := []
			shape.resize(Mesh.ARRAY_MAX)
			for field in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]:
				if a[field] != null:
					shape[field] = a[field].duplicate()
			if s in pieces:
				_rebind(a, skin, start, hp.origin)
				if festival:
					_cut(a, shape, hp.origin.y, 6)
				else:
					_ride(a, shape, hp.origin, 8 if s == 1 else 4)
			elif s == 0 and not festival:
				_lining(sk, skin, a, shape, pleats)
			keys.append(shape)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, keys)
			mesh.surface_set_name(s, source.surface_get_name(s))
			mesh.surface_set_material(s, source.surface_get_material(s))
		source.set_meta(&"lap_mesh", mesh)
	skirt.mesh = source.get_meta(&"lap_mesh")
	skirt.skin = skin
	var band := skirt.get_surface_override_material(0) as ShaderMaterial
	if not festival and band and band.next_pass:
		# the lining is one sheet seen from both sides: its ink lies behind it, or it would fill the side that faces away in black.
		# No creases either: they are looked up by the number of the vertex (cel.gdshader ao_tex), and its points have none there.
		band = band.duplicate()
		band.set_shader_parameter("has_ao", false)
		band.next_pass = band.next_pass.duplicate()
		(band.next_pass as ShaderMaterial).set_shader_parameter("deep", 0.035)
		skirt.set_surface_override_material(0, band)


## Each pleat takes two adjacent supports. Keep the existing spine
## seam intact so tilting the torso cannot open a gap at the belt.
func _rebind(a: Array, skin: Skin, start: int, centre: Vector3) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var fixed := PackedByteArray()
	for slot in start:
		fixed.append(int(skin.get_bind_name(slot) in [&"J_Bip_C_Spine", &"J_Bip_C_Chest", &"J_Bip_C_UpperChest"]))
	for i in v.size():
		var p := v[i] - centre
		if p.y > 0.072:
			continue
		var share := 1.0
		var base := 4 * i
		var k := 0
		for h in range(base, base+4):
			if w[h] > 0.0 and fixed[b[h]] and k < 2:
				b[base+k] = b[h]
				w[base+k] = w[h]
				share -= w[h]
				k += 1
		var angle := fposmod(atan2(p.x*0.91, p.z),TAU) * COUNT / TAU
		var u := floori(angle)
		var d := angle - u
		b[base+k] = start + (u % COUNT)
		b[base+k+1] = start + ((u+1) % COUNT)
		w[base+k] = maxf(0,share) * (1.0-d)
		w[base+k+1] = maxf(0,share) * d
		for h in range(k+2,4):
			b[base+h] = 0
			w[base+h] = 0.0


## The lining closes her skirt from below: a sheet from the inside of the pleats, a hand above the hem, to each of her thighs and
## between them. Outside it hangs on the pleats, inside it goes with the legs, so it is shut in every pose and from everywhere. At each
## thigh it ends in a cuff (CUFF) that lies just outside her, also between the legs: ending on the skin itself, it went into the flesh
## above that line as soon as a knee came up. On the way it runs through two rings (ROUND): one hangs from her hips like a petticoat's
## hem, one goes with the thighs and stands off behind and at the sides. Stretched straight from a hem that lies higher than her seat
## (a fall, a deep landing, the grass, the cloth gathered over the broom) it would cut through her.
## Drawn with the waistband (surface 0), in the colours of the pleats: where it comes to the top for a moment, it is one more fold.
const LINED := 0.185                      # m down the thigh: its end, inside the leg
const CUFF := [0.142, 0.025]              # m down the thigh, and off that end
const AROUND := 16                        # points round one thigh; the first and the last lie between the legs
const DARK := Vector2(0.004, 0.094)       # the silk sheet's swatch of the skirt: u from the fold to the crest
# m under the hip joint, off her, share of the hips in its weights, how far round it stands off (cosine from behind: none … all of it)
const ROUND := [[0.168, 0.029, 1.0, -0.94, -0.74], [0.119, 0.058, 0.0, -0.86, -0.34]]
# The same two on the broom and on a seat (m under the hip joint, off her): she sits on this cloth, and the branch lies under it. At
# one point (GRIP: its number round the leg, how far it is drawn in, m) the first goes inside her left hand, which holds on behind her.
const ASTRIDE := [[0.085, 0.045], [0.135, 0.025]]
const GRIP := [11, 0.055]


## A line round both of her thighs, y m high, off m outside the lining's end: a point between the legs, then round the leg from the
## inside in front to the inside behind.
static func _line(y: float, off: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for side: float in [1.0, -1.0]:
		for k in AROUND + 1:
			var turn := deg_to_rad(lerpf(-82.0, 262.0, (k - 1.0) / (AROUND - 2.0)))
			out.append(Vector3((0.0665 + (0.044 + off) * sin(turn)) * side, y, (0.051 + off) * cos(turn)) if k % AROUND else Vector3(0.0, y, 0.0))
	return out


static func _lining(sk: Skeleton3D, skin: Skin, a: Array, shape: Array, pleats: Array) -> void:
	var rows := Fit._chart(pleats[0], 8)
	if rows.is_empty():
		return
	var legs := [_slot(sk, skin, "J_Bip_L_UpperLeg"), _slot(sk, skin, "J_Bip_R_UpperLeg")]
	var hips := _slot(sk, skin, "J_Bip_C_Hips")
	var p := PackedVector3Array()
	var tuck := PackedVector3Array()
	var uv := PackedVector2Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var hem: Array = rows[-1]
	var over: Array = rows[-2]
	for j in hem.size():
		p.append(_inside(pleats[0], over[j], hem[j]))
		tuck.append(_inside(pleats[1], over[j], hem[j]))
		uv.append(DARK + Vector2(0.034 * (j % 2), 0.0))
		for k in 4:
			b.append(pleats[0][Mesh.ARRAY_BONES][4 * hem[j] + k])
			w.append(pleats[0][Mesh.ARRAY_WEIGHTS][4 * hem[j] + k])
	var joint := sk.get_bone_global_rest(sk.find_bone("J_Bip_L_UpperLeg")).origin
	var rings := PackedInt32Array()
	var many := 2 * (AROUND + 1)
	for ring: Array in ROUND + [[]]:
		var line := _line(joint.y - (CUFF[0] if ring else LINED), CUFF[1] if ring else 0.0)
		rings.append(p.size())
		for i in many:
			var at := line[i]
			var sat := at
			var share := 0.0
			if ring:
				var turn := PI * (i % (AROUND + 1)) / AROUND
				var out_x := (1.0 if i <= AROUND else -1.0)
				var way := Vector2(sin(turn) / 0.130, cos(turn) / 0.0695).normalized()
				share = smoothstep(ring[3], ring[4], -cos(turn))
				var low: Array = ASTRIDE[rings.size() - 1].duplicate()
				if rings.size() == 1:
					low[1] -= GRIP[1] * exp(-pow((i % (AROUND + 1) - GRIP[0]) / 0.8, 2.0))
				at = at.lerp(Vector3((0.130 * sin(turn) + way.x * ring[1]) * out_x, joint.y - ring[0], 0.0695 * cos(turn) + way.y * ring[1]), share)
				sat = sat.lerp(Vector3((0.130 * sin(turn) + way.x * low[1]) * out_x, joint.y - low[0], 0.0695 * cos(turn) + way.y * low[1]), share)
				share *= float(ring[2])
			var own := (1.0 if i % (AROUND + 1) % AROUND else 0.5) * (1.0 - share)      # the point between the legs goes with both
			p.append(at)
			tuck.append(sat)
			uv.append(DARK + Vector2(0.020, 0.0))
			b.append_array([legs[i / (AROUND + 1)], legs[1 - i / (AROUND + 1)], hips, 0])
			w.append_array([own, 1.0 - share - own, share, 0.0])
	var first := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := PackedVector3Array()          # its cloth looks outwards like the pleats'; from below one sees its inside
	out.resize(p.size())
	var flat := func(i: int, j: int, k: int) -> void:
		var face := (p[j] - p[i]).cross(p[k] - p[i])
		if face.length_squared() > 1e-14:
			index.append_array([first + i, first + k, first + j])
			for v: int in [i, j, k]:
				out[v] += face
	for j in hem.size() - 1:
		var to := PackedInt32Array()             # which points of the first ring this column and the next run to
		for c in 2:
			var at := roundi(atan2(p[j + c].x, p[j + c].z) / PI * AROUND)
			to.append(rings[0] + (at if at >= 0 else AROUND + 1 - at))
		flat.call(j, j + 1, to[0])
		if to[0] != to[1]:
			flat.call(j + 1, to[1], to[0])
	for i in many - 1:
		if i % (AROUND + 1) == AROUND:
			continue
		for r in rings.size() - 1:
			flat.call(rings[r] + i, rings[r] + i + 1, rings[r + 1] + i)
			flat.call(rings[r] + i + 1, rings[r + 1] + i + 1, rings[r + 1] + i)
		var middle: int = rings[-1] + (0 if i < AROUND else AROUND + 1)      # the loop's own fan, from the point between the legs
		flat.call(middle, rings[-1] + i, rings[-1] + i + 1)
	for i in out.size():
		out[i] = out[i].normalized() if out[i].length_squared() > 1e-16 else Vector3.UP
	a[Mesh.ARRAY_VERTEX] += p
	a[Mesh.ARRAY_NORMAL] += out
	a[Mesh.ARRAY_TEX_UV] += uv
	a[Mesh.ARRAY_BONES] += b
	a[Mesh.ARRAY_WEIGHTS] += w
	a[Mesh.ARRAY_INDEX] = index
	shape[Mesh.ARRAY_VERTEX] += tuck
	shape[Mesh.ARRAY_NORMAL] += out
	if a[Mesh.ARRAY_TANGENT] != null:
		var along := PackedFloat32Array()
		for i in p.size():
			along.append_array([1.0, 0.0, 0.0, 1.0])
		a[Mesh.ARRAY_TANGENT] += along
		shape[Mesh.ARRAY_TANGENT] += along


## A point on the inside of a pleat, halfway between its last two rows.
static func _inside(a: Array, over: int, hem: int) -> Vector3:
	return (a[Mesh.ARRAY_VERTEX][over] as Vector3).lerp(a[Mesh.ARRAY_VERTEX][hem], 0.55) - a[Mesh.ARRAY_NORMAL][hem] * 0.002


static func _slot(sk: Skeleton3D, skin: Skin, bone: String) -> int:
	for k in skin.get_bind_count():
		if skin.get_bind_name(k) == bone:
			return k
	skin.add_named_bind(bone, sk.get_bone_global_rest(sk.find_bone(bone)).affine_inverse())
	return skin.get_bind_count() - 1


## Leave the waistband with the torso. Fan the front over the two thighs,
## fall away on either side and fold the back up clear of the broom.
func _cut(a: Array, shape: Array, y: float, count: int) -> void:
	var rows := Fit._chart(a, count)
	if rows.is_empty():
		return
	var v: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var p := v[i]
		var t := maxf(0.0, (y + 0.075 - p.y) / 0.158)
		if t <= 0.0:
			continue
		var d := Vector2(p.x, p.z).normalized()
		var front := smoothstep(-0.15, 0.68, d.y)
		var folds := cos(atan2(p.x, p.z) * 12.0)
		# The rear wrist comes closer to the seat under acceleration.
		# Gather the left side into the waist, leaving the front spread.
		var gather := smoothstep(0.26, 0.83, d.x) * (1.0 - smoothstep(0.02, 0.62, d.y))
		var drop := lerpf(0.148, 0.046, front) + 0.005 * folds
		v[i].y = y + 0.075 - t * (drop - gather * 0.064)
		v[i].x += (d.x * 0.017 + 0.011 * front - 0.060 * gather) * t
		v[i].z += (0.069 * front + 0.012 * gather) * t
	Fit._refresh_frame(shape, rows)


static func _near(p: Vector3, solids: Array) -> float:
	var out := INF
	for c: Array in solids:
		var ab: Vector3 = c[1] - c[0]
		var h := clampf((p - (c[0] as Vector3)).dot(ab) / ab.length_squared(), 0.0, 1.0)
		out = minf(out, p.distance_to(c[0] + ab * h) - lerpf(c[2], c[3], h))
	return out


## The travelling skirt on the broom: every column of its cloth goes down from the belt in its own upright plane, as steeply as her
## body lets it, so the front lies on her thighs, the sides fall down over them and the back hangs behind the branch. Where the branch
## or her arm is in the way the cloth is gathered above it.
static var _ways: Array[PackedVector3Array] = []
static var _reach := PackedFloat32Array()


static func _fall() -> void:
	for w in WAYS:
		var th := TAU * w / WAYS
		var e := Vector3(sin(th), 0.0, cos(th))
		var p := Vector3(0.135 * e.x, 0.066, (0.108 if e.z > 0.0 else 0.100) * e.z - 0.004)
		var way := PackedVector3Array([p])
		var slope := deg_to_rad(-60.0)
		var stop := -1.0
		for k in LONG:
			slope = maxf(-PI / 2, slope - 0.34)
			var q := p
			for j in 9:
				q = p + (e * cos(slope) + Vector3.UP * sin(slope)) * STRIDE
				var room := _near(q, LEGS) - 0.007
				if room >= 0.0:
					break
				slope = minf(slope + maxf(0.06, -room / STRIDE * 0.7), 1.45)
			if stop < 0.0 and _near(q, STOPS) < 0.0:
				stop = k * STRIDE
			p = q
			way.append(p)
		_ways.append(way)
		_reach.append(maxf(stop, 0.085) if stop >= 0.0 else LONG * STRIDE)
	# no column longer than its neighbours allow
	var raw := _reach.duplicate()
	for w in WAYS:
		var least := PackedFloat32Array()
		for j in [-1, 0, 1]:
			least.append(minf(raw[posmod(w + j, WAYS)], minf(raw[posmod(w + j - 1, WAYS)], raw[(w + j + 1) % WAYS])))
		_reach[w] = 0.25 * least[0] + 0.5 * least[1] + 0.25 * least[2]


func _ride(a: Array, shape: Array, hip: Vector3, count: int) -> void:
	var rows := Fit._chart(a, count)
	if rows.is_empty():
		return
	if _ways.is_empty():
		_fall()
	var v: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	for row: Array in rows:
		# how far the pleats stand out of the row's innermost line: on her lap they lie flat
		var inner := INF
		for i: int in row:
			inner = minf(inner, Vector2(v[i].x, v[i].z).length())
		for i: int in row:
			var p := v[i] - hip
			var along := (0.066 - p.y) * 1.095
			if along <= 0.0:
				continue
			var at := fposmod(atan2(p.x, p.z), TAU) * WAYS / TAU
			var w := int(at) % WAYS
			var u := (w + 1) % WAYS
			var f := at - int(at)
			# in front it slides forward over her knees as she sits down
			var s := minf(along / SPAN, 1.02) * minf(lerpf(_reach[w], _reach[u], f), SPAN) / STRIDE
			var k := mini(int(s), LONG - 1)
			var here := _ways[w][k].lerp(_ways[w][k + 1], s - k)
			var next := _ways[u][k].lerp(_ways[u][k + 1], s - k)
			var down := (_ways[w][k + 1] - _ways[w][k]).lerp(_ways[u][k + 1] - _ways[u][k], f)
			var face := down.cross(next - here).normalized()
			var fold := (Vector2(v[i].x, v[i].z).length() - inner) * 0.36
			var to := here.lerp(next, f) + face * (fold if face.dot(Vector3(p.x, 0.10, p.z)) > 0.0 else -fold)
			v[i] = hip + p.lerp(to, smoothstep(0.0, 0.045, along))
	Fit._refresh_frame(shape, rows)


## The short hem folds over two different knee heights. Fit all three
## piped edges with the same joints, with a little room below the belt
## at the back for the cloth to settle on the floor.
func _floor_fold(sk: Skeleton3D) -> void:
	var hip := sk.get_bone_global_pose(_hip)
	var f := hip.affine_inverse()
	var r := f*sk.get_bone_global_pose(_knee_r).origin
	var l := f*sk.get_bone_global_pose(_knee_l).origin
	for j in COUNT:
		var d := _directions[j]
		var side := smoothstep(-0.49,0.54,d.x)
		var knee := r.lerp(l,side)
		var front := smoothstep(-0.06,0.52,d.y)
		var back := 1.0-front
		var pivot := Vector3(d.x*0.132,0.042,0.113*d.y)
		var phi := clampf(atan2(knee.y-0.02,knee.z-0.025),0.23,0.68)
		var rot := (1.02+phi)*front
		var grow := 1.0 if not _festival else 1.19
		var size := Vector3(1.0+0.18*back,lerpf(0.55+minf(d.y,0.0)*0.13 if _festival else 0.60,grow*1.17,front),lerpf(0.90,grow,front))
		var drape := Basis(Vector3.RIGHT,-rot)*Basis.from_scale(size)
		var tuck := pivot - drape*pivot
		# her right knee stands five centimetres higher than the left: the cloth lies a hand's breadth of skin and air over both
		tuck.y += front*(0.132-0.017*side if _festival else 0.097-0.036*side) + 0.013*back
		tuck.x += d.x*0.024*front
		sk.set_bone_pose(_bones[j],Transform3D(drape,tuck) * _gathered())


## The pleats of a seated skirt, shortened from the hips down.
func _gathered() -> Transform3D:
	return Transform3D.IDENTITY if _festival else Transform3D(Basis.from_scale(Vector3(1.0, GATHERED, 1.0)), Vector3(0.0, 0.07 * (1.0 - GATHERED), 0.0))


## An open coat over this skirt.
func over(sk: Skeleton3D) -> void:
	var hip := sk.get_bone_global_rest(_hip).origin if _hip >= 0 else Vector3.ZERO
	for ids in Actor.cloth_chains(sk, false):
		var p := sk.get_bone_global_rest(ids[0]).origin - hip
		if ids.size() == 3:
			_coat.append(ids)
			_turn.append((1 if p.x > 0.0 else -1) * (1 + clampi(roundi((rad_to_deg(atan2(absf(p.x), p.z)) - 18.0) / 36.0), 0, 4)))


## She sits: her coat lies beside her on the seat and falls behind it, on the ground it lies round her. Hung from the waist it went
## straight down through the board.
func _spread(sk: Skeleton3D) -> void:
	var hip := sk.get_bone_global_pose(_hip)
	var ahead := Vector3(hip.basis.z.x, 0.0, hip.basis.z.z).normalized()
	var aside := Vector3.UP.cross(ahead)
	var way: Array = ON_GROUND if on_ground else ON_BENCH
	var seat := hip.origin.y - (FLOOR if on_ground else SEAT)
	for c in _coat.size():
		var ids := _coat[c]
		var hand := signf(_turn[c])
		var row: Array = way[absi(_turn[c]) - 1]
		var at := sk.get_bone_global_pose(ids[0]).origin
		var up := Vector3.UP
		for k in 3:
			var rest := sk.get_bone_global_rest(ids[k])
			var from := sk.get_bone_global_rest(ids[mini(k, 1)]).origin
			var v := sk.get_bone_global_rest(ids[mini(k, 1) + 1]).origin - from
			var length := v.length()
			var to := Vector3.DOWN
			var face := up
			if row[k] == FALL:
				to = (Vector3.DOWN - ahead * (0.34 if k == 0 else 0.08)).normalized()
				face = -ahead
			else:
				var angle := deg_to_rad(row[k])
				var out := aside * (sin(angle) * hand) + ahead * cos(angle)
				var drop := clampf((at.y - (seat - UNDER[k] + (OVER[absi(_turn[c]) - 1] if k == 0 else 0.0))) / length, -0.6, 0.95)
				to = out * sqrt(1.0 - drop * drop) - Vector3.UP * drop
			# the cloth's face at rest is away from the middle, along the chain's own direction
			var old := v / length
			var skin := Vector3(from.x, 0.0, from.z - sk.get_bone_global_rest(_hip).origin.z)
			skin = (skin - old * skin.dot(old)).normalized()
			face = (face - to * face.dot(to)).normalized()
			var turn := Basis(to, face, to.cross(face)) * Basis(old, skin, old.cross(skin)).transposed()
			sk.set_bone_global_pose(ids[k], Transform3D(turn * rest.basis, at))
			at += to * length
			up = face


## The dodge: every pleat turns with the thigh it lies on and closes on it.
func _close(sk: Skeleton3D) -> void:
	var inv := sk.get_bone_global_pose(_hip).affine_inverse()
	var left := _flex(inv, sk, _left, _knee_l)
	var right := _flex(inv, sk, _right, _knee_r)
	var out_l := maxf(0.0, _aside(inv, sk, _left, _knee_l))
	var out_r := maxf(0.0, -_aside(inv, sk, _right, _knee_r))
	var much := smoothstep(0.0, 1.0, press)
	for j in COUNT:
		var d := _directions[j]
		var bend := lerpf(right, left, smoothstep(-0.49, 0.54, d.x))
		# her hips turn a shoulder into the way, so the leg drawn after lies out to her side: that side's cloth lies on it too
		var aside := out_l * smoothstep(-0.25, 0.85, d.x) - out_r * smoothstep(-0.25, 0.85, -d.x)
		var front := smoothstep(-0.30, 0.55, d.y)
		# in front it lies in her lap; behind it goes less with a rising leg, or it would cut through her seat
		var turn := lerpf(clampf(bend, -0.6, 0.9 if d.y > 0.0 else 0.9 * (0.35 + 0.65 * front)), lerpf(clampf(bend, -0.6, 1.45), maxf(0.0, bend - 1.38), front), weight)
		var basis := Basis(Vector3.BACK, aside) * Basis(Vector3.RIGHT, -turn) * Basis(Vector3(-d.y, 0.0, d.x), -0.31 * (1.0 - weight * front) * (0.35 + 0.65 * absf(d.y)))
		var hinge := Vector3(0.0, -0.038, -0.003)
		sk.set_bone_pose(_bones[j], sk.get_bone_pose(_bones[j]).interpolate_with(Transform3D(basis, hinge - basis * hinge), much))
	if not _coat.is_empty():
		_wrap(sk, much)


static func _flex(inv: Transform3D, sk: Skeleton3D, hip: int, knee: int) -> float:
	var d := inv * sk.get_bone_global_pose(knee).origin - inv * sk.get_bone_global_pose(hip).origin
	return atan2(d.z, -d.y)


static func _aside(inv: Transform3D, sk: Skeleton3D, hip: int, knee: int) -> float:
	var d := inv * sk.get_bone_global_pose(knee).origin - inv * sk.get_bone_global_pose(hip).origin
	return atan2(d.x, -d.y)


## Her coat goes from the waist to the heels by the shortest way round her.
func _wrap(sk: Skeleton3D, much: float) -> void:
	var hip := sk.get_bone_global_pose(_hip)
	var side := hip.basis.x.normalized()
	var ends: Array[Vector3] = []
	for b in [_left, _knee_l, _foot_l, _right, _knee_r, _foot_r]:
		ends.append(sk.get_bone_global_pose(b).origin)
	var limbs := [[ends[0], ends[1]], [ends[3], ends[4]], [ends[1], ends[2]], [ends[4], ends[5]], [hip * Vector3(-0.05, -0.02, -0.01), hip * Vector3(0.05, -0.02, -0.01)]]
	var heels := 0.5 * (ends[2] + ends[5])
	var shin := (heels - 0.5 * (ends[1] + ends[4])).normalized()
	var behind := shin.cross(side).normalized()
	for ids: PackedInt32Array in _coat:
		var root := sk.get_bone_global_rest(ids[0]).origin - sk.get_bone_global_rest(_hip).origin
		var way := Vector2(root.x, root.z).normalized()
		var goal := heels + side * (0.09 * way.x) + behind * (0.08 * way.y) + trail
		for k in ids.size():
			var g := sk.get_bone_global_pose(ids[k])
			var reach := sk.get_bone_rest(ids[mini(k + 1, ids.size() - 1)]).origin
			var from := g.basis * reach
			var length := from.length()
			var to := g.origin + (goal - g.origin).normalized() * length
			for i in 4:
				for f: float in [1.0, 0.5]:
					var q := g.origin.lerp(to, f)
					for n in limbs.size():
						var a: Vector3 = limbs[n][0]
						var ab: Vector3 = limbs[n][1] - a
						var near := a + ab * clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
						var gap := q - near
						var need: float = LIMBS[n] + SNUG - gap.length()
						if need > 0.0:
							to += (gap.normalized() if gap.length_squared() > 1e-8 else hip.basis.z) * (need / f)
							to = g.origin + (to - g.origin).normalized() * length
							q = g.origin.lerp(to, f)
			var turn := Quaternion(from.normalized(), (to - g.origin).normalized())
			g.basis = Basis(Quaternion.IDENTITY.slerp(turn, much)) * g.basis
			sk.set_bone_global_pose(ids[k], g)


func reset() -> void:
	_fold.fill(0.0)
	press = 0.0
	trail = Vector3.ZERO
	air = Vector3.ZERO
	_wind = Vector3.ZERO


## Evaluate after leg IK. Leg angles live in the moving pelvis frame so
## leaning in a turn or playing an uphill step does not fool the cloth.
func drape(sk: Skeleton3D) -> void:
	if _bones.is_empty():
		return
	_drape(sk)
	if press > 0.001 and not _festival:
		_close(sk)


func _drape(sk: Skeleton3D) -> void:
	if on_ground or on_bench:
		_spread(sk)
	if weight >= 0.99999 and _festival:
		_fold.fill(0.0)
		return
	if on_ground:
		_floor_fold(sk)
		return
	var inv := sk.get_bone_global_pose(_hip).basis.inverse()
	var dt := frame_time
	_t = fmod(_t + dt, TAU * 5.0)
	var flow := inv * (sk.global_basis.inverse() * air)
	_wind = _wind.lerp(flow, 1.0 - exp(-9.0 * dt))
	if weight >= 0.99999:
		_fold.fill(0.0)
		for j in COUNT:
			sk.set_bone_pose(_bones[j], _stream(j, 1.0))
		return
	var l := (inv * (sk.get_bone_global_pose(_knee_l).origin - sk.get_bone_global_pose(_left).origin)).normalized()
	var r := (inv * (sk.get_bone_global_pose(_knee_r).origin - sk.get_bone_global_pose(_right).origin)).normalized()
	var left := atan2(l.z, -l.y)
	var right := atan2(r.z, -r.y)
	# The coat ran several small spring steps. This pass runs only on
	# the final one and has the full frame to recover after a step.
	var follow := 1.0 - exp(-24.0 * dt)
	# Her hips pitch forward in a low stance: the pleats behind her fall towards the ground, as far as the legs let them, instead of
	# standing out with the hips and through the coat.
	var up := sk.get_bone_global_pose(_hip).basis.y
	var fall := 0.0 if _festival else LEVEL * clampf(atan2(up.z, up.y), 0.0, 0.6) * (1.0 - smoothstep(1.0, 3.5, _wind.length()))
	for j in COUNT:
		var d := _directions[j]
		var side := 1.0 if d.y > 0.0 else -1.0
		var mask_l := smoothstep(-0.49 if _festival else -0.60, 0.14, d.x - l.x)
		var mask_r := smoothstep(-0.49 if _festival else -0.60, 0.14, r.x - d.x)
		var reach := maxf(left * side * mask_l, right * side * mask_r)
		var angle := clampf(reach - 0.40 if _festival else (reach - 0.38) * 0.92, 0.0 if d.y > 0.0 else -fall, 1.6 if _festival else 1.9)
		angle *= smoothstep(0.025, 0.68, absf(d.y))
		# Lift as the knee arrives, trail it briefly on the way down.
		angle = maxf(angle, lerpf(_fold[j],angle,follow))
		_fold[j] = angle
		# Only the free edge ripples, and only on the leeward side.
		var breeze := maxf((_wind.z*d.y + _wind.x*d.x) + 0.3*_wind.y,0.0) * (1.0 if _coat.is_empty() or d.y > 0.0 else 0.3)      # little wind under a coat
		var billow := minf(0.145, breeze*0.042) * (0.82 + 0.18*sin(_t*6.4 + j*PI/4))
		angle += billow*absf(d.y)
		# a leg out to her side takes its half of the skirt along, the more of it the higher the knee is, and square to the way it lies
		var high := 0.0 if _festival else sin(angle)
		var lateral := maxf(0.0, (l.x if d.x > 0 else -r.x) - (0.12 if _festival else 0.04)) * (1.0 if _festival else 1.4) \
			* lerpf(d.x * absf(d.x), signf(d.x) * smoothstep(0.0, 0.5, absf(d.x)), high)
		lateral += billow*d.x
		var hinge := Vector3(0, 0.052, side * (0.046 if _festival else 0.053))
		var basis := Basis(Vector3(0.0, side * high, sqrt(1.0 - high * high)), lateral*(1.0-weight)) * Basis(Vector3.RIGHT, -side*angle*(1.0-weight))
		var draped := Transform3D(basis, hinge - basis*hinge)
		if on_bench:
			# The cloth fans out at the sides. Press the lower pleats
			# toward the seat in hip space, preserving both the waistband
			# pivot and the knee lift on the front two supports.
			var flatten := 1.0 - smoothstep(0.27, 0.73, d.y)
			var spread := 0.088 * flatten
			var pinch := Basis.from_scale(Vector3(1.0 + spread, 1.0 - flatten * 0.453, 1.0))
			# At the front edge the pleats can hang past the board.
			pinch.z.y = -0.34 * smoothstep(0.02, 0.5, d.y) * flatten
			var belt := Vector3(0, 0.036, 0.153)
			draped = Transform3D(pinch, belt - pinch * belt) * draped * _gathered()
		if weight > 0.96 and not _festival:
			draped = _stream(j, smoothstep(0.96, 1.0, weight)) * draped
		sk.set_bone_pose(_bones[j], draped)


## On the broom the wind takes the hem on her lee side, a centimetre when she cruises, two at full speed, always away from her. The
## cloth gathered above her left hand stays where it is.
func _stream(j: int, much: float) -> Transform3D:
	var d := _directions[j]
	var lee := maxf(0.0, _wind.x * d.x + _wind.z * d.y) * (1.0 - smoothstep(0.26, 0.83, d.x) * (1.0 - smoothstep(0.02, 0.62, d.y)))
	var lift := minf(0.075, lee * 0.020) * (0.55 + 0.45 * sin(_t * 12.6 + j * 1.9)) * much
	var basis := Basis(Vector3(-d.y, 0.0, d.x), lift)
	var hinge := Vector3(0.10 * d.x, 0.052, 0.10 * d.y)
	return Transform3D(basis, hinge - basis * hinge)
