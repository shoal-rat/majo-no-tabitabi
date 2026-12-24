extends RefCounted
## The cords beside the way (systems/regions/chain.gd, data/wilds_extra.json): the rule by itself, the six rows and
## their words, then each of the six done with the magic it asks for, with a wrong step on the way, and kept.

const Rules := preload("res://systems/wilds/chain_rules.gd")
const Vanes := preload("res://systems/regions/places/chain_vanes.gd")
const Dolmen := preload("res://systems/regions/places/chain_dolmen.gd")

var t
var g
var R
var E
var S
var P
var W
var Wl
var PZ
var K
var sv


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	R = g.sys("regions")
	E = g.sys("elements")
	S = g.sys("spells")
	P = g.sys("player")
	W = g.sys("world")
	Wl = g.sys("wilds")
	K = g.sys("knots")
	sv = g.sys("save")
	PZ = Wl.puzzles
	_rule()
	_rows()
	var before := [g.mode, P.pos, sv.state.duplicate(true), sv.started, sv.disabled]
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	E.clear()
	S.clear()
	PZ.start()
	R.settle()
	R.set_process(false)                                     # she stays at home: nothing may be put away behind her back
	for d in Wl.puzzle_defs():
		Wl.wstate().puzzles.erase(d.id)
	sv.state["knots"] = {"own": {}, "on": [], "from": {}}
	await _dolmen()
	await _vanes()
	await _fires()
	t.eq(K.owned(), 3, "each of the first three boxes has a knot in it")
	await _slates()
	await _bell()
	await _frogs()
	t.eq(K.owned(), 3, "the others have not")
	R.set_process(true)
	sv.state = before[2]
	sv.started = before[3]
	sv.disabled = before[4]
	PZ.start()
	E.clear()
	S.clear()
	P.teleport(before[1])
	g.mode = before[0]
	R.start()


func _rule() -> void:
	var c := Rules.Chain.new([{"on": "steam"}, {"on": "thunder", "at": 2, "within": 5.0}, {"on": "thunder", "at": 0}])
	t.eq(c.hear("thunder", 2), 0, "the second thing before the first: nothing")
	t.eq(c.hear("steam"), 1, "the first holds")
	t.eq([c.hear("rain"), c.hear("steam"), c.i], [0, 0, 1], "what has no part in it changes nothing, nor what holds already")
	t.eq([c.hear("thunder", 2), c.i], [1, 2], "the second holds")
	t.eq([c.hear("thunder", 1), c.i], [-1, 1], "the wrong stone undoes the last step and no other")
	for i in 40:
		c.tick(0.1)
	t.eq(c.i, 1, "there is time")
	var fell := 0
	for i in 20:
		fell += 1 if c.tick(0.1) < 0 else 0
	t.eq([c.i, fell], [0, 1], "but not for ever, and it falls once")
	t.eq(c.tick(100.0), 1, "nothing begun, nothing lost")
	c.hear("steam")
	c.hear("thunder", 2)
	c.hear("thunder", 0)
	t.ok(c.done() and c.hear("thunder", 1) == 0, "all of it: nothing can undo it any more")
	# the wind
	var boards := func(m: Array) -> Array:
		return range(3).map(func(i): return {"pos": Vanes.BOARDS[i], "m": m[i]})
	var from: Vector2 = Vanes.HORN + Vector2(1, 0)
	var way: Array = Rules.stream(from, Vector2(1, 0), boards.call(Vanes.RIGHT_WAY), Vanes.WHEEL)
	t.ok(way[2] and way[1] == 3 and way[0].size() == 5, "with the boards right the breath goes horn, three boards, wheel")
	t.ok(not Rules.stream(from, Vector2(1, 0), boards.call(Vanes.START), Vanes.WHEEL)[2], "as she finds them it does not")
	var found := 0
	var most := 0
	for a in 4:
		for b in 4:
			for d in 4:
				var r: Array = Rules.stream(from, Vector2(1, 0), boards.call([a, b, d]), Vanes.WHEEL)
				found += int(r[2])
				most = maxi(most, r[0].size())
	t.eq(found, 1, "one way of 64 is right")
	t.ok(most <= 10, "the breath never runs in a circle")
	# the lee
	var wind := Vector2(1, 0)
	t.ok(Rules.in_lee(Vector2.ZERO, wind, Vector2(-1.5, 0.3)), "to windward and near: it shelters")
	t.ok(not Rules.in_lee(Vector2.ZERO, wind, Vector2(1.5, 0)), "to leeward it does not")
	t.ok(not Rules.in_lee(Vector2.ZERO, wind, Vector2(-1.5, 1.4)) and not Rules.in_lee(Vector2.ZERO, wind, Vector2(-5, 0)), "nor beside it, nor from afar")


