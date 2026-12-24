extends Control
## What the camp in front of her is about, one line under the compass: a brass diamond, a few words (烧掉纸巢), a diamond
## for every part of it that fills when it is done, or a thin bar while she holds a ring or works a lock. Reads
## combat.goals.line(); comes within the camp's own ground, goes with the fight. Draws only when something changed.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const HK = preload("res://ui/screens/hud/hk.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")

const W := 360.0
const TOP := 62.0              # under the compass and its caret
const FS := 16
const SHADE := Color(8 / 255.0, 12 / 255.0, 26 / 255.0, 0.50)

var ui
var box: Control
var text := ""
var have := 0
var need := 0
var bar := -1.0
var tint := T.BRASS2
var on_k := 0.0
var pop := 1.0
var _font: Font


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MvFonts.display(700, 0.0, FS)
	box = U.drawer(self, Rect2(0, TOP, W, 40), _draw_line)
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
			tint = d.color
			box.queue_redraw()
	if pop < 1.0:
		pop = minf(1.0, pop + rdt * 2.6)
		box.queue_redraw()
	var a := HK.tw(on_k, 1.0 if on else 0.0, 0.35, rdt)
	if a != on_k:
		on_k = a
		box.visible = a > 0.0
		box.modulate.a = HK.ease(a)
	if box.visible:
		box.position = Vector2(roundf((size.x - W) * 0.5), TOP - 6.0 * (1.0 - HK.ease(a)))


func _draw_line(ci: CanvasItem) -> void:
	if text == "" or _font == null:
		return
	var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
	var pips := need if bar < 0.0 and need > 1 else 0
	var wide := 22.0 + tw + (10.0 + 15.0 * pips if pips > 0 else 0.0)
	var x := (W - wide) * 0.5
	U.hgrad(ci, Rect2(x - 46, 0, 46, 26), T.a(SHADE, 0.0), SHADE)
	ci.draw_rect(Rect2(x, 0, wide, 26), SHADE)
	U.hgrad(ci, Rect2(x + wide, 0, 46, 26), SHADE, T.a(SHADE, 0.0))
	U.diamond(ci, Vector2(x + 7, 13), 6.0, tint, tint.darkened(0.25), T.a(T.STAR, 0.85))
	HK.halo_string(ci, _font, Vector2(x + 22, 19), text, FS, T.STAR)
	for i in pips:
		var c := Vector2(x + 22 + tw + 17 + 15.0 * i, 13.5)
		var fresh := i == have - 1 and pop < 1.0
		if i < have:
			if fresh:
				HK.glow_disc(ci, c, 3.0, 12.0 * (1.0 - pop), T.a(tint, 0.8 * (1.0 - pop)))
			U.diamond(ci, c, 5.4 + (3.0 * (1.0 - pop) if fresh else 0.0), tint.lightened(0.25), tint, T.a(T.STAR, 0.9))
		else:
			U.diamond(ci, c, 4.6, T.a(T.NIGHT0, 0.75), T.a(T.NIGHT0, 0.75), T.a(T.BRASS2, 0.75))
	if bar >= 0.0:
		var r := Rect2(W * 0.5 - 74, 30, 148, 4)
		ci.draw_rect(r.grow(1.0), T.a(T.NIGHT0, 0.75))
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x * bar, r.size.y)), tint)
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x * bar, 1.3)), T.a(T.STAR, 0.55))
