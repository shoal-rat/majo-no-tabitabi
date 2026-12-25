extends Control
## Ceremonies (web `src/ui/ceremony.js`):
##   learn_spell(o)  the reveal of a new magic / art — starlight rays, the brass astrolabe round the element's ring, the
##                   pictogram, the faint glyph behind, the serif name over a flourish, the line under it. Awaitable;
##                   calls queue one after another. The world is paused (menu mode) while it is up.
##   show_ending(d)  story lines (vertical clause columns), the 「终」 seal, then the credits roll; awaitable, leaves
##                   G.mode = "ending" (the caller decides what follows).
##   roll_credits(o) the credits roll on its own (o.at 0..1 jumps to that point of it; the gallery, a credits entry).
## All timings are the web transitions, played on the real clock from the modal's update.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")
const FX = preload("res://ui/screens/foes.gd")

const EASE := Vector4(0.2, 0.8, 0.2, 1.0)
const CSS := Vector4(0.25, 0.1, 0.25, 1.0)
const RING_IN := Vector4(0.2, 1.3, 0.3, 1.0)
const ICO_IN := Vector4(0.2, 1.4, 0.3, 1.0)
const FLOURISH := Vector4(0.3, 0.8, 0.3, 1.0)
const STAMP := Vector4(0.3, 1.5, 0.5, 1.0)
const IN_OUT := Vector4(0.42, 0.0, 0.58, 1.0)
const STAR_C := Color(1, 247 / 255.0, 232 / 255.0)
## vertical writing: punctuation turns to its upright presentation form
const VERT := {"，": "︐", "、": "︑", "。": "︒", "：": "︓", "；": "︔", "！": "︕", "？": "︖", "…": "︙", "—": "︱",
	"「": "﹁", "」": "﹂", "『": "﹃", "』": "﹄", "（": "︵", "）": "︶", "《": "︽", "》": "︾"}

const GRAD_SHADER := """
shader_type canvas_item;
// css background-clip: text with linear-gradient(180deg, #fffbf2 28%, #f2dfac 74%, #cfa961) over the line box
uniform float h = 74.4;
varying float yy;
void vertex() { yy = VERTEX.y; }
void fragment() {
	float t = clamp(yy / h, 0.0, 1.0);
	vec3 a = vec3(1.0, 0.984, 0.949);
	vec3 b = vec3(0.949, 0.875, 0.675);
	vec3 c = vec3(0.812, 0.663, 0.380);
	vec3 col = t < 0.28 ? a : (t < 0.74 ? mix(a, b, (t - 0.28) / 0.46) : mix(b, c, (t - 0.74) / 0.26));
	COLOR = vec4(col, COLOR.a);
}
"""

signal _learn_free
signal _revealed
signal _ended

var ui
## web G.ui.ceremonyActive: > 0 while a reveal owns her (the wardrobe refuses a change of clothes)
var ceremony_active := 0
var _learn_busy := false
var L = null      # the reveal on screen
var E = null      # the ending / roll on screen


func setup(u) -> void:
	ui = u


static func sfx(id: String, vol := 1.0) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(id, {"vol": vol})


# ---------------------------------------------------------------------------------------------------------------
# shared pieces (shop.gd uses them too)

## web hintLine: the translated line with key caps where its {placeholders} are. caps: {name: label or [labels]}
static func hint_line(parent: Node, key: String, caps: Dictionary, size := 13.0, color := STAR_C, spacing := 0.14,
		on_paper := false, cap_margin := 5.0) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	if parent:
		parent.add_child(box)
	fill_hint(box, key, caps, size, color, spacing, on_paper, cap_margin)
	return box


static func fill_hint(box: HBoxContainer, key: String, caps: Dictionary, size := 13.0, color := STAR_C, spacing := 0.14,
		on_paper := false, cap_margin := 5.0) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var marks := {}
	var order := []
	var i := 0
	for k in caps:
		marks[k] = String.chr(0xE000 + i)
		order.append(k)
		i += 1
	var s := G.t(key, marks)
	var buf := ""
	for ch in s:
		var idx := ch.unicode_at(0) - 0xE000
		if idx >= 0 and idx < order.size():
			if buf != "":
				U.label(box, buf, "body", size, color, 400, spacing, false, 1.4)
				buf = ""
			var labels = caps[order[idx]]
			for l in (labels if labels is Array else [labels]):
				_gap(box, cap_margin)
				var kc := U.keycap(box, str(l), true, on_paper)
				kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				_gap(box, cap_margin)
		else:
			buf += ch
	if buf != "":
		U.label(box, buf, "body", size, color, 400, spacing, false, 1.4)


static func _gap(box: Node, w: float) -> void:
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.custom_minimum_size = Vector2(w, 0)
	box.add_child(g)


## web `.seal` at any size: the wine wax disc, a dashed rim `inset` in (width bw), the character, turned −8°
static func seal(parent: Node, text: String, d: float, fs: float, inset := 3.0, bw := 1.0) -> Control:
	var s := Control.new()
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.size = Vector2(d, d)
	s.custom_minimum_size = s.size
	if parent:
		parent.add_child(s)
	var box := MvBox.make(s, "seal", Rect2(0, 0, d, d))
	box.set_param("inner", d * 0.14)
	U.drawer(s, Rect2(0, 0, d, d), func(ci):
		var r := d * 0.5 - inset - bw * 0.5
		var n := maxi(12, int(TAU * r / (bw * 5.0)))
		for i in n:
			var a0 := TAU * i / n
			ci.draw_arc(Vector2(d, d) * 0.5, r, a0, a0 + TAU / n * 0.5, 4, Color(1, 226 / 255.0, 206 / 255.0, 0.42), bw, true))
	var lab := U.label(s, text, "display", fs, Color("#fbe7d6"), 700, 0.0, false, 1.0)
	lab.add_theme_color_override("font_shadow_color", Color(40 / 255.0, 6 / 255.0, 14 / 255.0, 0.55))
	lab.add_theme_constant_override("shadow_offset_y", -1)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab.position = Vector2.ZERO
	lab.size = s.size
	s.pivot_offset = s.size * 0.5
	s.rotation = deg_to_rad(-8)
	return s


