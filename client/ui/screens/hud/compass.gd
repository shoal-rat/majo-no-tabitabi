extends Control
## HUD compass (web hud.js .hud-compass): a strip of paper torn at both ends, the scale of bearings sliding behind a 400u
## window that fades out over its outer tenths: 北 in crimson, the other letters and the ticks in ink, a pen mark over the
## middle; markers as paper coins in their kind's colour (half alpha when pinned to the edge, beyond ±78°). The scale is
## drawn once, a turn and a half long, and moves by position.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")

const W := 476.0
const H := 40.0
const WIN_X := 38.0        # .win: left −8u of the 46u border → 38u; 400u wide, full height
const WIN_W := 400.0
const PPD := 2.4           # design px per degree
const LIM := 78.0          # markers beyond ±78° stick to the edge
const FROM := -90          # the scale runs from here to TO (degrees), so any heading has its 83° either way
const TO := 450
const FADE := "shader_type canvas_item;
uniform float at = 0.0;
varying float x;
void vertex() { x = VERTEX.x + at; }
void fragment() { COLOR.a *= clamp(x / 40.0, 0.0, 1.0) * clamp((400.0 - x) / 40.0, 0.0, 1.0); }"

var heading := 0.0
var _shown := 1e9
var win: Control
var marks: Control
var scale_n: Control
var cards := {}
var _font: Font


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(W, H)
	MvBox.make(self, "strip", Rect2(4, 3, W - 8, 33))
	win = Control.new()
	win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win.position = Vector2(WIN_X, 0)
	win.size = Vector2(WIN_W, H)
	win.clip_contents = true
	add_child(win)
	scale_n = U.drawer(win, Rect2(0, 0, (TO - FROM) * PPD, H), _draw_scale)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = FADE
	scale_n.material = mat
	marks = Control.new()
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.position = Vector2(WIN_X, 0)
	marks.size = Vector2(WIN_W, H)
	add_child(marks)
	# the pen's mark over the middle
	U.drawer(self, Rect2(W * 0.5 - 8, -4, 16, 16), func(ci):
		ci.draw_colored_polygon(PackedVector2Array([Vector2(2.6, 1.6), Vector2(13.4, 1.6), Vector2(8, 11.8)]), Color("#fdf7e9"))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(4.2, 2.6), Vector2(11.8, 2.6), Vector2(8, 9.8)]), T.INK))
	_font = MvFonts.display(700, 0.0, 15.5)
	relabel()


func relabel() -> void:
	for k in ["n", "e", "s", "w"]:
		cards[k] = U.t("ui.compass." + k)
	_shown = 1e9
	scale_n.queue_redraw()


func set_heading(h: float) -> void:
	heading = h
	var x := roundf(h * PPD * 2.0) / 2.0
	if x != _shown:
		_shown = x
		var at := WIN_W * 0.5 - x + FROM * PPD
		scale_n.position.x = at
		scale_n.material.set_shader_parameter("at", at)


## the window's mask: linear-gradient(90deg, transparent, #000 10%, #000 90%, transparent)
static func fade(x: float) -> float:
	return clampf(x / (WIN_W * 0.1), 0.0, 1.0) * clampf((WIN_W - x) / (WIN_W * 0.1), 0.0, 1.0)


func _draw_scale(ci: Control) -> void:
	var fs := 17
	var bl := 6.0 + (26.0 - (_font.get_ascent(fs) + _font.get_descent(fs))) * 0.5 + _font.get_ascent(fs)
	D_.pen(ci, Vector2(0, 32), Vector2(ci.size.x, 32), 0.8, T.a(T.INK2, 0.5), 0.0, 0.5)
	for a in range(FROM, TO + 1, 5):
		var x := (a - FROM) * PPD
		var n := posmod(a, 360)
		if n % 90 == 0:
			var k: String = ["n", "e", "s", "w"][n / 90]
			ci.draw_string(_font, Vector2(x - 13, bl), cards.get(k, ""), HORIZONTAL_ALIGNMENT_CENTER, 26, fs, T.WINE if k == "n" else T.INK)
		elif n % 45 == 0:
			U.star(ci, Vector2(x, 19), 9, T.INK2)
			ci.draw_line(Vector2(x, 25.5), Vector2(x, 32), T.INK2, 1.3, true)
		elif n % 15 == 0:
			ci.draw_line(Vector2(x + 0.4 * sin(a), 22.5), Vector2(x, 32), T.INK2, 1.2, true)
		else:
			ci.draw_line(Vector2(x, 28.0 + 0.6 * sin(a * 0.7)), Vector2(x, 32), T.INK3, 0.9, true)


## A marker coin (.hud-compass .mk): 20u of paper, 1.4u rim in `col`, the kind's icon 11.5u.
func add_mark(col: Color, icon_name: String) -> Control:
	var m := Control.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.size = Vector2(20, 20)
	var b := MvBox.make(m, "coin", Rect2(0, 0, 20, 20), {"ring_a": Vector2.ZERO, "out_a": Vector2(0, 1.4), "out_a_c": col, "sh_off": Vector2(0, 1), "sh_blur": 3.0})
	var ic := U.icon(m, icon_name, 11.5, col)
	ic.position = Vector2(4.25, 4.25)
	m.set_meta("box", b)
	m.set_meta("ic", ic)
	m.visible = false
	marks.add_child(m)
	return m


static func style_mark(m: Control, col: Color, icon_name: String, foe := false) -> void:
	paint_coin(m.get_meta("box"), col, foe)
	m.get_meta("ic").set_icon(icon_name, T.PARCH if foe else col)


## The paper round of a marker; a foe's is painted over in its colour.
static func paint_coin(b: Control, col: Color, foe: bool) -> void:
	b.set_param("out_a_c", col.darkened(0.45) if foe else col)
	b.set_param("ring_a_c", T.a(T.PARCH, 0.55) if foe else T.rgba(96, 62, 40, 0.45))
	b.set_param("fill0", Color("#e2523f") if foe else Color("#fdf7e9"))
	b.set_param("fill1", col if foe else Color("#f1e3c6"))
	b.set_param("fill2", col.darkened(0.25) if foe else Color("#ead9b8"))
	b.set_param("wash", 0.6 if foe else 0.0)
	b.set_param("wash_rim", 3.0)


## bearing difference (degrees, −180..180) → the coin's place; returns nothing, sets position / alpha
func place_mark(m: Control, diff: float) -> void:
	var edge := absf(diff) > LIM
	var cx := roundf((200.0 + clampf(diff, -LIM, LIM) * PPD) * 2.0) / 2.0
	# Put coins below the scale. In the previous single lane a quest could cover the cardinal letter.
	m.position = Vector2(cx - 10.0, 33.0)
	m.modulate.a = (0.5 if edge else 1.0) * fade(cx)
	m.visible = true
