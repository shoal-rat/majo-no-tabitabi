extends Control
## The monthly paper of the 魔法统合协会 (web src/ui/newspaper.js @079f11a; episode three's last scene, systems/story/
## flowers_beats.gd): one printed sheet over the paused world. Masthead, issue line, the month's passers with their own
## short notes (story.paper.others); Saya's entry (story.paper.saya.*) comes last and is marked. Built on demand by
## ui.show_newspaper(), which resolves when the reader puts it down (Enter / Space / E / Esc or a click after 0.8 s).
## The one printed thing among her papers: the serif, black ink, a wood engraving; only her own mark beside Saya is by hand.
##   await ui.show_newspaper()      · is_open · shown (times shown, tests)
## Sizes are the web's `u` units (the canvas is stretched from 1280×720).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")

const W := 640.0
const PAD := Vector4(40, 30, 40, 26)   # l t r b
const INK := Color("#241f1b")
const INK_SOFT := Color("#4a4038")
const RULE := Color("#3a322b")
const CUT := Vector2(110, 118)         # the engraving, printed beside the second and third entry (the first note needs the whole line)
const HATCH := """
shader_type canvas_item;
// a painting as a wood engraving: lines that swell where it is dark, a second set across them in the deep shade
uniform vec4 ink : source_color;
varying float seen;             // the page fades in and out, and this with it
void vertex() { seen = COLOR.a; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float dark = 1.0 - dot(c.rgb, vec3(0.3, 0.59, 0.11));
	dark = clamp((dark - 0.18) * 1.32, 0.0, 1.0);
	vec2 q = UV / TEXTURE_PIXEL_SIZE;
	float a = abs(fract((q.x * 0.55 + q.y) / 7.0) - 0.5) * 2.0;
	float b = abs(fract((q.x - q.y * 0.6) / 7.6) - 0.5) * 2.0;
	float soft = clamp(fwidth(q.y) / 3.5, 0.06, 0.6);
	float k = smoothstep(1.0 - dark - soft, 1.0 - dark + soft, a);
	k = max(k, smoothstep(1.55 - dark - soft, 1.55 - dark + soft, b));
	k = max(k, smoothstep(0.72, 0.86, dark));
	COLOR = vec4(ink.rgb, seen * k * smoothstep(0.3, 0.7, c.a));
}
"""
const TILT := -1.2   # degrees

signal closed

var ui
var is_open := false
var shown := 0
var _m: Control
var _sheet: Control
var _paper: Control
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
	# under the text, not round it: the sheet clips what is printed on it, and would clip its shadow
	_paper = MvBox.make(_m, "paper_flat", Rect2(0, 0, W, 400), {"radius": Vector4.ONE, "fill0": Color("#f1e9d6"), "fill1": Color("#e2d5ba"),
		"edge": 0.7, "torn": Vector4(0, 2.4, 0, 2.8), "inner": 70.0, "inner_c": Color(0.55, 0.38, 0.18, 0.30),
		"sh_off": Vector2(0, 16), "sh_blur": 40.0})
	_paper.rotation = deg_to_rad(TILT)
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
	_line(_body, G.t("story.paper.masthead"), "print", 40, INK, 700, 0.32, 1.15, iw, true)
	_gap(_body, 8)
	var double := U.drawer(_body, Rect2(0, 0, iw, 4), func(ci):
		_rule(ci, 0.8, iw, RULE, 2.2)
		_rule(ci, 3.8, iw, RULE))
	double.custom_minimum_size = Vector2(iw, 4)
	# the issue line, a thin rule under it
	_line(_body, G.t("story.paper.issue"), "print", 12.5, INK_SOFT, 400, 0.1, 1.8, iw, true)
	var thin := U.drawer(_body, Rect2(0, 0, iw, 1), func(ci): _rule(ci, 0.5, iw, RULE))
	thin.custom_minimum_size = Vector2(iw, 1)
	_gap(_body, 16)
	_line(_body, G.t("story.paper.section"), "print", 18, INK, 700, 0.24, 1.4, iw, false)
	_gap(_body, 12)
	var others = G.raw("story.paper.others")
	var nth := 0
	for e in (others if others is Array else []):
		if e is Dictionary:
			if nth == 1:
				_engraving(iw)
			_entry(str(e.get("name", "")), str(e.get("from", "")), str(e.get("note", "")), false, iw - (CUT.x + 24.0 if nth in [1, 2] else 0.0))
			nth += 1
	if G.raw("story.paper.saya.name") != null:
		_entry(G.t("story.paper.saya.name"), G.t("story.paper.saya.from"), G.t("story.paper.saya.note"), true, iw)
	_gap(_body, 14)
	var go := U.hint_line(null, "story.paper.close", {"key": ui.input.code_label("Enter")}, 12.5, T.INK2, true, true, 0.12)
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
	for k in ["size", "pivot_offset", "position"]:
		_paper.set(k, _sheet.get(k))
	_sheet.queue_redraw()


