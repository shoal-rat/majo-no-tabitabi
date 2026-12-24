extends RefCounted
## The travelling pedlar (systems/collect/pedlar.gd): six waysides, one a day, never before her eyes; she meets him, he
## says where he is tomorrow, sells what the day and the place bring, the horse eats and the news is free, stars appear
## on her map.

var t
var g
var C
var D
var P
var I
var ui
var sv
var sky
var W


func run(t_) -> void:
	t = t_
	await t.boot()
	await t.frames(2)          # he takes to the road once every system is up
	g = t.root.get_node("G")
	C = g.sys("collect")
	D = C.pedlar
	P = g.sys("player")
	I = g.sys("input")
	ui = g.sys("ui")
	sv = g.sys("save")
	sky = g.sys("sky")
	W = g.sys("world")
	t.ok(D != null, "the pedlar is about")
	if D == null:
		return
	var st0: Dictionary = sv.state.duplicate(true)
	var started0: bool = sv.started
	var disabled0: bool = sv.disabled
	var clock0: float = sky.clock_offset
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	sv.state["shop"] = {}
	sv.state["upgrades"] = {}
	sv.state["inventory"] = {"stardust": 300}
	sv.state["quests"] = {"apprentice": {"state": "active", "step": 0, "vars": {}}}
	sv.state["abilities"] = {"broom": true}

	await _ticks(4)
	t.ok(not D.open and D.scene == null, "nobody on the road before she has read the book at home")
	sv.state["quests"] = {"apprentice": {"state": "done", "step": 99, "vars": {}}}
	_round()
	_open_ground()
	await _meeting()
	await _cords()
	await _stock()
	await _horse()
	await _solid()
	await _news()
	await _moves_on()
	await _awaits_him()

	I.sim_release_all()
	g.sys("weather").force(null)
	sv.state = st0
	sv.started = started0
	sv.disabled = disabled0
	sky.clock_offset = clock0
	C.start()
	P.recalc_stats()


## Set the clock to the next day whose wagon stands at stop `i`, at `hour`.
func _day_at(i: int, hour := 11.0) -> void:
	sky.set_hour(hour)
	while posmod(C.shop.day(), 6) != i:
		sky.clock_offset += 1440.0


func _round() -> void:
	var ids := {}
	for i in 6:
		var s: Dictionary = D.stop(i)
		ids[s.id] = true
		t.ok(W.water_level_at(s.x, s.z) < W.height_at(s.x, s.z), "%s: dry ground" % s.id)
		var f := Basis(Vector3.UP, float(s.yaw))
		var lo := INF
		var hi := -INF
		for p in [Vector3(-1.4, 0, 0.8), Vector3(1.4, 0, 0.8), Vector3(-1.4, 0, -0.8), Vector3(1.4, 0, -0.8), D.STAND, D.HORSE_AT]:
			var q: Vector3 = f * p
			var h: float = W.height_at(s.x + q.x, s.z + q.z)
			lo = minf(lo, h)
			hi = maxf(hi, h)
		t.ok(hi - lo < 0.85, "%s: level enough for the wagon (%.2f m)" % [s.id, hi - lo])
		t.eq(g.sys("craft").trees_near(Vector3(s.x, 0, s.z), 4.8), [], "%s: no tree has been planted into it" % s.id)
	t.eq(ids.size(), 6, "six waysides")
	t.eq(D.stop(6), D.stop(0), "on the seventh day he is back at the first")


func _go(to: Vector3) -> void:
	W.settle(to)
	P.teleport(to)
	await _ticks(20)


func _meeting() -> void:
	_day_at(1)
	var s: Dictionary = D.stop(1)
	await _go(Vector3(s.x, 0, s.z) + Basis(Vector3.UP, float(s.yaw)) * Vector3(-1.9, 0, 3.0))
	t.eq(D.here.id, "eastFold", "day 1: he stands at the east fold")
	await _laid_out()
	t.ok(D.scene != null and D.cart.mesh != null, "with the wagon")
	t.ok(_triangles() < 18000 and D.cart.mesh.get_surface_count() == 1, "wagon, hay, barrel and crates in one surface of %d triangles" % _triangles())
	await _until(func(): return D.travellers.actor("tobias") != null, 600)
	t.ok(D.travellers.actor("tobias") != null, "and in person")
	t.eq(g.sys("cast").name_of("tobias"), g.t("client.pedlar.name"), "the dialogue knows his name")
	var Int = g.sys("interact")
	await _ticks(20)
	t.ok(_prompt(Int).contains(g.t("client.pedlar.name")), "the prompt names him (%s)" % _prompt(Int))
	var out: Array = []
	D._markers(out)
	t.eq(out, [], "a stranger is not on the map yet")
	Int.trigger()
	var S = g.sys("story")
	await _until(func(): return S.dialogue.active, 120)
	t.ok(S.dialogue.active, "he speaks first")
	var said := await _talk_through(S, 0)
	t.ok(said.contains(g.t("gameplay.travelNotes.woodCart.title")), "and says where he is tomorrow")
	await _until(func(): return ui.screens.shop.is_open, 200)
	t.ok(ui.screens.shop.is_open, "her first answer opens the counter")
	await _leave()
	D._markers(out)
	t.eq(out.size(), 1, "from now on the map shows the wagon")
	t.eq(C.shop.state().met, true, "and the save remembers him")


