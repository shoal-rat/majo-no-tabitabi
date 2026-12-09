class_name ActorPose
extends SkeletonModifier3D
## The procedural layer on top of the AnimationTree, before the spring bones (a Skeleton3D child):
##
## 1. Demeanor (`style`): how she carries herself, added to every clip by state weight. The heroine's is a girl's —
##    a light, narrow, tidy way of moving rather than the shared library's broad stride:
##      idle   weight on one leg (contrapposto, swapping every few seconds), the free knee bent and turned in, toes
##             in, hands together in front, head tilted a little;
##      walk   feet on one line (thighs together), the pelvis dropping on the swinging side with the chest held level,
##             elbows soft and close, chin down;
##      run    elbows in at the ribs with the forearms loose and out, knees close with the heels kicked up and out,
##             less chest pumping;
##      air    knees together, heels tucked back, arms out a little for balance;
##      land   knees turned in on the catch.
##    Rotations are small offsets (degrees) in each bone's own frame — the cast shares the VRoid skeleton with identity
##    rests, so +X is her left, +Y up, +Z forward on every joint. Side sign s = +1 left, -1 right.
## 2. Reach IK (`reach`): hands / feet held on targets (web rig.reach): R / L = two-bone arm keeping its bend plane,
##    FR / FL = two-bone leg with the knee toward her forward (web legTwoBone). Climbing puts all four on the wall.

## weights 0..1, set by the Actor every frame (damped there)
var w := {"idle": 0.0, "walk": 0.0, "run": 0.0, "air": 0.0, "land": 0.0}
var style := ""                 # "" none, "girl" the heroine's demeanor
var strength := 1.0            # the heroine's: GIRL_STRENGTH (or -- --demeanor=k while tuning)
## { "R": {w, target: Vector3 (world)} | null, "L": …, "FR": …, "FL": … }
var reach := {"R": null, "L": null, "FR": null, "FL": null}
## idle hands-together target in front of her (world), set by the Actor; weight in w.idle * clasp
var clasp := 0.0
## her skirt / coat at rest round the hips (Actor._cloth_envelope): horizontal radius per height band and sector.
## Standing and walking, a hand inside it is moved out onto the cloth.
var cloth_env := PackedFloat32Array()
const ENV_TOP := 0.12      # m above the hips: the first band
const ENV_DY := 0.04       # m per band
const ENV_NB := 14         # bands, down to 0.44 m below the hips
const ENV_NS := 12         # sectors round the hips
const HAND_CLEAR := 0.05   # m: the hand's half thickness and what it holds (a wand's butt), outside the cloth
const HAND_REACH := 0.05   # m: from the wrist to the middle of the hand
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


func _resolve() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for k in BONES:
		_b[k] = sk.find_bone(BONES[k])
	_ok = _b.hips >= 0 and _b.thighL >= 0 and _b.armL >= 0


func _process_modification_with_delta(dt: float) -> void:
	if not _ok:
		_resolve()
		if not _ok:
			return
	var sk := get_skeleton()
	_t += dt
	if style == "girl":
		_girl(sk, dt)
		if not cloth_env.is_empty():
			var k := clampf(w.idle + w.walk, 0.0, 1.0)
			if k > 0.01:
				_hand_off_cloth(sk, _b.armR, _b.foreR, _b.handR, k)
				_hand_off_cloth(sk, _b.armL, _b.foreL, _b.handL, k)
		if hat.x > 0.0 and _b.head >= 0:
			_hand_off_brim(sk, _b.armR, _b.foreR, _b.handR)
			_hand_off_brim(sk, _b.armL, _b.foreL, _b.handL)
	var inv := sk.global_transform.affine_inverse()
	for side in ["R", "L"]:
		var r = reach[side]
		if r != null and r.w > 0.01:
			var hand: int = _b["hand" + side]
			var T: Vector3 = _gpos(sk, hand).lerp(inv * (r.target as Vector3), clampf(r.w, 0.0, 1.0))
			_two_bone(sk, _b["arm" + side], _b["fore" + side], hand, T)
	for side in ["R", "L"]:
		var r = reach["F" + side]
		if r != null and r.w > 0.01:
			var foot: int = _b["foot" + side]
			var T: Vector3 = _gpos(sk, foot).lerp(inv * (r.target as Vector3), clampf(r.w, 0.0, 1.0))
			_leg_two_bone(sk, _b["thigh" + side], _b["knee" + side], foot, T, Vector3(0, 0, 1))


