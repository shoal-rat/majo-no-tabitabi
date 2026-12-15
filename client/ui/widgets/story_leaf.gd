extends Control
## A single illuminated leaf, shared by the prop close-up and the journal.
## Draw only on reveal or resize. The whole passage is immediately legible.
const U := preload("res://ui/widgets/mv_ui.gd")
const F := preload("res://ui/theme/mv_fonts.gd")
const PAPER := Vector2(554, 410)
const MARK := Color("aa7741")
const WINE := Color("913947")

var heading := ""
var passage := ""
var footer := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func write(title: String, copy: String, hint := "") -> void:
	heading = title
	passage = copy
	footer = hint
	queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or passage.is_empty():
		return
	var k := minf(size.x / PAPER.x, size.y / PAPER.y)
	draw_set_transform((size - PAPER * k) * 0.5, 0.0, Vector2(k, k))
	for i in 6:
		draw_rect(Rect2(Vector2(1, 5), PAPER).grow(i * 1.65), Color(0.06, 0.03, 0.13, 0.083))
	var box := Rect2(Vector2.ZERO, PAPER)
	draw_rect(box, Color("fff3d5"))
	draw_rect(box.grow(-1.5), Color("edd4a1"), false, 3.0)
	draw_rect(box.grow(-12.0), Color("d8b27d"), false, 1.2)
	draw_rect(box.grow(-17.0), Color("daba84"), false, 0.8)
	for s in [-1, 1]:
		var x := PAPER.x * 0.5 + float(s) * (PAPER.x * 0.5 - 16.0)
		U.star(self, Vector2(x, 16), 14, MARK)
		U.star(self, Vector2(x, PAPER.y - 16), 14, MARK)
		draw_line(Vector2(x, 51), Vector2(x - s * 110, 51), Color("cda876"), 1.3, true)
		U.star(self, Vector2(x - s * 110, 51), 8, MARK)
	_text(heading, 60, 30, true, WINE, 287)
	_plate()
	var rows := passage.split("\n", false)
	for j in rows.size():
		var y := 238.0 + j * 44.0
		draw_line(Vector2(42, y + 11), Vector2(512, y + 11), Color("dfc594"), 0.93, true)
		_text(rows[j], y, 27, false, Color("382537"), 469)
	if not footer.is_empty():
		_text(footer, 377, 19, true, Color("844239"), 466)
	else:
		var g := Vector2(PAPER.x * 0.5, 369)
		draw_line(g - Vector2(86, 0), g + Vector2(86, 0), MARK, 1.5, true)
		for j in 3:
			U.star(self, g + Vector2((j - 1) * 31, 0), 16 if j == 1 else 8, MARK)


func _text(s: String, baseline: float, px: int, bold: bool, ink: Color, cap: float) -> void:
	var font := F.display(640, 0.042, px) if bold else F.body(0.016, px)
	while px > 16 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x > cap:
		px -= 1
	draw_string(font, Vector2(0, baseline), s, HORIZONTAL_ALIGNMENT_CENTER, PAPER.x, px, ink)


