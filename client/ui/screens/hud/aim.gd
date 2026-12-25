extends Control
## HUD aim (web hud.js .hud-cross / .hud-lock): the crosshair (a dot and four touches of the pen, body white on ink, that
## close in 3u and warm to red when the aim rests on something that can be hit), the charge as a stroke round it in the
## element's colour (pulsing when full), and the lock-on: four corners in warm red turning once per 7 s, a star on top
## and a short stroke of life under it. All of it stands on the open picture, so every mark has ink under it.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const HK = preload("res://ui/screens/hud/hk.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")

const HOT := Color("#ff7d62")
const LOCK := Color("#ff6248")
const AXES: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
const UNDER := Color(0.13, 0.08, 0.07, 0.72)      # the ink under a mark on the picture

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
		var w := 2.6
		ci.draw_arc(c, r, 0, TAU, 64, T.a(UNDER, 0.42 * charge_a), w + 2.0, true)
		if full:
			# hud-full: it swells and lightens, alternating every .5 s
			var p := 0.5 - 0.5 * cos(_t / 0.5 * PI)
			ci.draw_arc(c, r, 0, TAU, 64, T.a(cc, 0.42 * p * charge_a), w + 6.0, true)
			U.arc(ci, c, r, -PI * 0.5, PI * 1.5, w + 0.8 * p, T.a(cc.lightened(0.3 * p), charge_a), false)
		elif charge > 0.0:
			U.arc(ci, c, r, -PI * 0.5, -PI * 0.5 + TAU * charge, w + 2.4, T.a(UNDER, 0.6 * charge_a))
			U.arc(ci, c, r, -PI * 0.5, -PI * 0.5 + TAU * charge, w, T.a(cc, charge_a))
	var o := 3.0 * hot_k
	ci.draw_circle(c, 3.1, UNDER, true, -1.0, true)
	ci.draw_circle(c, 2.0, col, true, -1.0, true)
	# four touches of the pen, 6u long, 8u from the centre (3u closer when hot): pressed outside, lifted towards the aim
	for i in 4:
		var d := AXES[i]
		HK.flick(ci, c + d * (15.0 - o), c + d * (7.4 - o), 4.2, UNDER)
		HK.flick(ci, c + d * (14.4 - o), c + d * (7.8 - o), 2.3, col)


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
	D_.stroke(ci, pts, 6.2, UNDER, 1.5, 1.5)
	D_.stroke(ci, pts, 3.7, LOCK, 2.0, 2.0)


func _draw_brackets(ci: Control) -> void:
	# 14×14u corners, 4u outer radius (centre line at 1u)
	for q in 4:
		var sx := 1.0 if q % 2 == 0 else -1.0
		var sy := 1.0 if q < 2 else -1.0
		var o := Vector2(0.0 if sx > 0 else 56.0, 0.0 if sy > 0 else 56.0)
		var pts := PackedVector2Array()
		pts.append(o + Vector2(1 * sx, 14 * sy))
		var cc2 := o + Vector2(5 * sx, 5 * sy)
		for i in 7:
			var a := PI + (PI * 0.5) * i / 6.0
			pts.append(cc2 + Vector2(cos(a) * 4 * sx, sin(a) * 4 * sy))
		pts.append(o + Vector2(14 * sx, 1 * sy))
		_bracket(ci, pts)


func _draw_lock(ci: Control) -> void:
	var c := Vector2(30, 46)      # the lock's origin inside this drawer
	if lock_blocked:
		var col := Color("#ffc65c")
		var d := Vector2(8, -8)
		for k in 2:
			var ink := UNDER if k == 0 else col
			var w := 5.8 if k == 0 else 3.0
			D_.arc(ci, c, 12, -1.0, TAU - 1.0, w, ink, false)
			ci.draw_line(c - d, c + d, ink, w, true)
		return
	if lock_duel:
		# The teacher has a real boss bar. A second, full health bar on
		# her lock proxy hid the wind-up and never tracked a hit.
		var anchor := c + Vector2(0, -33)
		_bracket(ci, PackedVector2Array([anchor + Vector2(-11, -3), anchor + Vector2(0, 4), anchor + Vector2(11, -3)]))
		U.star(ci, anchor + Vector2(0, -6), 15, UNDER)
		U.star(ci, anchor + Vector2(0, -6), 11, Color("#ffd2c2"))
		return
	U.star(ci, c + Vector2(0, -37), 14, UNDER)
	U.star(ci, c + Vector2(0, -37), 10, Color("#ffd2c2"))
	# .hp: 52u at +38u, a strip of paper with what is left painted on it
	HK.brush(ci, Rect2(c.x - 29, c.y + 33.5, 58, 11), 1.0, UNDER, 1)
	HK.brush(ci, Rect2(c.x - 27, c.y + 35.5, 54, 7), 1.0, Color("#fbf0d8"), 2)
	HK.brush(ci, Rect2(c.x - 27, c.y + 35.5, 54, 7), 1.0, Color("#fbf0d8"), 0)
	for i in 2:
		HK.brush(ci, Rect2(c.x - 27, c.y + 35.0, 54, 8), lock_hp, Color("#d0342c"), i)
