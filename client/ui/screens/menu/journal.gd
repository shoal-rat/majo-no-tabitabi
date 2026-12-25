extends Control
## 手记 — the journal page of the grimoire (web `src/ui/menu.js` createJournal): four sub-pages on one row
## (托付 quests · 见闻 lore · 元素笔记 notes · 旅途见闻 wilds) over a scrolling list, the entry's detail on the right.
## Quests: filter chips 全部 / 进行中 / 已了 (key F), grouped under a chapter line per episode (data/gen/episodes.json)
## in story order, active first and main first inside, the byways (menu/roadside.gd) in a chapter of their own after the
## episode under way; opens on what she follows, else on the bookmark, the first leaf.
## Keys: ← → sub-page, ↑ ↓ entry, F filter, Enter follow, X set aside. Sources: ui.providers.journal / lore (web shapes), notes from the save
## (elementNotes), wilds from the wilds system (menu/wilds.gd). In a journal from before, the lore begins with what is new
## since (menu/addenda.gd).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const K = preload("res://ui/screens/menu/kit.gd")
const Bookmark = preload("res://ui/screens/menu/bookmark.gd")
const Notes = preload("res://ui/screens/menu/notes.gd")
const Wilds = preload("res://ui/screens/menu/wilds.gd")
const Roadside = preload("res://ui/screens/menu/roadside.gd")
const Addenda = preload("res://ui/screens/menu/addenda.gd")

const MODES: Array[String] = ["quests", "lore", "notes", "wilds"]
const FILTERS: Array[String] = ["all", "active", "done"]

var ui
var menu
var mode := "quests"
var filter := "all"
var data: Array = []
var nav = null

var sp: Dictionary          # split parts
var sub_row: HBoxContainer
var sub_tabs := {}
var filt_row: HBoxContainer
var chips := {}
var scroller: ScrollContainer
var list_box: VBoxContainer
var _gap_a: Control
var _gap_b: Control


## a sub-tab (.mn-subtabs .st) or a filter chip (.mn-filt .fc): text + a small count
class Pill extends Control:
	signal picked
	var lab: Label
	var num: Label
	var on := false
	var hover := false
	var chip := false
	var pad := Vector4(8, 8, 8, 8)

	func _init(is_chip: bool) -> void:
		chip = is_chip
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if chip:
			pad = Vector4(13, 8, 13, 8)
		lab = U.label(self, "", "display", 14.0 if chip else 14.5, T.INK2, 600, 0.08 if chip else 0.06, false, 1.3 if chip else 1.4)
		num = U.label(self, "", "display", 11.0, T.INK3, 500, 0.0, false, 1.0)
		mouse_entered.connect(func(): hover = true; _paint())
		mouse_exited.connect(func(): hover = false; _paint())
		gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				accept_event()
				picked.emit())

	func set_text(s: String, n: String) -> void:
		lab.text = s
		num.text = n
		var ls := lab.get_minimum_size()
		var ns := num.get_minimum_size()
		var g := 5.0 if chip else 4.0
		var h := ls.y + pad.y + pad.w
		custom_minimum_size = Vector2(pad.x + ls.x + g + ns.x + pad.z, h)
		size = custom_minimum_size
		lab.position = Vector2(pad.x, pad.y)
		lab.size = ls
		num.position = Vector2(pad.x + ls.x + g, (h - ns.y) * 0.5 + (0.5 if chip else 1.0))
		num.size = ns
		_paint()

	func set_on(v: bool) -> void:
		on = v
		_paint()

	func _paint() -> void:
		lab.add_theme_color_override("font_color", T.INK if on or hover else T.INK2)
		num.add_theme_color_override("font_color", T.INK2 if on else T.INK3)
		queue_redraw()

	## the tab is underlined in crimson, the filter ringed by the pen
	func _draw() -> void:
		if on and not chip:
			D_.pen(self, Vector2(pad.x - 5, size.y - 3.2), Vector2(size.x - pad.z + 4, size.y - 4.4), 1.9, T.a(T.WINE, 0.95), 14.0, 0.9)
		elif on:
			D_.lay(self, Rect2(3, 5, size.x - 6, size.y - 9), T.a(K.OCHRE, 0.44), T.a(K.OCHRE, 0.32), get_index())
			_loop()
		elif hover:
			D_.lay(self, Rect2(2, 5, size.x - 4, size.y - 9), T.a(K.OCHRE, 0.26), T.a(K.OCHRE, 0.16), get_index())

	## once round the word and a little past where it began
	func _loop() -> void:
		var c := size * 0.5
		var r := Vector2(size.x * 0.5 - 1.5, size.y * 0.5 - 3.0)
		var pts := PackedVector2Array()
		for i in 49:
			var u := i / 48.0
			var a := -2.3 + u * (TAU + 0.5)
			var d := Vector2(cos(a), sin(a))
			# between an ellipse and a box, so that it clears the word's ends
			d *= pow(pow(absf(d.x), 3.2) + pow(absf(d.y), 3.2), -1.0 / 3.2)
			pts.append(c + d * (r - Vector2(1.6, 1.6) * (1.0 - u)))
		D_.stroke(self, pts, 1.2, T.a(T.INK2, 0.85), 12.0, 20.0, 0.3)


