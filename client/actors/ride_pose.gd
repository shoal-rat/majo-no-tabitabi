extends RefCounted
## Side-saddle riding. The web edition bakes these grips into four clips.
## Here the targets live in the moving holder's frame, like the cloth.
const BENDS := [Vector3(14, 48, 52), Vector3(16, 56, 51), Vector3(18, 55, 53), Vector3(13, 52, 45)]
const THUMB := [Vector3(-16, -39, 13), Vector3(0, -25, -8), Vector3(-2, -16, -10)]
const WRIST := Vector3(-0.0028, 0.075, 0.0)
var holder: Node3D
var step_frame  # Transform3D for the intermediate cloth and hair steps only.
var weight := 0.0
var brace := 0.0
var boost := 0.0
var intent := 0.0
var loading := 0.0
var landing := 0.0
var lead := 0.0
var shoulder := 0.0
var dip := 0.0
var brake := 0.0
var targets := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
# A standing gesture assumes a forward-facing pelvis. A side-saddle
# clip supplies its own twist from the spine up, lost under the mask.
const SPOKEN := ["wave","nod","laugh","point","shake_head","talk","talk_b","listen","shy","surprised"]
var _seated_turn := 0.0
var _spoken := false
var _free_hand := false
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
	_seated_turn = 0.0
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
	# Retain the gesture through its fade, including the final ticks
	# after stop() clears upper_state. A spell has its own grip.
	brace = weight
	if a.pose.stage_wand and a.pose.stage_wand.duelling:
		weight = 0.0
		return
	if a.upper_state != "" or a._u <= 0.0:
		_spoken = a.upper_state in SPOKEN
		_free_hand = a.upper_state not in ["listen","nod","shake_head"]
	if _spoken and weight > 0.0:
		_seated_turn = a._u * weight
		if _free_hand:
			weight *= 1.0 - a._u
		return
	weight *= 1.0 - a._u
	if not a.pose.motion or a.pose.motion.focus.amount <= 0.0:
		brace = weight


func posture(m, sk: Skeleton3D) -> void:
	var b: Dictionary = m._b
	if _seated_turn > 0.001:
		# Keep the hips fixed. The shoulders remain diagonal over
		# the shaft; the neck and eyes can turn back to the listener.
		var twist := _seated_turn
		m._rot_global(sk, b.spine, Quaternion(Vector3.UP, -0.24*twist))
		m._rot_global(sk, b.chest, Quaternion(Vector3.UP, -0.22*twist))
		m._rot_global(sk, b.upperChest, Quaternion(Vector3.UP, -0.09*twist))
		m._rot_global(sk, b.neck, Quaternion(Vector3.UP, -0.33*twist))
		m._rot_global(sk, b.head, Quaternion(Vector3.UP, -0.34*twist))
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
	if dip+brake > 0.001:
		m._rot(sk,b.spine,5.6*dip-8.8*brake,0,0)
		m._rot(sk,b.chest,7.5*dip-5.8*brake,0,-3.3*dip)
		m._rot(sk,b.neck,-5.3*dip+4.5*brake,0,1.2*dip)
	if absf(lead) + absf(shoulder) < 0.001:
		return
	var k: float = 1.0 - m.motion.concentration * 0.72 if m.motion else 1.0
	m._rot(sk, b.chest, 0.0, 2.3 * shoulder * k, -1.9 * shoulder)
	m._rot(sk, b.neck, 0.0, 4.7 * lead * k, 2.3 * shoulder)
	m._rot(sk, b.head, 0.7 * absf(lead), 6.1 * lead * k, 3.6 * shoulder)
	m.eye_offset(sk, Vector2(0.0, (intent * 7.5 - lead * 4.8) * k))


func apply(m, sk: Skeleton3D) -> void:
	if brace < 0.001:
		return
	var xf: Transform3D = step_frame if step_frame != null else sk.global_transform.affine_inverse() * holder.global_transform.orthonormalized()
	fit(m, sk, xf)
	if _seated_turn > 0.001 and _free_hand and m.reach.R == null and not m.greeting:
		_around_belt(m,sk)


## A standing clip can fold the elbow through the belt on a turned
## pelvis. Bring the sleeve round the outside of the coat before
## lifting the hand. Retain the wrist roll and the speaking rhythm.
func _around_belt(m, sk: Skeleton3D) -> void:
	var b: Dictionary = m._b
	if mini(b.handR,mini(b.armR,b.foreR)) < 0:
		return
	var hip := sk.get_bone_global_pose(b.hips).orthonormalized()
	var hand := sk.get_bone_global_pose(b.handR)
	var point := hip.affine_inverse() * hand.origin
	var k := smoothstep(0.06,0.82,_seated_turn)
	var near := smoothstep(-0.15,0.12,point.y)*(1.0-smoothstep(0.20,0.36,point.y))
	var high := smoothstep(0.17,0.39,point.y)
	var x := lerpf(point.x,minf(point.x,-0.239),near)
	var z := maxf(point.z,0.027+0.086*near+0.154*high)
	var target := Vector3(x,point.y - 0.044*high,z)
	m.arm_toward(sk,b.armR,b.foreR,b.handR,hip*target,hip.basis*Vector3(-1.0,-0.65,-0.35),k)
	var moved := sk.get_bone_global_pose(b.handR)
	moved.basis = moved.basis.orthonormalized().slerp(hand.basis.orthonormalized(),k)
	sk.set_bone_global_pose(b.handR,moved)


## Runtime rider and offline crowd use the same saddle, reach sphere and
## finger curls. The greeting releases just the forward hand.
func fit(m, sk: Skeleton3D, xf: Transform3D, front := 1.0) -> void:
	var b: Dictionary = m._b
	if brace < 0.001 or b.upperChest < 0 or b.neck < 0:
		return
	var torso := Quaternion(Vector3.UP, lerpf(0.68, 0.59, boost) * minf(weight, maxf(0.0, brace - _seated_turn)))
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
	# Rig scales vary. Express the span in the same frame as the branch.
	var radius := (span + clav.length() - 0.004) / xf.basis.z.length()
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
