extends RefCounted
## The kettle's page (systems/campfire), a recipe card: two rounds for the kettle, what comes of them, and what the satchel holds. A low sheet,
## so that the fire stays in sight. ←→↑↓ or the pointer choose, E puts in or takes out, with two in the kettle E cooks.
##   var pair: Array = await Pot.open(ui, campfire, colour)     two item ids, [] when she leaves it
## colour: called with the brew's tint while both are in, white else (the steam takes it on).

signal closed(pair: Array)

const U = preload("res://ui/widgets/mv_ui.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const CER = preload("res://ui/screens/ceremony.gd")
const Brews = preload("res://systems/campfire/brews.gd")
const W := 668.0
const PAD := 30.0
const CELL := 60.0
const GAP := 7.0
const COLS := 9
const OCHRE := Color("#e2a94c")
const TOP := 118.0             # where the satchel's rows begin
const THUMB := 1.28            # the page on a touchscreen, and what its buttons measure there
const THUMB_BTN := Vector2(112, 46)

static var up                  # the page that is open
var _ui
var _big := 1.0
var _f
var _colour: Callable
var _node: Control
var _sheet: Control
var _grid: Control
var _slots: Control
var _name: Label
var _wash: Control
var _tint := Color(1, 1, 1, 0)
var _does: Label
var _picked: Label
var _hint: HBoxContainer
var _cook
var _modal := {}
var _items: Array = []
var _cells: Array = []
var _in: Array = []            # what is in the kettle: indices of _items
var _sel := 0
var _t := 0.0
var _h := 0.0
var _done := false


static func open(ui, f, colour: Callable) -> Array:
	var p = new()
	up = p
	p._build(ui, f, colour)
	var pair: Array = await p.closed
	up = null
	return pair


## Away with the page, nothing cooked.
static func shut() -> void:
	if up and is_instance_valid(up._node):
		up._close([])


func _build(ui, f, colour: Callable) -> void:
	_ui = ui
	_f = f
	_colour = colour
	_items = f.larder()
	_big = 1.0 if ui.touch == null else THUMB
	_node = CER._full(ui.layers.host, true)
	_sheet = Control.new()
	_sheet.scale = Vector2.ONE * _big
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node.add_child(_sheet)
	var rows := ceili(_items.size() / float(COLS))
	var foot_h := 34.0 if ui.touch == null else THUMB_BTN.y
	_h = TOP + rows * (CELL + GAP) + foot_h + 24.0
	_sheet.size = Vector2(W, _h)
	MvBox.make(_sheet, "paper", Rect2(0, 0, W, _h))
	for i in 2:
		MvBox.make(_sheet, "medallion", Rect2(PAD + i * 94, 22, 74, 74), {"sh_blur": 7.0})
	U.drawer(_sheet, Rect2(0, 0, W, TOP), func(ci):
		D_.paint(ci, "press_cosmos", Rect2(W - 96, 10, 74, 94), Color(1, 1, 1, 0.96), 0.22)
		D_.pen(ci, Vector2(PAD, TOP - 11), Vector2(W - PAD, TOP - 11), 1.0, T.a(T.INK2, 0.5), 30.0))
	# the brew's colour, washed under its name
	_wash = U.drawer(_sheet, Rect2(PAD + 184, 26, 170, 30), func(ci): D_.swash(ci, Rect2(0, 0, _name.get_minimum_size().x + 24.0, 30), _tint, 2))
	_slots = U.drawer(_sheet, Rect2(PAD, 22, 168, 74), _draw_slots)
	for i in 2:
		var hit := _button(_slots, Rect2(i * 94, 0, 74, 74))
		hit.gui_input.connect(func(e): if _click(e) and i < _in.size(): _put(_in[i]))
	_name = U.label(_sheet, "", "body", 22, T.INK, 400, 0.06, false, 1.3)
	_name.position = Vector2(PAD + 194, 26)
	_name.size = Vector2(W - PAD * 2.0 - 194 - 66, 28)
	_does = U.label(_sheet, "", "body", 14.5, T.INK2, 400, 0.03, false, 1.5)
	U.wrap(_does, TextServer.AUTOWRAP_WORD_SMART)
	_does.position = Vector2(PAD + 194, 56)
	_does.size = Vector2(W - PAD * 2.0 - 194 - 66, 46)
	_grid = Control.new()
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.position = Vector2(PAD, TOP)
	_sheet.add_child(_grid)
	for i in _items.size():
		_cells.append(_cell(i))
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override("separation", 14)
	foot.position = Vector2(PAD, _h - foot_h - 16.0)
	foot.size = Vector2(W - PAD * 2.0, foot_h)
	_sheet.add_child(foot)
	_picked = U.label(foot, "", "body", 14, T.INK, 400, 0.03, false, 1.3)
	_picked.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint = HBoxContainer.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(_hint)
	_cook = _foot_button(foot, "campfire.pot.cook", _finish)
	_foot_button(foot, "campfire.pot.back", func(): _close([]))
	_modal = {"node": _node, "update": _update, "relabel": _hints}
	ui.push_modal(_modal)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hints()
	_show()
	CER.sfx("ui_open", 0.6)


func _foot_button(foot: Control, key: String, call: Callable):
	var b = U.button(foot, G.t(key), "", false, key.ends_with("cook"), 14)
	b.custom_minimum_size = b.size
	if _ui.touch != null:
		U.thumb(b, THUMB_BTN)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if key.ends_with("cook") and _ui.touch == null:
		U.drawer(b, Rect2(Vector2.ZERO, b.size), func(ci): D_.swash(ci, Rect2(0, 2, ci.size.x, ci.size.y - 4), T.a(OCHRE, 0.5), 3)).show_behind_parent = true
	b.picked.connect(call)
	b.hovered.connect(func(): b.set_sel(true))
	b.mouse_exited.connect(func(): b.set_sel(false))
	return b


func _button(parent: Control, r: Rect2) -> Control:
	var c := Control.new()
	c.position = r.position
	c.size = r.size
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(c)
	return c


static func _click(e: InputEvent) -> bool:
	return e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT


func _cell(i: int) -> Control:
	var c := _button(_grid, Rect2((i % COLS) * (CELL + GAP), (i / COLS) * (CELL + GAP), CELL, CELL))
	var bg := U.drawer(c, Rect2(0, 0, CELL, CELL), func(ci): _draw_cell(ci, i))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic = U.icon(c, _items[i].icon, 34, T.INK)
	ic.position = Vector2(13, 9)
	var n := U.label(c, str(_items[i].n), "display", 13, T.INK, 600, 0.0, false, 1.1)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	n.position = Vector2(CELL - 31, CELL - 19)
	n.size = Vector2(28, 16)
	c.mouse_entered.connect(func(): _go(i))
	c.gui_input.connect(func(e): if _click(e): _put(i))
	return c


func _draw_cell(ci: CanvasItem, i: int) -> void:
	var used := _in.count(i)
	var c := Vector2(30, 26)
	var here := i == _sel
	# a blot under each; what goes in is painted over again, what she points at is ringed
	D_.dab(ci, c, CELL * 0.92, T.a(OCHRE, 0.62 if used else 0.34 if here else 0.13), i, i * 1.7)
	if here:
		D_.loop(ci, c, Vector2(25, 24), 1.5, T.WINE, -2.1 + i * 0.4)
	elif used:
		D_.loop(ci, c, Vector2(25, 24), 1.1, T.a(T.INK2, 0.8), -2.1 + i * 0.4)
	if _in.size() < 2 and _goes(i):
		U.star(ci, Vector2(CELL - 9, 9), 12, T.BRASS3, 0.15)


## Does it make something she knows of, with what is in the kettle already or, while that is empty, with anything she has?
func _goes(i: int) -> bool:
	for j in _items.size() if _in.is_empty() else _in:
		var id: String = Brews.of(_f.data, _items[i].id, _items[j].id).id
		if id != "plain" and _f.heard(id):
			return true
	return false


func _draw_slots(ci: CanvasItem) -> void:
	for i in 2:
		var c := Vector2(37 + i * 94, 37)
		if i < _in.size():
			D_.dab(ci, c, 58, T.a(OCHRE, 0.42), i, i * 2.0)
		else:                                  # still to come: a ring of dots
			for q in 12:
				D_.arc(ci, c, 20.0, TAU * q / 12.0, TAU * (q + 0.45) / 12.0, 1.2, T.a(T.INK3, 0.8), false)
	D_.pen(ci, Vector2(77.5, 37), Vector2(90.5, 37.6), 1.9, T.INK2, 0.0)
	D_.pen(ci, Vector2(84, 30.5), Vector2(84.3, 43.5), 1.9, T.INK2, 0.0)


func _go(i: int) -> void:
	if i == _sel or i < 0 or i >= _items.size():
		return
	_sel = i
	CER.sfx("ui_move", 0.4)
	_show()


## In with it, or out again. One kind can go in twice when there are two of it.
func _put(i: int) -> void:
	_sel = i
	if _in.has(i) and (_in.size() == 2 or int(_items[i].n) < 2):
		_in.erase(i)
		CER.sfx("ui_back", 0.5)
	elif _in.size() < 2:
		_in.append(i)
		CER.sfx("bubble" if _in.size() == 2 else "ui_select", 0.5)
	else:
		_in[1] = i
		CER.sfx("bubble", 0.5)
	_show()


func _show() -> void:
	for c in _slots.get_children():
		if c.has_meta("ic"):
			c.queue_free()
	for q in _in.size():
		var ic = U.icon(_slots, _items[_in[q]].icon, 40, T.INK)
		ic.position = Vector2(17 + q * 94, 17)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.set_meta("ic", true)
	_slots.queue_redraw()
	for c in _cells:
		c.get_child(0).queue_redraw()
	_picked.text = _items[_sel].name if _sel < _items.size() else ""
	var tint := Color.WHITE
	if _in.size() < 2:
		_name.text = G.t("campfire.pot.pick")
		_does.text = G.t("campfire.pot.star") if range(_items.size()).any(_goes) else ""
	else:
		var r := Brews.of(_f.data, _items[_in[0]].id, _items[_in[1]].id)
		if _f.knows(r.id):
			_name.text = G.t("campfire.brew.%s.name" % r.id)
			_does.text = G.t("campfire.brew.%s.does" % r.id)
		else:
			_name.text = "%s × %s" % [_items[_in[0]].name, _items[_in[1]].name]
			_does.text = G.t("campfire.pot.unknown")
		tint = Color(str(r.get("tint", "#ffffff")))
	_tint = T.a(tint.lerp(OCHRE, 0.35), 0.75 if _in.size() == 2 else 0.0)
	_wash.queue_redraw()
	_cook.modulate.a = 1.0 if _in.size() == 2 else 0.35
	if _colour.is_valid():
		_colour.call(tint)


func _hints() -> void:
	if _ui.touch != null:
		return
	var inp = _ui.input
	CER.fill_hint(_hint, "campfire.pot.hint", {"move": "←→", "ok": inp.key_label("interact"), "back": inp.code_label("Escape")}, 12.5, T.INK2, 0.04, true, 3.0)
	_hint.alignment = BoxContainer.ALIGNMENT_END


func _finish() -> void:
	if _in.size() == 2:
		_close([_items[_in[0]].id, _items[_in[1]].id])
	else:
		CER.sfx("ui_error", 0.5)


func _close(pair: Array) -> void:
	if _done:
		return
	_done = true
	if pair.is_empty():
		CER.sfx("ui_close", 0.6)
		if _colour.is_valid():
			_colour.call(Color.WHITE)
	_ui.pop_modal(_modal)
	_node.queue_free()
	closed.emit(pair)


func _update(dt: float) -> void:
	_t += dt
	var k := clampf(_t / 0.24, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	_sheet.modulate.a = k
	_sheet.position = Vector2((_node.size.x - W * _big) * 0.5, _node.size.y - _h * _big - 26.0 + 14.0 * (1.0 - k)).round()
	var inp = _ui.input
	if inp.cancel():
		inp.eat()
		_close([])
		return
	if inp.L:
		_go(_sel - 1)
	if inp.R:
		_go(_sel + 1)
	if inp.U:
		_go(_sel - COLS)
	if inp.D:
		_go(mini(_sel + COLS, _items.size() - 1) if _sel / COLS < (_items.size() - 1) / COLS else _sel)
	if inp.confirm(true):
		if _in.size() == 2 and _in.has(_sel):
			_finish()
		else:
			_put(_sel)
	inp.eat()