static func _full(parent: Node, stop := true) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_STOP if stop else Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static func _stars(parent: Node, alpha: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = MvArt.stars()
	tr.stretch_mode = TextureRect.STRETCH_TILE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.modulate.a = alpha
	parent.add_child(tr)
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return tr


## a centred label column helper: returns the label (width w, centred in `parent_w`)
static func _cl(parent: Node, text: String, role: String, fs: float, col: Color, wt: int, sp: float, lh: float, y: float,
		parent_w: float, w := -1.0) -> Label:
	var l := U.label(parent, text, role, fs, col, wt, sp, false, lh)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if w > 0.0:
		U.wrap(l, TextServer.AUTOWRAP_WORD_SMART)
		l.size = Vector2(w, 0)
		l.position = Vector2((parent_w - w) * 0.5, y)
		l.size = Vector2(w, l.get_minimum_size().y)
	else:
		var s := l.get_minimum_size()
		l.position = Vector2((parent_w - s.x) * 0.5, y)
		l.size = s
	return l


# ---------------------------------------------------------------------------------------------------------------
# learn_spell

## Reveals queue up: a second call waits for the first to be dismissed.
func learn_spell(o: Dictionary = {}) -> void:
	while _learn_busy:
		await _learn_free
	_learn_busy = true
	_reveal_one(o)
	await _revealed
	_learn_busy = false
	_learn_free.emit()


func _reveal_one(o: Dictionary) -> void:
	# an art (guard / shikigami / kinkan / charm / broom / wings) carries an element for its tint only
	var id := str(o.get("id", ""))
	var oel := str(o.get("element", ""))
	var is_art := id != "" and not T.ELEMENTS.has(id)
	var el_id := ""
	if not is_art:
		el_id = oel if T.ELEMENTS.has(oel) else (id if T.ELEMENTS.has(id) else "")
	var col := Color("#ffd890")
	if el_id != "":
		col = T.EL_COLOR[el_id]
	elif is_art and T.ELEMENTS.has(oel) and oel != "sun":
		col = T.EL_COLOR[oel]
	ui.enter_menu_mode()
	ceremony_active += 1
	ui.prompt("")
	var R := _full(self)
	var l := {"R": R, "t": 0.0, "out": -1.0, "done": false, "col": col, "el": el_id}
	L = l
	# backdrop: radial at 50 % 38 % (circle, farthest corner) + the starfield at .55
	l.bg = MvBox.make(R, "", Rect2(), {"fill_kind": 2, "fill0": Color(30 / 255.0, 42 / 255.0, 80 / 255.0, 0.55),
		"fill1": Color(8 / 255.0, 11 / 255.0, 24 / 255.0, 0.9), "fill2": Color(4 / 255.0, 6 / 255.0, 14 / 255.0, 0.96), "fill_mid": 0.6,
		"rad_center": Vector2(0.5, 0.38)})
	_stars(R, 0.55)
	# rays: 900u, 3° of brass every 15°, faded out from 18 % to 68 % of the corner distance, one turn a minute
	l.rays = U.drawer(R, Rect2(0, 0, 900, 900), func(ci): _draw_rays(ci))
	l.rays.pivot_offset = Vector2(450, 450)
	var gid := el_id if el_id != "" else id
	l.ghost = null
	if G.has_text("ui.glyph." + gid):
		l.ghost = U.label(R, G.t("ui.glyph." + gid), "display", 500, col, 700, 0.0, false, 1.0)
	l.emb = Control.new()
	l.emb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(l.emb)
	l.enso = U.mask_node(l.emb, "astrolabe", Rect2(-175, -175, 350, 350), T.BRASS2)
	l.enso.pivot_offset = Vector2(175, 175)
	l.ring = U.drawer(l.emb, Rect2(-240, -240, 480, 480), func(ci): _draw_ring(ci, col))
	l.ring.pivot_offset = Vector2(240, 240)
	l.ico = Control.new()
	l.ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.ico.position = Vector2(-60, -60)
	l.ico.size = Vector2(120, 120)
	l.ico.pivot_offset = Vector2(60, 60)
	l.emb.add_child(l.ico)
	# drop-shadow 0 0 16u var(--lc)
	U.drawer(l.ico, Rect2(0, 0, 120, 120), func(ci): FX.glow(ci, Vector2(60, 60), 38.0, 34.0, T.a(col, 0.45)))
	var ic_name := str(o.get("icon", "")) if str(o.get("icon", "")) != "" else (gid if gid != "" else "spells")
	var icn := U.icon(l.ico, ic_name, 84, col)
	icn.position = Vector2(18, 18)
	# the text under the emblem
	l.tx = Control.new()
	l.tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(l.tx)
	l.kick = HBoxContainer.new()
	l.kick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.kick.add_theme_constant_override("separation", 14)
	l.tx.add_child(l.kick)
	var kline := func(flip: bool):
		var d := U.drawer(l.kick, Rect2(0, 0, 60, 1), func(ci):
			var c0 := T.a(T.BRASS2, 0.0)
			U.hgrad(ci, Rect2(0, ci.size.y * 0.5 - 0.5, 60, 1), T.BRASS2 if flip else c0, c0 if flip else T.BRASS2))
		d.custom_minimum_size = Vector2(60, 14)
	kline.call(false)
	U.tlabel(l.kick, "ui.learn.kicker" if el_id != "" else "ui.learn.kickerArt", {}, "display", 14, T.BRASS2, 600, 0.5, false, 1.0)
	_gap(l.kick, 0.0)   # css margin-right −.5em on the kicker eats its trailing spacing (below)
	kline.call(true)
	l.name_glow = MvBox.make(l.tx, "", Rect2(), {"fill_kind": 2, "fill0": T.a(col, 0.26), "fill1": T.a(col, 0.0), "fill_end": 1.0})
	l.name = U.label(l.tx, str(o.get("name", "")) if str(o.get("name", "")) != "" else (G.t("core.element." + el_id) if el_id != "" else ""),
		"display", 56, Color("#fffaf0"), 700, 0.16, false, 1.2)
	l.name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.name.add_theme_constant_override("shadow_offset_y", 3)
	l.name.add_theme_constant_override("shadow_outline_size", 8)
	l.flo = U.drawer(l.tx, Rect2(0, 0, 340, 22), func(ci): _draw_flourish(ci, l))
	l.desc = null
	if str(o.get("desc", "")) != "":
		l.desc = U.label(l.tx, str(o.desc), "body", 16.5, STAR_C, 400, 0.05, false, 1.9)
		l.desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		U.wrap(l.desc, TextServer.AUTOWRAP_WORD_SMART)
		l.desc.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		l.desc.add_theme_constant_override("shadow_offset_y", 1)
		l.desc.add_theme_constant_override("shadow_outline_size", 3)
	l.go = hint_line(R, "ui.learn.continue", {"key": ui.input.key_label("confirm" if ui.touch != null else "interact") if ui.input else "E"}, 14,
		Color(1, 247 / 255.0, 232 / 255.0, 0.7), 0.14, false, 6.0)
	l.go.modulate.a = 0.0
	R.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and l.t > 1.0:
			_finish_reveal(l))
	R.resized.connect(func(): _layout_reveal(l))
	_layout_reveal(l)
	sfx("learn")
	sfx("ui_open", 0.8)
	for sname in ["sky", "env"]:
		var sk = G.sys(sname)
		if sk and sk.has_method("flash"):
			sk.flash(col, 0.4)
			break
	l.modal = {"node": R, "update": func(rdt): _update_reveal(l, rdt)}
	ui.push_modal(l.modal)
	_apply_reveal(l)


