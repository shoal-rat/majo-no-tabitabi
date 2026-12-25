extends RefCounted
## Shared pieces of the pause grimoire's pages (web `src/ui/menu.js` shared CSS): the two-column list + detail split,
## list rows (`.mn-row`), chapter lines, the detail flow (kick, big title, text, rule, objectives, ghost glyph),
## empty states, scroll lists, provider calls and sfx. Drawn as in her sketchbook (docs/systems/ui.md "Sketchbook"). All lengths in design units (u).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")


const OCHRE := Color("#e2a945")
const PENCIL := Color("#6e655c")


## The sepia ink every line on the page uses
static func br(a: float) -> Color:
	return Color(108 / 255.0, 74 / 255.0, 50 / 255.0, a)


static func sfx(name: String, vol := 1.0) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name, {"vol": vol})


## providers[key]() → Array, else the gallery sample's list, else [] (web callProvider)
static func provider(ui, key: String, use_sample := true) -> Array:
	var p = ui.providers.get(key) if ui and ui.providers else null
	if p is Callable and p.is_valid():
		var v = p.call()
		return v if v is Array else []
	if use_sample and ui and ui.model and ui.model.sample.has(key):
		var s = ui.model.sample[key]
		return s if s is Array else []
	return []


static func has_provider(ui, key: String) -> bool:
	var p = ui.providers.get(key) if ui and ui.providers else null
	return (p is Callable and p.is_valid()) or (ui and ui.model and ui.model.sample.has(key))


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


static func vbox(parent: Node, sep := 0) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_constant_override("separation", sep)
	if parent:
		parent.add_child(b)
	return b


static func hbox(parent: Node, sep := 0) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_constant_override("separation", sep)
	if parent:
		parent.add_child(b)
	return b


static func gap(parent: Node, h: float, w := 0.0) -> Control:
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.custom_minimum_size = Vector2(w, h)
	if parent:
		parent.add_child(g)
	return g


## A wrapping text block (CJK lines break anywhere).
static func para(parent: Node, text: String, role := "body", size := 15.0, color := T.INK, weight := 400, spacing := 0.04,
		lh := 1.6) -> Label:
	var l := U.label(parent, text, role, size, color, weight, spacing, false, lh)
	U.wrap(l, TextServer.AUTOWRAP_WORD_SMART)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


## A scrolling column: [ScrollContainer, VBoxContainer content]. Thin bar (the Theme), wheel scrolls.
static func scroll(parent: Node, rect := Rect2(), sep := 0) -> Array:
	var s := ScrollContainer.new()
	s.mouse_filter = Control.MOUSE_FILTER_PASS
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.follow_focus = false
	if parent:
		parent.add_child(s)
	if rect.size != Vector2.ZERO:
		s.position = rect.position
		s.size = rect.size
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", sep)
	s.add_child(v)
	return [s, v]


## A scrap of paper stuck on the page with a strip of tape; it grows with what is written on it. → the column to fill
static func scrap(parent: Node, tape := "", pad := Vector4(15, 12, 14, 11), over := {}) -> VBoxContainer:
	var box := MvBox.new("scrap", over)
	parent.add_child(box)
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", int(pad.x))
	m.add_theme_constant_override("margin_top", int(pad.y))
	m.add_theme_constant_override("margin_right", int(pad.z))
	m.add_theme_constant_override("margin_bottom", int(pad.w))
	box.add_child(m)
	var fit := func():
		m.size = Vector2(box.size.x, 0)
		box.custom_minimum_size.y = m.get_combined_minimum_size().y
	m.minimum_size_changed.connect(fit)
	box.resized.connect(fit)
	if tape != "":
		var t := U.drawer(box, Rect2(0, -9, 62, 22), func(ci: CanvasItem): D_.paint(ci, tape, Rect2(0, 0, 62, 22), Color(1, 1, 1, 0.92), 0.05))
		t.position.x = 22.0
	return vbox(m)


# ---------------------------------------------------------------------------------------------------------------
# the two-column page: list (400u | 440u wide) + 28u + detail with a pencil line on its left (.mn-split)

class Det extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func _draw() -> void:
		# two goes of the pencil along a ruler that slipped a little
		var y1 := size.y - 8.0
		D_.pen(self, Vector2(1.6, 4), Vector2(1.6, y1), 1.2, T.a(PENCIL, 0.42), 40.0, 0.5)
		D_.pen(self, Vector2(2.9, 26), Vector2(2.1, y1 * 0.72), 0.8, T.a(PENCIL, 0.30), 60.0, 0.6)


## {list: Control, det: Control (the flow parent, padded), det_box: Det}
static func split(parent: Control, list_w := 400.0) -> Dictionary:
	var R := Control.new()
	R.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(R)
	full(R)
	var L := Control.new()
	L.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(L)
	var D := Det.new()
	R.add_child(D)
	var flow := Control.new()     # .mn-det padding 6u 10u 0 30u
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	D.add_child(flow)
	var lay := func():
		L.position = Vector2.ZERO
		L.size = Vector2(list_w, R.size.y)
		D.position = Vector2(list_w + 28.0, 0)
		D.size = Vector2(maxf(10.0, R.size.x - list_w - 28.0), R.size.y)
		flow.position = Vector2(30, 6)
		flow.size = Vector2(maxf(10.0, D.size.x - 40.0), D.size.y - 6.0)
		D.queue_redraw()
	R.resized.connect(lay)
	lay.call()
	return {"root": R, "list": L, "det": flow, "det_box": D}


## The detail column: a VBox filling `flow`. What is longer than the paper scrolls: wheel, finger, turn().
static func det_flow(flow: Control) -> VBoxContainer:
	clear(flow)
	var sc := scroll(flow)
	full(sc[0])
	return sc[1]


## The scroller of a detail column that runs on past the foot of its paper, else null.
static func long_page(flow: Control) -> ScrollContainer:
	var s := flow.get_child(0) as ScrollContainer if flow and flow.get_child_count() else null
	return s if s and s.get_v_scroll_bar().visible else null


## PgUp / PgDn (the pad's triggers) move such a page by most of its height. → did they?
static func turn(flow: Control, inp) -> bool:
	var by := int(inp.code_pressed("PageDown")) - int(inp.code_pressed("PageUp"))
	var s := long_page(flow) if by else null
	if s == null:
		return false
	s.scroll_vertical += roundi(by * s.size.y * 0.8)
	return true


## What is painted in the lower right corner of the detail column: as large as the words leave room for, down to `least`
## of its size, else not at all. It never lies under text.
class CornerArt extends Control:
	const EDGE := Vector2(10, 8)
	var flow: Control
	var full := Vector2(200, 200)
	var least := 0.5
	var _wait := 0

	func _init(f: Control, s: Vector2, smallest: float) -> void:
		name = "ghost"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow = f
		full = s
		least = smallest
		size = s
		modulate.a = 0.0

	func _ready() -> void:
		get_parent().resized.connect(_again)
		_again()

	## wrapped lines have their height two frames after they are written
	func _again() -> void:
		_wait = 3
		set_process(true)

	func _process(_dt: float) -> void:
		_wait -= 1
		if _wait <= 0:
			set_process(false)
			_place()

	func _place() -> void:
		var words: Array[Rect2] = []
		_words(flow, flow.position, words)
		var room: Vector2 = get_parent().size
		var k := 1.0
		while k >= least:
			var r := Rect2(room - full * k - EDGE, full * k)
			if not words.any(func(w: Rect2): return w.intersects(r)):
				position = r.position
				scale = Vector2.ONE * k
				create_tween().tween_property(self, "modulate:a", 1.0, 0.35)
				return
			k -= 0.05
		modulate.a = 0.0

	static func _words(n: Control, at: Vector2, out: Array[Rect2]) -> void:
		for c in n.get_children():
			if not (c is Control) or not c.visible:
				continue
			var p: Vector2 = at + c.position
			var s: Vector2 = c.size
			if c is Label:
				if c.get_line_count() < 2:
					var f: Font = c.get_theme_font("font")
					s.x = minf(s.x, f.get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x)
			elif not c is PanelContainer and (c is Container or c.get_script() == null):
				_words(c, p, out)
				continue
			out.append(Rect2(p, s).grow(9.0))


static func corner(flow: Control, art: Control, full: Vector2, least := 0.5) -> CornerArt:
	free_ghost(flow)
	var c := CornerArt.new(flow, full, least)
	c.add_child(art)
	var box: Control = flow.get_parent()   # the Det (clips)
	box.add_child(c)
	box.move_child(c, 0)
	return c


## A painting from assets/ui/ in that corner, `w` u wide.
static func vignette(flow: Control, name: String, w := 150.0, rot := 0.0, alpha := 0.85) -> Control:
	var ts := MvArt.painting(name).get_size()
	var s := Vector2(w, w * ts.y / ts.x)
	return corner(flow, U.drawer(null, Rect2(Vector2.ZERO, s), func(ci): D_.paint(ci, name, Rect2(Vector2.ZERO, s), Color(1, 1, 1, alpha), rot)), s)


const PRESSED: Array[String] = ["press_cosmos", "press_corn", "press_fern", "press_lavender"]


## A flower pressed between the pages, a strip of tape over its stem; the same one for the same `key`.
static func pressed(flow: Control, key: String) -> Control:
	var i := key.hash() % PRESSED.size()
	var tape: String = ["tape_ochre", "tape_red", "tape_blue", "tape_green"][i]
	return corner(flow, U.drawer(null, Rect2(0, 0, 150, 190), func(ci):
		D_.paint(ci, PRESSED[i], Rect2(8, 0, 134, 184), Color(1, 1, 1, 0.9), 0.16)
		D_.paint(ci, tape, Rect2(34, 150, 58, 21), Color(1, 1, 1, 0.92), -0.12)), Vector2(150, 190), 0.6)


## The quill in its inkpot: a page that is still being written.
static func writing(flow: Control) -> Control:
	return corner(flow, U.drawer(null, Rect2(0, 0, 170, 176), func(ci):
		D_.pen(ci, Vector2(14, 171), Vector2(150, 169), 1.0, T.a(T.INK2, 0.45), 50.0, 1.0)
		D_.paint(ci, "quill", Rect2(34, 0, 132, 130), Color(1, 1, 1, 0.92), -0.10)
		D_.paint(ci, "inkpot", Rect2(18, 70, 80, 101), Color(1, 1, 1, 0.95))), Vector2(170, 176))


const WASH_SHADER := """
shader_type canvas_item;
// a letter or a pictogram laid in with a wet brush: the outline wanders, the pigment blooms inside and pools at the edge
uniform sampler2D pigment : repeat_enable, filter_linear_mipmap;
uniform float rim = 5.0;
varying vec2 lp;
varying vec4 tint;
void vertex() { lp = VERTEX; tint = COLOR; }
void fragment() {
	vec3 n = texture(pigment, lp / 260.0).rgb;
	vec2 e = TEXTURE_PIXEL_SIZE;
	vec2 uv = UV + (vec2(texture(pigment, lp / 900.0).b, texture(pigment, lp.yx / 900.0 + 0.37).b) - 0.5) * e * 7.0
		+ (vec2(n.b, texture(pigment, lp.yx / 260.0 + 0.37).b) - 0.5) * e * 2.0;
	float a = texture(TEXTURE, uv).a;
	float lo = min(min(texture(TEXTURE, uv + vec2(e.x * rim, 0.0)).a, texture(TEXTURE, uv - vec2(e.x * rim, 0.0)).a),
		min(texture(TEXTURE, uv + vec2(0.0, e.y * rim)).a, texture(TEXTURE, uv - vec2(0.0, e.y * rim)).a));
	float body = 0.62 + 1.5 * (n.r - 0.5) + 0.35 * (n.g - 0.5);
	COLOR = vec4(tint.rgb, tint.a * clamp(a * body + (a - lo) * 0.55, 0.0, 1.3));
}
"""
static var _wash_shader: Shader


static func wash_material() -> ShaderMaterial:
	if _wash_shader == null:
		_wash_shader = Shader.new()
		_wash_shader.code = WASH_SHADER
	var m := ShaderMaterial.new()
	m.shader = _wash_shader
	m.set_shader_parameter("pigment", MvArt.pigment())
	return m


## `.ghost`: a glyph (or pictogram) laid in with a wet brush in that corner.
static func ghost(flow: Control, glyph: String, is_icon := false, col := T.BRASS3) -> Control:
	var s := Vector2(190, 190) if is_icon else Vector2(210, 214)
	var g: Control
	if is_icon:
		g = U.icon(null, glyph, 190.0, T.a(col, 0.34))
	else:
		var l := U.label(null, glyph, "display", 210.0, T.a(col, 0.30), 700, 0.0, false, 1.0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var h := l.get_minimum_size()
		l.size = h
		l.position = (s - h) * 0.5
		g = l
	g.material = wash_material()
	return corner(flow, g, s, 0.55)


static func free_ghost(flow: Control) -> void:
	var box: Control = flow.get_parent()
	var g := box.get_node_or_null("ghost")
	if g:
		box.remove_child(g)
		g.queue_free()


## `.kick`: a small ochre line of parts (600 12u display brass3 .24em, gap 10u); parts are strings or Controls.
static func kick(parent: Node, parts: Array, top := 0.0) -> HBoxContainer:
	if top > 0.0:
		gap(parent, top)
	var h := hbox(parent, 10)
	for p in parts:
		if p is Control:
			p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(p)
		elif str(p) != "":
			U.label(h, str(p), "display", 12.0, T.BRASS3, 600, 0.24, false, 1.4).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return h


## `.mn-det .big`: 700 28u/1.3 display ink .06em, margin 8u 0 4u
static func big(parent: Node, text: String) -> Label:
	gap(parent, 8)
	var l := para(parent, text, "display", 28.0, T.INK, 700, 0.06, 1.3)
	gap(parent, 4)
	return l


## `.mn-det .txt`: 400 15.5u/1.9 body ink2 .04em, margin-top 14u
static func txt(parent: Node, text: String, top := 14.0) -> Label:
	gap(parent, top)
	return para(parent, text, "body", 15.5, T.INK2, 400, 0.04, 1.9)


## `.rule.ink` in the detail column: margin 16u 0 12u, max 560u
static func ink_rule(parent: Node, w := 560.0) -> void:
	gap(parent, 16)
	var h := hbox(parent)
	var r := U.rule(h, true)
	r.custom_minimum_size = Vector2(minf(w, 560.0), 11)
	gap(parent, 12)


## `.obh`: 600 13u display brass3 .24em, margin-bottom 8u
static func obh(parent: Node, text: String) -> void:
	U.label(parent, text, "display", 13.0, T.BRASS3, 600, 0.24, false, 1.0)
	gap(parent, 8)


## a seal sized like the rows' (24u, 12u text); side = the blue night seal
static func seal(parent: Node, text: String, side := false, d := 24.0) -> Control:
	var s := U.seal(parent, text, d)
	s.lab.add_theme_font_size_override("font_size", int(round(d * 0.5)))
	if side:
		s.box.set_skin("seal", {"fill0": Color("#7c8fb6"), "fill1": Color("#3d4f78"), "fill2": Color("#1f2a48"), "fill_mid": 0.52})
	return s


## `.empty`: a quill laid down, a line and a quieter line, centred in `parent`.
static func empty_state(parent: Control, k1: String, k2 := "") -> Control:
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := vbox(c, 10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var hc := CenterContainer.new()
	hc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hc)
	var m := U.drawer(hc, Rect2(), func(ci):
		D_.paint(ci, "quill", Rect2(16, 0, 104, 102), Color(1, 1, 1, 0.9))
		D_.pen(ci, Vector2(6, 104), Vector2(124, 102), 1.1, T.a(T.INK2, 0.5), 40.0, 0.9))
	m.custom_minimum_size = Vector2(130, 108)
	gap(v, 6 - 10)
	var l1 := U.tlabel(v, k1, {}, "display", 19.0, T.INK, 600, 0.1, false, 1.5)
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if k2 != "":
		var l2 := U.tlabel(v, k2, {}, "body", 14.0, T.INK2, 400, 0.06, false, 1.5)
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return c


# ---------------------------------------------------------------------------------------------------------------
# a list row (.mn-row): padding 9u 12u 9u 16u, gap 10u, a pen line under it, an ochre wash when chosen (fainter under the pointer) + star

class Row extends Control:
	signal hovered
	signal picked
	var box: HBoxContainer
	var sel := false
	var hover := false
	var done := false          # the title struck through
	var title: Label
	var pad := Vector4(22, 11, 12, 11)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		box = HBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 10)
		add_child(box)
		box.minimum_size_changed.connect(_fit)
		resized.connect(_fit)
		mouse_entered.connect(func(): hover = true; queue_redraw(); hovered.emit())
		mouse_exited.connect(func(): hover = false; queue_redraw())
		gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				picked.emit())

	func _fit() -> void:
		var m := box.get_combined_minimum_size()
		custom_minimum_size = Vector2(0, m.y + pad.y + pad.w)
		box.position = Vector2(pad.x, pad.y)
		box.size = Vector2(maxf(0.0, size.x - pad.x - pad.z), m.y)
		queue_redraw()

	func set_sel(on: bool) -> void:
		if sel != on:
			sel = on
			queue_redraw()

	func _draw() -> void:
		D_.pen(self, Vector2(14, size.y - 0.8), Vector2(size.x - 14, size.y - 0.8), 1.05, T.a(T.INK2, 0.34), 24.0, 0.6)
		if sel or hover:
			D_.lay(self, Rect2(-3, 1, size.x + 4, size.y - 2), T.a(OCHRE, 0.62 if sel else 0.26), T.a(OCHRE, 0.40 if sel else 0.14), get_index())
		if sel:
			D_.star(self, Vector2(11, size.y * 0.5), 12, T.WINE, 0.15)
		if done and title and is_instance_valid(title):
			var f: Font = title.get_theme_font("font")
			var fs := title.get_theme_font_size("font_size")
			var w := minf(f.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, title.size.x)
			var p := box.position + title.position
			var y := p.y + title.size.y * 0.5 + 1.0
			D_.pen(self, Vector2(p.x - 4, y + 1.2), Vector2(p.x + w + 3, y - 0.8), 1.2, T.a(T.INK2, 0.72), 10.0, 0.9)


## a row: `parts` added left to right; title label (flex 1) styled 600 15u/1.35 display ink .04em
static func row(parent: Node) -> Row:
	var r := Row.new()
	if parent:
		parent.add_child(r)
	return r


static func row_title(r: Row, text: String, dim := false) -> Label:
	var l := U.label(r.box, text, "display", 16.0, T.INK3 if dim else T.INK, 600, 0.04, false, 1.35)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	r.title = l
	return l


## `.chip`: 400 12u body ink3 .06em (act = wine)
static func row_chip(r: Row, text: String, act := false) -> Label:
	var l := U.label(r.box, text, "body", 13.0, T.WINE if act else T.INK2, 400, 0.06, false, 1.0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


static func row_icon(r: Row, name: String, units: float, col: Color) -> Control:
	var i := U.icon(r.box, name, units, col)
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var look := r.get_index()
	U.drawer(i, Rect2(), func(ci): D_.dab(ci, Vector2(units, units) * 0.5, units * 1.75, T.a(col, 0.26), look, look * 0.9)).show_behind_parent = true
	return i


## An element as a dab of its colour with its sign left white in it; one she does not know is only pencilled.
static func el_dab(parent: Node, el: String, d: float, known := true) -> Control:
	var look := el.hash() % 7
	var c := U.drawer(parent, Rect2(0, 0, d, d), func(ci):
		var m := Vector2(d, d) * 0.5
		if known:
			D_.dab(ci, m, d * 1.12, T.a(T.EL_WASH[el], 0.95), look, look * 0.8)
			D_.dab(ci, m, d * 1.0, T.a(T.EL_WASH[el], 0.55), look + 1, look * 1.7)
		else:
			D_.arc(ci, m, d * 0.47, -1.9 + look * 0.2, TAU - 2.1 + look * 0.2, 0.9, T.a(PENCIL, 0.62)))
	c.custom_minimum_size = Vector2(d, d)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var s := d * (0.64 if known else 0.56)
	var i := U.icon(c, el, s, T.PARCH if known else T.a(PENCIL, 0.62))
	i.position = Vector2(d - s, d - s) * 0.5
	return c


# ---------------------------------------------------------------------------------------------------------------
# a keyboard list (web panels.js navList): ↑ ↓ move, the mouse hovers, onSel(i) fills the detail

class Nav extends RefCounted:
	var rows: Array = []
	var i := 0
	var on_sel: Callable
	var on_pick: Callable
	var scroller: ScrollContainer

	func bind(start := 0) -> Nav:
		for j in rows.size():
			var idx := j
			rows[j].hovered.connect(func(): if i != idx: set_i(idx, false, true))
			if on_pick.is_valid():
				rows[j].picked.connect(func(): set_i(idx, true, true); on_pick.call(idx, true))
		set_i(mini(start, rows.size() - 1), true)
		return self

	func set_i(k: int, quiet := false, mouse := false) -> void:
		if rows.is_empty():
			return
		k = (k + rows.size()) % rows.size()
		if k != i and not quiet:
			var a = G.sys("audio")
			if a and a.has_method("sfx"):
				a.sfx("ui_move", {"vol": 0.45})
		i = k
		for j in rows.size():
			rows[j].set_sel(j == k)
		if not mouse and scroller:
			# after layout settles (rows built this frame have no size yet)
			U.reveal.call_deferred(scroller, rows[k])
		if on_sel.is_valid():
			on_sel.call(k)

	func keys(inp) -> bool:
		if rows.is_empty():
			return false
		if inp.U:
			set_i(i - 1)
		if inp.D:
			set_i(i + 1)
		if on_pick.is_valid() and inp.confirm(true):
			on_pick.call(i, false)
			return true
		return false


static func nav(rows: Array, on_sel: Callable, scroller: ScrollContainer = null, on_pick := Callable()) -> Nav:
	var n := Nav.new()
	n.rows = rows
	n.on_sel = on_sel
	n.on_pick = on_pick
	n.scroller = scroller
	return n


# ---------------------------------------------------------------------------------------------------------------
# a chapter line (.mn-ch): star, title, a pen rule, a count

static func chapter(parent: Node, title: String, count: String, done := false, first := false) -> Control:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_top", 2 if first else 12)
	m.add_theme_constant_override("margin_bottom", 3)
	m.add_theme_constant_override("margin_left", 6)
	m.add_theme_constant_override("margin_right", 4)
	parent.add_child(m)
	var h := hbox(m, 8)
	var st := U.drawer(h, Rect2(0, 0, 9, 9), func(ci): D_.star(ci, ci.size * 0.5, 9.0, T.BRASS3))
	st.custom_minimum_size = Vector2(9, 9)
	st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := U.label(h, title, "display", 12.5, T.INK2 if done else T.BRASS3, 600, 0.1, false, 1.4)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# natural width, ellipsis past 290u (a clipping label alone would shrink to nothing in the row)
	l.custom_minimum_size.x = minf(l.get_minimum_size().x, 290.0)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var line := U.drawer(h, Rect2(), func(ci): D_.hline(ci, 0.0, ci.size.x, ci.size.y * 0.5, 1.0, T.a(T.INK2, 0.5), 0.05, 0.4))
	line.custom_minimum_size = Vector2(12, 9)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if count != "":
		var n := U.label(h, count, "display", 11.0, T.INK2, 500, 0.04, false, 1.0)
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return m


## `.sp-h` / `.sh`: an ochre heading with a pen rule after it (and an optional count after the rule)
static func head(parent: Node, text: String, size := 13.0, count: Label = null) -> HBoxContainer:
	var h := hbox(parent, 8)
	var l := U.label(h, text, "display", size, T.BRASS3, 600, 0.24, false, 1.0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line := U.drawer(h, Rect2(), func(ci): D_.hline(ci, 0.0, ci.size.x, ci.size.y * 0.5, 1.0, T.a(T.INK2, 0.55), 0.05, 0.4))
	line.custom_minimum_size = Vector2(8, 4)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if count:
		h.add_child(count)
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return h


## `.hint`: a scrap taped to the page, as long as its line needs: a small head over a body line
static func slip(head_text: String, body_text: String, max_w := 560.0) -> Control:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_top", 10)     # room for the tape
	m.add_theme_constant_override("margin_bottom", 8)
	m.add_theme_constant_override("margin_left", 5)     # and for its shadow: the column clips
	m.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var v := scrap(m, "tape_ochre", Vector4(18, 15, 18, 13))
	U.label(v, head_text, "display", 11.5, T.BRASS3, 600, 0.24, false, 1.6)
	var l := para(v, body_text, "body", 15.0, T.INK, 400, 0.0, 1.8)
	var long := l.get_theme_font("font").get_string_size(body_text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	m.custom_minimum_size.x = clampf(long + 62.0, 250.0, max_w)
	return m


# ---------------------------------------------------------------------------------------------------------------
# an arched plate (the wardrobe frame / wash): see ARCH_SHADER

const ARCH_SHADER := """
shader_type canvas_item;
// an arched plate: a half-ellipse top (radius 50% / ry) over a rect with rounded bottom corners (rb)
uniform vec2 box = vec2(100.0);
uniform float ry = 0.16;
uniform float rb = 6.0;
uniform int mode = 0;                 // 0: vertical 3-stop gradient (the frame) · 1: the lit wash
uniform vec4 c0 : source_color = vec4(1.0);
uniform vec4 c1 : source_color = vec4(1.0);
uniform vec4 c2 : source_color = vec4(1.0);
uniform float mid = 0.45;
uniform vec4 base_c : source_color = vec4(1.0);
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float use_grain = 0.0;
uniform float grain_px = 256.0;
uniform vec4 ring_c : source_color = vec4(0.0);
uniform float ring_w = 1.0;
uniform vec4 inner_c : source_color = vec4(0.0);
uniform float inner = 0.0;
uniform float ground = 0.0;
varying vec2 lp;
void vertex() { lp = VERTEX; }
vec4 over(vec4 d, vec4 s) {
	float a = s.a + d.a * (1.0 - s.a);
	if (a < 1e-5) return vec4(0.0);
	return vec4((s.rgb * s.a + d.rgb * d.a * (1.0 - s.a)) / a, a);
}
float sd(vec2 p) {
	float w = box.x, h = box.y, e = ry * h, rx = w * 0.5;
	if (p.y < e) {
		vec2 q = (p - vec2(rx, e)) / vec2(rx, e);
		return (length(q) - 1.0) * min(rx, e);
	}
	float d = max(max(-p.x, p.x - w), p.y - h);
	if (p.y > h - rb) {
		if (p.x < rb) d = length(p - vec2(rb, h - rb)) - rb;
		else if (p.x > w - rb) d = length(p - vec2(w - rb, h - rb)) - rb;
	}
	return d;
}
void fragment() {
	float d = sd(lp);
	float aa = max(fwidth(d), 1e-3);
	float cover = clamp(0.5 - d / aa, 0.0, 1.0);
	vec2 uv = lp / box;
	vec4 col;
	if (mode == 0) {
		float t = clamp(uv.y, 0.0, 1.0);
		col = t < mid ? mix(c0, c1, t / mid) : mix(c1, c2, (t - mid) / max(1.0 - mid, 1e-4));
	} else {
		vec4 b = base_c;
		if (use_grain > 0.0) b.rgb *= mix(vec3(1.0), texture(grain, lp / grain_px).rgb, use_grain);
		float t = length((uv - vec2(0.5, 0.4)) / vec2(0.7, 0.6));
		vec4 r = t < 0.78 ? mix(c0, c1, t / 0.78) : mix(c1, c2, clamp((t - 0.78) / 0.22, 0.0, 1.0));
		col = over(b, r);
		if (ground > 0.0) {
			float g = length((uv - vec2(0.5, 1.0 - 0.05 - 0.035)) / vec2(0.28, 0.035));
			col = over(col, vec4(42.0 / 255.0, 36.0 / 255.0, 30.0 / 255.0, 0.3 * clamp(1.0 - g, 0.0, 1.0)));
		}
	}
	if (inner > 0.0) {
		float s = 1.0 - clamp(-d / inner, 0.0, 1.0);
		col = over(col, vec4(inner_c.rgb, inner_c.a * s * s * 0.9));
	}
	if (ring_c.a > 0.0) {
		float b = clamp(min(-d, ring_w + d) / aa + 0.5, 0.0, 1.0);
		col = over(col, vec4(ring_c.rgb, ring_c.a * b));
	}
	COLOR = vec4(col.rgb, col.a * cover) * COLOR;
}
"""


static var _arch_shader: Shader


static func arch(parent: Node, params: Dictionary) -> ColorRect:
	if _arch_shader == null:
		_arch_shader = Shader.new()
		_arch_shader.code = ARCH_SHADER
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = Color.WHITE
	var m := ShaderMaterial.new()
	m.shader = _arch_shader
	for k in params:
		m.set_shader_parameter(k, params[k])
	r.material = m
	r.resized.connect(func(): m.set_shader_parameter("box", r.size))
	parent.add_child(r)
	return r


