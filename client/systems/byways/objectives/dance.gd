extends "res://systems/byways/objective.gd"
## dance — go where a bee's dance points (marks/comb.gd shows it): {mark, trees: [{at, up = 1.9, found, sfx?}, …], right:
## index}. Nothing marks the trees; somebody else lives in the wrong ones. Whoever has looked into every wrong one is shown
## a line of glints in the air to the last, a few at a time.

var _t := 0.0


func enter(_restore: bool) -> void:
	for i in d.trees.size():
		var row: Dictionary = d.trees[i]
		hot(Places.at(row.at, run) + Vector3(0, 0.9, 0), "peek", _peek.bind(i), {"radius": num("r", 3.2),
			"enabled": func(): return B.can_talk() and not over and not _seen(i)})


func _seen(i: int) -> bool:
	return (st.get("seen", []) as Array).any(func(x): return int(x) == i)


func _peek(i: int) -> void:
	var row: Dictionary = d.trees[i]
	var at := Places.at(row.at, run) + Vector3(0, float(row.get("up", 1.9)), 0)
	B.toast(str(row.found), run)
	B.sfx(str(row.get("sfx", "wings")), {"pos": at, "vol": 0.8, "pitch": 1.4 if i == int(d.right) else 1.0})
	if i == int(d.right):
		B.burst("sparkle_hang", at, {"scale": 0.8, "color": Color("#ffc65a")})
		run.settle(self)
		return
	st["seen"] = st.get("seen", []) + [i]
	B.dirty()
	miss()
	miss()


func tick(dt: float, near: bool) -> int:
	_t -= dt
	if near and _t <= 0.0 and (st.get("seen", []) as Array).size() >= d.trees.size() - 1:
		_t = 1.1
		var a := Places.at(B.marks.defs[str(d.mark)].at)
		var b := Places.at(d.trees[int(d.right)].at, run)
		var all := Places.flat(a, b)
		var p := a.lerp(b, clampf((flat_to(a) + randf_range(4.0, 14.0)) / all, 0.0, 1.0))
		var W = G.sys("world")
		p.y = W.height_at(p.x, p.z) + randf_range(1.6, 2.4)
		B.burst("sparkle_hang", p, {"scale": 0.7, "color": Color("#ffc65a")})
	return 0


func area() -> Dictionary:
	return {"p": Places.at(d.area.at, run), "r": float(d.area.r)} if d.has("area") else {}
