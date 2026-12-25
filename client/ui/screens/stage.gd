extends Control
## Screen-wide dressing that is not the HUD proper (web `src/ui/stage.js`): damage / heal / low-life vignettes,
## cinematic bars, the fade veil, the place-name card (a journal entry heading with an ink entry stamp), the foe banner
## (combat type round), toasts as parchment slips with an ink stamp, and the little "saved" mark.
## Animations follow the web keyframes on the real clock, so they also run while the world is paused (the fade veil of a
## story cut waits with the world).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")
const Stamps = preload("res://ui/screens/menu/stamps.gd")

const MAX_TOASTS := 4
const BANNER_T := 4.6
const FOE_T := 4.4
const TICKET := Vector2(104, 76)

var ui
var vig_low: Control
var vig_hit: Control
var vig_heal: Control
var lbox: Control
var lb_top: Control
var lb_bot: Control
var lb_k := 0.0
var lb_on := false
var fade_rect: ColorRect
var fade_alpha := 0.0
var _fade := {"from": 0.0, "to": 0.0, "t": 0.0, "dur": 0.0}
var _fade_page := false      # asked for by a page over the paused world (quit), not by the world itself
signal _faded
const DIP_IN := 0.35         # s to go dark, and to come back
const DIP_OUT := 0.6
var _dip := false            # she is being carried back (player.gd): dark for a moment, beside any story fade
var _dip_k := 0.0

# place card
var ban: Control
var ban_t := -1.0
var _ban_said: Array = ["", "", {}]
var _ban_late: Array = []    # the card waiting for the end of a talk
var b_ep: Label
var b_rule: Control
var b_title: Label
var b_stamp: Control
var b_stamp_nm: Label
var b_ticket: Control        # a country's own stamp, printed on a slip of parchment
var b_sub: Label
var b_wash: Control
var _b_title_text := ""
# foe banner
var foe: Control
var foe_t := -1.0
var f_band: Control
var f_title: HBoxContainer
var f_ep: Label
var f_name: Label
var f_sub: Label
var f_rule_top: Control
var f_rule_bot: Control
# toasts
var toasts: VBoxContainer
var live: Array = []
var queue: Array = []
# Lesson and discovery text waits for a pause in the action. Its clock
# also stops if a fight interrupts an already visible paragraph.
var reading: Array = []
var _quiet := 0.0
const REST := 0.68
const STAMP_OPACITY := [[0.0, 0.0], [0.6, 1.0], [1.0, 0.92]]
const STAMP_SCALE := [[0.0, 1.8], [0.6, 0.92], [1.0, 1.0]]
const STAMP_TURN := [[0.0, -4.0], [0.6, -13.0], [1.0, -10.0]]
# saved
var saved_node: HBoxContainer
var saved_t := -1.0

var hit := 0.0
var heal := 0.0
var last_hp = null
var low_on := false
var low_t := 0.0


func setup(u) -> void:
	ui = u
	var vl: Control = ui.layers.vig
	# vignettes: radial washes at the edges (fill from 46 % / 52 % / 55 % of the corner distance)
	vig_low = MvBox.make(vl, "", Rect2(), _vig(Color(120 / 255.0, 8 / 255.0, 4 / 255.0, 0.0), Color(140 / 255.0, 14 / 255.0, 8 / 255.0, 0.3), Color(110 / 255.0, 6 / 255.0, 2 / 255.0, 0.62), 0.52, 0.82))
	vig_hit = MvBox.make(vl, "", Rect2(), _vig(Color(160 / 255.0, 20 / 255.0, 10 / 255.0, 0.0), Color(170 / 255.0, 24 / 255.0, 12 / 255.0, 0.42), Color(120 / 255.0, 8 / 255.0, 4 / 255.0, 0.82), 0.46, 0.78))
	vig_heal = MvBox.make(vl, "", Rect2(), _vig(Color(1, 226 / 255.0, 160 / 255.0, 0.0), Color(1, 226 / 255.0, 160 / 255.0, 0.28), Color(1, 210 / 255.0, 120 / 255.0, 0.5), 0.55, 0.85))
	for v in [vig_low, vig_hit, vig_heal]:
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.modulate.a = 0.0
	# letterbox
	lbox = U.layer(self, "lbox")
	lb_top = U.drawer(lbox, Rect2(), func(ci): _draw_bar(ci, true))
	lb_bot = U.drawer(lbox, Rect2(), func(ci): _draw_bar(ci, false))
	# place card
	_build_banner()
	_build_foe()
	# toasts
	toasts = VBoxContainer.new()
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_theme_constant_override("separation", 8)
	toasts.position = Vector2(22, 132)
	add_child(toasts)
	# saved mark
	saved_node = HBoxContainer.new()
	saved_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	saved_node.add_theme_constant_override("separation", 7)
	U.icon(saved_node, "brush", 15, T.BRASS2)
	U.tlabel(saved_node, "ui.hud.saved", {}, "display", 13, T.STAR, 600, 0.14, true)
	saved_node.modulate.a = 0.0
	add_child(saved_node)
	# fade veil: its own top layer, over menus too
	fade_rect = ColorRect.new()
	fade_rect.color = Color("#05060d")
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_rect.modulate.a = 0.0
	fade_rect.visible = false
	ui.layers.fade.add_child(fade_rect)
	resized.connect(_layout)
	G.mode_changed.connect(func(m):
		if m == "title":
			_clear_toasts()
			_ban_late = []
		_apply_fade())
	G.on("game:start", _clear_toasts)
	_layout()


