extends Control
## 行囊 — the items page (web `src/ui/menu.js` createItems): framed parchment tiles, 4 a row (the list scrolls when the
## bag is full), the item's big coin, name, count, what a bite of it gives and its description on the right; food can
## be eaten (Enter or the button) through the collect system's use_item(id), and the one the eat key would take next
## says so. Sources: ui.providers.items (web shape {id, name, desc, count, icon, usable, kind}), else the save inventory
## over data/gen/items.json (as the web gameplay itemsProvider).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const K = preload("res://ui/screens/menu/kit.gd")

const IT_COLS := 4

var ui
var menu
var sp: Dictionary
var scroller: ScrollContainer
var box: VBoxContainer
var cells: Array = []
var data: Array = []
var sel := 0


class Tile extends Control:
	signal picked
	var on := false
	var hover := false
	var bg: Control
	var ic: Control
	var nm: Label
	var cnt: Label
	var _lift := 0.0

	func _init(it: Dictionary) -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bg = MvBox.new("", _skin(false))
		add_child(bg)
		ic = U.icon(self, str(it.get("icon", it.get("id", ""))), 36.0, T.INK)
		nm = U.label(self, str(it.get("name", "")), "display", 12.5, T.INK2, 600, 0.06, false, 1.0)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if it.get("count") != null:
			cnt = U.label(self, U.t("ui.items.count", {"n": it.count}), "display", 12.5, T.INK2, 600, 0.0, false, 1.0)
			# three figures reach towards the picture: a paper edge keeps them legible
			cnt.add_theme_constant_override("outline_size", 6)
			cnt.add_theme_color_override("font_outline_color", Color(0.96, 0.93, 0.85, 0.9))
		mouse_entered.connect(func(): hover = true; _lay())
		mouse_exited.connect(func(): hover = false; _lay())
		gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				picked.emit())
		resized.connect(_lay)

	static func _skin(s: bool) -> Dictionary:
		# radial-gradient(circle at 50% 40%, rgba(255,253,246,.8), rgba(148,113,47,.08)); inset 1u .32 · 4u ivory .6 · 5u .14
		var d := {"radius": Vector4.ONE * 6, "fill_kind": 2, "fill0": Color(1, 253 / 255.0, 246 / 255.0, 0.8),
			"fill1": Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.08), "rad_center": Vector2(0.5, 0.4), "rad_size": Vector2(0.78, 0.78),
			"ring_a": Vector2(0, 1.5 if s else 1.0), "ring_a_c": T.BRASS3 if s else Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.32),
			"ring_b": Vector2(1.5 if s else 1.0, 2.5 if s else 3.0), "ring_b_c": Color(246 / 255.0, 239 / 255.0, 224 / 255.0, 0.6),
			"ring_c": Vector2(4, 1), "ring_c_c": Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.3 if s else 0.14)}
		if s:
			d.fill0 = Color("#e7f2e7")
			d.fill1 = Color("#bad5cc")
			d.ring_a_c = Color("#347475")
			d["sh_off"] = Vector2(0, 4)
			d["sh_blur"] = 12.0
			d["sh_c"] = Color(80 / 255.0, 60 / 255.0, 30 / 255.0, 0.15)
		return d

	func set_sel(v: bool) -> void:
		if on != v:
			on = v
			bg.set_skin("", _skin(v))
			bg.size = size

	func _lay() -> void:
		var w := size.x
		custom_minimum_size.y = w     # aspect-ratio: 1
		var lift := -1.0 if hover else 0.0
		bg.position = Vector2(0, lift)
		bg.size = Vector2(w, size.y)
		# icon 36u + gap 7u + name 12.5u, centred as one column
		var col_h := 36.0 + 7.0 + 12.5
		var y0 := (size.y - col_h) * 0.5 + lift
		ic.position = Vector2((w - 36.0) * 0.5, y0)
		nm.position = Vector2(4, y0 + 43.0)
		nm.size = Vector2(w - 8, 12.5)
		if cnt:
			var cs := cnt.get_minimum_size()
			cnt.position = Vector2(w - 8.0 - cs.x, 5.0 + lift)
			cnt.size = cs


