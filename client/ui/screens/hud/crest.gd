extends Control
## HUD vitals crest (web hud.js "vitals", .hud-vit / .hud-crest / .hud-orb): the little sky (sun, and the Moon sliding
## over it as the Veil deepens) in a brass-rimmed medallion with the astrolabe ring; life and mana as two 270° arcs
## round it (fill at once, a pale ghost trailing a drop); the numbers and the status chips beside it.
## It rests (dims to .5, numbers fade and slide 6u left, .6 s) while she is whole and out of a fight.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const HK = preload("res://ui/screens/hud/hk.gd")
const Cords = preload("res://systems/knots/cords.gd")

const D := 96.0                       # crest size (u)
const ARC_K := 0.96                   # svg viewBox 100 → 96u
const A0 := 0.75 * PI                 # arcs start bottom-left (135°) and run 270° clockwise over the top
const SPAN := 1.5 * PI
const BARS_X := D + 8.0               # gap 8u
const BARS_Y := 15.5                  # (96 − 65) / 2: the column is centred on the crest

var life := {"f": -1.0, "g": 1.0}
var mana := {"f": -1.0, "g": 1.0}
var arcs: Control
var sky: Control
var sun: Control
var moon: Control
var star: Control
var bars: Control
var wash: Control
var life_num: Label
var life_of: Label
var mana_num: Label
var status_row: HBoxContainer
var chips := {}                       # status -> {node, on, t}
var brew: Control
var knot: Control
var _knot_id := ""
var _knot_k := 1.0
var _knot_t := 0.0
var _brew_id := ""
var _brew_f := 1.0
var _brew_col := Color.WHITE
var low := false
var _t := 0.0
var rest_k := 0.0
var _hp := -1
var _max := -1
var _mp := -1
var _veil := -1.0
var _num_w := 0.0


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(D + 8 + 160, D)
	wash = U.drawer(self, Rect2(48, 0, 194, 80), func(ci):
		U.hgrad(ci, Rect2(0, 6, 190, 53), Color("#091832eb"), Color("#0a193700"))
		U.hgrad(ci, Rect2(35, 58, 127, 1), T.a(T.BRASS2, 0.65), Color.TRANSPARENT))
	arcs = U.drawer(self, Rect2(0, 0, D, D), _draw_arcs)
	MvBox.make(self, "orb", Rect2(21, 21, 54, 54))
	# .hud-orb .in: a 42u window (overflow hidden) with the sun and the moon
	sky = U.drawer(self, Rect2(27, 27, 42, 42), func(ci): ci.draw_circle(ci.size * 0.5, 21.0, Color.WHITE, true, -1.0, true))
	sky.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	U.drawer(sky, Rect2(0, 0, 42, 42), _draw_sun_glow)
	sun = MvBox.make(sky, "", Rect2(11, 11, 20, 20), {"radius": Vector4.ONE * 10.0, "fill_kind": 2, "fill0": Color("#fffbea"),
		"fill1": Color("#ffe39a"), "fill2": Color("#ffbf62"), "fill_mid": 0.55, "rad_center": Vector2(0.5, 0.5), "rad_size": Vector2(0.5, 0.5)})
	moon = U.drawer(sky, Rect2(0, 0, 21, 21), _draw_moon)
	star = U.drawer(self, Rect2(D * 0.5 - 9.5, D - 1 - 15 - 2, 19, 19), func(ci):
		var c: Vector2 = ci.size * 0.5
		U.star(ci, c + Vector2(0, 1), 17, Color(0, 0, 0, 0.35))
		U.star(ci, c, 15, T.BRASS2))
	# numbers
	bars = Control.new()
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.position = Vector2(BARS_X, BARS_Y)
	bars.size = Vector2(160, 65)
	add_child(bars)
	life_num = U.label(bars, "", "display", 22, Color("#fff4ef"), 700, 0.01, true, 1.0)
	life_of = U.label(bars, "", "display", 13, T.BRASS2, 600, 0.06, true, 1.0)
	U.drawer(bars, Rect2(0, 24 + 3, 7, 7), func(ci): U.star(ci, ci.size * 0.5, 7, T.MANA))
	mana_num = U.label(bars, "", "display", 16, Color("#cfe3ff"), 600, 0, true, 1.0)
	status_row = HBoxContainer.new()
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_theme_constant_override("separation", 6)
	status_row.position = Vector2(0, 48)
	status_row.size = Vector2(160, 21)
	bars.add_child(status_row)
	for s in T.STATUS:
		chips[s] = {"node": _chip(s), "on": false, "t": 1.0}
	_build_brew()
	_build_knot()