func _layout_reveal(l: Dictionary) -> void:
	var R: Control = l.R
	var s := R.size
	var dw := minf(620.0, s.x - 80.0)
	if l.desc:
		l.desc.size = Vector2(dw, 0)
		l.desc.size = Vector2(dw, l.desc.get_minimum_size().y)
	# all of it moves up a little for a description of several lines: the key at the bottom stays clear of it
	var cy := minf(s.y * 0.38, s.y - 92.0 - 188.0 - 135.2 - (l.desc.size.y if l.desc else 0.0))
	# circle, farthest corner from (50 %, 38 %): radius → fractions of the box
	var fc := Vector2(s.x * 0.5, s.y * 0.62).length()
	l.bg.position = Vector2.ZERO
	l.bg.size = s
	l.bg.set_param("rad_size", Vector2(fc / s.x, fc / s.y))
	l.rays.position = Vector2(s.x * 0.5 - 450, cy - 450)
	l.emb.position = Vector2(s.x * 0.5, cy)
	if l.ghost:
		var gs: Vector2 = l.ghost.get_minimum_size()
		l.ghost.size = gs
		l.ghost.position = Vector2(s.x * 0.5 - gs.x * 0.5, cy - gs.y * 0.54)
	# text column from 38 % + 188u
	var ty := cy + 188.0
	l.tx.position = Vector2(0, ty)
	l.tx.size = Vector2(s.x, 300)
	var ks: Vector2 = l.kick.get_combined_minimum_size()
	var kick_sp := 14.0 * 0.5   # the label's trailing letter-spacing (margin-right −.5em)
	l.kick.size = ks
	l.kick.position = Vector2((s.x - ks.x + kick_sp) * 0.5, 0)
	var y := 14.0 + 14.0
	var ns: Vector2 = l.name.get_minimum_size()
	l.name.size = ns
	l.name.position = Vector2((s.x - ns.x + 56 * 0.16) * 0.5, y)
	l.name_glow.position = Vector2(s.x * 0.5 - ns.x * 0.5 - 30, y - 18)
	l.name_glow.size = Vector2(ns.x + 60, ns.y + 36)
	# ::after flourish: bottom −6u of the name box (56 × 1.2 + padding 18u)
	var nb := y + 67.2 + 18.0
	l.flo.position = Vector2(s.x * 0.5 - 170, nb + 6.0 - 22.0)
	y = nb
	if l.desc:
		l.desc.position = Vector2((s.x - dw) * 0.5, y + 22.0)
	var gs2: Vector2 = l.go.get_combined_minimum_size()
	l.go.size = gs2
	l.go.position = Vector2((s.x - gs2.x) * 0.5, s.y - 48.0 - 22.0)


func _draw_rays(ci: Control) -> void:
	var c := Vector2(450, 450)
	var R := 450.0 * sqrt(2.0)          # farthest corner of the 900u box
	var r1 := R * 0.18
	var r2 := minf(R * 0.68, 450.0)    # clipped by the round box (border-radius 50 %)
	var col := Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.15)
	var fade2 := 1.0 - (r2 - r1) / (R * 0.68 - r1)
	for i in 24:
		var a0 := deg_to_rad(i * 15.0 - 90.0)
		var a1 := a0 + deg_to_rad(3.0)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		ci.draw_polygon(PackedVector2Array([c, c + d0 * r1, c + d1 * r1]), PackedColorArray([col, col, col]))
		ci.draw_polygon(PackedVector2Array([c + d0 * r1, c + d0 * r2, c + d1 * r2, c + d1 * r1]),
			PackedColorArray([col, T.a(col, col.a * fade2), T.a(col, col.a * fade2), col]))


func _draw_ring(ci: Control, lc: Color) -> void:
	var c := Vector2(240, 240)
	# box-shadow 0 0 90u 20u color-mix(lc 40 %, transparent): a soft halo round the 120u disc
	var g := T.a(lc, 0.4)
	FX.disc(ci, c, [[95.0, T.a(g, 0.34)], [140.0, T.a(g, 0.2)], [185.0, T.a(g, 0.065)], [232.0, T.a(g, 0.0)]], 72)
	# radial-gradient(circle, #0c1124 0, #172142 60 %, lc 63.5 %, #fff6dc 66 %, lc 68.5 %, brass 0 79 %) over a 240u box
	var F := 120.0 * sqrt(2.0)
	var edge := lc.lerp(Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.0), (120.0 - F * 0.685) / (F * 0.79 - F * 0.685))
	FX.disc(ci, c, [[0.0, Color("#0c1124")], [F * 0.6, Color("#172142")], [F * 0.635, lc], [F * 0.66, Color("#fff6dc")],
		[F * 0.685, lc], [119.4, edge], [120.4, T.a(edge, 0.0)]], 96)


