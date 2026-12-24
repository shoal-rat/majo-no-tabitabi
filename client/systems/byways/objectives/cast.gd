extends "res://systems/byways/objective.gd"
## cast — an element of hers on a thing, again and again: {spell: "fire" | [..], at, r = 2.4, n = 3, burst?, sfx?, warm?
## (the mark whose piece takes it: heat(k) from 0 to 1), prop? (it lies there), rain? (rain over the place does it too)}. What she has
## done cools off slowly while she waits.

var _k := 0.0
var _wet := 1.0


func enter(_restore: bool) -> void:
	_k = float(st.get("k", 0.0))
	if d.has("prop"):
		var n: Node3D = Props.make(str(d.prop), d.get("arg"))
		holder().add_child(n)
		n.global_position = place("at")


func tick(dt: float, near: bool) -> int:
	if near and _k > 0.0 and _k < num("n", 3.0):
		_k = maxf(0.0, _k - dt * 0.04)
	_tell()
	if near and d.get("rain", false):
		_wet -= dt
		if _wet <= 0.0:
			_wet = 1.0
			var p := place("at")
			var W = G.sys("weather")
			var el = G.sys("elements")
			if W and float(W.rain_at(p)) > 0.35 or el and el.weather.is_spell_rain_at(p.x, p.z):
				return 1
	return 1 if _k >= num("n", 3.0) - 0.05 else 0


func _tell() -> void:
	if d.has("warm"):
		var p = B.marks.piece(str(d.warm), "stones")
		if p:
			p.heat = clampf(_k / num("n", 3.0), 0.0, 1.0)


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast":
		return
	var p := place("at") + Vector3(0, 0.4, 0)
	if not struck(e, d.spell, p, num("r", 2.4) * slack()):
		if not ((d.spell as Array).has(str(e.get("spell", ""))) if d.spell is Array else str(e.get("spell", "")) == str(d.spell)) and flat_to(p) < 8.0:
			miss()
		return
	_k += 1.0
	store("k", _k)
	B.burst(str(d.get("burst", "embers")), p, {"scale": 1.0})
	B.sfx(str(d.get("sfx", "ignite")), {"pos": p, "vol": 0.8, "pitch": 0.85 + 0.12 * _k})


func targets() -> Array:
	return [place("at")]


func progress() -> String:
	return count_text(int(_k + 0.05), int(num("n", 3.0)))
