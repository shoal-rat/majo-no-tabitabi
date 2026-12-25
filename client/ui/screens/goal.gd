extends Control
## What the camp in front of her is about, a strip of paper under the compass: a dab of its colour, a few words (烧掉纸巢),
## a ring for every part of it that is painted in when it is done, or a brush stroke along a pencil line while she holds a ring or works a lock. Reads
## combat.goals.line(); comes within the camp's own ground, goes with the fight. Draws only when something changed.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const HK = preload("res://ui/screens/hud/hk.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")

const W := 360.0
const TOP := 62.0              # under the compass and its caret
const FS := 16

var ui
var box: Control
var strip: Control
var line: Control
var text := ""
var have := 0
var need := 0
var bar := -1.0
var tint := T.BRASS
var on_k := 0.0
var pop := 1.0
var _font: Font


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MvFonts.display(700, 0.0, FS)
	box = Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.position = Vector2(0, TOP)
	box.size = Vector2(W, 46)
	add_child(box)
	strip = MvBox.make(box, "strip", Rect2(0, 0, W, 29))
	line = U.drawer(box, Rect2(0, 0, W, 46), _draw_line)
	box.visible = false


func update(rdt: float) -> void:
	var C = G.sys("combat")
	var d: Dictionary = C.goals.line() if C != null and C.get("goals") != null and G.mode == "play" and not ui.get("talking") else {}
	var on := not d.is_empty()
	if on:
		var k := snappedf(float(d.k), 0.004)
		if d.text != text or int(d.have) != have or int(d.need) != need or k != bar:
			if d.text == text and int(d.have) > have:
				pop = 0.0
			text = d.text
			have = int(d.have)
			need = int(d.need)
			bar = k
			tint = HK.on_paper(d.color)
			_lay()
	if pop < 1.0:
		pop = minf(1.0, pop + rdt * 2.6)
		line.queue_redraw()
	var a := HK.tw(on_k, 1.0 if on else 0.0, 0.35, rdt)
	if a != on_k:
		on_k = a
		box.visible = a > 0.0
		box.modulate.a = HK.ease(a)
	if box.visible:
		box.position = Vector2(roundf((size.x - W) * 0.5), TOP - 6.0 * (1.0 - HK.ease(a)))


func _pips() -> int:
	return need if bar < 0.0 and need > 1 else 0


func _wide() -> float:
	return 22.0 + _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x + (10.0 + 17.0 * _pips() if _pips() > 0 else 0.0)


func _lay() -> void:
	var wide := _wide() + 44.0
	if bar >= 0.0:
		wide = maxf(wide, 188.0)
	strip.size = Vector2(wide, 43.0 if bar >= 0.0 else 29.0)
	strip.position.x = roundf((W - wide) * 0.5)
	line.queue_redraw()


func _draw_line(ci: CanvasItem) -> void:
	if text == "" or _font == null:
		return
	var wide := _wide()
	var x := (W - wide) * 0.5
	D_.dab(ci, Vector2(x + 7, 14.5), 15.0, tint)
	D_.dab(ci, Vector2(x + 7, 14.5), 14.0, tint, 1)
	ci.draw_string(_font, Vector2(x + 22, 20.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, T.INK)
	for i in _pips():
		var c := Vector2(x + wide - 17.0 * (_pips() - i) + 9.0, 14.5)
		if i < have:
			# the last one done: the wash runs out from its ring
			var grow := 1.0 - pop if i == have - 1 else 0.0
			if grow > 0.0:
				D_.dab(ci, c, 14.0 + 22.0 * (1.0 - grow), T.a(tint, 0.7 * grow), 1)
			D_.dab(ci, c, 13.0 + 5.0 * grow, tint)
			D_.dab(ci, c, 13.0 + 5.0 * grow, tint, 2)
		D_.arc(ci, c, 5.6, 0.5 + i, 0.5 + i + TAU, 1.1, T.INK2, false)
	if bar >= 0.0:
		var r := Rect2(W * 0.5 - 74, 28, 148, 8)
		D_.pen(ci, Vector2(r.position.x, r.end.y - 3.5), Vector2(r.end.x, r.end.y - 3.5), 1.1, T.a(T.INK3, 0.85), 8.0)
		HK.brush(ci, r, bar, tint, 1)
		HK.brush(ci, r, bar, T.a(tint, 0.6), 0)