func _draw_flourish(ci: Control, l: Dictionary) -> void:
	# linear-gradient(90deg, brass, #fff3d0 50 %, brass) through the flourish mask, revealed from the centre outwards
	var k: float = FX.tw(l.t, 1.7, 0.7, FLOURISH)
	if k <= 0.0:
		return
	var tex := MvArt.orn("flourish", 340)
	var ts := Vector2(tex.get_width(), tex.get_height())
	var n := 24
	for i in n:
		var x0 := 340.0 * i / n
		var x1 := 340.0 * (i + 1) / n
		var lo := 170.0 - 170.0 * k
		var hi := 170.0 + 170.0 * k
		var a := maxf(x0, lo)
		var b := minf(x1, hi)
		if b <= a:
			continue
		var m := ((a + b) * 0.5) / 340.0
		var col: Color = T.BRASS.lerp(Color("#fff3d0"), 1.0 - absf(m - 0.5) * 2.0)
		ci.draw_texture_rect_region(tex, Rect2(a, 0, b - a, 22), Rect2(a / 340.0 * ts.x, 0, (b - a) / 340.0 * ts.x, ts.y), col)


func _apply_reveal(l: Dictionary) -> void:
	var t: float = l.t
	var R: Control = l.R
	if l.out >= 0.0:
		R.modulate.a = 1.0 - FX.tw(l.out, 0.0, 0.5)
	else:
		R.modulate.a = FX.tw(t, 0.0, 0.45)
	l.rays.modulate.a = FX.tw(t, 0.3, 1.5)
	l.rays.rotation = fmod(t / 60.0, 1.0) * TAU
	l.ring.modulate.a = FX.tw(t, 0.15, 0.5)
	l.ring.scale = Vector2.ONE * lerpf(0.2, 1.0, FX.tw(t, 0.15, 1.0, RING_IN))
	l.enso.modulate.a = 0.75 * FX.tw(t, 0.3, 1.0)
	var ek := FX.tw(t, 0.3, 1.6, EASE)
	l.enso.rotation = deg_to_rad(lerpf(-90.0, 0.0, ek))
	l.enso.scale = Vector2.ONE * lerpf(0.8, 1.0, ek)
	l.ico.modulate.a = FX.tw(t, 0.7, 0.4)
	l.ico.scale = Vector2.ONE * lerpf(1.6, 1.0, FX.tw(t, 0.7, 0.7, ICO_IN))
	if l.ghost:
		l.ghost.modulate.a = 0.06 * FX.tw(t, 0.4, 2.0)
	l.kick.modulate.a = FX.tw(t, 1.0, 0.8)
	var nk := FX.tw(t, 1.15, 1.0)
	l.name.modulate.a = nk
	l.name_glow.modulate.a = nk
	if l.desc:
		l.desc.modulate.a = 0.94 * FX.tw(t, 2.0, 1.0)
	if t > 1.6:
		var on := clampf((t - 1.6) / 0.6, 0.0, 1.0)
		var ph := fposmod(t - 1.6, 2.0) / 2.0
		l.go.modulate.a = on * (1.0 - 0.55 * FX.bez(ph * 2.0 if ph < 0.5 else 2.0 - ph * 2.0, IN_OUT))
	if t < 2.6:
		l.flo.queue_redraw()


func _update_reveal(l: Dictionary, rdt: float) -> void:
	l.t += rdt
	if l.get("hold", -1.0) >= 0.0:
		l.t = l.hold
	_apply_reveal(l)
	var inp = ui.input
	if l.t > 1.6 and inp and (inp.confirm() or inp.cancel()):
		_finish_reveal(l)
	if inp:
		inp.eat()


func _finish_reveal(l: Dictionary) -> void:
	if l.done:
		return
	l.done = true
	ui.pop_modal(l.modal)
	sfx("ui_select", 0.7)
	l.out = 0.0
	var R: Control = l.R
	R.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := R.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_method(func(v): l.out = v; _apply_reveal(l), 0.0, 0.52, 0.52)
	tw.tween_callback(R.queue_free)
	ui.leave_menu_mode()
	ceremony_active = maxi(0, ceremony_active - 1)
	_stage_heroine(l.el)
	if L == l:
		L = null
	_revealed.emit()


## After a reveal: the heroine prays, then tries the new element's gesture (an art reveal only prays).
func _stage_heroine(el_id: String) -> void:
	var P = G.sys("player")
	if P == null or not P.has_method("play_action"):
		return
	if str(FX.P(P, ["state"], "ground")) != "ground" or FX.P(P, ["on_broom", "onBroom"], false):
		return
	if ui.talking:
		return
	var cast := ("cast_" + el_id) if el_id != "" else ""
	P.play_action("pray", {"lock": 0.9, "face_aim": false, "on_done": (func():
		if cast != "" and str(FX.P(P, ["state"], "")) == "ground" and FX.N(P, ["speed"], 0.0) < 1.0:
			P.play_action(cast, {"face_aim": false})) if cast != "" else Callable()})


# ---------------------------------------------------------------------------------------------------------------
# ending + credits roll

## {lines | text, title, stats (default true), credits: [extra lines], vertical}. Leaves G.mode = "ending".
func show_ending(d: Dictionary = {}) -> void:
	ui.prompt("")
	ui.boss_bar({})
	ui.struggle({})
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	G.mode = "ending"
	var lines := []
	if d.get("lines") is Array:
		lines = d.lines.duplicate()
	elif str(d.get("text", "")) != "":
		lines = [str(d.text)]
	var vflag = G.raw("ui.layout.vertical")
	var vertical: bool = bool(d.get("vertical", true if vflag == null else bool(vflag)))
	_open_end(d, lines, vertical, "lines", 0.0, false)
	await _ended