func _vig(c0: Color, c1: Color, c2: Color, start: float, mid_at: float) -> Dictionary:
	return {"fill_kind": 2, "fill0": c0, "fill1": c1, "fill2": c2, "fill_start": start, "fill_end": 1.0,
		"fill_mid": (mid_at - start) / (1.0 - start), "rad_center": Vector2(0.5, 0.5), "rad_size": Vector2(0.7071, 0.7071)}


func _layout() -> void:
	var s := size
	var bh := s.y * 0.115
	lb_top.size = Vector2(s.x, bh)
	lb_bot.size = Vector2(s.x, bh)
	_place_lbox()
	ban.position = Vector2(0, s.y * 0.13)
	ban.size = Vector2(s.x, 200)
	foe.position = Vector2(0, s.y * 0.17)
	foe.size = Vector2(s.x, 160)
	saved_node.position = Vector2(s.x - 30 - saved_node.get_combined_minimum_size().x, s.y * 0.5)
	_layout_banner()
	_layout_foe()


# ---------------------------------------------------------------------------------------------------------------
# letterbox

func _draw_bar(ci: Control, top: bool) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, ci.size), Color("#05070f"))
	var y := ci.size.y - 1.0 if top else 0.0
	U.hline(ci, 0, ci.size.x, y, 1.0, T.a(T.BRASS, 0.4), 0.3)


func _place_lbox() -> void:
	var e := 1.0 - pow(1.0 - lb_k, 3.0)
	lb_top.position = Vector2(0, -lb_top.size.y * 1.01 * (1.0 - e))
	lb_bot.position = Vector2(0, size.y - lb_bot.size.y + lb_bot.size.y * 1.01 * (1.0 - e))
	lbox.visible = lb_k > 0.001


func letterbox(on: bool) -> void:
	lb_on = on


var letterboxed: bool:
	get: return lb_on


# ---------------------------------------------------------------------------------------------------------------
# place-name card

