class_name SeatLift
extends SkeletonModifier3D
## While she rides, her cloth goes over the broom instead of through it. She sits on the shaft with her legs to one
## side, so a skirt or coat around her hips can only keep the broom out if its hem passes over the broom on both
## sides of her seat. Each cloth chain (Actor.cloth_chains) gets a role from where it hangs at rest and keeps it while
## she rides: front of the leg or hips, LAP (follows her thighs into her lap); back, UNDER (hangs from her waist like
## a skirt, behind her seat and the shaft, instead of turning with the thigh into the seat); outer side, SIDE (lies
## along the broom's top, outward from her seat); sash tails, free. Skirt and coat panels sit 9-30 cm out from these
## leg chains, so the roles are what keeps the cloth itself clear: turned this way the outer face of every panel near
## the shaft ends up above it or behind it.
## One script, two places in the modifier stack (player.gd puts both):
##   pre  (after ActorPose, before the springs): the roots over the shaft are lifted clear of it and the first bone of
##        each UNDER and SIDE chain is set where its role says, so the springs swing about a seated drape instead of
##        the standing one.
##   post (after the springs): every segment that would pass through the shaft or the twig bundle is turned about its
##        joint just enough to clear them, to its role's side; a SIDE chain that would drop below the broom's top
##        rides along it instead. The springs keep their own state: this only bends what is drawn.
## The keep-out follows the broom mesh (BroomMesh): the shaft (r 0.023 m, -0.64 … +0.73 m along it) and the twig
## bundle (-0.46 … -1.17 m, flaring from 0.03 to 0.165 m and rising 0.09 m), plus MARGIN for the cloth's thickness.
##
##   lift.shaft = Transform3D   the broom holder in skeleton space (+Z along the shaft toward its tip, +Y up)
##   lift.w = 0..1              ride weight (0 = off)
##   lift.post = true           the after-springs stage

const CLEAR := 0.07       # m: axis to root: shaft radius (0.023) + the cloth's thickness and the skin's offset off its bones
const BAND := 0.12        # m: roots this far to either side of the shaft are lifted, fading to none at the edge
const FLOOR := -0.02      # m: roots below this (under the shaft already) are left alone
const ZONE := Vector2(-0.7, 0.75)   # along the shaft (z): the part under her
const NEAR := 0.2         # m: chains whose root is this close to the shaft (x) are aimed by role in the pre stage
const AXIS := Vector2(0.006, -0.004)   # the shaft axis (x, y) in the holder frame (BroomMesh.shaft_rows, mean)
const MARGIN := 0.045     # m: cloth thickness + the skin's offset off its bones
const TAIL := 0.07        # m: the last bone's reach past its joint (the hem below the last joint)
## the twig bundle's section along the shaft: [z, centre y, half-width x, half-height y] (BroomMesh twig rows + twigs)
const TWIGS := [[-0.46, 0.0, 0.03, 0.03], [-0.567, 0.0, 0.05, 0.05], [-0.697, 0.005, 0.096, 0.084],
	[-0.85, 0.024, 0.147, 0.117], [-0.95, 0.052, 0.155, 0.122], [-1.06, 0.086, 0.165, 0.12], [-1.17, 0.09, 0.165, 0.12]]
const SHAFT_Z := Vector2(-0.64, 0.73)
const SHAFT_R := 0.023
const SAMPLES := 5
const LapDrape := preload("res://actors/lap_drape.gd")
enum { FREE, LAP, SIDE, UNDER }

var shaft := Transform3D.IDENTITY
var w := 0.0
var post := false
var lap_drape: LapDrape
var fixes := 0            # segments turned this frame, for tests and the perf probe
var _chains: Array[PackedInt32Array] = []
var _role := PackedInt32Array()
var _rear_ease := PackedFloat32Array()
var _tail_dir: PackedVector3Array = []   # last bone's own reach direction (bone space), per chain
var _hang: Array[Basis] = []             # root's rest rotation relative to the hips (UNDER: hang from the waist)
var _hips := -1
var _ok := false


func _resolve() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_chains = Actor.cloth_chains(sk)
	_role.clear()
	_rear_ease.clear()
	_tail_dir.clear()
	_hang.clear()
	_hips = sk.find_bone("J_Bip_C_Hips")
	var hr := sk.get_bone_global_rest(_hips).basis if _hips >= 0 else Basis.IDENTITY
	for ids in _chains:
		var r := ids[0]
		var p := sk.get_bone_parent(r)
		var v := sk.get_bone_global_rest(r).origin - (sk.get_bone_global_rest(p).origin if p >= 0 else Vector3.ZERO)
		var role := FREE
		if sk.get_bone_name(r).find("SashTail") < 0:
			role = LAP if v.z > 0.04 else (UNDER if v.z < -0.04 else SIDE)
		_role.append(role)
		# Ease the panel next to the bracing wrist toward the waist.
		# The shoulder can slide along the shaft as the rider accelerates.
		var rest := sk.get_bone_global_rest(r).origin
		_rear_ease.append(smoothstep(0.034, 0.145, rest.x) if role != FREE else 0.0)
		var last := ids[ids.size() - 1]
		var d := sk.get_bone_rest(last).origin
		_tail_dir.append(d.normalized() if d.length_squared() > 1e-8 else Vector3.DOWN)
		_hang.append(hr.inverse() * sk.get_bone_global_rest(r).basis)
	_ok = true


