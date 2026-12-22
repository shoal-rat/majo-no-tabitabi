extends "res://systems/byways/objective.gd"
## search — look for things in a circle: {area: {place, r}, n, spots: [place, …] (more than n: some stay unused), prop,
## prompt = "pick", need = n, var?, air? (they hang in the air at that height and drift), glow?}. No pins: the map shows
## a circle that closes in (after 90 s, after 180 s), a glint tells the last way.

const SHRINK := [1.0, 0.66, 0.4]
var _items: Array = []          # {i, node, pos, hot}
var _t := 0.0
var _glint := 0.0


func enter(_restore: bool) -> void:
	if not (st.get("left") is Array):
		var idx: Array = range((d.spots as Array).size())
		if d.get("shuffle", true):
			idx.shuffle()
		st["left"] = idx.slice(0, int(num("n", 3.0)))
		st["got"] = 0
	for i in st.left:
		_put(int(i))


func _put(i: int) -> void:
	var p := Places.at(d.spots[i], run)
	if p == Vector3.INF:
		return
	var n: Node3D = Props.make(str(d.prop))
	holder().add_child(n)
	var up := float(d.get("lift", 0.25))
	n.global_position = p + Vector3(0, up, 0)
	n.rotation.y = float(i) * 2.4
	var row := {"i": i, "node": n, "pos": p + Vector3(0, up, 0), "hot": null}
	row.hot = hot(func(_o): return row.pos, str(d.get("prompt", "pick")), _take.bind(row), {"radius": num("reach", 2.4)})
	_items.append(row)


func _take(row: Dictionary) -> void:
	unhot(row.hot)
	B.sfx(str(d.get("sfx", "pickup")), {"pos": row.pos, "vol": 0.7})
	B.burst("sparkle_hang", row.pos, {"scale": 0.7})
	row.node.queue_free()
	_items.erase(row)
	st["left"] = _items.map(func(x): return x.i)
	store("got", int(st.got) + 1)
	give(float(run.vars.get(str(d.get("var", "")), 0.0)) + 1.0)
	_t = 0.0
	if d.has("found"):
		B.toast(str(d.found), run)


func tick(dt: float, near: bool) -> int:
	if int(st.got) >= int(num("need", num("n", 3.0))):
		return 1
	if not near:
		return 0
	_t += dt
	for row in _items:
		if d.has("air"):
			var w: float = B.time * 0.4 + float(row.i) * 1.7
			row.node.global_position = row.pos + Vector3(sin(w) * 0.8, 0.35 * sin(w * 1.7), cos(w * 0.8) * 0.8)
			row.node.rotation = Vector3(0.08 * sin(w * 1.3), w * 0.3, 0.08 * cos(w))
	_glint -= dt
	if _t > 60.0 and _glint <= 0.0 and _items.size():
		_glint = 2.6
		var best = _items[0]
		for row in _items:
			if row.pos.distance_squared_to(here()) < best.pos.distance_squared_to(here()):
				best = row
		B.burst("sparkle_hang", best.pos + Vector3(0, 0.5, 0), {"scale": 1.3, "color": Color("#ffe6a8")})
	return 0


func area() -> Dictionary:
	var a: Dictionary = d.area
	var k: float = SHRINK[clampi(int(_t / 90.0), 0, 2)]
	var c := Places.at(a, run)
	if _items.size() and k < 1.0:
		var mid := Vector3.ZERO
		for row in _items:
			mid += row.pos
		c = c.lerp(mid / _items.size(), 1.0 - k)
	return {"p": c, "r": float(a.get("r", 40.0)) * k}


func progress() -> String:
	return count_text(int(st.got), int(num("need", num("n", 3.0))))
