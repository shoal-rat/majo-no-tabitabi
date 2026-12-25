extends RefCounted
## Static drawing helpers of the sketchbook (pen strokes, washes, masks, diamonds, arcs) and the label styler.
## Kept apart from mv_ui.gd so its widget classes can reach them through a constant.

const T = preload("res://ui/theme/mv_tok.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")


static func style_label(l: Control, role := "body", size := 15.0, color := T.STAR, weight := 400, spacing := 0.0,
		halo := false, lh := 1.4) -> void:
	l.add_theme_font_override("font", MvFonts.face(role, weight, spacing, size))
	l.add_theme_font_size_override("font_size", int(round(size)))
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", int(round((lh - 1.34) * size)))
	if halo:
		l.add_theme_color_override("font_shadow_color", Color(0.095, 0.062, 0.10, 0.66))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 1)
		l.add_theme_constant_override("shadow_outline_size", maxi(3, int(size * 0.28)))
	else:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	if not l.is_inside_tree():
		l.notification(Control.NOTIFICATION_THEME_CHANGED)     # else it would be measured in the default font until it is shown


## A pen line through `pts`, `w` u wide, thinning over its first `t0` and last `t1` u. All pen lines go through here.
static func stroke(ci: CanvasItem, pts: PackedVector2Array, w: float, col: Color, t0 := 0.0, t1 := 0.0, seed := 0.0) -> void:
	var n := pts.size()
	if n < 2 or col.a <= 0.002:
		return
	var total := 0.0
	for i in range(1, n):
		total += pts[i].distance_to(pts[i - 1])
	if total < 0.01:
		return
	var h := w * 0.5 / 0.7                       # the line fills seven tenths of the tile's height
	var tile := maxf(32.0 * h, 150.0)
	var vs := PackedVector2Array()
	var uv := PackedVector2Array()
	var cs := PackedColorArray()
	var ix := PackedInt32Array()
	vs.resize(n * 2)
	uv.resize(n * 2)
	cs.resize(n * 2)
	ix.resize((n - 1) * 6)
	var at := 0.0
	for i in n:
		if i > 0:
			at += pts[i].distance_to(pts[i - 1])
		var d := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
		var k := 1.0
		if t0 > 0.0:
			k = minf(k, 0.12 + 0.88 * smoothstep(0.0, t0, at))
		if t1 > 0.0:
			k = minf(k, 0.12 + 0.88 * smoothstep(0.0, t1, total - at))
		var side := (d.orthogonal().normalized() if d.length_squared() > 0.0 else Vector2.UP) * h * k
		vs[i * 2] = pts[i] + side
		vs[i * 2 + 1] = pts[i] - side
		var u := at / tile + seed
		uv[i * 2] = Vector2(u, 0.0)
		uv[i * 2 + 1] = Vector2(u, 1.0)
		cs[i * 2] = col
		cs[i * 2 + 1] = col
		if i > 0:
			var q := (i - 1) * 6
			var o := (i - 1) * 2
			ix[q] = o
			ix[q + 1] = o + 1
			ix[q + 2] = o + 2
			ix[q + 3] = o + 1
			ix[q + 4] = o + 3
			ix[q + 5] = o + 2
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), ix, vs, cs, uv, PackedInt32Array(), PackedFloat32Array(), MvArt.ink().get_rid())


## A straight pen line from a to b, not quite straight.
static func pen(ci: CanvasItem, a: Vector2, b: Vector2, w: float, col: Color, taper := 6.0, wobble := 0.45) -> void:
	var l := a.distance_to(b)
	if l < 0.5:
		return
	var n := clampi(int(l / 14.0) + 2, 2, 60)
	var side := (b - a).orthogonal() / l
	var s := a.x * 0.37 + a.y * 0.71 + l * 0.13
	var pts := PackedVector2Array()
	pts.resize(n)
	for i in n:
		var u := float(i) / (n - 1)
		var x := u * l
		pts[i] = a.lerp(b, u) + side * wobble * (sin(x * 0.047 + s) * 0.65 + sin(x * 0.13 + s * 2.3) * 0.35)
	stroke(ci, pts, w, col, minf(taper, l * 0.4), minf(taper, l * 0.4), fposmod(s * 0.17, 1.0))


## A horizontal rule: one pen stroke that is pressed in the middle and lifts at both ends (fade = the share of it).
static func hline(ci: CanvasItem, x0: float, x1: float, y: float, h: float, col: Color, fade := 0.2, fade_r := -1.0) -> void:
	if fade_r < 0.0:
		fade_r = fade
	var w := x1 - x0
	if w < 1.0 or col.a <= 0.002:
		return
	var n := clampi(int(w / 16.0) + 2, 3, 64)
	var s := x0 * 0.31 + y * 0.83
	var pts := PackedVector2Array()
	pts.resize(n)
	for i in n:
		var x := w * i / (n - 1)
		pts[i] = Vector2(x0 + x, y + h * 0.5 + 0.32 * (sin(x * 0.041 + s) + 0.6 * sin(x * 0.117 + s * 1.7)))
	stroke(ci, pts, h * 1.25, col, minf(w * fade, 60.0), minf(w * fade_r, 60.0), fposmod(s * 0.19, 1.0))