func _build_banner() -> void:
	ban = Control.new()
	ban.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ban.visible = false
	add_child(ban)
	b_wash = MvBox.make(ban, "", Rect2(), {"fill_kind": 2, "fill0": Color(8 / 255.0, 12 / 255.0, 28 / 255.0, 0.4),
		"fill1": Color(8 / 255.0, 12 / 255.0, 28 / 255.0, 0.2), "fill2": Color(8 / 255.0, 12 / 255.0, 28 / 255.0, 0.0), "fill_mid": 0.55,
		"rad_center": Vector2(0.5, 0.5), "rad_size": Vector2(0.5, 0.5)})
	b_ep = U.label(ban, "", "display", 13, T.BRASS2, 600, 0.3, true)
	b_rule = U.drawer(ban, Rect2(0, 0, 380, 14), func(ci): _draw_ban_rule(ci))
	b_title = U.label(ban, "", "display", 54, Color("#fffaf0"), 600, 0.14, false, 1.2)
	b_title.add_theme_color_override("font_shadow_color", Color(6 / 255.0, 8 / 255.0, 18 / 255.0, 0.72))
	b_title.add_theme_constant_override("shadow_offset_y", 2)
	b_title.add_theme_constant_override("shadow_outline_size", 14)
	b_stamp = U.drawer(ban, Rect2(0, 0, 62, 62), func(ci): _draw_stamp(ci))
	b_stamp.pivot_offset = Vector2(31, 31)
	b_stamp_nm = U.label(b_stamp, "", "display", 15, Color("#f27c77"), 700, 0.1, false, 1.1)
	b_stamp_nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_stamp_nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b_stamp_nm.size = Vector2(62, 62)
	b_ticket = MvBox.make(ban, "", Rect2(Vector2.ZERO, TICKET), {"radius": Vector4.ONE * 3, "fill_kind": 1, "fill0": Color("#faf4e6"),
		"fill1": Color("#ebdec2"), "ring_a": Vector2(0, 1), "ring_a_c": Color(122 / 255.0, 92 / 255.0, 46 / 255.0, 0.4),
		"sh_off": Vector2(0, 6), "sh_blur": 16.0, "sh_c": Color(0, 0, 0, 0.38)})
	b_ticket.pivot_offset = TICKET * 0.5
	b_ticket.visible = false
	b_sub = U.label(ban, "", "body", 20, Color("#fff4e0"), 400, 0.18, true)


## The country's stamp on the slip, as in the passport on the map page; the slip lies at the stamp's tilt.
func _print_ticket(country: Dictionary) -> void:
	for c in b_ticket.get_children():
		if c is Stamps.Stamp:
			c.queue_free()
	var s := Stamps.Stamp.new(country, true, false, G.t(str(country.name)))
	b_ticket.rotation = deg_to_rad(float(s.a.tilt))
	s.a = s.a.merged({"tilt": 0.0}, true)
	b_ticket.add_child(s)
	s.size = Vector2(TICKET.x * 0.88, TICKET.x * 0.88 / 1.4)
	s.position = (TICKET - s.size) * 0.5


func _draw_ban_rule(ci: Control) -> void:
	# a hairline with a star; it draws out from the centre (ban-rule: 4 % → 24 %)
	var k := _kf(ban_t / BANNER_T, [[0.0, 0.0], [0.04, 0.0], [0.24, 1.0]], true)
	var w := ci.size.x
	var half := w * 0.5 * k
	U.hline(ci, w * 0.5 - half, w * 0.5 + half, 6.5, 1.0, Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.85), 0.3 if k > 0.6 else 0.0)
	if k > 0.02:
		U.star(ci, Vector2(w * 0.5, 7), 14, T.BRASS2)


func _draw_stamp(ci: Control) -> void:
	var c := ci.size * 0.5
	var col := Color("#f27c77")
	ci.draw_arc(c, 31 - 1.3, 0, TAU, 64, col, 2.6, true)
	ci.draw_arc(c, 31 - 5.5 - 0.65, 0, TAU, 64, T.a(col, 0.9), 1.3, true)
	U.star(ci, Vector2(c.x, 12), 8, col)


func _layout_banner() -> void:
	var w := size.x
	var y := 0.0
	b_wash.position = Vector2(w * 0.5 - 380, -34)
	b_wash.size = Vector2(760, 230)
	if b_ep.visible:
		var es := b_ep.get_minimum_size()
		b_ep.position = Vector2((w - es.x) * 0.5, y)
		b_ep.size = es
		y += es.y + 6
	b_rule.position = Vector2(w * 0.5 - 190, y)
	y += 14 + 6
	var ts := b_title.get_minimum_size()
	b_title.position = Vector2((w - ts.x) * 0.5, y)
	b_title.size = ts
	b_stamp.position = Vector2(b_title.position.x + ts.x + 14, y + ts.y * 0.5 - 34)
	b_ticket.position = Vector2(b_title.position.x + ts.x + 20, y + ts.y * 0.5 - 59)
	y += ts.y + 8
	var ss := b_sub.get_minimum_size()
	b_sub.position = Vector2((w - ss.x) * 0.5, y)
	b_sub.size = ss