func setup(u, m) -> void:
	ui = u
	menu = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp = K.split(self, 400.0)
	var L: Control = sp.list
	var col := K.vbox(L)
	K.full(col)
	# sub-tabs: one row, a pen line under it (padding-bottom 6u, margin-bottom 10u)
	var subw := MarginContainer.new()
	subw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subw.add_theme_constant_override("margin_bottom", 7)
	col.add_child(subw)
	U.drawer(subw, Rect2(), func(ci): D_.hline(ci, 0.0, ci.size.x, ci.size.y + 5.0, 1.0, T.a(T.INK2, 0.42), 0.05)).show_behind_parent = true
	sub_row = K.hbox(subw, 2)
	for m2 in MODES:
		var p := Pill.new(false)
		sub_row.add_child(p)
		p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		p.picked.connect(func(): if mode != m2: mode = m2; render(); menu.refresh_hints(); K.sfx("ui_page", 0.6))
		sub_tabs[m2] = p
	_gap_a = K.gap(col, 8)
	filt_row = K.hbox(col, 6)
	for f in FILTERS:
		var c := Pill.new(true)
		filt_row.add_child(c)
		c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		c.picked.connect(func(): if filter != f: filter = f; render(); K.sfx("ui_move", 0.5))
		chips[f] = c
	_gap_b = K.gap(col, 6)
	var sc := K.scroll(col)
	scroller = sc[0]
	list_box = sc[1]
	scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 0)


func show_page() -> void:
	render()


## Turned up at what is new since this journal was last open.
func open_addenda() -> void:
	mode = "lore"
	render()
	menu.refresh_hints()