## A frame ruled by hand: two pen lines a side, crossing a little at the corners.
static func pen_frame(ci: CanvasItem, r: Rect2, col: Color, w := 1.0, over := 5.0, gap := 3.5) -> void:
	for k in (2 if gap > 0.0 else 1):
		var q := r.grow(-gap * k)
		var o := over if k == 0 else over * 0.3
		var ww := w if k == 0 else w * 0.55
		var c := col if k == 0 else Color(col, col.a * 0.8)
		pen(ci, q.position + Vector2(-o, 0), Vector2(q.end.x + o * 0.6, q.position.y), ww, c, 4.0)
		pen(ci, Vector2(q.position.x - o * 0.5, q.end.y), q.end + Vector2(o, 0), ww, c, 4.0)
		pen(ci, q.position + Vector2(0, -o * 0.7), Vector2(q.position.x, q.end.y + o), ww, c, 4.0)
		pen(ci, Vector2(q.end.x, q.position.y - o), q.end + Vector2(0, o * 0.5), ww, c, 4.0)


## A wash laid in one go: a flat brush stroke the size of `r`, its edges dried darker. `look` picks one of the strokes.
static func swash(ci: CanvasItem, r: Rect2, col: Color, look := 0) -> void:
	ci.draw_texture_rect(MvArt.painting("stroke%d" % (look % 4)), r, false, col)


## A round dab of the brush.
static func dab(ci: CanvasItem, c: Vector2, d: float, col: Color, look := 0, rot := 0.0) -> void:
	ci.draw_set_transform(c, rot, Vector2.ONE)
	ci.draw_texture_rect(MvArt.painting("dab%d" % (look % 3)), Rect2(-d * 0.5, -d * 0.5, d, d), false, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A painted picture fitted into `r`, turned by `rot`.
static func paint(ci: CanvasItem, name: String, r: Rect2, col := Color.WHITE, rot := 0.0) -> void:
	var t := MvArt.painting(name)
	var ts := t.get_size()
	var k := minf(r.size.x / ts.x, r.size.y / ts.y)
	ci.draw_set_transform(r.get_center(), rot, Vector2.ONE)
	ci.draw_texture_rect(t, Rect2(-ts * k * 0.5, ts * k), false, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A gradient bar (left → right colours), e.g. fills and trailing ghosts.
static func hgrad(ci: CanvasItem, r: Rect2, c0: Color, c1: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([c0, c1, c1, c0]))


static func vgrad(ci: CanvasItem, r: Rect2, c0: Color, c1: Color, c2 = null, mid := 0.5) -> void:
	if c2 == null:
		ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			PackedColorArray([c0, c0, c1, c1]))
		return
	var ym := r.position.y + r.size.y * mid
	vgrad(ci, Rect2(r.position, Vector2(r.size.x, ym - r.position.y)), c0, c1)
	vgrad(ci, Rect2(Vector2(r.position.x, ym), Vector2(r.size.x, r.end.y - ym)), c1, c2)


## An ornament mask (star4 / flourish / astrolabe) tinted, centred at `c` with size `s` (u), rotated `rot` radians.
static func mask(ci: CanvasItem, name: String, c: Vector2, s: Vector2, col: Color, rot := 0.0) -> void:
	var tex := MvArt.orn(name, s.x)
	if rot == 0.0:
		ci.draw_texture_rect(tex, Rect2(c - s * 0.5, s), false, col)
	else:
		ci.draw_set_transform(c, rot, Vector2.ONE)
		ci.draw_texture_rect(tex, Rect2(-s * 0.5, s), false, col)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func star(ci: CanvasItem, c: Vector2, sz: float, col: Color, rot := 0.0) -> void:
	mask(ci, "star4", c, Vector2(sz, sz), col, rot)


## A diamond (a square turned 45°) with a light-to-dark brass fill, as the bar caps.
static func diamond(ci: CanvasItem, c: Vector2, s: float, c0: Color, c1: Color, rim := Color(0, 0, 0, 0)) -> void:
	var h := s * 0.7071
	var pts := PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, 0), c + Vector2(0, h), c + Vector2(-h, 0)])
	if rim.a > 0.0:
		var hr := h + 1.2
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -hr), c + Vector2(hr, 0), c + Vector2(0, hr), c + Vector2(-hr, 0)]), rim)
	ci.draw_polygon(pts, PackedColorArray([c0, c0.lerp(c1, 0.5), c1, c0.lerp(c1, 0.5)]))


## An arc in one stroke of the brush (radians, 0 = right, clockwise in screen space).
static func arc(ci: CanvasItem, c: Vector2, r: float, a0: float, a1: float, w: float, col: Color, caps := true) -> void:
	if absf(a1 - a0) < 0.001 or col.a <= 0.0:
		return
	var n := maxi(8, int(absf(a1 - a0) * r / 3.0))
	var pts := PackedVector2Array()
	pts.resize(n + 1)
	for i in n + 1:
		pts[i] = c + Vector2.from_angle(lerpf(a0, a1, float(i) / n)) * r
	stroke(ci, pts, w, col, w * 0.7 if caps else 0.0, w * 0.7 if caps else 0.0, a0 * 0.31)


