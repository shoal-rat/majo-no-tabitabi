extends Control
## HUD fight bars (web hud.js .hud-boss / .hud-struggle, combat type round #47).
## Boss / duel / shade: the name and its line on a strip of torn paper, under it one loaded stroke of the brush (crimson,
## the foe's element, violet) in a thin trough ruled with the pen, an ink diamond at each end; lost life stays a moment
## as a pale wash; it shivers in the last tenth. No numbers. 对波 (beam struggle): two washes pushing against each other
## in one trough, hers ochre from the left, theirs violet, a white spark where they meet, a crack flickering there when
## either side is under 20 % / over 82 % (the trough reddens and shivers when it is hers), and the mash key.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const HK = preload("res://ui/screens/hud/hk.gd")

const BW := 500.0
const BAR_X := 24.0
const BAR_W := 452.0
const STR_X := 18.0
const STR_W := 464.0
const STR_Y := 27.0
const STR_H := 13.0
const HINT_Y := 50.0
const BAR_H := 11.0
const FILLS := {"boss": Color("#c4322d"), "duel": T.BRASS, "shade": Color("#7a4fc0")}
const HERS := Color("#e39a2c")
const THEIRS := Color("#7347bd")
const WARN := Color("#ff6a4a")

const CRACK := [[.46, 0], [.58, 0], [.5, .3], [.7, .44], [.46, .7], [.56, 1], [.44, 1], [.34, .66], [.54, .46], [.34, .3]]

var _t := 0.0
# ---- boss ----
var boss: Control
var b_strip: Control
var b_rod: Control
var b_name: Label
var b_sub: Label
var b_bar: Control
var b_data := {}
var b_on := false
var b_k := 0.0
var b_kind := "boss"
var b_col := T.BRASS
var b_frac := 1.0
var b_f := -1.0
var b_g := 1.0
var b_gw := -1.0
var b_low := false
var b_bar_y := 46.0
# ---- struggle ----
var strg: Control
var s_ttl: Label
var s_strip: Control
var s_rod: Control
var s_draw: Control
var s_spark: Control
var s_star: Control
var s_crack: Control
var s_hint_tx: Label
var s_hint_tx2: Label
var s_key: Control
var s_key_box: Control
var s_key_lb: Label
var s_target := -1.0
var s_v := 0.5
var s_f := -1.0
var s_k := 0.0
var s_edge := false
var s_lose := false
var s_key_text := ""


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_boss()
	_build_struggle()


func layout(s: Vector2) -> void:
	boss.position = Vector2(roundf(s.x * 0.5 - BW * 0.5), 62.0 - 8.0 * (1.0 - b_k))
	strg.position = Vector2(roundf(s.x * 0.5 - BW * 0.5), roundf(s.y * 0.61))


# ---------------------------------------------------------------------------------------------------------------
# boss / duel / shade

func _build_boss() -> void:
	boss = Control.new()
	boss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss.size = Vector2(BW, 80)
	boss.visible = false
	boss.modulate.a = 0.0
	add_child(boss)
	b_strip = MvBox.make(boss, "strip", Rect2(0, 0, 220, 50))
	b_name = U.label(boss, "", "display", 21, T.INK, 700, 0.16, false, 1.3)
	b_sub = U.label(boss, "", "display", 12.5, T.INK2, 600, 0.12, false, 1.4)
	b_rod = MvBox.make(boss, "rod", Rect2(BAR_X, 0, BAR_W, BAR_H))
	b_bar = U.drawer(boss, Rect2(BAR_X, 0, BAR_W, BAR_H), _draw_boss_bar)
	U.drawer(b_rod, Rect2(0, 0, BAR_W, BAR_H), func(ci): _ends(ci, BAR_W, BAR_H, T.INK, T.INK)).show_behind_parent = true


## The two diamonds that hold a trough, ink on a rim of paper.
static func _ends(ci: Control, w: float, h: float, left: Color, right: Color) -> void:
	for side in 2:
		var c := Vector2(-9.0 if side == 0 else w + 9.0, h * 0.5)
		var col := left if side == 0 else right
		D_.diamond(ci, c + Vector2(0.5, 1.5), 14.5, T.a(T.INK, 0.35), T.a(T.INK, 0.35))
		D_.diamond(ci, c, 12.5, Color("#fdf7e9"), Color("#eddfc0"))
		D_.diamond(ci, c, 7.5, col, col)


