extends RefCounted
## The knots' page over a fire or a counter (systems/knots): the handle of the broom with its loops, the ten cords, and what
## the chosen one does. A low sheet like the kettle's (ui/screens/pot.gd), so that the fire stays in sight. ←→↑↓ or the
## pointer choose, E ties on or takes off, Esc is done. At the fire her sitting holds the game; elsewhere the page does.
##   await Knots.open(ui, knots)

signal closed

const U = preload("res://ui/widgets/mv_ui.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const CER = preload("res://ui/screens/ceremony.gd")
const Cords = preload("res://systems/knots/cords.gd")
const W := 716.0
const H := 372.0
const PAD := 30.0
const CELL := 78.0
const GAP := 8.0
const COLS := 5
const OCHRE := Color("#e2a94c")
const TOP := 128.0
const TEXT_X := PAD + COLS * (CELL + GAP) + 16.0
const THUMB := 1.24             # the page on a touchscreen, and what its buttons measure there
const THUMB_BTN := Vector2(104, 46)

static var up                   # the page that is open
var _ui
var _k
var _big := 1.0
var _h := H
var _node: Control
var _sheet: Control
var _handle: Control
var _cells: Array = []
var _name: Label
var _does: Label
var _how: Label
var _say: Label
var _hint: HBoxContainer
var _tie
var _modal := {}
var _sel := 0
var _t := 0.0
var _pull := 0.0                # the cord that was just tied draws tight
var _done := false
var _holds := false             # the game waits for this page


static func open(ui, k) -> void:
	var p = new()
	up = p
	p._build(ui, k)
	await p.closed
	up = null


## Away with the page.
static func shut() -> void:
	if up and is_instance_valid(up._node):
		up._close()


func _build(ui, k) -> void:
	_ui = ui
	_k = k
	var foot_h := 34.0
	if ui.touch != null:
		_big = THUMB
		foot_h = THUMB_BTN.y
		_h = H + foot_h - 34.0
	_node = CER._full(ui.layers.host, true)
	_sheet = Control.new()
	_sheet.scale = Vector2.ONE * _big
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node.add_child(_sheet)
	_sheet.size = Vector2(W, _h)
	MvBox.make(_sheet, "paper", Rect2(0, 0, W, _h))
	_handle = U.drawer(_sheet, Rect2(PAD, 18, W - PAD * 2.0, 100), _draw_handle)
	U.drawer(_sheet, Rect2(0, 0, W, _h), func(ci):
		D_.pen(ci, Vector2(TEXT_X - 14, TOP + 2), Vector2(TEXT_X - 14, TOP + CELL * 2.0 + GAP), 1.0, T.a(T.INK2, 0.45), 30.0)
		D_.paint(ci, "tape_ochre", Rect2(W * 0.5 - 38, -13, 76, 26), Color(1, 1, 1, 0.94), -0.04))
	for i in k.ids.size():
		var c := Control.new()
		c.position = Vector2(PAD + (i % COLS) * (CELL + GAP), TOP + (i / COLS) * (CELL + GAP))
		c.size = Vector2(CELL, CELL)
		c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_sheet.add_child(c)
		var d := U.drawer(c, Rect2(0, 0, CELL, CELL), func(ci): _draw_cell(ci, i))
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.mouse_entered.connect(func(): _go(i))
		c.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: _turn(i))
		_cells.append(d)
	var tw := W - TEXT_X - PAD
	_name = U.label(_sheet, "", "body", 21, T.INK, 400, 0.06, false, 1.3)
	_name.position = Vector2(TEXT_X, TOP - 4)
	_name.size = Vector2(tw, 28)
	_does = U.label(_sheet, "", "body", 14, T.INK2, 400, 0.02, false, 1.5)
	U.wrap(_does, TextServer.AUTOWRAP_WORD_SMART)
	_does.position = Vector2(TEXT_X, TOP + 28)
	_does.size = Vector2(tw, 90)
	_how = U.label(_sheet, "", "body", 12.5, T.BRASS3, 400, 0.02, false, 1.45)
	U.wrap(_how, TextServer.AUTOWRAP_WORD_SMART)
	_how.position = Vector2(TEXT_X, TOP + 120)
	_how.size = Vector2(tw, 44)
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override("separation", 14)
	foot.position = Vector2(PAD, _h - foot_h - 16.0)
	foot.size = Vector2(W - PAD * 2.0, foot_h)
	_sheet.add_child(foot)
	_say = U.label(foot, "", "body", 13, T.INK2, 400, 0.03, false, 1.3)
	_say.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint = HBoxContainer.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(_hint)
	_tie = _button(foot, "knots.page.tie", func(): _turn(_sel))
	_button(foot, "knots.page.back", _close)
	for i in k.ids.size():
		if k.has(k.ids[i]):
			_sel = i
			break
	_modal = {"node": _node, "update": _update, "relabel": _hints}
	ui.push_modal(_modal)
	_holds = G.mode == "play"
	if _holds:
		ui.enter_menu_mode()
	elif DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hints()
	_show()
	CER.sfx("ui_open", 0.6)


