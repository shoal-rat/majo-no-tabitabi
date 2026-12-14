extends RefCounted
## One reusable scorer for both the world and the practice disks. Distances
## are in viewport heights so the same gesture works at any render scale.
const DIRECT := 0.044
const TIE := 0.012
var mark := Vector2.ZERO
var runner_mark := Vector2.ZERO
var margin := INF
var miss := INF
var sweeping := false
var _size := Vector2.ONE
var _tip := Vector2.ZERO
var _lead := Vector2.ZERO
var _best := INF
var _second := INF


func begin(size: Vector2, uv: Vector2, velocity: Vector2) -> void:
	_size = size
	_tip = uv * size
	var speed := velocity * size / size.y
	# A brief lead favours the target being approached. It cannot reach
	# beyond the actual fingertip's search area or confirm during a sweep.
	# Ignore small reversals from sensor jitter near the midpoint.
	_lead = speed.normalized() * clampf((speed.length() - 0.16)*0.065, 0.0, 0.026)
	sweeping = speed.length_squared() > 1.44
	_best = INF
	_second = INF
	miss = INF
	margin = INF


## Cheap rejection before querying line of sight. Small silhouettes get
## more help. An established candidate gets a little room for hand tremor.
func near(gap: float, radius: float, previous: bool) -> bool:
	var r := minf(radius / _size.y, 0.14)
	var padding := lerpf(0.088, 0.060, r / 0.14)
	return gap / _size.y <= r + padding + (0.016 if previous else 0.0)


## Keep the best two visible candidates. Projected body distance matters
## more than depth, with a centre term to separate overlapping silhouettes.
func offer(anchor: Vector2, gap: float, radius: float, previous: bool, depth := 0.0) -> bool:
	var offset := (anchor - _tip) / _size.y
	var d := gap / _size.y
	var edge := maxf(0.0, d - minf(radius / _size.y, 0.14))
	var score := 0.62*edge + 0.38*d + 0.24*offset.length()
	score += 0.0004*minf(depth, 35.0) - 0.55*offset.normalized().dot(_lead)
	if previous:
		score -= minf(0.024, offset.length()*0.32)
	var wins := score < _best
	if wins:
		_second = _best
		runner_mark = mark
		_best = score
		mark = anchor / _size
		miss = edge
	elif score < _second:
		_second = score
		runner_mark = anchor / _size
	margin = _second - _best
	return wins


func ambiguous() -> bool:
	# Two bodies directly on the same sight line are resolved by depth.
	return margin < TIE and ((mark - runner_mark) * _size).length() > _size.y*0.018