func _rows() -> void:
	var rows: Array = g.data("wilds_extra").PUZZLES
	t.eq(rows.size(), 6, "six cords")
	var gen: Dictionary = g.data("wilds")
	t.eq(Wl.puzzle_defs().size(), gen.PUZZLES.size() + 6, "beside the puzzles there were")
	t.eq(gen.PUZZLES.size(), 17, "which are as they were")
	for d: Dictionary in rows:
		var p = R.places.get(d.id)
		t.ok(p != null and p.has_method("hear"), d.id + " has a place of the same name")
		if p == null:
			continue
		var l: Dictionary = Wl.LM[d.lm]
		t.ok(absf(float(p.row.site[0]) - float(l.x)) < 0.1 and absf(float(p.row.site[1]) - float(l.z)) < 0.1 and absf(float(p.row.yaw) - Wl.lm_yaw(d.lm)) < 0.01, "%s stands at %s and is turned with it" % [d.id, d.lm])
		t.eq([int(d.loot.dust), d.loot.items.size(), d.loot.items.values().map(func(n): return int(n))], [90, 1, [1]], d.id + " pays 90 and one thing for the pot")
		t.ok(d.loot.items.keys().all(func(x): return g.sys("collect").ITEMS.has(x)), d.id + ": a thing there is")
		var words := ["meet", "solved", "after"]
		for i in d.steps.size():
			words.append("hint.%d" % i)
		var none := words.filter(func(w): return not g.has_text("chains.%s.%s" % [p.tongue, w]))
		t.ok(none.is_empty(), "%s has its words %s" % [d.id, none])


# ---- helpers --------------------------------------------------------------------------------------------------------

func _go(id: String):
	var p = R.places[id]
	var at := Vector3(float(p.row.site[0]), 60.0, float(p.row.site[1]))
	R.settle(at + Vector3(0, 0, 1400.0))
	P.teleport(at + Vector3(0, 10, 0))
	R.settle(at)
	p.state().clear()
	p.begin()
	t.ok(p.awake and p.chain != null and p.chain.i == 0 and not p.solved, id + " is there, its knots dark")
	t.eq(p.hung, p.chain.steps.size(), id + ": a knot on its cord for each thing that has to happen")
	return p


func _live(p, seconds: float, her = null) -> void:
	for i in int(seconds * 30.0):
		if p.chain == null:
			return
		p.tick(1.0 / 30.0, her if her is Vector3 else p.foot)


func _cast(el: String, at: Vector3, r := 1.0, power := 1.0) -> void:
	E.apply(el, at, r, power, {"team": "player", "source": P})


## All of it held: the box comes up, is opened and pays, and another day it all stands as she left it.
func _end(p, id: String) -> void:
	_live(p, 1.6)
	var rec = PZ.get_p(id)
	t.ok(p.solved and PZ._st(rec) == "solved", id + " is done")
	t.ok(rec.chest.group.visible, "a box comes up")
	for i in 60:
		PZ._rise(rec, 1.0 / 30.0)
	var at: Vector3 = rec.chest.group.global_position
	t.ok(absf(at.y - rec.chest_y) < 0.01, "and stands on the ground")
	var dust: int = sv.item_count("stardust")
	PZ._open_chest(rec)
	t.eq([PZ._st(rec), sv.item_count("stardust") - dust], ["open", 90], "it pays 90")
	await t.frames(3)
	_live(p, 1.0)
	R.settle(p.foot + Vector3(0, 0, 1400.0))
	R.settle(p.foot)
	p.begin()
	_live(p, 0.5)
	t.ok(p.solved and p._heat.size() == p.chain.steps.size() and Array(p._heat).all(func(h): return h == 1.0), "another day all its knots glow")
	var costs := Vector2i(0, 0)
	for m in p.near_root.find_children("*", "MeshInstance3D", true, false):
		if m.mesh:
			costs += Vector2i(1, m.mesh.surface_get_array_index_len(0) / 3)
	t.ok(costs.x <= 24 and costs.y < 60000, "%s near: %d meshes, %d triangles" % [id, costs.x, costs.y])


# ---- the six --------------------------------------------------------------------------------------------------------

