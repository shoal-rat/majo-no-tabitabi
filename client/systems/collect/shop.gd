extends RefCounted
## What stardust buys (data/shops.json, docs/systems/wilds.md "Shops"): the counter of the inn in the City of Magic and
## the travelling pedlar (pedlar.gd). A shop is a list of stock rows; what a row is worth to her (how many she has, which
## level, what the next one gives, the price now) is worked out each time it is read, so screen and rules cannot differ.
##
##   open(id)                       the shop screen, awaitable
##   rows(id) -> Array              what it shows now, in the shape of ui.open_shop
##   buy(id, key) -> bool           pay and take one; `why` says what stood in the way: poor | out | gone
##   add_stock(id, row) -> String   another system's ware, its key: {"item": "sun_tea", "price": 14, "n": 3} or any
##                                  other row of data/shops.json; kept in the save. drop_stock(id, key) takes it away
##   day() -> int                   the game day; it turns at dawn, when the shelves are filled again
## A row: {item | up | news, price, n (portions a day, none = any number), key}. {dish: [ids]} is one of them, by day.
## Saved in state.shop, every field optional: {day, sold: {"shop.key": n}, knot (bought today), extra: {shop: {key: row}}, met, fed}.

const DAY := 1440.0            # s of the sky's clock in one round of the sun
const DAWN := 0.85             # the sun's angle at clock 0 (sky.gd): the count turns when the angle passes 0

const UP_ICON := {"hp": "amulet", "mana": "crystal", "broom": "straw", "charm": "wandgem", "stamina": "wings"}

var C                          # the collect system
var D: Dictionary = {}
var why := ""
var settled := true            # false until a game that begins has its own hour in the sky
var _handle


func _init(collect) -> void:
	C = collect
	D = G.data("shops", {})


## The city counter's hotspot (once per boot, when the story's anchors are known).
func place() -> void:
	var I = G.sys("interact")
	var S = G.sys("story")
	if _handle != null or I == null or S == null:
		return
	var def: Dictionary = D.get("city", {})
	var at = S.anchor(str(def.get("anchor", "shop")))
	if at is Vector3:
		_handle = I.add({"pos": (at as Vector3) + Vector3(0, 0.9, 0), "radius": float(def.get("radius", 3.0)), "priority": 1,
			"enabled": city_open, "prompt": func(): return G.t("gameplay.prompt.shop", {"name": G.t(str(def.title))}),
			"on_interact": func(): visit_city()})


func city_open() -> bool:
	var S = G.sys("story")
	return S != null and not S.busy and G.mode == "play" and _flags().get(str(D.city.get("flag", "majo_repaired")), false) == true


## The landlady has a word for a first customer; after that the counter opens straight away.
func visit_city() -> void:
	var st := state()
	var S = G.sys("story")
	if not st.get("city", false) and S and S.dialogue:
		var r: Dictionary = await S.dialogue.play(G.raw(str(D.city.hello)), {"npc": "innkeeper", "id": "city_counter"})
		if r.get("aborted", false):
			return
		st["city"] = true
	await open("city")


# ---- the save ---------------------------------------------------------------------------------------------------------

func state() -> Dictionary:
	var st: Dictionary = C._state()
	if not (st.get("shop") is Dictionary):
		st["shop"] = {}
	var s: Dictionary = st.shop
	var d := day()
	var was := int(s.get("day", -1))
	# a new day fills the shelves. An hour set by the story can put the sun back past this morning's dawn: same day here
	if settled and d != was and d != was - 1:
		s["day"] = d
		s["sold"] = {}
		s.erase("knot")
	if not (s.get("sold") is Dictionary):
		s["sold"] = {}
	return s


func day() -> int:
	var sky = G.sys("sky")
	return floori((DAWN + (sky.time + sky.clock_offset) * TAU / DAY) / TAU) if sky else 0


func _flags() -> Dictionary:
	var f = C._state().get("flags")
	return f if f is Dictionary else {}


func purse() -> int:
	var sv = G.sys("save")
	return int(sv.item_count("stardust")) if sv else 0


# ---- stock ------------------------------------------------------------------------------------------------------------

func add_stock(id: String, row: Dictionary) -> String:
	var k := key_of(row)
	if k == "" or not (id == "city" or id == "pedlar"):
		return ""
	var s := state()
	if not (s.get("extra") is Dictionary):
		s["extra"] = {}
	if not (s.extra.get(id) is Dictionary):
		s.extra[id] = {}
	s.extra[id][k] = row.duplicate(true)
	return k


func drop_stock(id: String, key: String) -> void:
	var x = state().get("extra")
	if x is Dictionary and x.get(id) is Dictionary:
		x[id].erase(key)


static func key_of(row: Dictionary) -> String:
	if row.has("key"):
		return str(row.key)
	for f in ["item", "up", "news", "knot"]:
		if row.has(f):
			return str(row[f]) if f != "up" else "up_" + str(row[f])
	return ""


## Today's rows, each with its key.
func stock(id: String) -> Array:
	var out: Array = []
	var seen := {}
	var from: Array = C.pedlar.wares() if id == "pedlar" and C.pedlar else D.get(id, {}).get("stock", [])
	var extra = state().get("extra")
	var more: Array = extra[id].values() if extra is Dictionary and extra.get(id) is Dictionary else []
	for r in from + more:
		if not (r is Dictionary):
			continue
		var row: Dictionary = r
		if row.has("dish"):
			var all: Array = row.dish
			row = row.duplicate()
			row["item"] = all[posmod(day(), all.size())]
			row.erase("dish")
		if row.has("knot"):                      # one she lacks (systems/knots); what she bought today stays on his cloth
			var K = G.sys("knots")
			var it: String = state().get("knot", K.for_sale(day())) if K else ""
			if it == "":
				continue
			row = row.duplicate()
			row["knot"] = it
			row["price"] = K.price()
		var k := key_of(row)
		if k == "" or seen.has(k) or (row.has("item") and not C.ITEMS.has(row.item)):
			continue
		seen[k] = true
		if not row.has("key"):
			row = row.duplicate()
			row["key"] = k
		out.append(row)
	return out