## keep: the id of the entry to stay on.
func render(keep := "") -> void:
	if sp.is_empty():
		return
	var quests := K.provider(ui, "journal") + (Roadside.rows() if not ui.model.sample.has("journal") else [])
	var air = G.sys("winds")
	var lore: Array = K.provider(ui, "lore") + (air.journal() if air and not ui.model.sample.has("lore") else [])
	var st: Dictionary = ui.model.state()
	sub_tabs.quests.set_text(G.t("ui.journal.quests"), str(quests.size()))
	sub_tabs.lore.set_text(G.t("ui.journal.lore"), str(lore.size()))
	var nc := Notes.count(st)
	sub_tabs.notes.set_text(G.t("elements.ui.tab"), "%d/%d" % [nc.n, nc.of])
	var wc := Wilds.count(ui)
	sub_tabs.wilds.set_text(G.t("gameplay.wilds.page.tab"), "%d/%d" % [wc.n, wc.of])
	for m2 in MODES:
		sub_tabs[m2].set_on(m2 == mode)
	# .mn-filt: margin -2u 0 6u under the sub-tabs' 10u
	filt_row.visible = mode == "quests"
	_gap_b.visible = mode == "quests"
	_gap_a.custom_minimum_size.y = 8 if mode == "quests" else 10
	var chapters := _chapters(quests) if mode == "quests" else []
	data = []
	if mode == "quests":
		var sv = G.sys("save")
		if filter == "all" and sv and sv.started and not ui.model.sample.has("journal"):
			data.append(Bookmark.page())
		for c in chapters:
			data.append_array(c.list)
	elif mode == "notes":
		data = Notes.entries(st)
	elif mode == "wilds":
		data = Wilds.entries(ui)
	else:
		data = (Addenda.rows() if not ui.model.sample.has("lore") else []) + lore
	K.clear(list_box)
	K.free_ghost(sp.det)
	K.clear(sp.det)
	nav = null
	if data.is_empty():
		if mode == "quests" and quests.size():
			K.empty_state(sp.det, "ui.journal.emptyFilter")
		elif mode == "quests":
			K.empty_state(sp.det, "ui.journal.emptyQuests", "ui.journal.emptyQuestsSub")
		else:
			K.empty_state(sp.det, "ui.journal.emptyLore", "ui.journal.emptyLoreSub")
		return
	var heads := {}
	for c in chapters:
		heads[c.list[0]] = c
	var rows := []
	var first := true
	var notes: bool = mode == "lore" and data[0].has("addenda")
	for q in data:
		if notes and (first or not q.has("addenda")):
			K.chapter(list_box, G.t("addenda.name" if first else "ui.journal.lore"), "", false, first)
			notes = first
		if heads.has(q):
			var ch: Dictionary = heads[q]
			K.chapter(list_box, ch.title, ch.count, ch.done == ch.of, first)
		first = false
		var r := K.row(list_box)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		match mode:
			"notes":
				Notes.row(r, q)
			"wilds":
				Wilds.row(r, q)
			"quests":
				if q.get("bookmark", false):
					K.row_icon(r, "journal", 17.0, T.WINE)
					K.row_title(r, q.title)
					rows.append(r)
					continue
				var done: bool = q.get("state") == "done"
				K.seal(r.box, G.t("ui.seal.main" if q.get("main", false) else "ui.seal.side"), not q.get("main", false)).size_flags_vertical = Control.SIZE_SHRINK_CENTER
				K.row_title(r, str(q.get("title", "")), done)
				r.done = done
				if Roadside.followed(q):
					K.row_icon(r, "pin", 15.0, T.WINE)
				K.row_chip(r, Roadside.chip(q), not done and not q.get("aside", false))
			_:
				if q.has("addenda"):
					Addenda.row(r, q)
				else:
					K.row_icon(r, "ema", 16.0, T.BRASS3)
					K.row_title(r, str(q.get("title", "")))
		rows.append(r)
	var start := 0
	if mode == "quests":
		var best := 0
		for i in data.size():
			var q: Dictionary = data[i]
			var k := 3 if keep != "" and str(q.get("id", "")) == keep else 2 if Roadside.followed(q) else 1 if q.get("state") != "done" else 0
			if k > best:
				best = k
				start = i
	scroller.scroll_vertical = 0
	nav = K.nav(rows, _detail, scroller).bind(start)
	_show_row(rows[start])


## A list built this frame has no heights yet: its row comes into view as soon as it has.
func _show_row(row) -> void:
	for i in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if is_instance_valid(row) and row.is_inside_tree():
		U.reveal(scroller, row)