# ---- demeanor -------------------------------------------------------------------------------------------------------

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
	var roll := wi * 5.0 * st - mv * swing * (4.0 * wk + 2.5 * wr)
	var yaw := mv * fwd * (5.0 * wk + 3.0 * wr)                # the swinging leg's hip leads
	_rot(sk, _b.hips, 0.0, yaw, roll)
	# keep the chest level and facing ahead (the sway stays in the hips), shoulders square
	_rot(sk, _b.spine, 0.0, -yaw * 0.6, -roll * 0.6)
	_rot(sk, _b.chest, -2.0 * wr, -yaw * 0.4, -roll * 0.5)
	# head: a small tilt that drifts while she stands, chin a touch down when moving
	_tilt_t += dt * 0.23
	var tilt := wi * (4.0 + 2.5 * sin(_tilt_t)) * -st
	_rot(sk, _b.neck, 3.0 * mv, 0.0, tilt * 0.4)
	_rot(sk, _b.head, 2.0 * mv + 2.0 * wi, 0.0, tilt * 0.6 + roll * 0.3)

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
		# thighs: together (adduct), knees turned in; the free leg bends forward and in
		var add := -s * (2.0 * wi + 4.0 * wk + 3.0 * wr + 5.0 * wa + 3.0 * wl)
		var inrot := -s * (4.0 * wi * (0.5 + free) + 3.0 * wk + 6.0 * wr + 6.0 * wa + 10.0 * wl)
		_rot(sk, thigh, -6.0 * wi * free - 4.0 * wa, inrot, add)
		# knees: the free knee bends; running and in the air the heels kick up and out
		_rot(sk, knee, 12.0 * wi * free + 10.0 * wr * flex + 22.0 * wa, 0.0, s * (6.0 * wr * flex + 8.0 * wa))
		# toes in
		_rot(sk, foot, 0.0, -s * (6.0 * wi + 3.0 * wk), 0.0)
		# arms: close to the body, elbows soft; running, forearms loose and out; in the air out a little
		_rot(sk, arm, 0.0, 0.0, s * (-4.0 * wk - 6.0 * wr + 10.0 * wa))
		_rot(sk, fore, 0.0, -s * (8.0 * wk + 4.0 * wr + 6.0 * wa), 0.0)
		_rot(sk, fore, s * 10.0 * wr, 0.0, 0.0)
		_rot(sk, hand, 0.0, 0.0, s * (6.0 * wk + 8.0 * wr + 6.0 * wi))
	# hands together in front while she stands (wand hand on the other)
	if clasp * wi > 0.01:
		var hips := sk.get_bone_global_pose(_b.hips)
		var base := hips.origin + Vector3(0, 0.02, 0.2)
		var k := clasp * wi
		_two_bone(sk, _b.armR, _b.foreR, _b.handR, _gpos(sk, _b.handR).lerp(base + Vector3(-0.035, 0, 0), k))
		_two_bone(sk, _b.armL, _b.foreL, _b.handL, _gpos(sk, _b.handL).lerp(base + Vector3(0.035, 0.01, 0.015), k))


# ---- hands off the cloth -------------------------------------------------------------------------------------------

## cloth_env cell of a point relative to the hips (rest frame: +Y up, +Z her front), or -1 outside the bands
static func env_index(d: Vector3) -> int:
	var b := int(floor((ENV_TOP - d.y) / ENV_DY))
	if b < 0 or b >= ENV_NB:
		return -1
	var s := int(floor((atan2(d.x, d.z) + PI) / TAU * ENV_NS)) % ENV_NS
	return b * ENV_NS + s


## The cloth's radius at a point (the cell and its neighbours, so a hand between two cells clears both)
func _env_r(d: Vector3) -> float:
	var r := 0.0
	var a0 := atan2(d.x, d.z)
	for iy in 3:
		for ia in 3:
			var a := a0 + (ia - 1) * 0.5 * TAU / ENV_NS
			var i := env_index(Vector3(sin(a), d.y + (iy - 1) * 0.5 * ENV_DY, cos(a)))
			if i >= 0:
				r = maxf(r, cloth_env[i])
	return r


## A hand whose middle is inside the cloth's rest shape (in the hips' frame, so it turns with her) is moved straight
## out to HAND_CLEAR past it, by weight k.
func _hand_off_cloth(sk: Skeleton3D, arm: int, fore: int, hand: int, k: float) -> void:
	var hips := sk.get_bone_global_pose(_b.hips)
	var hx := sk.get_bone_global_pose(hand)
	var dir := (hx.origin - _gpos(sk, fore)).normalized()
	var m := hips.affine_inverse() * (hx.origin + dir * HAND_REACH)
	var rest_hips := sk.get_bone_global_rest(_b.hips)
	m = rest_hips.basis * m   # the hips' pose frame -> rest-frame axes (+Y up, +Z front)
	var r := Vector2(m.x, m.z).length()
	var need := _env_r(m) + HAND_CLEAR - r
	if need <= 0.0 or r < 1e-4:
		return
	var out := hips.basis * (rest_hips.basis.inverse() * Vector3(m.x / r, 0.0, m.z / r))
	_two_bone(sk, arm, fore, hand, hx.origin + out.normalized() * need * k)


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
static func _leg_two_bone(sk: Skeleton3D, thigh: int, knee: int, foot: int, Tw: Vector3, fwd: Vector3) -> void:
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
	T.y = minf(T.y, H.y - 0.55 * L)
	var dir := T - H
	var c := dir.length()
	if c < 1e-4:
		return
	dir /= c
	c = clampf(c, maxf(0.55 * L, absf(a - b) + 1e-3), L - 1e-3)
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
	elif fhl > 1e-4:
		po = fh
	else:
		return
	var x := (a * a - b * b + c * c) / (2.0 * c)
	var h := sqrt(maxf(0.0, a * a - x * x))
	var Kd := H + dir * x + po * h
	if Kd.y > H.y - 0.05 * a:
		Kd.y = H.y - 0.05 * a
		Kd = H + (Kd - H).normalized() * a
	_rot_global(sk, thigh, _from_to(K - H, Kd - H))
	K = _gpos(sk, knee)
	F = _gpos(sk, foot)
	_rot_global(sk, knee, _from_to(F - K, T - K))
