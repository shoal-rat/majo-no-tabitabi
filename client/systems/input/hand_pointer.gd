extends RefCounted
## A single index acts as one clutch. The pose at entry chooses a mode, then
## either index shape can steer it. Only fresh camera samples advance a dwell.
const WHEEL_MS := 390
const LOCK_MS := 420
const CENTRE := Vector2(0.5, 0.38)
const SPAN := Vector2(0.52, 0.46)
var room
var wheel
var mode := ""
var screen := Vector2.ZERO
var mark := Vector2.ZERO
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
	if not is_same(value, candidate):
		candidate = value
		_start = now
		_frames = 0
	_frames += 1
	progress = clampf(float(now - _start) / duration, 0.0, 1.0)
	return progress >= 1.0 and _frames >= 4


func step(tip: Vector2, now: int) -> void:
	var dt := clampi(now - _last, 0, 120)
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
		screen = ((_filtered - CENTRE) / SPAN + Vector2.ONE * 0.5).clamp(Vector2.ZERO, Vector2.ONE)
		var target = provider.finger_target(screen, candidate)
		if target != null:
			mark = provider.finger_mark
		if _dwell(target, now, LOCK_MS):
			mode = "locked" if provider.finger_lock(target) else "unlocked"
			interrupt()