## The knot that works just now (systems/knots): its cord, its name, and a line under them as long as its time.
func _build_knot() -> void:
	knot = Control.new()
	knot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knot.set_meta("bg", MvBox.make(knot, "status", Rect2()))
	knot.set_meta("ring", U.drawer(knot, Rect2(4, 0, 21, 21), func(ci):
		if _knot_id != "":
			Cords.draw(ci, _knot_id, Vector2(10.5, 10.5), 9.0, G.sys("knots").tint(_knot_id).lightened(0.25))))
	knot.set_meta("lb", U.label(knot, "", "display", 11.5, T.STAR, 600, 0.08, true, 1.0))
	knot.set_meta("time", U.drawer(knot, Rect2(0, 18, 10, 3), func(ci):
		if _knot_id != "":
			ci.draw_line(Vector2(9, 1.5), Vector2(9 + (ci.size.x - 18) * _knot_k, 1.5), T.a(G.sys("knots").tint(_knot_id).lightened(0.3), 0.95), 1.6, true)))
	status_row.add_child(knot)
	knot.visible = false


func _update_knot(rdt: float) -> void:
	var N = G.sys("knots")
	var id: String = N.sign_id if N else ""
	if id != _knot_id:
		_knot_id = id
		knot.visible = id != ""
		_knot_t = 0.0
		if id != "":
			knot.get_meta("lb").text = G.t("knots.%s.name" % id)
			var w := HK.place(knot.get_meta("lb"), 29, 0, 21) + 38.0
			knot.custom_minimum_size = Vector2(w, 21)
			knot.size = Vector2(w, 21)
			knot.pivot_offset = Vector2(w, 21) * 0.5
			knot.get_meta("bg").size = Vector2(w, 21)
			knot.get_meta("time").size = Vector2(w, 3)
			knot.get_meta("ring").queue_redraw()
	if id == "":
		return
	if _knot_t < 1.0:
		_knot_t = minf(1.0, _knot_t + rdt / 0.25)
		knot.scale = Vector2.ONE * lerpf(0.5, 1.0, HK.ease_back(_knot_t, 2.2))
	var k := snappedf(N.sign_k, 0.02)
	if k != _knot_k or _knot_t < 1.0:
		_knot_k = k
		knot.get_meta("time").queue_redraw()


## What she drank at a fire (systems/campfire): its name, and a ring round a dot of its colour that runs out with it.
func _build_brew() -> void:
	brew = Control.new()
	brew.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brew.set_meta("bg", MvBox.make(brew, "status", Rect2()))
	brew.set_meta("ring", U.drawer(brew, Rect2(6, 4, 13, 13), func(ci):
		ci.draw_circle(Vector2(6.5, 6.5), 2.6, _brew_col, true, -1.0, true)
		ci.draw_arc(Vector2(6.5, 6.5), 5.4, -PI * 0.5, -PI * 0.5 + TAU * maxf(0.02, _brew_f), 28, _brew_col, 1.7, true)))
	brew.set_meta("lb", U.label(brew, "", "display", 11.5, T.STAR, 600, 0.08, true, 1.0))
	status_row.add_child(brew)
	brew.visible = false