## Whoever has a knot may use his counter to change it: the page holds the game still and gives it back.
func _cords() -> void:
	var S = g.sys("story")
	var K = g.sys("knots")
	var Page = load("res://ui/screens/knots.gd")
	sv.state["knots"] = {}
	K._refresh()
	for mine in [false, true]:
		if mine:
			sv.state.knots.own["goose"] = 1
		g.sys("interact").trigger()
		await _until(func(): return S.dialogue.active, 120)
		await _talk_through(S, 2)
		await _until(func(): return Page.up != null or not D._busy, 120)
		t.eq([Page.up != null, g.mode], [mine, "menu" if mine else "play"], "his third answer: " + ("the knots, and the game waits" if mine else "good day, she has none"))
		if mine:
			ui.input.press("Escape")
		await _until(func(): return not D._busy, 120)
		t.eq([Page.up, g.mode], [null, "play"], "and she can go on")
		await _ticks(20)
	sv.state.erase("knots")
	K._refresh()


func _stock() -> void:
	sv.state["inventory"] = {"stardust": 300}
	var keys := func(): return D.wares().map(func(r): return C.shop.key_of(r))
	var today: Array = keys.call()
	t.ok(today.has("apple") or today.has("carrot"), "something fresh (%s)" % str(today))
	t.ok(today.has(D.here.meal), "the place's own dish")
	var up := ""
	for k in today:
		if str(k).begins_with("up_"):
			up = k
	t.ok(up != "", "one fine thing (%s)" % up)
	var price: int = C.shop.view("pedlar", _row(up)).price
	t.ok(C.shop.buy("pedlar", up), "she buys it for %d" % price)
	t.eq([C.level(up.trim_prefix("up_")), sv.item_count("stardust")], [1, 300 - price], "level 1, paid")
	t.ok(not C.shop.buy("pedlar", up), "he only has the one")
	var full := _triangles()
	await _ticks(40)
	await _laid_out()
	t.ok(_triangles() < full, "it is gone from the counter (%d triangles, %d before)" % [_triangles(), full])
	t.ok(keys.call().has(up), "its place on the counter stays empty today")
	sky.clock_offset += 1440.0 * 6.0
	t.ok(not keys.call().has(up), "six days later he brings something she does not have")
	sky.clock_offset -= 1440.0 * 6.0
	# a wet day makes tea cheap
	var cup: String = "sun_tea" if today.has("sun_tea") else "moon_mochi"
	var dry: int = C.shop.view("pedlar", _row(cup)).price
	g.sys("weather").force({"rain": 0.9, "cover": 0.95})
	await _ticks(3)
	t.ok(C.shop.view("pedlar", _row(cup)).price < dry, "in the rain the cup is cheaper")
	t.eq(D._greeting(), "rain", "and he greets her with the rain")
	t.eq(D._chat(), "rain", "talks about it")
	t.eq(D._chat(), "eastFold", "then about the place")
	t.eq(D._chat(), "tomorrow", "then about tomorrow")
	g.sys("weather").force(null)
	sky.set_hour(23.0)
	await _ticks(90)
	t.eq(D._greeting(), "night", "at night he turns up the lamp")
	t.ok(D._lamp.visible and D._lamp.light_energy > 0.8, "the lamp burns")
	_day_at(1)
	await _ticks(4)


func _row(key: String) -> Dictionary:
	for r in C.shop.stock("pedlar"):
		if r.key == key:
			return r
	return {}


