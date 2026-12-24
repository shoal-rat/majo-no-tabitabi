extends RefCounted
## What only goes wrong the second time, or behind her back: logs that pile up, trees that refuse to burn, a craft the dial
## does not hear of, a cairn read just before she leaves, the sea built before the ground, bare ground that grows grass
## again, bald sheep, the rain without a name on the map, the frame under the menu, spray over a lake.

const Look := preload("res://systems/look/look.gd")
const Sheep := preload("res://systems/life/herds_sheep.gd")
const MapPage := preload("res://ui/screens/menu/map.gd")
const CraftData := preload("res://systems/craft/craft_data.gd")

var t
var g
var P


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	var mode: String = g.mode
	var home: Vector3 = P.pos
	g.mode = "play"
	await _woodpile()
	_trees()
	_dial()
	_cairn()
	_sea()
	_bare()
	_sheep()
	await _rain()
	_frame()
	_spray()
	g.mode = mode
	P.teleport(home)


## The logs of the first lesson: whoever comes back finds the same pile, not one more.
func _woodpile() -> void:
	var C = g.sys("craft")
	var had: bool = g.params.has("craft")
	g.params["craft"] = true
	var s: Dictionary = CraftData.SITES.filter(func(q): return q.kind == "woodpile")[0]
	var at := Vector3(float(s.x), g.sys("world").height_at(float(s.x), float(s.z)), float(s.z))
	var away := at + Vector3(500.0, 0.0, 0.0)
	var visit := func(p: Vector3) -> int:
		P.teleport(p, false)
		await t.frames(2)
		C.lessons._site_t = 0.0
		C.lessons._update_sites(0.1)
		return C.parts.size()
	await visit.call(away)
	var before: int = C.parts.size()
	var laid: int = await visit.call(at) - before
	t.eq(laid, s.parts.size(), "the pile lies there")
	for i in 3:
		await visit.call(away)
		await visit.call(at)
	t.eq(C.parts.size() - before, laid, "after three more visits there is still one pile")
	var kept = C.parts.back()
	kept.global_position = away
	await visit.call(away)
	t.eq(C.parts.size() - before, 1, "what she took along stays with her, the rest goes")
	C.remove_part(kept)
	if not had:
		g.params.erase("craft")


## Forty trees that were put out must not keep the next one from burning.
func _trees() -> void:
	var E = g.sys("elements")
	var kept: Dictionary = E._tree_r
	E._tree_r = {}
	var base := Vector3(1240.0, 0.0, -120.0)
	for i in E.TREE_CAP:
		var at := base + Vector3(i * 3.0, 0.0, 0.0)
		E._tree_ignite({"pos": at, "height": 8.0, "trunk_r": 0.3}, 1.0)
		E.extinguish(E._tree_r[E._tree_key(at)])
	var next := base + Vector3(0.0, 0.0, 9.0)
	E._tree_ignite({"pos": next, "height": 8.0, "trunk_r": 0.3}, 1.0)
	var r = E._tree_r.get(E._tree_key(next))
	t.ok(r != null and E.st(r, "burning") > 0.0, "the forty-first tree burns")
	t.ok(E._tree_r.size() <= E.TREE_CAP, "and no more are kept than before (%d)" % E._tree_r.size())
	for q in E._tree_r.values():
		E.extinguish(q)
		E.unregister(q)
	E._tree_r = kept


## With the thread or the rewind learnt, two keys are held instead of tapped: the dial says so from then on.
func _dial() -> void:
	var ui = g.sys("ui")
	var dial = ui.screens.hud.dial
	var had: bool = g.params.has("craft")
	g.params.erase("craft")
	dial._slot_frame = -100
	dial.update(0.016, {"mana": 100.0})
	dial.relabel()
	t.ok(not dial.ult_hold.visible and not dial.birds_hold.visible, "without the crafts the keys are tapped")
	g.params["craft"] = true
	dial._slot_frame = -100
	dial.update(0.016, {"mana": 100.0})
	t.ok(dial.ult_hold.visible and dial.birds_hold.visible, "learnt, and the dial asks her to hold them")
	if not had:
		g.params.erase("craft")
	dial._slot_frame = -100
	dial.update(0.016, {"mana": 100.0})


## A cairn can be read only once: what it shows is noted with the stone, not with the word that comes later.
func _cairn() -> void:
	var Wl = g.sys("wilds")
	var sv = g.sys("save")
	var kept: Dictionary = sv.state.duplicate(true)
	var w: Dictionary = Wl.wstate()
	w.cairns.clear()
	w.sighted.clear()
	w.stars.clear()
	Wl.cairn_stone("cairn_southhill")
	t.ok(w.sighted.size() > 0, "the stars round the cairn are noted at once (%d)" % w.sighted.size())
	sv.state = kept


