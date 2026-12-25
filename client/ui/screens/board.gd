extends Control
## The thinking board 「思路」 (EXPANSION §3 K3; docs/systems/story.md §kit K3): a journal page over the paused world.
## Left, the board's question and its slots (a placed card in ink, an empty one as a dotted gap with its hint); right,
## her clue cards. ←/→ pick a card, ↑/↓ a slot, Enter / E sets the card there, Esc closes; a click on a card then a
## slot does the same. A right card stays (gold edge); a wrong one goes back with the doubt line under the board. In a
## deduce step the slot hints show from `hint_after` misses and, widened, the right card for the picked slot is marked.
## Built on demand by kit.board (systems/story/kit/board.gd) under the ui's host layer.
##   await show_board(board, B) · is_open · cur_slot · cur_card · line (the doubt / done line shown)
## Text: story.board.<b>.title · .<slot> · .<slot>.hint · .end · story.clue.<card>.title · story.kit.board.keys {…}.

const U = preload("res://ui/widgets/mv_ui.gd")

const W := 860.0
const H := 500.0
const INK := Color("#2a2419")
const INK_SOFT := Color("#5d5240")
const GOLD := Color("#a8803a")
const WRONG := Color(150 / 255.0, 60 / 255.0, 48 / 255.0)
const CARD := Color("#fbf5e6")
const CARD_ON := Color("#fff3c4")

signal closed

var ui
var B
var board := ""
var is_open := false
var cur_slot := 0
var cur_card := 0
var line := ""
var _m: Control
var _sheet: Control
var _slots_box: VBoxContainer
var _cards_box: VBoxContainer
var _line_l: Label
var _modal := {}
var _done := false
var _age := 0.0
var _slots: Array = []
var _cards: Array = []
var _tw: Tween
var _flash := {}      # slot id -> seconds of the wrong-card red


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_board(b: String, owner_b) -> void:
	if is_open:
		await closed
		return
	board = b
	B = owner_b
	is_open = true
	_done = false
	_age = 0.0
	line = ""
	cur_slot = 0
	cur_card = 0
	var d = B.def(board)
	_slots = (d.get("slots", []) as Array).filter(func(s): return s is Dictionary) if d else []
	_cards = B.cards()
	_first_empty()
	ui.enter_menu_mode()
	_build()
	_modal = {"node": _m, "update": _update}
	ui.push_modal(_modal)
	await closed


func _first_empty() -> void:
	var pl: Dictionary = B.placed(board)
	for i in _slots.size():
		if not pl.has(str(_slots[i].get("id", ""))):
			cur_slot = i
			return


func _update(rdt: float) -> void:
	_age += rdt
	for k in _flash.keys():
		_flash[k] = float(_flash[k]) - rdt
		if float(_flash[k]) <= 0.0:
			_flash.erase(k)
			_refresh()
	var inp = ui.input
	if _age > 0.3:
		if inp.cancel():
			_finish()
		elif inp.U:
			cur_slot = (cur_slot - 1 + maxi(1, _slots.size())) % maxi(1, _slots.size())
			_refresh()
		elif inp.D:
			cur_slot = (cur_slot + 1) % maxi(1, _slots.size())
			_refresh()
		elif inp.L:
			cur_card = (cur_card - 1 + maxi(1, _cards.size())) % maxi(1, _cards.size())
			_refresh()
		elif inp.R:
			cur_card = (cur_card + 1) % maxi(1, _cards.size())
			_refresh()
		elif inp.confirm():
			if B.solved(board):
				_finish()
			else:
				put()
	inp.eat()


## Set the picked card under the picked slot (the keys' Enter, a click, tests).
func put() -> bool:
	if _slots.is_empty() or _cards.is_empty():
		return false
	var sid := str(_slots[cur_slot].get("id", ""))
	var card := str(_cards[cur_card])
	var ok: bool = B.place(board, sid, card)
	if ok:
		line = ""
		_sfx("ui_select")
		if B.solved(board):
			var end_k := "story.board.%s.end" % board
			line = G.t(end_k) if G.raw(end_k) != null else ""
		else:
			_first_empty()
	else:
		_flash[sid] = 0.6
		_sfx("ui_back")
		var dl: String = B.doubt(board, sid)
		var L = S().dialogue.lines(dl) if dl != "" and S() and S().dialogue else null
		line = S().dialogue.fill(str(L[0].get("text", "")), {}) if L is Array and L.size() and L[0] is Dictionary \
			else G.t("story.kit.board.doubt")
	_refresh()
	return ok


func S():
	return G.sys("story")


func _finish() -> void:
	if _done:
		return
	_done = true
	ui.pop_modal(_modal)
	_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tw = _m.create_tween()
	_tw.tween_property(_m, "modulate:a", 0.0, 0.35)
	_tw.tween_callback(_closed)


func _closed() -> void:
	if not is_open:
		return
	if is_instance_valid(_m):
		_m.queue_free()
	_m = null
	ui.leave_menu_mode()
	is_open = false
	closed.emit()


## Put the page away at once (a journey starting or loading under it): no fade, the world back, waiters let go.
func drop() -> void:
	if not is_open:
		return
	if _tw and _tw.is_valid():
		_tw.kill()
	if not _done:
		_done = true
		ui.pop_modal(_modal)
	_closed()


# ---- the page -------------------------------------------------------------------------------------------------------

