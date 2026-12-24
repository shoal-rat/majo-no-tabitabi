extends "res://systems/byways/marks/piece.gd"
## stall — a table somebody keeps for her: {fn, arg?, at, face, goods, per_day = 1, prompt, dlg? (said the first time)}. What it
## holds is hers, once a day of the byways' clock. goods: an item id, {dust: n}, or a list of these (one after another,
## a new one each day); {variant: goods} when the mark has variants.

var _node: Node3D
var _full: Node3D


func build() -> void:
	var at := Places.at(d.at)
	_node = add(Props.make(str(d.fn), d.get("arg")), at, Places.yaw(d.at, float(d.get("face", 0.0))))
	_full = _node.get_node_or_null("Goods")
	if d.has("col"):
		Props.WP.collider(root, at, float(d.col[0]), at.y - 0.3, at.y + float(d.col[1]), id)
	hot(at + Vector3(0, 0.9, 0), str(d.get("prompt", "bread")), _take, {"enabled": func(): return B.can_talk() and _today() > 0})
	_show()


func _day() -> int:
	return floori(B.clock() / B.DAY)


func _today() -> int:
	var s = B.bstate().seen.get("stall_" + id)
	return int(d.get("per_day", 1)) - (int(s[1]) if s is Array and int(s[0]) == _day() else 0)


func _show() -> void:
	if _full:
		_full.visible = _today() > 0


func _take() -> void:
	var goods = d.goods
	if goods is Dictionary and not goods.has("dust"):
		goods = goods.get(str(rec.get("v", "")), goods.values()[0])
	if goods is Array:
		goods = goods[posmod(_day(), goods.size())]
	var left := _today()
	B.bstate().seen["stall_" + id] = [_day(), int(d.get("per_day", 1)) - left + 1]
	G.sys("wilds").grant(goods if goods is Dictionary else {"items": {str(goods): 1}}, G.sys("player").pos)
	B.sfx("cloth_rustle", {"vol": 0.7})
	if d.has("dlg") and not B.bstate().seen.has("said_" + id):
		B.bstate().seen["said_" + id] = 1
		B.say_soon(str(d.dlg))
	_show()
	B.save_quiet()


func tick(_dt: float) -> void:
	if Engine.get_process_frames() % 120 == 0:
		_show()
