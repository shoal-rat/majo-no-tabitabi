extends Control
## HUD fight bars (web hud.js .hud-boss / .hud-struggle, combat type round #47).
## Boss / duel / shade: the name on a compass-style ribbon, a brass sub line, then a slim rod between two diamond caps,
## ticks every tenth above and below, a pale ghost trailing a drop, a gleam on the leading edge, a shiver in the last
## tenth. No numbers. 对波 (beam struggle): a small brass title between hairlines, her gold pushing from the left against
## the violet, ticks every eighth and a long one at the middle, a gleam and a turning star where the beams meet, a crack
## flickering there when either side is under 20 % / over 82 % (hers reddened and the rod shivers), and the mash key.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const HK = preload("res://ui/screens/hud/hk.gd")

const BW := 500.0
const BAR_X := 24.0
const BAR_W := 452.0
const STR_X := 18.0
const STR_W := 464.0
const FILLS := {
	"boss": [Color("#ffc2b2"), Color("#e05848"), Color("#9c2a26"), 0.5],
	"duel": [Color("#fff2cc"), Color("#d8a646"), Color("#8c6a22"), 0.55],
	"shade": [Color("#ddc8ff"), Color("#8a5fd8"), Color("#4b2c93"), 0.5],
}

const CRACK := [[.46, 0], [.58, 0], [.5, .3], [.7, .44], [.46, .7], [.56, 1], [.44, 1], [.34, .66], [.54, .46], [.34, .3]]

var _t := 0.0
# ---- boss ----
var boss: Control
var b_ribbon: Control
var b_name: Label
var b_sub: Label
var b_bar: Control
var b_data := {}
var b_on := false
var b_k := 0.0
var b_kind := "boss"
var b_col := Color("#d8a646")
var b_frac := 1.0
var b_f := -1.0
var b_g := 1.0
var b_gw := -1.0
var b_low := false
var b_bar_y := 46.0
# ---- struggle ----
var strg: Control
var s_ttl: Label
var s_rules: Control
var s_draw: Control
var s_spark: Control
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
	b_ribbon = U.drawer(boss, Rect2(), func(ci):
		var r := Rect2(Vector2.ZERO, ci.size)
		MvArt.nine(ci, "ribbon", Rect2(r.position + Vector2(0, 2), r.size), Vector4(46, 12, 46, 12), Vector4(46, 12, 46, 12), Color(0, 0, 0, 0.3))
		MvArt.nine(ci, "ribbon", r, Vector4(46, 12, 46, 12), Vector4(46, 12, 46, 12)))
	b_name = U.label(boss, "", "display", 20, T.STAR, 700, 0.2, true, 1.3)
	b_sub = U.label(boss, "", "display", 11.5, T.a(T.BRASS2, 0.92), 600, 0.3, true, 1.5)
	b_bar = U.drawer(boss, Rect2(0, 0, BW, 40), _draw_boss_bar)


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
	if not (col is Color):
		col = T.EL_COLOR.get(str(d.get("element", "")), Color("#d8a646"))
	b_col = col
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
	# .nm: inline-block, min-width 220u, padding 0 8u, ribbon border 12u 46u, margin −8u 0 −4u; line 20u × 1.3
	var tw := HK.text_w(b_name)
	var rw := maxf(220.0, tw + 16.0 + 92.0)
	b_ribbon.position = Vector2(roundf((BW - rw) * 0.5), -8)
	b_ribbon.size = Vector2(rw, 26 + 24)
	b_ribbon.queue_redraw()
	# the trailing letter-spacing (.2em) is part of the text box, as in the web
	HK.place(b_name, roundf((BW - tw) * 0.5), -8 + 12, 26)
	var y := -8.0 + 50.0 - 4.0
	if b_sub.visible:
		# margin-right −.3em centres the spaced letters
		var sw := HK.text_w(b_sub)
		HK.place(b_sub, roundf((BW - sw + 11.5 * 0.3) * 0.5), y, 17.25)
		y += 17.25
	b_bar_y = y + 8.0
	b_bar.position = Vector2(0, b_bar_y - 16.0)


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
		b_low = low
		b_bar.queue_redraw()


