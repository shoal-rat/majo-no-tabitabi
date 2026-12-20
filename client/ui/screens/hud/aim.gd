extends Control
## HUD aim (web hud.js .hud-cross / .hud-lock): the thin ivory crosshair (a dot and four ticks that close in 3u and warm
## to rose when the aim rests on something that can be hit), the charge ring round it in the element's colour (pulsing
## when full), and the lock-on: four fine rose brackets turning once per 7 s, a star on top and a slim life bar under.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const HK = preload("res://ui/screens/hud/hk.gd")

const HOT := Color("#ffa597")
const LOCK := Color("#ff9a8e")

var cues := preload("res://ui/screens/hud/cues.gd").new()
var cross: Control
var lock: Control
var lock_sq: Control
var lock_draw: Control
var hot := false
var hot_k := 0.0
var charge := 0.0
var charge_a := 0.0
var full := false
var cc := Color("#ecd9a4")
var lock_hp := -1.0
var lock_on := false
var lock_blocked := false
var lock_duel := false
var _t := 0.0
var _cross_dirty := true
var _hp_sb := StyleBoxFlat.new()


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross = U.drawer(self, Rect2(-40, -40, 80, 80), _draw_cross)
	cross.set_meta("c", Vector2(40, 40))
	cross.add_child(cues)
	lock = Control.new()
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.visible = false
	add_child(lock)
	lock_sq = U.drawer(lock, Rect2(-28, -28, 56, 56), _draw_brackets)
	lock_sq.pivot_offset = Vector2(28, 28)
	lock_draw = U.drawer(lock, Rect2(-30, -46, 60, 90), _draw_lock)
	_hp_sb.bg_color = T.rgba(6, 10, 24, 0.7)
	_hp_sb.set_corner_radius_all(2)
	_hp_sb.border_color = T.rgba(236, 217, 164, 0.22)
	_hp_sb.set_border_width_all(1)
	_hp_sb.anti_aliasing = true


## the crosshair sits at the screen centre (its parent is full-rect)
func layout(s: Vector2) -> void:
	cross.position = s * 0.5 - Vector2(40, 40)


func update_cross(is_hot: bool, c: float, col: Color, rdt: float) -> void:
	cues.step(rdt)
	_t += rdt
	hot = is_hot
	var hk := HK.tw(hot_k, 1.0 if hot else 0.0, 0.12, rdt)
	var charging := c > 0.02
	var ca := HK.tw(charge_a, 1.0 if charging else 0.0, 0.15, rdt)
	var f := roundf(clampf(c, 0.0, 1.0) * 200.0) / 200.0
	var is_full := c >= 0.999
	if charging:
		if col != cc:
			cc = col
			_cross_dirty = true
	if hk != hot_k or ca != charge_a or (charging and f != charge) or is_full != full or is_full or _cross_dirty:
		hot_k = hk
		charge_a = ca
		if charging:
			charge = f
		full = is_full
		_cross_dirty = false
		cross.queue_redraw()


func _draw_cross(ci: Control) -> void:
	var c: Vector2 = ci.get_meta("c")
	var col := HOT if hot else T.STAR
	# charge ring: svg 54u, r 44 → 23.8u, stroke 3 → 1.6u, from the top clockwise
	if charge_a > 0.001:
		var r := 44.0 * 0.54
		var w := 3.0 * 0.54
		ci.draw_arc(c, r, 0, TAU, 64, T.rgba(8, 10, 22, 0.45 * charge_a), w, true)
		if full:
			# hud-full: drop-shadow 5u in the colour, brightness 1.3, alternating every .5 s
			var p := 0.5 - 0.5 * cos(_t / 0.5 * PI)
			HK.glow_arc(ci, c, r, -PI * 0.5, PI * 1.5, w, T.a(cc.lightened(0.25 * p), charge_a), T.a(cc, 0.8 * p * charge_a), 5.0)
		elif charge > 0.0:
			U.arc(ci, c, r, -PI * 0.5, -PI * 0.5 + TAU * charge, w, T.a(cc, charge_a))
	var sh := T.rgba(8, 10, 22, 0.45)
	var o := 3.0 * hot_k
	# the dot (4u, a 1u dark ring)
	ci.draw_circle(c, 3.0, T.rgba(8, 10, 22, 0.6), true, -1.0, true)
	ci.draw_circle(c, 2.0, col, true, -1.0, true)
	# four ticks: 1.2 × 6u, 8u from the centre (3u closer when hot)
	var rs := [Rect2(c.x - 0.6, c.y - 14 + o, 1.2, 6), Rect2(c.x - 0.6, c.y + 8 - o, 1.2, 6),
		Rect2(c.x - 14 + o, c.y - 0.6, 6, 1.2), Rect2(c.x + 8 - o, c.y - 0.6, 6, 1.2)]
	for r in rs:
		ci.draw_rect(r.grow(1.0), sh)
	for r in rs:
		ci.draw_rect(r, col)


