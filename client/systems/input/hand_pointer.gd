extends RefCounted
## A single index acts as one clutch. The pose at entry chooses a mode, then
## either index shape can steer it. Only fresh camera samples advance a dwell.
const WHEEL_MS := 390
const LOCK_MS := 315
const ASSIST_MS := 415
const RELEASE_MS := 420
const CENTRE := Vector2(0.5, 0.38)
const SPAN := Vector2(0.38, 0.34)
# One Euro filter in guide units. Slow movements get a steadier cursor.
const MIN_HZ := 1.65
const SPEED_GAIN := 13.0
const DERIVATIVE_HZ := 3.0
var room
var wheel
var mode := ""
var screen := Vector2.ZERO
var mark := Vector2.ZERO
var other_mark := Vector2.ZERO
var undecided := false
var point_hint := "point"
var _lock_delay := LOCK_MS
var candidate = null
var progress := 0.0
var _neutral := CENTRE
var _span := SPAN
var _rest_y := CENTRE.y
var _origin := Vector2.ZERO
var _filtered := Vector2.ZERO
var _raw := Vector2.ZERO
var _speed := Vector2.ZERO
var _start := 0
var _last := 0
var _frames := 0
var _paused_sample := false
var _eye_origin := Vector3.ZERO
var _eye_tip := Vector2.ZERO
var _last_eye := Vector2.ZERO
var _eye_filtered := Vector2.ZERO
var _eye_since := 0
var _aim_offset := Vector2.ZERO
var _settle_until := 0


func clear() -> void:
	if owns_wheel():
		wheel.close_wheel(false)
	wheel = null
	mode = ""
	interrupt()


func owns_wheel() -> bool:
	return is_instance_valid(wheel) and wheel.open and wheel.finger


func has_selection() -> bool:
	if mode == "locked" or mode == "selected":
		return true
	if mode != "point":
		return false
	# Pointing into open space leaves an existing lock intact. Returning
	# to the palm should feel the same as right after confirming it.
	var provider = room if is_instance_valid(room) else G.sys("combat")
	return provider != null and is_instance_valid(provider.lock_target)


func interrupt() -> void:
	_eye_origin = Vector3.ZERO
	_last_eye = Vector2.ZERO
	_eye_filtered = Vector2.ZERO
	_eye_tip = Vector2.ZERO
	_aim_offset = Vector2.ZERO
	_settle_until = 0
	_reset_dwell()


func _reset_dwell() -> void:
	_paused_sample = false
	undecided = false
	point_hint = "point"
	candidate = null
	_frames = 0
	progress = 0.0
	if owns_wheel():
		wheel.set_finger_progress(0.0)


func begin(upright: bool, tip: Vector2, now: int, palm_radius := 0.0, eyes := Vector3.ZERO) -> void:
	clear()
	_neutral = CENTRE
	_span = SPAN
	# Take a single measurement. Changes in apparent hand size must
	# never move an active cursor or restart a dwell.
	_rest_y = CENTRE.y + clampf(palm_radius - 0.14, 0.0, 0.12)
	if not upright and palm_radius > 0.0:
		# A close hand moves farther across the guide. Make room for a
		# sweep without clipping at the rim. Keep distant hands sensitive.
		var near := smoothstep(0.12, 0.16, palm_radius)
		_span = SPAN.lerp(Vector2(0.56, 0.56), near)
		# Learn the player's resting height, leaving the extremes free
		# for deliberate high and low points. Practice disks sit above
		# centre. World targets keep the normal horizon.
		var height := clampf(tip.y, 0.32, 0.64)
		# When the finger starts just above eye level, a fast camera
		# may catch the hand before it finishes dropping into place.
		if near == 1.0 and tip.y == height and eyes.y > tip.y and eyes.y - tip.y < eyes.z * 0.35:
			_settle_until = now + 120
		if is_instance_valid(room):
			height += _span.y * 0.10
		_neutral.y = lerpf(_rest_y, height, near)
	_origin = tip if upright else _neutral
	_filtered = tip
	_raw = tip
	_speed = Vector2.ZERO
	_last = now
	if upright:
		var ui = G.sys("ui")
		if not ui:
			return
		wheel = room.wheel if is_instance_valid(room) else ui.scr("wheel")
		if not wheel or wheel.open:
			wheel = null
			return
		mode = "choose"
		wheel.open_wheel(true, true)
	else:
		mode = "point"
		step(tip, now, eyes)


