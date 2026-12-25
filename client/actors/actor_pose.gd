class_name ActorPose
extends SkeletonModifier3D
## The procedural layer on top of the AnimationTree, before the spring bones (a Skeleton3D child):
##
## 1. Demeanor (`style`): how she carries herself, added to every clip by state weight. The heroine's is a girl's —
##    a light, balanced gait with the knees tracking the toes:
##      idle   weight on one leg (contrapposto, swapping every few seconds), the free knee bent and turned in, toes
##             in, hands together in front, head tilted a little;
##      walk   feet on separate tracks, the pelvis dropping on the swinging side with the chest held level,
##             elbows soft and close, chin down;
##      run    elbows in at the ribs with the forearms loose and out, knees forward with the heels folded back,
##             less chest pumping;
##      air    knees together, heels tucked back, arms out a little for balance;
##      land   flex at the hip with the knee tracking the foot.
##    Rotations are small offsets (degrees) in each bone's own frame — the cast shares the VRoid skeleton with identity
##    rests, so +X is her left, +Y up, +Z forward on every joint. Side sign s = +1 left, -1 right.
## 2. Reach IK (`reach`): hands / feet held on targets (web rig.reach): R / L = two-bone arm keeping its bend plane,
##    FR / FL = two-bone leg with the knee toward her forward (web legTwoBone). Climbing puts all four on the wall.
## 3. Hands off the body (every actor, weight `stand`, within HANDS_NEAR of the camera): the shared clips were made
##    for another build, so on these bodies a hand on the hips (Huff), clasped in front, folded or in a gesture often
##    sits inside the coat, the skirt, the other sleeve or the other hand. Each frame the wrist and knuckles are moved
##    out of the body's rest shape (`body_env`, Actor._hand_envelope; spring cloth counted with its swing) and the other
##    arm, the hand is turned at the wrist until its fingers lie on them, a held prop (the wand, `hold`) is kept off them
##    by moving the wrist, and two hands (with the prop) closer than HAND_GAP are moved apart the cheapest way. Hands
##    held together rest on `body_rest` (less of the swing, so the cloth gives way to them) and the other sleeve is open
##    past its cuff. The player supplies relaxed and raised grips before separation. Other girl rigs can still use
##    a clasp when both hands are empty. Dialogue uses relaxed fingers and a single speaking hand
##    before the same garment, sleeve and hand separation as locomotion.

## weights 0..1, set by the Actor every frame (damped there)
var w := {"idle": 0.0, "walk": 0.0, "run": 0.0, "air": 0.0, "land": 0.0}
var style := ""                 # "" none, "girl" the heroine's demeanor
var strength := 1.0            # the heroine's: GIRL_STRENGTH (or -- --demeanor=k while tuning)
## { "R": {w, target: Vector3 (world)} | null, "L": …, "FR": …, "FL": … }
var greeting := false
var fingers_top := INF         # m over the head's joint: how high the gesture's fingers may stand before the face (set by the Actor)
var passenger    # A companion shares the player grip, without the input layer.
var stage_wand   # Draw and recall on a live actor, independent of player inputs.
var motion   # Player-only layered motion and grip, advanced by Actor.
var climbing   # player-only wall and ledge solver, sampled on the physics tick
var wind_step := preload("res://actors/wind_step.gd").new()   # the dodge, over whatever the other layers made of the clip
var panels     # panel_hang.gd: skirt and coat chains pushed by a leg, never pulled along by it
var reach := {"R": null, "L": null, "FR": null, "FL": null}
## A light touch on her own lapel starts from the collision-corrected
## idle pose. Keep both travel hands active underneath the gesture.
var lapel: Dictionary = {}
## Fallback clasp for unlayered rigs. Its weight follows w.idle and fades out while an
## upper-body gesture plays (the Actor)
var clasp := 0.0
## what a hand rests on (Actor._hand_envelope): the body and clothes round the torso and hips at rest, arms and hair
## left out, as the largest horizontal distance from the hips' vertical axis per height band and sector, each cell
## widened to its neighbours. Empty: hands are left alone.
var body_env := PackedFloat32Array()
## the same with less of the spring cloth's swing (Actor.HAND_SWAY_HELD), widened up and down only: what hands held
## together rest on (the skirt and coat chains give way to the hand colliders, so the hands lie by the cloth, in a coat's
## front opening, instead of a swing's width off it)
var body_rest := PackedFloat32Array()
## The shy gesture alone brings the hands together over the skirt.
var clasped := 0.0
## the other arm's sleeve for a hand on it (folded arms): capsule radii of the upper arm and the forearm (Actor)
var arm_r := Vector2(0.05, 0.045)
## and at its cuff (the forearm's sleeve widens to it toward the wrist): at least arm_r.y * CUFF (Actor)
var cuff_r := 0.056
## 0..1: how much the hands are kept out of the body (the Actor: standing and walking states, not riding, sitting,
## kneeling, swimming or in the air)
var stand := 0.0
const ENV_TOP := 0.32      # m above the hips: the first band (the lower chest)
const ENV_DY := 0.04       # m per band
const ENV_NB := 19         # bands, down to 0.44 m below the hips
const ENV_NS := 16         # sectors round the hips
const PALM_CLEAR := 0.02   # m: wrist and knuckle bones to the cloth (the palm's half thickness and the cloth's own)
const FINGER_CLEAR := 0.016   # m: finger bones to the cloth or a sleeve (a finger's half thickness)
const TIP := 0.8           # the fingertip past the last finger joint, in lengths of the last segment
const MAX_TURN := 1.0      # rad: the most a hand is turned at the wrist in one pass
const HAND_GAP := 0.027    # m: the two hands' bone lines no closer than this (a finger's thickness, and a bent
                           # finger's middle joint off its line)
const HANDS_NEAR := 14.0   # m: hands kept off the body within this of the camera
const HAND_REACH := 0.05   # m: from the wrist to the middle of the hand
## the heroine's idle hands-together (rest frame round the hips: +X her left, +Z her front)
const CLASP_X := 0.045     # m: each wrist off her centre line (the right hand's to her right): the fists meet past it
const CLASP_Y := 0.0       # m: the left wrist above the hips, or as much higher as the arms need to reach
const CLASP_UP := 0.035    # m: the right wrist (the wand's hand) this much higher than the left, its fist over it
const CLASP_STACK := 0.02  # m: and at least this much further out (as far out as its arm reaches there)
const CLASP_ARM := 0.99    # the wrists at most this share of the arm's length from the shoulder: the arms hang all but
                           # straight, so the sleeves hang too (the cuffs face down, not ahead)
const CLASP_KEEP := 0.06   # m: while the right wrist stays this near where the layout put it, each hand may lie in
                           # the other's sleeve opening (the wand in front of it); pushed further, the sleeves count
var _clasp_on := 0.0       # the hands-together's weight this frame
var doze := 0.0              # a seated sleeper, shared with the eyelids
var _rest_blend := 0.0
var _rw := 0.0             # how much the hands rest on body_rest this frame (hands together) instead of body_env
const CURL_GAP := 0.008                   # m: and the hands kept this much further apart (see _lines)
var _clasp_w := Vector3.ZERO   # where it put the right wrist (skeleton space)
const HELD_CLEAR := 0.04   # m: a held prop's surface to the body, the clothes or a sleeve (its spring collider, which
                           # the skirt and coat chains feel, then stays clear of the chains inside the cloth)
const HELD_AT := [0.0, 0.4, 0.7, 1.0]   # where along a held prop it is kept out of the body (0: the end below the fist)
const ELBOW := 1.3         # the sleeve round a bent elbow, in the sleeve's radius
const CUFF := 1.25         # the sleeve's cuff at the wrist, in the forearm's radius (the forearm's sleeve widens to it)
const CUFF_PAST := 0.03    # m: an open cuff's rim this far past the wrist (a hand laid beyond it is out of the sleeve)
## her hat's brim (Actor._hat_brim): Vector2(radius, rim height above the head bone); zero without a hat. A hand near
## the brim's height and inside its radius (a wand raised by the head) is moved out past the rim.
var hat := Vector2.ZERO
const BRIM_BAND := Vector2(-0.3, 0.3)   # m: hand heights round the rim where the forearm or a held wand would cross it
const BRIM_CLEAR := 0.06                # m: past the rim (the hand, the wand's thickness and the rim's own droop)

var _b := {}
var _ok := false
var _t := 0.0
var _stance := 1.0              # idle weight leg: +1 left, -1 right (smoothed)
var _stance_to := 1.0
var _stance_t := 4.0
var _tilt_t := 0.0


## How strongly the heroine's demeanor is laid on (1 = the first pass; raised after the director's review, 2026-12-05).
const GIRL_STRENGTH := 1.6

const BONES := {
	"hips": "J_Bip_C_Hips", "spine": "J_Bip_C_Spine", "chest": "J_Bip_C_Chest", "upperChest": "J_Bip_C_UpperChest",
	"neck": "J_Bip_C_Neck", "head": "J_Bip_C_Head",
	"thighL": "J_Bip_L_UpperLeg", "kneeL": "J_Bip_L_LowerLeg", "footL": "J_Bip_L_Foot",
	"thighR": "J_Bip_R_UpperLeg", "kneeR": "J_Bip_R_LowerLeg", "footR": "J_Bip_R_Foot",
	"shoulderL": "J_Bip_L_Shoulder", "armL": "J_Bip_L_UpperArm", "foreL": "J_Bip_L_LowerArm", "handL": "J_Bip_L_Hand",
	"shoulderR": "J_Bip_R_Shoulder", "armR": "J_Bip_R_UpperArm", "foreR": "J_Bip_R_LowerArm", "handR": "J_Bip_R_Hand",
}


## Only the player's grounded locomotion samples contacts. Sample on the physics tick (safe
## access to Jolt), solve in the animation modifier. Never overwrite manual reach or climbing.
var sole_l := Vector4(0, 1, 0, 0)   # support normal in world space, height relative to the capsule's foot
var sole_r := Vector4(0, 1, 0, 0)
var support := 0.0
var _datum := 0.0
var _edge := Vector4.ZERO
var _bottom := 0.0
var _center_y := -INF
var _treads := false
const FLAT := Vector4(0, 1, 0, 0)


func release_feet() -> void:
	if motion:
		motion.reset_contacts()
	sole_l = FLAT
	sole_r = FLAT
	support = 0.0


func sample_feet(player, dt: float) -> void:
	var landing: bool = player.on_broom and player.broom.settle > 0.4
	if not _ok or _b.footL < 0 or _b.footR < 0 or _b.thighR < 0 or _b.kneeL < 0 or _b.kneeR < 0 \
			or (not landing and (not player.grounded or player.state != "ground")) \
			or player.on_slide or player.holding or player.dead or player.dodge_t > 0.0 or player.speed > 10.5:
		release_feet()
		return
	var sk := get_skeleton()
	var pace := smoothstep(3.0, 9.0, float(player.speed))
	var k := 1.0 - exp(-lerpf(24.0, 41.0, pace) * dt)
	var influence := lerpf(1.0, 0.78, pace)
	support = lerpf(support, influence, k)
	_datum = player.pos.y
	_edge = player.tread
	_bottom = player.tread_base
	sole_l = _follow_sole(sole_l, _sample_sole(player, sk, _b.footL), k)
	sole_r = _follow_sole(sole_r, _sample_sole(player, sk, _b.footR), k)
	_center_y = -INF
	_treads = _edge != Vector4.ZERO or (minf(sole_l.y, sole_r.y) > 0.98 and absf(sole_l.w - sole_r.w) > 0.065)
	if minf(sole_l.w, sole_r.w) < -0.05 and maxf(sole_l.y, sole_r.y) > 0.985:
		var under := _sole_hit(player, player.pos, Vector3.ZERO)
		if under.y > 0.985:
			_center_y = _datum + under.w


static func _follow_sole(prior: Vector4, hit: Vector4, k: float) -> Vector4:
	var sole := prior.lerp(hit, k)
	# Filter noise on a slope, never filter a new solid through the shoe.
	if hit.w > prior.w or absf(hit.w - prior.w) > 0.055:
		sole.w = hit.w
	return sole


## Sample the heel and toe independently. Both hits are projected to the
## ankle so a slope and a step produce different answers. Missing support
## at either end of the boot must not tip the ankle into a gap.
const NO_FLOOR := Vector4(0, 0, 0, 0)


static func boot_plane(heel: Vector4, toe: Vector4) -> Vector4:
	if heel.y == 0.0:
		return toe if toe.y > 0.0 else FLAT
	if toe.y == 0.0:
		return heel
	if absf(heel.w - toe.w) > 0.044:
		return heel if heel.w > toe.w else toe
	var n := Vector3(heel.x + toe.x, heel.y + toe.y, heel.z + toe.z).normalized()
	return Vector4(n.x, n.y, n.z, lerpf(heel.w, toe.w, 0.42))


