extends RefCounted
## What stardust buys (systems/collect/shop.gd): the counter at the inn opens once the brooch is mended, a level is paid
## for and makes her faster, a dish of the day runs out and is back at dawn, another system can put a ware on a shelf.

var t
var g
var C
var P
var I
var ui
var sv
var sky


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("collect")
	P = g.sys("player")
	I = g.sys("input")
	ui = g.sys("ui")
	sv = g.sys("save")
	sky = g.sys("sky")
	var st0: Dictionary = sv.state.duplicate(true)
	var started0: bool = sv.started
	var disabled0: bool = sv.disabled
	var clock0: float = sky.clock_offset
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	sv.state["shop"] = {}
	sv.state["upgrades"] = {}
	sv.state["flags"]["majo_repaired"] = false

	_rows()
	_buying()
	await _days()
	_guests()
	await _counter()
	await _screen()

	I.sim_release_all()
	sv.state = st0
	sv.started = started0
	sv.disabled = disabled0
	sky.clock_offset = clock0
	C.start()
	P.recalc_stats()


func _purse(n: int) -> void:
	sv.state["inventory"] = {"stardust": n}


func _row(id: String, key: String) -> Dictionary:
	for r in C.shop.rows(id):
		if r.id == key:
			return r
	return {}


func _rows() -> void:
	_purse(0)
	var rows: Array = C.shop.rows("city")
	t.ok(rows.size() >= 7, "the counter has bread, a dish, a cup and four upgrades (%d rows)" % rows.size())
	for r in rows:
		t.ok(r.name != "" and not str(r.name).begins_with("gameplay.") and not str(r.desc).contains("client."), "%s has words (%s)" % [r.id, r.name])
		t.ok(ui.screens.shop.U.MvArt.has_icon(r.icon), "%s has a picture (%s)" % [r.id, r.icon])
		t.ok(int(r.price) > 0, "%s has a price" % r.id)
	var hp := _row("city", "up_hp")
	t.eq([hp.owned, hp.max, hp.level, hp.price], [0, 5, true, 120], "an upgrade row carries its level and the price of the next one")
	t.ok(str(hp.next).contains("100") and str(hp.next).contains("120"), "and says what the next level gives (%s)" % hp.next)
	t.eq(_row("city", "dango").gives, [["heart", 40]], "a meal says what it heals")


func _buying() -> void:
	_purse(99)
	t.ok(not C.shop.buy("city", "up_broom"), "99 stardust do not buy a broom tassel for 100")
	t.eq([C.shop.why, sv.item_count("stardust"), C.level("broom")], ["poor", 99, 0], "nothing was taken")
	_purse(280)
	var k0: float = 1.0 + 0.08 * P.upgrade("broom")
	t.ok(C.shop.buy("city", "up_broom"), "280 do")
	t.eq([sv.item_count("stardust"), C.level("broom")], [180, 1], "100 paid, broom level 1")
	t.ok(1.0 + 0.08 * P.upgrade("broom") > k0 + 0.07, "the broom's speed factor rose by 8 %")
	t.eq(_row("city", "up_broom").price, 170, "the next level costs 170")
	t.ok(C.shop.buy("city", "up_broom"), "and is bought")
	t.ok(not C.shop.buy("city", "up_broom"), "10 left are not enough for the third")
	var max0: float = P.max_hp
	_purse(5000)
	for i in 5:
		t.ok(C.shop.buy("city", "up_hp"), "amulet level %d" % (i + 1))
	t.eq(P.max_hp, max0 + 100.0, "five amulets: 100 more life")
	t.eq(sv.item_count("stardust"), 5000 - (120 + 200 + 300 + 430 + 600), "1,650 paid for them")
	t.ok(not C.shop.buy("city", "up_hp") and C.shop.why == "out", "there is no sixth")
	t.ok(_row("city", "up_hp").out, "the row says so")


func _days() -> void:
	_purse(500)
	var dish := ""
	for r in C.shop.stock("city"):
		if r.has("n") and r.item != "sun_tea":
			dish = r.key
	t.ok(dish != "", "there is a dish of the day (%s)" % dish)
	for i in 3:
		t.ok(C.shop.buy("city", dish), "portion %d of 3" % (i + 1))
	t.ok(not C.shop.buy("city", dish) and C.shop.why == "out", "then the pot is empty")
	t.eq([_row("city", dish).left, _row("city", dish).out], [0, true], "and the row reads so")
	var d0: int = C.shop.day()
	# an hour set by the story can put the sun back past this morning's dawn, a load finds the sky of the game before it
	sky.clock_offset -= 1440.0
	t.ok(not C.shop.buy("city", dish) and int(C.shop.state().sold["city." + dish]) == 3, "the sun set back a day: the pot does not fill again")
	sky.clock_offset += 1440.0 * 9.0
	C.start(true)
	t.eq(int(C.shop.state().sold.get("city." + dish, 0)), 3, "loaded under another game's sky: still empty")
	sky.clock_offset -= 1440.0 * 8.0
	await t.frames(3)
	t.eq([C.shop.day(), int(C.shop.state().sold.get("city." + dish, 0))], [d0, 3], "and when the sky has the hour of this one")
	sky.clock_offset += 1440.0
	t.eq(C.shop.day(), d0 + 1, "one round of the sun is one day")
	var next := ""
	for r in C.shop.rows("city"):
		if r.has("left") and r.id != "sun_tea":
			next = r.id
			t.eq(r.left, 3, "the next morning there are three again")
	t.ok(next != dish, "of another dish (%s, then %s)" % [dish, next])
	# the count turns at dawn, not at midnight
	sky.set_hour(5.9)
	var a: int = C.shop.day()
	sky.clock_offset += 0.2 / 24.0 * 1440.0
	t.eq(C.shop.day(), a + 1, "the shelves are filled at six in the morning")


