extends "res://systems/byways/objective.gd"
## search — look for things in a circle: {area: {place, r}, n (a number or a variable), spots: [place, …] (more than n: some
## stay unused), by? (a variable: spots and area are then {its value: …}), prop, prompt = "pick", need = n, var?, air? (they
## hang in the air at that height and drift), float? (on the water: a gust of hers drives them), call? {sfx, every, vol, pitch} (a
## sound of theirs), stays? (she only looks: it is left where it is), mow? (m of short
## grass round each)}. A spot may have a `prop`, a `face` and a `found` line
## of its own. No pins: the map shows a circle that closes in (after 90 s, after 180 s), a glint tells the last way.

const SHRINK := [1.0, 0.66, 0.4]
var _items: Array = []          # {i, node, pos, hot}
var _t := 0.0
var _glint := 0.0
var _call := 1.0
var _need := 1


## A field that may hang on a variable.
func _of(key: String):
	var v = d[key]
	return v.get(str(run.vars.get(str(d.by), "")), v.values()[0]) if d.has("by") else v


func _n() -> int:
	var n = d.get("n", 3)
	return mini(int(run.vars.get(n, 1)) if n is String else int(n), (_of("spots") as Array).size())


func enter(_restore: bool) -> void:
	_need = int(num("need", _n()))
	if not (st.get("left") is Array):
		var idx: Array = range((_of("spots") as Array).size())
		if d.get("shuffle", true):
			idx.shuffle()
		st["left"] = idx.slice(0, _n())
		st["got"] = 0
	for i in st.left:
		_put(int(i))


func _put(i: int) -> void:
	var ref = _of("spots")[i]
	var p := Places.at(ref, run)
	if p == Vector3.INF:
		return
	if d.has("mow"):
		mow(p, float(d.mow))
	var n: Node3D = Props.make(str(ref.get("prop", d.get("prop", ""))))
	holder().add_child(n)
	var up := float(d.get("lift", 0.25))
	n.global_position = p + Vector3(0, up, 0)
	n.rotation.y = float(ref.get("face", float(i) * 2.4))
	var row := {"i": i, "node": n, "pos": p + Vector3(0, up, 0), "hot": null, "v": Vector3.ZERO}
	row.hot = hot(func(_o): return row.pos, str(d.get("prompt", "pick")), _take.bind(row), {"radius": num("reach", 2.4)})
	_items.append(row)


func _take(row: Dictionary) -> void:
	unhot(row.hot)
	B.sfx(str(d.get("sfx", "pickup")), {"pos": row.pos, "vol": 0.7})
	B.burst("sparkle_hang", row.pos, {"scale": 0.7})
	if not d.get("stays", false):
		row.node.queue_free()
	_items.erase(row)
	st["left"] = _items.map(func(x): return x.i)
	store("got", int(st.got) + 1)
	give(float(run.vars.get(str(d.get("var", "")), 0.0)) + 1.0)
	_t = 0.0
	var found = _of("spots")[row.i].get("found", d.get("found"))
	if found != null:
		B.toast(str(found), run)


func tick(dt: float, near: bool) -> int:
	if int(st.got) >= _need:
		return 1
	if not near:
		return 0
	_t += dt
	for row in _items:
		if d.has("float"):
			_swim(row, dt)
		elif d.has("air"):
			var w: float = B.time * 0.4 + float(row.i) * 1.7
			row.node.global_position = row.pos + Vector3(sin(w) * 0.8, 0.35 * sin(w * 1.7), cos(w * 0.8) * 0.8)
			row.node.rotation = Vector3(0.08 * sin(w * 1.3), w * 0.3, 0.08 * cos(w))
	_call -= dt
	if d.has("call") and _call <= 0.0 and _items.size():
		_call = float(d.call.get("every", 3.0)) * randf_range(0.8, 1.2) / _items.size()
		var one: Dictionary = _items.pick_random()
		if one.pos.distance_to(here()) < 55.0:
			B.sfx(str(d.call.sfx), {"pos": one.pos, "vol": float(d.call.get("vol", 0.7)), "pitch": float(d.call.get("pitch", 1.0)) * randf_range(0.95, 1.05)})
	_glint -= dt
	if _t > 60.0 and _glint <= 0.0 and _items.size():
		_glint = 2.6
		var best = _items[0]
		for row in _items:
			if row.pos.distance_squared_to(here()) < best.pos.distance_squared_to(here()):
				best = row
		B.burst("sparkle_hang", best.pos + Vector3(0, 0.5, 0), {"scale": 1.3, "color": Color("#ffe6a8")})
	return 0


## A loaf on the river: it rocks, and goes where her wind sends it, as far as the water goes.
func _swim(row: Dictionary, dt: float) -> void:
	var W = G.sys("world")
	var to: Vector3 = row.pos + row.v * dt
	if W and W.water_level_at(to.x, to.z) > W.height_at(to.x, to.z) + 0.05:
		row.pos = Vector3(to.x, W.water_level_at(to.x, to.z) + float(d.get("lift", 0.0)), to.z)
	else:
		row.v = Vector3.ZERO
	row.v *= exp(-dt * 0.7)
	var w: float = B.time * 1.3 + float(row.i) * 1.9
	row.node.global_position = row.pos + Vector3(0, 0.04 * sin(w), 0)
	row.node.rotation = Vector3(0.10 * sin(w * 0.9), row.node.rotation.y + dt * 0.15, 0.10 * cos(w))


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast" or not d.has("float"):
		return
	for row in _items:
		if gust_hits(e, row.pos, 3.2, 24.0):
			row.v += Vector3(e.dir.x, 0, e.dir.z).normalized() * 6.0
			B.burst("splash", row.pos, {"scale": 0.5})


func area() -> Dictionary:
	var a: Dictionary = _of("area")
	var k: float = SHRINK[clampi(int(_t / 90.0), 0, 2)]
	var c := Places.at(a, run)
	if _items.size() and k < 1.0:
		var mid := Vector3.ZERO
		for row in _items:
			mid += row.pos
		c = c.lerp(mid / _items.size(), 1.0 - k)
	return {"p": c, "r": float(a.get("r", 40.0)) * k}


func progress() -> String:
	return count_text(int(st.got), _need)
