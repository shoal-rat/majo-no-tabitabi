extends SkeletonModifier3D
## Drape all panels, embroidery and underskirt together, after feet and seat.
## Joint extras are mirrored in the manifest by tools/costume/voile-dress.mjs.
## Solve in the hip frame so leaning, stepping up and side-saddle share a fit.

const LookSheet := preload("res://systems/look/look.gd")
# Cross-sections in the hip frame of the side-saddle pose. The two knees
# sit on one side of the shaft. Turn the upper pleats onto the lap first,
# then open out around the shins, leaving room for both hands at the seat.
# [centre height, centre forward, inclination, half-width, half-depth]
const SADDLE := [
	[-0.012, -0.003, 0.24, 0.155, 0.127],
	[-0.030, 0.039, 0.52, 0.154, 0.106],
	[-0.031, 0.092, 0.85, 0.151, 0.092],
	[-0.032, 0.146, 1.17, 0.152, 0.080],
	[-0.034, 0.212, 1.35, 0.157, 0.087],
	[-0.049, 0.268, 1.33, 0.162, 0.102],
	[-0.078, 0.313, 1.04, 0.172, 0.126],
	[-0.131, 0.321, 0.72, 0.179, 0.138],
	[-0.193, 0.312, 0.46, 0.186, 0.153],
	[-0.259, 0.300, 0.23, 0.198, 0.158],
	[-0.318, 0.286, 0.13, 0.211, 0.163],
	[-0.374, 0.268, 0.08, 0.226, 0.173],
	[-0.424, 0.257, 0.04, 0.236, 0.181],
]
const ROUND := 0.55    # share of its neighbours in each row
var _seat: SeatLift
var _hip := -1
var _ul := -1
var _ur := -1
var _kl := -1
var _kr := -1
var _fl := -1
var _fr := -1
var _rows := PackedInt32Array()
var _cut: Array = []
var _at := PackedVector3Array()
var _lie: Array[Quaternion] = []
var _wide := PackedVector2Array()
var _edge := PackedVector4Array()         # each row's front and back edge, as (forward, up) of the figure
var _soft := PackedVector2Array()
var _actor: Actor
var _wind := Vector3.ZERO
var _clock := 0.0
var _wall := 0.0       # 1 on a wall, gone in and out over 0.2 s