func _draw_boss_bar(ci: Control) -> void:
	var y0 := 16.0                       # the rod's top inside this drawer
	var shiv := b_low and fposmod(_t, 0.12) >= 0.06    # hud-shiver .12s steps(2)
	var bx := BAR_X + (1.0 if shiv else 0.0)
	var r := Rect2(bx, y0, BAR_W, 6)
	# diamond caps (12u, brass, 1u dark rim), 7u in from the ends
	for cx in [7.0 + 6.0, BW - 7.0 - 6.0]:
		U.diamond(ci, Vector2(cx, y0 + 3 + 1), 12, Color(0, 0, 0, 0.25), Color(0, 0, 0, 0.25))
		U.diamond(ci, Vector2(cx, y0 + 3), 12, Color("#fff3d0"), T.BRASS3, T.rgba(8, 10, 22, 0.75))
	# the rod: dark glass, 1u brass hairline outside, soft shadow
	ci.draw_rect(Rect2(r.position + Vector2(0, 2), r.size).grow(2), Color(0, 0, 0, 0.18))
	if shiv:
		HK.glow_rect(ci, r, 12, T.rgba(255, 90, 70, 0.55))
	ci.draw_rect(r.grow(1.0), T.rgba(255, 170, 140, 0.9) if shiv else T.rgba(236, 217, 164, 0.72))
	ci.draw_rect(r, T.rgba(6, 10, 24, 1.0))
	ci.draw_rect(r, T.rgba(6, 10, 24, 0.8))
	if b_gw > 0.0:
		ci.draw_rect(Rect2(r.position, Vector2(BAR_W * b_gw, 6)), T.rgba(255, 240, 214, 0.78))
	if b_f > 0.0:
		var fc: Array = FILLS[b_kind]
		var c1: Color = b_col if b_kind == "duel" else fc[1]
		var fr := Rect2(r.position, Vector2(BAR_W * b_f, 6))
		HK.vbar(ci, fr, fc[0], c1, fc[2], fc[3])
		ci.draw_rect(Rect2(fr.position, Vector2(fr.size.x, 1)), Color(1, 1, 1, 0.35))
	# ticks every tenth, 3u above and below the rod (rod ± 5u)
	for i in 10:
		var x := bx + BAR_W * i / 10.0
		ci.draw_rect(Rect2(x, y0 - 5, 1, 3), T.rgba(236, 217, 164, 0.7))
		ci.draw_rect(Rect2(x, y0 + 6 + 2, 1, 3), T.rgba(236, 217, 164, 0.7))
	# the gleam rides the leading edge
	if b_f > 0.0:
		var gx := BAR_X + roundf(b_f * BAR_W)
		var gr := Rect2(gx - 1, y0 + 3 - 11, 2, 22)
		HK.glow_rect(ci, gr, 7, T.rgba(255, 236, 200, 0.75))
		HK.vbar(ci, gr, Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0))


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
	s_ttl = U.tlabel(strg, "ui.hud.struggle", {}, "display", 15, T.BRASS2, 700, 0.6, true, 1.2)
	s_rules = U.drawer(strg, Rect2(0, 0, BW, 18), _draw_strg_rules)
	s_draw = U.drawer(strg, Rect2(0, 0, BW, 64), _draw_strg)
	s_spark = U.drawer(strg, Rect2(0, 29 + 2.5 - 20, 40, 40), _draw_spark)
	s_spark.pivot_offset = Vector2(20, 20)
	s_hint_tx = U.label(strg, "", "display", 13, T.BRASS2, 600, 0.3, true, 1.85)
	s_hint_tx2 = U.label(strg, "", "display", 13, T.BRASS2, 600, 0.3, true, 1.85)
	s_key = Control.new()
	s_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strg.add_child(s_key)
	s_key_box = MvBox.make(s_key, "medal_key", Rect2(), {"radius": Vector4.ONE * 12.0, "rad_center": Vector2(0.5, 0.3), "fill_mid": 0.78,
		"out_a": Vector2(0, 1.2), "out_a_c": T.BRASS, "sh2_off": Vector2.ZERO, "sh2_blur": 10.0, "sh2_c": T.rgba(236, 217, 164, 0.35)})
	s_key_lb = U.label(s_key, "", "display", 12, T.BRASS2, 700, 0.08, false, 2.0)
	_strg_title()


func _strg_title() -> void:
	# a title with hairlines (46×1u) either side, gap 12u; letter-spacing .6em balanced by margin-right
	var tw := HK.text_w(s_ttl)
	var total := 46.0 + 12.0 + tw + 12.0 + 46.0 + 15.0 * 0.6
	var x0 := (BW - total) * 0.5
	HK.place(s_ttl, roundf(x0 + 58.0), 0, 18)
	s_rules.set_meta("x", [x0, x0 + 58.0 + tw + 12.0])
	s_rules.queue_redraw()


func _draw_strg_rules(ci: Control) -> void:
	if not ci.has_meta("x"):
		return
	var xs: Array = ci.get_meta("x")
	U.hgrad(ci, Rect2(xs[0], 9, 46, 1), T.rgba(236, 217, 164, 0.0), T.rgba(236, 217, 164, 0.8))
	U.hgrad(ci, Rect2(xs[1], 9, 46, 1), T.rgba(236, 217, 164, 0.8), T.rgba(236, 217, 164, 0.0))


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
	s_f = f
	s_edge = f < 0.2 or f > 0.82
	s_lose = f < 0.2
	s_draw.queue_redraw()
	s_spark.position.x = STR_X + f * STR_W - 20.0
	s_spark.queue_redraw()
	if key_text != s_key_text:
		s_key_text = key_text
		_strg_hint()
	# hud-mash .18s alternate: the key sinks 1.5u and shrinks to .93, its ring brightens
	var m := 0.5 - 0.5 * cos(_t / 0.18 * PI)
	s_key.scale = Vector2.ONE * lerpf(1.0, 0.93, m)
	s_key.position.y = 46.0 + 1.5 * m
	s_key_box.set_param("out_a_c", T.BRASS.lerp(T.BRASS2, m))
	s_key_box.set_param("sh2_c", T.rgba(236, 217, 164, 0.35).lerp(T.rgba(255, 226, 160, 0.6), m))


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
		HK.place(s_hint_tx, x, 46, 24)
		x += w1 + 9.0
	s_key.position = Vector2(x, 46)
	s_key.size = Vector2(kw, 24)
	s_key.pivot_offset = Vector2(kw, 24) * 0.5
	s_key_box.size = Vector2(kw, 24)
	HK.place(s_key_lb, roundf((kw - HK.text_w(s_key_lb)) * 0.5), 0, 24)
	x += kw + 9.0
	s_hint_tx2.visible = w2 > 0
	if w2 > 0:
		HK.place(s_hint_tx2, x, 46, 24)