func _sample_sole(player, sk: Skeleton3D, bone: int) -> Vector4:
	var offset := sk.global_basis * _gpos(sk, bone)
	var front := sk.global_basis.z.slide(Vector3.UP).normalized()
	var back := -0.055
	var tip := 0.15
	if motion and motion.steps and motion.steps.weight > 0.0 and player.actor.current == "move":
		var gait = motion.steps
		var left := bone == int(_b.footL)
		var arc: Vector3 = gait.left if left else gait.right
		var shoe: Vector3 = gait.shoe(arc, 1.0 if left else -1.0, motion._path, sk)
		offset = offset.lerp(sk.global_basis * shoe, gait.weight)
		front = (sk.global_basis * (motion._path as Basis).z).slide(Vector3.UP).normalized()
		# A folded heel can reach farther up the previous tread than
		# the flat shoe. Cover that extremity on descents.
		back = minf(-0.063, -0.064 * cos(arc.z) - 0.14 * sin(arc.z))
		# The visible root trails the physics sweep by up to one tick.
		# Include the heel at the start of that interval before letting
		# the boot descend to a lower tread.
		back -= minf(0.172, maxf(0.0, front.dot(player.vel)) * player.get_physics_process_delta_time() * 1.48)
		tip = maxf(0.165, gait.front * cos(arc.z) - 0.117 * sin(arc.z) + 0.017)
	var center: Vector3 = player.pos + Vector3(offset.x, 0.0, offset.z)
	var heel := _sole_hit(player, center, front * back)
	var toe := _sole_hit(player, center, front * tip)
	# The leading boot starts clearing a riser before its tip crosses it.
	if player.speed > 0.4 and player.speed < 6.5 and toe.y > 0.985:
		var look := _sole_hit(player, center, front * tip + Vector3(player.vel.x, 0.0, player.vel.z).limit_length(2.4) * 0.057)
		if look.y > 0.985 and look.w - toe.w > 0.055:
			toe.w = lerpf(toe.w, look.w, 0.68)
	return boot_plane(heel, toe)


func _sole_hit(player, center: Vector3, offset: Vector3) -> Vector4:
	var at := center + offset
	var hit: Dictionary = player.ray(at + Vector3.UP * 0.49, at - Vector3.UP * 0.60)
	if hit.is_empty():
		return NO_FLOOR
	var n: Vector3 = hit.normal
	if n.y < 0.60:
		return NO_FLOOR
	var delta := (hit.position as Vector3).y - center.y + offset.dot(n) / n.y
	return Vector4(n.x, n.y, n.z, clampf(delta, -0.32, 0.39))


func _ground_pose(sk: Skeleton3D) -> void:
	if support < 0.001 or reach.FR != null or reach.FL != null:
		return
	if sole_l.is_equal_approx(FLAT) and sole_r.is_equal_approx(FLAT) and _edge == Vector4.ZERO and (not motion or (motion.speed < 0.1 and motion._arrive == 0.0)):
		return
	var left := sk.get_bone_global_pose(_b.footL)
	var right := sk.get_bone_global_pose(_b.footR)
	var up := sk.global_basis.inverse() * Vector3.UP
	var plant := 0.0
	if _treads and motion:
		plant = 1.0 - smoothstep(3.9, 6.6, motion.speed)
	var diff := left.origin.y - right.origin.y
	var low := _foot_goal(sk, left, _b.footL, sole_l, plant * (1.0 - smoothstep(-0.02, 0.08, diff)))
	var high := _foot_goal(sk, right, _b.footR, sole_r, plant * smoothstep(-0.08, 0.02, diff))
	# Let the pelvis follow the lower contact on descent. Keep both
	# ankle targets in world space while the knees absorb the difference.
	var dip := clampf(minf(low.w, high.w) * 0.82, -0.16, 0.0)
	var bend := minf(0.026, absf(low.w - high.w) * 0.14)
	if dip - bend < -0.0001:
		var hip := sk.get_bone_global_pose(_b.hips)
		hip.origin += up * (dip - bend)
		sk.set_bone_global_pose(_b.hips, hip)
	_plant(sk, left, _b.thighL, _b.kneeL, _b.footL, low, up, 1.0)
	_plant(sk, right, _b.thighR, _b.kneeR, _b.footR, high, up, -1.0)


## Ray heights were measured during physics. Project the animated boot
## onto the same plane after interpolation, bank and the step transfer.
func _foot_goal(sk: Skeleton3D, ankle: Transform3D, foot: int, sample: Vector4, plant: float) -> Vector4:
	var at := sk.global_transform * ankle
	var floor_y := _datum + sample.w
	if _edge != Vector4.ZERO:
		var across := Vector3(_edge.x, 0, _edge.z)
		var d := at.origin.dot(across) - _edge.w
		var forward := at.basis.z.dot(across)
		var reach := d + minf(forward * 0.15, -forward * 0.055)
		if absf(reach) < 0.32 and absf(_edge.y - _datum) < 0.36:
			var edge_y := lerpf(_edge.y, _bottom, smoothstep(0.035, 0.135, reach))
			floor_y = maxf(floor_y, edge_y) if motion and motion.gait_weight > 0.0 else edge_y
	# A foot pinned to the current tread can lag the sampled animation
	# by a full step. Do not send it through that tread on the way down.
	if _center_y > floor_y + 0.05 and sample.y > 0.98:
		var delta := (at.origin - sk.global_position).slide(Vector3.UP)
		var rear := delta - at.basis.z * 0.055
		var front := delta + at.basis.z * 0.135
		var overlap := minf(delta.length(), minf(rear.slide(Vector3.UP).length(), front.slide(Vector3.UP).length()))
		floor_y = lerpf(_center_y, floor_y, smoothstep(0.225, 0.346, overlap))
	var h := clampf(sk.get_bone_global_rest(foot).origin.y, 0.108, 0.139)
	if motion and motion.steps:
		h = motion.steps.boot
	var lift := ankle.origin.y - h
	var contact := maxf(plant, 1.0 - smoothstep(0.025, 0.136, lift)) * support
	var n := Vector3(sample.x, sample.y, sample.z).normalized()
	var heel := at.basis * Vector3(0, -h + 0.006, -0.048)
	var tip := at.basis * Vector3(0, -0.092, 0.135)
	var clearance := -minf(heel.dot(n), tip.dot(n)) / maxf(0.60, n.y)
	var sole := lerpf(clearance, h, contact)
	var bias := clampf(floor_y - sk.global_position.y, -0.34, 0.41)
	var base := bias + sole + sk.global_position.y - at.origin.y
	var dy := maxf(lerpf(bias * contact, base, plant), base)
	if motion and motion.gait_weight > 0.0 and not _treads:
		# Preserve the ankle roll during heel contact and toe-off. A
		# rising plane still has priority over the swing curve.
		var step = motion.steps
		var fore_foot := at.basis * Vector3(0, -step.boot, step.front)
		var heel_edge := at.basis * Vector3(0, -step.boot, -0.046)
		var foot_y := -minf(heel_edge.dot(n), fore_foot.dot(n)) / maxf(0.60, n.y)
		var minimum := floor_y + foot_y - at.origin.y
		var offset := maxf(bias * contact, minimum)
		dy = lerpf(dy, offset, motion.gait_weight)
	if _treads:
		# A folded trailing boot can sweep a second riser with the toe
		# pointing down. Add swing clearance and release it before contact.
		var folded := smoothstep(0.38, 0.84, -at.basis.z.y)
		dy += 0.044 * folded * smoothstep(0.06, 0.17, lift)
		# Leave a seam allowance over the lip while the contact normal
		# blends to the top of the next stair.
		if motion and motion.steps:
			dy += 0.006 * contact
	if motion and motion.ride.landing > 0.0:
		dy *= motion._arrive
	return Vector4(n.x * contact, n.y * contact, n.z * contact, clampf(dy, -0.28, 0.43))


func _plant(sk: Skeleton3D, ankle: Transform3D, thigh: int, knee: int, foot: int, goal: Vector4, up: Vector3, side: float) -> void:
	var target := ankle.origin + up * goal.w
	if target.distance_squared_to(_gpos(sk, foot)) > 0.000001:
		var dir := Basis(Vector3.UP, motion.travel if motion else 0.0) * Vector3(0.05 * side, 0, 1)
		_leg_two_bone(sk, thigh, knee, foot, target, dir, 0.55, 0.17, 0.18 if _treads else -0.05)
	var n := Vector3(goal.x, goal.y, goal.z)
	var posed := sk.get_bone_global_pose(foot)
	posed.basis = ankle.basis
	if n.length_squared() > 0.0001:
		var axis := sk.global_basis.inverse() * n.normalized()
		var shoe := ankle.basis.y.normalized()
		if motion and motion.gait_weight > 0.0 and not _treads:
			shoe = shoe.slerp(up.normalized(), motion.gait_weight)
		var angle := _from_to(shoe, axis.normalized())
		posed.basis = Basis(Quaternion.IDENTITY.slerp(angle, minf(1.0, n.length()))) * ankle.basis
	sk.set_bone_global_pose(foot, posed)


var _eye_l := -1
var _eye_r := -1


## Eye bones are optional. Apply small absolute offsets independent of the
## wardrobe's demeanor strength and of the current facial expression.
func eye_offset(sk: Skeleton3D, degrees: Vector2, near := 0.0) -> void:
	var q := Quaternion.from_euler(Vector3(deg_to_rad(degrees.x), deg_to_rad(degrees.y - near), 0.0))
	if _eye_l >= 0:
		sk.set_bone_pose_rotation(_eye_l, sk.get_bone_rest(_eye_l).basis.get_rotation_quaternion() * q)
	if _eye_r >= 0:
		if near > 0.0001:
			q = Quaternion.from_euler(Vector3(deg_to_rad(degrees.x), deg_to_rad(degrees.y + near), 0.0))
		sk.set_bone_pose_rotation(_eye_r, sk.get_bone_rest(_eye_r).basis.get_rotation_quaternion() * q)


func _resolve() -> void:
	bind_rig(get_skeleton())


## The traffic baker resolves these joints without installing a live modifier.
func bind_rig(sk: Skeleton3D) -> void:
	if sk == null:
		return
	_eye_l = sk.find_bone("J_Adj_L_FaceEye")
	_eye_r = sk.find_bone("J_Adj_R_FaceEye")
	for k in BONES:
		_b[k] = sk.find_bone(BONES[k])
	_ok = _b.hips >= 0 and _b.thighL >= 0 and _b.armL >= 0
	if not _ok:
		return
	_rh = sk.get_bone_global_rest(_b.hips)
	_rh_inv = _rh.affine_inverse()
	_hp = _rh.origin
	_rs = sk.get_bone_global_rest(_b.spine) if _b.spine >= 0 else _rh
	_rc = sk.get_bone_global_rest(_b.chest) if _b.chest >= 0 else _rs
	_ys = _rs.origin.y - _hp.y if _b.spine >= 0 else 9.0
	_yc = _rc.origin.y - _hp.y if _b.chest >= 0 else 9.0
	_hbR = _hand_bones(sk, "R")
	_hbL = _hand_bones(sk, "L")
	_hand_len = 0.0
	for f in 5:                                                  # wrist to the furthest fingertip, at rest
		var b2 := _hbR[5 + 3 * f]
		var b3 := _hbR[6 + 3 * f]
		if _hbR[0] >= 0 and b2 >= 0 and b3 >= 0:
			var p2 := sk.get_bone_global_rest(b2).origin
			var p3 := sk.get_bone_global_rest(b3).origin
			_hand_len = maxf(_hand_len, (p3 + (p3 - p2) * TIP).distance_to(sk.get_bone_global_rest(_hbR[0]).origin))


