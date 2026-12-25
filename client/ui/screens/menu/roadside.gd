extends RefCounted
## 路边的事 — the byways on the 托付 page (journal.gd): one row for every one she has taken up, and for each errand of the
## road under way; on the right who asked, in what words, what is left to do and what came of it, with the buttons to
## follow it, set it aside, take it up again or leave it, and a drawing in the margin (margin_sketch.gd). Any quest under way
## can be followed: the tracker, the compass and the search card then speak of it (G.sys("byways").follow).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const K = preload("res://ui/screens/menu/kit.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const Sketch = preload("res://ui/screens/menu/margin_sketch.gd")
const PAST := 4                # lines already done that still stand on the page


static func _b():
	return G.sys("byways")


static func tt(k: String, a := {}) -> String:
	return G.t("byways.ui." + k, a)


## Rows for the page, in the quests' shape: the byways, then the errands under way.
static func rows() -> Array:
	var B = _b()
	if B == null or not B.has_journey():
		return []
	var out: Array = B.journal()
	for q in out:
		q["road"] = true
	var E = G.sys("errands")
	var ej: Dictionary = E.journal() if E else {}
	for e in ej.get("list", []):
		if e.state == "active":
			out.push_front({"id": e.id, "road": true, "title": e.title, "desc": e.desc, "state": "active", "main": false, "giver": e.place, "place": "",
				"objectives": [{"text": e.objective, "done": false}]})
	return out


## What following this row means to the game: "main", "er_…", a byway's id; "" when there is nothing to follow.
static func follow_id(q: Dictionary) -> String:
	if _b() == null or q.get("state") == "done" or q.get("bookmark", false):
		return ""
	if q.has("byway"):
		return str(q.byway)
	if q.get("road", false):
		return str(q.id)
	return "main" if q.get("main", false) else ""


static func followed(q: Dictionary) -> bool:
	var id := follow_id(q)
	return id != "" and not q.get("aside", false) and _b().pinned() == id


## Enter: follow it, or let the game choose again. What lies aside is taken up first. → did anything change?
static func toggle(q: Dictionary) -> bool:
	var id := follow_id(q)
	if id == "":
		return false
	if q.get("aside", false):
		return take_up(q)
	_b().follow("" if followed(q) else id)
	K.sfx("ui_confirm", 0.6)
	return true


static func take_up(q: Dictionary) -> bool:
	var ok: bool = _b().take_up(str(q.byway))
	K.sfx("ui_confirm" if ok else "ui_error", 0.6)
	if not ok:
		G.sys("ui").toast(tt("fullTitle"), {"icon": "side", "dur": 3.0})
	return ok


static func set_aside(q: Dictionary) -> bool:
	if not q.has("byway") or q.get("state") == "done":
		return false
	if q.get("aside", false):
		return take_up(q)
	_b().put_aside(str(q.byway))
	K.sfx("ui_page", 0.6)
	return true


static func give_up(q: Dictionary) -> bool:
	if not await G.sys("ui").confirm({"title": tt("leaveTitle"), "text": tt("leaveText", {"title": str(q.title)}), "yes": tt("leaveOk"), "no": tt("leaveNo"),
			"seal": G.t("ui.seal.side")}):
		return false
	_b().leave(str(q.byway))
	return true


static func chip(q: Dictionary) -> String:
	if q.get("aside", false):
		return tt("isAside")
	if followed(q):
		return tt("following")
	return G.t("ui.journal.done" if q.get("state") == "done" else "ui.journal.active")


static func detail(flow: Control, q: Dictionary, line: Callable, changed: Callable) -> void:
	var v := K.det_flow(flow)
	var done: bool = q.get("state") == "done"
	if Sketch.of(str(q.get("byway", ""))) == null:
		K.writing(flow)
	K.kick(v, [K.seal(null, G.t("ui.seal.side"), true), tt("section"), chip(q)])
	K.big(v, str(q.get("title", "")))
	var where := str(q.get("place", ""))
	U.label(v, tt("giver", {"name": q.giver, "place": where}) if where != "" else str(q.giver), "body", 14.0, T.INK2, 400, 0.06, false, 1.6)
	if done:
		K.txt(v, str(q.get("desc", "")), 10.0)
	elif str(q.get("said", "")) != "":
		_quote(v, str(q.said))
	else:
		K.txt(v, str(q.get("desc", "")), 10.0)
	K.ink_rule(v)
	if done:
		K.obh(v, tt("ended"))
		K.para(v, str(q.get("end", "")), "body", 15.5, T.INK, 400, 0.04, 1.8)
		if str(q.get("keep", "")) != "":
			K.gap(v, 10)
			K.para(v, str(q.keep), "body", 15.0, T.WINE, 500, 0.03, 1.6)
		_sketch(v, q)
		return
	K.obh(v, G.t("ui.journal.objectives"))
	var obs: Array = q.get("objectives", [])
	for o in obs:
		if not o.done:
			line.call(v, str(o.text), false)
	var past := obs.filter(func(o): return o.done)
	for o in past.slice(-PAST):
		line.call(v, str(o.text), true)
	buttons(v, q, changed)
	_sketch(v, q)


## A thing of the quest, drawn on what is left of the page.
static func _sketch(v: Control, q: Dictionary) -> void:
	var leaf := Sketch.of(str(q.get("byway", "")))
	if leaf:
		K.gap(v, 16)
		v.add_child(leaf)


## The words it was asked in, set apart by a stroke of wine ink.
static func _quote(v: Control, said: String) -> void:
	K.gap(v, 12)
	var h := K.hbox(v, 14)
	var bar := U.drawer(h, Rect2(), func(ci): D_.pen(ci, Vector2(1, 5), Vector2(1.4, ci.size.y - 4), 2.2, T.a(T.WINE, 0.75), 16.0, 0.9))
	bar.custom_minimum_size = Vector2(2, 10)
	bar.size_flags_vertical = Control.SIZE_FILL
	K.para(h, "「%s」" % said, "display", 17.0, T.INK, 600, 0.04, 1.6)


## Follow · set aside / take up · leave: what can be done with a quest under way, in one line under its page.
static func buttons(v: Control, q: Dictionary, changed: Callable) -> void:
	if follow_id(q) == "":
		return
	K.gap(v, 18)
	var h := HFlowContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("h_separation", 14)
	h.add_theme_constant_override("v_separation", 10)
	v.add_child(h)
	if not q.get("aside", false):
		var on := followed(q)
		var f := U.button(h, tt("unfollow" if on else "follow"), "pin", false, not on, 15.0)
		f.picked.connect(func(): if toggle(q): changed.call())
	if q.has("byway"):
		var s := U.button(h, tt("takeUp" if q.get("aside", false) else "aside"), "", false, q.get("aside", false), 15.0)
		s.picked.connect(func(): if set_aside(q): changed.call())
		var g := U.button(h, tt("leave"), "", false, false, 15.0)
		g.picked.connect(func(): if await give_up(q): changed.call())