func _dwell(value, now: int, duration: int) -> bool:
	if value == null:
		_reset_dwell()
		return false
	if _frames == 0 or not is_same(value, candidate):
		candidate = value
		_start = now
		_frames = 0
	_frames += 1
	progress = clampf(float(now - _start) / duration, 0.0, 1.0)
	return progress >= 1.0 and _frames >= 4


func _alpha(hz: float, dt: float) -> float:
	var k := TAU * hz * dt
	return k / (1.0 + k)


# Compare changes of the eye-to-tip ray with the original hand motion.
# A laptop camera cannot recover depth. Keep only the component shared by
# the head and the hand. Looking around with a still finger gives no vote.
func _parallax(eyes: Vector3, tip: Vector2, now: int, elapsed: int) -> Vector2:
	if not eyes.is_finite() or eyes.z < 0.08 or eyes.z > 0.44 or absf(eyes.x - 0.5) > 0.48 or absf(eyes.y - 0.5) > 0.48:
		_eye_origin = Vector3.ZERO
		_settle_until = 0
		return Vector2.ZERO
	var midpoint := Vector2(eyes.x, eyes.y)
	var origin := Vector2(_eye_origin.x, _eye_origin.y)
	if _eye_origin.z == 0.0 or elapsed > 250 or absf(eyes.z - _eye_origin.z) > _eye_origin.z * 0.32 \
			or midpoint.distance_to(_last_eye) > eyes.z * 0.38 or midpoint.distance_to(origin) > eyes.z * 0.32:
		if _eye_origin.z > 0.0:
			_settle_until = 0
		_eye_origin = eyes
		_eye_tip = tip
		_last_eye = midpoint
		_eye_filtered = midpoint
		_eye_since = now
		return Vector2.ZERO
	if _settle_until > 0 and now <= _settle_until:
		# Only follow actual downward finger travel towards the initial
		# eye line. A moving or lowered face cannot drag a still cursor.
		var rest := minf(_eye_tip.y + 0.05, minf(_eye_origin.y, _filtered.y))
		var height := minf(0.64, rest) + (_span.y * 0.10 if is_instance_valid(room) else 0.0)
		_origin.y += maxf(0.0, height - _neutral.y)
		_neutral.y = maxf(_neutral.y, height)
	# Compare the current pair with a moving rest position. The fast
	# filter damps landmark jitter. The slower one forgets old turns.
	_last_eye = midpoint
	_eye_filtered = _eye_filtered.lerp(midpoint, 1.0 - exp(-0.018 * maxf(0.0, elapsed)))
	var drift := _eye_filtered - origin
	var blend := 1.0 - exp(-0.0009 * maxf(0.0, elapsed))
	_eye_origin = _eye_origin.lerp(eyes, blend)
	_eye_tip = _eye_tip.lerp(tip, blend)
	# Scale the noise floor with apparent interocular distance.
	var amount := drift.length() * smoothstep(0.06, 0.13, drift.length() / _eye_origin.z)
	if now - _eye_since < 140 or amount <= 0.0:
		return Vector2.ZERO
	var direction := drift.normalized()
	var shared := maxf(0.0, (tip - _eye_tip).dot(direction))
	return -direction * minf(amount, shared) / _span


