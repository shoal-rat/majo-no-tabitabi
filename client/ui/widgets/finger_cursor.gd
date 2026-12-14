extends Control
## Screen-space fingertip, target bracket and dwell feedback. Draw in logical
## units and project in UV so dynamic resolution never shifts the hit area.
const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
var pointer
var card: Control


func setup(parent: Control, mirror: Control) -> void:
	card = mirror
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func refresh(hand) -> void:
	pointer = hand.pointer if hand and hand.live else null
	visible = pointer != null and pointer.mode == "point"
	if visible:
		var bounds := card.get_rect().grow(32.0)
		var over: bool = card.visible and (bounds.has_point(pointer.screen*size)
				or (pointer.candidate != null and bounds.has_point(pointer.mark*size))
				or (pointer.undecided and bounds.has_point(pointer.other_mark*size)))
		card.modulate.a = 0.23 if over else 1.0
		queue_redraw()
	elif card.modulate.a < 1.0:
		card.modulate.a = 1.0


func _draw() -> void:
	if not pointer or pointer.mode != "point":
		return
	var c: Vector2 = pointer.screen * size
	var active: bool = pointer.candidate != null
	var adjust: bool = pointer.point_hint == "adjust"
	var tint := Color("#89ffe2") if active and not adjust else T.BRASS2
	var shade := Color("#10223ccc")
	if active:
		var at: Vector2 = pointer.mark * size
		if pointer.undecided:
			_bracket(pointer.other_mark * size, shade, tint)
		elif c.distance_to(at) > 38:
			var v := c.direction_to(at)
			draw_line(c + v*11, at - v*25, shade, 3.5, true)
			draw_line(c + v*11, at - v*25, tint, 1.5, true)
		_bracket(at, shade, tint)
		if pointer.progress > 0:
			draw_arc(at, 30, -PI/2, -PI/2+pointer.progress*TAU, 56, shade, 6, true)
			draw_arc(at, 30, -PI/2, -PI/2+pointer.progress*TAU, 56, tint, 3.5, true)
	draw_circle(c, 11, shade, true, -1, true)
	draw_arc(c, 11, 0, TAU, 36, tint, 1.6, true)
	U.star(self, c, 15, T.STAR)


func _bracket(at: Vector2, shade: Color, tint: Color) -> void:
	for j in 4:
		var a := PI/2*j
		draw_arc(at, 25, a-0.44, a+0.44, 16, shade, 5, true)
		draw_arc(at, 25, a-0.44, a+0.44, 16, tint, 2, true)
