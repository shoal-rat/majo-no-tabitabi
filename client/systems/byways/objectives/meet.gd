extends "res://systems/byways/objective.gd"
## meet — be at a place at the right time: {at, r = 8, when: cond, hold = 1, wait? "hour" (a hotspot offers to sit it out)}.

const Cond := preload("res://systems/byways/cond.gd")
var _t := 0.0


func enter(_restore: bool) -> void:
	if d.has("wait"):
		hot(place("at") + Vector3(0, 0.7, 0), "wait", _sit, {"radius": num("r", 8.0) * 0.6,
			"enabled": func(): return B.can_talk() and not over and not Cond.test(d.when, run)})


func _sit() -> void:
	B.talking = true
	await B.rest_until(float(d.wait))
	B.talking = false


func tick(dt: float, _near: bool) -> int:
	var p := place("at")
	var there := flat_to(p) < num("r", 8.0) and absf(here().y - p.y) < 8.0
	_t = _t + dt if there and Cond.test(d.when, run) else 0.0
	return 1 if _t >= num("hold", 1.0) else 0


func targets() -> Array:
	return [place("at")]
