extends RefCounted
## A leg pushes the cloth it comes against and never pulls the cloth behind it. The skirt and coat chains are children of
## the thighs: a stride dragged the back of a coat forward into the skirt under it, and a seat dragged it through the
## hips. Each chain hangs from the waist as at rest and goes with its thigh only to the side where the leg presses on it.
## On a raised thigh (a seat, a broom, a kneeling leg) a long skirt lies along it whole and falls from the knee: straight on the
## thigh it stood out like a board, with the boots alone below it.
## Runs at the end of the pose layer, before the springs swing the chains about the place given here.
const SLACK := 0.14     # rad on either side of upright over which the leg takes a panel up
const EDGE := 0.04      # m before or behind its thigh from which a chain counts as front or back
const LEVEL := 0.67     # share of the hips' tilt that a standing coat's back does not take

var weight := 1.0       # 0: the chains stay on the thighs (seats with cloth fitted to the clip, bench_cloth.gd)
var open := false       # a coat open to her sides over a skirt of its own (lap_drape.gd): no leg comes before its fronts
var long := false       # it falls below the knee
var _hips := -1
var _root := PackedInt32Array()
var _thigh := PackedInt32Array()
var _knee := PackedInt32Array()
var _way := PackedVector2Array()     # the side of the leg the cloth is on: (+1 left, -1 right, +1 before, -1 behind)
var _rest: Array[Transform3D] = []   # root in the frame of the hips
var _upright := PackedVector2Array() # the thigh's own angles at rest
var _next := PackedInt32Array()      # the joint at the height of the knee
var _shin: Array[Transform3D] = []   # and its place in the frame of the shin
var _up := Vector3.UP                # up at rest, in the frame of the hips


func bind(sk: Skeleton3D) -> void:
	_hips = sk.find_bone("J_Bip_C_Hips")
	if _hips < 0:
		return
	var home := sk.get_bone_global_rest(_hips).affine_inverse()
	_up = home.basis * Vector3.UP
	for ids in Actor.cloth_chains(sk, false):
		var up := sk.get_bone_parent(ids[0])
		var leg := sk.get_bone_name(up) if up >= 0 else ""
		if not leg.ends_with("_UpperLeg"):
			continue
		var knee := sk.find_bone(leg.replace("UpperLeg", "LowerLeg"))
		if knee < 0:
			continue
		var r := home * sk.get_bone_global_rest(ids[0])
		var t := home * sk.get_bone_global_rest(up).origin
		var ahead := r.origin.z - t.z
		_root.append(ids[0])
		_thigh.append(up)
		_knee.append(knee)
		_rest.append(r)
		_way.append(Vector2(0.0, signf(ahead)) if absf(ahead) > EDGE else Vector2(1.0 if leg.contains("_L_") else -1.0, 0.0))
		_upright.append(_angles(home * sk.get_bone_global_rest(knee).origin - t))
		_next.append(ids[1] if ids.size() > 1 else -1)
		_shin.append(sk.get_bone_global_rest(knee).affine_inverse() * sk.get_bone_global_rest(ids[1]) if ids.size() > 1 else Transform3D.IDENTITY)


static func _angles(d: Vector3) -> Vector2:
	return Vector2(atan2(d.x, -d.y), atan2(d.z, -d.y))


## `ride` (0..1): on the broom the fronts go into her lap with the thighs. `still` (0..1): she stands.
func apply(sk: Skeleton3D, ride := 0.0, still := 0.0) -> void:
	if weight < 0.001 or _root.is_empty():
		return
	var hips := sk.get_bone_global_pose(_hips)
	var inv := hips.affine_inverse()
	# Hips pitched forward in a low stance took the back of the coat up with them: it stood out from the waist and curled in again at
	# the hem, round like a ball. Cloth hangs towards the ground, so in a stance it keeps a third of their tilt.
	var level := Basis.IDENTITY
	if open and still > 0.001:
		level = Basis(Quaternion.IDENTITY.slerp(Quaternion((hips.basis * _up).normalized(), Vector3.UP), LEVEL * still))
	for i in _root.size():
		var leg := inv * sk.get_bone_global_pose(_knee[i]).origin - inv * sk.get_bone_global_pose(_thigh[i]).origin
		var turn := _angles(leg) - _upright[i]
		var way := _way[i]
		var press := way.x * turn.x if way.x != 0.0 else way.y * turn.y
		var pull := (1.0 - (smoothstep(0.0, 2.0 * SLACK, press) if way.x != 0.0 else smoothstep(-SLACK, SLACK, press))) * weight
		if open and way.y > 0.0:
			pull = lerpf(weight, pull, ride)
		elif open and way.y < 0.0:
			# behind her it stands off a hand's breadth: the leg reaches it late
			pull = (1.0 - smoothstep(0.25, 0.90, press)) * weight
		var lap := smoothstep(0.75, 1.2, turn.y) * weight if long else 0.0
		pull *= 1.0 - lap
		if pull > 0.001:
			var home := hips * _rest[i]
			if open and way.y < 0.0:
				home.basis = level * home.basis
			sk.set_bone_global_pose(_root[i], sk.get_bone_global_pose(_root[i]).interpolate_with(home, pull))
		if lap > 0.001 and _next[i] >= 0:
			var on := sk.get_bone_global_pose(_next[i])
			var down := sk.get_bone_global_pose(_knee[i]) * _shin[i]
			sk.set_bone_global_pose(_next[i], Transform3D(Basis(on.basis.get_rotation_quaternion().slerp(down.basis.get_rotation_quaternion(), lap))
				.scaled(on.basis.get_scale()), on.origin.lerp(down.origin, 0.5 * lap)))
