extends RefCounted
## Only the WebGL scene changes size. The canvas, HUD and pointer coordinates
## keep the browser's physical resolution. Use real draw time, never game time.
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


func resize(size: Vector2i, touch: bool) -> Vector2i:
	var target := size.max(Vector2i.ONE)
	if target != extent:
		var first := extent == Vector2i.ONE
		var budget := 950000.0 if touch else 2100000.0
		var current := budget if first else scale * scale * extent.x * extent.y
		extent = target
		var area := float(extent.x) * extent.y
		# Keep at least a 480p equivalent on small screens. Preserve the
		# measured pixel budget over rotation and live window resizes.
		minimum = clampf(sqrt((360000.0 if touch else 480000.0) / area), 0.54, 1.0)
		scale = clampf(sqrt(current / area), minimum, 1.0)
		_retry = 0.0
		reset()
	return resolution()


func resolution() -> Vector2i:
	return Vector2i((Vector2(extent) * scale).round()).max(Vector2i.ONE)


func reset() -> void:
	_warm = 1.5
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
	if seconds <= 0.0:
		return false
	if seconds > 0.75:
		reset()
		return false
	_retry = maxf(0.0, _retry - seconds)
	if _warm > 0.0:
		_warm -= seconds
		return false
	_time += seconds
	_frames += 1
	if _time < WINDOW:
		return false
	var cost := _time / _frames
	_frames = 0
	_time = 0.0
	# Undo a failed climb. Don't turn a 30 Hz display or a simulation
	# bottleneck into a permanent drop in resolution.
	if _trial > 0.0:
		var back := _trial
		_trial = 0.0
		if cost > maxf(_prior * 1.19, 0.023):
			_retry = 18.0
			return _change(back)
	if cost > 0.0365:
		_slow += 1
		_good = 0
		if _slow >= 2:
			_retry = 7.0
			return _change(scale - (0.13 if cost > 0.053 else STEP))
		return false
	_slow = 0
	if cost > 0.0345 or scale >= 1.0 or _retry > 0.0:
		_good = 0
		return false
	_good += 1
	if _good < (3 if cost <= 0.020 else 7):
		return false
	_trial = scale
	_prior = cost
	return _change(scale + STEP)
