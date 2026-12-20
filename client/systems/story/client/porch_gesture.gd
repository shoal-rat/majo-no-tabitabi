extends RefCounted
## Two hands over the porch rail. The soft side of the curled fingers
## lands first. Leave the other hand poised while the sleeve settles.
const SIDES := ["R", "L"]
const STRIKE := 0.083
var b
var pupil
var mentor
var centre := Vector3.ZERO
var _hold := {}
var _since := Vector2(1.0, 1.0)
var _weight := 0.0
var _strong := false


func start(stage, at: Vector3) -> void:
	b = stage
	centre = at
	var cast = G.sys("cast")
	mentor = cast.actor("fran") if cast else null
	var player = b.P()
	pupil = player.actor if player else null
	for side in SIDES:
		var sign_x := -1.0 if side == "R" else 1.0
		var axis := Vector3(-sign_x * 0.13, -sign_x * 0.18, sign_x).normalized()
		var palm := Basis(axis, Vector3.UP, axis.cross(Vector3.UP)).orthonormalized()
		_hold[side] = {"w": 0.0, "grip": Vector3(sign_x * 0.083, -0.024, 0), "palm": palm,
			"target": at, "curl": 0.89}


func _standing() -> bool:
	var p = b.P()
	if p == null or not is_instance_valid(pupil) or not pupil.pose or p.actor != pupil:
		return false
	var rel: Vector3 = p.pos - centre
	return p.grounded and not p.on_broom and not p.dead and p.speed < 0.32 and p.lock_t <= 0.0 \
		and absf(rel.x) < 0.16 and rel.z > -0.781 and rel.z < -0.51 and absf(rel.y) < 0.08 \
		and absf(angle_difference(0.0, p.yaw)) < 0.47


func frame() -> void:
	var cam = G.sys("camera")
	if not _standing() or not cam:
		return
	var aim := centre + Vector3(0, 1.042, -0.209)
	for side in [1.0, -1.0]:
		var eye := centre + Vector3(1.945 * side, 1.09, 1.215)
		if not cam.dialogue_blocked(aim, eye):
			cam.glance({"aim": aim, "eye": eye, "fov": 31.0, "pair": true},
				aim + Vector3(0, -0.045, 0.055), 10.1)
			return


func tap(n: int, matched: bool) -> void:
	_since[(n - 1) % 2] = 0.0
	_strong = matched


func _free() -> void:
	if not is_instance_valid(pupil) or not pupil.pose:
		return
	for side in SIDES:
		if is_same(pupil.reach[side], _hold[side]):
			pupil.reach[side] = null
	pupil.pose.partner_lean = Vector3.ZERO
	_weight = 0.0


func clear() -> void:
	_free()
	if is_instance_valid(mentor) and mentor.pose:
		mentor.pose.partner_lean = Vector3.ZERO


func tick(dt: float, pulse: float) -> void:
	_since += Vector2.ONE * dt
	if not is_instance_valid(mentor) or not mentor.pose or mentor.current != "sit":
		clear()
		return
	var time := minf(_since.x, _since.y)
	var impact := smoothstep(0.05, 0.105, time) * (1.0 - smoothstep(0.105, 0.341, time))
	var swing := (1.0 if _since.x < _since.y else -1.0) * impact
	mentor.pose.partner_lean = Vector3(0.07 + impact * 0.048, swing * 0.016, 0.078 + 0.034 * pulse)
	if not _standing():
		_free()
		return
	for side in SIDES:
		var old = pupil.reach[side]
		if old != null and not is_same(old, _hold[side]):
			_free()
			return
	_weight = move_toward(_weight, 1.0, dt * 3.8)
	pupil.pose.partner_lean = Vector3(0.225 + impact * 0.073, -swing * 0.046, 0.07) * _weight
	for i in 2:
		var k: float = _since[i]
		var side: String = SIDES[i]
		var sign_x := -1.0 if i == 0 else 1.0
		var strike := smoothstep(0, STRIKE, k) * (1.0 - smoothstep(0.098, 0.279, k))
		var follow := smoothstep(0.11, 0.291, k) * (1.0 - smoothstep(0.29, 0.57, k))
		var ready := Vector3(0.16 * sign_x, 1.072 + 0.011 * pulse, -0.261)
		# The fringe falls further down her left shoulder. Land on the
		# outside of the hair, where it rests on the blue mantle.
		var landing := Vector3(-0.109, 1.006, -0.143) if i == 0 else Vector3(0.122, 1.006, -0.177)
		if not _strong:
			landing.z -= 0.005
		var pos := ready.lerp(landing, strike) + Vector3(0.007 * sign_x, 0.042, -0.021) * follow
		var h: Dictionary = _hold[side]
		h.target = centre + pos
		h.w = _weight
		pupil.reach[side] = h
