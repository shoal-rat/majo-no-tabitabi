extends "res://systems/byways/objective.gd"
## meet — be at a place at the right time: {at, r = 8, when: cond, hold = 1, wait? "hour" (a hotspot offers to sit it out),
## still? (she has to stand there, on foot and without a spell, or whatever it is will not come), stir? [mark, piece]
## (that piece hears how far it has come: its `stir` from 0 to 1)}.

const Cond := preload("res://systems/byways/cond.gd")
var _t := 0.0
var _cast := 9.0


func enter(_restore: bool) -> void:
	if d.has("wait"):
		hot(place("at") + Vector3(0, 0.7, 0), "wait", _sit, {"radius": num("r", 8.0) * 0.6,
			"enabled": func(): return B.can_talk() and not over and not Cond.test(d.when, run)})


func _sit() -> void:
	B.talking = true
	await B.rest_until(float(d.wait))
	B.talking = false


func tick(dt: float, _near: bool) -> int:
	var P = pl()
	var p := place("at")
	_cast += dt
	var there := flat_to(p) < num("r", 8.0) * slack() and absf(P.pos.y - p.y) < 8.0 and Cond.test(d.when, run)
	if d.get("still", false):
		var calm: bool = there and not P.on_broom and P.speed < 0.6 and _cast > 5.0
		if there and not calm and _t > 1.5 and (P.speed > 1.5 or _cast < 0.5):
			miss()
			_t = minf(_t, 1.0)
		_t = _t + dt if calm else maxf(0.0, _t - dt * 1.5)
	else:
		_t = _t + dt if there else 0.0
	if d.has("stir"):
		var q = B.marks.piece(str(d.stir[0]), str(d.stir[1]))
		if q:
			q.stir = clampf(_t / num("hold", 1.0), 0.0, 1.0)
	return 1 if _t >= num("hold", 1.0) else 0


func on_event(name: String, e: Dictionary) -> void:
	if name == "spell:cast" and not e.get("failed", false):
		_cast = 0.0


func targets() -> Array:
	return [place("at")]


func progress() -> String:
	return "%d%%" % int(clampf(_t / num("hold", 1.0), 0.0, 1.0) * 100.0) if d.get("still", false) and _t > 0.1 else ""