## Behind the title the ground is laid over many frames: the sea waits for it.
func _sea() -> void:
	var water = g.sys("water")
	var world = g.sys("world")
	var tex = world._data_tex
	var booted: bool = g.booted_ok
	world._data_tex = null
	g.booted_ok = false
	water._build_flow()
	t.ok(g.booted.is_connected(water._build_flow), "no ground yet: the sea asks again when all of it stands")
	world._data_tex = tex
	g.booted_ok = booted
	if g.booted.is_connected(water._build_flow):
		g.booted.disconnect(water._build_flow)
	water.mat.set_shader_parameter("data_tex", null)
	water._build_flow()
	t.ok(water.mat.get_shader_parameter("data_tex") == tex and tex != null, "then it knows how deep it is")


## Paved ground stays bare while she walks: the rings that hold nothing are not drawn, at any step.
func _bare() -> void:
	var grass: Node3D = g.sys("world")._grass
	var back: Vector2 = grass.get_meta("follow_at", Vector2.ZERO)
	var hidden := func() -> int: return grass.get_children().filter(func(n): return not n.visible).size()
	var at := Vector3(-2150.0, 0.0, -560.0)                  # a street of the City of Magic
	Look.grass_follow(grass, at)
	var first: int = hidden.call()
	Look.grass_follow(grass, at + Vector3(0.5, 0.0, 0.0))
	var second: int = hidden.call()
	t.ok(first > 0 and second == first, "in the city the same rings are left out at every step (%d, then %d)" % [first, second])
	Look.grass_follow(grass, Vector3(1240.0, 0.0, -120.0))
	t.ok(hidden.call() < first, "in the meadow they are there (%d left out)" % hidden.call())
	Look.grass_follow(grass, Vector3(back.x, 0.0, back.y))


## The wool is laid out for every new flock (a second journey bakes them again).
func _sheep() -> void:
	Sheep.bake()
	Sheep.bake()
	t.eq(Sheep._curls.size(), 58, "a sheep has as many curls the second time as the first")


## Rain on its way has no badge on the map, only its name.
func _rain() -> void:
	var ui = g.sys("ui")
	ui.open_menu("map")
	await t.frames(4)
	var page = ui.screens.menu.panes.map
	var marks: Array = page.marks
	var me = page.me
	var mk = MapPage.Marker.new({"kind": "quest", "icon": "", "label": "雨", "color": "#7fa8d8", "area": 300.0, "quiet": true})
	page.ov.add_child(mk)
	page.marks = [mk]
	page.me = null
	mk.position = page.vw.size * Vector2(0.5, 0.4)
	page._declutter()
	t.ok(mk.visible and mk.tx.visible, "the rain on the map says what it is")
	page.marks = marks
	page.me = me
	mk.queue_free()
	ui.close_menu()
	await t.frames(30)


## The world stands still under the menu's paper. A new size of the window empties that frame: it is drawn once more.
func _frame() -> void:
	var sky = g.sys("sky")
	var mode: String = g.mode
	var size: Vector2i = sky.view.size
	g.mode = "menu"
	sky._view_mode("menu")
	t.eq(sky.view.render_target_update_mode, SubViewport.UPDATE_DISABLED, "under the menu nothing is drawn")
	sky.view.size = size + Vector2i(16, 8)
	t.eq(sky.view.render_target_update_mode, SubViewport.UPDATE_ONCE, "a new size: once more")
	g.mode = mode
	sky.view.size = size
	sky._view_mode(mode)
	t.eq(sky.view.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "and in the world always")


## Spray torn off a lake falls back onto the lake, however high it lies.
func _spray() -> void:
	var water = g.sys("water")
	var top := -INF
	var at := Vector2.ZERO
	for x in range(-2400, 2400, 24):
		for z in range(-1600, 1600, 24):
			var y: float = water.surface_at(x, z)
			if is_finite(y) and y > top:
				top = y
				at = Vector2(x, z)
	t.ok(top > water.sea_level + 3.0, "there is water above the sea (%.1f m at %s)" % [top, at])
	var landed: int = water.drops.landings
	water.drops._cool = 0.0
	water.drops.add(Vector3(at.x, top + 0.2, at.y), Vector3(0.0, 0.6, 0.0), 0.03, false)
	for i in 24:
		water.drops.step(1.0 / 60.0, 0.0, null, water)
	t.eq(water.drops.landings, landed + 1, "a drop over it lands on it")
