extends Control
## HUD compass (web hud.js .hud-compass): a ribbon banner with swallowtail ends (the ribbon ornament as a 12u / 46u
## nine-slice, 476×40u), the bearing strip sliding behind a 400u window that fades out over its outer tenths, serif
## cardinals (north in rose), stars every 45°, ticks every 15°, a brass star needle on top and a small brass caret
## below; markers as glass coins in their kind's colour (half alpha when pinned to the edge, beyond ±78°).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")
const HK = preload("res://ui/screens/hud/hk.gd")

const W := 476.0
const H := 40.0
const WIN_X := 38.0        # .win: left −8u of the 46u border → 38u; 400u wide, full height
const WIN_W := 400.0
const PPD := 2.4           # design px per degree
const LIM := 78.0          # markers beyond ±78° stick to the edge

var heading := 0.0
var _shown := 1e9
var win: Control
var marks: Control
var cards := {}
var _font: Font


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(W, H)
	U.drawer(self, Rect2(0, 0, W, H), func(ci):
		var r := Rect2(0, 0, W, H)
		MvArt.nine(ci, "ribbon", Rect2(r.position + Vector2(0, 2), r.size), Vector4(46, 12, 46, 12), Vector4(46, 12, 46, 12), Color(0, 0, 0, 0.3))
		MvArt.nine(ci, "ribbon", r, Vector4(46, 12, 46, 12), Vector4(46, 12, 46, 12)))
	win = U.drawer(self, Rect2(WIN_X, 0, WIN_W, H), _draw_strip)
	marks = Control.new()
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.position = Vector2(WIN_X, 0)
	marks.size = Vector2(WIN_W, H)
	add_child(marks)
	# .needle: a 12u brass star on the top edge; ::after a caret (8×6u) pointing up at the bottom
	U.drawer(self, Rect2(W * 0.5 - 8, -10, 16, 50), func(ci):
		U.star(ci, Vector2(8, 8 + 1), 13, Color(0, 0, 0, 0.55))
		U.star(ci, Vector2(8, 8), 12, T.BRASS2)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(8, 42), Vector2(12, 48), Vector2(4, 48)]), T.BRASS2))
	_font = MvFonts.display(700, 0.0, 15.5)
	relabel()


func relabel() -> void:
	for k in ["n", "e", "s", "w"]:
		cards[k] = U.t("ui.compass." + k)
	_shown = 1e9
	win.queue_redraw()


func set_heading(h: float) -> void:
	heading = h
	var x := roundf(h * PPD * 2.0) / 2.0
	if x != _shown:
		_shown = x
		win.queue_redraw()


## the window's mask: linear-gradient(90deg, transparent, #000 10%, #000 90%, transparent)
static func fade(x: float) -> float:
	return clampf(x / (WIN_W * 0.1), 0.0, 1.0) * clampf((WIN_W - x) / (WIN_W * 0.1), 0.0, 1.0)


func _draw_strip(ci: Control) -> void:
	var a := -90
	var fs := 16
	while a <= 450:
		var x := 200.0 + (a - heading) * PPD
		if x > -14.0 and x < WIN_W + 14.0:
			var n := posmod(a, 360)
			var al := fade(x)
			if al > 0.01:
				if n % 90 == 0:
					var k: String = ["n", "e", "s", "w"][n / 90]
					var col := Color("#ffa597") if k == "n" else T.STAR
					var bl := 7.0 + (26.0 - (_font.get_ascent(fs) + _font.get_descent(fs))) * 0.5 + _font.get_ascent(fs)
					HK.halo_string(ci, _font, Vector2(x - 13, bl), cards.get(k, ""), fs, T.a(col, al), 26, HORIZONTAL_ALIGNMENT_CENTER)
				elif n % 45 == 0:
					U.star(ci, Vector2(x, 19), 8, T.a(T.BRASS2, al))
				else:
					ci.draw_rect(Rect2(x - 0.5, 24, 1, 5), T.rgba(255, 247, 232, 0.55 * al))
		a += 15


## A marker coin (.hud-compass .mk): 20u glass disc, 1.2u rim in `col`, the kind's icon 11.5u.
func add_mark(col: Color, icon_name: String) -> Control:
	var m := Control.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.size = Vector2(20, 20)
	var b := MvBox.make(m, "coin", Rect2(0, 0, 20, 20), {"out_a": Vector2(0, 1.2), "out_a_c": col, "sh_off": Vector2(0, 1), "sh_blur": 3.0})
	var ic := U.icon(m, icon_name, 11.5, col)
	ic.position = Vector2(4.25, 4.25)
	m.set_meta("box", b)
	m.set_meta("ic", ic)
	m.visible = false
	marks.add_child(m)
	return m


static func style_mark(m: Control, col: Color, icon_name: String) -> void:
	var b = m.get_meta("box")
	b.set_param("out_a_c", col)
	var ic = m.get_meta("ic")
	ic.set_icon(icon_name, col)


## bearing difference (degrees, −180..180) → the coin's place; returns nothing, sets position / alpha
func place_mark(m: Control, diff: float) -> void:
	var edge := absf(diff) > LIM
	var cx := roundf((200.0 + clampf(diff, -LIM, LIM) * PPD) * 2.0) / 2.0
	# Put coins below the scale. In the previous single lane a quest could cover the cardinal letter.
	m.position = Vector2(cx - 10.0, 33.0)
	m.modulate.a = (0.5 if edge else 1.0) * fade(cx)
	m.visible = true