func price_of(row: Dictionary) -> int:
	if row.has("up"):
		var p: Array = C.UPGRADES.get(row.up, {}).get("price", [])
		return int(p[mini(C.level(row.up), p.size() - 1)]) if not p.is_empty() else 0
	return int(row.get("price", D.get("prices", {}).get(row.get("item", ""), 10)))


func rows(id: String) -> Array:
	var out: Array = []
	for r in stock(id):
		out.append(view(id, r))
	return out


## A row as the screen shows it.
func view(id: String, r: Dictionary) -> Dictionary:
	var v := {"id": r.key, "price": price_of(r)}
	if r.has("up"):
		var k := str(r.up)
		var lv: int = C.level(k)
		var mx := mini(int(C.UPGRADES[k].get("max", 5)), int(r.get("to", 99)))
		v.merge({"name": G.t("gameplay.upgrade.%s.name" % k), "desc": G.t("gameplay.upgrade.%s.desc" % k), "icon": UP_ICON.get(k, k),
			"owned": mini(lv, mx), "max": mx, "level": true, "out": lv >= mx, "next": next_text(k, lv) if lv < mx else ""})
		if r.has("to") and lv >= mx and lv < int(C.UPGRADES[k].get("max", 5)):
			v["out_text"] = G.t("client.shop.betterInCity")
		return v
	if r.has("knot"):
		v.merge({"name": G.t("knots.%s.name" % r.knot), "desc": G.t("knots.%s.does" % r.knot), "icon": "thread", "says": "knot"})
	elif r.has("news"):
		v.merge({"name": G.t("client.shop.news.name"), "desc": G.t("client.shop.news.desc"), "icon": "news", "says": "news",
			"out_text": G.t("client.shop.news.told")})
		if C.pedlar and C.pedlar.treat():
			v.price = 0
			v["next"] = G.t("client.shop.news.free")
	else:
		var it := str(r.item)
		var def: Dictionary = C.ITEMS[it]
		var sv = G.sys("save")
		v.merge({"name": G.t("gameplay.item.%s.name" % it), "desc": G.t("gameplay.item.%s.desc" % it), "icon": C.icon_of(it),
			"owned": int(sv.item_count(it)) if sv else 0, "gives": []})
		if def.has("heal"):
			v.gives.append(["heart", int(def.heal)])
		if def.has("mana"):
			v.gives.append(["spirit", int(def.mana)])
	if r.has("n"):
		v["left"] = maxi(0, int(r.n) - int(state().sold.get(id + "." + str(r.key), 0)))
		v["out"] = v.left <= 0
	return v


## What the next level of an upgrade gives, in numbers.
static func next_text(k: String, lv: int) -> String:
	match k:
		"hp", "mana":
			return G.t("client.shop.next." + k, {"from": 100 + 20 * lv, "to": 120 + 20 * lv})
		"broom":
			return G.t("client.shop.next.broom", {"from": 8 * lv, "to": 8 * lv + 8})
		"charm":
			return G.t("client.shop.next.charm", {"from": 15 * lv, "to": 15 * lv + 15})
	return ""


# ---- buying -----------------------------------------------------------------------------------------------------------

func buy(id: String, key: String) -> bool:
	why = "gone"
	var sv = G.sys("save")
	for r in stock(id):
		if r.key != key or sv == null:
			continue
		var v := view(id, r)
		if v.get("out", false):
			why = "out"
			return false
		if purse() < int(v.price):
			why = "poor"
			return false
		if r.has("up"):
			if C.apply_upgrade(r.up) == 0:
				why = "out"
				return false
		elif r.has("news"):
			if not C.pedlar or not C.pedlar.tell():
				return false
		elif r.has("knot"):
			if not G.sys("knots").give(str(r.knot)):
				return false
			state()["knot"] = str(r.knot)
		else:
			sv.add_item(str(r.item), 1)
		if int(v.price) > 0:
			sv.add_item("stardust", -int(v.price))
		if r.has("n"):
			var s := state()
			var full := id + "." + key
			s.sold[full] = int(s.sold.get(full, 0)) + 1
		why = ""
		C._offer()
		sv.write(true)
		G.emit("shop:bought", {"shop": id, "id": key, "price": int(v.price)})
		return true
	return false


func open(id: String) -> void:
	var ui = G.sys("ui")
	if ui == null:
		return
	G.emit("shop:open", {"shop": id})
	await ui.open_shop({"title": G.t(str(D.get(id, {}).get("title", "ui.shop.title"))), "items": rows(id), "currency": purse,
		"on_buy": func(key): return buy(id, str(key)), "refresh": rows.bind(id), "remark": remark(id),
		"news": func(): return C.pedlar.heard if C.pedlar else ""})


## The keeper's word for today, shown under the wares.
func remark(id: String) -> String:
	if id == "pedlar":
		return C.pedlar.remark() if C.pedlar else ""
	var base := "client.shop.city."
	if purse() < 12:
		return G.t(base + "poor")
	var P = G.sys("player")
	var w = G.sys("weather")
	if w and P and w.rain_at(P.pos) > 0.2:
		return G.t(base + "rain")
	var h: float = G.sys("sky").hour() if G.sys("sky") else 12.0
	if h < 10.0 and h > 4.0:
		return G.t(base + "morning")
	if h > 19.5 or h < 4.0:
		return G.t(base + "late")
	return G.t(base + "day%d" % posmod(day(), 3))