func boss_set(d: Dictionary) -> void:
	if d.is_empty():
		b_data = {}
		b_on = false
		return
	var fresh := not b_on
	b_data = d
	b_on = true
	boss.visible = true
	b_kind = str(d.get("kind", "boss"))
	if not FILLS.has(b_kind):
		b_kind = "boss"
	var col = d.get("color")
	if col is String and col != "":
		col = Color(col)
	b_col = HK.on_paper(col) if col is Color else T.EL_WASH.get(str(d.get("element", "")), T.BRASS)
	var mx := float(d.get("max", d.get("max_hp", d.get("maxHp", 1.0))))
	b_frac = clampf(float(d.get("hp", 0.0)) / maxf(mx, 0.0001), 0.0, 1.0)
	if fresh:
		b_g = b_frac
		b_f = -1.0
	_boss_text()
	b_bar.queue_redraw()


func _boss_text() -> void:
	b_name.text = str(b_data.get("name", ""))
	var sub := str(b_data.get("sub", ""))
	b_sub.text = sub
	b_sub.visible = sub != ""
	var tw := HK.text_w(b_name)
	var sw := HK.text_w(b_sub)
	var h := 48.0 if b_sub.visible else 34.0
	b_strip.size = Vector2(maxf(210.0, maxf(tw, sw) + 64.0), h)
	b_strip.position = Vector2(roundf((BW - b_strip.size.x) * 0.5), -7)
	# the letter-spacing after the last letter is not part of the word: half of it back
	HK.place(b_name, roundf((BW - tw + 21.0 * 0.16) * 0.5), -4, 27)
	if b_sub.visible:
		HK.place(b_sub, roundf((BW - sw + 12.5 * 0.12) * 0.5), 22, 16)
	b_bar_y = h + 2.0
	b_rod.position.y = b_bar_y
	b_bar.position = Vector2(BAR_X, b_bar_y)


func relabel() -> void:
	if b_on:
		_boss_text()
	s_key_text = ""


## once per frame from the HUD: key_text = the mash key's label
func update(rdt: float, key_text: String) -> void:
	_t += rdt
	boss_update(rdt)
	struggle_update(rdt, key_text)


func boss_update(rdt: float) -> void:
	var k := HK.tw(b_k, 1.0 if b_on else 0.0, 0.4, rdt)
	if k != b_k:
		b_k = k
		var e := HK.ease(k)
		boss.modulate.a = e
		boss.position.y = 62.0 - 8.0 * (1.0 - e)
		if k <= 0.0:
			boss.visible = false
	if not b_on and b_k <= 0.0:
		return
	# setBar: the fill follows at once; the ghost trails behind a drop
	var frac := b_frac
	if b_g < frac:
		b_g = frac
	elif b_g - frac > 0.001:
		b_g = maxf(frac, b_g - maxf(0.05, (b_g - frac) * 1.6) * rdt)
	else:
		b_g = frac
	var f := roundf(frac * 500.0) / 500.0
	var g := roundf(b_g * 500.0) / 500.0
	var low := frac > 0.0 and frac < 0.1
	if f != b_f or g != b_gw or low or low != b_low:
		b_f = f
		b_gw = g
		if low or low != b_low:
			var shiv := low and fposmod(_t, 0.12) >= 0.06    # hud-shiver .12s steps(2)
			b_bar.position.x = BAR_X + (1.0 if shiv else 0.0)
			b_rod.position.x = b_bar.position.x
			b_rod.modulate = Color("#ffb9a4") if shiv else Color.WHITE
		b_low = low
		b_bar.queue_redraw()