## lock-on at a screen point; sc = the web's depth scale (0.7–2.6); hp = 0..1 or < 0 for none
func update_lock(on: bool, at: Vector2, sc: float, hp: float, rdt: float, blocked := false, duel := false) -> void:
	if on != lock_on:
		lock_on = on
		lock.visible = on
	if not on:
		return
	if lock_duel != duel:
		lock_duel = duel
		lock_sq.visible = not duel
		lock_draw.queue_redraw()
	if lock_blocked != blocked:
		lock_blocked = blocked
		lock_sq.modulate.a = 0.32 if blocked else 1.0
		lock_draw.queue_redraw()
	lock.position = at.round()
	var s := roundf(sc * 20.0) / 20.0
	lock.scale = Vector2(s, s)
	lock_sq.rotation = fposmod(lock_sq.rotation + rdt * TAU / 7.0, TAU)
	var f := roundf(clampf(hp, 0.0, 1.0) * 50.0) / 50.0 if hp >= 0.0 else 1.0
	if f != lock_hp:
		lock_hp = f
		lock_draw.queue_redraw()


func _bracket(ci: Control, pts: PackedVector2Array) -> void:
	ci.draw_polyline(pts, Color(0, 0, 0, 0.35), 4.0, true)
	ci.draw_polyline(pts, LOCK, 2.0, true)


func _draw_brackets(ci: Control) -> void:
	# 12×12u corners, 2u rose border, 4u outer radius (the border sits inside the box: centre line at 1u)
	for q in 4:
		var sx := 1.0 if q % 2 == 0 else -1.0
		var sy := 1.0 if q < 2 else -1.0
		var o := Vector2(0.0 if sx > 0 else 56.0, 0.0 if sy > 0 else 56.0)
		var pts := PackedVector2Array()
		pts.append(o + Vector2(1 * sx, 12 * sy))
		var cc2 := o + Vector2(5 * sx, 5 * sy)
		for i in 7:
			var a := PI + (PI * 0.5) * i / 6.0
			pts.append(cc2 + Vector2(cos(a) * 4 * sx, sin(a) * 4 * sy))
		pts.append(o + Vector2(12 * sx, 1 * sy))
		_bracket(ci, pts)


func _draw_lock(ci: Control) -> void:
	var c := Vector2(30, 46)      # the lock's origin inside this drawer
	if lock_blocked:
		var col := Color("#fbd68b")
		var d := Vector2(8, -8)
		ci.draw_arc(c, 12, 0, TAU, 32, Color("#151933ca"), 6.0, true)
		ci.draw_arc(c, 12, 0, TAU, 32, col, 2.6, true)
		ci.draw_line(c - d, c + d, Color("#151933"), 5.0, true)
		ci.draw_line(c - d, c + d, col, 2.6, true)
		return
	if lock_duel:
		# The teacher has a real boss bar. A second, full health bar on
		# her lock proxy hid the wind-up and never tracked a hit.
		var anchor := c + Vector2(0, -33)
		_bracket(ci, PackedVector2Array([anchor + Vector2(-11, -3), anchor + Vector2(0, 4), anchor + Vector2(11, -3)]))
		U.star(ci, anchor + Vector2(0, -6), 13, Color("#221937"))
		U.star(ci, anchor + Vector2(0, -6), 10, Color("#ffb4a8"))
		return
	U.star(ci, c + Vector2(0, -37 + 1), 12, Color(0, 0, 0, 0.6))
	U.star(ci, c + Vector2(0, -37), 10, Color("#ffb4a8"))
	# .hp: 52×4u at +36u, dark glass, faint brass hairline, life gradient
	var r := Rect2(c.x - 26, c.y + 36, 52, 4)
	ci.draw_style_box(_hp_sb, r)
	if lock_hp > 0.0:
		U.hgrad(ci, Rect2(r.position + Vector2(1, 1), Vector2((r.size.x - 2) * lock_hp, r.size.y - 2)), T.LIFE2, T.LIFE)