func _plate() -> void:
	var base := Rect2(40, 86, 474, 103)
	for i in 12:
		var step := i / 11.0
		draw_rect(Rect2(40, 86 + i * 8.5, 474, 9.5), Color("354570").lerp(Color("ac91aa"), step))
	var arc := PackedVector2Array()
	var shift := Vector2(8, -8)
	var alpha := acos(shift.length() / 36.6)
	var moon := Vector2(112, 111)
	for i in 23:
		var theta := shift.angle() - alpha - (TAU - 2.0 * alpha) * i / 22.0
		arc.append(moon + Vector2.from_angle(theta) * 18.3)
	for i in range(1, 17):
		var theta := shift.angle() + PI - alpha + 2.0 * alpha * i / 17.0
		arc.append(moon + shift + Vector2.from_angle(theta) * 18.3)
	draw_colored_polygon(arc, Color("ffe6af"))
	draw_polyline(arc, Color("ffe5a7"), 0.82, true)
	for j in 15:
		var at := Vector2(58 + (j * 179) % 432, 93 + (j * 23) % 32)
		U.star(self, at, 4 if j % 4 else 8, Color("fdf5db"))
	for j in 3:
		var v := Vector2(58 + 172 * j, 122 + 6 * j)
		draw_line(v, v + Vector2(54, 0), Color("97b3c2"), 1.7, true)
		draw_line(v + Vector2(12, 4), v + Vector2(77, 4), Color("97b3c2"), 1.3, true)
	_ridge([143, 125, 141, 118, 139, 116, 121, 145, 137, 141, 108, 121, 134], Color("7ea9ab"))
	_ridge([158, 134, 168, 180, 161, 130, 102, 132, 141, 135, 160, 150, 153], Color("37566a"))
	_ridge([171, 146, 155, 181, 178, 154, 151, 148, 157, 167, 162, 124, 149], Color("254255"))
	var path := PackedVector2Array([Vector2(185, 186), Vector2(292, 171), Vector2(246, 157),
		Vector2(318, 149), Vector2(281, 140), Vector2(311, 134), Vector2(272, 120)])
	for i in 23:
		var v := Vector2(49 + (i * 37) % 453, 183 - ((i * 5) % 13))
		if v.x > 165 and v.x < 332:
			continue
		var h := 9 + (i * 6) % 19
		var pine := Color("193245")
		draw_line(v, v + Vector2.UP * h, pine, 1.05, true)
		for j in 3:
			var base_y := v.y - h * 0.21 * j
			var w := (0.28 - 0.064 * j) * h
			draw_colored_polygon(PackedVector2Array([Vector2(v.x - w, base_y),
				Vector2(v.x, base_y - h * 0.50), Vector2(v.x + w, base_y)]), pine)
	var curve := PackedVector2Array()
	for i in range(1, path.size() - 1):
		var a := path[i].lerp(path[i - 1], 0.26 if i > 1 else 1.0)
		var b := path[i].lerp(path[i + 1], 0.25 if i < 5 else 1.0)
		for j in 10:
			curve.append(a.bezier_interpolate(path[i], path[i], b, j / 9.0))
	draw_polyline(curve, Color("efa85f"), 1.6, true)
	for i in range(1, path.size()):
		_lantern(path[i], 1.1 - i * 0.07)
	draw_rect(base, MARK, false, 1.7, true)


func _ridge(levels: Array, ink: Color) -> void:
	var p := PackedVector2Array()
	for i in (levels.size() - 1) * 9:
		var t := i / 9.0
		var k := floori(t)
		var y := lerpf(levels[k], levels[k + 1], smoothstep(-0.15, 1.15, t - k))
		p.append(Vector2(40 + t * 474.0 / (levels.size() - 1), y + 1.3 * sin(4.05 * i)))
	p.append(Vector2(514, levels[-1]))
	draw_polyline(p, ink.lightened(0.35), 1.36, true)
	p.append(Vector2(514, 189))
	p.append(Vector2(40, 189))
	draw_colored_polygon(p, ink)


func _lantern(p: Vector2, scale_k: float) -> void:
	var u := Vector2.UP * scale_k
	var v := Vector2.RIGHT * scale_k
	var c := p + u * 6
	draw_rect(Rect2(c + u * 5 - v * 8, Vector2(16, 11) * scale_k), Color("f1c18b"))
	draw_colored_polygon(PackedVector2Array([c + u * 4 - v * 12, c + u * 13, c + u * 4 + v * 12]), Color("a95346"))
	draw_line(c + u * 13, c + u * 4 + v * 12, Color("ffcb83"), 1.46, true)
	draw_line(c - u * 5 - v * 7, c - u * 5 + v * 7, Color("673143"), 1.3, true)
	draw_rect(Rect2(c + u * 2 - v * 6, Vector2(3.0, 7.0) * scale_k), Color("583751"))
	for j in 3:
		draw_circle(c, (15 - 4 * j) * scale_k, Color(1.0, 0.72, 0.24, 0.16), true, -1, true)
	draw_circle(c, 4 * scale_k, Color("fff6cb"), true, -1.0, true)