func _process_modification_with_delta(dt: float) -> void:
	if not _ok:
		_resolve()
		if not _ok:
			return
	var sk := get_skeleton()
	_t += dt
	if climbing:
		climbing.apply(sk, _b)
		return
	var hands := stand > 0.01 and not body_env.is_empty() and _near(sk)
	if style == "girl":
		_girl(sk, dt)
		if motion:
			motion.body(self, sk)
		if cast_idle > 0.001 and not _holding(0) and not _holding(1):
			_dialogue_stance(sk, cast_idle * stand)
		_listening_spine(sk)
		_ground_pose(sk)
		if motion:
			motion.hands(self, sk)
	elif cast_idle > 0.001 and not _holding(0) and not _holding(1):
		_dialogue_stance(sk, cast_idle * stand)
	if stage_wand and stage_wand.duelling and absf(stage_wand.cross_step) > 0.001:
		# A brief cross-step turns the lower body into the step without
		# twisting the guard or changing the world direction of a shot.
		var turn: float = stage_wand.cross_step
		_rot_global(sk, _b.hips, Quaternion(Vector3.UP, turn))
		_rot_global(sk, _b.spine, Quaternion(Vector3.UP, -turn * 0.65))
		_rot_global(sk, _b.chest, Quaternion(Vector3.UP, -turn * 0.35))
	if passenger and passenger.brace > 0.001:
		passenger.posture(self,sk)
		passenger.apply(self,sk)
	if not motion and _holding(0) and _held[0].name == &"wand" and reach.R == null:
		if stage_wand and stage_wand.raise_time >= 0.0:
			stage_wand.raise_pose(self, sk)
		elif stage_wand and stage_wand.duelling:
			stage_wand.duel_pose(self, sk)
		grasp_right(sk,stage_wand.grip if stage_wand else 1.0)
	if partner_lean != Vector3.ZERO:
		_partner_lean(sk)
	if doze > 0.0:
		var nod := doze*(0.95+0.05*sin(_t*1.72))
		_rot(sk, _b.chest, 6.0*nod,0.0,-2.5*nod)
		_rot(sk, _b.neck, 5.0*nod,0.0,-4.0*nod)
		_rot(sk, _b.head, 7.0*nod,4.0*nod,-7.0*nod)
	else:
		_look_at_speaker(sk, dt)
	if kneel_close:
		# The kneeling clip looks down at a repair on the ground.
		# Raise the brim when addressing a seated companion.
		_rot(sk,_b.neck,-14.0,5.0,0)
		_rot(sk,_b.head,-19.0,5.0,5.0)
	_gesture_hands(sk, dt)
	if hands:
		_rw = clampf(maxf(_clasp_on, clasped), 0.0, 1.0) if body_rest.size() == body_env.size() else 0.0
		# Relax the swing allowance at a standstill. Do not lose the
		# underlying cloth shape or the satchel in the rest profile.
		if body_rest.size() == body_env.size():
			_rw = maxf(_rw, 0.86 * maxf(motion.carry, motion.relaxed) if motion else cast_idle)
		var rr = reach.R
		var rl = reach.L
		_rest_blend = maxf(motion.carry, motion.relaxed) if motion else 0.0
		var mix := _conversation.dot(Vector4.ONE)
		if mix > 0.001 and rr == null and rl == null and not _holding(0) and not _holding(1):
			var k := minf(1.0, mix) * stand
			var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
			if cam:
				k *= 1.0 - smoothstep(HANDS_NEAR - 3.0, HANDS_NEAR, cam.global_position.distance_to(sk.global_position))
			if body_rest.size() == body_env.size():
				_rw = maxf(_rw, k)
				_rest_blend = maxf(_rest_blend, k)
			_dialogue_arm(sk, true, k, clasped / mix, _conversation.z / mix)
			_dialogue_arm(sk, false, k, clasped / mix, _conversation.w / mix)
		_torso(sk)
		if rr == null or rr.w < 0.01:
			_hand_off(sk, true, stand)
		if rl == null or rl.w < 0.01:
			_hand_off(sk, false, stand)
			if rr == null or rr.w < 0.01:                     # the left sleeve may have come to the right hand
				_settle(sk, true, stand, true)
		if _apart(sk, stand):                                    # parted: each hand's fingers off the body again
			var moved := _settle(sk, true, stand)
			moved = _settle(sk, false, stand) or moved
			if moved and (_clasp_on > 0.5 or clasped > 0.5 or (motion and clasped > 0.001)):     # together: kept apart once more (the right hand
				_apart(sk, stand)                                # out from her, so off the body still)
	if hat.x > 0.0 and _b.head >= 0:
		if greeting and reach.R == null and not _holding(0):
			_wave_past_hat(sk)
		elif style == "girl":
			_hand_off_brim(sk, _b.armR, _b.foreR, _b.handR)
		if style == "girl":
			_hand_off_brim(sk, _b.armL, _b.foreL, _b.handL)
	if fingers_top < 1.0 and _b.head >= 0 and _near(sk):
		if reach.R == null and not _holding(0):
			_hand_off_eyes(sk, _b.armR, _b.foreR, _b.handR, _hbR)
		if reach.L == null and not _holding(1):
			_hand_off_eyes(sk, _b.armL, _b.foreL, _b.handL, _hbL)
	if seated_grass > 0.001:
		# One leg is drawn up, the other rests on the back of the heel.
		_meadow_foot(sk, _b.thighR, _b.kneeR, _b.footR, 0.059)
		_meadow_foot(sk, _b.thighL, _b.kneeL, _b.footL, 0.076)
	if seated_lap > 0.001 and _near(sk):
		_on_lap(sk, true)
		_on_lap(sk, false)
	var inv := sk.global_transform.affine_inverse()
	if not lapel.is_empty() and lapel.w > 0.001 and reach.R == null and not _holding(0):
		# The idle hip shift and listening spine have now moved
		# the pin. Use this same frame of skinning for both sides
		# of the contact, regardless of stance or story tick order.
		var at: Vector3 = sk.get_bone_global_pose(lapel.joint) * (lapel.socket as Vector3)
		lapel.centre = sk.global_transform * at
		lapel.target = sk.global_transform * (at + (lapel.offset as Vector3))
		_service(sk, true, lapel, inv)
	for side in ["R", "L"]:
		var r = reach[side]
		if r != null and r.w > 0.01:
			var hand: int = _b["hand" + side]
			if r.has("palm"):
				if r.has("joint"):
					# Something carried against the ribs: hand and thing move with this frame's body.
					var rib := sk.get_bone_global_pose(r.joint).orthonormalized()
					r.target = sk.global_transform * (rib * (r.socket as Vector3))
					r.palm = rib.basis * (r.hold as Basis)
				_service(sk, side == "R", r, inv)
				continue
			if r.has("crossbar"):
				_crossbar(sk, side == "R", inv * (r.target as Vector3), r.w)
				continue
			# A carried upright prop is attached to a living hand. Its
			# axis and grip point are supplied in the actor's rest frame.
			if side == "R" and r.has("shaft"):
				arm_toward(sk, _b.armR, _b.foreR, hand, r.wrist, Vector3(-0.4, -1.0, -0.6), r.w)
				align_grip(sk, hand, r.shaft, Vector3(0.0, 0.0, 1.0), r.w)
				grasp_right(sk, r.w)
				continue
			var T: Vector3 = _gpos(sk, hand).lerp(inv * (r.target as Vector3), clampf(r.w, 0.0, 1.0))
			_two_bone(sk, _b["arm" + side], _b["fore" + side], hand, T)
	for side in ["R", "L"]:
		var r = reach["F" + side]
		if r != null and r.w > 0.01:
			var foot: int = _b["foot" + side]
			var T: Vector3 = _gpos(sk, foot).lerp(inv * (r.target as Vector3), clampf(r.w, 0.0, 1.0))
			if r.has("plant") and foot >= 0:
				# Keep the sole level as the leg reaches sideways.
				var flat := sk.get_bone_global_pose(foot).basis
				_leg_two_bone(sk, _b["thigh" + side], _b["knee" + side], foot, T, Vector3.BACK, r.w)
				var ankle := sk.get_bone_global_pose(foot)
				ankle.basis = flat
				sk.set_bone_global_pose(foot, ankle)
			else:
				_leg_two_bone(sk, _b["thigh" + side], _b["knee" + side], foot, T, Vector3.BACK)
	wind_step.apply(self, sk)
	if panels:
		panels.apply(sk, motion.ride.brace if motion else (passenger.brace if passenger else 0.0), 1.0 - smoothstep(0.4, 1.8, motion.speed) if motion else 1.0)


## A light prop on a table. Roll the wrist before touching down and
## flex the fingers around a handle only on contact. Reach coordinates
## are supplied in world space so the same gesture fits both benches.
func _service(sk: Skeleton3D, right: bool, action: Dictionary, inv: Transform3D) -> void:
	var arm: int = _b.armR if right else _b.armL
	var fore: int = _b.foreR if right else _b.foreL
	var hand: int = _b.handR if right else _b.handL
	if mini(arm, mini(fore, hand)) < 0:
		return
	var side := -1.0 if right else 1.0
	var w: float = action.w
	var target: Basis = action.palm
	var wrist: Vector3 = inv * (action.target as Vector3) - target * (action.grip as Vector3)
	# arm_toward blends the wrist by w. Together these terms give
	# 4w(1-w), an arc round the satchel with zero error at both ends.
	if action.has("arc"):
		wrist += (action.arc as Vector3) * (4.0 * (1.0 - w))
	var pole: Vector3 = action.get("pole", Vector3(0.65 * side, -1.0, -0.75))
	arm_toward(sk, arm, fore, hand, wrist, pole, w)
	var pose := sk.get_bone_global_pose(hand)
	pose.basis = pose.basis.orthonormalized().slerp(target, w)
	sk.set_bone_global_pose(hand, pose)
	var grip: float = action.curl
	relax_hand(sk, right, w, 0.74, grip)
	if grip > 0.0:
		# The forefinger hooks the ceramic ear, with a shallower
		# curl in the other fingers supporting it from below.
		if _fingers.is_empty():
			_fit_grip(sk)
		var joints := _hbR if right else _hbL
		for i in 15:
			var joint := int(joints[i + 4])
			if joint < 0:
				continue
			var q: Quaternion = _fingers[i]
			if not right:
				q = Quaternion(q.x, -q.y, -q.z, q.w)
			var k := w * grip * (1.0 if i < 6 else 0.82)
			sk.set_bone_pose_rotation(joint, sk.get_bone_pose_rotation(joint).slerp(q, k))


## Both hands over a low horizontal handle. Inside elbows and a level
## knuckle line keep the wrists from rolling with the underlying idle.
func _crossbar(sk: Skeleton3D, right: bool, wrist: Vector3, weight: float) -> void:
	var arm: int = _b.armR if right else _b.armL
	var fore: int = _b.foreR if right else _b.foreL
	var hand: int = _b.handR if right else _b.handL
	if mini(arm, mini(fore, hand)) < 0:
		return
	var s := -1.0 if right else 1.0
	arm_toward(sk, arm, fore, hand, wrist, Vector3(0.54 * s, -0.91, -0.83), weight)
	var grip := sk.get_bone_global_pose(hand)
	var x := Vector3(-0.02 * s, -0.075, 1.0).normalized() * s
	var y := Vector3(0.16 * s, 1, 0).slide(x).normalized()
	grip.basis = grip.basis.orthonormalized().slerp(Basis(x, y, x.cross(y)), weight)
	sk.set_bone_global_pose(hand, grip)
	relax_hand(sk, right, weight, 2.45, 1.0)


## Near enough the camera for hands on the body to show (none: always).
func _near(sk: Skeleton3D) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam == null or cam.global_position.distance_squared_to(sk.global_position) < HANDS_NEAR * HANDS_NEAR


# ---- demeanor -------------------------------------------------------------------------------------------------------

## Procedural upper-body support for a scene partner. Radians of
## forward weight, shoulder roll and nod. Zero outside the interaction.
var partner_lean := Vector3.ZERO


func _partner_lean(sk: Skeleton3D) -> void:
	if partner_lean.x > 0.22 and _b.hips >= 0 and mini(_b.footL, _b.footR) >= 0:
		var hip := sk.get_bone_global_pose(_b.hips)
		var step := Vector3(0, -0.011, 0.075) * smoothstep(0.22, 0.42, partner_lean.x)
		var l := sk.get_bone_global_pose(_b.footL)
		var r := sk.get_bone_global_pose(_b.footR)
		hip.origin += step
		sk.set_bone_global_pose(_b.hips, hip)
		_dialogue_foot(sk, _b.thighL, _b.kneeL, _b.footL, l, Vector3.ZERO, 1.0)
		_dialogue_foot(sk, _b.thighR, _b.kneeR, _b.footR, r, Vector3.ZERO, 1.0)
	for id in [_b.spine, _b.chest, _b.neck]:
		if id < 0:
			continue
		var m := sk.get_bone_global_pose(id)
		var k := 0.39 if id == _b.spine else 0.61
		var f := partner_lean.z if id == _b.neck else partner_lean.x * k
		var r := 0.0 if id == _b.neck else partner_lean.y * k
		m.basis = Basis(Vector3.RIGHT, f) * Basis(Vector3.BACK, r) * m.basis
		sk.set_bone_global_pose(id, m)


func _rot(sk: Skeleton3D, b: int, x: float, y: float, z: float) -> void:
	if b < 0 or (absf(x) + absf(y) + absf(z)) < 0.01:
		return
	var q := Quaternion.from_euler(Vector3(deg_to_rad(x), deg_to_rad(y), deg_to_rad(z)) * strength)
	sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * q)