func _dolmen() -> void:
	var p = _go("chain_dolmen")
	var stone := func(i: int) -> Vector3: return p.spot_at(p.STONES[i].x, p.STONES[i].y, 1.3)
	_cast("thunder", stone.call(2))
	t.eq(p.chain.i, 0, "thunder before there is steam: nothing")
	_cast("fire", p._bowl + Vector3(0, 0.4, 0))
	_live(p, 5.0)
	t.ok(p.chain.i == 1 and p._k > 0.9, "a hot bowl steams, and the signs can be read")
	t.eq(Array(p.ORDER).slice(0, 1), [3], "the first of them has three strokes")
	_cast("thunder", stone.call(2))
	t.eq([p.chain.i, p._glow[2]], [2, 1.0], "the stone with three rings takes it and glows")
	_cast("thunder", stone.call(1))
	t.eq([p.chain.i, p._glow[2], p._glow[1]], [1, 0.0, 0.0], "a wrong one: the last goes dark, the steam stays")
	_live(p, 1.0)
	t.ok(p._steam > 20.0, "there is still time to read")
	for i in [2, 0, 1]:
		_cast("thunder", stone.call(i))
		_live(p, 0.3)
	t.ok(p.chain.done(), "three, one, two")
	await _end(p, "chain_dolmen")


func _vanes() -> void:
	var p = _go("chain_vanes")
	var horn: Vector3 = p._at(p.HORN)
	_cast("wind", horn)
	t.ok(p._gone >= 0.0, "a gust into the horn runs")
	_live(p, 4.0)
	t.eq([p.chain.i, p._gone], [0, -1.0], "and is lost in the grass")
	for q in [[0, 2], [2, 3]]:                               # the first two boards, one eighth at a time
		for i in q[1]:
			p._turn(q[0])
	t.eq([p.m_[0], p.m_[2]], [3, 1], "she turns the boards")
	_cast("wind", horn)
	_live(p, 4.0)
	t.eq(p.chain.i, 1, "one board sends it on")
	p._turn(0)
	_cast("wind", horn)
	_live(p, 4.0)
	t.eq(p.chain.i, 0, "turned away again it does not")
	for i in 3:
		p._turn(0)
	for i in 3:
		p._turn(1)
	_live(p, 14.0)
	t.ok(p.chain.done() or p.solved, "the next squall comes by itself")
	await _end(p, "chain_vanes")
	t.ok(p._pour.visible and p._spin > 0.5, "the pump gives water")


func _fires() -> void:
	var p = _go("chain_fires")
	var up: Vector3 = -p.WIND
	var far: Vector3 = p.foot + Vector3(0, 0, 14)
	var at := func(i: int) -> Vector3: return p._basket(i, 1.0)
	P.teleport(far)
	var burning: int = E.fire.cells.size()
	_cast("fire", at.call(0), 3.0)                           # as wide as her bolt burns
	t.ok(p._life[0] == 1.0, "it catches")
	t.eq(E.fire.cells.size(), burning, "and the grass round it does not")
	_live(p, 5.0, far)
	t.eq([p._life[0], p.chain.i], [0.0, 0], "and is blown out")
	_cast("fire", at.call(0))
	P.body.global_position = Vector3(p._basket(0).x, p._basket(0).y, p._basket(0).z) + up * 1.6
	_live(p, 9.0, P.pos)
	t.eq([p._coal[0], p.chain.i], [1.0, 1], "with her to windward it burns white")
	P.body.global_position = far
	_live(p, 9.0, far)
	t.ok(p._life[0] == 1.0, "then the wind can do nothing to it")
	_cast("wind", at.call(0))
	t.ok(p._life[0] == 1.0, "nor can hers")
	S.entities.spawn_pillar(p._basket(1) + up * 3.0, {"caster": "player", "team": "player", "power": 1.0})
	await _frames(50)
	_cast("fire", at.call(1))
	_live(p, 9.0, far)
	t.eq(p.chain.i, 2, "a pillar of earth will do")
	_cast("fire", at.call(2))
	_live(p, 1.0, far)
	_cast("water", at.call(2))
	t.ok(p._life[2] == 0.0, "water puts it out")
	_cast("fire", at.call(2))
	P.body.global_position = Vector3(p._basket(2).x, p._basket(2).y, p._basket(2).z) + up * 1.6
	_live(p, 9.0, P.pos)
	t.ok(p.chain.done(), "all three")
	P.body.global_position = far
	await _end(p, "chain_fires")
	t.ok(p._fires.all(func(f): return f.visible), "they go on burning")
	S.clear()