func _process_modification_with_delta(_dt: float) -> void:
	fixes = 0
	if w <= 0.001:
		if post and lap_drape and lap_drape.weight > 0.0:
			lap_drape.drape(get_skeleton())
		return
	if not _ok:
		_resolve()
	var sk := get_skeleton()
	if sk == null or _hips < 0:
		return
	var inv := shaft.affine_inverse()
	# her lap's side of the shaft (+1: +x): where the hips face
	var lap := signf((inv.basis * sk.get_bone_global_pose(_hips).basis.z).x)
	if lap == 0.0:
		lap = 1.0
	if post:
		_drape(sk, inv, lap)
		if lap_drape:
			# Push away from the lap as well as lifting. On a bank the
			# outside wrist otherwise runs into the folded edge.
			var ease := (shaft.basis.y * 0.030 - shaft.basis.x * (0.040 * lap)) * lap_drape.weight
			for c in _chains.size():
				if _rear_ease[c] > 0.0:
					var root := _chains[c][0]
					var g := sk.get_bone_global_pose(root)
					g.origin += ease * _rear_ease[c]
					sk.set_bone_global_pose(root, g)
			lap_drape.drape(sk)
	else:
		_seat(sk, inv, lap)


# ---- pre: lift the roots, aim the first bones ------------------------------------------------------------------------

func _seat(sk: Skeleton3D, inv: Transform3D, lap: float) -> void:
	var up := shaft.basis.y.normalized()
	var hips := sk.get_bone_global_pose(_hips)
	var zs := (inv * hips.origin).z
	for c in _chains.size():
		var ids: PackedInt32Array = _chains[c]
		var r := ids[0]
		var g := sk.get_bone_global_pose(r)
		var l := inv * g.origin   # in shaft space
		if l.z < ZONE.x or l.z > ZONE.y or absf(l.x - AXIS.x) > NEAR:
			continue
		var side := clampf(1.0 - absf(l.x - AXIS.x) / BAND, 0.0, 1.0)
		var need := CLEAR - (l.y - AXIS.y)
		if side > 0.0 and need > 0.0 and l.y >= FLOOR:
			g.origin += up * (need * side * side * (3.0 - 2.0 * side) * w)
			l = inv * g.origin
		var role := _role[c]
		if role == UNDER:
			var q0 := g.basis.get_rotation_quaternion()
			var q1 := (hips.basis.orthonormalized() * _hang[c]).get_rotation_quaternion()
			g.basis = Basis(q0.slerp(q1, w)).scaled(g.basis.get_scale())
		elif role == SIDE and ids.size() > 1:
			var b := inv * (g * sk.get_bone_pose(ids[1]).origin)
			var to := ride(l, l.distance_to(b), signf(l.z - zs))
			var d0 := shaft.basis * (b - l)
			var d1 := shaft.basis * (to - l)
			if d0.length_squared() > 1e-10 and d1.length_squared() > 1e-10:
				var q := Quaternion(d0.normalized(), d1.normalized())
				g.basis = Basis(Quaternion.IDENTITY.slerp(q, w)) * g.basis
		sk.set_bone_global_pose(r, g)


# ---- the broom's keep-out --------------------------------------------------------------------------------------------

## The broom's section at z (holder frame): Vector4(centre y, half-width, half-height, 1) with the cloth margin, or
## w = 0 where there is no broom.
static func section(z: float) -> Vector4:
	if z > SHAFT_Z.y or z < TWIGS[TWIGS.size() - 1][0]:
		return Vector4(0, 0, 0, 0)
	if z >= TWIGS[0][0]:
		return Vector4(AXIS.y, SHAFT_R + MARGIN, SHAFT_R + MARGIN, 1.0)
	for i in TWIGS.size() - 1:
		var a: Array = TWIGS[i]
		var b: Array = TWIGS[i + 1]
		if z <= a[0] and z >= b[0]:
			var f: float = (a[0] - z) / (a[0] - b[0])
			return Vector4(lerpf(a[1], b[1], f), maxf(lerpf(a[2], b[2], f), SHAFT_R) + MARGIN,
				maxf(lerpf(a[3], b[3], f), SHAFT_R) + MARGIN, 1.0)
	return Vector4(0, 0, 0, 0)


## How deep p (holder frame) is inside the broom's keep-out: > 0 inside (1 at the axis), <= 0 outside.
static func inside(p: Vector3) -> float:
	var s := section(p.z)
	if s.w == 0.0:
		return -1.0
	var u := Vector2((p.x - AXIS.x) / s.y, (p.y - s.x) / s.z)
	return 1.0 - u.length()