func _girl(sk: Skeleton3D, dt: float) -> void:
	var wi: float = w.idle
	var wk: float = w.walk
	var wr: float = w.run
	var wa: float = w.air
	var wl: float = w.land
	# idle weight shift: every 5-9 s onto the other leg
	_stance_t -= dt
	if _stance_t <= 0.0:
		_stance_to = -_stance_to
		_stance_t = 5.0 + fmod(_t * 7.31, 4.0)
	_stance = lerpf(_stance, _stance_to, 1.0 - exp(-2.2 * dt))
	var st := _stance
	# swing side while moving: the higher foot (model space) is the one in the air
	var fl := _gpos(sk, _b.footL)
	var fr := _gpos(sk, _b.footR)
	var swing := clampf((fl.y - fr.y) / 0.09, -1.0, 1.0)      # +1 left foot up
	var fwd := clampf((fl.z - fr.z) / 0.35, -1.0, 1.0)        # +1 left foot ahead
	var mv := clampf(wk + wr, 0.0, 1.0)

	# pelvis: idle hip out over the weight leg (roll toward the free side down); moving: drops on the swinging side
	var roll := wi * (1.45 if motion else 5.0) * st - mv * swing * (2.1 * wk + 1.55 * wr)
	var yaw := mv * fwd * (5.0 * wk + 3.0 * wr)                # the swinging leg's hip leads
	_rot(sk, _b.hips, 0.0, yaw, roll)
	# keep the chest level and facing ahead (the sway stays in the hips), shoulders square
	_rot(sk, _b.spine, 0.0, -yaw * 0.6, -roll * 0.6)
	_rot(sk, _b.chest, -2.0 * wr, -yaw * 0.4, -roll * 0.5)
	# head: a small tilt that drifts while she stands, chin a touch down when moving
	_tilt_t += dt * 0.23
	var tilt := wi * (0.65 + 0.91 * sin(_tilt_t)) * -st
	_rot(sk, _b.neck, 2.1 * mv - 1.0 * wi, 0.0, tilt * 0.4)
	_rot(sk, _b.head, 1.0 * mv - 1.25 * wi, 0.0, tilt * 0.6 + roll * 0.15)

	for s: float in [1.0, -1.0]:
		var L := s > 0.0
		var thigh: int = _b.thighL if L else _b.thighR
		var knee: int = _b.kneeL if L else _b.kneeR
		var foot: int = _b.footL if L else _b.footR
		var arm: int = _b.armL if L else _b.armR
		var fore: int = _b.foreL if L else _b.foreR
		var hand: int = _b.handL if L else _b.handR
		var shoulder: int = _b.shoulderL if L else _b.shoulderR
		# shoulders drawn a little forward and up while she stands or walks (a small, shy carriage)
		_rot(sk, shoulder, 0.0, -s * (4.0 * wi + 2.5 * wk), s * (3.0 * wi + 1.5 * wk))
		var free := clampf(-st * s, 0.0, 1.0)                    # this leg is the idle free leg
		var flex: float = clampf(((fl if L else fr).y - minf(fl.y, fr.y)) / 0.12, 0.0, 1.0)   # foot lifted
		# Reserve a small inward turn for a relaxed stance. In running
		# the knee follows the second toe, without kicking the shin out.
		var add := -s * (1.4 * wi - 0.35 * wk - 0.52 * wr + 2.4 * wa - 0.62 * wl)
		var inrot := -s * (2.1 * wi * (0.5 + free) - 0.72 * wk - 1.2 * wr + 2.0 * wa - 1.34 * wl)
		_rot(sk, thigh, -6.0 * wi * free - 4.0 * wa, inrot, add)
		# Fold the trailing shin without flaring the ankle.
		_rot(sk, knee, 12.0 * wi * free + 4.0 * wr * flex + 22.0 * wa, 0.0, s * 3.0 * wa)
		# toes in
		_rot(sk, foot, 0.0, -s * (2.5 * wi - 1.1 * wk), 0.0)
		# arms: close to the body, elbows soft; running, forearms loose and out; in the air out a little
		_rot(sk, arm, 0.0, 0.0, s * (-4.0 * wk - 6.0 * wr + 10.0 * wa))
		_rot(sk, fore, 0.0, -s * (8.0 * wk + 4.0 * wr + 6.0 * wa), 0.0)
		_rot(sk, fore, s * 10.0 * wr, 0.0, 0.0)
		_rot(sk, hand, 0.0, 0.0, s * (6.0 * wk + 8.0 * wr + 6.0 * wi))
	# Reserve clasping for empty hands, even on rigs without a motion layer.
	_clasp_on = 0.0
	if not motion and not _holding(0) and not _holding(1) and clasp * wi > 0.01 and stand > 0.01 and not body_env.is_empty():
		_torso(sk)
		_clasp(sk, clasp * wi)


## Empty-handed idle. Stack the wrists just beyond the resting garment.
func _clasp(sk: Skeleton3D, k: float) -> void:
	var hr := _hbR[0]
	var hl := _hbL[0]
	if hr < 0 or hl < 0:
		return
	var shr := _th * _gpos(sk, _b.armR)                          # the shoulders in the rest frame round the hips
	var shl := _th * _gpos(sk, _b.armL)
	var lr := (_gpos(sk, _b.armR).distance_to(_gpos(sk, _b.foreR)) + _gpos(sk, _b.foreR).distance_to(_gpos(sk, hr))) * CLASP_ARM
	var ll := (_gpos(sk, _b.armL).distance_to(_gpos(sk, _b.foreL)) + _gpos(sk, _b.foreL).distance_to(_gpos(sk, hl))) * CLASP_ARM
	var y := CLASP_Y
	var z := 0.0
	var zr := 0.0
	for it in 8:                                                 # as low as both arms reach, the left just off the
		z = maxf(_env_at(0.0, y), maxf(_env_at(CLASP_X, y), _env_at(-CLASP_X, y))) + PALM_CLEAR   # resting cloth
		var h := lr * lr - Vector2(-CLASP_X - shr.x, y + CLASP_UP - shr.y).length_squared()
		zr = shr.z + sqrt(maxf(h, 0.0))                          # the right as far out as its arm reaches there
		var dl := Vector3(CLASP_X, y, z) - shl
		if h > 0.0 and zr >= z + CLASP_STACK and dl.length_squared() <= ll * ll:
			break
		y += ENV_DY * 0.25
	_clasp_on = k
	_two_bone(sk, _b.armR, _b.foreR, hr, _gpos(sk, hr).lerp(_ph * (_rh_inv * (Vector3(-CLASP_X, y + CLASP_UP, zr) + _hp)), k))
	_clasp_w = _gpos(sk, hr)
	_two_bone(sk, _b.armL, _b.foreL, hl, _gpos(sk, hl).lerp(_ph * (_rh_inv * (Vector3(CLASP_X, y, z) + _hp)), k))


## The resting envelope's radius in front of her at (x, y) of the rest frame round the hips (0 outside the bands).
func _env_at(x: float, y: float) -> float:
	var i := env_index(Vector3(x, y, 0.15))
	if i < 0:
		return 0.0
	return body_rest[i] if body_rest.size() == body_env.size() else body_env[i]


## Cast feet stay planted across upper-body gesture changes.
var cast_idle := 0.0
## Listening, shy, speaking A and B. Keeping the four weights together lets a
## speaker change hands without passing through the source clip's two raised fists.
var attention := Vector3.INF
var eyes_only := false
var _gaze := Vector2.ZERO
var _conversation := Vector4.ZERO
var _eyes := Vector2.ZERO
var _convergence := 0.0
var _fingers: Array[Quaternion] = []
var _loose: Array[Quaternion] = []
# Thumb pad lies beside the index, with a shallower arch than a wand grip.
static var _thumb_rest := [Quaternion.from_euler(Vector3(0.1, 0.46, -0.085)),
	Quaternion.from_euler(Vector3(0.09, 0.205, -0.13)), Quaternion.from_euler(Vector3(0.03, 0.15, -0.085))]
const RELAXED := [Vector3(13, 18, 8), Vector3(18, 22, 12), Vector3(22, 28, 14), Vector3(29, 31, 17)]
const TOGETHER := [0.100, 0.012, -0.072, -0.150]      # rad: index to little finger turned side to side until they lie together
var speaking := false
var _line := false
var _accent_age := 1.0
var _listen_age := 1.0
var _turn_age := 1.0
var _thought_age := 1.0
var emphasis := 0.0


func thought() -> void:
	if _line and speaking:
		_thought_age = 0.0


func attend(target: Vector3, speaker: bool, glance := false) -> void:
	eyes_only = glance
	_thought_age = 1.0
	var change := not attention.is_finite() or not target.is_finite() or attention.distance_squared_to(target) > 0.12
	if change:
		_turn_age = 0.0
	if speaker:
		_listen_age = 1.0
	elif change or speaking:
		_listen_age = 0.0
	attention = target
	speaking = speaker
	_line = true
	_accent_age = 1.0
	emphasis = 0.0


func end_line() -> void:
	eyes_only = false
	attention = Vector3.INF
	_thought_age = 1.0
	_line = false
	# Even a skip on the handover frame must allow the gaze to ease out.
	_turn_age = 1.0
	speaking = false
	_accent_age = 1.0
	_listen_age = 1.0
	emphasis = 0.0


func accent() -> void:
	if _line and speaking:
		_accent_age = 0.0


## Let the eyes acquire the speaker, then the head. Only after that
## should a standing listener follow with the shoulders and feet.
func follow_yaw(yaw: float, desired: float, dt: float) -> float:
	# A target carried in the actor's own hand turns with the body.
	# Following it with the feet as well would create a feedback loop.
	if eyes_only:
		return yaw
	var rate := smoothstep(0.125, 0.24, _turn_age)
	var delta := angle_difference(yaw, desired)
	return yaw + clampf(delta * (1.0 - exp(-7.3 * dt)), -4.7 * dt, 4.7 * dt) * rate


## Once the speaker has been found, glance between their two eyes and
## briefly at their mouth. Each fixation has a hold, never a looping
## pendulum, and both the eye separation and distance are in metres.
static func fixation(age: float, distance: float, listening: bool) -> Vector2:
	var span := minf(1.24, rad_to_deg(atan2(0.031, maxf(0.25, distance))))
	var first := smoothstep(0.55, 0.605, age) * (1.0 - smoothstep(1.19, 1.245, age))
	var reply := smoothstep(1.69, 1.76, age) * (1.0 - smoothstep(2.08, 2.154, age))
	if listening:
		return Vector2(reply * 1.8, first - reply * 0.23) * span
	return Vector2(0.0, -first * 0.66 + reply * 0.47) * span


func _look_at_speaker(sk: Skeleton3D, dt: float) -> void:
	if not attention.is_finite() and _gaze.length_squared() + _eyes.length_squared() < 0.0001 and _convergence < 0.001:
		return
	var aim := Vector2.ZERO
	var distance := INF
	var near := 0.0
	if attention.is_finite() and _b.head >= 0:
		var centre := sk.get_bone_global_pose(_b.head).origin
		if _eye_l >= 0 and _eye_r >= 0:
			centre = (sk.get_bone_global_pose(_eye_l).origin + sk.get_bone_global_pose(_eye_r).origin) * 0.5
		var eye := sk.global_transform * centre
		var d := sk.global_basis.orthonormalized().transposed() * (attention - eye)
		distance = d.length()
		near = minf(1.1, rad_to_deg(atan2(0.0195, distance))) * smoothstep(0.0, 0.1, _turn_age)
		aim.x = clampf(-rad_to_deg(atan2(d.y, maxf(0.1, Vector2(d.x, d.z).length()))), -14.0, 13.0)
		aim.y = clampf(rad_to_deg(atan2(d.x, d.z)), -40.0, 40.0)
	var lead := smoothstep(0.031, 0.098, _turn_age)
	var head := Vector2(aim.x * 0.73, aim.y * 0.79)
	# When conversation ends let the eyes settle independently. There
	# is no new fixed target to counter-rotate toward as the head returns.
	var rate := 12.4 if attention.is_finite() else 16.0
	_gaze = _gaze.lerp(head, (1.0 - exp(-rate * dt)) * lead)
	var residual := aim - _gaze if attention.is_finite() else Vector2.ZERO
	if distance < 8.0 and _thought_age >= 0.4:
		residual += fixation(_turn_age if speaking else _listen_age, distance, not speaking)
	if _thought_age < 0.4:
		# A brief glance down during a clause break. Keep the head still.
		var glance := smoothstep(0.0, 0.075, _thought_age) * (1.0 - smoothstep(0.18, 0.4, _thought_age))
		residual += Vector2(2.4, -signf(aim.y) * 1.1) * glance
	_eyes = _eyes.lerp(residual.clamp(Vector2(-4, -10), Vector2(4, 10)), 1.0 - exp(-39.0 * dt))
	_convergence = lerpf(_convergence, near, 1.0 - exp(-27.0 * dt))
	eye_offset(sk, _eyes, _convergence)
	# A brief listening nod only on a handover. Preserve explicit head clips.
	var nod := 2.3 * smoothstep(0.25, 0.46, _listen_age) * (1.0 - smoothstep(0.46, 0.74, _listen_age))
	var pitch := (_gaze.x + nod - emphasis * 1.45) / maxf(strength, 0.01)
	var yaw := _gaze.y / maxf(strength, 0.01)
	_rot(sk, _b.neck, pitch * 0.38, yaw * 0.38, 0)
	_rot(sk, _b.head, pitch * 0.62, yaw * 0.62, 0)


func conversation(state: String, dt: float) -> void:
	if _line:
		_thought_age += dt
		_turn_age += dt
		_accent_age += dt
		_listen_age += dt
		emphasis = smoothstep(0.0, 0.16, _accent_age) * (1.0 - smoothstep(0.21, 0.51, _accent_age))
	var target := Vector4.ZERO
	match state:
		"listen": target.x = 1.0
		"shy": target.y = 1.0
		"talk": target.z = 1.0
		"talk_b": target.w = 1.0
	if _line and state in ["talk", "talk_b"]:
		target = Vector4(1, 0, 0, 0).lerp(target, emphasis)
	if target == Vector4.ZERO and _conversation == target:
		return
	if climbing or reach.R != null or reach.L != null or _holding(0) or _holding(1):
		_conversation = Vector4.ZERO
	else:
		_conversation = _conversation.lerp(target, 1.0 - exp(-18.0 * dt))
		if _conversation.distance_squared_to(target) < 0.00001:
			_conversation = target
	clasped = _conversation.y


## The shaft follows local +Z, the knuckles point along -X. Solving both
## directions prevents a roll about the wand as the forearm changes pitch.
func align_grip(sk: Skeleton3D, bone: int, axis: Vector3, knuckles: Vector3, amount: float) -> void:
	var pose := sk.get_bone_global_pose(bone)
	var z := axis.normalized()
	var x := -knuckles.slide(z)
	if x.length_squared() < 0.00001:
		return
	x = x.normalized()
	pose.basis = pose.basis.orthonormalized().slerp(Basis(x, z.cross(x), z), amount)
	sk.set_bone_global_pose(bone, pose)