## The credits roll on its own; o.at (0..1) starts at that point of the roll; o.hold keeps it still (gallery).
func roll_credits(o: Dictionary = {}) -> void:
	var menu: bool = G.mode != "ending"
	if menu:
		ui.enter_menu_mode()
	_open_end({"stats": o.get("stats", true), "title": o.get("title", "")}, [], false, "roll", clampf(float(o.get("at", 0.0)), 0.0, 1.0), bool(o.get("hold", false)))
	E.menu = menu
	await _ended


func _open_end(d: Dictionary, lines: Array, vertical: bool, phase: String, at: float, hold: bool) -> void:
	if E != null:
		_close_end(E, true)
	var R := _full(self)
	var e := {"R": R, "d": d, "lines": lines, "vertical": vertical, "phase": phase, "i": -1, "timer": 0.0, "t": 0.0,
		"y": 0.0, "roll_h": 0.0, "done": false, "out": -1.0, "line_k": 0.0, "line_on": false, "show_in": -1.0,
		"fin_t": -1.0, "hold": hold, "menu": false, "hint": ""}
	E = e
	e.bg = MvBox.make(R, "", Rect2(), {"fill_kind": 2, "fill0": Color("#121a33"), "fill1": Color("#07090f"), "fill_end": 0.7,
		"rad_center": Vector2(0.5, 0.3), "rad_size": Vector2(0.5 * sqrt(2.0), 0.7 * sqrt(2.0))})
	e.bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stars(R, 0.8)
	# the story line (horizontal label or vertical columns)
	e.line = U.label(R, "", "display", 24, Color("#f6efe0"), 500, 0.1, false, 2.1)
	e.line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	U.wrap(e.line, TextServer.AUTOWRAP_WORD_SMART)
	e.line.add_theme_color_override("font_shadow_color", Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.06))
	e.line.add_theme_constant_override("shadow_outline_size", 6)
	e.line.modulate.a = 0.0
	e.vcols = Control.new()
	e.vcols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.vcols.modulate.a = 0.0
	R.add_child(e.vcols)
	# 「终」
	e.fin = seal(R, G.t("ui.ending.fin"), 132, 60, 9.0, 2.0)
	e.fin.modulate.a = 0.0
	# the roll (built when its phase begins)
	e.roll = null
	e.go = hint_line(R, "ui.ending.continue", {"key": ui.input.code_label("Enter" if ui.touch != null else "Space") if ui.input else "Space"}, 13,
		Color(1, 247 / 255.0, 232 / 255.0, 0.7), 0.14, false, 5.0)
	e.go.modulate.a = 0.8
	e.hint = "ui.ending.continue"
	R.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			e.click = true
			if e.phase == "end" and e.timer > 1.0:
				_close_end(e, false))
	R.resized.connect(func(): _layout_end(e))
	e.modal = {"node": R, "update": func(rdt): _update_end(e, rdt)}
	ui.push_modal(e.modal)
	if phase == "roll":
		e.line.visible = false
		_build_roll(e)
		_hint(e, "ui.ending.skip")
		e.y = at * _roll_end(e)
	_layout_end(e)
	_apply_end(e)


func _hint(e: Dictionary, key: String) -> void:
	if e.hint == key:
		return
	e.hint = key
	fill_hint(e.go, key, {"key": ui.input.code_label("Enter" if ui.touch != null and key == "ui.ending.continue" else "Space") if ui.input else "Space"}, 13, Color(1, 247 / 255.0, 232 / 255.0, 0.7), 0.14, false, 5.0)
	_layout_end(e)


func _layout_end(e: Dictionary) -> void:
	var s: Vector2 = e.R.size
	var gs: Vector2 = e.go.get_combined_minimum_size()
	e.go.size = gs
	e.go.position = Vector2((s.x - gs.x) * 0.5, s.y - 26.0 - 22.0)
	e.fin.position = Vector2(s.x * 0.5 - 66, s.y * 0.46 - 66)
	var lw := minf(900.0, s.x - 40.0)
	e.line.size = Vector2(lw, 0)
	e.line.size = Vector2(lw, e.line.get_minimum_size().y)
	e.line.position = Vector2((s.x - lw) * 0.5, (s.y - e.line.size.y) * 0.5)
	var vs: Vector2 = e.vcols.size
	e.vcols.position = Vector2((s.x - vs.x) * 0.5, (s.y - vs.y) * 0.5)
	if e.roll:
		e.roll.size.x = s.x
		_place_roll(e)


func _set_line(e: Dictionary, str_: String) -> void:
	# vertical writing: every clause becomes its own column (when the clauses are short enough to stand)
	var brk := str(G.raw("ui.layout.clauseBreak")) if G.raw("ui.layout.clauseBreak") != null else ""
	var cols := [str_]
	if brk != "":
		cols = []
		var buf := ""
		for ch in str_:
			buf += ch
			if brk.contains(ch) or ch == "\n":
				cols.append(buf.replace("\n", ""))
				buf = ""
		if buf != "":
			cols.append(buf)
	var v: bool = e.vertical and cols.size() <= 6
	if v:
		for c in cols:
			if c.length() > 16:
				v = false
	for c in e.vcols.get_children():
		e.vcols.remove_child(c)
		c.queue_free()
	e.is_v = v
	if v:
		# writing-mode: vertical-rl, 27u, line-height 2.4 (a column every 64.8u), letter-spacing .1em; right to left
		var cw := 27.0 * 2.4
		var adv := 27.0 * 1.1
		var maxn := 0
		for c in cols:
			maxn = maxi(maxn, c.length())
		var w := cw * cols.size()
		for ci in cols.size():
			var x := w - cw * (ci + 1)
			var chars: String = cols[ci]
			for j in chars.length():
				var ch: String = chars[j]
				var l := U.label(e.vcols, VERT.get(ch, ch), "display", 27, Color("#f6efe0"), 500, 0.0, false, 1.0)
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				l.add_theme_color_override("font_shadow_color", Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.06))
				l.add_theme_constant_override("shadow_outline_size", 6)
				l.position = Vector2(x, j * adv)
				l.size = Vector2(cw, adv)
		e.vcols.size = Vector2(w, maxn * adv)
		e.line.text = ""
	else:
		e.line.text = str_
	_layout_end(e)


