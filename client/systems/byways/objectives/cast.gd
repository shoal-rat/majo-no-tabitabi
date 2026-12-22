extends "res://systems/byways/objective.gd"
## cast — an element of hers on a thing, again and again: {spell: "fire" | [..], at, r = 2.4, n = 3, burst?, sfx?, warm?
## (the mark whose piece takes it: heat(k) from 0 to 1)}. What she has done cools off slowly while she waits.

var _k := 0.0


func enter(_restore: bool) -> void:
	_k = float(st.get("k", 0.0))


func tick(dt: float, near: bool) -> int:
	if near and _k > 0.0 and _k < num("n", 3.0):
		_k = maxf(0.0, _k - dt * 0.04)
	_tell()
	return 1 if _k >= num("n", 3.0) - 0.05 else 0


func _tell() -> void:
	if d.has("warm"):
		var p = B.marks.piece(str(d.warm), "stones")
		if p:
			p.heat = clampf(_k / num("n", 3.0), 0.0, 1.0)


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast" or e.get("failed", false) or not (e.get("pos") is Vector3 and e.get("dir") is Vector3):
		return
	var s := str(e.get("spell", ""))
	if not ((d.spell as Array).has(s) if d.spell is Array else s == str(d.spell)):
		if flat_to(place("at")) < 8.0:
			miss()
		return
	var p := place("at") + Vector3(0, 0.4, 0)
	var dir: Vector3 = (e.dir as Vector3).normalized()
	var v: Vector3 = p - e.pos
	var along := maxf(0.0, v.dot(dir))
	if along > 24.0 or (v - dir * along).length() > (num("r", 2.4) + along * 0.10) * slack():
		return
	_k += 1.0
	store("k", _k)
	B.burst(str(d.get("burst", "embers")), p, {"scale": 1.0})
	B.sfx(str(d.get("sfx", "ignite")), {"pos": p, "vol": 0.8, "pitch": 0.85 + 0.12 * _k})


func targets() -> Array:
	return [place("at")]


func progress() -> String:
	return count_text(int(_k + 0.05), int(num("n", 3.0)))