## Fitted to the four supplied right hands. The shaft passes between palm
## and middle phalanges. Index and thumb oppose, the little finger sits lower.
const CLOSURE := [Vector3(50, 82, 42), Vector3(59, 84, 47), Vector3(56, 84, 49), Vector3(49, 85, 51)]


func _fit_grip(sk: Skeleton3D) -> void:
	_fingers.resize(15)
	for i in 15:
		_fingers[i] = Quaternion.IDENTITY
	for f in 4:
		for j in 3:
			var i := 3 + f * 3 + j
			_fingers[i] = Quaternion(Vector3.BACK, deg_to_rad(CLOSURE[f][j]))
	# The thumb starts on the inside of the wrist. Fit its three links
	# in the rest hand frame, then store local rotations for reuse.
	var parent := Basis.IDENTITY
	for j in 3:
		var bone: int = _hbR[4 + j]
		var next: int = _hbR[5 + j] if j < 2 else bone
		var prev: int = bone if j < 2 else _hbR[5]
		if mini(bone, mini(next, prev)) < 0:
			break
		var ray := sk.get_bone_global_rest(next).origin - sk.get_bone_global_rest(prev).origin
		var aim: Vector3 = [Vector3(-35, -20, 19), Vector3(-14, -10, -20), Vector3(-12, 3, -13)][j]
		_fingers[j] = _from_to(ray, parent.inverse() * aim)
		parent *= Basis(_fingers[j])


func grasp_right(sk: Skeleton3D, grip: float, index_flex := 0.0) -> void:
	if _fingers.is_empty():
		_fit_grip(sk)
	for i in 15:
		var bone: int = _hbR[i + 4]
		if bone < 0:
			continue
		var q := _fingers[i]
		if i == 5:
			q *= Quaternion(Vector3.BACK, index_flex)
		sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(q, grip))


## An absolute finger pose shared with travel: adding curl to an already bent
## imported hand would close the fist and leave just its thumb pointing out.
func relax_hand(sk: Skeleton3D, right: bool, k: float, curl: float, tuck_thumb := 0.0) -> void:
	if k < 0.001:
		return
	if _loose.is_empty():
		for j in 3:
			_loose.append(Quaternion.from_euler(Vector3(0.10, 0.11, -0.18)))
		for f in 4:
			for j in 3:
				var fan: float = TOGETHER[f] if j == 0 else 0.0
				_loose.append(Quaternion.from_euler(Vector3(0.0, fan, -deg_to_rad(RELAXED[f][j]))))
	var hb := _hbR if right else _hbL
	for i in 15:
		var bone := hb[i + 4]
		if bone < 0:
			continue
		var q := _loose[i]
		if i < 3 and tuck_thumb > 0.0:
			if motion:
				q = q.slerp(_thumb_rest[i], tuck_thumb)
			elif i == 0:
				q = Quaternion.from_euler(Vector3(0.08, 0.31, -0.21))
		if right:
			q = Quaternion(q.x, -q.y, -q.z, q.w)
		if i >= 3:
			q = Quaternion.IDENTITY.slerp(q, curl)
		sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(q, k))


## Listening clips inherited a backward lean that looks like a recoil
## when the feet settle. Align the base of the neck above the pelvis,
## sharing the correction across the ribs. Preserve the authored gaze,
## head tilt and planted legs. Bows and seated scenes keep their arcs.
func _listening_spine(sk: Skeleton3D) -> void:
	var weight := minf(1.0, _conversation.dot(Vector4.ONE)) * stand * (1.0 - seated_lap)
	if weight < 0.001 or _b.chest < 0 or _b.neck < 0 or _b.spine < 0:
		return
	var hip := _gpos(sk, _b.hips)
	var neck := sk.get_bone_global_pose(_b.neck)
	var offset := neck.origin - hip
	if offset.y < 0.29:
		return
	# A speaking accent moves the head a little closer, then releases.
	var aim := 0.010 + 0.006 * _conversation.x + emphasis * 0.006 + 0.0025 * sin(1.72 * _t)
	var turn := clampf((aim - offset.z) / (offset.y - 0.113), 0.0, 0.24) * weight
	if turn < 0.0001:
		return
	var spine := sk.get_bone_global_pose(_b.spine)
	spine.basis = Basis(Vector3.RIGHT, turn * 0.37) * spine.basis
	sk.set_bone_global_pose(_b.spine, spine)
	var rib := sk.get_bone_global_pose(_b.chest)
	rib.basis = Basis(Vector3.RIGHT, turn * 0.63) * rib.basis
	sk.set_bone_global_pose(_b.chest, rib)
	neck.origin = _gpos(sk, _b.neck)
	neck.basis = Basis(Vector3.RIGHT, turn * 0.095) * neck.basis
	sk.set_bone_global_pose(_b.neck, neck)


## The shared idle puts one foot far forward, as if bracing for a hit.
## Bring the feet in only on a level, planted stance. Keep the ankle
## orientations and solve terrain contacts after this adjustment.
func _dialogue_stance(sk: Skeleton3D, k: float) -> void:
	if reach.FR != null or reach.FL != null or _b.footL < 0 or _b.footR < 0 \
			or _b.thighL < 0 or _b.thighR < 0 or _b.kneeL < 0 or _b.kneeR < 0:
		return
	var l := sk.get_bone_global_pose(_b.footL)
	var r := sk.get_bone_global_pose(_b.footR)
	var span := l.origin - r.origin
	if absf(span.y) > 0.045:
		return
	var width := Vector2(span.x, span.z).length()
	var weight := k * smoothstep(0.28, 0.42, width)
	if weight < 0.001:
		return
	var step := (Vector3(span.x, 0.0, span.z) - Vector3(0.21, 0.0, 0.085)) * (0.5 * weight)
	var hips := sk.get_bone_global_pose(_b.hips)
	hips.origin.y += 0.021 * weight
	sk.set_bone_global_pose(_b.hips, hips)
	_dialogue_foot(sk, _b.thighL, _b.kneeL, _b.footL, l, -step, weight)
	_dialogue_foot(sk, _b.thighR, _b.kneeR, _b.footR, r, step, weight)


func _dialogue_foot(sk: Skeleton3D, thigh: int, knee: int, foot: int, ankle: Transform3D, step: Vector3, k: float) -> void:
	_leg_two_bone(sk, thigh, knee, foot, ankle.origin + step, Vector3.BACK, k)
	var planted := sk.get_bone_global_pose(foot)
	planted.basis = ankle.basis
	sk.set_bone_global_pose(foot, planted)


## A slope-aligned sitting pose. Lift each sole out of the turf without
## rotating the boot or raising the pelvis and both supporting hands.
var seated_grass := 0.0
var extended_heel := false
var kneel_close := false


func _meadow_foot(sk: Skeleton3D, thigh: int, knee: int, foot: int, height: float) -> void:
	if mini(thigh, mini(knee, foot)) < 0:
		return
	var ankle := sk.get_bone_global_pose(foot)
	var unit := sk.global_transform.basis.y.length()
	var shift := Vector3.UP * height
	if extended_heel:
		# Let the heels slide outward over the stones. The right
		# knee stays above the left without compressing her lap.
		shift.z = 0.234 if thigh == _b.thighR else 0.067
		shift.y += 0.004
	_two_bone(sk, thigh, knee, foot, ankle.origin + shift * (seated_grass / maxf(unit, 0.001)))
	var planted := sk.get_bone_global_pose(foot)
	planted.basis = ankle.basis
	sk.set_bone_global_pose(foot, planted)


## Keep resting palms over the seated pleats. The authored gesture takes
## over continuously as the speaker raises a hand. Leave reach targets alone.
var seated_lap := 0.0


func _on_lap(sk: Skeleton3D, right: bool) -> void:
	if (reach.R if right else reach.L) != null:
		return
	var arm: int = _b.armR if right else _b.armL
	var fore: int = _b.foreR if right else _b.foreL
	var hand: int = _b.handR if right else _b.handL
	if mini(arm, mini(fore, hand)) < 0:
		return
	var hip := _gpos(sk, _b.hips)
	var k := seated_lap * (1.0 - smoothstep(0.083, 0.205, _gpos(sk, hand).y - hip.y))
	if k <= 0.001:
		return
	var s := -1.0 if right else 1.0
	var wrist := hip + Vector3(s * 0.116, 0.084 - 0.005 * s + 0.002 * sin(1.7 * _t), 0.183 + 0.009 * s)
	arm_toward(sk, arm, fore, hand, wrist, Vector3(s * 0.51, -0.83, -0.89), k)
	var x := Vector3(-s * 0.42, -0.114, 0.91).normalized() * s
	var y := Vector3(s * 0.21, 1.0, 0.0).slide(x).normalized()
	var p := sk.get_bone_global_pose(hand)
	p.basis = p.basis.orthonormalized().slerp(Basis(x, y, x.cross(y)), k)
	sk.set_bone_global_pose(hand, p)
	relax_hand(sk, right, k, 0.365, 0.52)


## The speaking hand turns palm up as it rises, the other stays at rest.
func _dialogue_arm(sk: Skeleton3D, right: bool, k: float, shy: float, speak: float) -> void:
	var arm: int = _b.armR if right else _b.armL
	var fore: int = _b.foreR if right else _b.foreL
	var hand: int = _b.handR if right else _b.handL
	if mini(arm, mini(fore, hand)) < 0:
		return
	var s := -1.0 if right else 1.0
	var hip := _gpos(sk, _b.hips)
	var a := _gpos(sk, arm)
	var e := _gpos(sk, fore)
	var h := _gpos(sk, hand)
	var scale_arm := (a.distance_to(e) + e.distance_to(h)) / 0.408
	if scale_arm < 0.01:
		return
	var beat := smoothstep(0.02, 0.27, (h.y - hip.y) / scale_arm)
	var breath := sin(1.72 * _t + s * 0.64)
	var side := clampf(cuff_r * 0.8, 0.04, 0.105)
	var rest := Vector3(s * (0.154 + side), -0.029 - 0.007 * s, 0.063 + 0.012 * s + 0.008 * breath)
	if motion:
		rest = motion.resting_wrist(a - hip, right, breath) / scale_arm
	var folded := Vector3(0.064 * s, 0.065 - 0.019 * s, 0.205 - 0.024 * s + 0.005 * breath)
	var accent := Vector3(s * (0.164 + 0.04 * beat), 0.084 + 0.117 * beat, 0.201 + 0.058 * beat)
	var offset := rest + (folded - rest) * shy + (accent - rest) * speak
	var target := hip + offset * scale_arm
	# Don't let a turned shoulder lock the elbow at full extension.
	target = a + (target - a).limit_length(0.397 * scale_arm)
	var settle := maxf(0.0, 1.0 - shy - speak) if motion else 0.0
	var pole := Vector3(0.50 * s, -0.8, -1.0).lerp(Vector3(0.14 * s, -0.32, -1.0), settle)
	arm_toward(sk, arm, fore, hand, target, pole, k)
	var wrist := sk.get_bone_global_pose(hand)
	var along := (wrist.origin - _gpos(sk, fore)).normalized()
	var down := Vector3(-0.04 * s, -1.0, 0.15)
	var front := Vector3(-0.29 * s, 0.12 * beat, 1.0)
	var aim := down.lerp(Vector3(-0.64 * s, -0.55, 0.54), shy).lerp(front, speak)
	var x := along.slerp(aim.normalized(), 0.52 + settle * 0.14).normalized() * s
	var y := Vector3(s, -speak * 0.98, -0.2 * shy).slide(x).normalized()
	wrist.basis = wrist.basis.orthonormalized().slerp(Basis(x, y, x.cross(y)), k)
	sk.set_bone_global_pose(hand, wrist)
	relax_hand(sk, right, k, 1.14 + 0.04 * breath - 0.68 * speak, 1.0)


# ---- the hands in a gesture ---------------------------------------------------------------------------------------------

## The library spreads the fingers flat in its gestures, and laughing or thinking it laid that flat hand over nose and eyes. Here the
## fingers close: [how much of it, how far], fists on the hips, a soft hand before the mouth, a bent finger at the chin.
const CLOSED := {"laugh": Vector2(1.0, 1.15), "think": Vector2(1.0, 2.1), "huff": Vector2(1.0, 2.3), "surprised": Vector2(0.55, 0.75),
	"offer": Vector2(0.5, 0.5)}
## Where the raised right hand goes, from the head: the wrist, where the fingers point, where the back of the hand looks.
const AT_MOUTH := {"laugh": [Vector3(-0.060, -0.118, 0.128), Vector3(0.55, 0.82, -0.05), Vector3(-0.15, 0.10, 1.0)],
	"think": [Vector3(-0.072, -0.132, 0.112), Vector3(0.62, 0.72, 0.10), Vector3(-0.40, 0.25, 0.85)]}
var gesture := ""            # the state of the upper body, from the Actor
var _made := ""
var _made_k := 0.0