## One stroke laid in `r` whatever its length: both ends keep their shape, only the middle gives. Painted from c0 to c1.
static func lay(ci: CanvasItem, r: Rect2, c0: Color, c1: Color, look := 0, dry := false) -> void:
	if r.size.x < 0.5 or r.size.y < 0.5:
		return
	var tex := MvArt.painting(("dry%d" % (look % 3)) if dry else ("stroke%d" % (look % 4)))
	var nat := r.size.y * tex.get_width() / tex.get_height()      # its length at this height
	var head := minf(nat * 0.045, r.size.x * 0.4)
	var tail := minf(nat * (0.26 if dry else 0.045), r.size.x * (0.3 if dry else 0.4))
	var xs := PackedFloat32Array([0.0, head, r.size.x - tail, r.size.x])
	var us := PackedFloat32Array([0.0, 0.045, 0.74 if dry else 0.955, 1.0])
	var vs := PackedVector2Array()
	var uv := PackedVector2Array()
	var cs := PackedColorArray()
	for i in 4:
		var c := c0.lerp(c1, xs[i] / r.size.x)
		for y in 2:
			vs.append(r.position + Vector2(xs[i], r.size.y * y))
			uv.append(Vector2(us[i], y))
			cs.append(c)
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), PackedInt32Array([0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4, 4, 5, 6, 5, 7, 6]),
		vs, cs, uv, PackedInt32Array(), PackedFloat32Array(), tex.get_rid())


## A broad dry brush pulled over `r` from left to right, from c0 to c1: `hairs` strokes one under the other, none as long
## as the next. `k` 0…1: how far it has come.
static func brush(ci: CanvasItem, r: Rect2, c0: Color, c1: Color, seed := 0.0, k := 1.0, hairs := 4) -> void:
	var h := r.size.y / (hairs + 0.7) * 1.7
	for i in hairs:
		var a := fposmod(sin(seed * 7.3 + i * 2.4) * 43.7, 1.0)
		var b := fposmod(sin(seed * 3.1 + i * 5.7) * 91.3, 1.0)
		var edge := absf(i - (hairs - 1) * 0.5) / maxf(1.0, (hairs - 1) * 0.5)      # the outer hairs are the short ones
		var x0 := r.size.x * 0.05 * a * (0.4 + edge)
		var x1 := (r.size.x * (1.0 - 0.10 * edge - 0.12 * b) - x0) * k
		lay(ci, Rect2(r.position + Vector2(x0, r.size.y / (hairs + 0.7) * i), Vector2(x1, h)), c0, c1, i + int(seed * 3.0), true)


## A ring drawn round something in one go: the pen comes round, misses where it began and runs on a little outside it.
static func loop(ci: CanvasItem, c: Vector2, r: Vector2, w: float, col: Color, from := -2.1, over := 0.55) -> void:
	var n := clampi(int(r.x * 1.4), 18, 72)
	var pts := PackedVector2Array()
	pts.resize(n + 1)
	for i in n + 1:
		var u := float(i) / n
		var a := from + (TAU + over) * u
		pts[i] = c + Vector2.from_angle(a) * r * (0.955 + 0.10 * u + 0.018 * sin(a * 2.0 + r.x))
	stroke(ci, pts, w, col, r.x * 0.35, r.x * 0.9, from * 0.31)


## A pen drawing: one line through `pts`, bent where they bend and broken off where they turn sharply.
static func sketch(ci: CanvasItem, pts: PackedVector2Array, w: float, col: Color) -> void:
	var n := pts.size()
	var from := 0
	for i in range(1, n):
		var last := i == n - 1
		if not last and absf((pts[i] - pts[i - 1]).angle_to(pts[i + 1] - pts[i])) < 1.05:
			continue
		var line := PackedVector2Array()
		for j in range(from, i):
			var a := pts[maxi(j - 1, from)]
			var d := pts[mini(j + 2, i)]
			var steps := maxi(1, int(pts[j].distance_to(pts[j + 1]) / 3.0))
			for s in steps:
				line.append(pts[j].cubic_interpolate(pts[j + 1], a, d, float(s) / steps))
		line.append(pts[i])
		stroke(ci, line, w, col, w * 3.0 if from == 0 else w * 0.5, w * 3.0 if last else w * 0.5, from * 0.23)
		from = i


## A shape filled with the brush: the pigment lies unevenly in it.
static func fill(ci: CanvasItem, pts: PackedVector2Array, col: Color, look := 0) -> void:
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	var side := maxf(maxf(r.size.x, r.size.y), 1.0)
	var uv := PackedVector2Array()
	for p in pts:
		uv.append(Vector2(0.5, 0.5) + (p - r.get_center()) / side * 0.62)
	ci.draw_colored_polygon(pts, col, uv, MvArt.painting("dab%d" % (look % 3)))