func _draw_boss_bar(ci: Control) -> void:
	var c: Color = b_col if b_kind == "duel" else FILLS[b_kind]
	var r := Rect2(-1.5, -1.0, BAR_W + 3.0, BAR_H + 2.0)
	if b_gw > b_f:
		HK.brush(ci, r, b_gw, T.a(c.lerp(Color("#f0b9a4"), 0.35), 0.5), 2)
	if b_f > 0.0:
		HK.brush(ci, r, b_f, T.a(c, 0.9), 0)
		HK.brush(ci, r, b_f, T.a(c.darkened(0.12), 0.75), 1)
	for i in range(1, 10):                # tenths, ticked in with the pen
		var x := BAR_W * i / 10.0
		ci.draw_line(Vector2(x, BAR_H - (5.0 if i == 5 else 3.2)), Vector2(x, BAR_H), T.a(T.INK, 0.55), 1.0, true)


# ---------------------------------------------------------------------------------------------------------------
# 对波

func _build_struggle() -> void:
	strg = Control.new()
	strg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strg.size = Vector2(BW, 72)
	strg.pivot_offset = Vector2(BW * 0.5, 36)
	strg.visible = false
	strg.modulate.a = 0.0
	add_child(strg)
	s_strip = MvBox.make(strg, "strip", Rect2(0, -5, 110, 28))
	s_ttl = U.tlabel(strg, "ui.hud.struggle", {}, "display", 16, T.INK, 700, 0.4, false, 1.2)
	s_rod = MvBox.make(strg, "rod", Rect2(STR_X, STR_Y, STR_W, STR_H))
	U.drawer(s_rod, Rect2(0, 0, STR_W, STR_H), func(ci): _ends(ci, STR_W, STR_H, HERS, THEIRS)).show_behind_parent = true
	s_draw = U.drawer(strg, Rect2(STR_X, STR_Y, STR_W, STR_H), _draw_strg)
	s_spark = Control.new()
	s_spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s_spark.position.y = STR_Y + STR_H * 0.5
	strg.add_child(s_spark)
	U.drawer(s_spark, Rect2(-18, -18, 36, 36), func(ci): D_.dab(ci, ci.size * 0.5, 25, Color("#fff3cf", 0.3), 1))
	s_star = U.drawer(s_spark, Rect2(-20, -20, 40, 40), func(ci):
		U.star(ci, ci.size * 0.5, 34, Color("#ffe9b4", 0.8), PI * 0.25)
		U.star(ci, ci.size * 0.5, 30, Color.WHITE))
	s_star.pivot_offset = Vector2(20, 20)
	s_crack = U.drawer(s_spark, Rect2(-20, -20, 40, 40), _draw_crack)
	s_hint_tx = U.label(strg, "", "display", 14.5, T.STAR, 600, 0.16, true, 1.85)
	s_hint_tx2 = U.label(strg, "", "display", 14.5, T.STAR, 600, 0.16, true, 1.85)
	s_key = Control.new()
	s_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strg.add_child(s_key)
	s_key_box = MvBox.make(s_key, "keycap_paper", Rect2())
	s_key_lb = U.label(s_key, "", "display", 13, T.INK, 700, 0.06, false, 2.0)
	_strg_title()


func _strg_title() -> void:
	var tw := HK.text_w(s_ttl)
	s_strip.size.x = tw + 44.0
	s_strip.position.x = roundf((BW - s_strip.size.x) * 0.5)
	HK.place(s_ttl, roundf((BW - tw + 16.0 * 0.4) * 0.5), -1, 20)


func struggle_set(d: Dictionary) -> void:
	if d.is_empty():
		s_target = -1.0
		return
	var v := clampf(float(d.get("value", 0.5)), 0.0, 1.0)
	if s_target < 0.0:
		s_v = v
	s_target = v
	strg.visible = true


