extends RefCounted
## Godot 4.7.2 macOS emits NSEvent.delta * .03 for a precise pan, with the
## same event type for momentum. Keep the threshold in approximate points.
const POINTS := 320.0
const REST_MS := 185
const DEFAULTS := {"trackpadMode": "auto", "trackpadSwipe": true, "trackpadThreshold": 45.0,
	"trackpadReverse": false, "trackpadAim": 0.75}
const SHORTCUTS := {"attack": "KeyK", "cast": "KeyV"}

var enabled := false
var swipe_enabled := true
var reverse := false
var threshold := 45.0
var aim := 0.75
var zoom := 1.0
var _last := -1000
var _sum := Vector2.ZERO
var _zone := ""
var _spent := false


static func available(mode, mac: bool, handheld: bool) -> bool:
	return not handheld and (mode == "on" or (mode == "auto" and mac))


func configure(values: Dictionary, mac: bool, handheld: bool) -> void:
	var active := available(values.get("trackpadMode", "auto"), mac, handheld)
	swipe_enabled = values.get("trackpadSwipe", true) == true
	reverse = values.get("trackpadReverse", false) == true
	var distance = values.get("trackpadThreshold")
	var precision = values.get("trackpadAim")
	threshold = clampf(distance, 20.0, 100.0) if distance is float or distance is int else 45.0
	aim = clampf(precision, 0.4, 1.0) if precision is float or precision is int else 0.75
	if active != enabled:
		enabled = active
		zoom = 1.0
		_spent = true


## A stroke belongs to its first surface. Never let momentum select a spell
## after a map, wheel, charge or modal has gone away.
func block(now: int) -> void:
	_last = now
	_spent = true
	_sum = Vector2.ZERO


func swipe(points: Vector2, zone: String, now: int) -> int:
	if not enabled or not points.is_finite() or points == Vector2.ZERO:
		return 0
	if now - _last >= REST_MS or now < _last:
		_zone = zone
		_sum = Vector2.ZERO
		_spent = false
	_last = now
	if _zone != zone or (zone == "spell" and not swipe_enabled):
		_spent = true
	if _spent:
		return 0
	_sum += points
	var x := absf(_sum.x)
	var y := absf(_sum.y)
	if maxf(x, y) < threshold:
		return 0
	_spent = true
	if zone == "tabs":
		return int(signf(_sum.x if x > y else _sum.y))
	if y < x * 1.25:
		return 0
	return int(signf(_sum.y)) * (-1 if reverse and zone == "spell" else 1)


func magnify(factor: float, now: int) -> void:
	block(now)
	if enabled and is_finite(factor) and factor > 0.0:
		zoom = clampf(zoom / clampf(factor, 0.65, 1.5), 0.72, 1.40)