## banner(title, sub, opts): opts.foe = the foe banner; opts.seal = the region's major name as an ink stamp;
## opts.episode = the kicker over the rule; opts.country = a row of data/gen/episodes.json: its passport stamp on a slip.
## A talk has the middle of the picture for its faces: a card that comes up in one is shown at its end (opts.now: at once).
func banner(title: String, sub: String = "", opts: Dictionary = {}) -> void:
	_ban_late = []
	if title == "":
		ban_t = -1.0
		foe_t = -1.0
		ban.visible = false
		foe.visible = false
		return
	if opts.get("foe", false):
		var ep := str(opts.get("epithet", ""))
		f_ep.text = ep
		f_ep.visible = ep != ""
		U.write(f_name, title)
		f_sub.text = sub
		f_sub.visible = sub != ""
		ban_t = -1.0
		ban.visible = false
		foe_t = 0.0
		foe.visible = true
		_layout_foe()
		return
	if G.mode == "talk" and not opts.get("now", false):
		_ban_late = [title, sub, opts]
		return
	_ban_said = [title, sub, opts]
	foe_t = -1.0
	foe.visible = false
	_b_title_text = title
	U.write(b_title, title)
	b_sub.text = sub
	b_sub.visible = sub != ""
	var country = opts.get("country")
	b_ticket.visible = country is Dictionary
	if b_ticket.visible:
		_print_ticket(country)
	var seal := str(opts.get("seal", ""))
	b_stamp.visible = seal != "" and not b_ticket.visible
	b_stamp_nm.text = seal
	var ep := str(opts.get("episode", ""))
	b_ep.text = ep
	b_ep.visible = ep != ""
	ban_t = 0.0
	ban.visible = true
	_layout_banner()


## A page opens over the picture: the name that still stands there fades out now.
func leave_banner() -> void:
	if ban_t >= 0.0:
		ban_t = maxf(ban_t, BANNER_T * 0.8)


func _update_banner(rdt: float) -> void:
	if ban_t < 0.0:
		if not _ban_late.is_empty() and G.mode == "play":
			banner.callv(_ban_late)
		return
	if G.mode == "talk" and not _ban_said[2].get("now", false) and ban_t < BANNER_T * 0.8:
		# a talk begins under it: it goes, and comes back at the end if it was hardly read
		if ban_t < BANNER_T * 0.5:
			_ban_late = _ban_said
		ban_t = BANNER_T * 0.8
	ban_t += rdt
	var p := ban_t / BANNER_T
	if p >= 1.0:
		ban_t = -1.0
		ban.visible = false
		return
	ban.modulate.a = _kf(p, [[0.0, 0.0], [0.09, 1.0], [0.8, 1.0], [1.0, 0.0]])
	# the name settles in: letter-spacing .42em -> .14em over the first 22 %
	var sp := lerpf(0.42, 0.14, _kf(p, [[0.0, 0.0], [0.22, 1.0]], true))
	var f := MvFonts.display(600, snappedf(sp, 0.01), 54)
	if b_title.get_theme_font("font") != f:
		b_title.add_theme_font_override("font", f)
		_layout_banner()
	var sk := _kf(p, [[0.0, 0.0], [0.14, 0.0], [0.28, 1.0]], true)
	b_sub.modulate.a = sk
	b_ep.modulate.a = sk
	b_sub.position.y += 0.0
	# the stamp: pressed at ~25 % (scale 1.9 → .93 → 1, rotation −4° → −14° → −12°)
	var st := _kf(p, [[0.0, 0.0], [0.2, 0.0], [0.25, 0.95], [0.29, 0.96]])
	b_stamp.modulate.a = st
	b_stamp.scale = Vector2.ONE * _kf(p, [[0.0, 1.9], [0.2, 1.9], [0.25, 0.93], [0.29, 1.0]])
	b_stamp.rotation = deg_to_rad(_kf(p, [[0.0, -4.0], [0.2, -4.0], [0.25, -14.0], [0.29, -12.0]]))
	b_ticket.modulate.a = _kf(p, [[0.0, 0.0], [0.2, 0.0], [0.26, 1.0]])
	b_ticket.scale = Vector2.ONE * _kf(p, [[0.0, 1.3], [0.2, 1.3], [0.26, 0.96], [0.3, 1.0]])
	b_rule.queue_redraw()