func _build() -> void:
	_m = Control.new()
	_m.name = "thinking_board"
	_m.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_m)
	_m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(8 / 255.0, 10 / 255.0, 18 / 255.0, 0.6)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet = U.drawer(_m, Rect2(0, 0, W, H), func(ci):
		var r := Rect2(Vector2.ZERO, ci.size)
		ci.draw_rect(r.grow(6.0), Color(0, 0, 0, 0.2))
		U.vgrad(ci, r, Color("#f3ead6"), Color("#e9dcc0"))
		ci.draw_line(Vector2(W * 0.58, 28), Vector2(W * 0.58, H - 28), Color(INK_SOFT, 0.35), 1.0))
	var title := U.label(_sheet, G.t("story.board.%s.title" % board), "display", 22, INK, 700, 0.12, false, 1.4)
	title.position = Vector2(32, 22)
	title.custom_minimum_size = Vector2(W * 0.58 - 48, 0)
	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 10)
	_slots_box.position = Vector2(32, 70)
	_slots_box.custom_minimum_size = Vector2(W * 0.58 - 56, 0)
	_sheet.add_child(_slots_box)
	_cards_box = VBoxContainer.new()
	_cards_box.add_theme_constant_override("separation", 8)
	_cards_box.position = Vector2(W * 0.58 + 22, 70)
	_cards_box.custom_minimum_size = Vector2(W * 0.42 - 50, 0)
	_sheet.add_child(_cards_box)
	var ch := U.label(_sheet, G.t("story.kit.board.cards"), "body", 13, INK_SOFT, 700, 0.2, false, 1.4)
	ch.position = Vector2(W * 0.58 + 22, 34)
	_line_l = U.label(_sheet, "", "body", 15, WRONG, 400, 0.0, false, 1.5)
	_line_l.position = Vector2(32, H - 82)
	_line_l.custom_minimum_size = Vector2(W - 64, 0)
	_line_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var keys := U.hint_line(null, "android.board" if ui.touch != null else "story.kit.board.keys", {"pick": ["←", "→"], "slot": ["↑", "↓"],
		"put": ui.input.code_label("Enter"), "close": ui.input.code_label("Escape")}, 12.5, INK_SOFT, true, true, 0.1)
	keys.position = Vector2(32, H - 40)
	_sheet.add_child(keys)
	if ui.touch != null:
		var back := U.button(_sheet, G.t("ui.title.back"), "resume")
		back.position = Vector2(W - back.size.x - 32, H - back.size.y - 12)
		back.picked.connect(_finish)
	_refresh()
	_m.modulate.a = 0.0
	_place.call_deferred()
	var tw := _m.create_tween()
	tw.tween_property(_m, "modulate:a", 1.0, 0.35)


func _place() -> void:
	if _m and _sheet and is_instance_valid(_sheet):
		_sheet.position = ((_m.size - _sheet.size) * 0.5).round()


## Rebuild the two columns (on a key or a placement only; a board has a handful of rows).
func _refresh() -> void:
	if _slots_box == null:
		return
	for c in _slots_box.get_children():
		c.queue_free()
	for c in _cards_box.get_children():
		c.queue_free()
	var pl: Dictionary = B.placed(board)
	for i in _slots.size():
		var s: Dictionary = _slots[i]
		var sid := str(s.get("id", ""))
		var row := _box(_slots_box, i == cur_slot, sid in _flash)
		var q := U.label(row, G.t("story.board.%s.%s" % [board, sid]), "body", 15, INK, 700, 0.0, false, 1.4)
		q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		q.custom_minimum_size = Vector2(W * 0.58 - 80, 0)
		var got := str(pl.get(sid, ""))
		var txt := G.t("story.clue.%s.title" % got) if got != "" else _hint(sid)
		var a := U.label(row, txt, "body", 13.5, GOLD if got != "" else INK_SOFT, 400, 0.0, false, 1.4)
		a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		a.custom_minimum_size = Vector2(W * 0.58 - 80, 0)
		row.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed:
				cur_slot = i
				if not B.solved(board):
					put())
	for j in _cards.size():
		var c := str(_cards[j])
		var used := pl.values().has(c)
		var row := _box(_cards_box, j == cur_card, false)
		var mark := "✦ " if _marked(c) else ""
		U.label(row, mark + G.t("story.clue.%s.title" % c), "body", 14, GOLD if mark != "" else (INK_SOFT if used else INK),
			700 if j == cur_card else 400, 0.0, false, 1.4)
		row.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed:
				cur_card = j
				_refresh())
	_line_l.text = line
	_line_l.add_theme_color_override("font_color", GOLD if B.solved(board) else WRONG)


## The deduce step's fail-forward: the slot hints from `hint_after` misses, the right card marked once widened.
func _step_v():
	var v = B.get("_v")
	return v if v is Dictionary and B.get("_st") is Dictionary and str(B._st.get("board", "")) == board else null


func _hint(sid: String) -> String:
	var v = _step_v()
	var k := "story.board.%s.%s.hint" % [board, sid]
	if v == null or not v.get("hinted") or G.raw(k) == null:
		return "……"
	return "……" + G.t(k)


func _marked(card: String) -> bool:
	var v = _step_v()
	return v != null and v.get("wide") and _slots.size() > cur_slot and str(_slots[cur_slot].get("card", "")) == card


func _box(parent: Control, on: bool, wrong: bool) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD_ON if on else CARD
	sb.border_color = WRONG if wrong else (GOLD if on else Color(INK_SOFT, 0.3))
	sb.set_border_width_all(2 if on or wrong else 1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(v)
	pc.gui_input.connect(func(e): v.gui_input.emit(e))
	return v


func _sfx(name_s: String) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name_s, {"vol": 0.6})
