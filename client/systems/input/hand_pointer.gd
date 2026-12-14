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
	undecided = false
	point_hint = "point"
	candidate = null
	_frames = 0
	progress = 0.0
	if owns_wheel():
		wheel.set_finger_progress(0.0)


func begin(upright: bool, tip: Vector2, now: int, palm_radius := 0.0) -> void:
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
		step(tip, now)


func _dwell(value, now: int, duration: int) -> bool:
	if value == null:
		interrupt()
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


func step(tip: Vector2, now: int) -> void:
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
		_point(provider, velocity, now)


func _point(provider, velocity: Vector2, now: int) -> void:
	# A guess between two neighbours must not become certain merely because
	# it was shown last frame. Only a deliberate dwell gets hysteresis.
	var target = provider.finger_target(screen, candidate if _frames > 0 else null, velocity)
	if target == null:
		interrupt()
		return
	var pick = provider.finger_pick
	mark = pick.mark
	undecided = pick.ambiguous()
	other_mark = pick.runner_mark
	var release := is_same(provider.lock_target, target)
	var assisted: bool = pick.miss > pick.DIRECT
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