# ---------------------------------------------------------------------------------------------------------------
# foe banner

func _build_foe() -> void:
	foe = Control.new()
	foe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foe.visible = false
	add_child(foe)
	f_band = U.drawer(foe, Rect2(), func(ci): _draw_band(ci))
	f_rule_top = U.drawer(foe, Rect2(0, 0, 460, 13), func(ci): _draw_foe_rule(ci, true))
	f_rule_bot = U.drawer(foe, Rect2(0, 0, 460, 13), func(ci): _draw_foe_rule(ci, false))
	f_title = HBoxContainer.new()
	f_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_title.alignment = BoxContainer.ALIGNMENT_CENTER
	f_title.add_theme_constant_override("separation", 12)
	foe.add_child(f_title)
	f_ep = U.label(f_title, "", "display", 44 * 0.56, T.BRASS2, 600, 0.06, true)
	f_name = U.label(f_title, "", "display", 44, Color("#fff8ea"), 700, 0.12, false, 1.2)
	f_name.add_theme_color_override("font_shadow_color", Color(4 / 255.0, 6 / 255.0, 14 / 255.0, 0.85))
	f_name.add_theme_constant_override("shadow_offset_y", 2)
	f_name.add_theme_constant_override("shadow_outline_size", 12)
	f_sub = U.label(foe, "", "display", 13, T.BRASS2, 600, 0.42, true)


func _layout_foe() -> void:
	var w := size.x
	var bw := minf(780.0, w)
	f_band.position = Vector2((w - bw) * 0.5, 0)
	var y := 12.0
	f_rule_top.position = Vector2(w * 0.5 - 230, y)
	y += 13 + 4
	var ts := f_title.get_combined_minimum_size()
	f_title.position = Vector2((w - ts.x) * 0.5, y)
	f_title.size = ts
	y += ts.y + 2
	if f_sub.visible:
		var ss := f_sub.get_minimum_size()
		f_sub.position = Vector2((w - ss.x) * 0.5, y)
		f_sub.size = ss
		y += ss.y + 3
	f_rule_bot.position = Vector2(w * 0.5 - 230, y)
	y += 13 + 11
	f_band.size = Vector2(bw, y)


func _draw_band(ci: Control) -> void:
	# a dark band fading out at both sides; it opens from the middle (clip 30 % → 0 over 18 %)
	var k := _kf(foe_t / FOE_T, [[0.0, 0.0], [0.18, 1.0]], true)
	var w := ci.size.x
	var cut := w * 0.3 * (1.0 - k)
	var col := Color(7 / 255.0, 9 / 255.0, 22 / 255.0, 0.64)
	var r := Rect2(cut, 0, w - cut * 2.0, ci.size.y)
	var x0 := r.position.x
	var x1 := r.end.x
	var xs := [x0, maxf(x0, w * 0.23), minf(x1, w * 0.77), x1]
	var cs := [T.a(col, col.a * clampf(x0 / (w * 0.23), 0, 1)), col, col, T.a(col, col.a * clampf((w - x1) / (w * 0.23), 0, 1))]
	for i in 3:
		if xs[i + 1] - xs[i] > 0.5:
			U.hgrad(ci, Rect2(xs[i], 0, xs[i + 1] - xs[i], ci.size.y), cs[i], cs[i + 1])


func _draw_foe_rule(ci: Control, top: bool) -> void:
	var p := foe_t / FOE_T
	var k := _kf(p, [[0.0, 0.0], [0.04, 0.0], [0.26, 1.0]], true)
	var w := ci.size.x
	var half := w * 0.5 * k
	U.hline(ci, w * 0.5 - half, w * 0.5 + half, 6.0, 1.0, Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.92), 0.24)
	var c := Vector2(w * 0.5, 6.5)
	if top:
		var o := _kf(p, [[0.0, 0.0], [0.06, 0.0], [0.16, 1.0]])
		var s := _kf(p, [[0.0, 0.2], [0.06, 0.2], [0.16, 1.3], [0.22, 1.0]])
		var r := deg_to_rad(_kf(p, [[0.0, -90.0], [0.06, -90.0], [0.16, 0.0]]))
		U.star(ci, c, 13 * s, T.a(T.BRASS2, o), r)
	else:
		var o := _kf(p, [[0.0, 0.0], [0.08, 0.0], [0.18, 1.0]])
		var s := _kf(p, [[0.0, 0.2], [0.08, 0.2], [0.18, 1.4], [0.24, 1.0]])
		U.diamond(ci, c, 7 * s + 4, Color(7 / 255.0, 9 / 255.0, 22 / 255.0, 0.9 * o), Color(7 / 255.0, 9 / 255.0, 22 / 255.0, 0.9 * o))
		U.diamond(ci, c, 7 * s + 2, Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.55 * o), Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.55 * o))
		U.diamond(ci, c, 7 * s, T.a(T.BRASS2, o), T.a(T.BRASS, o))


