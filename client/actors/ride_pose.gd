extends RefCounted
## Side-saddle riding. The web edition bakes these grips into four clips.
## Here the targets live in the moving holder's frame, like the cloth.
const BENDS := [Vector3(14, 48, 52), Vector3(16, 56, 51), Vector3(18, 55, 53), Vector3(13, 52, 45)]
const THUMB := [Vector3(-16, -39, 13), Vector3(0, -25, -8), Vector3(-2, -16, -10)]
const WRIST := Vector3(-0.0028, 0.075, 0.0)
var holder: Node3D
var weight := 0.0
var brace := 0.0
var boost := 0.0
var intent := 0.0
var loading := 0.0
var landing := 0.0
var lead := 0.0
var shoulder := 0.0
var targets := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _rows := BroomMesh.shaft_rows()
var _l: Array[Quaternion] = []
var _r: Array[Quaternion] = []


## The stem is sampled at equal Z intervals before its three tip rings.
func _axis(z: float) -> Vector3:
	var step: float = _rows[1][2] - _rows[0][2]
	var i := clampi(floori((z - _rows[0][2]) / step), 0, _rows.size() - 2)
	var a: Array = _rows[i]
	var b: Array = _rows[i + 1]
	var t: float = (z - a[2]) / (b[2] - a[2])
	return Vector3(lerpf(a[0], b[0], t), lerpf(a[1], b[1], t), z)


func advance(a, dt: float) -> void:
	weight = 0.0
	brace = 0.0
	# Steering intent rises before physical bank. Keep the two dampers
	# separate so the head is already looking into the turn on entry.
	shoulder = lerpf(shoulder, lead, 1.0 - exp(-6.0 * dt))
	lead = lerpf(lead, intent, 1.0 - exp(-19.0 * dt))
	if not is_instance_valid(holder) or not holder.visible:
		return
	match a.current:
		"sit_broom", "broom_boost":
			weight = 1.0
		"broom_mount":
			weight = smoothstep(0.42, 0.86, a.progress)
		"broom_dismount":
			weight = 1.0 - smoothstep(0.0, 0.39, a.progress)
	boost = lerpf(boost, 1.0 if a.current == "broom_boost" else 0.0, 1.0 - exp(-10.0 * dt))
	# The front hand can cast while the rear hand keeps the rider
	# seated. A non-magical upper-body action can release both.
	brace = weight
	weight *= 1.0 - a._u
	if a.pose.motion.focus.amount <= 0.0:
		brace = weight


func posture(m, sk: Skeleton3D) -> void:
	var b: Dictionary = m._b
	if loading > 0.0:
		# Transfer the pelvis across the handle before the upward push.
		var load_k := loading * smoothstep(0.0, 0.16, m.motion.mount_time)
		var hip := sk.get_bone_global_pose(b.hips)
		hip.origin += Vector3(0.021, -0.024, 0.022) * load_k
		sk.set_bone_global_pose(b.hips, hip)
		m._rot(sk, b.spine, 3.8 * load_k, -2.0 * load_k, 1.3 * load_k)
		m._rot(sk, b.neck, -2.25 * load_k, 0.0, 0.0)
	if landing > 0.0:
		m._rot(sk, b.chest, 3.4 * sin(PI * landing), 0.0, 0.0)
		m._rot(sk, b.neck, 3.6 * landing, 0.0, 0.0)
	if absf(lead) + absf(shoulder) < 0.001:
		return
	var k: float = 1.0 - m.motion.concentration * 0.72
	m._rot(sk, b.chest, 0.0, 2.3 * shoulder * k, -1.9 * shoulder)
	m._rot(sk, b.neck, 0.0, 4.7 * lead * k, 2.3 * shoulder)
	m._rot(sk, b.head, 0.7 * absf(lead), 6.1 * lead * k, 3.6 * shoulder)
	m.eye_offset(sk, Vector2(0.0, (intent * 7.5 - lead * 4.8) * k))


func apply(m, sk: Skeleton3D) -> void:
	if brace < 0.001:
		return
	var xf := sk.global_transform.affine_inverse() * holder.global_transform.orthonormalized()
	fit(m, sk, xf)