func _next_line(e: Dictionary) -> void:
	e.i += 1
	e.line_on = false
	if e.i >= e.lines.size():
		e.phase = "fin"
		e.timer = 0.0
		e.show_in = -1.0
		return
	e.show_in = 0.9 if e.i == 0 else 0.7
	e.timer = 0.0


func _roll_end(e: Dictionary) -> float:
	return e.roll_h + e.R.size.y * 0.36


func _place_roll(e: Dictionary) -> void:
	e.roll.position = Vector2(0, e.R.size.y - e.y)


func _update_end(e: Dictionary, rdt: float) -> void:
	if e.get("freeze", false):
		rdt = 0.0
	e.timer += rdt
	e.t += rdt
	var inp = ui.input
	var click: bool = e.get("click", false)
	e.click = false
	var ok: bool = inp != null and inp.confirm()
	if e.phase == "lines":
		if e.show_in >= 0.0:
			e.show_in -= rdt
			if e.show_in < 0.0:
				_set_line(e, str(e.lines[e.i]))
				e.line_on = true
		var cur := str(e.lines[e.i]) if e.i >= 0 and e.i < e.lines.size() else ""
		var auto := 0.6 if e.i < 0 else 4.0 + cur.length() * 0.09
		if e.timer > auto or (e.i >= 0 and e.timer > 1.2 and (ok or click)):
			_next_line(e)
	elif e.phase == "fin":
		if e.timer > 0.9 and e.fin_t < 0.0:
			e.fin_t = 0.0
			sfx("stamp")
			sfx("ui_select", 0.8)
		if e.timer > 4.6:
			e.phase = "roll"
			e.line.visible = false
			e.vcols.visible = false
			_build_roll(e)
			_hint(e, "ui.ending.skip")
	elif e.phase == "roll":
		var fast: bool = inp != null and (inp.confirm_held() or inp.code_held("Mouse0"))
		if not e.hold:
			e.y += rdt * (260.0 if fast else 42.0)
		var end := _roll_end(e)
		if inp and (inp.cancel() or inp.code_pressed("Enter") or inp.code_pressed("NumpadEnter")):
			e.y = end
		if e.y >= end:
			e.y = end
			e.phase = "end"
			e.timer = 0.0
			_hint(e, "ui.ending.continue")
		_place_roll(e)
	elif e.phase == "end":
		if e.timer > 1.0 and inp and (inp.confirm() or inp.cancel()):
			_close_end(e, false)
	if e.fin_t >= 0.0:
		e.fin_t += rdt
	_apply_end(e, rdt)
	if inp:
		inp.eat()


func _apply_end(e: Dictionary, rdt := 0.0) -> void:
	var R: Control = e.R
	if e.out >= 0.0:
		R.modulate.a = 1.0 - FX.tw(e.out, 0.0, 1.0)
	else:
		R.modulate.a = FX.tw(e.t, 0.0, 1.4)
	# the line: opacity 1.1 s (and the web's un-blur)
	e.line_k = move_toward(e.line_k, 1.0 if e.line_on else 0.0, rdt / 1.1)
	var lk := FX.bez(e.line_k, CSS)
	e.line.modulate.a = lk
	e.vcols.modulate.a = lk
	# 「终」: opacity .25 s, rotate −8° scale 2.4 → 1 (.45 s overshoot), fades from 3.6 s over 1.2 s
	if e.fin_t >= 0.0:
		var ft: float = e.fin_t
		var a := FX.tw(ft, 0.0, 0.25)
		var gone: float = e.timer - 3.6 if e.phase == "fin" else 99.0
		if gone > 0.0:
			a *= 1.0 - clampf(gone / 1.2, 0.0, 1.0)
		e.fin.modulate.a = a
		e.fin.scale = Vector2.ONE * lerpf(2.4, 1.0, FX.tw(ft, 0.0, 0.45, STAMP))
	else:
		e.fin.modulate.a = 0.0


func _close_end(e: Dictionary, now: bool) -> void:
	if e.done:
		return
	e.done = true
	ui.pop_modal(e.modal)
	var R: Control = e.R
	R.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if e.menu:
		ui.leave_menu_mode()
	if E == e:
		E = null
	if now:
		R.queue_free()
	else:
		var tw := R.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_method(func(v): e.out = v; _apply_end(e), 0.0, 1.0, 1.0)
		tw.tween_callback(R.queue_free)
	_ended.emit()