func _button(foot: Control, key: String, call: Callable):
	var b = U.button(foot, G.t(key), "", false, key.ends_with("tie"), 14)
	b.custom_minimum_size = b.size
	if _ui.touch != null:
		U.thumb(b, THUMB_BTN)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if key.ends_with("tie") and _ui.touch == null:
		U.drawer(b, Rect2(Vector2.ZERO, b.size), func(ci): D_.swash(ci, Rect2(0, 2, ci.size.x, ci.size.y - 4), T.a(OCHRE, 0.5), 3)).show_behind_parent = true
	b.picked.connect(call)
	b.hovered.connect(func(): b.set_sel(true))
	b.mouse_exited.connect(func(): b.set_sel(false))
	return b


## The broom's handle lies across the sheet, a loop of string for every knot it can carry.
func _draw_handle(ci: CanvasItem) -> void:
	var w := W - PAD * 2.0
	var y := 20.0
	# a wash of umber, the grain and the edges of the wood gone over with the pen
	D_.swash(ci, Rect2(-4, y - 8.5, w - 26.0, 17), Color("#a97648"), 1)
	D_.swash(ci, Rect2(4, y + 0.5, w - 46.0, 7), T.a(Color("#5f3a24"), 0.5), 3)
	D_.pen(ci, Vector2(-2, y - 6.5), Vector2(w - 30, y - 5.5), 1.2, T.INK2, 14.0, 0.9)
	D_.pen(ci, Vector2(-1, y + 7.0), Vector2(w - 30, y + 6.5), 1.6, T.INK, 14.0, 0.9)
	D_.pen(ci, Vector2(-2, y - 6.0), Vector2(-1, y + 6.5), 1.3, T.INK2, 3.0)
	for i in 7:
		var gx := 30.0 + i * 88.0 + 17.0 * (i % 3)
		D_.pen(ci, Vector2(gx, y - 3.0 + i % 4 * 1.6), Vector2(gx + 40.0 + 9.0 * (i % 2), y - 2.6 + i % 4 * 1.6), 0.8, T.a(T.INK, 0.5), 12.0)
	for i in 13:                                         # the twigs begin at the right end
		var a := Vector2(w - 38.0 + i % 4, y - 6.0 + i)
		D_.pen(ci, a, a + Vector2(46.0 + 5.0 * (i % 3), (i - 6) * 3.1), 2.2, Color("#c08a44") if i % 3 else Color("#7d5230"), 16.0, 1.2)
	for i in 3:
		D_.pen(ci, Vector2(w - 40.0 + i * 4.5, y - 9.0), Vector2(w - 38.5 + i * 4.5, y + 9.5), 2.4, T.WINE2, 2.0)
	var on: Array = _k.tied()
	for i in 3:
		var at := Vector2(w * (0.18 + 0.26 * i), y)
		var open: bool = i < _k.loops()
		var string := Color("#e6cd92") if open else T.a(T.INK3, 0.35)
		for q in [-3.5, 3.5]:
			if open:
				D_.pen(ci, at + Vector2(q, -9), at + Vector2(q + 1.6, 9), 4.4, T.INK2, 2.0)
			D_.pen(ci, at + Vector2(q, -8), at + Vector2(q + 1.6, 8), 2.8, string, 1.0)
		if i < on.size():
			var j := 1.0 if i < on.size() - 1 else 1.0 - 0.25 * _pull
			D_.pen(ci, at + Vector2(0.5, 8), at + Vector2(0, 26), 3.4, T.INK2, 0.0)
			D_.pen(ci, at + Vector2(0.5, 8), at + Vector2(0, 26), 2.0, string, 0.0)
			Cords.draw(ci, on[i], at + Vector2(0, 50), 25.0 * (2.0 - j), _k.tint(on[i]))
		elif open:
			D_.arc(ci, at + Vector2(0.5, 22), 13.0, -PI * 0.5, PI * 1.5, 3.6, T.INK2, false)
			D_.arc(ci, at + Vector2(0.5, 22), 13.0, -PI * 0.5, PI * 1.5, 2.1, string, false)


