extends RefCounted
## HUD kit: small shared helpers of the in-play HUD pieces (ui/screens/hud.gd and ui/screens/hud/*.gd).
## Lengths are design units (u); times are real seconds.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")


## A CSS transition stand-in: move `cur` toward `target` so a full 0→1 swing takes `dur` seconds.
static func tw(cur: float, target: float, dur: float, rdt: float) -> float:
	if dur <= 0.0:
		return target
	return move_toward(cur, target, rdt / dur)


## web util.js damp(a, b, lambda, dt)
static func damp(a: float, b: float, lam: float, dt: float) -> float:
	return lerpf(a, b, 1.0 - exp(-lam * dt))


## CSS `ease` (cubic-bezier(.25,.1,.25,1)) close enough for a 0..1 progress
static func ease(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


## CSS `cubic-bezier(.2,.8,.2,1)` (--ease) ≈ a strong ease-out
static func ease_out(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 - pow(1.0 - k, 3.0)


## an overshooting ease-out (cubic-bezier(.2,.8,.2,1.4/1.5)): peaks ~1.08 then settles
static func ease_back(k: float, s := 1.6) -> float:
	k = clampf(k, 0.0, 1.0) - 1.0
	return 1.0 + k * k * ((s + 1.0) * k + s)


## web keyframes mv-pulse (opacity 1 → .45 → 1) at time t over period p
static func pulse(t: float, p: float, lo := 0.45) -> float:
	return lerpf(1.0, lo, 0.5 - 0.5 * cos(fposmod(t, p) / p * TAU))


## Put a single-line Label so its baseline sits at `baseline` (CSS baseline alignment).
static func at_baseline(l: Label, x: float, baseline: float) -> void:
	l.position = Vector2(x, baseline - ascent(l))


static func ascent(l: Label) -> float:
	var f: Font = l.get_theme_font("font")
	return f.get_ascent(l.get_theme_font_size("font_size")) if f else 0.0


## The baseline inside a CSS line box of height `lh` (u) for a label (half-leading rule).
static func line_baseline(l: Label, lh: float) -> float:
	var f: Font = l.get_theme_font("font")
	if f == null:
		return lh * 0.8
	var fs := l.get_theme_font_size("font_size")
	var a := f.get_ascent(fs)
	var d := f.get_descent(fs)
	return (lh - (a + d)) * 0.5 + a


## Text width of a label's current text (no wrapping).
static func text_w(l: Label) -> float:
	var f: Font = l.get_theme_font("font")
	if f == null or l.text == "":
		return 0.0
	return f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


## Place a label in a CSS line box: left x, line top y, line height lh; returns its width.
static func place(l: Label, x: float, y: float, lh: float) -> float:
	var w := text_w(l)
	l.size = Vector2(w + 2.0, lh)
	at_baseline(l, x, y + line_baseline(l, lh))
	return w


## An arc with a soft glow under it (CSS stroke + drop-shadow(0 0 r c)). Angles in radians, screen space.
static func glow_arc(ci: CanvasItem, c: Vector2, r: float, a0: float, a1: float, w: float, col: Color, glow: Color, gw: float) -> void:
	if absf(a1 - a0) < 0.002:
		return
	if glow.a > 0.0:
		U.arc(ci, c, r, a0, a1, w + gw * 1.6, T.a(glow, glow.a * 0.35))
		U.arc(ci, c, r, a0, a1, w + gw * 0.7, T.a(glow, glow.a * 0.55))
	U.arc(ci, c, r, a0, a1, w, col)


## A vertical 3-stop gradient bar (CSS linear-gradient(180deg, c0, c1 mid, c2)).
static func vbar(ci: CanvasItem, r: Rect2, c0: Color, c1: Color, c2: Color, mid := 0.5) -> void:
	if r.size.x <= 0.01 or r.size.y <= 0.01:
		return
	U.vgrad(ci, r, c0, c1, c2, mid)


## A soft glow rectangle round `r` (CSS box-shadow 0 0 blur spread c), as a few expanding translucent rects.
static func glow_rect(ci: CanvasItem, r: Rect2, blur: float, col: Color, steps := 4) -> void:
	for i in steps:
		var k := float(i + 1) / steps
		var g := r.grow(blur * k)
		ci.draw_rect(g, T.a(col, col.a * (1.0 - k) * 0.5))


## A filled circle with a soft outer glow (CSS box-shadow 0 0 blur spread c on a round element).
static func glow_disc(ci: CanvasItem, c: Vector2, r: float, blur: float, col: Color, steps := 6) -> void:
	for i in steps:
		var k := float(steps - i) / steps
		ci.draw_circle(c, r + blur * k, T.a(col, col.a * (1.0 - k) * (1.0 - k) * 0.9 + 0.02), true, -1.0, true)


## The CSS halo of HUD text for draw_string (soft dark outline + drop)
static func halo_string(ci: CanvasItem, f: Font, pos: Vector2, s: String, fs: int, col: Color, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	ci.draw_string_outline(f, pos + Vector2(0, 1), s, align, w, fs, maxi(3, int(fs * 0.28)), Color(0.024, 0.031, 0.07, 0.5 * col.a))
	ci.draw_string(f, pos, s, align, w, fs, col)