func struggle_update(rdt: float, key_text: String) -> void:
	var on := s_target >= 0.0
	var k := HK.tw(s_k, 1.0 if on else 0.0, 0.2 if on else 0.2, rdt)
	if k != s_k:
		s_k = k
		strg.modulate.a = k
		strg.scale = Vector2.ONE * lerpf(0.94, 1.0, HK.ease_back(k, 2.4) if on else k)
		if k <= 0.0:
			strg.visible = false
	if not on:
		return
	s_v = HK.damp(s_v, s_target, 14.0, rdt)
	var f := roundf(s_v * 400.0) / 400.0
	if f != s_f:
		s_f = f
		s_edge = f < 0.2 or f > 0.82
		if s_lose != (f < 0.2):
			s_lose = f < 0.2
			s_crack.queue_redraw()
		s_draw.queue_redraw()
	var shiv := s_lose and fposmod(_t, 0.1) >= 0.05
	s_rod.position.x = STR_X + (1.0 if shiv else 0.0)
	s_draw.position.x = s_rod.position.x
	s_rod.modulate = Color("#ffb09a") if shiv else Color.WHITE
	# the spark flickers and turns a quarter in .9 s; the crack shows half the time near a break
	var fl := 0.5 - 0.5 * cos(_t / 0.14 * PI)
	s_spark.position.x = STR_X + f * STR_W
	s_spark.scale = Vector2(lerpf(1.0, 0.94, fl), lerpf(1.0, 1.18, fl))
	s_star.rotation = fposmod(_t / 0.9, 1.0) * PI * 0.5
	s_crack.visible = s_edge and fposmod(_t, 0.13) < 0.065
	if key_text != s_key_text:
		s_key_text = key_text
		_strg_hint()
	# hud-mash .18s alternate: the key sinks 1.5u and shrinks to .93
	var m := 0.5 - 0.5 * cos(_t / 0.18 * PI)
	s_key.scale = Vector2.ONE * lerpf(1.0, 0.93, m)
	s_key.position.y = HINT_Y + 1.5 * m


func _strg_hint() -> void:
	# "连点 {key}": text, the mash key, text (gap 9u), centred, line 24u
	var parts := U.t("ui.hud.struggleHint", {"key": "\u0001"}).split("\u0001")
	s_hint_tx.text = parts[0].strip_edges() if parts.size() > 0 else ""
	s_hint_tx2.text = parts[1].strip_edges() if parts.size() > 1 else ""
	s_key_lb.text = s_key_text
	var kw := maxf(40.0, HK.text_w(s_key_lb) + 20.0)
	var w1 := HK.text_w(s_hint_tx)
	var w2 := HK.text_w(s_hint_tx2)
	var total := w1 + (9.0 if w1 > 0 else 0.0) + kw + (9.0 + w2 if w2 > 0 else 0.0)
	var x := roundf((BW - total) * 0.5)
	if w1 > 0:
		HK.place(s_hint_tx, x, HINT_Y, 24)
		x += w1 + 9.0
	s_key.position = Vector2(x, HINT_Y)
	s_key.size = Vector2(kw, 24)
	s_key.pivot_offset = Vector2(kw, 24) * 0.5
	s_key_box.size = Vector2(kw, 24)
	HK.place(s_key_lb, roundf((kw - HK.text_w(s_key_lb)) * 0.5), 0, 24)
	x += kw + 9.0
	s_hint_tx2.visible = w2 > 0
	if w2 > 0:
		HK.place(s_hint_tx2, x, HINT_Y, 24)


func _draw_strg(ci: Control) -> void:
	var r := Rect2(-1.5, -1.0, STR_W + 3.0, STR_H + 2.0)
	# theirs lies under hers and shows where hers ends
	HK.brush(ci, r, 1.0, T.a(THEIRS, 0.9), 2)
	if s_f > 0.0:
		var x := STR_W * s_f
		ci.draw_rect(Rect2(1, 1.5, x - 1, STR_H - 3), Color("#fbeccb"))
		HK.brush(ci, r, s_f, T.a(HERS, 0.95), 0)
		HK.brush(ci, r, s_f, T.a(Color("#d9791f"), 0.45), 3)
	for i in range(1, 8):
		var x := STR_W * i / 8.0
		ci.draw_line(Vector2(x, STR_H - (STR_H if i == 4 else 3.4)), Vector2(x, STR_H), T.a(T.INK, 0.5), 1.0, true)


func _draw_crack(ci: Control) -> void:
	var c := Vector2(20, 20)
	var top := Color("#ffe0d2") if s_lose else Color.WHITE
	var bot := WARN if s_lose else Color("#ffe3b0")
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for p in CRACK:
		pts.append(c + Vector2(-9 + 18 * p[0], -13 + 26 * p[1]))
		cols.append(top.lerp(bot, p[1]))
	ci.draw_polygon(pts, cols)