## Runtime rider and offline crowd use the same saddle, reach sphere and
## finger curls. The greeting releases just the forward hand.
func fit(m, sk: Skeleton3D, xf: Transform3D, front := 1.0) -> void:
	var b: Dictionary = m._b
	if brace < 0.001 or b.upperChest < 0 or b.neck < 0:
		return
	var torso := Quaternion(Vector3.UP, lerpf(0.68, 0.59, boost) * weight)
	m._rot_global(sk, b.upperChest, torso)
	m._rot_global(sk, b.neck, torso.inverse())
	if weight * front > 0.001 and m.reach.R == null:
		_side(m, sk, xf, false, b.shoulderR, b.armR, b.foreR, b.handR, m._hbR, weight * front)
	if m.reach.L == null:
		_side(m, sk, xf, true, b.shoulderL, b.armL, b.foreL, b.handL, m._hbL, brace)
	if m.reach.FL == null and m.reach.FR == null:
		_trail(m, sk, b.kneeL, b.footL)
		_trail(m, sk, b.kneeR, b.footR)


func _trail(m, sk: Skeleton3D, knee: int, foot: int) -> void:
	if mini(knee, foot) < 0:
		return
	var shin := sk.get_bone_global_pose(foot).origin - sk.get_bone_global_pose(knee).origin
	var q: Quaternion = m._from_to(shin, shin + Vector3.FORWARD * lerpf(0.067, 0.095, boost) * weight)
	m._rot_global(sk, knee, q)
	m._rot_global(sk, foot, q.inverse())


func _side(m, sk: Skeleton3D, xf: Transform3D, left: bool, shoulder: int, arm: int, fore: int, hand: int, bones: PackedInt32Array, k: float) -> void:
	if mini(mini(shoulder, arm), mini(fore, hand)) < 0:
		return
	var sign_x := 1.0 if left else -1.0
	var z := lerpf(-0.254, -0.242, boost) if left else lerpf(0.266, 0.265, boost)
	var origin := sk.get_bone_global_pose(arm).origin
	var elbow := sk.get_bone_global_pose(fore).origin
	var wrist := sk.get_bone_global_pose(hand).origin
	var span := origin.distance_to(elbow) + elbow.distance_to(wrist) - 0.003
	var root := sk.get_bone_global_pose(shoulder).origin
	var clav := origin - root
	# A shorter reach can slide along the branch. Limit Z by the reach
	# sphere and rotate the collarbone only as much as the arm needs.
	var local := xf.affine_inverse() * root
	var rel := _axis(z) + WRIST - local
	var radius := span + clav.length() - 0.004
	var along := sqrt(maxf(0.0, radius * radius - rel.x * rel.x - rel.y * rel.y))
	z = clampf(z, local.z - along, local.z + along)
	var target := xf * (_axis(z) + WRIST)
	targets[1 if left else 0] = target
	var aim := target - root
	var theta := clav.angle_to(aim)
	var cosine := (aim.length_squared() + clav.length_squared() - span * span) / maxf(0.00001, 2.0 * clav.length() * aim.length())
	var limit := acos(clampf(cosine, -1.0, 1.0))
	if theta > limit and theta > 0.0001:
		var drop: Quaternion = m._from_to(clav, aim)
		m._rot_global(sk, shoulder, Quaternion.IDENTITY.slerp(drop, k * (1.0 - limit / theta)))
	var pole := Vector3(-0.24, -0.13, -sign_x * 0.75)
	m.arm_toward(sk, arm, fore, hand, target, pole, k)
	var across := Vector3(0.32, -0.948, 0.0).normalized() * sign_x
	var back := Vector3(0.948, 0.32, 0.0).normalized()
	var palm := Basis(across, back, across.cross(back))
	var h := sk.get_bone_global_pose(hand)
	h.basis = h.basis.orthonormalized().slerp(xf.basis.orthonormalized() * palm, k)
	sk.set_bone_global_pose(hand, h)
	if not m._near(sk):
		return
	var q := _l if left else _r
	if q.is_empty():
		_fit(m, sk, q, bones, palm, sign_x)
	for i in 15:
		var j := bones[i + 4]
		if j >= 0:
			sk.set_bone_pose_rotation(j, sk.get_bone_pose_rotation(j).slerp(q[i], k))


static func _fit(m, sk: Skeleton3D, q: Array[Quaternion], bones: PackedInt32Array, palm: Basis, side: float) -> void:
	var parent := palm
	for i in 3:
		var j := bones[4 + i]
		var next := bones[5 + i] if i < 2 else j
		var prev := j if i < 2 else bones[5]
		var turn := Quaternion.IDENTITY
		if mini(next, prev) >= 0:
			var ray := sk.get_bone_global_rest(next).origin - sk.get_bone_global_rest(prev).origin
			turn = m._from_to(ray, parent.inverse() * (THUMB[i] * Vector3(1, 1, side)))
			parent *= Basis(turn)
		q.append(turn)
	for bends in BENDS:
		for i in 3:
			q.append(Quaternion(Vector3.BACK, -side * deg_to_rad(bends[i])))
