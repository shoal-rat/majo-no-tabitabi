extends RefCounted
## A page slipped between the leaves of the journey journal. The three
## little botanical pen drawings use the same distinguishing shapes as
## the actual plants. Render at the menu scale, with no new art download.
const K := preload("res://ui/screens/menu/kit.gd")
const U := preload("res://ui/widgets/mv_ui.gd")
const T := preload("res://ui/theme/mv_tok.gd")
const D_ := preload("res://ui/widgets/mv_draw.gd")
const NS := "story.ep1.herbs."
const GREEN := Color("4f8a5c")
const PALE := Color("a5bd5c")
const DARK := Color("35523f")
const PETAL := Color("fffcdf")
const OCHRE := Color("c48c3f")


static func draw_page(v: VBoxContainer, q: Dictionary) -> void:
	K.kick(v, [G.t(NS + "titleSmall"), G.t(NS + "page", {"n": q.caught})], 5)
	K.big(v, G.t(NS + "title"))
	K.ink_rule(v)
	for name: String in ["garlic", "sorrel", "chick"]:
		var row := K.hbox(v, 12)
		var art := U.drawer(row, Rect2(), _study.bind(name, q.pressed.has(name), name == q.guided))
		art.custom_minimum_size = Vector2(102, 83)
		var text := K.vbox(row, 2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		K.para(text, G.t(NS + name), "display", 18.0, T.INK, 600, 0.06, 1.35)
		K.para(text, G.t(NS + name + ".note"), "body", 15.0, T.INK, 400, 0.04, 1.52)
		K.gap(v, 7)


static func _line(ci, a: Vector2, b: Vector2, tint := DARK, width := 1.2) -> void:
	D_.pen(ci, a, b, width, tint, 5.0, 0.7)


static func _blade(ci, start: Vector2, end: Vector2, w: float, dart := false) -> void:
	var long := end - start
	var perp := long.orthogonal().normalized() * w
	for s: float in [1, -1]:
		var edge := PackedVector2Array()
		for j in 9:
			var u := float(j) / 8.0
			var width := sin(u * PI) * (1.0 - u * 0.22)
			if dart and j in [1, 2]:
				width = 1.13 if j == 1 else 0.72
				u -= 0.39 if j == 1 else 0.095
			edge.append(start + long * u + perp * (s * width))
		ci.draw_colored_polygon(edge, Color(PALE if s > 0 else GREEN, 0.45))
		D_.fill(ci, edge, PALE if s > 0 else GREEN, 1)
		D_.stroke(ci, edge, 1.1, DARK, 2.0, 5.0)
	_line(ci, start, end, DARK, 0.78)
	for j in 3:
		var t := 0.14 + 0.16 * j
		for s: float in [1, -1]:
			var center := start + t * long
			_line(ci, center, center + 0.19 * long + s * 0.55 * perp, Color("d0ce93"), 0.9)


static func _flower(ci, p: Vector2, radius: float, fork: bool) -> void:
	for j in (5 if fork else 6):
		var dir := Vector2.from_angle(0.47 + j * TAU / (5.0 if fork else 6.0)) * radius
		var cross := dir.orthogonal()
		var v := PackedVector2Array([p, p + dir * 0.58 - cross * 0.26, p + dir - cross * 0.18,
			p + dir * (0.62 if fork else 1.0), p + dir + cross * 0.18, p + dir * 0.58 + cross * 0.26, p])
		ci.draw_colored_polygon(v, PETAL)
		D_.stroke(ci, v, 0.85, DARK)
	ci.draw_circle(p, 0.26 * radius, OCHRE, true, -1.0, true)


static func _study(ci: Control, name: String, pressed: bool, guided: bool) -> void:
	var base := Vector2(33, 75)
	var mid := Vector2(46, 45)
	D_.dab(ci, Vector2(51, 41), 84, Color("#eabf6c", 0.36), name.length(), name.length())
	_line(ci, base, mid, DARK, 1.8)
	match name:
		"garlic":
			_blade(ci, base.lerp(mid, 0.23), Vector2(18, 30), 8)
			_blade(ci, base.lerp(mid, 0.46), Vector2(82, 31), 10)
			var hub := Vector2(50, 32)
			_line(ci, mid, hub)
			for j in 7:
				var p := hub + Vector2.from_angle(-PI + j * 0.54) * (15.0 + (j % 2) * 5.0)
				_line(ci, hub, p)
				_flower(ci, p, 5.7, false)
		"sorrel":
			_blade(ci, mid, Vector2(63, 5), 14, true)
			_blade(ci, base.lerp(mid, 0.56), Vector2(14, 17), 8, true)
		_:
			for j in 3:
				var p := Vector2(24 + j * 25, 30 - j % 2 * 16)
				_line(ci, mid, p)
				_blade(ci, mid.lerp(p, 0.28), p + Vector2(-14, 10), 5)
				_flower(ci, p, 11.8, true)
			_blade(ci, base.lerp(mid, 0.5), Vector2(66, 51), 8)
	if pressed:
		var p := Vector2(83, 60)
		D_.arc(ci, p, 10.6, -0.6, TAU - 0.3, 1.5, T.WINE)
		D_.sketch(ci, PackedVector2Array([p + Vector2(-6, 0), p + Vector2(-1, 5), p + Vector2(10, -8)]), 2.3, T.WINE)
	elif guided:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(80, 52), Vector2(91, 52), Vector2(91, 72),
			Vector2(85, 67), Vector2(80, 72)]), T.WINE)
