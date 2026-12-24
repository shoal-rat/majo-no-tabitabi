extends RefCounted
## Desktop: the 3D view gives up pixels before it gives up frames. The window, the HUD and the pointer keep their full
## resolution, render/upscale.gdshader brings the picture back to it. Fed with the time between two frames of play.
## Down: two looks in a row over the budget, by as much as the time asks for. Up: after some calm seconds, one step; a
## step up that costs the frame rate is taken back, and the next try waits twice as long. Where fewer pixels bring
## nothing (the processor or the display is the narrow place) the detail comes back and stays.
const LOOK := 0.6                 # s: one look at the frame times
const BUDGET := 0.0181            # s: slower than this is not 60 frames a second
const CALM := 0.0173              # s: at or under this there may be room
const AIM := 0.0155               # s: what a step down aims at
const UP := 1.09
const PATIENCE := 9               # calm looks before a step up
const FLOOR_AREA := 921600.0      # 1280x720, never less
const START_AREA := 2650000.0     # a little over 1080p: a larger window starts there and climbs if the GPU has room

var extent := Vector2i.ONE
var scale := 1.0
var minimum := 1.0
var adaptive := true
var fixed := 1.0                  # the scale while not adaptive (--view-scale)
var _warm := 0.0
var _time := 0.0
var _worst := 0.0
var _frames := 0
var _slow := 0
var _good := 0
var _trial := 0.0                 # the scale before a step up that still has to prove itself
var _wait := 15.0
var _retry := 0.0
var _before := Vector2.ZERO       # (scale, cost) before the steps down of one slow stretch
var _flat := 0.0                  # the cost that did not care for pixels


func resize(size: Vector2i, _touch := false) -> Vector2i:
	var target := size.max(Vector2i.ONE)
	if target != extent:
		var first := extent == Vector2i.ONE
		var area := float(target.x) * target.y
		var drawn := scale * scale * extent.x * extent.y
		extent = target
		minimum = clampf(sqrt(FLOOR_AREA / area), 0.5, 1.0)
		if not adaptive:
			scale = fixed
		elif first or scale < 0.999:
			scale = clampf(sqrt((START_AREA if first else drawn) / area), minimum, 1.0)
		_retry = 0.0
		reset()
	return resolution()


func resolution() -> Vector2i:
	if scale > 0.999:
		return extent
	return Vector2i((Vector2(extent) * scale * 0.5).round()) * 2


func set_adaptive(on: bool) -> void:
	if on == adaptive:
		return
	adaptive = on
	scale = 1.0 if not on else clampf(sqrt(START_AREA / (float(extent.x) * extent.y)), minimum, 1.0)
	_wait = 15.0
	_retry = 0.0
	reset()


func reset() -> void:
	_warm = 1.5
	_time = 0.0
	_worst = 0.0
	_frames = 0
	_slow = 0
	_good = 0
	_trial = 0.0
	_before = Vector2.ZERO
	_flat = 0.0


func _change(next: float) -> bool:
	var was := scale
	scale = clampf(next, minimum, 1.0)
	if scale > 0.97:
		scale = 1.0
	_slow = 0
	_good = 0
	_warm = 0.5
	return not is_equal_approx(was, scale)


## True only when the size changed.
func sample(seconds: float) -> bool:
	if not adaptive or seconds <= 0.0:
		return false
	if seconds > 0.5:             # a load, a suspended window
		reset()
		return false
	_retry = maxf(0.0, _retry - seconds)
	if _warm > 0.0:
		_warm -= seconds
		return false
	_time += seconds
	_worst = maxf(_worst, seconds)
	_frames += 1
	if _time < (LOOK if _trial <= 0.0 else LOOK * 0.5):   # a try upward is judged quickly
		return false
	# one stall in the look is a stall, not the pace
	var cost := (_time - _worst) / (_frames - 1) if _frames >= 6 else _time / _frames
	_time = 0.0
	_worst = 0.0
	_frames = 0
	if _trial > 0.0:
		var back := _trial
		_trial = 0.0
		if cost > BUDGET:
			_wait = minf(_wait * 2.0, 90.0)
			_retry = _wait
			return _change(back)
		_wait = maxf(15.0, _wait * 0.5)
	if cost > BUDGET:
		_good = 0
		if _flat > 0.0 and absf(cost - _flat) < 0.12 * _flat:
			return false
		_flat = 0.0
		_slow += 1
		if _slow < 2:
			return false
		_slow = 0
		if _before.y > 0.0 and _before.x - scale > 0.14 and cost > 0.95 * _before.y:
			var kept := _before.x
			_before = Vector2.ZERO
			_flat = cost
			return _change(kept)
		if scale <= minimum + 0.001:
			return false
		if _before.y == 0.0:
			_before = Vector2(scale, cost)
		return _change(scale * clampf(sqrt(AIM / cost), 0.82, 0.94))
	_slow = 0
	_flat = 0.0
	_before = Vector2.ZERO
	if scale >= 1.0 or _retry > 0.0 or cost > CALM:
		_good = 0
		return false
	_good += 1
	if _good < PATIENCE:
		return false
	var from := scale
	var moved := _change(scale * UP)
	_trial = from
	_warm = 0.2
	return moved