func _gesture_hands(sk: Skeleton3D, dt: float) -> void:
	if _made_k <= 0.0 and CLOSED.has(gesture):
		_made = gesture
	_made_k = move_toward(_made_k, 1.0 if gesture == _made and _made != "" else 0.0, dt * 6.0)
	if _made_k <= 0.0 or not _near(sk):
		return
	var k := smoothstep(0.0, 1.0, _made_k)
	var f: Vector2 = CLOSED[_made]
	var near := 1.0
	if reach.R == null and not _holding(0) and mini(_b.head, mini(_b.armR, mini(_b.foreR, _b.handR))) >= 0:
		if AT_MOUTH.has(_made):
			var head := sk.get_bone_global_pose(_b.head)
			var to: Array = AT_MOUTH[_made]
			near = smoothstep(-0.22, -0.08, _gpos(sk, _b.handR).y - head.origin.y)      # on its way up it is the clip's own open hand: closed it hooked into a shirt front
			var up := k * near
			arm_toward(sk, _b.armR, _b.foreR, _b.handR, head * (to[0] as Vector3), Vector3(-0.62, -0.80, 0.10), up)
			var turn := head.basis.orthonormalized()
			var x := -(turn * (to[1] as Vector3)).normalized()
			var y := (turn * (to[2] as Vector3)).slide(x).normalized()
			var p := sk.get_bone_global_pose(_b.handR)
			p.basis = p.basis.orthonormalized().slerp(Basis(x, y, x.cross(y)), up)
			sk.set_bone_global_pose(_b.handR, p)
		relax_hand(sk, true, k * near * f.x, f.y, 0.7)
	if reach.L == null and not _holding(1) and _b.handL >= 0:
		relax_hand(sk, false, k * f.x * (0.5 if AT_MOUTH.has(_made) else 1.0), f.y, 0.7)      # the one that lies under the elbow, only half


# ---- hands off the body --------------------------------------------------------------------------------------------

## body_env cell of a point in the rest frame round the hips (+Y up, +Z her front), or -1 outside the bands
static func env_index(d: Vector3) -> int:
	var b := int(floor((ENV_TOP - d.y) / ENV_DY))
	if b < 0 or b >= ENV_NB:
		return -1
	var s := int(floor((atan2(d.x, d.z) + PI) / TAU * ENV_NS)) % ENV_NS
	return b * ENV_NS + s


# the torso this frame: pose and rest transforms of the hips, spine and chest (the envelope is carried by them)
var _hp := Vector3.ZERO
var _rh := Transform3D.IDENTITY
var _rs := Transform3D.IDENTITY
var _rc := Transform3D.IDENTITY
var _rh_inv := Transform3D.IDENTITY
var _ph := Transform3D.IDENTITY
var _th := Transform3D.IDENTITY     # skeleton space -> the rest frame round the hips, by the hips / spine / chest
var _ts := Transform3D.IDENTITY
var _tc := Transform3D.IDENTITY
var _ob_h := Basis.IDENTITY
var _ob_s := Basis.IDENTITY
var _ob_c := Basis.IDENTITY
var _ys := 9.0
var _yc := 9.0
var _via := 0
var _hbR := PackedInt32Array()
var _hbL := PackedInt32Array()
var _hand_len := 0.2                                # m: the wrist to the furthest fingertip
var _held: Array[Node3D] = [null, null]             # a prop in the right / left hand (set by the Actor)
var _held_a := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])   # its line in the hand bone's frame: one end
var _held_b := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])   # the other
var _held_r := PackedFloat32Array([0.0, 0.0])                     # its thickness (radius)


## A prop held in a hand: its long axis a-b in the hand bone's frame, radius r. The body pass keeps it out of the body
## and the clothes, and the other hand off it, while the prop is visible.
func hold(R: bool, node: Node3D, a: Vector3, b: Vector3, r: float) -> void:
	var i := 0 if R else 1
	_held[i] = node
	_held_a[i] = a
	_held_b[i] = b
	_held_r[i] = r


func _holding(i: int) -> bool:
	return _held[i] != null and is_instance_valid(_held[i]) and _held[i].is_visible_in_tree()


## How far a hand's lines reach from its wrist: its fingers, or the prop it holds.
func _reach(R: bool) -> float:
	var i := 0 if R else 1
	if not _holding(i):
		return _hand_len
	var w := _gpos(get_skeleton(), _hbR[0] if R else _hbL[0])
	var hx := get_skeleton().get_bone_global_pose(_hbR[0] if R else _hbL[0])
	return maxf(_hand_len, maxf((hx * _held_a[i]).distance_to(w), (hx * _held_b[i]).distance_to(w)) + _held_r[i])
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]


func _hand_bones(sk: Skeleton3D, side: String) -> PackedInt32Array:
	# hand, Index1, Middle1, Little1, then joints 1, 2 and 3 of each finger (thumb … little)
	var hb := PackedInt32Array([sk.find_bone("J_Bip_%s_Hand" % side), sk.find_bone("J_Bip_%s_Index1" % side),
		sk.find_bone("J_Bip_%s_Middle1" % side), sk.find_bone("J_Bip_%s_Little1" % side)])
	for f in FINGERS:
		for j in 3:
			hb.append(sk.find_bone("J_Bip_%s_%s%d" % [side, f, j + 1]))
	return hb


func _torso(sk: Skeleton3D) -> void:
	_ph = sk.get_bone_global_pose(_b.hips)
	_th = _rh * _ph.affine_inverse()
	_th.origin -= _hp
	_ob_h = _ph.basis * _rh.basis.inverse()
	if _b.spine >= 0:
		var ps := sk.get_bone_global_pose(_b.spine)
		_ts = _rs * ps.affine_inverse()
		_ts.origin -= _hp
		_ob_s = ps.basis * _rs.basis.inverse()
	if _b.chest >= 0:
		var pc := sk.get_bone_global_pose(_b.chest)
		_tc = _rc * pc.affine_inverse()
		_tc.origin -= _hp
		_ob_c = pc.basis * _rc.basis.inverse()


## A skeleton-space point in the rest frame round the hips, carried by the torso bone at its height (hips, spine,
## chest), so a bow or a twist turns the envelope with her; _via is the bone used.
func _rest_of(p: Vector3) -> Vector3:
	_via = 0
	var d := _th * p
	if d.y > _ys:
		_via = 1
		d = _ts * p
		if d.y > _yc:
			_via = 2
			d = _tc * p
	return d


## How deep a point (skeleton space) is inside the body envelope plus `clear`, and the way out: Vector4(direction in
## skeleton space, depth); depth <= 0 outside.
func _inside(p: Vector3, clear: float) -> Vector4:
	var d := _rest_of(p)
	var i := env_index(d)
	if i < 0:
		return Vector4(0.0, 0.0, 0.0, -1.0)
	var r := Vector2(d.x, d.z).length()
	var radius := lerpf(body_env[i], body_rest[i], _rw) if _rw > 0.0 else body_env[i]
	if _rest_blend > 0.0 and body_rest.size() == body_env.size():
		# The baked envelope contains the maximum radius in each sector.
		# Blend the widened neighbours around their centres to keep a slow
		# wrist from dropping a whole cell at the bag or waistband.
		var v := clampf((ENV_TOP - d.y) / ENV_DY - 0.5, 0.0, ENV_NB - 1.0)
		var u := (atan2(d.x, d.z) + PI) / TAU * ENV_NS + ENV_NS - 0.5
		var lo := int(v) * ENV_NS
		var hi := mini(lo + ENV_NS, (ENV_NB - 1) * ENV_NS)
		var a := int(u) % ENV_NS
		var b := (a + 1) % ENV_NS
		var s := u - floorf(u)
		var down := lerpf(body_rest[lo + a], body_rest[lo + b], s)
		var up := lerpf(body_rest[hi + a], body_rest[hi + b], s)
		radius = lerpf(radius, lerpf(down, up, v - floorf(v)) + 0.006, _rest_blend)
	# The trouser panels follow the upper legs. In the split idle their
	# front corners can turn out beyond the hips' rest envelope.
	if cast_idle > 0.0 and d.y < 0.0 and d.y > -0.27:
		var thigh := smoothstep(0.0, 0.05, -d.y) * smoothstep(-0.27, -0.17, d.y)
		radius = maxf(radius, 0.17 * thigh * cast_idle)
	var need := radius + clear - r
	if need <= 0.0:
		return Vector4(0.0, 0.0, 0.0, need)
	var o := Vector3(d.x / r, 0.0, d.z / r) if r > 1e-4 else Vector3(0.0, 0.0, 1.0)
	o = (_ob_h * o) if _via == 0 else ((_ob_s * o) if _via == 1 else (_ob_c * o))
	return Vector4(o.x, o.y, o.z, need)


## How deep a finger point is inside the other arm's sleeve (upper arm and forearm capsules), and the way out.
var _oa := Vector3.ZERO      # the other arm (shoulder, elbow, wrist) and whether this hand is near it: _arm_of
var _oe := Vector3.ZERO
var _oh := Vector3.ZERO
var _o_near := false
var _o_open := false         # the other sleeve open past its wrist (hands together: one hand lies beyond the other's cuff)
var _o_held := false         # the hands are still together at the open cuffs

func _arm_of(sk: Skeleton3D, R: bool, reach_l: float) -> void:
	_oa = _gpos(sk, _b.armL if R else _b.armR)
	_oe = _gpos(sk, _b.foreL if R else _b.foreR)
	_oh = _gpos(sk, _b.handL if R else _b.handR)
	var w := _gpos(sk, _b.handR if R else _b.handL)
	var lim := reach_l + maxf(arm_r.x, arm_r.y) + 0.03
	_o_held = _clasp_held(sk)
	_o_open = _o_held or clasped >= 0.5                         # hands together: past the other wrist is out of its sleeve
	_o_near = _seg_seg(w, w, _oa, _oe) < lim or _seg_seg(w, w, _oe, _oh) < lim


## The hands together as _clasp laid them (the right wrist still within CLASP_KEEP of its place).
func _clasp_held(sk: Skeleton3D) -> bool:
	return _clasp_on >= 0.5 and _gpos(sk, _hbR[0]).distance_squared_to(_clasp_w) < CLASP_KEEP * CLASP_KEEP


func _in_arm(sk: Skeleton3D, p: Vector3, R: bool, clear: float) -> Vector4:
	var best := Vector4(0.0, 0.0, 0.0, -1.0)
	if not _o_near:
		return best
	var a := _oa
	var e := _oe
	var h := _oh
	for seg in 2:
		var s0 := a if seg == 0 else e
		var s1 := e if seg == 0 else h
		var ab := s1 - s0
		var t := (p - s0).dot(ab) / maxf(1e-6, ab.length_squared())
		var open := seg == 1 and _o_open
		var past := 1.0 + CUFF_PAST / maxf(1e-3, ab.length())
		if open and t > past:
			continue                                             # past the cuff: out of the sleeve
		t = clampf(t, 0.0, 1.0)
		var c := s0 + ab * t
		var v := p - c
		var dist := v.length()
		var need := (arm_r.x if seg == 0 else lerpf(arm_r.y, cuff_r, t)) + clear - dist   # the cuff flares
		if open and need > 0.0:                                  # just inside the cuff: out through it if that's nearer
			var ax := (past - t) * ab.length() + clear
			if ax < need:
				v = ab
				dist = ab.length()
				need = ax
		if need > best.w and dist > 1e-4:
			v /= dist
			best = Vector4(v.x, v.y, v.z, need)
	var ve := p - e                                              # the elbow: a bent arm's sleeve bunches out there
	var de := ve.length()
	var ne := maxf(arm_r.x, arm_r.y) * ELBOW + clear - de
	if ne > best.w and de > 1e-4:
		ve /= de
		best = Vector4(ve.x, ve.y, ve.z, ne)
	return best


## The deepest of a hand's finger points (the last joints, the tips, the thumb's middle joint), and of the prop it holds
## (three along it), in the body or the other arm: Vector4 as _inside, the point in _q.
var _q := Vector3.ZERO
var _q_held := false          # the deepest point is on the held prop


func _worst_finger(sk: Skeleton3D, hb: PackedInt32Array, R: bool) -> Vector4:
	var worst := Vector4(0.0, 0.0, 0.0, 0.0)
	_q_held = false
	for f in 5:
		var b2 := hb[5 + 3 * f]
		var b3 := hb[6 + 3 * f]
		if b2 < 0 or b3 < 0:
			continue
		var p2 := _gpos(sk, b2)
		var p3 := _gpos(sk, b3)
		for j in (5 if _o_open else (3 if f == 0 else 2)):       # the thumb's middle joint too (its root is in the palm);
			                                                     # by the other's open cuff every finger's, and between
			var p := p3 if j == 0 else (p3 + (p3 - p2) * TIP if j == 1 else (p2 if j == 2 else (p2 + p3) * 0.5))
			if j == 4:
				p = p3 + (p3 - p2) * (TIP * 0.5)
			var v := _push(sk, p, R, FINGER_CLEAR)
			_margin = minf(_margin, -v.w)
			if v.w > worst.w:
				worst = v
				_q = p
	return _worst_held(sk, hb, R, worst)


