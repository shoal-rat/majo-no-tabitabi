extends Control
## HUD vitals crest (web hud.js "vitals", .hud-vit / .hud-crest / .hud-orb): a round of paper with a little night painted
## on it, her on the broom before the moon (the shade slides over it as the Veil deepens); life and mana as two 270°
## strokes of the brush round it, over a pencil line (fill at once, a pale wash trailing a drop); the numbers on a slip
## that comes out from under it, the status chips below that.
## It rests (dims to .5, numbers fade and slide 6u left, .6 s) while she is whole and out of a fight.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const HK = preload("res://ui/screens/hud/hk.gd")
const Cords = preload("res://systems/knots/cords.gd")

const D := 96.0                       # crest size (u)
const LIFE_R := 40.0
const MANA_R := 32.0
const LIFE_INK := Color("#c23630")
const LOW_INK := Color("#e8392c")
const A0 := 0.75 * PI                 # arcs start bottom-left (135°) and run 270° clockwise over the top
const SPAN := 1.5 * PI
const BARS_X := D + 8.0               # gap 8u
const BARS_Y := 15.5                  # (96 − 65) / 2: the column is centred on the crest
const SLIP_X := 34.0                  # so far the slip reaches in under the crest
const MANA_INK := Color("#2b4a92")

var life := {"f": -1.0, "g": 1.0}
var mana := {"f": -1.0, "g": 1.0}
var arcs: Control
var life_arc: Control                 # apart: near the end it pulses
var sky: Control
var shade: Control
var bars: Control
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
var num_box: Control
var _slip_w := 0.0


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(D + 8 + 160, D)
	MvBox.make(self, "medallion", Rect2(0, 0, D, D), {"ring_a": Vector2(2.6, 1.1), "ring_b": Vector2.ZERO})
	U.drawer(self, Rect2(0, 0, D, D), func(ci):
		var c: Vector2 = ci.size * 0.5
		for r in [LIFE_R, MANA_R]:
			D_.arc(ci, c, r, A0, A0 + SPAN, 1.0, T.a(T.INK3, 0.75), false)
		D_.star(ci, Vector2(D * 0.5, D - 10.5), 11, T.INK2))
	arcs = U.drawer(self, Rect2(0, 0, D, D), _draw_arcs)
	life_arc = U.drawer(self, Rect2(0, 0, D, D), func(ci): _arc(ci, LIFE_R, life.f, 6.6, LOW_INK if low else LIFE_INK))
	MvBox.make(self, "orb", Rect2(21.5, 21.5, 53, 53), {"fill0": Color("#6d86bd"), "fill1": Color("#435791"), "fill2": Color("#2f3f72")})
	# what stays inside the round of the night
	sky = U.drawer(self, Rect2(23, 23, 50, 50), func(ci): ci.draw_circle(ci.size * 0.5, 25.0, Color.WHITE, true, -1.0, true))
	sky.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	U.drawer(sky, Rect2(0, 0, 50, 50), func(ci):
		ci.draw_circle(Vector2(25, 22), 14.5, Color("#ffedbd"), true, -1.0, true)
		D_.dab(ci, Vector2(25, 22), 31, Color("#f0b85c", 0.62), 2, 0.6))
	shade = U.drawer(sky, Rect2(0, 0, 32, 32), func(ci):
		ci.draw_circle(Vector2(16, 16), 15.2, Color("#2b3866"), true, -1.0, true)
		ci.draw_arc(Vector2(16, 16), 15.0, deg_to_rad(20), deg_to_rad(170), 24, T.a(T.MOON, 0.45), 0.9, true))
	U.drawer(self, Rect2(23, 23, 50, 50), func(ci): D_.paint(ci, "witch", Rect2(2, 13, 45, 28), Color.WHITE, -0.10))
	# numbers
	bars = Control.new()
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.position = Vector2(BARS_X, BARS_Y)
	bars.size = Vector2(160, 65)
	add_child(bars)
	num_box = MvBox.make(bars, "strip", Rect2(-SLIP_X, -7, SLIP_X + 60, 53))
	life_num = U.label(bars, "", "display", 22, T.INK, 700, 0.01, false, 1.0)
	life_of = U.label(bars, "", "display", 13, T.INK3, 600, 0.06, false, 1.0)
	U.drawer(bars, Rect2(-1, 25, 10, 10), func(ci): D_.dab(ci, ci.size * 0.5, 9.5, T.MANA, 1))
	mana_num = U.label(bars, "", "display", 17, MANA_INK, 700, 0, false, 1.0)
	status_row = HBoxContainer.new()
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_theme_constant_override("separation", 6)
	status_row.position = Vector2(2, 51)
	status_row.size = Vector2(160, 21)
	bars.add_child(status_row)
	for s in T.STATUS:
		chips[s] = {"node": _chip(s), "on": false, "t": 1.0}
	_build_brew()
	_build_knot()
	move_child(bars, 0)                 # the slip with the numbers comes out from under the crest