func _update_foe(rdt: float) -> void:
	if foe_t < 0.0:
		return
	foe_t += rdt
	var p := foe_t / FOE_T
	if p >= 1.0:
		foe_t = -1.0
		foe.visible = false
		return
	foe.modulate.a = _kf(p, [[0.0, 0.0], [0.05, 1.0], [0.84, 1.0], [1.0, 0.0]])
	# the name un-blurs as its letter-spacing settles (.34em → .12em by 32 %)
	var k := _kf(p, [[0.0, 0.0], [0.06, 0.0], [0.32, 1.0]], true)
	f_title.modulate.a = k
	var f := MvFonts.display(700, snappedf(lerpf(0.34, 0.12, k), 0.01), 44)
	if f_name.get_theme_font("font") != f:
		f_name.add_theme_font_override("font", f)
		_layout_foe()
	f_sub.modulate.a = _kf(p, [[0.0, 0.0], [0.24, 0.0], [0.4, 0.96]])
	f_band.queue_redraw()
	f_rule_top.queue_redraw()
	f_rule_bot.queue_redraw()


# ---------------------------------------------------------------------------------------------------------------
# toasts

## Keep the flank clear for incoming attacks. A short refusal like
## insufficient mana must still be visible while tutorials are queued.
func _toast_limit() -> int:
	var combat = G.sys("combat")
	return 2 if G.mode == "play" and combat and combat.get("in_combat") else MAX_TOASTS


func _clear_toasts(_e = null) -> void:
	for notice in live:
		notice.node.queue_free()
	live.clear()
	queue.clear()
	reading.clear()
	_quiet = 0.0


## A slip of paper on the left edge. opts {icon, color, dur, urgent, reading}
func toast(text: String, opts: Dictionary = {}) -> void:
	if text == "":
		return
	var priority := bool(opts.get("urgent",false))
	if opts.get("reading",false) and not priority:
		for entry in reading:
			if entry[0] == text:
				return
		for notice in live:
			if notice.reading and notice.text == text:
				return
		if reading.size() < 32:
			reading.append([text,opts])
		return
	if priority:
		# Never replay a stale cast refusal. Holding the key only
		# refreshes the existing slip, even when both lanes are full.
		for i in range(live.size()-1,-1,-1):
			var old: Dictionary = live[i]
			if not old.urgent:
				continue
			if old.text == text and not old.out:
				old.left = maxf(old.left,float(opts.get("dur",3.0)))
				return
			old.node.queue_free()
			live.remove_at(i)
	elif live.size() >= _toast_limit():
		if queue.size() < 12:
			queue.append([text,opts])
		return
	_push_toast(text, opts)