## The deepest point of the prop a hand holds (HELD_AT along it in the body, its whole length against the other arm), if
## deeper than `worst`; _q and _q_held set as _worst_finger.
func _worst_held(sk: Skeleton3D, hb: PackedInt32Array, R: bool, worst: Vector4) -> Vector4:
	var i := 0 if R else 1
	if not _holding(i):
		return worst
	var hx := sk.get_bone_global_pose(hb[0])
	var wa := hx * _held_a[i]
	var wb := hx * _held_b[i]
	for j in 4:
		var p := wa.lerp(wb, HELD_AT[j])                         # its butt below the fist, then out to its far end
		var v := _inside(p, _held_r[i] + HELD_CLEAR)
		_margin = minf(_margin, -v.w)
		if v.w > worst.w:
			worst = v
			_q = p
			_q_held = true
	if _o_near and _o_open and not _o_held:                      # and against the other arm: points along it by an open
		for j in 4:                                              # cuff
			var p := wa.lerp(wb, HELD_AT[j])
			var v := _in_arm(get_skeleton(), p, R, _held_r[i] + HELD_CLEAR)
			_margin = minf(_margin, -v.w)
			if v.w > worst.w:
				worst = v
				_q = p
				_q_held = true
	elif _o_near and not _o_open:                                # its whole length
		for seg in 2:
			var d := _seg_seg(wa, wb, _oa if seg == 0 else _oe, _oe if seg == 0 else _oh)
			var need := _held_r[i] + HELD_CLEAR + (arm_r.x if seg == 0 else cuff_r) - d
			_margin = minf(_margin, -need)
			if need > worst.w and d > 1e-4:
				var o := (_c0 - _c1) / d
				worst = Vector4(o.x, o.y, o.z, need)
				_q = _c0
				_q_held = true
	return worst


## A hand's fingers (and held prop) out of the body and the other sleeve again after the hands were parted, or (by_other)
## after the other hand moved and only if its arm is near: the wrist moved, twice (no turn, so the hands stay as parted).
func _settle(sk: Skeleton3D, R: bool, k: float, by_other := false) -> bool:
	var hb := _hbR if R else _hbL
	if hb[0] < 0:
		return false
	var r = reach.R if R else reach.L
	if r != null and r.w >= 0.01:
		return false
	_arm_of(sk, R, _reach(R))
	if by_other and not _o_near:
		return false                                             # the other arm far: nothing new to clear
	var moved := false
	for it in 2:
		var worst := _worst_finger(sk, hb, R)
		if worst.w <= 0.0:
			return moved
		_wrist_to(sk, R, _gpos(sk, hb[0]) + Vector3(worst.x, worst.y, worst.z) * worst.w * k)
		moved = true
	return moved


## Let the arm move a carried wand off the coat without rotating the wrist.
func _keep_grip(R: bool) -> bool:
	return R and ((motion != null and motion.carry + motion.stride >= 0.5) \
		or (stage_wand and stage_wand.duelling)) and _holding(0)


## Move the wrist with the arm, preserving the angle of a carried wand.
func _wrist_to(sk: Skeleton3D, R: bool, T: Vector3) -> void:
	var hand := _hbR[0] if R else _hbL[0]
	if not _keep_grip(R):
		_two_bone(sk, _b.armR if R else _b.armL, _b.foreR if R else _b.foreL, hand, T)
		return
	var bs := sk.get_bone_global_pose(hand).basis
	_two_bone(sk, _b.armR, _b.foreR, hand, T)
	var gp := sk.get_bone_global_pose(hand)
	gp.basis = bs
	sk.set_bone_global_pose(hand, gp)


## The way out for a point inside the body and/or the other arm: the two pushes added (between the chest and the
## other arm, as a folded arm's hand is, that is out of the gap), Vector4 as _inside.
func _push(sk: Skeleton3D, p: Vector3, R: bool, clear: float) -> Vector4:
	var v := _inside(p, clear)
	if not _o_near:
		return v
	var va := _in_arm(sk, p, R, clear)
	if va.w <= 0.0:
		return v if v.w > va.w else va
	if v.w <= 0.0:
		return va
	var d := Vector3(v.x, v.y, v.z) * v.w + Vector3(va.x, va.y, va.z) * va.w
	var n := d.length()
	if n < 1e-5:
		return v if v.w > va.w else va
	d /= n
	return Vector4(d.x, d.y, d.z, maxf(n, maxf(v.w, va.w)))


## A hand out of the body: the wrist and knuckles moved out by the arm, then the hand turned at the wrist (twice) until
## its fingers lie on the body or the other sleeve; what a turn cannot clear, and a held prop (the wand: swung at the
## wrist it would sweep through the cloth chains), moves the wrist. By weight k. A hand found
## clear by a margin is trusted for a few frames while it (wrist, far end, thumb) and the other wrist move less than half
## that margin, and the hands stay together or apart as they were.
var _margin := 0.0
var _trust := PackedInt32Array([0, 0])                     # frames left to trust a clear hand (right, left)
var _trust_p := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])   # wrist, far end, thumb, the other wrist
var _trust_m := PackedFloat32Array([0.0, 0.0])             # its clearance then
var _trust_c := PackedByteArray([0, 0])                    # and whether the hands were together then (_clasp_held)
const TRUST := 6

func _hand_off(sk: Skeleton3D, R: bool, k: float) -> void:
	var hb := _hbR if R else _hbL
	var hand := hb[0]
	if hand < 0:
		return
	var h := 0 if R else 1
	var pw := _rest_of(_gpos(sk, hand))
	var pf := _rest_of(sk.get_bone_global_pose(hand) * _held_b[h]) if _holding(h) else (_rest_of(_gpos(sk, hb[12])) if hb[12] >= 0 else pw)
	var pt := _rest_of(_gpos(sk, hb[6])) if hb[6] >= 0 else pw   # the thumb (a twist moves it, not the far end)
	var po := _rest_of(_gpos(sk, _hbL[0] if R else _hbR[0]))     # the other hand (its sleeve can come to this one)
	var held := 1 if _clasp_held(sk) else 0                       # the other sleeve counts again: look again
	if _trust[h] > 0 and _trust_c[h] == held and maxf(maxf(pw.distance_to(_trust_p[4 * h]), pf.distance_to(_trust_p[4 * h + 1])), maxf(pt.distance_to(_trust_p[4 * h + 2]), po.distance_to(_trust_p[4 * h + 3]))) < _trust_m[h] * 0.5:
		_trust[h] -= 1
		return
	_trust[h] = 0
	_margin = 1.0
	_arm_of(sk, R, _reach(R))
	var worst := Vector4(0.0, 0.0, 0.0, 0.0)
	for i in 5:                                                  # the wrist, three knuckles and the thumb's root
		if hb[i] >= 0:
			var v := _push(sk, _gpos(sk, hb[i]), R, PALM_CLEAR)
			_margin = minf(_margin, -v.w)
			if v.w > worst.w:
				worst = v
	if worst.w > 0.0:
		_wrist_to(sk, R, _gpos(sk, hand) + Vector3(worst.x, worst.y, worst.z) * worst.w * k)
	for it in 2:
		worst = _worst_finger(sk, hb, R)
		if worst.w > 0.0 and (_q_held or _keep_grip(R)):
			break                                                # a held prop is moved with the wrist, not swung
		if worst.w <= 0.0:
			if it == 0 and _margin > 0.008:                     # clear untouched: trust it a while
				_trust[h] = TRUST
				_trust_p[4 * h] = pw
				_trust_p[4 * h + 1] = pf
				_trust_p[4 * h + 2] = pt
				_trust_p[4 * h + 3] = po
				_trust_m[h] = _margin
				_trust_c[h] = held
			return
		var w := _gpos(sk, hand)
		var a := _q - w
		var q := _from_to(a, a + Vector3(worst.x, worst.y, worst.z) * worst.w * k)
		var ang := q.get_angle()
		if ang > MAX_TURN:
			q = Quaternion.IDENTITY.slerp(q, MAX_TURN / ang)
		_rot_global(sk, hand, q)
	for it in 2:                                                 # what the turns left: the wrist moved (twice: a hand
		worst = _worst_finger(sk, hb, R)                        # wedged by the chest and the other arm comes out)
		if worst.w <= 0.0:
			return
		_wrist_to(sk, R, _gpos(sk, hand) + Vector3(worst.x, worst.y, worst.z) * worst.w * k)


## Two hands closer than HAND_GAP (the lines of the palm, the knuckles, each finger and a held prop, see _lines; a held
## prop's line by its thickness more) are
## moved apart the cheapest way that clears every close pair at once (so laced fingers end stacked or side by side, not
## still laced): one hand straight out from her, or both half sideways or up and down; up to three times, as a move
## can bring two other lines close. True if it moved them.
var _c0 := Vector3.ZERO
var _c1 := Vector3.ZERO
const NL := 13                       # lines per hand
var _ln := PackedVector3Array()      # 2 hands x NL lines x 2 ends (right hand first)
var _lc := PackedVector3Array()      # the left hand's line middles
var _lr := PackedFloat32Array()      # and half lengths
var _cv := PackedVector3Array()      # the close pairs' offsets (nearest point on the right line - on the left one)
var _cg := PackedFloat32Array()      # and the gap each needs (HAND_GAP, plus a held prop's thickness)
var _sep := 6                        # the way apart last chosen (see _sep_dir)

func _apart(sk: Skeleton3D, k: float) -> bool:
	var hr := _hbR[0]
	var hl := _hbL[0]
	if hr < 0 or hl < 0:
		return false
	var moved := false
	var stuck := false
	var hg := HAND_GAP + CURL_GAP * clasped                     # curled fingers' middle joints lie further off their line
	if _ln.size() != 4 * NL:
		_ln.resize(4 * NL)
		_lc.resize(NL)
		_lr.resize(NL)
		_cv.resize(NL * NL)
		_cg.resize(NL * NL)
	var reach_r := _reach(true)
	var reach_l := _reach(false)
	var pr := _held_r[0] if _holding(0) else 0.0                # the held props' thickness (their lines are their axes)
	var pl := _held_r[1] if _holding(1) else 0.0
	for it in 3:
		var wl := _gpos(sk, hl)
		if _gpos(sk, hr).distance_to(wl) > reach_r + reach_l + hg + pr + pl:
			return moved
		_lines(sk, _hbR, 0)
		_lines(sk, _hbL, 2 * NL)
		for j in NL:
			var b0 := _ln[2 * NL + 2 * j]
			var b1 := _ln[2 * NL + 2 * j + 1]
			_lc[j] = (b0 + b1) * 0.5
			_lr[j] = b0.distance_to(b1) * 0.5
		var best := 0.0
		var n := 0
		var cr := Vector3.ZERO
		var cl := Vector3.ZERO
		for i in NL:
			var a0 := _ln[2 * i]
			var a1 := _ln[2 * i + 1]
			var ca := (a0 + a1) * 0.5
			var ra := a0.distance_to(a1) * 0.5
			var gi := hg + (pr if i == NL - 1 else 0.0)
			var lh := ra + reach_l + gi + pl
			if ca.distance_squared_to(wl) >= lh * lh:
				continue                                           # this line is clear of the whole left hand
			for j in NL:
				var g := gi + (pl if j == NL - 1 else 0.0)
				var lim := ra + _lr[j] + g
				if ca.distance_squared_to(_lc[j]) >= lim * lim:
					continue
				var d := _seg_seg(a0, a1, _ln[2 * NL + 2 * j], _ln[2 * NL + 2 * j + 1])
				if d < g:
					_cv[n] = _c0 - _c1
					_cg[n] = g
					n += 1
					if d - g < best:
						best = d - g
						cr = _c0
						cl = _c1
		if n == 0:
			return moved
		moved = true
		# the cheapest way apart that clears every close pair: out from her / in, sideways, up / down, or along the
		# nearest points' line (the last choice kept unless another is clearly cheaper, so the hands don't swap)
		var v := _inside((cr + cl) * 0.5, 10.0)
		var nrm := Vector3(v.x, v.y, v.z) if v.w > 0.0 else _ob_h * Vector3(0.0, 0.0, 1.0)
		var lat := _ob_h * Vector3(1.0, 0.0, 0.0)
		var up := _ob_h * Vector3(0.0, 1.0, 0.0)
		var nl := cr - cl
		nl = nl / nl.length() if nl.length() > 0.006 else nrm
		var best_i := -1
		var best_p := 9.0
		var keep_p := 9.0
		for di in 7:
			var d := _sep_dir(di, nrm, lat, up, nl)
			var push := 0.0
			for c in n:
				push = maxf(push, _cg[c] - _cv[c].dot(d))         # the right hand moving +d (the left -d)
			if push < best_p:
				best_p = push
				best_i = di
			if di == _sep:
				keep_p = push
		if keep_p < best_p * 1.3 + 0.004:
			best_i = _sep
			best_p = keep_p
		if (_clasp_on > 0.5 or clasped > 0.5) and not stuck:     # hands together: the right (the wand's) over the left,
			best_i = 0                                           # out from her (while its arm reaches)
			var d := _sep_dir(best_i, nrm, lat, up, nl)
			best_p = 0.0
			for c in n:
				best_p = maxf(best_p, _cg[c] - _cv[c].dot(d))
		_sep = best_i
		var dir := _sep_dir(best_i, nrm, lat, up, nl)
		var m := minf(best_p + 0.002, 0.08) * k
		var along := dir.dot(nrm)
		if along > 0.5:                                          # out from her: the right hand alone
			var w0 := _gpos(sk, hr)
			_wrist_to(sk, true, w0 + dir * m)
			stuck = _gpos(sk, hr).distance_to(w0) < m * 0.5     # the arm straight: the cheapest way next time
		elif along < -0.5:                                       # the left out from her
			_wrist_to(sk, false, _gpos(sk, hl) - dir * m)
		else:                                                    # sideways or up and down: half each
			_wrist_to(sk, true, _gpos(sk, hr) + dir * m * 0.5)
			_wrist_to(sk, false, _gpos(sk, hl) - dir * m * 0.5)
	return moved