func setup(u, m) -> void:
	ui = u
	menu = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp = K.split(self, 400.0)
	var sc := K.scroll(sp.list)
	scroller = sc[0]
	box = sc[1]
	K.full(scroller)


func show_page() -> void:
	render()


## The painted picture of a thing in the bag: `bag_<id>` where the plain pictogram of that name is an ink sign used
## elsewhere (the coin of the money pill), its own name, or the web's sign for it.
static func _picture(id: String, sign: String) -> String:
	for n in ["bag_" + id, id]:
		if MvArt.has_icon(n):
			return n
	return sign


func _gather() -> Array:
	if K.has_provider(ui, "items"):
		var out := []
		for x in K.provider(ui, "items"):
			if x is Dictionary and (x.get("count") == null or int(x.count) > 0):
				out.append(x)
		if not out.is_empty() or ui.providers.get("items") is Callable:
			return out
	# the save's inventory over the item table (web gameplay itemsProvider; the menu's own fallback names ui.item.*)
	var inv: Dictionary = ui.model.state().get("inventory", {})
	if ui.model.sample.has("inventory"):
		inv = ui.model.sample.inventory
	var C = G.sys("collect")          # with the goods the byways and the shops add
	var table: Dictionary = C.ITEMS if C != null else G.data("items", {}).get("ITEMS", {})
	var ids := []
	for id in table:
		if not table[id].get("hidden", false) and int(inv.get(id, 0)) > 0:
			ids.append(id)
	ids.sort_custom(func(a, b): return float(table[a].get("order", 0)) < float(table[b].get("order", 0)))
	var out := []
	for id in ids:
		var row: Dictionary = table[id]
		var nk: String = "gameplay.item." + str(id) + ".name"
		var dk: String = "gameplay.item." + str(id) + ".desc"
		if not G.has_text(nk):
			nk = "ui.item." + id + ".name"
			dk = "ui.item." + id + ".desc"
		out.append({"id": id, "name": G.t(nk), "desc": G.t(dk) if G.has_text(dk) else "", "count": int(inv[id]),
			"icon": _picture(str(id), str(row.get("icon", id))), "usable": row.get("kind", "") == "food",
			"kind": str(row.get("kind", "")), "heal": float(row.get("heal", 0.0)), "mana": float(row.get("mana", 0.0))})
	return out


func render() -> void:
	data = _gather()
	K.clear(box)
	K.free_ghost(sp.det)
	K.clear(sp.det)
	cells.clear()
	if data.is_empty():
		K.empty_state(sp.det, "ui.items.empty", "ui.items.emptySub")
		return
	var g := GridContainer.new()
	g.columns = IT_COLS
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_theme_constant_override("margin_right", 6)
	pad.add_theme_constant_override("margin_top", 2)
	pad.add_theme_constant_override("margin_bottom", 4)
	box.add_child(pad)
	pad.add_child(g)
	for i in data.size():
		var c := Tile.new(data[i])
		g.add_child(c)
		var idx := i
		c.picked.connect(func(): _set_sel(idx, true))
		cells.append(c)
	_set_sel(mini(sel, cells.size() - 1), false, true)


func _set_sel(i: int, mouse := false, quiet := false) -> void:
	if cells.is_empty():
		return
	i = clampi(i, 0, cells.size() - 1)
	if i != sel and not quiet:
		K.sfx("ui_move", 0.45)
	sel = i
	for j in cells.size():
		cells[j].set_sel(j == i)
	if not mouse:
		U.reveal.call_deferred(scroller, cells[i])
	_detail(i)