func _update_brew() -> void:
	var F = G.sys("campfire")
	var id: String = F.brewed() if F else ""
	if id != _brew_id:
		_brew_id = id
		brew.visible = id != ""
		if id != "":
			_brew_col = F.tint(id)
			brew.get_meta("lb").text = G.t("campfire.brew.%s.name" % id)
			_size_chip(brew)
	if id != "":
		var f := snappedf(F.left() / F.span(id), 0.01)
		if f != _brew_f:
			_brew_f = f
			brew.get_meta("ring").queue_redraw()


func _chip(s: String) -> Control:
	var col: Color = T.EL_COLOR[T.STATUS_ICON[s]]
	var chip := Control.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := MvBox.make(chip, "status", Rect2(), {"ring_a_c": col})
	var ic := U.icon(chip, T.STATUS_ICON[s], 13, col)
	ic.position = Vector2(6, 4)
	var l := U.tlabel(chip, "core.status." + s, {}, "display", 11.5, T.STAR, 600, 0.08, true, 1.0)
	chip.set_meta("bg", bg)
	chip.set_meta("lb", l)
	status_row.add_child(chip)
	_size_chip(chip)
	chip.visible = false
	return chip


func _size_chip(chip: Control) -> void:
	var l: Label = chip.get_meta("lb")
	var w := HK.place(l, 6 + 13 + 4, 0, 21)
	var cw := 6 + 13 + 4 + w + 9
	chip.custom_minimum_size = Vector2(cw, 21)
	chip.size = Vector2(cw, 21)
	chip.pivot_offset = Vector2(cw, 21) * 0.5
	var bg: Control = chip.get_meta("bg")
	bg.size = Vector2(cw, 21)


func relabel() -> void:
	for s in chips:
		_size_chip(chips[s].node)
	_brew_id = ""
	_knot_id = ""


## web setArc: the fill follows at once; the ghost trails a drop (≥ .05/s, faster for big drops)
static func _step_arc(b: Dictionary, frac: float, rdt: float) -> bool:
	frac = clampf(frac, 0.0, 1.0)
	if b.g < frac:
		b.g = frac
	elif b.g - frac > 0.001:
		b.g = maxf(frac, b.g - maxf(0.05, (b.g - frac) * 1.6) * rdt)
	else:
		b.g = frac
	var f := roundf(frac * 400.0) / 400.0
	var g := roundf(b.g * 400.0) / 400.0
	if f != b.f or g != b.get("gw", -1.0):
		b.f = f
		b.gw = g
		return true
	return false


func update(v: Dictionary, veil: float, rest_on: bool, rdt: float) -> void:
	_t += rdt
	_update_brew()
	_update_knot(rdt)
	var dirty := _step_arc(life, v.hp / v.max_hp, rdt)
	dirty = _step_arc(mana, v.mana / v.max_mana, rdt) or dirty
	var is_low: bool = v.hp / v.max_hp < 0.3 and not v.dead
	if is_low != low:
		low = is_low
		life_num.add_theme_color_override("font_color", Color("#ffb0a6") if low else Color("#fff4ef"))
		dirty = true
	if dirty or low:
		arcs.queue_redraw()
	# numbers (text only when a value changes)
	var hp := int(ceil(v.hp))
	var mx := int(round(v.max_hp))
	var mp := int(floor(v.mana))
	if hp != _hp or mx != _max:
		_hp = hp
		_max = mx
		life_num.text = str(hp)
		life_of.text = "/ " + str(mx)
		_num_w = HK.place(life_num, 0, 0, 22)
		var bl := HK.line_baseline(life_num, 22)
		life_of.size = Vector2(HK.text_w(life_of) + 2, 13)
		HK.at_baseline(life_of, _num_w + 5, bl)
	if mp != _mp:
		_mp = mp
		mana_num.text = str(mp)
		HK.place(mana_num, 14, 23, 16)
	# status chips pop in (hud-st-in .25s overshoot)
	for s in T.STATUS:
		var c: Dictionary = chips[s]
		var on: bool = v.get(s, false)
		if on != c.on:
			c.on = on
			c.node.visible = on
			c.t = 0.0
		if on and c.t < 1.0:
			c.t = minf(1.0, c.t + rdt / 0.25)
			c.node.scale = Vector2.ONE * lerpf(0.5, 1.0, HK.ease_back(c.t, 2.2))
			c.node.modulate.a = clampf(c.t * 1.6, 0.0, 1.0)
	# the little sky: the Moon slides over the Sun as the Veil deepens
	var vl := roundf(clampf(veil, 0.0, 1.0) * 50.0) / 50.0
	if vl != _veil:
		_veil = vl
		var k := 1.0 - vl
		moon.position = Vector2(21 - 10.5 + k * 21.0, 21 - 10.5 - k * 9.0)
	# rest: .6 s
	var rk := HK.tw(rest_k, 1.0 if rest_on and _knot_id == "" else 0.0, 0.6, rdt)
	if rk != rest_k:
		rest_k = rk
		var e := HK.ease(rk)
		modulate.a = lerpf(1.0, 0.72, e)
		wash.modulate.a = 1.0 - e
		bars.modulate.a = 1.0 - e
		bars.position.x = BARS_X - 6.0 * e


