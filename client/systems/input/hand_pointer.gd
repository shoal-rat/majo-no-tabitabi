extends RefCounted
## A single index acts as one clutch. The pose at entry chooses a mode, then
## either index shape can steer it. Only fresh camera samples advance a dwell.
const WHEEL_MS := 390
const LOCK_MS := 420
const ASSIST_MS := 520
const CENTRE := Vector2(0.5, 0.38)
const SPAN := Vector2(0.52, 0.46)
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
var _origin := Vector2.ZERO
var _filtered := Vector2.ZERO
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


func interrupt() -> void:
	undecided = false
	point_hint = "point"
	candidate = null
	_frames = 0
	progress = 0.0
	if owns_wheel():
		wheel.set_finger_progress(0.0)


func begin(upright: bool, tip: Vector2, now: int) -> void:
	clear()
	_origin = tip
	_filtered = tip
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


func step(tip: Vector2, now: int) -> void:
	var elapsed := now - _last
	var dt := clampi(elapsed, 0, 120)
	_last = now
	_filtered = _filtered.lerp(tip, 1.0 - exp(-0.022 * dt))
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
		screen = ((_filtered - CENTRE) / SPAN + Vector2.ONE * 0.5).clamp(Vector2.ZERO, Vector2.ONE)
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
		_lock_delay = ASSIST_MS if assisted else LOCK_MS
	point_hint = "releaseLock" if release else ("assist" if _lock_delay == ASSIST_MS else "point")
	if _dwell(target, now, _lock_delay):
		mode = "locked" if provider.finger_lock(target) else "unlocked"
		interrupt()
