extends RefCounted
## The Godot Theme of the grimoire look (web style.js BASE as Theme defaults): the hand-written face at 14u for every
## Control that does not say otherwise, star-coloured text, thin brass scrollbars on parchment, no focus boxes (the
## screens draw their own selection), tooltips on night glass. Screens style their own surfaces through mv_skin.gd;
## this Theme covers the stock Controls (Label, ScrollContainer, RichTextLabel, LineEdit, Button) they reuse.

const T = preload("res://ui/theme/mv_tok.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")


static func _flat(bg: Color, radius := 0, border := 0, border_c := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_c
	s.anti_aliasing = true
	return s


static func build() -> Theme:
	var th := Theme.new()
	th.default_font = MvFonts.body(0.0, 14.0)
	th.default_font_size = 14
	# labels
	th.set_color("font_color", "Label", T.STAR)
	th.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))
	th.set_constant("line_spacing", "Label", 1)
	th.set_color("default_color", "RichTextLabel", T.INK)
	th.set_font("normal_font", "RichTextLabel", MvFonts.body(0.04, 15.0))
	th.set_font("bold_font", "RichTextLabel", MvFonts.display(700, 0.04, 15.0))
	th.set_font_size("normal_font_size", "RichTextLabel", 15)
	th.set_font_size("bold_font_size", "RichTextLabel", 15)
	th.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	th.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())
	# scrollbars: a thin brass thumb on a clear track (style.js .scroll)
	var thumb := _flat(Color(122 / 255.0, 92 / 255.0, 46 / 255.0, 0.38), 3)
	thumb.content_margin_left = 2.5
	thumb.content_margin_right = 2.5
	var thumb_h := _flat(Color(122 / 255.0, 92 / 255.0, 46 / 255.0, 0.55), 3)
	var track := StyleBoxEmpty.new()      # its margins are the bar's width: without them no thumb is drawn
	track.set_content_margin_all(2.5)
	for sb in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", sb, track)
		th.set_stylebox("scroll_focus", sb, StyleBoxEmpty.new())
		th.set_stylebox("grabber", sb, thumb)
		th.set_stylebox("grabber_highlight", sb, thumb_h)
		th.set_stylebox("grabber_pressed", sb, thumb_h)
	th.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	th.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	# stock buttons (rare: dev tools) in the serif, no boxes
	th.set_font("font", "Button", MvFonts.display(600, 0.12, 15.0))
	th.set_font_size("font_size", "Button", 15)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		th.set_stylebox(st, "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", T.INK)
	th.set_color("font_hover_color", "Button", T.WINE)
	# tooltips on night glass
	var tip := _flat(T.GLASS2, 4, 1, T.HAIR)
	tip.set_content_margin_all(6)
	th.set_stylebox("panel", "TooltipPanel", tip)
	th.set_color("font_color", "TooltipLabel", T.STAR)
	# text fields (key capture shows none; future name entry) on parchment
	var le := _flat(Color(1, 1, 1, 0.35), 4, 1, Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.45))
	le.set_content_margin_all(6)
	th.set_stylebox("normal", "LineEdit", le)
	th.set_stylebox("focus", "LineEdit", _flat(Color(0, 0, 0, 0), 4, 1, T.BRASS3))
	th.set_color("font_color", "LineEdit", T.INK)
	th.set_font("font", "LineEdit", MvFonts.body(0.04, 15.0))
	return th
