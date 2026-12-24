extends RefCounted
## Shared offline pose corrections for the five town rigs. Keep the
## original stride and greeting. Only the resting side of a wave hangs
## at a fixed width. Use a swept arc to get around a gathering skirt.
const HOLDER := Transform3D(Basis.IDENTITY, Broom.SEAT)


static func apply(grips: ActorPose, fit, sk: Skeleton3D, state: String, t: float) -> void:
	if state in ["ride", "boost", "rwave", "mount", "dismount"]:
		fit.weight = seated(state, t)
		fit.brace = fit.weight
		fit.boost = 1.0 if state == "boost" else 0.0
		var front := 1.0
		if state == "rwave":
			front = 1.0 - smoothstep(0.0, 0.17, t) + smoothstep(0.80, 0.96, t)
		fit.fit(grips, sk, HOLDER, front)
	if state in ["mount", "dismount", "idle", "walk", "lookup", "wave"]:
		_swing(grips, sk, state, t, false)
		_swing(grips, sk, state, t, true)


# Gather the skirt before the broom unfolds and release it after departure.
static func seated(state: String, t: float, cloth := false) -> float:
	if state == "mount":
		return smoothstep(0.32, 0.57, t) if cloth else smoothstep(0.37, 0.67, t)
	if state == "dismount":
		return 1.0 - (smoothstep(0.18, 0.43, t) if cloth else smoothstep(0.0, 0.34, t))
	return 1.0


static func _swing(m: ActorPose, sk: Skeleton3D, state: String, t: float, right: bool) -> void:
	var b := m._b
	var upper: int = b.armR if right else b.armL
	var fore: int = b.foreR if right else b.foreL
	var hand: int = b.handR if right else b.handL
	if mini(upper, mini(fore, hand)) < 0:
		return
	var s := -1.0 if right else 1.0
	var origin := sk.get_bone_global_pose(upper).origin
	var wrist := sk.get_bone_global_pose(hand)
	var turn := 0.0
	var bend := wrist.origin.z
	var k := 1.0
	var target := wrist.origin
	var lift := 0.0
	if state == "mount" or state == "dismount":
		# Sweep before gripping. Closing even two samples early drives the
		# fingers through the lap on the way to the tip.
		var across := smoothstep(0.02, 0.54, t) if state == "mount" else 1.0 - smoothstep(0.16, 0.68, t)
		k = 1.0 - smoothstep(0.577, 0.676, t) if state == "mount" else smoothstep(0.0, 0.126, t)
		turn = across * PI * 0.5
		bend = lerpf(0.041, 0.0, across)
		lift = 0.083 * sin(PI * across)
		var extent := 0.256 + 0.038 * sin(PI * across)
		target.x = s * cos(turn) * extent
		target.z = bend - s * sin(turn) * extent
		target.y = origin.y - 0.35 + lift
	else:
		# Keep the clip's forward swing. The widest hips need more room
		# alongside the body than when the wrist is already in front. One width
		# for all five: they share their tracks, and the widest coat sets it.
		if state == "wave" and right:
			k = 1.0 - smoothstep(0.91, 1.05, target.y)
		target.x = s * (0.258 - 0.024 * smoothstep(0.062, 0.226, absf(bend)))
		target.y = maxf(target.y, origin.y - 0.362)
	if k < 0.001:
		return
	var frame := Basis(Vector3.UP, turn)
	m.arm_toward(sk, upper, fore, hand, target, frame * Vector3(0.45 * s, -0.2, -0.97), k)
	var at := sk.get_bone_global_pose(hand)
	var palm := frame * Basis(Vector3.RIGHT, -0.9 * bend) * Basis(Vector3.BACK, s * -1.49)
	at.basis = at.basis.orthonormalized().slerp(palm, k)
	sk.set_bone_global_pose(hand, at)
	m.relax_hand(sk, right, k, 0.81, 0.7)