func _push_toast(text: String, opts: Dictionary) -> void:
	var slip := MvBox.new("slip")
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_child(slip)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	slip.add_child(row)
	var stamp: Control = null
	var ic := str(opts.get("icon", ""))
	if ic != "":
		var tint: Color = opts.get("color", T.WINE)
		var ink := tint.lerp(Color("#3a2a20"), 0.38)
		stamp = U.drawer(row, Rect2(0, 0, 28, 28), func(ci):
			var c: Vector2 = ci.size * 0.5
			ci.draw_arc(c, 14 - 0.8, 0, TAU, 48, ink, 1.6, true)
			var n := 16
			for i in n:
				var a0 := TAU * i / n
				ci.draw_arc(c, 14 - 3.5 - 0.4, a0, a0 + TAU / n * 0.5, 4, T.a(ink, 0.8), 0.8, true))
		stamp.custom_minimum_size = Vector2(28, 28)
		stamp.pivot_offset = Vector2(14, 14)
		var icn := U.icon(stamp, ic if (ic.length() <= 2 or U.MvArt.has_icon(ic)) else "star", 14, ink)
		icn.position = Vector2(7, 7)
	var l := U.label(row, text, "body", 14.5, T.INK, 400, 0.03, false, 1.45)
	U.wrap(l, TextServer.AUTOWRAP_WORD_SMART)
	var cw := minf(l.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 2, 400.0 - 70.0)
	l.custom_minimum_size = Vector2(cw, 0)
	l.size = Vector2(cw, 0)          # its wrapped height is measured at this width (a second line grows the slip)
	l.update_minimum_size()
	var rs := row.get_combined_minimum_size()
	var h := maxf(38.0, rs.y + 12)
	slip.custom_minimum_size = Vector2(rs.x + 8 + 3 + 20, h)
	row.position = Vector2(8 + 3, (h - rs.y) * 0.5)
	row.size = rs
	slip.modulate.a = 0.0
	live.append({"node": slip, "stamp": stamp, "t": 0.0, "left": maxf(0.8, float(opts.get("dur", 3.0))), "out": false,
		"text":text, "reading":opts.get("reading",false) and not opts.get("urgent",false), "urgent":opts.get("urgent",false)})


func _update_toasts(rdt: float) -> void:
	var limit := _toast_limit()
	var calm := limit == MAX_TOASTS and G.mode == "play" and fade_alpha <= 0.01 and not foe.visible
	_quiet = minf(REST, _quiet + rdt) if calm else 0.0
	var is_reading := false
	var room := limit
	for notice in live:
		if notice.urgent:
			room -= 1
			break
	for i in range(live.size() - 1, -1, -1):
		var tt: Dictionary = live[i]
		var n: Control = tt.node
		if tt.reading:
			is_reading = true
			if _quiet < REST:
				n.visible = false
				continue
		if not tt.urgent:
			if room <= 0:
				n.visible = false
				continue
			room -= 1
		n.visible = true
		tt.t += rdt
		if not tt.out:
			var k := clampf(tt.t / 0.38, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - k, 3.0)
			n.modulate.a = e
			n.position.x = -24.0 * (1.0 - e)
			if tt.stamp:
				var sk := clampf((tt.t - 0.14) / 0.5, 0.0, 1.0)
				var st: Control = tt.stamp
				st.modulate.a = _kf(sk, STAMP_OPACITY)
				st.scale = Vector2.ONE * _kf(sk, STAMP_SCALE)
				st.rotation = deg_to_rad(_kf(sk, STAMP_TURN))
			tt.left -= rdt
			if tt.left <= 0.0:
				tt.out = true
				tt.left = 0.32
		else:
			tt.left -= rdt
			var k := 1.0 - clampf(tt.left / 0.32, 0.0, 1.0)
			n.modulate.a = 1.0 - k
			n.position.x = -16.0 * k
			if tt.left <= 0.0:
				n.queue_free()
				live.remove_at(i)
	if queue.size() and room > 0:
		var q = queue.pop_front()
		_push_toast(q[0], q[1])
	elif reading.size() and not is_reading and _quiet >= REST and live.size() < 2:
		var entry = reading.pop_front()
		_push_toast(entry[0],entry[1])
	toasts.visible = G.mode != "title" and G.mode != "boot"


# ---------------------------------------------------------------------------------------------------------------
# fade, hurt, saved

## Fade the whole picture to alpha (1 = covered) over dur seconds (awaitable). Optional colour.
func fade(alpha: float, dur: float = 0.5, color = null) -> void:
	_faded.emit()   # a fade still running is finished at once
	if color != null:
		fade_rect.color = color
	elif alpha > 0.0 and fade_alpha <= 0.001:
		fade_rect.color = Color("#05060d")
	_fade = {"from": fade_alpha, "to": clampf(alpha, 0.0, 1.0), "t": 0.0, "dur": maxf(0.0, dur)}
	_fade_page = G.mode == "menu"
	if _fade.dur == 0.0 or is_equal_approx(fade_alpha, _fade.to):
		fade_alpha = _fade.to
		_fade.dur = 0.0
		_apply_fade()
		return
	await _faded


