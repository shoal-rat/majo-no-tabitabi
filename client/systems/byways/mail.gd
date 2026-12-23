extends RefCounted
## mail — what comes back after a byway: letters in the box by the west road, one a day (data/byways/mail.json, a list of
## {id, when, gift?}; words byways.dlg.mail_<id>) and the byways' own things to eat (data/byways/goods.json {items → the item table,
## icons → the interface's pictograms}).

const Cond := preload("res://systems/byways/cond.gd")
const Art := preload("res://ui/theme/mv_art.gd")

const BOX := "west_letterbox"

var B
var list: Array = []


func _init(byways) -> void:
	B = byways
	list = G.data("byways/mail", [])


## The bread and tea of these people join the item table, so that the bag, the pickups and the shop know them.
static func add_goods() -> void:
	var C = G.sys("collect")
	if C == null:
		return
	Art.db().icons.merge(G.data("byways/goods", {}).get("icons", {}), true)
	var goods: Dictionary = G.data("byways/goods", {}).get("items", {})
	for id in goods:
		C.ITEMS[id] = goods[id]
		C.PICKUPS[id] = {"look": "food", "item": id}
		if C.get("_foods") is Array and not C._foods.has(id):
			C._foods.append(id)


## The letters waiting in the box. The post comes once a day from the day the box stands: whoever stays away finds more.
func waiting() -> Array:
	var box = B.mark(BOX)
	if box == null:
		return []
	var seen: Dictionary = B.bstate().seen
	var read_: int = list.filter(func(m): return seen.has("mail_" + str(m.id))).size()
	var come := 1 + int((B.clock() - float(box.get("t", 0.0))) / B.DAY)
	return list.filter(func(m): return not seen.has("mail_" + str(m.id)) and Cond.test(m.get("when", {}))).slice(0, maxi(0, come - read_))


## Read the next one: her voice, and whatever was in the envelope.
func read() -> void:
	var w := waiting()
	if w.is_empty() or not B.can_talk():
		return
	var m: Dictionary = w[0]
	var of = m.get("when", {}).get("byway")
	B.talking = true
	B.sfx("paper", {"vol": 0.7})
	var got: Dictionary = await B.say("mail_" + str(m.id), "", null, {"vars": B._whole(B.rec(str(of.id if of is Dictionary else of)).get("vars", {}))})
	B.talking = false
	if got.get("aborted", false):
		return             # cut off in the middle: it goes back into the box
	B.bstate().seen["mail_" + str(m.id)] = 1
	var P = G.sys("player")
	if m.get("gift") is Dictionary and P and G.sys("wilds"):
		G.sys("wilds").grant(m.gift, P.pos)
	B.save_quiet()