func _guests() -> void:
	_purse(100)
	var k: String = C.add_stock("city", {"item": "berry", "price": 7, "n": 2})
	t.eq(k, "berry", "another system puts berries on the counter")
	t.ok(C.shop.buy("city", "berry") and C.shop.buy("city", "berry") and not C.shop.buy("city", "berry"), "two portions a day")
	t.eq([sv.item_count("berry"), sv.item_count("stardust")], [2, 86], "paid 7 each")
	C.drop_stock("city", "berry")
	t.eq(_row("city", "berry"), {}, "and takes them away again")
	t.eq(C.add_stock("city", {"item": "no_such_thing"}), "no_such_thing", "an unknown item is kept as asked")
	t.eq(_row("city", "no_such_thing"), {}, "but never shown")
	C.drop_stock("city", "no_such_thing")
	# a save from before the shops
	sv.state.erase("shop")
	t.ok(C.shop.rows("city").size() >= 7 and sv.state.shop is Dictionary, "an old save opens the counter with full shelves")


## The real thing: she stands at the counter, presses the key, the landlady speaks, the screen opens.
func _counter() -> void:
	var S = g.sys("story")
	var at: Vector3 = S.anchor("shop")
	g.sys("world").settle(at)
	P.teleport(at + Vector3(0.0, 0.0, 1.4), false)
	await _ticks(40)
	var Int = g.sys("interact")
	t.ok(not C.shop.city_open(), "before the brooch is mended the counter is only a counter")
	sv.state.flags["majo_repaired"] = true
	await _ticks(12)
	t.ok(Int.current != null and str(_prompt(Int)).contains(g.t("gameplay.shop.city_shop")), "afterwards it asks her in (%s)" % str(_prompt(Int)))
	_purse(150)
	Int.trigger()
	await _until(func(): return S.dialogue.active, 120)
	t.ok(S.dialogue.active, "the landlady speaks to a first customer")
	await _talk_through(S)
	await _until(func(): return ui.screens.shop.is_open, 120)
	t.ok(ui.screens.shop.is_open, "then the counter is open")
	await _leave()
	Int.trigger()
	await _until(func(): return ui.screens.shop.is_open, 60)
	t.ok(ui.screens.shop.is_open and not S.dialogue.active, "the second time it opens straight away")


func _screen() -> void:
	var SH = ui.screens.shop
	var a: Dictionary = SH.active
	var i := -1
	for k in a.items.size():
		if a.items[k].id == "up_charm":
			i = k
	SH._select(a, i, true)
	t.eq(a.rows[i].pr.get_meta("lab").text, "80", "the wand gem costs 80 on the screen")
	SH._buy(a, i)
	t.eq([C.level("charm"), sv.item_count("stardust")], [1, 70], "bought with the button")
	t.eq([a.items[i].owned, a.items[i].price], [1, 140], "level and price move under her eyes")
	t.eq(a.rows[i].pr.get_meta("lab").text, "140", "and are painted")
	SH._buy(a, i)
	t.eq(C.level("charm"), 1, "70 do not pay 140")
	t.ok(str(a.msg.text).contains("70"), "the line says how much is missing (%s)" % a.msg.text)
	await _leave()
	t.eq(g.mode, "play", "back on her feet")


func _leave() -> void:
	ui.screens.shop._finish(ui.screens.shop.active, true)
	await _until(func(): return g.mode == "play" and not ui.screens.shop.is_open, 120)
	await _ticks(20)


func _talk_through(S) -> void:
	for i in 260:
		if not S.dialogue.active:
			return
		ui.input.press("Space")
		await _ticks(3)


static func _prompt(Int) -> String:
	if Int.current == null:
		return ""
	var p = Int.current.get("prompt")
	return str(p.call()) if p is Callable else str(p)


func _until(cond: Callable, ticks: int) -> void:
	for i in ticks:
		if cond.call():
			return
		await _ticks(1)


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame
