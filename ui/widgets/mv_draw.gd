extends RefCounted
## Static drawing helpers of the grimoire look (gradient hairlines, masks, diamonds, arcs) and the label styler.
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
		l.add_theme_color_override("font_shadow_color", Color(0.024, 0.031, 0.07, 0.62))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 1)
		l.add_theme_constant_override("shadow_outline_size", maxi(3, int(size * 0.28)))
	else:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))



## A horizontal hairline that fades at both ends (CSS linear-gradient(90deg, transparent, c 20%, c 80%, transparent)).
static func hline(ci: CanvasItem, x0: float, x1: float, y: float, h: float, col: Color, fade := 0.2, fade_r := -1.0) -> void:
	if fade_r < 0.0:
		fade_r = fade
	var w := x1 - x0
	var xs := [x0, x0 + w * fade, x1 - w * fade_r, x1]
	var cs := [T.a(col, 0.0), col, col, T.a(col, 0.0)]
	for i in 3:
		if xs[i + 1] - xs[i] <= 0.001:
			continue
		ci.draw_polygon(PackedVector2Array([Vector2(xs[i], y), Vector2(xs[i + 1], y), Vector2(xs[i + 1], y + h), Vector2(xs[i], y + h)]),
			PackedColorArray([cs[i], cs[i + 1], cs[i + 1], cs[i]]))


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


## An arc stroke (radians, 0 = right, clockwise in screen space), with round caps.
static func arc(ci: CanvasItem, c: Vector2, r: float, a0: float, a1: float, w: float, col: Color, caps := true) -> void:
	if absf(a1 - a0) < 0.001 or col.a <= 0.0:
		return
	var n := maxi(8, int(absf(a1 - a0) * r / 3.0))
	ci.draw_arc(c, r, a0, a1, n, col, w, true)
	if caps:
		ci.draw_circle(c + Vector2(cos(a0), sin(a0)) * r, w * 0.5, col, true, -1.0, true)
		ci.draw_circle(c + Vector2(cos(a1), sin(a1)) * r, w * 0.5, col, true, -1.0, true)