## A short dark moment of the world itself, apart from the fades the story and the pages ask for: neither ends the other.
func dip(on: bool) -> void:
	_dip = on
	if fade_alpha <= 0.001:
		fade_rect.color = Color("#05060d")


# The veil lies over the pages too. A story cut caught by a menu waits with the world, and its black stays off the page.
func _apply_fade() -> void:
	var a := maxf(fade_alpha, smoothstep(0.0, 1.0, _dip_k))
	if G.mode == "menu" and not _fade_page:
		a = 0.0
	fade_rect.modulate.a = a
	fade_rect.visible = a > 0.001
	fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP if a > 0.98 else Control.MOUSE_FILTER_IGNORE


func hurt(k: float = 0.6) -> void:
	hit = maxf(hit, clampf(k, 0, 1))


func saved() -> void:
	saved_t = 0.0


func update(rdt: float) -> void:
	# fade tween (smoothstep), real time
	# A smoothstep can already round to the target on the penultimate frame.
	# Finish on elapsed time so an awaiting title or scene always resumes.
	if _fade.dur > 0.0 and (_fade_page or G.mode != "menu"):
		_fade.t += rdt
		var k := clampf(_fade.t / _fade.dur, 0.0, 1.0)
		fade_alpha = lerpf(_fade.from, _fade.to, k * k * (3.0 - 2.0 * k))
		if k >= 1.0:
			fade_alpha = _fade.to
			_fade.dur = 0.0
		_apply_fade()
		if k >= 1.0:
			_faded.emit()
	if _dip_k != float(_dip) and G.mode != "menu":
		_dip_k = move_toward(_dip_k, float(_dip), rdt / (DIP_IN if _dip else DIP_OUT))
		_apply_fade()
	# vignettes follow the life total
	var mode: String = G.mode
	var active := mode == "play" or mode == "talk" or mode == "cutscene"
	var v: Dictionary = ui.model.vitals()
	if last_hp != null and active:
		var d: float = v.hp - last_hp
		if d < -0.5:
			hit = maxf(hit, clampf(0.35 + (-d / v.max_hp) * 2.2, 0, 1))
		elif d > 4.0:
			heal = maxf(heal, 0.8)
	last_hp = v.hp
	hit = maxf(0.0, hit - rdt * 1.5)
	heal = maxf(0.0, heal - rdt * 1.3)
	vig_hit.modulate.a = hit
	vig_heal.modulate.a = heal
	vig_hit.visible = hit > 0.0
	vig_heal.visible = heal > 0.0
	var low: bool = active and v.has and not v.dead and v.hp / v.max_hp < 0.3
	low_t = low_t + rdt if low else 0.0
	vig_low.visible = low
	if low:
		vig_low.modulate.a = 0.35 + 0.65 * (0.5 - 0.5 * cos(low_t / 1.15 * TAU))
	# letterbox (.7 s ease)
	var want := 1.0 if lb_on else 0.0
	if lb_k != want:
		lb_k = move_toward(lb_k, want, rdt / 0.7)
		_place_lbox()
	_update_banner(rdt)
	_update_foe(rdt)
	_update_toasts(rdt)
	if saved_t >= 0.0:
		saved_t += rdt
		var p := saved_t / 2.6
		saved_node.modulate.a = _kf(p, [[0.0, 0.0], [0.14, 1.0], [0.78, 1.0], [1.0, 0.0]])
		saved_node.position.x = size.x - 30 - saved_node.get_combined_minimum_size().x + 10.0 * (1.0 - _kf(p, [[0.0, 0.0], [0.14, 1.0]]))
		if p >= 1.0:
			saved_t = -1.0


## Piecewise-linear keyframes [[t, v], …] at p; eased = an ease-out between keys (the web's cubic-bezier(.3,.7,.2,1)).
static func _kf(p: float, keys: Array, eased := false) -> float:
	if p <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if p <= keys[i][0]:
			var a: Array = keys[i - 1]
			var b: Array = keys[i]
			var k: float = (p - a[0]) / maxf(b[0] - a[0], 1e-5)
			if eased:
				k = 1.0 - pow(1.0 - k, 3.0)
			return lerpf(a[1], b[1], k)
	return keys[keys.size() - 1][1]