## quests after the filter, grouped by episode in story order: [{title, list, done, of}]; quests of no episode last
func _chapters(quests: Array) -> Array:
	var counts := {"all": quests.size(), "active": 0, "done": 0}
	for q in quests:
		counts["done" if q.get("state") == "done" else "active"] += 1
	for f in FILTERS:
		chips[f].set_text(G.t("ui.journal.filter." + f), str(counts[f]))
		chips[f].set_on(f == filter)
	var eps: Array = G.data("episodes", {}).get("EPISODES", [])
	var by_ep := {}
	for q in quests:
		var ek := "road" if q.get("road", false) else ""
		for e in eps:
			if (e.get("quests", []) as Array).has(q.get("id", "")):
				ek = str(e.id)
				break
		if not by_ep.has(ek):
			by_ep[ek] = []
		by_ep[ek].append(q)
	var out := []
	var here := 0                # the byways stand after the last episode that is under way
	for e in eps:
		if by_ep.has(e.id):
			_add_chapter(out, G.t(e.title) if e.get("title", "") != "" else str(e.id), by_ep[e.id])
			if by_ep[e.id].any(func(q): return q.get("state") != "done"):
				here = out.size()
	if by_ep.has("road"):
		var road := []
		_add_chapter(road, G.t("byways.ui.section"), by_ep.road)
		for c in road:
			c.count = G.t("byways.ui.count", {"n": by_ep.road.filter(func(q): return q.has("byway") and q.state == "active" and not q.aside).size(), "of": G.sys("byways").MAX_ACTIVE})
			out.insert(here, c)
	if by_ep.has(""):
		_add_chapter(out, G.t("ui.journal.looseChapter"), by_ep[""])
	return out


func _add_chapter(out: Array, title: String, all: Array) -> void:
	var list := []
	var done := 0
	for q in all:
		var d: bool = q.get("state") == "done"
		if d:
			done += 1
		if filter == "all" or (filter == "done") == d:
			list.append(q)
	# active first, main first (stable)
	var act := []
	var fin := []
	for main_first in [true, false]:
		for q in list:
			if bool(q.get("main", false)) == main_first:
				(fin if q.get("state") == "done" else act).append(q)
	list = act + fin
	if list.size():
		out.append({"title": title, "list": list, "done": done, "of": all.size(), "count": G.t("ui.journal.chapterCount", {"n": done, "of": all.size()})})


func _detail(i: int) -> void:
	var flow: Control = sp.det
	K.free_ghost(flow)
	K.clear(flow)
	if i < 0 or i >= data.size():
		return
	var q: Dictionary = data[i]
	if q.get("bookmark", false):
		Bookmark.detail(flow, q, menu, _ask_clue)
		return
	if mode == "notes":
		Notes.detail(flow, q, ui.model.state())
		return
	if mode == "wilds":
		Wilds.detail(flow, q)
		return
	if q.get("road", false):
		Roadside.detail(flow, q, _objective, _changed)
		return
	if q.has("addenda"):
		Addenda.detail(flow, q, data, menu, func(k: int): nav.set_i(k))
		return
	var v := K.det_flow(flow)
	if mode == "lore" and q.get("id") == "c_e1_page":
		var leaf := preload("res://ui/widgets/story_leaf.gd").new()
		leaf.custom_minimum_size.y = 395
		v.add_child(leaf)
		leaf.write(q.title, q.text)
		return
	if mode == "quests":
		var main: bool = q.get("main", false)
		var done: bool = q.get("state") == "done"
		if main:
			K.vignette(flow, "page_journal", 200.0)
		else:
			K.writing(flow)
		K.kick(v, [K.seal(null, G.t("ui.seal.main" if main else "ui.seal.side"), not main),
			G.t("ui.journal.main" if main else "ui.journal.side"), G.t("ui.journal.done" if done else "ui.journal.active")])
		K.big(v, str(q.get("title", "")))
		if str(q.get("desc", "")) != "":
			K.txt(v, str(q.desc))
		var obs: Array = q.get("objectives", []) if q.get("objectives") is Array else []
		if obs.size():
			K.ink_rule(v)
			K.obh(v, G.t("ui.journal.objectives"))
			# Put the current line above the fold, keeping history in order.
			for complete in [false, true]:
				for o in obs:
					if bool(o.get("done", false)) == complete:
						_objective(v, str(o.get("text", "")), complete)
				if not complete:
					Roadside.buttons(v, q, _changed)
	else:
		K.pressed(flow, str(q.get("id", "")))
		K.kick(v, [G.t("ui.journal.lore")])
		K.big(v, str(q.get("title", "")))
		K.txt(v, str(q.get("text", "")))
		if not q.get("exchange", []).is_empty():
			K.ink_rule(v)
			for line in q.exchange:
				K.kick(v, [line[0]], 10)
				K.txt(v, line[1], 3)