static func hits(a: Vector3, b: Vector3) -> bool:
	for k in SAMPLES:
		if inside(a.lerp(b, float(k + 1) / SAMPLES)) > 0.0:
			return true
	return false


## The top of the keep-out at z (holder frame), or far below where the broom ends.
static func top(z: float) -> float:
	var s := section(z)
	return s.x + s.z if s.w > 0.0 else -10.0


## A segment of length L from a laid along the broom's top, toward its tip (sz +1) or its twigs (-1); past the
## broom's end it drops.
static func ride(a: Vector3, L: float, sz: float) -> Vector3:
	if sz == 0.0:
		sz = -1.0
	var z1 := a.z + sz * L
	for it in 2:
		var dy := clampf(top(z1) - a.y, -0.85 * L, 0.6 * L)
		z1 = a.z + sz * sqrt(maxf(L * L - dy * dy, 0.0))
	# halfway up to where the next bone will have to be (the twigs flare and rise), so the chain stays nearly straight
	# instead of kinking up at the next joint, which would dip the cloth behind that joint into the shaft
	var y1 := maxf(top(z1), lerpf(a.y, top(z1 + sz * L), 0.5))
	var r := Vector3(AXIS.x + (a.x - AXIS.x) * 0.5, maxf(y1, a.y - 0.85 * L), z1)
	return a + (r - a).normalized() * L


## Where a segment from a (outside the keep-out) toward b should end instead, holder frame, same length: turned
## about a past the keep-out's edge on side sx (+1: +x, -1: -x, 0: the side it was heading for), a hair outward.
static func solve(a: Vector3, b: Vector3, sx: float) -> Vector3:
	var L := a.distance_to(b)
	var dz := b.z - a.z
	var s := section(0.5 * (a.z + b.z))
	if s.w == 0.0 or L < 1e-4:
		return b
	var d := Vector2((a.x - AXIS.x) / s.y, (a.y - s.x) / s.z)     # unit-circle space of the section
	if sx == 0.0:
		var q := (b.x - AXIS.x) / s.y
		sx = signf(q) if absf(q) > 0.2 else (signf(d.x) if absf(d.x) > 0.02 else 1.0)
	var dl := maxf(d.length(), 1.02)
	var dn := d.normalized() if d.length_squared() > 1e-8 else Vector2(sx, 0.0)
	var al := atan2(dn.y, dn.x)
	var be := acos(1.0 / dl)
	var t1 := Vector2(cos(al + be), sin(al + be))
	var t2 := Vector2(cos(al - be), sin(al - be))
	var tp := t1 if t1.x * sx > t2.x * sx else t2
	var u := tp - dn * dl
	if u.length_squared() < 1e-10:
		u = Vector2(sx, -1.0)
	u = u.rotated(0.06 * signf(u.cross(dn)))   # a hair away from the broom
	var um := Vector2(u.x * s.y, u.y * s.z).normalized()
	var h := sqrt(maxf(L * L - dz * dz, 0.0))
	return a + Vector3(um.x * h, um.y * h, dz)


# ---- post: the drape -------------------------------------------------------------------------------------------------

func _drape(sk: Skeleton3D, inv: Transform3D, lap: float) -> void:
	var zs := (inv * sk.get_bone_global_pose(_hips).origin).z
	for c in _chains.size():
		var ids: PackedInt32Array = _chains[c]
		var role := _role[c]
		var sx := 0.0
		if role == LAP:
			sx = lap
		elif role == UNDER:
			sx = -lap
		var n := ids.size()
		var sz := signf((inv * sk.get_bone_global_pose(ids[0]).origin).z - zs)
		for k in n:
			var g := sk.get_bone_global_pose(ids[k])
			var a := inv * g.origin
			var b: Vector3
			if k + 1 < n:
				b = inv * sk.get_bone_global_pose(ids[k + 1]).origin
			else:
				b = inv * (g * (_tail_dir[c] * TAIL))
			var L := a.distance_to(b)
			var to := b
			if role == SIDE and section(a.z).w > 0.0 and absf(a.x - AXIS.x) < NEAR and a.y > AXIS.y \
					and (b.y < top(b.z) or (b.z - a.z) * sz < 0.5 * L):   # on the broom, outward: its outer face up
				to = ride(a, L, sz)
			elif inside(a) <= 0.0 and hits(a, b):
				to = solve(a, b, sx)
				if hits(a, to):
					to = ride(a, L, sz) if a.y > AXIS.y else solve(a, b, -sx if sx != 0.0 else -signf(a.x - AXIS.x))
			else:
				continue
			var d0 := shaft.basis * (b - a)
			var d1 := shaft.basis * (to - a)
			if d0.length_squared() < 1e-10 or d1.length_squared() < 1e-10:
				continue
			g.basis = Basis(Quaternion(d0.normalized(), d1.normalized())) * g.basis
			sk.set_bone_global_pose(ids[k], g)
			fixes += 1
