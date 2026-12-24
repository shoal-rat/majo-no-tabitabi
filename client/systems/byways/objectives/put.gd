extends "res://systems/byways/objective.gd"
## put — set things where they belong: {spots: [place, …] | {variant of `by`: […]}, by? (the variable that picks), n? (a
## number or a variable: only so many), prop, lift, prompt = "hang", sfx = "chime", tune? [pitch, …] (each one a note
## higher), order? (one after the other), warm? (the mark whose stone grows hot with each)}.

var _done: Dictionary = {}


func _spots() -> Array:
	return d.spots[str(run.vars.get(str(d.by), d.spots.keys()[0]))] if d.spots is Dictionary else d.spots


func _need() -> int:
	var n = d.get("n", INF)
	return mini(_spots().size(), int(run.vars.get(n, 99)) if n is String else (99 if n == INF else int(n)))


func enter(_restore: bool) -> void:
	if not (st.get("at") is Array):
		st["at"] = []
	for i in st.at:
		_show(int(i))
	for i in _need():
		if not _has(i):
			var p := Places.at(_spots()[i], run)
			hot(p + Vector3(0, 0.9, 0), str(d.get("prompt", "hang")), _put.bind(i), {"radius": num("r", 2.4),
				"enabled": func(): return B.can_talk() and not over and not _has(i) and (not d.get("order", false) or st.at.size() == i)})


func tick(_dt: float, near: bool) -> int:
	if near and d.has("warm"):
		var p = B.marks.piece(str(d.warm), "stones")
		if p:
			p.heat = maxf(p.heat, float(st.at.size()) / _need())
	return 0


func _has(i: int) -> bool:
	return (st.at as Array).any(func(x): return int(x) == i)


func _show(i: int) -> void:
	var n: Node3D = Props.make(str(d.prop))
	holder().add_child(n)
	n.global_position = Places.at(_spots()[i], run) + Vector3(0, float(d.get("lift", 0.0)), 0)
	n.rotation.y = Places.yaw(_spots()[i], float(d.get("face", 0.0)))
	if n.has_node("Lantern"):
		Props.set_flame(n.get_node("Lantern"), 1.0, float(i))


func _put(i: int) -> void:
	var tune: Array = d.get("tune", [1.0])
	B.sfx(str(d.get("sfx", "chime")), {"pos": Places.at(_spots()[i], run), "pitch": float(tune[st.at.size() % tune.size()]), "vol": 0.9})
	B.burst("sparkle_hang", Places.at(_spots()[i], run) + Vector3(0, 1.4, 0), {"scale": 0.7, "color": Color("#ffd28a")})
	_show(i)
	st.at.append(i)
	store("at", st.at)
	if st.at.size() >= _need():
		run.settle(self)


func targets() -> Array:
	var out: Array = []
	for i in _need():
		if not _has(i):
			out.append(Places.at(_spots()[i], run))
			if d.get("order", false):
				break
	return out


func progress() -> String:
	return count_text(st.at.size(), _need())