## the roll: ring, the title, who made it (staff, collaborators, 同行者), the record of this journey, 绘卷, the borrowed
## work (when the client has an asset list), 笔墨, the thanks and the seal. A flex column: margins do not collapse
## between its items, but do inside each section.
func _build_roll(e: Dictionary) -> void:
	var R: Control = e.R
	var W: float = R.size.x
	var roll := Control.new()
	roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(roll)
	R.move_child(roll, 2)   # over the backdrop and the stars, under the line, the seal and the hint
	e.roll = roll
	e.sections = {}
	var y := 26.0
	U.mask_node(roll, "astrolabe", Rect2(W * 0.5 - 60, y, 120, 120), T.a(T.BRASS2, 0.8))
	y += 120.0 + 10.0
	var title := str(e.d.get("title", ""))
	if title == "":
		title = G.t("core.title")
	var gt_glow := MvBox.make(roll, "", Rect2(), {"fill_kind": 2, "fill0": Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.16),
		"fill1": Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.0)})
	var gt := _cl(roll, title, "display", 62, Color.WHITE, 700, 0.2, 1.2, y, W)
	gt.position.x += 62 * 0.2 * 0.5
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GRAD_SHADER
	mat.shader = sh
	mat.set_shader_parameter("h", gt.size.y)
	gt.material = mat
	gt_glow.position = gt.position - Vector2(40, 20)
	gt_glow.size = gt.size + Vector2(80, 40)
	y += gt.size.y
	# who made it
	var sec := _section(roll, "ui.credits.staff", y + 70.0, W)
	var sy: float = sec.y
	sy = _sub(roll, "ui.credits.director", sy, W, true)
	sy = _ln(roll, G.t("ui.credits.directorName"), sy, W, true)
	sy = _ln(roll, G.t("ui.credits.home"), sy, W, false)
	sy = _sub(roll, "ui.credits.ai", sy, W, false)
	for l in _arr(G.raw("ui.credits.aiLines")):
		sy = _ln(roll, str(l), sy, W, false)
	var helpers := _arr(G.raw("ui.credits.contributorLines"))
	if helpers.size():
		e.sections["contributors"] = sy + 18.0
		sy = _sub(roll, "ui.credits.contributors", sy, W, false)
		for l in helpers:
			sy = _ln(roll, str(l), sy, W, false)
	y = sy
	# record of the journey
	var s: Dictionary = ui.model.state()
	if e.d.get("stats", true) != false and not s.is_empty():
		var sec2 := _section(roll, "ui.ending.stats.title", y + 70.0, W)
		var items := [G.t("ui.ending.stats.time", {"time": U.fmt_time(float(s.get("playTime", s.get("play_time", 0.0))))})]
		var opt := func(k: String, n: int):
			if n > 0:
				items.append(G.t("ui.ending.stats." + k, {"n": n}))
		opt.call("way", int(FX.N(s.get("stats", {}), ["distance"], 0.0) / 1000.0))
		opt.call("falls", int(FX.N(s.get("stats", {}), ["deaths"], 0.0)))
		opt.call("lanterns", _cnt(s.get("lanterns")))
		opt.call("great", _cnt(s.get("greatLanterns", s.get("great_lanterns"))))
		var inv = s.get("inventory", {})
		opt.call("tears", int(FX.N(inv, ["moontear"], 0.0)))
		items.append(G.t("ui.ending.stats.kills", {"n": int(FX.N(s.get("stats", {}), ["kills"], 0.0))}))
		opt.call("notes", _cnt(s.get("elementNotes", s.get("element_notes"))))
		opt.call("dust", int(FX.N(inv, ["stardust"], 0.0)))
		y = _flow_stats(roll, items, sec2.y, W)
	# 绘卷
	var sec3 := _section(roll, "ui.credits.made", y + 70.0, W)
	var my: float = sec3.y
	for l in _arr(G.raw("ui.credits.madeLines")):
		my = _ln(roll, str(l), my, W, false)
	for l in _arr(e.d.get("credits", [])):
		my = _ln(roll, str(l), my, W, false)
	y = my
	y = _asset_credits(roll, y, W)
	# 笔墨: the client's own engine line when it has one
	var sec4 := _section(roll, "ui.credits.tools", y + 70.0, W)
	var ty: float = sec4.y
	var tools = G.raw("client.credits.toolsLines") if G.has_text("client.credits.toolsLines") else G.raw("ui.credits.toolsLines")
	for l in _arr(tools):
		ty = _ln(roll, str(l), ty, W, false)
	y = ty
	var thx := _cl(roll, G.t("ui.ending.thanks"), "display", 22, Color("#fffaf0"), 600, 0.2, 1.8, y + 120.0, W)
	thx.position.x += 22 * 0.2 * 0.5
	y = thx.position.y + thx.size.y + 26.0
	var sl := seal(roll, G.t("ui.seal.end"), 56, 24)
	sl.position = Vector2(W * 0.5 - 28, y)
	y += 56.0
	roll.size = Vector2(W, y)
	e.roll_h = y
	_place_roll(e)


static func _arr(v) -> Array:
	return v if v is Array else []


static func _cnt(o) -> int:
	if not (o is Dictionary):
		return 0
	var n := 0
	for k in o:
		if o[k]:
			n += 1
	return n


## .sec + .sh: a 640u section headed by the brass title between two 90u hairlines (margin-bottom 22u)
func _section(roll: Control, key: String, y: float, W: float) -> Dictionary:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	roll.add_child(row)
	for flip in [false, true]:
		var d := U.drawer(null, Rect2(), func(ci):
			var c0 := T.a(T.BRASS2, 0.0)
			U.hgrad(ci, Rect2(0, ci.size.y * 0.5 - 0.5, 90, 1), T.BRASS2 if flip else c0, c0 if flip else T.BRASS2))
		d.custom_minimum_size = Vector2(90, 15)
		row.add_child(d)
		if not flip:
			var lb := U.tlabel(row, key, {}, "display", 15, T.BRASS2, 600, 0.5, false, 1.0)
			lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var s := row.get_combined_minimum_size()
	row.size = s
	row.position = Vector2((W - s.x + 15 * 0.5) * 0.5, y)
	return {"y": y + s.y + 22.0}


## .sub (12.5u, margin 18u 0 8u; first under the header: the header's 22u margin already taken wins)
func _sub(roll: Control, key: String, y: float, W: float, first: bool) -> float:
	var top := 0.0 if first else 18.0
	var l := _cl(roll, G.t(key), "display", 12.5, Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.75), 600, 0.32, 1.0, y + top, W)
	l.position.x += 12.5 * 0.32 * 0.5
	return l.position.y + 12.5 + 8.0


## .ln (body 16u/2) or .ln.nm (display 600 21u/1.8)
func _ln(roll: Control, text: String, y: float, W: float, nm: bool) -> float:
	var l: Label
	if nm:
		l = _cl(roll, text, "display", 21, Color("#fffaf0"), 600, 0.08, 1.8, y, W, 640.0)
	else:
		l = _cl(roll, text, "body", 16, T.STAR, 400, 0.06, 2.0, y, W, 640.0)
	return y + (21.0 * 1.8 if nm else 32.0) * maxf(1.0, roundf(l.size.y / (21.0 * 1.8 if nm else 32.0)))