func _detail(i: int) -> void:
	var flow: Control = sp.det
	K.clear(flow)
	var it: Dictionary = data[i]
	var v := K.det_flow(flow)
	# .it-big: a 96u ivory coin, rings 1u brass3 · 5u ivory .8 · 6u .3, the pictogram 56u
	var hb := K.hbox(v)
	var coin := MvBox.new("", {"radius": Vector4.ONE * 99, "fill_kind": 2, "fill0": Color("#fffaf0"), "fill1": Color("#eadcbe"),
		"rad_center": Vector2(0.5, 0.38), "rad_size": Vector2(0.62, 0.62), "out_a": Vector2(0, 1), "out_a_c": T.BRASS3,
		"out_b": Vector2(1, 4), "out_b_c": Color(246 / 255.0, 239 / 255.0, 224 / 255.0, 0.8), "out_c": Vector2(5, 1),
		"out_c_c": K.br(0.3), "sh_off": Vector2(0, 4), "sh_blur": 10.0, "sh_c": Color(80 / 255.0, 60 / 255.0, 30 / 255.0, 0.15)})
	coin.custom_minimum_size = Vector2(96, 96)
	coin.size = Vector2(96, 96)
	hb.add_child(coin)
	var ic := U.icon(coin, str(it.get("icon", it.get("id", ""))), 56.0, T.INK)
	ic.position = Vector2(20, 20)
	K.gap(v, 10)
	K.big(v, str(it.get("name", "")))
	if it.get("count") != null:
		K.kick(v, [G.t("ui.items.held", {"n": it.count})])
	_gives(v, it)
	K.txt(v, str(it.get("desc", "")))
	if it.get("usable", false) and G.sys("collect"):
		K.gap(v, 14)
		var row := K.hbox(v)
		var b := U.button(row, G.t("ui.items.use" if it.get("kind") == "tool" else "ui.items.eat"), str(it.get("icon", it.get("id", ""))), false, false, 15.0)
		b.set_sel(true)
		b.picked.connect(func(): _use(i))


## What a bite of it gives: ♥ +40, the magic drop +10; the eat key's next bite adds its key.
func _gives(v: Node, it: Dictionary) -> void:
	if float(it.get("heal", 0.0)) <= 0.0 and float(it.get("mana", 0.0)) <= 0.0:
		return
	K.gap(v, 8)
	var h := K.hbox(v, 6)
	for r in [["heart", "heal", T.LIFE2], ["spirit", "mana", T.MANA2]]:
		var n := float(it.get(r[1], 0.0))
		if n > 0.0:
			U.icon(h, r[0], 15.0, r[2]).size_flags_vertical = Control.SIZE_SHRINK_CENTER
			U.label(h, "+%d" % int(n), "display", 15.0, r[2], 700, 0.02, false, 1.3)
			K.gap(h, 0, 8)
	if ui.model.food().id == str(it.id):
		U.label(h, G.t("client.shop.nextBite", {"key": ui.input.key_label("heal")}), "display", 12.0, T.BRASS3, 600, 0.06, false, 1.4) \
				.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _use(i: int) -> void:
	if i < 0 or i >= data.size():
		return
	var it: Dictionary = data[i]
	var bag = G.sys("collect")
	if not it.get("usable", false) or bag == null:
		return
	var ok := bool(bag.use_item(it.id))
	K.sfx("ui_confirm" if ok else "ui_cancel_soft", 0.5)
	render()


func keys(inp) -> void:
	if inp.L:
		_set_sel(sel - 1)
	if inp.R:
		_set_sel(sel + 1)
	if inp.U and sel >= IT_COLS:
		_set_sel(sel - IT_COLS)
	if inp.D and floori(float(sel) / IT_COLS) < floori(float(cells.size() - 1) / IT_COLS):
		_set_sel(mini(sel + IT_COLS, cells.size() - 1))
	if inp.confirm(false):
		_use(sel)


func hints() -> Array:
	return [["ui.menu.hintMove", {"up": "↑ ↓", "down": "← →"}], ["client.ui.itemHint", {"key": ui.input.code_label("Enter")}]]
