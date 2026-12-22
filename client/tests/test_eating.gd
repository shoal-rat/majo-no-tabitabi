extends RefCounted
## The eat key (P02), played: she is hurt, the key is pressed, the right food leaves the bag and her health rises. Which
## food that is, the pause between bites, when it is refused, and that the HUD chip and the satchel page say the same.

var t
var g
var P
var I
var sv
var C
var ui


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	I = g.sys("input")
	sv = g.sys("save")
	C = g.sys("collect")
	ui = g.sys("ui")
	var st0: Dictionary = sv.state.duplicate(true)
	var started0: bool = sv.started
	var disabled0: bool = sv.disabled
	var mode0: String = g.mode
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	P.use_arena()
	P.lock_t = 0.0
	await _ticks(40)

	await _the_key()
	await _choice()
	await _refused()
	_chip()
	await _page()
	_words()

	P.set_control(true)
	I.sim_release_all()
	P.hp = P.max_hp
	P.mana = P.max_mana
	P.use_world()
	sv.state = st0
	sv.started = started0
	sv.disabled = disabled0
	g.mode = mode0
	C._offer()
	await _ticks(4)


func _bag(d: Dictionary) -> void:
	sv.state["inventory"] = {"stardust": 40}
	sv.state.inventory.merge(d, true)
	P._bite_t = 0.0


func _press(action := "heal") -> void:
	I.sim_tap(action)
	await _ticks(4)


func _the_key() -> void:
	_bag({"dango": 1})
	P.hp = 40.0
	P.mana = P.max_mana
	var used: Array = []
	var on := func(e): used.append(e.id)
	g.on("item:used", on)
	await _press()
	t.eq(P.hp, 80.0, "hp 40, one bread: the key brings her to 80")
	t.eq(sv.item_count("dango"), 0, "the bread is gone")
	t.eq(used, ["dango"], "event item:used")
	P.hp = 40.0
	await _press()
	t.eq(P.hp, 40.0, "an empty bag gives nothing")
	_bag({"dango": 2})
	await _press()
	await _press()
	t.eq(sv.item_count("dango"), 1, "a second press right after the first bite does nothing")
	await _ticks(80)
	await _press()
	t.eq(sv.item_count("dango"), 0, "after 1.2 s she takes the next bite")
	g.off("item:used", on)


func _choice() -> void:
	var all := {"dango": 1, "berry": 1, "roasted_apple": 1, "moon_mochi": 1, "sun_tea": 1}
	_bag(all)
	P.mana = P.max_mana
	P.hp = P.max_hp - 6.0
	t.eq(C.next_food(), "berry", "6 missing: the berry (8) covers it")
	P.hp = P.max_hp - 22.0
	t.eq(C.next_food(), "roasted_apple", "22 missing: the roasted apple (24), not the bread")
	P.hp = P.max_hp - 38.0
	t.eq(C.next_food(), "dango", "38 missing: the bread (40)")
	P.hp = P.max_hp - 90.0
	t.eq(C.next_food(), "moon_mochi", "90 missing: nothing covers it, so the one that gives most")
	P.hp = P.max_hp
	P.mana = P.max_mana - 45.0
	t.eq(C.next_food(), "sun_tea", "whole, 45 magic missing: the tea (50)")
	P.mana = P.max_mana - 9.0
	t.eq(C.next_food(), "berry", "whole, 9 magic missing: the berry (10)")
	P.mana = P.max_mana
	t.eq(C.next_food(), "", "nothing missing: nothing to eat")
	_bag({"dango": 3})
	P.mana = P.max_mana - 40.0
	t.eq(C.next_food(), "", "bread does not bring magic back")
	_bag({"glowshroom": 5, "moontear": 2})
	P.hp = 10.0
	t.eq(C.next_food(), "", "what is not food is never offered")


func _refused() -> void:
	_bag({"dango": 5})
	P.hp = 50.0
	g.mode = "talk"
	await _press()
	g.mode = "play"
	t.eq(P.hp, 50.0, "not while somebody is talking")
	P.set_control(false)
	await _press()
	P.set_control(true)
	t.eq(P.hp, 50.0, "not while a scene has her")
	sv.state["abilities"] = sv.state.get("abilities", {})
	sv.state.abilities["broom"] = true
	P.mount_broom()
	await _ticks(20)
	if P.on_broom:
		await _press()
		t.eq(P.hp, 50.0, "not on the broom: both hands are busy")
		P.dismount_broom()
		await _ticks(90)
	else:
		t.fail("the broom could not be called for the check")
	P.hp = P.max_hp
	P._bite_t = 0.0
	await _press()
	t.eq(sv.item_count("dango"), 5, "full: the bread stays in the bag")


func _chip() -> void:
	_bag({"berry": 4, "dango": 2})
	P.hp = P.max_hp - 5.0
	C._offer()
	t.eq([C.food.id, C.food.n, C.food.icon], ["berry", 4, "berry"], "the chip shows the berries and how many")
	P.hp = P.max_hp - 40.0
	C._offer()
	t.eq([C.food.id, C.food.n], ["dango", 2], "badly hurt: the chip turns to the bread")
	t.eq(ui.model.food(), C.food, "the HUD reads the same")
	P.hp = P.max_hp
	C._offer()
	t.ok(C.food.n > 0, "unhurt, the chip still shows a food she has (%s)" % C.food.id)
	_bag({})
	C._offer()
	t.eq(C.food.n, 0, "none left: zero")


func _page() -> void:
	_bag({"dango": 2, "sun_tea": 1})
	P.hp = P.max_hp - 40.0
	P.mana = P.max_mana
	C._offer()
	ui.open_menu("items")
	await t.frames(3)
	var page = ui.screens.menu.panes.get("items")
	t.ok(page != null, "the satchel page is there")
	if page == null:
		return
	page.render()
	var i := -1
	for k in page.data.size():
		if page.data[k].id == "dango":
			i = k
	t.ok(i >= 0 and page.data[i].usable, "bread is listed as food")
	t.eq(page.data[i].icon, "dango", "with its own picture")
	page._use(i)
	t.eq(P.hp, P.max_hp, "eating from the page works too")
	t.eq(sv.item_count("dango"), 1, "and takes one")
	ui.screens.menu.close()
	await t.frames(3)


## No text of the food table may still speak of the earlier game.
func _words() -> void:
	var table: Dictionary = g.data("items", {}).get("ITEMS", {})
	var bad: Array = []
	var no_icon: Array = []
	for id in table:
		if table[id].get("hidden", false):
			continue
		for k in ["name", "desc"]:
			var s: String = g.t("gameplay.item.%s.%s" % [id, k])
			for w in ["灵力", "常夜", "胧", "祭坛", "萤伞", "夜市", "麻糬"]:
				if s.contains(w):
					bad.append(id + ": " + s)
			var row: Dictionary = table[id]
			if k == "desc" and row.get("kind") == "food":
				for n in ["heal", "mana"]:
					if row.has(n) and not s.contains(str(int(row[n]))):
						bad.append("%s does not say it gives %d %s" % [id, row[n], n])
		if table[id].get("kind") in ["food", "ingredient"] and C.icon_of(id) != id:
			no_icon.append(id)
	t.eq(bad, [], "item texts fit this journey and say what they give")
	t.eq(no_icon, [], "every food and ingredient has its own picture")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame
