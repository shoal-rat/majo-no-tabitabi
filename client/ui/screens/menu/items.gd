extends Control
## 行囊 — the items page (web `src/ui/menu.js` createItems): each thing painted on its own scrap of paper, 4 a row (the
## list scrolls when the bag is full), the chosen one ringed with the crimson pen; on the right the thing on a round of
## paper, its name, count, what a bite of it gives and its description, her satchel at the foot of the page. Food can
## be eaten (Enter or the button) through the collect system's use_item(id), and the one the eat key would take next
## says so. Sources: ui.providers.items (web shape {id, name, desc, count, icon, usable, kind}), else the save inventory
## over data/gen/items.json (as the web gameplay itemsProvider).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const K = preload("res://ui/screens/menu/kit.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const PAINTED := preload("res://ui/screens/menu/painted.gdshader")

const IT_COLS := 4

var ui
var menu
var sp: Dictionary
var scroller: ScrollContainer
var box: VBoxContainer
var cells: Array = []
var data: Array = []
var sel := 0
var pic: Control          # her satchel, in the corner the words leave free
var _words: Control       # the detail column in view


class Tile extends Control:
	const PIC := 44.0
	signal picked
	var on := false
	var hover := false
	var slip: Control         # scrap, wash and picture, laid down a little askew
	var bg: Control
	var mark: Control
	var ic: Control
	var nm: Label
	var cnt: Label

	func _init(it: Dictionary, i: int) -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slip = Control.new()
		slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slip.rotation = deg_to_rad(1.5 * sin(i * 2.4 + 0.7))
		add_child(slip)
		bg = MvBox.new("scrap", _skin(false))
		slip.add_child(bg)
		mark = U.drawer(slip, Rect2(), _draw_mark)      # under the picture
		ic = painted(slip, it, PIC, i)
		nm = U.label(slip, str(it.get("name", "")), "display", 13.0, T.INK, 600, 0.06, false, 1.0)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if it.get("count") != null:
			cnt = U.label(slip, U.t("ui.items.count", {"n": it.count}), "display", 12.5, T.INK2, 600, 0.0, false, 1.0)
			# three figures reach towards the picture: a paper edge keeps them legible
			cnt.add_theme_constant_override("outline_size", 6)
			cnt.add_theme_color_override("font_outline_color", Color("#fbf3e2"))
		mouse_entered.connect(func(): hover = true; _lay())
		mouse_exited.connect(func(): hover = false; _lay())
		gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				picked.emit())
		resized.connect(_lay)

	static func _skin(s: bool) -> Dictionary:
		return {"fill0": Color("#fde9b8"), "fill1": Color("#f1cb85"), "wash": 0.5, "wash_rim": 9.0, "sh_off": Vector2(1, 5), "sh_blur": 14.0} if s \
				else {"fill0": Color("#fffaf0"), "fill1": Color("#f8ecd4")}

	func set_sel(v: bool) -> void:
		if on != v:
			on = v
			bg.set_skin("scrap", _skin(v))
			mark.queue_redraw()
			if cnt:
				cnt.add_theme_color_override("font_outline_color", Color("#fae0a8") if on else Color("#fbf3e2"))

	func _lay() -> void:
		var w := size.x
		custom_minimum_size.y = w     # aspect-ratio: 1
		slip.size = size
		slip.pivot_offset = size * 0.5
		slip.position = Vector2(0, -2.0 if hover else 0.0)
		bg.position = Vector2(2, 2)
		bg.size = size - Vector2(4, 4)
		mark.size = size
		# picture + gap 6u + name 13u, centred as one column
		var y0 := (size.y - PIC - 6.0 - 13.0) * 0.5
		ic.position = Vector2((w - PIC) * 0.5, y0)
		nm.position = Vector2(4, y0 + PIC + 6.0)
		nm.size = Vector2(w - 8, 13)
		if cnt:
			var cs := cnt.get_minimum_size()
			cnt.position = Vector2(w - 8.0 - cs.x, 6.0)
			cnt.size = cs

	func _draw_mark(ci: Control) -> void:
		var c := ic.position + Vector2(PIC, PIC) * 0.5
		stand(ci, c + Vector2(0, PIC * 0.46), PIC * 0.86)
		if on:
			D_.paint(ci, "tape_red", Rect2(ci.size.x * 0.5 - 24, -8, 48, 18), Color(1, 1, 1, 0.95), -0.05)

	static func painted(parent: Node, it: Dictionary, units: float, i: int) -> Control:
		var ic := U.icon(parent, str(it.get("icon", it.get("id", ""))), units, T.INK)
		var mat := ShaderMaterial.new()
		mat.shader = PAINTED
		mat.set_shader_parameter("pigment", MvArt.pigment())
		mat.set_shader_parameter("seed", Vector2(fmod(i * 0.618, 1.0), fmod(i * 0.755, 1.0)))
		ic.material = mat
		return ic

	## The soft shade under a thing standing on the paper.
	static func stand(ci: Control, at: Vector2, w: float) -> void:
		ci.draw_set_transform(at, 0.0, Vector2(1.0, 0.2))
		ci.draw_texture_rect(MvArt.painting("dab1"), Rect2(-w * 0.5, -w * 0.5, w, w), false, T.a(T.INK2, 0.26))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func setup(u, m) -> void:
	ui = u
	menu = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp = K.split(self, 400.0)
	var sc := K.scroll(sp.list)
	scroller = sc[0]
	box = sc[1]
	K.full(scroller)
	pic = U.drawer(sp.det_box, Rect2(), func(ci): D_.paint(ci, "page_items", Rect2(Vector2.ZERO, ci.size), Color(1, 1, 1, 0.8)))
	pic.show_behind_parent = true
	sp.det_box.resized.connect(_place_pic)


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
	K.clear(sp.det)
	pic.visible = false
	cells.clear()
	if data.is_empty():
		K.empty_state(sp.det, "ui.items.empty", "ui.items.emptySub")
		return
	var g := GridContainer.new()
	g.columns = IT_COLS
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_theme_constant_override("margin_right", 6)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_bottom", 10)
	box.add_child(pad)
	pad.add_child(g)
	for i in data.size():
		var c := Tile.new(data[i], i)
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
	K.gap(v, 4)
	var row := K.hbox(v)
	K.gap(row, 0, 6)
	var round := MvBox.new("medallion", {"sh_c": Color(0.11, 0.063, 0.086, 0.26)})
	round.custom_minimum_size = Vector2(118, 118)
	row.add_child(round)
	U.drawer(round, Rect2(0, 0, 118, 118), func(ci):
		D_.dab(ci, Vector2(59, 59), 92, T.a(Color("#e8b765"), 0.42), i, i * 0.9)
		Tile.stand(ci, Vector2(59, 90), 62))
	var ic := Tile.painted(round, it, 70.0, i)
	ic.position = Vector2(24, 22)
	K.gap(v, 6)
	K.big(v, str(it.get("name", "")))
	if it.get("count") != null:
		K.kick(v, [G.t("ui.items.held", {"n": it.count})])
	_gives(v, it)
	K.txt(v, str(it.get("desc", "")))
	if it.get("usable", false) and G.sys("collect"):
		K.gap(v, 14)
		var b := U.button(K.hbox(v), G.t("ui.items.use" if it.get("kind") == "tool" else "ui.items.eat"), str(it.get("icon", it.get("id", ""))), false, false, 15.0)
		b.set_sel(true)
		b.picked.connect(func(): _use(i))
	_words = v
	_place_pic.call_deferred()


func _place_pic() -> void:
	if not is_instance_valid(_words):
		return
	var room: float = sp.det_box.size.y - _words.get_combined_minimum_size().y - 26.0
	var h := minf(room, 190.0)
	pic.visible = h > 100.0
	pic.size = Vector2(h * 1.33, h)
	pic.position = sp.det_box.size - pic.size - Vector2(8, 4)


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