func _slates() -> void:
	var p = _go("chain_slates")
	var sky = g.sys("sky")
	sky.set_hour(12.0)
	await t.frames(3)
	_cast("water", p._mid(0))
	_live(p, 1.0)
	t.eq([p.chain.i, p._wet[0]], [0, true], "by day a wet slate is a wet slate")
	_cast("moon", p.foot + Vector3(0, 1, 0), 2.0)
	_live(p, 1.0)
	t.eq(p.chain.i, 1, "a moon she brings herself will do")
	_live(p, 28.0)
	t.eq(p.chain.i, 0, "for as long as it stays")
	for r in p._reactors:
		E.set_st(r, "wet", 0.0)
		r.call_on("dry")
	sky.set_hour(23.5)
	await t.frames(4)
	t.ok(p.moonlight(), "there is a moon at night (%.2f)" % sky.moon_k)
	_cast("water", p._mid(2))
	_live(p, 0.6)
	t.eq(p.chain.i, 0, "the last one first: nothing to throw on")
	_cast("water", p._mid(0))
	_live(p, 0.6)
	t.ok(p.chain.i == 1 and p._shine[1] > 0.5 and p._shine[2] < 0.1, "the first holds the moon and throws it on")
	_cast("water", p._mid(1))
	_live(p, 0.4)
	t.ok(p.chain.done(), "all three wet at once")
	await _end(p, "chain_slates")
	t.ok(p._lamp != null, "the glass on the cairn has kept it")
	sky.set_hour(10.0)


func _bell() -> void:
	var p = _go("chain_bell")
	_live(p, 0.2)
	t.ok(p._float.visible and not p._bell.visible, "a float, and no bell")
	var craft = g.sys("craft")
	var hooks: int = craft.reels.filter(func(h): return h.point.get_object() == p).size()
	t.eq(hooks, 1, "the thread knows of it once")
	t.ok(p._thread_point() is Vector3, "it can take hold of the float")
	t.ok(p._pull(), "and pulls")
	_live(p, 3.0)
	t.ok(p.chain.i == 1 and p._bell.visible and p._mode == p.HELD, "the bell comes up as far as the water")
	_live(p, 11.2)
	t.eq([p.chain.i, p._mode, p._thread_point() is Vector3], [0, p.SINKING, false], "nobody can hold it for ever")
	_live(p, 3.0)
	p._pull()
	_live(p, 3.0)
	var h: Vector3 = p._hook()
	E.floes.freeze(h.x, h.z, 2.4, 30.0)
	_live(p, 1.2)
	t.eq([p.chain.i, p._mode], [2, p.STANDS], "on ice it stands")
	E.floes.clear()
	_live(p, 0.4)
	t.eq([p.chain.i, p._mode], [1, p.HELD], "the ice gone, it hangs in its rope again: one step back")
	E.floes.freeze(h.x, h.z, 2.4, 30.0)
	_live(p, 1.2)
	t.ok(p._pull(), "from there it can be pulled on")
	_live(p, 3.0)
	t.eq([p.chain.i, p._mode], [3, p.HANGS], "up to its hook")
	await t.frames(4)
	t.ok(not p._solid.disabled and p._solid.global_position.distance_to(p._bell.global_position) < 0.7, "a bolt that flies at it meets something")
	_cast("wind", p._bell.global_position - Vector3(0, 0.6, 0))
	t.ok(p.chain.done() and absf(p._rate) > 1.0, "and any knock rings it")
	await _end(p, "chain_bell")
	t.eq(p._mode, p.HANGS, "it hangs there")
	E.floes.clear()


func _frogs() -> void:
	var p = _go("chain_frogs")
	var far: Vector3 = p.foot + Vector3(0, 0, 26)
	P.teleport(far)
	t.ok(not p._frog.visible, "nobody there")
	_cast("fire", Vector3(p.foot.x, p.row.water, p.foot.z), 1.5)
	_live(p, 1.5, far)
	t.ok(p.chain.i == 1 and p._frog.visible and p._fog > 60.0, "warm water: fog, and he sits on a stone")
	var on := func(i: int) -> Vector3: return p._stone_top(i)
	t.ok((p._frog.global_position as Vector3).distance_to(on.call(p.WAY[0])) < 0.3, "on the first of his stones")
	P.on_broom = false
	P.speed = 0.0
	_live(p, 0.2, on.call(p.WAY[0]))
	t.eq(p.chain.i, 2, "she has found him")
	_live(p, 1.2, far)
	t.ok((p._frog.global_position as Vector3).distance_to(on.call(p.WAY[1])) < 0.3, "he jumps to the next")
	_live(p, 1.5, on.call(3))
	t.eq(p.chain.i, 1, "she waits at an empty stone: he goes back one")
	_live(p, 1.2, far)
	for i in 3:
		_live(p, 1.2, on.call(p.WAY[i]))
	t.ok(p.chain.done() or p.solved, "home")
	await _end(p, "chain_frogs")
	t.ok(p._frog.visible, "he stays")


func _frames(n: int) -> void:
	for i in n:
		await t.physics_frame