func _arc(ci: Control, r: float, pct: float, w: float, col: Color, glow := Color(0, 0, 0, 0)) -> void:
	if pct <= 0.0:
		return
	var c := Vector2(D, D) * 0.5
	if glow.a > 0.0:
		HK.glow_arc(ci, c, r, A0, A0 + SPAN * pct, w, col, glow, 2.0)
	else:
		U.arc(ci, c, r, A0, A0 + SPAN * pct, w, col)


func _draw_arcs(ci: Control) -> void:
	var c := Vector2(D, D) * 0.5
	# crest::before — the astrolabe ring (inset 15u) in brass, with the crest's soft drop shadow
	U.mask(ci, "astrolabe", c + Vector2(0, 2), Vector2(68, 68), Color(0, 0, 0, 0.28))
	U.mask(ci, "astrolabe", c, Vector2(66, 66), T.a(T.BRASS2, 0.95))
	var lr := 45.0 * ARC_K
	var mr := 37.5 * ARC_K
	_arc(ci, lr, 1.0, 7.5 * ARC_K, T.rgba(6, 10, 24, 0.62))
	_arc(ci, lr, life.get("gw", 0.0), 5.0 * ARC_K, T.rgba(255, 240, 214, 0.72))
	var la := HK.pulse(_t, 0.7) if low else 1.0
	_arc(ci, lr, life.f, 5.0 * ARC_K, T.a(T.LIFE, la), T.rgba(232, 104, 92, 0.55 * la))
	_arc(ci, mr, 1.0, 4.6 * ARC_K, T.rgba(6, 10, 24, 0.62))
	_arc(ci, mr, mana.get("gw", 0.0), 2.8 * ARC_K, T.rgba(220, 236, 255, 0.55))
	_arc(ci, mr, mana.f, 2.8 * ARC_K, T.MANA, T.rgba(120, 178, 255, 0.55))


func _draw_sun_glow(ci: Control) -> void:
	# .sun box-shadow: 0 0 8u 3u rgba(255,206,120,.7), 0 0 18u 7u rgba(255,180,90,.25)
	var c := Vector2(21, 21)
	HK.glow_disc(ci, c, 10.0 + 7.0, 18.0, T.rgba(255, 180, 90, 0.25))
	HK.glow_disc(ci, c, 10.0 + 3.0, 8.0, T.rgba(255, 206, 120, 0.7))


func _draw_moon(ci: Control) -> void:
	# a night disc; the inset shadow (-2u -2u 5u, cool blue) lights its lower-right rim
	var c := Vector2(10.5, 10.5)
	ci.draw_circle(c, 10.5, Color("#0b1024"), true, -1.0, true)
	for i in 3:
		var w := 2.6 - i * 0.8
		ci.draw_arc(c, 10.5 - w * 0.5 - 0.2, deg_to_rad(-30), deg_to_rad(120), 24, T.rgba(140, 160, 240, 0.16 + i * 0.1), w, true)