static func _sep_dir(i: int, nrm: Vector3, lat: Vector3, up: Vector3, nl: Vector3) -> Vector3:
	match i:
		0: return nrm
		1: return -nrm
		2: return lat
		3: return -lat
		4: return up
		5: return -up
	return nl


## A hand's NL lines into _ln from o: the palm (wrist to the middle knuckle), the knuckles (index to little), each
## finger in two (its root to its last joint, that to the tip TIP of the last bone past it), and the prop it holds (or
## the wrist). A bent finger's middle joint lies off its first line by less than HAND_GAP's spare.
func _lines(sk: Skeleton3D, hb: PackedInt32Array, o: int) -> void:
	var w := _gpos(sk, hb[0])
	_ln[o] = w
	_ln[o + 1] = _gpos(sk, hb[2]) if hb[2] >= 0 else w
	_ln[o + 2] = _gpos(sk, hb[1]) if hb[1] >= 0 else w
	_ln[o + 3] = _gpos(sk, hb[3]) if hb[3] >= 0 else w
	for f in 5:
		var b1 := hb[4 + 3 * f]
		var b2 := hb[5 + 3 * f]
		var b3 := hb[6 + 3 * f]
		var p1 := _gpos(sk, b1) if b1 >= 0 else w
		var p2 := _gpos(sk, b2) if b2 >= 0 else p1
		var p3 := _gpos(sk, b3) if b3 >= 0 else p2
		var i := o + 4 + 4 * f
		_ln[i] = p1
		_ln[i + 1] = p3
		_ln[i + 2] = p3
		_ln[i + 3] = p3 + (p3 - p2) * TIP
	var h := 0 if o == 0 else 1                               # the right hand's lines come first
	if _holding(h):
		var hx := sk.get_bone_global_pose(hb[0])
		_ln[o + 24] = hx * _held_a[h]
		_ln[o + 25] = hx * _held_b[h]
	else:
		_ln[o + 24] = w
		_ln[o + 25] = w


## Distance between segments a0-a1 and b0-b1; the nearest points are left in _c0 (on a) and _c1 (on b).
func _seg_seg(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3) -> float:
	var d1 := a1 - a0
	var d2 := b1 - b0
	var r := a0 - b0
	var aa := d1.dot(d1)
	var ee := d2.dot(d2)
	var ff := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if aa < 1e-10 and ee < 1e-10:
		pass
	elif aa < 1e-10:
		t = clampf(ff / ee, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if ee < 1e-10:
			s = clampf(-c / aa, 0.0, 1.0)
		else:
			var bb := d1.dot(d2)
			var den := aa * ee - bb * bb
			s = clampf((bb * ff - c * ee) / den, 0.0, 1.0) if den > 1e-12 else 0.0
			t = (bb * s + ff) / ee
			if t < 0.0:
				t = 0.0
				s = clampf(-c / aa, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((bb - c) / aa, 0.0, 1.0)
	_c0 = a0 + d1 * s
	_c1 = b0 + d2 * t
	return _c0.distance_to(_c1)


## In a side-saddle wave the elbow can be outside the face while
## the inward sweep of the fingers still goes through the brim.
## Fan out in the head frame before crossing it. Preserve the clip's
## leading wrist, including the side-to-side swing on each beat.
func _wave_past_hat(sk: Skeleton3D) -> void:
	var hand: int = _b.handR
	var fore: int = _b.foreR
	var arm: int = _b.armR
	if mini(arm,mini(hand,fore)) < 0:
		return
	var head := sk.get_bone_global_pose(_b.head).orthonormalized()
	var wrist := sk.get_bone_global_pose(hand)
	var local := head.affine_inverse() * wrist.origin
	var k := smoothstep(hat.y - 0.31,hat.y - 0.126,local.y)
	if k < 0.001:
		return
	var root := head.affine_inverse() * _gpos(sk,arm)
	var span := root.distance_to(head.affine_inverse()*_gpos(sk,fore)) + wrist.origin.distance_to(_gpos(sk,fore)) - 0.008
	var away := Vector3(-0.74,0,0.67).normalized()
	var bent := clampf((local.x+0.155)*1.46, -0.29,0.18)
	away = away.rotated(Vector3.UP,bent)
	var target := away*(hat.x+0.079)
	var flat := Vector2(target.x-root.x,target.z-root.z).length_squared()
	var lift := sqrt(maxf(0.0,span*span-flat))
	target.y = minf(local.y,root.y+maxf(lift,0.14))
	var pole := head.basis*Vector3(-0.8,-1,-0.23)
	arm_toward(sk,arm,fore,hand,head*target,pole,k)
	var after := sk.get_bone_global_pose(hand)
	after.basis = after.basis.orthonormalized().slerp(wrist.basis.orthonormalized(),k)
	sk.set_bone_global_pose(hand,after)


## A hand in the brim's band and inside its radius is moved straight out (in the brim's plane) past the rim.
func _hand_off_brim(sk: Skeleton3D, arm: int, fore: int, hand: int) -> void:
	var head := sk.get_bone_global_pose(_b.head)
	var up := head.basis.y.normalized()
	var c := head.origin + up * hat.y
	var hx := sk.get_bone_global_pose(hand)
	var m := hx.origin + (hx.origin - _gpos(sk, fore)).normalized() * HAND_REACH
	var v := m - c
	var ax := v.dot(up)
	if ax < BRIM_BAND.x or ax > BRIM_BAND.y:
		return
	var rad := v - up * ax
	var r := rad.length()
	var need := hat.x + BRIM_CLEAR - r
	if need <= 0.0:
		return
	# fade in over the band's edges, so a hand passing by is moved smoothly
	var k := clampf(minf(ax - BRIM_BAND.x, BRIM_BAND.y - ax) / 0.08, 0.0, 1.0)
	var out := rad / r if r > 1e-4 else head.basis.z.normalized()
	_two_bone(sk, arm, fore, hand, hx.origin + out * need * k)


## A hand lifted to laugh behind it, or to think, laid its palm over the whole face: the clips come from a taller body. The
## fingers end at the lips or under the chin, the eyes stay free. Whatever of the hand stands higher before the face takes the
## wrist down with it.
func _hand_off_eyes(sk: Skeleton3D, arm: int, fore: int, hand: int, bones: PackedInt32Array) -> void:
	var head := sk.get_bone_global_pose(_b.head).orthonormalized()
	var back := head.affine_inverse()
	var need := 0.0
	for i in range(6, 19, 3):
		if bones[i] < 0 or bones[i - 1] < 0:
			continue
		var joint := back * _gpos(sk, bones[i])
		var tip := joint + (joint - back * _gpos(sk, bones[i - 1])) * TIP
		var q := tip if tip.y > joint.y else joint
		var before := smoothstep(-0.02, 0.05, q.z) * (1.0 - smoothstep(0.26, 0.36, q.z))
		need = maxf(need, (q.y - fingers_top) * (1.0 - smoothstep(0.09, 0.15, absf(q.x))) * before)
	if need <= 0.0:
		return
	# The wrist comes nearer the shoulder: the elbow goes down and out, not up before the face, and the hand keeps its turn.
	var pose := sk.get_bone_global_pose(hand)
	var to := pose.origin - head.basis.y * need
	_two_bone(sk, arm, fore, hand, to)
	var side := signf(_gpos(sk, arm).x - head.origin.x)
	arm_toward(sk, arm, fore, hand, to, Vector3(0.45 * side, -1.0, 0.1), smoothstep(0.0, 0.05, need))
	pose.origin = _gpos(sk, hand)
	sk.set_bone_global_pose(hand, pose)


# ---- IK (web rig.js twoBoneTo / legTwoBone), skeleton space --------------------------------------------------------

static func _gpos(sk: Skeleton3D, b: int) -> Vector3:
	return sk.get_bone_global_pose(b).origin


static func _rot_global(sk: Skeleton3D, b: int, q: Quaternion) -> void:
	var gp := sk.get_bone_global_pose(b)
	gp.basis = Basis(q) * gp.basis
	sk.set_bone_global_pose(b, gp)


static func _from_to(a: Vector3, b: Vector3) -> Quaternion:
	if a.length_squared() < 1e-12 or b.length_squared() < 1e-12:
		return Quaternion.IDENTITY
	var an := a.normalized()
	var bn := b.normalized()
	if an.dot(bn) > 0.999999:
		return Quaternion.IDENTITY
	if an.dot(bn) < -0.999999:
		var ax := an.cross(Vector3.RIGHT)
		if ax.length_squared() < 1e-6:
			ax = an.cross(Vector3.UP)
		return Quaternion(ax.normalized(), PI)
	return Quaternion(an, bn)


## Swivel the elbow around the shoulder-to-wrist line after solving length.
## The pole stays slightly out and back, so wide sleeves hang clear of the waist.
func arm_toward(sk: Skeleton3D, upper: int, fore: int, hand: int, target: Vector3, pole: Vector3, w: float) -> void:
	var a := sk.get_bone_global_pose(upper).origin
	var pos := sk.get_bone_global_pose(hand).origin
	_two_bone(sk, upper, fore, hand, pos.lerp(target, w))
	var dir := (sk.get_bone_global_pose(hand).origin - a).normalized()
	var bend := (sk.get_bone_global_pose(fore).origin - a).slide(dir)
	var to := pole.slide(dir)
	if bend.length_squared() > 0.000001 and to.length_squared() > 0.000001:
		_rot_global(sk, upper, Quaternion(dir, bend.signed_angle_to(to, dir) * w))


## Two-bone IK: the end bone's origin to T, keeping the current bend plane.
static func _two_bone(sk: Skeleton3D, upper: int, lower: int, end: int, T: Vector3) -> void:
	if upper < 0 or lower < 0 or end < 0:
		return
	var H := _gpos(sk, upper)
	var K := _gpos(sk, lower)
	var F := _gpos(sk, end)
	var a := H.distance_to(K)
	var b := K.distance_to(F)
	if a < 1e-4 or b < 1e-4:
		return
	var c := clampf(H.distance_to(T), absf(a - b) + 1e-3, a + b - 1e-3)
	var hk := H - K
	var fk := F - K
	var th0 := hk.angle_to(fk)
	var th1 := acos(clampf((a * a + b * b - c * c) / (2.0 * a * b), -1.0, 1.0))
	var axis := hk.cross(fk)
	if axis.length_squared() < 1e-10:
		axis = sk.get_bone_global_pose(upper).basis.x
	_rot_global(sk, lower, Quaternion(axis.normalized(), th1 - th0))
	F = _gpos(sk, end)
	H = _gpos(sk, upper)
	_rot_global(sk, upper, _from_to(F - H, T - H))


## Leg IK toward T with the knee toward `fwd` (model space), never above the hip.
static func _leg_two_bone(sk: Skeleton3D, thigh: int, knee: int, foot: int, Tw: Vector3, fwd: Vector3, pole_weight := 0.0, min_reach := 0.55, knee_limit := -0.05) -> void:
	if thigh < 0 or knee < 0 or foot < 0:
		return
	var H := _gpos(sk, thigh)
	var K := _gpos(sk, knee)
	var F := _gpos(sk, foot)
	var a := H.distance_to(K)
	var b := K.distance_to(F)
	var L := a + b
	if a < 1e-4 or b < 1e-4:
		return
	var T := Tw
	T.y = minf(T.y, H.y - min_reach * L)
	var dir := T - H
	var c := dir.length()
	if c < 1e-4:
		return
	dir /= c
	c = clampf(c, maxf(min_reach * L, absf(a - b) + 1e-3), L - 1e-3)
	T = H + dir * c
	var po := K - H
	po -= dir * po.dot(dir)
	var pl := po.length()
	var fh := fwd - dir * fwd.dot(dir)
	var fhl := fh.length()
	if fhl > 1e-4:
		fh /= fhl
	if pl > 0.06 * a and (fhl < 1e-4 or po.dot(fh) > 0.25 * pl):
		po /= pl
		if pole_weight > 0.0 and fhl > 1e-4:
			po = po.lerp(fh, pole_weight).normalized()
	elif fhl > 1e-4:
		po = fh
	else:
		return
	var x := (a * a - b * b + c * c) / (2.0 * c)
	var h := sqrt(maxf(0.0, a * a - x * x))
	var Kd := H + dir * x + po * h
	# A leading thigh can rise just above horizontal to clear a stair.
	if Kd.y > H.y + knee_limit * a:
		Kd.y = H.y + knee_limit * a
		Kd = H + (Kd - H).normalized() * a
	_rot_global(sk, thigh, _from_to(K - H, Kd - H))
	K = _gpos(sk, knee)
	F = _gpos(sk, foot)
	_rot_global(sk, knee, _from_to(F - K, T - K))
