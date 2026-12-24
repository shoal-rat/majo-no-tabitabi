extends Control
## The monthly paper of the 魔法统合协会 (web src/ui/newspaper.js @079f11a; episode three's last scene, systems/story/
## flowers_beats.gd): one printed sheet over the paused world. Masthead, issue line, the month's passers with their own
## short notes (story.paper.others); Saya's entry (story.paper.saya.*) comes last and is marked. Built on demand by
## ui.show_newspaper(), which resolves when the reader puts it down (Enter / Space / E / Esc or a click after 0.8 s).
##   await ui.show_newspaper()      · is_open · shown (times shown, tests)
## Sizes are the web's `u` units (the canvas is stretched from 1280×720).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")

const W := 640.0
const PAD := Vector4(40, 30, 40, 26)   # l t r b
const INK := Color("#2a2419")
const INK_SOFT := Color("#4d4330")
const INK_FROM := Color("#5d5240")
const RULE := Color("#4a3f2c")
const RULE_THIN := Color("#6a5c44")
const DASH := Color(74 / 255.0, 63 / 255.0, 44 / 255.0, 0.35)
const MARK := Color(196 / 255.0, 160 / 255.0, 80 / 255.0, 0.22)
const MARK_EDGE := Color("#a8803a")
const TILT := -1.2   # degrees

signal closed

var ui
var is_open := false
var shown := 0
var _m: Control
var _sheet: Control
var _shadow: Control
var _body: VBoxContainer
var _age := 0.0
var _done := false
var _modal := {}
var _rise := 10.0   # the sheet settles from 10u lower (web translateY(10u) → 0 over .8 s)


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Show the paper; returns when it is put down. A second call while it is open waits for the same close.
func show_paper() -> void:
	if is_open:
		await closed
		return
	is_open = true
	shown += 1
	_age = 0.0
	_done = false
	ui.enter_menu_mode()
	_build()
	_sfx("ui_page")
	_modal = {"node": _m, "update": _update}
	ui.push_modal(_modal)
	await closed


func _update(rdt: float) -> void:
	_age += rdt
	var inp = ui.input
	if _age > 0.8 and (inp.confirm() or inp.cancel()):
		_finish()
	inp.eat()


func _finish() -> void:
	if _done:
		return
	_done = true
	ui.pop_modal(_modal)
	_sfx("ui_select")
	var m := _m
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := m.create_tween()
	tw.tween_property(m, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func():
		m.queue_free()
		ui.leave_menu_mode()
		is_open = false
		closed.emit())


# ---- the sheet -------------------------------------------------------------------------------------------------------