## .st: wrapped row of "✦ record" spans, gap 10u 26u, centred, 640u wide
func _flow_stats(roll: Control, items: Array, y: float, W: float) -> float:
	var spans := []
	for it in items:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		roll.add_child(row)
		var st := U.label(row, "✦", "display", 11, T.BRASS2, 400, 0.0, false, 1.0)
		st.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		U.label(row, str(it), "body", 16, T.STAR, 400, 0.0, false, 2.0)
		row.size = row.get_combined_minimum_size()
		spans.append(row)
	var lines := [[]]
	var lw := 0.0
	for r in spans:
		var w: float = r.size.x
		if lw > 0.0 and lw + 26.0 + w > 640.0:
			lines.append([])
			lw = 0.0
		lw += (26.0 if lw > 0.0 else 0.0) + w
		lines[lines.size() - 1].append(r)
	for line in lines:
		var tot := 0.0
		for r in line:
			tot += r.size.x
		tot += maxf(0, line.size() - 1) * 26.0
		var x := (W - tot) * 0.5
		for r in line:
			r.position = Vector2(x, y)
			x += r.size.x + 26.0
		y += 32.0 + 10.0
	return y - 10.0


## The borrowed work, grouped by kind (author · licence · count), from the client's asset list (`G.data("credits")`:
## {id: {type, author, license, source}}, the web manifest's shape). Nothing is listed when the list is absent.
func _asset_credits(roll: Control, y: float, W: float) -> float:
	var man = G.data("credits", null)
	if not (man is Dictionary) or man.is_empty():
		return y
	var groups := {}
	for id in man:
		var a = man[id]
		if not (a is Dictionary):
			continue
		var type := str(a.get("type", ""))
		if not (type in ["model", "audio", "texture", "font"]):
			type = "other"
		var nm = _credit_name(str(a.get("author", "")))
		if nm == null:
			continue
		if not groups.has(type):
			groups[type] = {}
		var author: String = nm if nm != "" else G.t("ui.credits.unknown")
		var k := author + "\u0001" + str(a.get("license", ""))
		if not groups[type].has(k):
			groups[type][k] = {"author": author, "license": str(a.get("license", "")), "n": 0}
		groups[type][k].n += 1
	if groups.is_empty():
		return y
	var sec := _section(roll, "ui.credits.assets", y + 70.0, W)
	var cy: float = sec.y
	var first := true
	for type in ["model", "audio", "texture", "font", "other"]:
		if not groups.has(type):
			continue
		cy = _sub(roll, "ui.credits.type." + type, cy, W, first)
		first = false
		for g in groups[type].values():
			var a := U.label(roll, G.t("ui.credits.line", {"author": g.author}) + ("  " + G.t("ui.credits.count", {"n": g.n}) if g.n > 1 else ""),
				"display", 15, Color("#fffaf0"), 400, 0.0, false, 1.9)
			a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			a.position = Vector2(W * 0.5 - 320, cy)
			a.size = Vector2(311, 28.5)
			var li := U.label(roll, G.t("ui.credits.license", {"license": g.license if g.license != "" else "—"}), "body", 13,
				Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.7), 400, 0.0, false, 1.9 * 15.0 / 13.0)
			li.position = Vector2(W * 0.5 + 9, cy)
			li.size = Vector2(311, 28.5)
			cy += 28.5
	return cy


## web creditName: the maker from a manifest author note; null for the game's own work
static func _credit_name(author: String):
	var a := author.strip_edges()
	if a == "":
		return ""
	if a.begins_with("Moonveil Miko"):
		return null
	var depth := 0
	var cut := a.length()
	for i in a.length():
		var ch := a[i]
		if ch == "(":
			depth += 1
		elif ch == ")":
			depth = maxi(0, depth - 1)
		elif depth == 0 and (ch == ";" or (ch == "—" and i > 0 and a[i - 1] == " ")):
			cut = i
			break
	a = a.substr(0, cut).strip_edges()
	if a.ends_with(")") and a.rfind("(") > 0:
		var inner := a.substr(a.rfind("(") + 1, a.length() - a.rfind("(") - 2).to_lower()
		for w in [".tmp", "/", "original", "generat", "retarget", "procedural", "conversion"]:
			if inner.contains(w):
				a = a.substr(0, a.rfind("(")).strip_edges()
				break
	return a.strip_edges()


# ---------------------------------------------------------------------------------------------------------------
# gallery

func gallery(scene: String) -> bool:
	# the web capture's samples and moments (the contact sheet compares like with like)
	match scene:
		"learn":
			learn_spell({"id": "fire", "name": G.t("core.element.fire"), "element": "fire"})
			if L:
				L.hold = 1.6   # ~1.6 s after it opens
			return true
		"ending":
			if G.params.has("ending-lines"):   # dev: the epilogue's first line, in vertical columns
				show_ending({"lines": _arr(G.raw("story.ui.epilogue"))})
				if E:
					E.i = 0
					_set_line(E, str(E.lines[0]))
					E.line_on = true
					E.line_k = 1.0
					E.t = 3.0
					E.freeze = true
					_apply_end(E)
				return true
			show_ending({})
			if E:
				# ~2.5 s in: no story lines, so the 「终」 seal has just been pressed (0.6 s + 0.9 s + …)
				E.phase = "fin"
				E.i = 0
				E.t = 2.5
				E.timer = 1.9
				E.fin_t = 1.0
				E.freeze = true
				_apply_end(E)
			return true
		"credits":
			roll_credits({"at": 0.0, "hold": true})
			if E and E.sections.has("contributors"):
				# 「同行者」 at 42 % of the screen height
				E.y = E.R.size.y + float(E.sections.contributors) - E.R.size.y * 0.42
				E.t = 3.0
				if G.params.has("roll-at"):   # dev: `-- --roll-at=0.1` looks at another point of the roll
					E.y = float(G.params["roll-at"]) * _roll_end(E)
				_place_roll(E)
			return true
	return false