## The folds it came in: a crease lit on one side.
func _paint_sheet(ci: Control) -> void:
	var s := ci.size
	var y := s.y * 0.5
	U.vgrad(ci, Rect2(0, y - 9, s.x, 9), Color(0.35, 0.24, 0.12, 0.0), Color(0.35, 0.24, 0.12, 0.15))
	U.vgrad(ci, Rect2(0, y, s.x, 7), Color(1, 1, 0.96, 0.3), Color(1, 1, 0.96, 0.0))
	U.hgrad(ci, Rect2(s.x * 0.5 - 9, 0, 9, s.y), Color(0.35, 0.24, 0.12, 0.0), Color(0.35, 0.24, 0.12, 0.10))
	U.hgrad(ci, Rect2(s.x * 0.5, 0, 7, s.y), Color(1, 1, 0.96, 0.26), Color(1, 1, 0.96, 0.0))


## A witch's hat cut in wood, in a double frame.
func _engraving(iw: float) -> void:
	var at := Control.new()
	at.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(at)
	U.drawer(at, Rect2(Vector2(iw - CUT.x, 9), CUT), func(ci):
		var r := Rect2(Vector2.ZERO, CUT)
		ci.draw_rect(r, RULE, false, 1.8, true)
		ci.draw_rect(r.grow(-4), RULE, false, 0.8, true))
	var pic := TextureRect.new()
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.texture = MvArt.painting("page_wardrobe")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.position = Vector2(iw - CUT.x + 9, 16)
	pic.size = CUT - Vector2(18, 14)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = HATCH
	mat.set_shader_parameter("ink", INK)
	pic.material = mat
	at.add_child(pic)


func _line(parent: Control, text: String, role: String, size: float, col: Color, weight: int, spacing: float, lh: float,
		w: float, center: bool) -> Label:
	var l := U.label(parent, text, role, size, col, weight, spacing, false, lh)
	U.wrap(l, TextServer.AUTOWRAP_WORD_SMART)
	l.custom_minimum_size = Vector2(w, 0)
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A printed rule. The sheet lies askew: without soft edges a line this thin breaks into dashes.
func _rule(ci: Control, y: float, w: float, col: Color, h := 1.0) -> void:
	ci.draw_line(Vector2(0, y), Vector2(w, y), col, h, true)


func _gap(parent: Control, h: float) -> void:
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.custom_minimum_size = Vector2(1, h)
	parent.add_child(g)


## One passer: the name and where from on a line, the note under it in quotes, over a dashed rule; Saya's (mark)
## has been gone over with ochre, and there is a line of crimson in the margin.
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
	var nm := U.label(head, name_s, "print", 17, INK, 700, 0.1, false, 1.4)
	nm.size_flags_vertical = Control.SIZE_SHRINK_END
	var fr := U.label(head, from_s, "print", 12.5, INK_SOFT, 400, 0.0, false, 1.4)
	fr.size_flags_vertical = Control.SIZE_SHRINK_END
	# text-indent 2em: two ideographic spaces
	_line(inner, "　　“" + note + "”", "print", 13.5, INK, 400, 0.0, 1.75, w, false)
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
			D_.brush(ci, Rect2(-10, 6, iw + 22, h - 10), Color(0.90, 0.67, 0.28, 0.34), Color(0.93, 0.72, 0.34, 0.20), 2.0, 1.0, 5)
			D_.pen(ci, Vector2(-15, 8), Vector2(-13.5, h - 6), 2.2, T.WINE, 14.0, 1.0)
		else:
			ci.draw_dashed_line(Vector2(0, h - 0.5), Vector2(iw, h - 0.5), T.a(RULE, 0.55), 1.0, 3.0, true, true))
	paint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.move_child(paint, 0)
	box.resized.connect(paint.queue_redraw)


func _sfx(name_s: String) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name_s, {"vol": 0.6})
