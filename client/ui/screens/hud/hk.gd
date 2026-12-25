extends RefCounted
## HUD kit: small shared helpers of the in-play HUD pieces (ui/screens/hud.gd and ui/screens/hud/*.gd).
## Lengths are design units (u); times are real seconds.

const T = preload("res://ui/theme/mv_tok.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")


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


## A colour chosen for the open picture as an ink that reads on paper: the same hue, pressed harder.
static func on_paper(c: Color) -> Color:
	if c.s < 0.16:
		return T.INK2
	return Color.from_hsv(c.h, clampf(c.s * 1.45, 0.55, 0.86), clampf(c.v * 0.66, 0.42, 0.68), c.a)


## A flat brush stroke along `r`, painted up to `k` (0..1) of its length. Both ends keep their round whatever the length.
static func brush(ci: CanvasItem, r: Rect2, k: float, col: Color, look := 0) -> void:
	var w := r.size.x * k
	if w < 0.5:
		return
	var tex := MvArt.painting("stroke%d" % (look % 4))
	var ts := tex.get_size()
	var cap := minf(r.size.y * 0.8, w * 0.5)
	var sc := ts.y * 0.8
	var full := maxf(r.size.x - cap * 2.0, 1.0)
	var mid := w - cap * 2.0
	var y := r.position.y
	var h := r.size.y
	ci.draw_texture_rect_region(tex, Rect2(r.position.x, y, cap, h), Rect2(0, 0, sc, ts.y), col)
	if mid > 0.0:
		ci.draw_texture_rect_region(tex, Rect2(r.position.x + cap, y, mid, h), Rect2(sc, 0, (ts.x - sc * 2.0) * mid / full, ts.y), col)
	ci.draw_texture_rect_region(tex, Rect2(r.position.x + cap + maxf(mid, 0.0), y, cap, h), Rect2(ts.x - sc, 0, sc, ts.y), col)


## One flick of a loaded brush from p to q, running dry towards q. A picture turned into place: no arrays, so a mark
## that moves every frame can use it.
static func flick(ci: CanvasItem, p: Vector2, q: Vector2, w: float, col: Color, look := 0) -> void:
	var d := q - p
	var h := w * 1.3
	ci.draw_set_transform(p, d.angle(), Vector2.ONE)
	ci.draw_texture_rect(MvArt.painting("dry%d" % (look % 3)), Rect2(-w * 0.2, -h * 0.5, d.length() + w * 0.4, h), false, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