func _draw_cell(ci: CanvasItem, i: int) -> void:
	var id: String = _k.ids[i]
	var mine: bool = _k.has(id)
	var worn: bool = _k.on(id)
	var c := Vector2(CELL, CELL) * 0.5
	D_.dab(ci, c, CELL * 1.02, T.a(OCHRE, 0.55 if worn else (0.32 if i == _sel else (0.14 if mine else 0.06))), i, i * 1.7)
	if i == _sel:
		D_.loop(ci, c, Vector2(37, 36), 1.6, T.WINE, -2.1 + i * 0.5)
	if mine:
		Cords.draw(ci, id, Vector2(CELL, CELL) * 0.5, 27.0, _k.tint(id))
	else:
		Cords.ghost(ci, id, Vector2(CELL, CELL) * 0.5, 24.0, T.a(T.INK3, 0.42))
	if worn:
		U.star(ci, Vector2(CELL - 8, 9), 13, T.BRASS3, 0.15)


func _go(i: int) -> void:
	if i == _sel or i < 0 or i >= _cells.size():
		return
	_sel = i
	CER.sfx("ui_move", 0.4)
	_show()


## On with it, or off again.
func _turn(i: int) -> void:
	_sel = i
	var id: String = _k.ids[i]
	if not _k.has(id):
		CER.sfx("ui_error", 0.4)
	elif _k.on(id):
		_k.untie(id)
		CER.sfx("cloth_rustle", 0.6)
	elif _k.tie(id):
		_pull = 1.0
		CER.sfx("ui_select", 0.6)
		CER.sfx("cloth_rustle", 0.5)
	else:
		CER.sfx("ui_error", 0.5)
	_show()


func _show() -> void:
	var id: String = _k.ids[_sel]
	var mine: bool = _k.has(id)
	var inp = _ui.input
	_name.text = G.t("knots.%s.name" % id) if mine else G.t("knots.page.unknown")
	_does.text = G.t("knots.%s.does" % id) if mine else G.t("knots.%s.where" % id)
	_how.text = (G.t("knots.%s.how" % id, {"thread": inp.key_label("thread")})) if mine else G.t("knots.page.where")
	_handle.queue_redraw()
	for c in _cells:
		c.queue_redraw()
	var n: int = _k.loops()
	var full: bool = mine and not _k.on(id) and _k.tied().size() >= n
	_say.text = G.t("knots.page.full") if full else G.t("knots.page.count", {"n": _k.owned(), "of": _k.ids.size(), "used": _k.tied().size(), "loops": n})
	_tie.set_text(G.t("knots.page.untie" if _k.on(id) else "knots.page.tie"))
	_tie.modulate.a = 1.0 if mine and not full else 0.35


func _hints() -> void:
	if _ui.touch != null:
		return
	var inp = _ui.input
	CER.fill_hint(_hint, "knots.page.hint", {"move": "←→", "ok": inp.key_label("interact"), "back": inp.code_label("Escape")}, 12.5, T.INK2, 0.04, true, 3.0)
	_hint.alignment = BoxContainer.ALIGNMENT_END


func _close() -> void:
	if _done:
		return
	_done = true
	CER.sfx("ui_close", 0.6)
	_ui.pop_modal(_modal)
	if _holds:
		_ui.leave_menu_mode()
	_node.queue_free()
	closed.emit()


func _update(dt: float) -> void:
	_t += dt
	var k := clampf(_t / 0.24, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	_sheet.modulate.a = k
	_sheet.position = Vector2((_node.size.x - W * _big) * 0.5, _node.size.y - _h * _big - 26.0 + 14.0 * (1.0 - k)).round()
	if _pull > 0.0:
		_pull = maxf(0.0, _pull - dt * 4.0)
		_handle.queue_redraw()
	var inp = _ui.input
	if inp.cancel():
		inp.eat()
		_close()
		return
	if inp.L:
		_go(_sel - 1)
	if inp.R:
		_go(_sel + 1)
	if inp.U:
		_go(_sel - COLS)
	if inp.D:
		_go(_sel + COLS)
	if inp.confirm(true):
		_turn(_sel)
	inp.eat()
