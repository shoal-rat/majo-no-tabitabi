extends "res://systems/byways/marks/piece.gd"
## lamps — lanterns that burn every night: {spots: {variant: [place, …]}, n = the mark's count, prop = "crook", quest? (they
## burn as long as it runs)}. Lit one after the other at dusk; the three nearest give real light.

var _nodes: Array = []
var _lights: Array = []        # [{l, i}]
var _t := 0.0
var _lit := -1.0
var _own := false              # their quest is under way: they burn by day too


func build() -> void:
	_own = B.runs.has(str(d.get("quest", "")))
	var list: Array = d.spots.get(str(rec.get("v", "")), d.spots.values()[0])
	for i in mini(list.size(), int(rec.get("n", 1))):
		var n: Node3D = Props.make(str(d.get("prop", "crook")))
		_nodes.append(add(n, Places.at(list[i]), Places.yaw(list[i], float(d.get("face", 0.0)))))
	_burn(_dark())


func _dark() -> float:
	return 1.0 if _own else night()


func _burn(x: float) -> void:
	for i in _nodes.size():
		# dusk goes along the row: the first lamp before the last
		var f := clampf(x * (1.0 + 0.12 * _nodes.size()) - i * 0.12, 0.0, 1.0)
		var lantern: Node3D = _nodes[i].get_node("Lantern")
		Props.set_flame(lantern, f, B.time * 0.9 + i * 1.7)
	_lit = x


func tick(dt: float) -> void:
	_t -= dt
	var x := _dark()
	if x > 0.01 or _lit > 0.01:
		_burn(x)
	if _t > 0.0:
		return
	_t = 1.0
	_own = B.runs.has(str(d.get("quest", "")))
	var P = G.sys("player")
	var want: Array = []
	if x > 0.25 and P:
		var by := range(_nodes.size())
		by.sort_custom(func(a, b): return _nodes[a].global_position.distance_squared_to(P.pos) < _nodes[b].global_position.distance_squared_to(P.pos))
		want = by.slice(0, 3 if str(G.quality.get("name")) == "high" else 2)
	for r in _lights.duplicate():
		if not want.has(r.i):
			r.l.remove()
			_held.erase(r.l)
			_lights.erase(r)
		else:
			r.l.energy = 1.6 * x       # it grows with the night
	for i in want:
		if not _lights.any(func(r): return r.i == i):
			var l = light(_nodes[i].get_node("Lantern").global_position, Color("#ffb45e"), 1.6 * x, 8.0)
			if l:
				_lights.append({"l": l, "i": i})
