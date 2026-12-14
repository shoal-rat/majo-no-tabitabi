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
		var over := card.visible and card.get_rect().grow(26.0).has_point(pointer.screen*size)
		card.modulate.a = 0.23 if over else 1.0
		queue_redraw()
	elif card.modulate.a < 1.0:
		card.modulate.a = 1.0


func _draw() -> void:
	if not pointer or pointer.mode != "point":
		return
	var c: Vector2 = pointer.screen * size
	var active: bool = pointer.candidate != null
	var tint := Color("#89ffe2") if active else T.BRASS2
	var shade := Color("#10223ccc")
	if active:
		var at: Vector2 = pointer.mark * size
		if c.distance_to(at) > 24:
			draw_line(c, at, Color("#89ffe295"), 1.4, true)
		for j in 4:
			var a := PI/2*j
			draw_arc(at, 25, a-0.44, a+0.44, 16, shade, 5, true)
			draw_arc(at, 25, a-0.44, a+0.44, 16, tint, 2, true)
		if pointer.progress > 0:
			draw_arc(at, 30, -PI/2, -PI/2+pointer.progress*TAU, 56, shade, 6, true)
			draw_arc(at, 30, -PI/2, -PI/2+pointer.progress*TAU, 56, tint, 3.5, true)
	draw_circle(c, 11, shade, true, -1, true)
	draw_arc(c, 11, 0, TAU, 36, tint, 1.6, true)
	U.star(self, c, 15, T.STAR)