func _horse() -> void:
	var S = g.sys("story")
	sv.state["inventory"] = {"stardust": 40, "carrot": 1}
	C.shop.state().erase("fed")
	await _until(func(): return D._horse != null, 900)
	t.ok(D._horse != null, "the horse is there")
	var coat: MeshInstance3D = D.scene.get_node("Horse").find_children("Horse", "MeshInstance3D", true, false)[0]
	t.eq(coat.mesh.get_surface_count(), 2, "one surface for the coat, one for the eyes")
	t.ok(coat.skin != null and coat.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES, "and it still moves with the bones")
	await _go(D._ground(D.HORSE_AT + Vector3(-0.9, 0, 1.1)))
	var Int = g.sys("interact")
	await _until(func(): return _prompt(Int).contains(g.t("gameplay.item.carrot.name")), 60)
	t.ok(_prompt(Int).contains(g.t("gameplay.item.carrot.name")), "she can offer the carrot (%s)" % _prompt(Int))
	t.ok(not D.treat(), "the news still costs")
	Int.trigger()
	await _until(func(): return S.dialogue.active, 60)
	await _talk_through(S, 0)
	t.eq(sv.item_count("carrot"), 0, "the carrot is gone")
	t.ok(D.treat(), "the horse has been paid")
	t.eq(C.shop.view("pedlar", {"news": "news", "key": "news", "price": 25}).price, 0, "so today's news is free")
	sv.state["inventory"]["carrot"] = 1
	await _ticks(12)
	t.ok(not _prompt(Int).contains(g.t("gameplay.item.carrot.name")), "once a day is enough for a taxman")


## The barrel and the crates are there to be walked round: she heads straight for them and slides past.
func _solid() -> void:
	await _go(D._ground(Vector3(-4.2, 0, -0.35)))
	var to: Vector3 = D._ground(Vector3(-0.2, 0, -0.35))
	var things := [D._ground(Vector3(-2.52, 0, -0.10)), D._ground(Vector3(-1.86, 0, -0.62))]
	var near := INF
	for i in 90:
		g.sys("camera").set_behind(atan2(to.x - P.pos.x, to.z - P.pos.z))
		I.sim_move(0, 1)
		await _ticks(1)
		for q: Vector3 in things:
			near = minf(near, Vector2(P.pos.x - q.x, P.pos.z - q.z).length())
	I.sim_move(0, 0)
	t.ok(near > 0.48 and near < 0.9, "she cannot walk through the crate or the barrel (%.2f m from the middle of one)" % near)


func _news() -> void:
	var L = g.sys("wilds")
	var w: Dictionary = L.wstate()
	w.stars = {}
	w.sighted = {}
	var dust: int = sv.item_count("stardust")
	t.ok(C.shop.buy("pedlar", "news"), "she asks for the news")
	t.eq(sv.item_count("stardust"), dust, "for nothing, the horse saw to that")
	t.ok(w.sighted.size() >= 1 and w.sighted.size() <= 3, "%d stars marked on her map" % w.sighted.size())
	t.ok(D.heard != "" and not D.heard.contains("{"), "in his words: " + D.heard)
	var n := 0
	for m in L.markers():
		if m.icon == "star":
			n += 1
	t.eq(n, w.sighted.size(), "the map draws them")
	t.ok(not C.shop.buy("pedlar", "news"), "one story a day")
	# every star known: he tells of a place instead, and a place found takes the mark away
	for s in L.star_list:
		w.sighted[s.id] = 1
	C.shop.state().sold.erase("pedlar.news")
	var lm0: Dictionary = w.lm
	w.lm = {}
	t.ok(C.shop.buy("pedlar", "news"), "no stars left near here: he tells of a place")
	var told: Array = C.shop.state().told.keys()
	t.eq(told.size(), 1, "one mark: " + D.heard)
	var out: Array = []
	D._markers(out)
	t.eq(out.size(), 2, "the wagon and the rumour")
	w.lm[told[0]] = 1
	out.clear()
	D._markers(out)
	t.eq(out.size(), 1, "once she has been there the rumour goes")
	w.lm = lm0


func _moves_on() -> void:
	await _go(D._ground(Vector3(0, 0, 3.0)))
	var from: String = D.here.id
	sky.clock_offset += 1440.0
	await _ticks(10)
	t.eq(D.here.id, from, "a new day, but he does not vanish before her eyes")
	await _go(D._ground(Vector3(0, 0, 200.0)))
	t.ok(D.here.id == from and D.scene != null, "nor while she can still see the wagon from afar")
	t.eq(D._name(1), g.t("gameplay.travelNotes.%s.title" % D.stop(C.shop.day() + 1).id), "his tomorrow is the calendar's, not one stop on from here")
	await _go(D._ground(Vector3(0, 0, D.DROP + 40.0)))
	t.ok(D.here.id != from, "out of sight, and he is on his way (%s)" % D.here.id)
	t.eq(D.scene, null, "the old wagon is put away")
	# no trinket left to sell when she has them all: the road only starts what the city finishes
	sv.state["upgrades"] = {"hp": 1, "mana": 1, "broom": 1, "charm": 2}
	C.shop.state().sold.clear()
	t.eq(D._trinket(C.shop.day()), "", "deeper levels are the city's trade")