func _build() -> void:
	_m = Control.new()
	_m.name = "paper"
	_m.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_m)
	_m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_m.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and _age > 0.8:
			_finish())
	var shade := ColorRect.new()
	shade.color = Color(8 / 255.0, 10 / 255.0, 18 / 255.0, 0.55)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# box-shadow 0 18u 48u rgba(0,0,0,.55): soft rings under the sheet (the sheet clips its own text, so not on it)
	_shadow = U.drawer(_m, Rect2(0, 0, W, 400), func(ci):
		for i in 12:
			var k := float(i + 1) / 12.0
			ci.draw_rect(Rect2(Vector2.ZERO, ci.size).grow(48.0 * (1.0 - k) - 12.0), Color(0, 0, 0, 0.55 * k * k / 6.0)))
	_shadow.rotation = deg_to_rad(TILT)
	_sheet = U.drawer(_m, Rect2(0, 0, W, 400), _paint_sheet)
	_sheet.clip_contents = true
	_sheet.rotation = deg_to_rad(TILT)
	_body = VBoxContainer.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_theme_constant_override("separation", 0)
	_body.position = Vector2(PAD.x, PAD.y)
	_body.custom_minimum_size = Vector2(W - PAD.x - PAD.z, 0)
	_sheet.add_child(_body)
	var iw := W - PAD.x - PAD.z
	# masthead over a double rule
	_line(_body, G.t("story.paper.masthead"), "display", 40, INK, 700, 0.32, 1.15, iw, true)
	_gap(_body, 8)
	var double := U.drawer(_body, Rect2(0, 0, iw, 4), func(ci):
		_rule(ci, 0.5, iw, RULE)
		_rule(ci, 3.5, iw, RULE))
	double.custom_minimum_size = Vector2(iw, 4)
	# the issue line, a thin rule under it
	_line(_body, G.t("story.paper.issue"), "body", 12.5, INK_SOFT, 400, 0.1, 1.8, iw, true)
	var thin := U.drawer(_body, Rect2(0, 0, iw, 1), func(ci): _rule(ci, 0.5, iw, RULE_THIN))
	thin.custom_minimum_size = Vector2(iw, 1)
	_gap(_body, 16)
	_line(_body, G.t("story.paper.section"), "display", 18, INK, 700, 0.24, 1.4, iw, false)
	_gap(_body, 12)
	var others = G.raw("story.paper.others")
	for e in (others if others is Array else []):
		if e is Dictionary:
			_entry(str(e.get("name", "")), str(e.get("from", "")), str(e.get("note", "")), false, iw)
	if G.raw("story.paper.saya.name") != null:
		_entry(G.t("story.paper.saya.name"), G.t("story.paper.saya.from"), G.t("story.paper.saya.note"), true, iw)
	_gap(_body, 14)
	var go := U.hint_line(null, "story.paper.close", {"key": ui.input.code_label("Enter")}, 12.5, INK_FROM, true, true, 0.12)
	go.alignment = BoxContainer.ALIGNMENT_CENTER
	_body.add_child(go)
	_m.modulate.a = 0.0
	_place.call_deferred()
	var tw := _m.create_tween().set_parallel(true)
	tw.tween_property(_m, "modulate:a", 1.0, 0.6)
	tw.tween_method(func(y): _rise = y; _place(), 10.0, 0.0, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Size the sheet to its text (at most 86% of the screen's height) and centre it, tilted, `_rise` units low.
func _place() -> void:
	if _sheet == null or not is_instance_valid(_sheet):
		return
	var h := minf(_body.get_combined_minimum_size().y + PAD.y + PAD.w, _m.size.y * 0.86)
	_sheet.size = Vector2(W, h)
	_sheet.pivot_offset = _sheet.size * 0.5
	_sheet.position = ((_m.size - _sheet.size) * 0.5).round() + Vector2(0, _rise)
	_shadow.size = _sheet.size
	_shadow.pivot_offset = _sheet.pivot_offset
	_shadow.position = _sheet.position + Vector2(0, 18)
	_shadow.queue_redraw()


func _paint_sheet(ci: Control) -> void:
	var r := Rect2(Vector2.ZERO, ci.size)
	U.vgrad(ci, r, Color("#f3ead6"), Color("#e9dcc0"))
	# inset 0 0 60u rgba(120,96,60,.18): the paper's edges a little browner
	var edge := Color(120 / 255.0, 96 / 255.0, 60 / 255.0, 0.18)
	for i in 6:
		var k := float(i) / 6.0
		var c := Color(edge.r, edge.g, edge.b, edge.a * (1.0 - k) * 0.35)
		ci.draw_rect(r.grow(-k * 30.0), c, false, 5.0)


func _line(parent: Control, text: String, role: String, size: float, col: Color, weight: int, spacing: float, lh: float,
		w: float, center: bool) -> Label:
	var l := U.label(parent, text, role, size, col, weight, spacing, false, lh)
	U.wrap(l, TextServer.AUTOWRAP_WORD_SMART)
	l.custom_minimum_size = Vector2(w, 0)
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A printed rule. The sheet lies askew: without soft edges a line this thin breaks into dashes.
func _rule(ci: Control, y: float, w: float, col: Color) -> void:
	ci.draw_line(Vector2(0, y), Vector2(w, y), col, 1.0, true)


func _gap(parent: Control, h: float) -> void:
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.custom_minimum_size = Vector2(1, h)
	parent.add_child(g)


## One passer: the name and where from on a line, the note under it in quotes; Saya's (mark) on a gold wash with a
## gold edge, the others over a dashed rule.
func _entry(name_s: String, from_s: String, note: String, mark: bool, iw: float) -> void:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(box)
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 3)
	box.add_child(inner)
	var w := iw   # the mark's wash starts 15u left of the column: margin-left -15u, a 3u edge, padding-left 12u
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 10)
	inner.add_child(head)
	var nm := U.label(head, name_s, "display", 17, INK, 700, 0.1, false, 1.4)
	nm.size_flags_vertical = Control.SIZE_SHRINK_END
	var fr := U.label(head, from_s, "body", 12.5, INK_FROM, 400, 0.0, false, 1.4)
	fr.size_flags_vertical = Control.SIZE_SHRINK_END
	# text-indent 2em: two ideographic spaces
	_line(inner, "　　“" + note + "”", "body", 14, INK, 400, 0.0, 1.75, w, false)
	inner.position = Vector2(0, 9)
	inner.custom_minimum_size = Vector2(w, 0)
	var fit := func():
		var h := inner.get_combined_minimum_size().y + 19.0
		box.custom_minimum_size = Vector2(iw, h)
		box.queue_redraw()
	inner.minimum_size_changed.connect(fit)
	fit.call()
	var paint := U.drawer(box, Rect2(), func(ci):
		var h := box.size.y
		if mark:
			U.hgrad(ci, Rect2(-15, 0, iw + 15, h), MARK, Color(MARK.r, MARK.g, MARK.b, 0.0))
			ci.draw_rect(Rect2(-15, 0, 3, h), MARK_EDGE)
		else:
			ci.draw_dashed_line(Vector2(0, h - 0.5), Vector2(iw, h - 0.5), DASH, 1.0, 3.0, true, true))
	paint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.move_child(paint, 0)
	box.resized.connect(paint.queue_redraw)


func _sfx(name_s: String) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name_s, {"vol": 0.6})