func step(tip: Vector2, now: int, eyes := Vector3.ZERO) -> void:
	var elapsed := now - _last
	_last = now
	if elapsed > 250:
		_filtered = tip
		_speed = Vector2.ZERO
	elif elapsed > 0:
		var dt := elapsed * 0.001
		_speed = _speed.lerp((tip - _raw) / dt, _alpha(DERIVATIVE_HZ, dt))
		_filtered = _filtered.lerp(tip, _alpha(MIN_HZ + SPEED_GAIN * _speed.length(), dt))
	_raw = tip
	if mode == "choose":
		if not owns_wheel():
			clear()
			return
		var offset := _filtered - _origin
		var slot: int = wheel.move_finger(offset)
		var selectable: bool = slot >= 0 and not wheel.slots[slot].locked
		var confirmed := _dwell(slot if selectable else null, now, WHEEL_MS)
		wheel.set_finger_progress(progress)
		if confirmed:
			mode = "selected"
			wheel.close_wheel(true)
			wheel = null
			interrupt()
	elif mode == "point":
		var provider = room if is_instance_valid(room) else G.sys("combat")
		if not provider:
			clear()
			return
		var before := screen
		var bias := _parallax(eyes, tip, now, elapsed)
		# As a low hand rises, give back excess travel gradually. A slope
		# below one keeps the cursor moving throughout the return.
		if _neutral.y > _rest_y:
			_neutral.y = minf(_neutral.y, _rest_y + maxf(0.0, _filtered.y - _rest_y) * 0.88 + 0.08)
		# Slide the active area at the rim so reversing takes effect immediately.
		var slack := ((_filtered - _neutral).abs() - _span * 0.08).max(Vector2.ZERO) * 0.8
		_origin = _origin.clamp(_neutral - slack, _neutral + slack)
		var offset := (_filtered - _origin).clamp(-_span * 0.5, _span * 0.5)
		_origin = _filtered - offset
		screen = offset / _span + Vector2.ONE * 0.5
		var velocity := Vector2.ZERO
		if elapsed > 0 and elapsed <= 250:
			velocity = (screen - before) * (1000.0 / elapsed)
		_point(provider, velocity, now, bias, elapsed)


func _point(provider, velocity: Vector2, now: int, bias: Vector2, elapsed := 0) -> void:
	# Do not introduce a new correction late in a dwell. A missing or
	# reversed cue immediately restores the unassisted position.
	if progress < 0.6:
		_aim_offset = bias.limit_length(0.08)
	elif bias.dot(_aim_offset) <= 0.0:
		_aim_offset = Vector2.ZERO
	# Only an actual dwell gets hysteresis. Keep the visible finger and
	# sweep velocity independent of the estimate used for picking.
	var previous = candidate if _frames > 0 else null
	var aim := (screen + _aim_offset).clamp(Vector2.ZERO, Vector2.ONE)
	var target = provider.finger_target(aim, previous, velocity)
	# Releasing a lock always needs an unassisted, unambiguous point.
	if _aim_offset != Vector2.ZERO and target != null and is_same(target, provider.lock_target):
		target = provider.finger_target(screen, previous, velocity)
	if target == null:
		_reset_dwell()
		return
	var pick = provider.finger_pick
	mark = pick.mark
	undecided = pick.ambiguous()
	other_mark = pick.runner_mark
	var release := is_same(provider.lock_target, target)
	var assisted: bool = pick.miss > pick.DIRECT
	# At high camera rates a tiny jump after repeated frames can look
	# like a sweep. One such sample on the same target earns no time.
	if pick.sweeping and not undecided and not release and not _paused_sample \
			and _frames >= 3 and is_same(candidate, target) and velocity.length() <= 1.4 \
			and elapsed > 0 and elapsed <= 75:
		_paused_sample = true
		_start += elapsed
		return
	_paused_sample = false
	if undecided or pick.sweeping or (release and assisted):
		candidate = target
		_frames = 0
		progress = 0.0
		point_hint = "adjust" if undecided or release else "point"
		return
	if _frames == 0 or not is_same(candidate, target):
		_lock_delay = RELEASE_MS if release else (ASSIST_MS if assisted else LOCK_MS)
	point_hint = "releaseLock" if release else ("assist" if _lock_delay == ASSIST_MS else "point")
	if _dwell(target, now, _lock_delay):
		mode = "locked" if provider.finger_lock(target) else "unlocked"
		interrupt()
