extends Node
## G.sys("magic"): the one name combat and craft call (docs/systems/magic.md). It forwards to G.sys("elements") and
## G.sys("spells"); each call copes with either being absent.


func _E():
	return G.sys("elements")


func _S():
	return G.sys("spells")


## her live spell projectiles (combat's counter-casts and shields aim at them)
var projectiles: Array:
	get:
		var s = _S()
		return s.projectiles if s else []


## combat: one of her projectiles met a foe bolt (combat already released the bolt)
func clash(proj, shot) -> void:
	var s = _S()
	if s == null or proj == null or not proj.alive:
		return
	var wa: float = s._weight(proj)
	var wb := float(shot.get("power", 1.0)) if shot is Dictionary else 1.0
	if absf(wa - wb) < 0.18 * maxf(wa, wb) or wb > wa:
		s.proj.release(proj, "clash")
	else:
		proj.power = maxf(0.2, proj.power * (wa - wb) / wa)
	s.add_gauge(0.05)


func wind_at(pos: Vector3) -> Vector3:
	var e = _E()
	return e.wind_at(pos) if e else Vector3.ZERO


## scorched ground: [{x, z, r, level, t}] (craft's rewind reads them)
var burns: Array:
	get:
		var e = _E()
		return e.burns if e else []


func unburn(x: float, z: float, r: float, level := 0.0) -> int:
	var e = _E()
	return e.unburn(x, z, r, level) if e else 0


func scars() -> Array:
	var e = _E()
	return e.scars() if e else []


func uncarve(x: float, z: float, r: float, k: float) -> int:
	var e = _E()
	return e.uncarve(x, z, r, k) if e else 0


func field_at(pos: Vector3, kind := "") -> Dictionary:
	var e = _E()
	return e.field_at(pos, kind) if e else {}


func apply(element: String, pos: Vector3, radius := 1.0, power := 1.0, info: Dictionary = {}) -> Dictionary:
	var e = _E()
	return e.apply(element, pos, radius, power, info) if e else {}


func cast(id: String, form := "small", o: Dictionary = {}) -> Dictionary:
	var s = _S()
	return s.cast(id, form, o) if s else {}


func shoot(o: Dictionary = {}):
	var s = _S()
	return s.shoot(o) if s else null
