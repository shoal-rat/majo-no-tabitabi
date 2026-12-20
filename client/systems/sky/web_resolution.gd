extends RefCounted
## Only the 3D scene changes size. The canvas, HUD and pointer coordinates
## keep the window resolution. Use elapsed draw time, never game time.
const WINDOW := 1.25
const STEP := 0.085
var extent := Vector2i.ONE
var scale := 1.0
var minimum := 1.0
var _warm := 0.0
var _time := 0.0
var _frames := 0
var _good := 0
var _slow := 0
var _retry := 0.0
var _prior := 0.0
var _trial := 0.0
var _worst := 0.0
var _touch := false
var _cap := 0
var _adaptive := true
var _before_cost := 0.0
var _before_scale := 1.0
var _flat := 0.0


## Native Android already supplies the tier's ceiling as the extent.
## The player can change the frame cap without a restart.
func set_cap(fps: int, adaptive := true) -> void:
	if fps == _cap and adaptive == _adaptive:
		return
	# A previous 60 Hz workload says little about available detail at 30.
	if not adaptive or (_cap == 60 and fps == 30):
		scale = 1.0
	_cap = fps
	_adaptive = adaptive
	_retry = 0.0
	reset()


func resize(size: Vector2i, touch: bool) -> Vector2i:
	_touch = touch
	var target := size.max(Vector2i.ONE)
	if target != extent:
		var first := extent == Vector2i.ONE
		var budget := 950000.0 if touch else 2100000.0
		var area := float(target.x) * target.y
		var current := budget if first else scale * scale * extent.x * extent.y
		extent = target
		if _cap > 0:
			# Android already supplies a tier-limited viewport. Small launch/resume
			# surfaces are not measurements of GPU performance. Keep the measured
			# fraction, not the previous area. Floors at full size are 480/600/720.
			minimum = clampf(480.0 / target.y, 2.0 / 3.0, 1.0)
			scale = clampf(scale, minimum, 1.0)
		else:
			# Browser rotations preserve measured work, including the initial DPR budget.
			minimum = clampf(sqrt((360000.0 if touch else 480000.0) / area), 0.54, 1.0)
			scale = clampf(sqrt(current / area), minimum, 1.0)
		_retry = 0.0
		reset()
	return resolution()


func resolution() -> Vector2i:
	return Vector2i((Vector2(extent) * scale).round()).max(Vector2i.ONE)


func reset() -> void:
	_warm = 1.5
	_worst = 0.0
	_before_cost = 0.0
	_flat = 0.0
	_time = 0.0
	_frames = 0
	_good = 0
	_slow = 0
	_trial = 0.0


func _change(next: float) -> bool:
	var before := scale
	scale = clampf(next, minimum, 1.0)
	_good = 0
	_slow = 0
	if is_equal_approx(before, scale):
		return false
	_warm = 0.65
	return true


## Return true only on an actual step. Do not feed load screens, pause time
## or a tab's first frame after suspension into the cost estimator.
func sample(seconds: float) -> bool:
	if not _adaptive or seconds <= 0.0:
		return false
	if seconds > 0.75:
		reset()
		return false
	_retry = maxf(0.0, _retry - seconds)
	if _warm > 0.0:
		_warm -= seconds
		return false
	_time += seconds
	_worst = maxf(_worst, seconds)
	_frames += 1
	if _time < WINDOW:
		return false
	# Discount one isolated upload/compilation stall in a full window.
	var cost := (_time - _worst) / (_frames - 1) if _frames >= 8 else _time / _frames
	_worst = 0.0
	_frames = 0
	_time = 0.0
	# Undo a failed climb. Don't turn a 30 Hz display or a simulation
	# bottleneck into a permanent drop in resolution.
	if _trial > 0.0:
		var back := _trial
		_trial = 0.0
		if cost > maxf(_prior * 1.19, 0.0185 if _cap == 60 else 0.023):
			_retry = 18.0
			return _change(back)
	var pace := 0.5 if _cap == 60 else 1.0
	if _flat > 0.0:
		if cost > 0.0365 * pace and absf(cost - _flat) < 0.105 * _flat:
			return false
		_flat = 0.0
	# Fewer pixels won't help a geometry or simulation bottleneck.
	# After two downshifts with virtually no change, restore detail and
	# wait for a new workload instead of cycling down to a blurry floor.
	if _before_cost > 0.0:
		if absf(cost - _before_cost) >= 0.04 * _before_cost or cost <= 0.0365 * pace:
			_before_cost = 0.0
		elif _before_scale - scale >= 0.15 or is_equal_approx(scale, minimum):
			_flat = cost
			_before_cost = 0.0
			return _change(_before_scale)
	if cost > 0.0365 * pace:
		_slow += 1
		_good = 0
		if _slow >= 2:
			_retry = 7.0
			if _touch and _before_cost == 0.0 and scale > minimum:
				_before_cost = cost
				_before_scale = scale
			return _change(scale - (0.13 if cost > 0.053 * pace else STEP))
		return false
	_slow = 0
	if cost > 0.0345 * pace or scale >= 1.0 or _retry > 0.0:
		_good = 0
		return false
	_good += 1
	if _good < (3 if cost <= 0.020 and _cap != 60 else 7):
		return false
	_trial = scale
	_prior = cost
	return _change(scale + STEP)