## The knot that works just now (systems/knots): its cord, its name, and a line under them as long as its time.
func _build_knot() -> void:
	knot = Control.new()
	knot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knot.set_meta("bg", MvBox.make(knot, "status", Rect2()))
	knot.set_meta("ring", U.drawer(knot, Rect2(4, 0, 21, 21), func(ci):
		if _knot_id != "":
			Cords.draw(ci, _knot_id, Vector2(10.5, 10.5), 9.0, HK.on_paper(G.sys("knots").tint(_knot_id)))))
	knot.set_meta("lb", U.label(knot, "", "body", 12.5, T.INK, 500, 0.08, false, 1.0))
	knot.set_meta("time", U.drawer(knot, Rect2(0, 18, 10, 3), func(ci):
		if _knot_id != "":
			ci.draw_line(Vector2(9, 1.5), Vector2(9 + (ci.size.x - 18) * _knot_k, 1.5), HK.on_paper(G.sys("knots").tint(_knot_id)), 1.6, true)))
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
	brew.set_meta("lb", U.label(brew, "", "body", 12.5, T.INK, 500, 0.08, false, 1.0))
	status_row.add_child(brew)
	brew.visible = false


func _update_brew() -> void:
	var F = G.sys("campfire")
	var id: String = F.brewed() if F else ""
	if id != _brew_id:
		_brew_id = id
		brew.visible = id != ""
		if id != "":
			_brew_col = HK.on_paper(F.tint(id))
			brew.get_meta("lb").text = G.t("campfire.brew.%s.name" % id)
			_size_chip(brew)
	if id != "":
		var f := snappedf(F.left() / F.span(id), 0.01)
		if f != _brew_f:
			_brew_f = f
			brew.get_meta("ring").queue_redraw()


func _chip(s: String) -> Control:
	var col: Color = T.EL_WASH[T.STATUS_ICON[s]]
	var chip := Control.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := MvBox.make(chip, "status", Rect2(), {"ring_a_c": col})
	var ic := U.icon(chip, T.STATUS_ICON[s], 13, col)
	ic.position = Vector2(6, 4)
	var l := U.tlabel(chip, "core.status." + s, {}, "display", 12, T.INK, 600, 0.08, false, 1.0)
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
		life_num.add_theme_color_override("font_color", LOW_INK if low else T.INK)
		life_arc.self_modulate.a = 1.0
		dirty = true
	if dirty:
		arcs.queue_redraw()
		life_arc.queue_redraw()
	if low:
		life_arc.self_modulate.a = HK.pulse(_t, 0.7, 0.62)
	# numbers (text only when a value changes)
	var hp := int(ceil(v.hp))
	var mx := int(round(v.max_hp))
	var mp := int(floor(v.mana))
	if hp != _hp or mx != _max:
		if mx != _max:
			_slip_w = 0.0
		_hp = hp
		_max = mx
		life_num.text = str(hp)
		life_of.text = "/ " + str(mx)
		_num_w = HK.place(life_num, 0, 0, 22)
		var bl := HK.line_baseline(life_num, 22)
		life_of.size = Vector2(HK.text_w(life_of) + 2, 13)
		HK.at_baseline(life_of, _num_w + 5, bl)
		_slip_w = maxf(_slip_w, _num_w + 5 + life_of.size.x + 12)      # it does not jump about with the digits
		num_box.size.x = SLIP_X + _slip_w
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
	# the shade comes in from the side as the Veil deepens; on an ordinary day it is out of sight
	var vl := roundf(clampf(veil, 0.0, 1.0) * 50.0) / 50.0
	if vl != _veil:
		_veil = vl
		var k := 1.0 - vl
		shade.visible = vl > 0.0
		shade.position = Vector2(25 - 16 + k * 27.0, 22 - 16 - k * 11.0)
	# rest: .6 s
	var rk := HK.tw(rest_k, 1.0 if rest_on and _knot_id == "" else 0.0, 0.6, rdt)
	if rk != rest_k:
		rest_k = rk
		var e := HK.ease(rk)
		modulate.a = lerpf(1.0, 0.72, e)
		bars.modulate.a = 1.0 - e
		bars.position.x = BARS_X - 6.0 * e


func _arc(ci: Control, r: float, pct: float, w: float, col: Color) -> void:
	if pct > 0.0:
		D_.arc(ci, ci.size * 0.5, r, A0, A0 + SPAN * pct, w, col)


func _draw_arcs(ci: Control) -> void:
	_arc(ci, LIFE_R, life.get("gw", 0.0), 5.6, T.a(T.LIFE, 0.36))
	_arc(ci, MANA_R, mana.get("gw", 0.0), 4.0, T.a(T.MANA, 0.36))
	_arc(ci, MANA_R, mana.f, 4.8, T.MANA2)