func bind(a: Actor, seat: SeatLift) -> bool:
	_seat = seat
	_actor = a
	var sk := a.skeleton
	_hip = sk.find_bone("J_Bip_C_Hips")
	_ul = sk.find_bone("J_Bip_L_UpperLeg")
	_ur = sk.find_bone("J_Bip_R_UpperLeg")
	_kl = sk.find_bone("J_Bip_L_LowerLeg")
	_kr = sk.find_bone("J_Bip_R_LowerLeg")
	_fl = sk.find_bone("J_Bip_L_Foot")
	_fr = sk.find_bone("J_Bip_R_Foot")
	if -1 in [_hip, _ul, _ur, _kl, _kr, _fl, _fr]:
		return false
	_cut = LookSheet.manifest().get(a.asset_id, {}).get("voileSections", [])
	for i in _cut.size():
		var ring := sk.find_bone("VoileRow_%d" % i)
		if ring < 0 or sk.get_bone_parent(ring) != _hip:
			return false
		_rows.append(ring)
	_at.resize(_rows.size())
	_lie.resize(_rows.size())
	_wide.resize(_rows.size())
	_edge.resize(_rows.size())
	_soft.resize(_rows.size())
	return _rows.size() == SADDLE.size()


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	var hips := sk.get_bone_global_pose(_hip)
	var inv := hips.affine_inverse()
	var u := inv * sk.get_bone_global_pose(_ul).origin
	var v := inv * sk.get_bone_global_pose(_ur).origin
	var k := inv * sk.get_bone_global_pose(_kl).origin
	var l := inv * sk.get_bone_global_pose(_kr).origin
	var a := inv * sk.get_bone_global_pose(_fl).origin
	var b := inv * sk.get_bone_global_pose(_fr).origin
	var upper := k + l - u - v
	var lower := a + b - k - l
	if upper.length_squared() < 0.0001 or lower.length_squared() < 0.0001:
		return
	var wide := maxf(0.0, 1.0 - upper.length() / 0.663)
	var thigh := Quaternion(Vector3.DOWN, upper.normalized())
	var shin := Quaternion(Vector3.DOWN, lower.normalized())
	var bend := 1.0 - absf(thigh.dot(shin))
	var stride := 0.0
	if _actor.pose and _actor.pose.motion:
		_wall = move_toward(_wall, 1.0 if _actor.pose.climbing else 0.0, 5.0 * dt)
		stride = smoothstep(0.65, 3.9, _actor.pose.motion.speed)
	# On a wall one knee is up at her belt and the other leg hangs. The rows lie over the raised thigh as over a lap; each
	# one also rolls with the higher knee and turns its long axis along the line between the two.
	var wall := smoothstep(0.0, 1.0, _wall)
	var press: float = _actor.pose.wind_step.press if _actor.pose else 0.0
	stride *= (1.0 - wall) * (1.0 - press)      # in a dodge the rows follow the legs, not the way
	var across := (k - l).normalized()
	var split := clampf((absf(k.z - l.z) - 0.10) / 0.30, 0.0, 1.0) * (1.0 - wall)
	var seated := maxf(0.0, (upper.normalized().z - 0.54) / 0.46) * (1.0 - split)
	var fold := bend * (1.0 - split)
	var extension := 0.062 * fold + 0.036 * seated - 0.027 * split
	var drop := (0.013 + 0.23 * bend) * (1.0 + 0.2 * wall) + 0.072 * split
	var ease := 0.20 * wide + 0.10 * split + 0.180 * bend
	# Keep the yoke still. Only the free hem lags behind a change of heading.
	_clock = fmod(_clock + dt, TAU * 10.0)
	var breeze := inv.basis * (sk.global_basis.inverse() * -_actor.air_velocity)
	breeze.y = 0.0
	_wind = _wind.lerp((breeze * 0.005).limit_length(0.056), 1.0 - exp(-6.0 * dt))
	var sway := _wind + Vector3(0.005 * sin(_clock * 2.2), 0.0, 0.003 * sin(_clock * 2.9))
	var top_l := hips.basis * u
	var top_r := hips.basis * v
	var knee_l := hips.basis * k
	var knee_r := hips.basis * l
	var heel_l := hips.basis * a
	var heel_r := hips.basis * b
	for i in _rows.size():
		var row: Dictionary = _cut[i]
		var t: float = row.thigh
		var h: float = row.shin
		var left := k.lerp(a, h) if h > 0.0 else u.lerp(k, t)
		var right := l.lerp(b, h) if h > 0.0 else v.lerp(l, t)
		var span := left - right
		var turn := 0.30 * t * (1.0 - split) + (0.59 - 0.40 * split) * h
		turn = lerpf(turn, 0.30 * t + 0.30 * smoothstep(0.6, 1.0, t) + 0.40 * smoothstep(0.0, 0.3, h), wall)
		var tilt := thigh.slerp(shin, turn)
		# Tilt the opening through the moving calves. The rear heel comes out
		# below the hem even when the trailing leg folds up into a sprint.
		if split > 0.0:
			var n := tilt * Vector3.DOWN
			n -= span * (split * n.dot(span) / maxf(0.000001, span.length_squared()))
			if n.length_squared() > 0.0001:
				tilt = Quaternion(Vector3.DOWN, n.normalized())
		var q := Quaternion.IDENTITY.slerp(tilt, minf(1.0, t * (1.24 + split * 1.40) + 0.204 * seated * (1.0 - t)))
		if wall > 0.001:
			var down := q * Vector3.DOWN
			var roll := lerpf(lerpf(0.2, 1.0, smoothstep(0.0, 0.3, t)), 0.3, smoothstep(0.0, 0.9, h))
			q = q.slerp(Quaternion(Vector3.DOWN, (down - across * (roll * down.dot(across))).normalized()), wall)
			var flat := q.inverse() * span
			q *= Quaternion(Vector3.UP, atan2(-flat.z, flat.x) * 1.1 * wall * smoothstep(0.0, 0.45, t))
		span = q.inverse() * span
		var dx := absf(span.x) * 0.5
		var dz := absf(span.z) * 0.5
		var gather := sin(PI * (0.77 * t + 0.42 * h))
		var sx := maxf(1.0, (dx + row.ease + split * 0.020 + wall * 0.047) / row.rx)
		sx += gather * ((0.30 * wide + 0.68 * fold) * (1.0 + 0.32 * wall) + 0.048 * split)
		var unit := minf(0.81, dx / (row.rx * sx))
		var depth: float = (dz + row.ease + split * 0.022 + gather * (0.076 * wide + 0.043 * split)) / sqrt(1.0 - unit * unit)
		var sweep := 0.115 * fold * t * t
		var sz: float = (maxf(row.rz, depth) + sweep) / row.rz
		var centre := 0.5 * (left + right) + sway * (h * h)
		centre.z += row.offset * (1.0 - split * 0.8) + extension * t - gather * 0.034 * split - sweep * 0.52
		centre.y -= 0.030 * seated * sin(PI * t) + h * drop + maxf(0.0, t - 0.56) * ease
		centre.y += wall * lerpf(lerpf(0.052, 0.081, smoothstep(0.0, 0.3, t)), 0.0, smoothstep(0.0, 0.7, h))
		if stride > 0.001:
			# In a run one shin may be almost horizontal. Support each row
			# against both full leg segments, even above a lifted heel. Taking
			# both points at equal bone parameters cuts diagonally through it.
			var level := -0.035 - 0.30 * t - 0.326 * h
			var reach := smoothstep(0.03, 0.12, -level)
			var near_z: float = -row.rz
			var far_z: float = row.rz
			var extra := 0.103 + 0.014 * h
			var middle := (top_l.x + top_r.x) * 0.5
			var wide_run := 0.0
			for side in 2:
				var top := top_l if side == 0 else top_r
				var knee := knee_l if side == 0 else knee_r
				var foot := heel_l if side == 0 else heel_r
				var f := clampf((top.y - level) / maxf(top.y - knee.y, 0.03), 0.0, 1.0)
				var high := lerpf(top.z, knee.z, f)
				# Sloping pleats need room just above a knee and around
				# the free foot. Continue the silhouette below either heel.
				var rise := smoothstep(knee.y + 0.105, knee.y - 0.005, level)
				high = lerpf(high, knee.z, rise)
				var take := smoothstep(knee.y + 0.15, minf(knee.y + 0.048, foot.y + 0.13), level)
				var low := lerpf(high, foot.z, take)
				near_z = minf(near_z, minf(high, low) - extra)
				far_z = maxf(far_z, maxf(high, low) + extra)
				wide_run = maxf(wide_run, absf(lerpf(lerpf(top.x, knee.x, f), foot.x, take) - middle))
			near_z -= 0.033 * h
			var mid := 0.5 * (far_z + near_z)
			var depth_run: float = (far_z - near_z) * 0.5 * (1.0 + 0.22 * reach)
			var run := Vector3(middle, level, mid * reach)
			run += sway * (0.25 * h)
			centre = centre.lerp(inv.basis * run, stride)
			q = q.slerp(inv.basis.orthonormalized().get_rotation_quaternion(), stride)
			sx = lerpf(sx, maxf(1.0 + 0.205 * reach, (wide_run + 0.060) * reach / row.rx), stride)
			sz = lerpf(sz, lerpf(1.0, depth_run / row.rz, reach), stride)
		if _seat != null and _seat.w > 0.001:
			var weight := smoothstep(0.06, 0.92, _seat.w)
			var cut: Array = SADDLE[i]
			var rest := Vector3((left.x + right.x) * 0.5, cut[0], cut[1])
			rest += (0.5 * (a + b) - Vector3(0.053, -0.454, 0.247)) * h + sway * (h * h)
			centre = centre.lerp(rest, weight)
			q = q.slerp(Quaternion(Vector3.RIGHT, -cut[2]), weight)
			sx = lerpf(sx, cut[3] / row.rx, weight)
			sz = lerpf(sz, cut[4] / row.rz, weight)
		_at[i] = centre
		_lie[i] = q
		_wide[i] = Vector2(sx, sz)
	var hang := (1.0 - wall) * (1.0 - press) * (1.0 - smoothstep(0.10, 0.40, seated)) * smoothstep(0.75, 0.92, hips.basis.y.normalized().y)
	if _seat != null:
		hang *= 1.0 - smoothstep(0.0, 0.3, _seat.w)
	if hang > 0.001:
		_plumb(hips.basis, inv.basis, hang)
	# Every pleat broke at the height of one row, a hard corner round the knee. Let each row lean on its neighbours: cloth
	# over a bent leg turns in a bow. Standing rows lie on one line already.
	var last := _rows.size() - 1
	for i in _rows.size():
		var centre := _at[i]
		var q: Quaternion = _lie[i]
		var wide_i := _wide[i]
		if i > 0 and i < last:
			centre = centre.lerp((_at[i - 1] + _at[i + 1]) * 0.5, ROUND)
			q = q.slerp((_lie[i - 1] as Quaternion).slerp(_lie[i + 1], 0.5), ROUND)
			wide_i = wide_i.lerp((_wide[i - 1] + _wide[i + 1]) * 0.5, ROUND)
			if stride > 0.001:             # but never in on a leg in mid stride
				var half := Vector2(_cut[i].rx, _cut[i].rz)
				var c := Vector2(centre.x, centre.z)
				var c0 := Vector2(_at[i].x, _at[i].z)
				var hi := (c + wide_i * half).max(c0 + _wide[i] * half)
				var lo := (c - wide_i * half).min(c0 - _wide[i] * half)
				c = c.lerp(0.5 * (hi + lo), stride)
				centre = Vector3(c.x, lerpf(centre.y, _at[i].y, stride), c.y)
				wide_i = wide_i.lerp(0.5 * (hi - lo) / half, stride)
		sk.set_bone_pose(_rows[i], Transform3D(Basis(q).scaled_local(Vector3(wide_i.x, 1.0, wide_i.y)), centre))


