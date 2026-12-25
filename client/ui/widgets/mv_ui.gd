extends RefCounted
## Small building blocks of the grimoire look and the helpers every screen uses (web `src/ui/dom.js` + the shared CSS of
## `style.js`): labels in the locale's faces, pictograms, key caps, rules, ornaments, wax seals, serif buttons.
## All sizes are design units (u). Screens: `const U = preload("res://ui/widgets/mv_ui.gd")`, then `U.label(...)`.

const T = preload("res://ui/theme/mv_tok.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const D = preload("res://ui/widgets/mv_draw.gd")
const BLUR = preload("res://ui/theme/mv_blur.gdshader")

## The ui system sets this: a Callable(key, args) -> String (G.t), so widgets work in the gallery and in tests alike.
static var tr_fn: Callable


static func t(key: String, args: Dictionary = {}) -> String:
	if tr_fn.is_valid():
		return tr_fn.call(key, args)
	return key


# ---------------------------------------------------------------------------------------------------------------
# text

## A Label in a role's face. role: "display" | "body". lh = CSS line-height (em). halo = the soft dark halo over 3D.
static func label(parent: Node, text: String, role := "body", size := 15.0, color := T.STAR, weight := 400,
		spacing := 0.0, halo := false, lh := 1.4) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	style_label(l, role, size, color, weight, spacing, halo, lh)
	l.text = text
	if parent:
		parent.add_child(l)
	return l


## Write a name or a heading into a label of the display face: when the serif lacks one of its characters, all of it goes into
## the kai face, as heavy as the serif was. A word in two hands reads badly.
static func write(l: Label, text: String) -> void:
	var serif: FontVariation = l.get_meta("serif") if l.has_meta("serif") else l.get_theme_font("font")
	l.set_meta("serif", serif)
	l.add_theme_font_override("font", serif if MvFonts.whole(text) else MvFonts.kai(int(serif.variation_opentype.get(MvFonts.WGHT, 400)), serif.spacing_glyph))
	l.text = text


static func style_label(l: Control, role := "body", size := 15.0, color := T.STAR, weight := 400, spacing := 0.0,
		halo := false, lh := 1.4) -> void:
	D.style_label(l, role, size, color, weight, spacing, halo, lh)


## A label bound to a locale key: `relabel(root)` re-reads every bound text (language change, rebinding).
static func tlabel(parent: Node, key: String, args = {}, role := "body", size := 15.0, color := T.STAR, weight := 400,
		spacing := 0.0, halo := false, lh := 1.4) -> Label:
	var l := label(parent, "", role, size, color, weight, spacing, halo, lh)
	bind(l, key, args)
	return l


static func bind(l: Control, key: String, args = {}) -> void:
	l.set_meta("tk", key)
	l.set_meta("tp", args)
	l.add_to_group("mv_t")
	l.text = t(key, args.call() if args is Callable else args)


## stop following a key (the text is set by hand from now on)
static func unbind(l: Control) -> void:
	if l.has_meta("tk"):
		l.remove_meta("tk")
		l.remove_meta("tp")
	if l.is_in_group("mv_t"):
		l.remove_from_group("mv_t")


static func relabel(root: Node) -> void:
	for n in root.get_tree().get_nodes_in_group("mv_t"):
		if root.is_ancestor_of(n) and n.has_meta("tk"):
			var a = n.get_meta("tp")
			n.text = t(n.get_meta("tk"), a.call() if a is Callable else a)


# ---------------------------------------------------------------------------------------------------------------
# drawing helpers (mv_draw.gd)

static func hline(ci: CanvasItem, x0: float, x1: float, y: float, h: float, col: Color, fade := 0.2, fade_r := -1.0) -> void:
	D.hline(ci, x0, x1, y, h, col, fade, fade_r)


static func hgrad(ci: CanvasItem, r: Rect2, c0: Color, c1: Color) -> void:
	D.hgrad(ci, r, c0, c1)


static func vgrad(ci: CanvasItem, r: Rect2, c0: Color, c1: Color, c2 = null, mid := 0.5) -> void:
	D.vgrad(ci, r, c0, c1, c2, mid)


static func mask(ci: CanvasItem, name: String, c: Vector2, s: Vector2, col: Color, rot := 0.0) -> void:
	D.mask(ci, name, c, s, col, rot)


static func star(ci: CanvasItem, c: Vector2, sz: float, col: Color, rot := 0.0) -> void:
	D.star(ci, c, sz, col, rot)


static func diamond(ci: CanvasItem, c: Vector2, s: float, c0: Color, c1: Color, rim := Color(0, 0, 0, 0)) -> void:
	D.diamond(ci, c, s, c0, c1, rim)


static func arc(ci: CanvasItem, c: Vector2, r: float, a0: float, a1: float, w: float, col: Color, caps := true) -> void:
	D.arc(ci, c, r, a0, a1, w, col, caps)


# ---------------------------------------------------------------------------------------------------------------
# widgets

## A pictogram (or a 1–2 character glyph in the display face when `name` is not an icon).
class Icon extends Control:
	var name_: String = ""
	var col := Color.WHITE
	var units := 16.0
	var glyph: Label

	func _init(n := "", u := 16.0, c := Color.WHITE) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		units = u
		col = c
		custom_minimum_size = Vector2(u, u)
		size = Vector2(u, u)
		set_icon(n)

	func set_icon(n: String, c = null) -> void:
		if c != null:
			col = c
		name_ = n
		var is_glyph := n != "" and not MvArt.has_icon(n) and n.length() <= 2
		if is_glyph:
			if glyph == null:
				glyph = Label.new()
				glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
				glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				add_child(glyph)
			glyph.visible = true
			glyph.text = n
			glyph.add_theme_font_override("font", MvFonts.display(700, 0.0, units))
			glyph.add_theme_font_size_override("font_size", int(units * 0.95))
			glyph.add_theme_color_override("font_color", col)
			glyph.position = Vector2.ZERO
			glyph.size = Vector2(units, units)
		elif glyph:
			glyph.visible = false
		queue_redraw()

	func set_color(c: Color) -> void:
		if c == col:
			return
		col = c
		if glyph and glyph.visible:
			glyph.add_theme_color_override("font_color", col)
		queue_redraw()

	func _draw() -> void:
		if name_ == "" or (glyph and glyph.visible):
			return
		var s := minf(size.x, size.y)
		draw_texture_rect(MvArt.icon(name_, s, Color.WHITE), Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s)), false,
			Color(1, 1, 1, col.a) if MvArt.painted(name_) else col)