## `.ob`: a 16u ring and the line (400 15u/1.6 body), margin 6u 0. Crimson is what is to be done now; what is done has its
## tick in brown.
func _objective(v: Control, text: String, done: bool) -> void:
	K.gap(v, 6)
	var h := K.hbox(v, 10)
	var bw := K.vbox(h)
	bw.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	K.gap(bw, 4)     # the ring sits 4u down the first line
	var turn := text.length() * 0.7      # no two begun at the same place
	var bx := U.drawer(bw, Rect2(0, 0, 16, 16), func(ci):
		var c := Vector2(8, 8)
		if done:
			D_.arc(ci, c, 7.0, turn, turn + TAU - 0.3, 1.0, T.a(T.INK2, 0.72))
			D_.stroke(ci, PackedVector2Array([Vector2(3.6, 7.2), Vector2(5.6, 9.4), Vector2(7.2, 11.6), Vector2(10.4, 6.6), Vector2(15.4, 0.8)]), 1.7, T.a(T.INK2, 0.95), 1.0, 8.0)
		else:
			D_.dab(ci, c, 17.0, T.a(T.WINE2, 0.20), 1)
			D_.arc(ci, c, 7.0, turn, turn + TAU + 0.5, 1.5, T.WINE))
	bx.custom_minimum_size = Vector2(16, 16)
	K.para(h, text, "body", 15.0, T.INK2 if done else T.INK, 400, 0.0, 1.6)


## Something about the entry she looks at is different now: the page again, on the same entry.
func _changed() -> void:
	var at := str(data[nav.i].get("id", "")) if nav else ""
	render(at)
	menu.refresh_hints()


func _ask_clue() -> void:
	var story = G.sys("story")
	if not story or story.current_id() not in ["c_e1_geckos", "c_e1_greens"] or not story.layer:
		return
	var stage = story.layer.module("ep1")
	if stage:
		stage.request_clue()
		K.sfx("ui_page", 0.6)
		render()


func keys(inp) -> void:
	if inp.L or inp.R:
		var k := MODES.find(mode)
		mode = MODES[(k + (MODES.size() - 1 if inp.L else 1)) % MODES.size()]
		render()
		menu.refresh_hints()
		K.sfx("ui_page", 0.6)
		return
	if mode == "quests" and inp.code_pressed("KeyF"):
		filter = FILTERS[(FILTERS.find(filter) + 1) % FILTERS.size()]
		render()
		K.sfx("ui_move", 0.5)
		return
	if nav:
		if data[nav.i].has("addenda") and inp.confirm(true):
			Addenda.mark(menu, data[nav.i])
			return
		if data[nav.i].get("bookmark", false) and inp.confirm(true):
			var q: Dictionary = data[nav.i]
			if q.has("clue"):
				_ask_clue()
			else:
				Bookmark.locate(menu, q.main_at if q.main_at != null else q.side_at)
			return
		if mode == "quests" and (inp.confirm(true) and Roadside.toggle(data[nav.i]) or inp.code_pressed("KeyX") and Roadside.set_aside(data[nav.i])):
			_changed()
			return
		nav.keys(inp)


func hints() -> Array:
	var out := [["ui.menu.hintMove", {"up": "↑", "down": "↓"}], ["ui.menu.hintSub", {"key": "← →"}]]
	if mode == "quests":
		out.append(["ui.journal.hintFilter", {"key": "X" if ui.input.using_pad else "F"}])
		if Roadside.rows().size():
			out.append(["byways.ui.hintFollow", {"key": "A" if ui.input.using_pad else "Enter"}])
			out.append(["byways.ui.hintAside", {"key": "RS" if ui.input.using_pad else "X"}])
	elif mode == "lore" and data.size() and data[0].has("addenda"):
		out.append(["addenda.hint", {"key": "A" if ui.input.using_pad else "Enter"}])
	return out


static func sample_wilds() -> Dictionary:
	return Wilds.sample()