## Over a bent leg cloth is drawn straight from the belt to the knee and falls plumb from there: it does not go back in below it with the
## shin, nor behind her below the seat. Only so does a low stance keep the line of a gown; it stood round her like a barrel. The two
## edges then bend in a bow, moved out by as much as the bow would cut into a leg.
func _plumb(out: Basis, inv: Basis, weight: float) -> void:
	var n := _rows.size()
	var front := 0
	var back := 0
	for i in n:
		var c := out * _at[i]
		var d := out * (_lie[i] * Vector3(0.0, 0.0, _cut[i].rz * _wide[i].y))
		_edge[i] = Vector4(c.z + d.z, c.y + d.y, c.z - d.z, c.y - d.y)
		if _edge[i].x > _edge[front].x:
			front = i
		if _edge[i].z < _edge[back].z:
			back = i
	var top := _edge[0]
	var f := _edge[front]
	var b := _edge[back]
	for i in n:
		var e := _edge[i]
		var ahead := lerpf(top.x, f.x, clampf((top.y - e.y) / maxf(top.y - f.y, 0.01), 0.0, 1.0)) if i < front else f.x - 0.10 * maxf(f.y - e.y, 0.0)
		var behind := lerpf(top.z, b.z, clampf((top.w - e.w) / maxf(top.w - b.w, 0.01), 0.0, 1.0)) if i < back else b.z + 0.10 * maxf(b.w - e.w, 0.0)
		var more := Vector2(maxf(ahead - e.x, 0.0), maxf(e.z - behind, 0.0))
		var need := more.x + more.y
		var room := maxf(0.0, 3.0 * _cut[i].rz - (e.x - e.z))        # it was cut only so wide
		if need > room:
			more *= room / need
		_soft[i] = Vector2(e.x + more.x, e.z - more.y)
	var short := Vector2.ZERO
	for i in range(1, n - 1):
		var bow := _soft[i].lerp((_soft[i - 1] + _soft[i + 1]) * 0.5, 0.6)
		short.x = maxf(short.x, _soft[i].x - bow.x)
		short.y = maxf(short.y, bow.y - _soft[i].y)
	var before := _soft[0]
	for i in range(1, n):
		var here := _soft[i]
		var bow := here if i == n - 1 else here.lerp((before + _soft[i + 1]) * 0.5, 0.6)
		before = here
		var e := _edge[i]
		var ahead := maxf(bow.x + short.x - e.x, 0.0) * weight
		var behind := maxf(e.z - bow.y + short.y, 0.0) * weight
		_wide[i].y += 0.5 * (ahead + behind) / _cut[i].rz
		_at[i] += inv * Vector3(0.0, 0.0, 0.5 * (ahead - behind))