static func icon(parent: Node, name: String, units := 16.0, col := Color.WHITE) -> Icon:
	var i := Icon.new(name, units, col)
	if parent:
		parent.add_child(i)
	return i


## A drawn ornament: star4 | flourish | astrolabe, filling its rect, tinted.
class Mask extends Control:
	var orn := "star4"
	var col := Color.WHITE
	var rot := 0.0

	func _init(o := "star4", c := Color.WHITE) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		orn = o
		col = c

	func _draw() -> void:
		var tex := MvArt.orn(orn, size.x)
		if rot == 0.0:
			draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false, col)
		else:
			draw_set_transform(size * 0.5, rot, Vector2.ONE)
			draw_texture_rect(tex, Rect2(-size * 0.5, size), false, col)


static func mask_node(parent: Node, orn: String, rect: Rect2, col := Color.WHITE) -> Mask:
	var m := Mask.new(orn, col)
	m.position = rect.position
	m.size = rect.size
	if parent:
		parent.add_child(m)
	return m


## `.rule`: a hairline fading at both ends with a four-point star in the middle (ink = the parchment colourway).
class Rule extends Control:
	var ink := false

	func _init(on_paper := false) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		ink = on_paper
		custom_minimum_size = Vector2(20, 11)

	func _draw() -> void:
		var y := size.y * 0.5
		if ink:
			D.hline(self, 0, size.x, y - 0.5, 1.0, Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.6), 0.14)
			D.star(self, Vector2(size.x * 0.5, y), 11, T.BRASS3)
		else:
			D.hline(self, 0, size.x, y - 0.5, 1.0, Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.75), 0.2)
			D.star(self, Vector2(size.x * 0.5, y), 11, T.BRASS2)


static func rule(parent: Node, on_paper := false) -> Rule:
	var r := Rule.new(on_paper)
	if parent:
		parent.add_child(r)
	return r


## `.keycap`: a small night-glass key with a brass hairline (ivory with an ink rim on parchment).
class Keycap extends Control:
	var box: Control
	var lab: Label
	var small := false
	var paper := false

	func _init(text := "", sm := false, on_paper := false) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		small = sm
		paper = on_paper
		box = MvBox.new("keycap_paper" if paper else "keycap", {"radius": Vector4.ONE * (4.0 if small else 5.0)})
		add_child(box)
		lab = Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var fs := 10.5 if small else 11.5
		D.style_label(lab, "display", fs, T.INK if paper else T.STAR, 600, 0.02)
		# it follows the cap: out of the tree a label is as big as the default face wants it, and its words sit askew
		lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(lab)
		set_text(text)

	func set_text(s: String) -> void:
		lab.text = s
		var h := 18.0 if small else 22.0
		var pad := 4.0 if small else 6.0
		# measured with the cap's own face: a label outside the tree would measure in the default theme font
		var f: Font = lab.get_theme_font("font")
		var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, lab.get_theme_font_size("font_size")).x
		var w := maxf(h, ceilf(tw) + pad * 2.0)
		custom_minimum_size = Vector2(w, h)
		size = Vector2(w, h)
		box.size = size


static func keycap(parent: Node, text: String, small := false, on_paper := false) -> Keycap:
	var k := Keycap.new(text, small, on_paper)
	if parent:
		parent.add_child(k)
	return k


## `.seal`: a round wine wax seal with an embossed dashed rim and a character.
class Seal extends Control:
	var lab: Label
	var box: Control

	func _init(text := "", d := 30.0) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(d, d)
		size = Vector2(d, d)
		box = MvBox.new("seal")
		box.size = size
		add_child(box)
		var dash := Control.new()
		dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dash.size = size
		dash.draw.connect(func():
			var r := d * 0.5 - 3.5
			var n := 18
			for i in n:
				var a0 := TAU * i / n
				dash.draw_arc(size * 0.5, r, a0, a0 + TAU / n * 0.5, 4, Color(1, 226 / 255.0, 206 / 255.0, 0.42), 1.0, true))
		add_child(dash)
		lab = Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		D.style_label(lab, "display", d * 0.47, Color("#fbe7d6"), 700)
		lab.add_theme_color_override("font_shadow_color", Color(40 / 255.0, 6 / 255.0, 14 / 255.0, 0.55))
		lab.add_theme_constant_override("shadow_offset_y", -1)
		lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lab.text = text
		add_child(lab)
		pivot_offset = size * 0.5
		rotation = deg_to_rad(-8)


static func seal(parent: Node, text: String, d := 30.0) -> Seal:
	var s := Seal.new(text, d)
	if parent:
		parent.add_child(s)
	return s


## `.btn`: a serif label; a brass underline grows from the centre and a star marks the choice. night = ivory colourway.
class Btn extends Control:
	signal picked
	var lab: Label
	var ic: Control
	var night := false
	var red := false
	var sel := false
	var off := false
	var _k := 0.0          # 0..1 selection animation
	var font_size := 15.0
	var pad := Vector4(20, 7, 18, 8)   # l t r b
	var style := "btn"      # "btn" | "title" (the title menu's left-aligned variant)
	var halo := false       # the dark text halo (on pictures)

	func _init(text := "", icon_name := "", on_night := false, is_red := false, fs := 15.0) -> void:
		night = on_night
		red = is_red
		font_size = fs
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if icon_name != "":
			ic = Icon.new(icon_name, 15.0, T.BRASS2 if night else T.INK)
			add_child(ic)
			ic.modulate.a = 0.85
		lab = Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lab)
		set_text(text)
		mouse_entered.connect(func(): if not off: hovered.emit())
		gui_input.connect(_on_gui)

	signal hovered

	func set_text(s: String) -> void:
		lab.text = s
		_restyle()

	func _restyle() -> void:
		var c := _color()
		D.style_label(lab, "display", font_size, c, 600, 0.12 if style == "btn" else 0.14, halo)
		_layout()

	func _color() -> Color:
		if night:
			if sel and red:
				return Color("#ffc9c4")
			return Color("#fffaf0") if sel else (T.STAR if style == "btn" else Color(1, 247 / 255.0, 232 / 255.0, 0.86))
		return T.WINE if (sel and red) else T.INK

	func _layout() -> void:
		var x := pad.x
		var ls := lab.get_minimum_size()
		var h := maxf(ls.y, 15.0) + pad.y + pad.w
		if custom_minimum_size.y > h:
			h = custom_minimum_size.y
		var mid := (h + (pad.y - pad.w if style == "title" else 0.0)) * 0.5
		if ic:
			ic.position = Vector2(x, mid - ic.size.y * 0.5)
			x += ic.size.x + 8.0
		lab.position = Vector2(x, mid - ls.y * 0.5)
		lab.size = ls
		var w := maxf(custom_minimum_size.x, x + ls.x + pad.z)
		_nat = Vector2(w, h)
		size = _nat
		update_minimum_size()      # containers (HBox rows) size it like any control
		queue_redraw()

	var _nat := Vector2.ZERO

	func _get_minimum_size() -> Vector2:
		return _nat

	# a label measured before it is in the tree uses the default theme font: measure again once it is
	func _ready() -> void:
		_layout()

	func set_sel(on: bool) -> void:
		if sel == on:
			return
		sel = on
		lab.add_theme_color_override("font_color", _color())
		var tw := create_tween()
		tw.tween_property(self, "_k", 1.0 if on else 0.0, 0.24 if on else 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_callback(queue_redraw)

	func _process(_dt: float) -> void:
		if (_k > 0.001 and _k < 0.999):
			queue_redraw()

	func _on_gui(e: InputEvent) -> void:
		if off:
			return
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			picked.emit()

	func _draw() -> void:
		var k := _k
		if style == "title":
			# Slim night leaves, open at the right so the illustration shows through.
			var face := Rect2(0, 2, size.x, size.y - 4)
			D.hgrad(self, face, Color("#0a1934a9").lerp(Color("#1b5058fa"), k), Color("#0c193300"))
			var mid := Vector2(18, size.y * 0.5)
			draw_rect(Rect2(0, 2, 2, size.y - 4), T.a(T.BRASS2, 0.24 + 0.76 * k))
			if k > 0.001:
				var gleam := T.a(T.BRASS2, k)
				D.hgrad(self, Rect2(0, 2, size.x * k, 1), gleam, Color.TRANSPARENT)
				D.hgrad(self, Rect2(0, size.y - 3, size.x * k, 1), gleam, Color.TRANSPARENT)
				D.star(self, mid, 14 * k, gleam)
			return
		if k <= 0.001:
			return
		var bg := Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.1) if night else Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.1)
		draw_rect(Rect2(Vector2.ZERO, size), T.a(bg, bg.a * k))
		var lc := (Color("#e08490") if night else T.WINE2) if red else (T.BRASS2 if night else T.BRASS3)
		var x0 := 16.0
		var x1 := size.x - 14.0
		var mid := (x0 + x1) * 0.5
		var half := (x1 - x0) * 0.5 * k
		D.hline(self, mid - half, mid + half, size.y - 4.5, 1.5, lc, 0.25)
		var sc := (Color("#e08490") if night else T.WINE) if red else (T.BRASS2 if night else T.BRASS3)
		D.star(self, Vector2(4 + 5 - 3 * (1.0 - k), size.y * 0.5), 10 * (0.5 + 0.5 * k), T.a(sc, k))


static func button(parent: Node, text: String, icon_name := "", night := false, red := false, fs := 15.0) -> Btn:
	var b := Btn.new(text, icon_name, night, red, fs)
	if parent:
		parent.add_child(b)
	return b


## The same button for a thumb: at least `least` large, with a rim that shows where to press.
static func thumb(b: Btn, least: Vector2) -> void:
	b.custom_minimum_size = b.size.max(least)
	b.pad.x = (b.custom_minimum_size.x - b.lab.get_minimum_size().x) * 0.5
	b.set_text(b.lab.text)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(1)
	sb.bg_color = Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.10)
	sb.border_color = T.a(T.BRASS3, 0.6)
	var rim := drawer(b, Rect2(Vector2.ZERO, b.size), func(ci: CanvasItem): ci.draw_style_box(sb, Rect2(Vector2.ZERO, b.size)))
	rim.show_behind_parent = true


## A Control that calls `fn(ci)` to draw itself (one-off ornaments).
class Draw extends Control:
	var fn: Callable

	func _init(f: Callable = Callable()) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		fn = f

	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


static func drawer(parent: Node, rect: Rect2, fn: Callable) -> Draw:
	var d := Draw.new(fn)
	d.position = rect.position
	d.size = rect.size
	if parent:
		parent.add_child(d)
	return d


## A plain full-rect Control layer (pointer events pass through).
static func layer(parent: Node, name := "") -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if name != "":
		c.name = name
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if parent:
		parent.add_child(c)
	return c


## A line of text with key caps inside (web dom.js hintLine): G.t(key) with each {slot} of `caps` drawn as caps.
## caps: {slot: label | [labels]}. Fills `box` (an HBoxContainer; made when null) afresh and returns it — call it again
## from relabel(). The caps sit 4u from the words (web `.hint .keycap { margin: 0 4u }`).
static func hint_line(box: HBoxContainer, key: String, caps: Dictionary, size := 13.0, color := T.INK2, on_paper := true,
		small := true, spacing := 0.06) -> HBoxContainer:
	if box == null:
		box = HBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 0)
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var order: Array = caps.keys()
	var marks := {}
	for i in order.size():
		marks[order[i]] = String.chr(0xE000 + i)
	var s := t(key, marks)
	var buf := ""
	for ch in s:
		var idx := ch.unicode_at(0) - 0xE000
		if idx >= 0 and idx < order.size():
			if buf != "":
				_hint_text(box, buf, size, color, spacing)
				buf = ""
			var v = caps[order[idx]]
			for l in (v if v is Array else [v]):
				_hint_gap(box)
				var k := Keycap.new(str(l), small, on_paper)
				k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				box.add_child(k)
				_hint_gap(box)
		else:
			buf += ch
	if buf != "":
		_hint_text(box, buf, size, color, spacing)
	return box


static func _hint_text(box: Node, s: String, size: float, color: Color, spacing: float) -> void:
	var l := label(box, s, "body", size, color, 400, spacing, false, 1.5)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


static func _hint_gap(box: Node) -> void:
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.custom_minimum_size = Vector2(4, 1)
	box.add_child(g)


## "1 时 20 分" from seconds (web dom.js fmtTime).
static func fmt_time(sec: float) -> String:
	var m := int(floor(sec / 60.0))
	if m < 1:
		return t("ui.time.zero")
	var h := m / 60
	return t("ui.time.hm", {"h": h, "m": m % 60}) if h > 0 else t("ui.time.m", {"m": m})


## The web's backdrop blur under a modal (blur(3px)): a fresh copy of the screen, then a full-rect blur of it. Add it as
## the first child of the modal's full-rect root so the veil and the card draw over it; the root's fade fades it too.
static func backdrop_blur(parent: Control, sigma_u := 3.0) -> Control:
	var bb := BackBufferCopy.new()
	bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	parent.add_child(bb)
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = BLUR
	mat.set_shader_parameter("sigma_u", sigma_u)
	r.material = mat
	parent.add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


## Defer until containers finish sizing. A tab switch, new page or
## key rebind can replace the selected row while layout is pending.
static func reveal(scroll, row) -> void:
	if is_instance_valid(scroll) and is_instance_valid(row) and scroll.is_ancestor_of(row) and scroll.is_inside_tree():
		scroll.ensure_control_visible(row)


## Turn wrapping on for a label that already holds its text. Label keeps its cached one-line minimum width when only
## autowrap_mode changes, so a later `size = …` would be clamped back to the unwrapped width: refresh it here.
## The mode that knows where a line may end: no full stop, question mark or closing bracket stands alone on the next one.
static func wrap(l: Control, mode := TextServer.AUTOWRAP_WORD_SMART) -> void:   # Label | RichTextLabel
	l.autowrap_mode = mode
	l.update_minimum_size()