func _draw_strg(ci: Control) -> void:
	var ty := 29.0                        # track top (title 18u + margin 11u)
	var shiv := s_lose and fposmod(_t, 0.1) >= 0.05
	var tx := STR_X + (1.0 if shiv else 0.0)
	var tr := Rect2(tx, ty, STR_W, 5)
	# the violet track: brass hairline, a violet glow, a soft shadow
	ci.draw_rect(Rect2(tr.position + Vector2(0, 2), tr.size).grow(2), Color(0, 0, 0, 0.2))
	HK.glow_rect(ci, tr, 12, T.rgba(255, 90, 70, 0.55) if shiv else T.rgba(130, 90, 240, 0.45))
	ci.draw_rect(tr.grow(1.0), T.rgba(255, 170, 140, 0.9) if shiv else T.rgba(236, 217, 164, 0.75))
	HK.vbar(ci, tr, Color("#c3adff"), Color("#7650e0"), Color("#3b2089"), 0.45)
	# her gold from the left
	if s_f > 0.0:
		var mr := Rect2(tr.position, Vector2(STR_W * s_f, 5))
		HK.glow_rect(ci, mr, 9, T.rgba(255, 206, 110, 0.6), 3)
		HK.vbar(ci, mr, Color("#fffdf0"), Color("#ffd98a"), Color("#d8922e"), 0.45)
	# ticks every eighth (3u, above and below, rod ± 6u) and a long one at the middle
	for i in 8:
		var x := STR_X + STR_W * i / 8.0
		ci.draw_rect(Rect2(x, ty - 6, 1, 3), T.rgba(236, 217, 164, 0.75))
		ci.draw_rect(Rect2(x, ty + 5 + 3, 1, 3), T.rgba(236, 217, 164, 0.75))
	ci.draw_rect(Rect2(STR_X + STR_W * 0.5 - 0.75, ty - 6, 1.5, 17), T.rgba(255, 247, 232, 0.95))
	# diamond caps (13u) with a gem: gold on her side, violet on theirs
	var cy := ty + 2.5
	for side in 2:
		var cx := 2.0 + 6.5 if side == 0 else BW - 2.0 - 6.5
		var gem := Color("#ffd98a") if side == 0 else Color("#9b73ff")
		U.diamond(ci, Vector2(cx, cy + 1), 13, Color(0, 0, 0, 0.25), Color(0, 0, 0, 0.25))
		U.diamond(ci, Vector2(cx, cy), 13, Color("#fff3d0"), T.BRASS3, T.rgba(8, 10, 22, 0.75))
		U.diamond(ci, Vector2(cx, cy), 9, T.a(gem, 0.35), T.a(gem, 0.35))
		U.diamond(ci, Vector2(cx, cy), 6, gem, gem)


func _draw_spark(ci: Control) -> void:
	var c := Vector2(20, 20)
	# the gleam (2×32u, white, flickers taller every .14 s)
	var fl := 0.5 - 0.5 * cos(_t / 0.14 * PI)
	var h := 32.0 * lerpf(1.0, 1.25, fl)
	var gr := Rect2(c.x - 1, c.y - h * 0.5, 2, h)
	HK.glow_rect(ci, gr, 8, T.rgba(255, 236, 190, 0.8 * lerpf(1.0, 0.8, fl)))
	HK.vbar(ci, gr, Color(1, 1, 1, 0), T.a(Color.WHITE, lerpf(1.0, 0.8, fl)), Color(1, 1, 1, 0))
	# the turning star (18u, a quarter turn per .9 s)
	var rot := fposmod(_t / 0.9, 1.0) * PI * 0.5
	U.star(ci, c, 30, T.rgba(255, 230, 168, 0.35), rot)
	U.star(ci, c, 18, Color.WHITE, rot)
	# the crack (hud-crack .13s steps(2)): shown half the time near a break
	if s_edge and fposmod(_t, 0.13) < 0.065:
		var top := Color("#ffd2c4") if s_lose else Color.WHITE
		var bot := Color("#ff7a5a") if s_lose else Color("#ffe3b0")
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for p in CRACK:
			pts.append(c + Vector2(-9 + 18 * p[0], -11 + 22 * p[1]))
			cols.append(top.lerp(bot, p[1]))
		ci.draw_polygon(pts, cols)