## He tells her to go ahead and wait. So she does: at dawn she stands where the wagon belongs.
func _awaits_him() -> void:
	_day_at(3)
	await _go(D._ground(Vector3(0, 0, 400.0)))
	var s: Dictionary = D.stop(4)
	var at := Vector3(s.x, 0, s.z)
	await _go(at)
	g.sys("camera").set_behind(P.yaw)
	t.ok(D.here.id == D.stop(3).id, "day 3: he is at the west fold, she is a stop ahead")
	_day_at(4)
	await _ticks(3)
	t.ok(D.here.id == s.id and not D.open and D.scene == null, "dawn: he is due here, and nothing falls on her head")
	await _until(func(): return D.open and D.scene != null, 500)
	t.ok(D.scene != null, "she stands and waits, and he comes")
	await _until(func(): return not D._busy, 400)
	var q: Vector3 = Basis(Vector3.UP, D.yaw).transposed() * (P.pos - D.at)
	t.ok(q.z > 2.5 and P.control and g.mode == "play", "she has stepped aside, in front of the counter (%.1f, %.1f)" % [q.x, q.z])
	t.ok(D.travellers.actor("tobias") != null, "with Toby on his legs")
	# not waiting, only near: he comes when she looks elsewhere
	_day_at(5)
	s = D.stop(0)
	at = Vector3(s.x, 0, s.z)
	await _go(D._ground(Vector3(0, 0, 400.0)))
	await _go(at + Vector3(60, 0, 0))
	g.sys("camera").set_behind(-PI * 0.5)          # looks west, at the place
	await _ticks(5)
	_day_at(0)
	g.sys("camera").set_behind(-PI * 0.5)
	await _ticks(20)
	t.ok(D.scene == null and not D.open, "she has the place before her eyes: nothing pops up there")
	for i in 240:
		g.sys("camera").set_behind(PI * 0.5)
		await _ticks(1)
		if D.scene != null:
			break
	t.ok(D.scene != null, "she looks away, and there he is")
	# another day's save, loaded beside the wagon
	_day_at(2)
	C.start(true)
	await t.frames(3)
	await _ticks(3)
	t.eq([D.here.id, D.open], [D.stop(2).id, true], "a save of another day: he is where that day has him")


func _leave() -> void:
	ui.screens.shop._finish(ui.screens.shop.active, true)
	await _until(func(): return g.mode == "play" and not ui.screens.shop.is_open and not D._busy, 200)
	await _ticks(20)


## Space through a dialogue, answering choices with `pick`; returns all that was said.
func _talk_through(S, pick: int) -> String:
	var said := PackedStringArray()
	var box = ui.screens.dialogue
	for i in 260:
		if not S.dialogue.active:
			break
		if box.cur != null:
			var now := str(box.cur.text)
			if said.is_empty() or said[-1] != now:
				said.append(now)
			if box.choosing:
				box.cur.sel = pick
		ui.input.press("Space")
		await _ticks(3)
	return "\n".join(said)


static func _prompt(Int) -> String:
	if Int.current == null:
		return ""
	var p = Int.current.get("prompt")
	return str(p.call()) if p is Callable else str(p)


func _triangles() -> int:
	return D.cart.mesh.surface_get_array_index_len(0) / 3


## A worker cuts the wagon's mesh.
func _laid_out() -> void:
	await _until(func(): return D.cart != null and D._task < 0 and D.cart.mesh != null, 900)


func _until(cond: Callable, ticks: int) -> void:
	for i in ticks:
		if cond.call():
			return
		await _ticks(1)


## The flowers of the wayside stand round the wagon and its horse, never in them, on all six days.
func _open_ground() -> void:
	var through := []
	var beside := 0
	for s: Dictionary in D.D.stops:
		var i := floori((float(s.x) + 2560.0) / 256.0)
		var j := floori((float(s.z) + 2560.0) / 256.0)
		var mid := Vector3(i * 256.0 - 2432.0, 0, j * 256.0 - 2432.0)
		var inv := Transform3D(Basis(Vector3.UP, float(s.yaw)), Vector3(s.x, 0, s.z)).affine_inverse()
		for b: PackedFloat32Array in W._build_tile(i, j, 0, W._version)[6]:
			for k in range(0, b.size(), 12):
				var p := inv * (mid + Vector3(b[k + 3], 0, b[k + 11]))
				if p.x > -3.0 and p.x < 5.0 and absf(p.z - 0.6) < 1.9:
					through.append(s.id)
				elif Vector2(p.x, p.z).length() < 16.0:
					beside += 1
	t.eq(through, [], "nothing grows up through the wagon or the horse")
	t.ok(beside > 10, "and the wayside is in flower round them (%d plants)" % beside)


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame
