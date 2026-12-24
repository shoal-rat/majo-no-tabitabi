extends RefCounted
## The hours going by, at the foot of the picture: the sun or the moon on its arc and the hour under it. Any key, a click or
## a touch and she sleeps through the rest.

const U = preload("res://ui/widgets/mv_ui.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const CER = preload("res://ui/screens/ceremony.gd")
const R := 96.0
const SIZE := Vector2(260, 132)

var k := 0.0                   # 0 .. 1 of the hours
var skip := false
var modal := {}
var _ui
var _node: Control
var _arc: Control
var _text: Label
var _hint: Label
var _from := 0.0
var _hours := 0.0
var _t := 0.0


func _init(ui, from: float, hours: float) -> void:
	_ui = ui
	_from = from
	_hours = hours
	_node = CER._full(ui.layers.host, true)
	_node.gui_input.connect(func(e):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			_stop())
	_arc = U.drawer(_node, Rect2(Vector2.ZERO, SIZE), _draw)
	_text = U.label(_arc, "", "display", 20, T.STAR, 600, 0.10, false, 1.2)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.position = Vector2(0, R - 20.0)
	_text.size = Vector2(SIZE.x, 26)
	_hint = U.label(_node, G.t("campfire.lapse.skip"), "body", 12.5, T.a(T.STAR, 0.6), 400, 0.06, false, 1.3)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal = {"node": _node, "update": _update}


func _stop() -> void:
	if _t > 0.5:
		skip = true


func hour() -> float:
	return fposmod(_from + _hours * k, 24.0)


func _update(dt: float) -> void:
	_t += dt
	if _ui.input.any_pressed or _ui.input.cancel() or _ui.input.confirm(true):
		_stop()
	_ui.input.eat()
	var s := _node.size
	_arc.position = Vector2((s.x - SIZE.x) * 0.5, s.y - SIZE.y - 74.0)
	_hint.position = Vector2(0, s.y - 78.0)
	_hint.size = Vector2(s.x, 20)
	_hint.modulate.a = clampf(_t - 1.2, 0.0, 1.0)
	_arc.modulate.a = clampf(_t * 2.5, 0.0, 1.0)
	var h := hour()
	_text.text = "%d:%02d" % [int(h), int(h * 6.0) % 6 * 10]
	_arc.queue_redraw()


func _draw(ci: CanvasItem) -> void:
	var c := Vector2(SIZE.x * 0.5, R + 10.0)
	var h := hour()
	var day := h >= 6.0 and h < 18.0
	var x := (h - 6.0) / 12.0 if day else fposmod(h - 18.0, 24.0) / 12.0
	ci.draw_arc(c, R, PI, TAU, 40, T.a(T.STAR, 0.30), 1.4, true)
	for q in 5:
		var d := Vector2.from_angle(PI + PI * q / 4.0)
		ci.draw_line(c + d * (R - 4.0), c + d * (R + (4.0 if q % 2 else 7.0)), T.a(T.STAR, 0.55), 1.2, true)
	var at := c + Vector2.from_angle(PI + PI * x) * R
	if day:
		ci.draw_circle(at, 9.0, Color("ffd37a"), true, -1.0, true)
		for i in 8:
			var d := Vector2.from_angle(TAU * i / 8.0 + _t * 0.6)
			ci.draw_line(at + d * 12.0, at + d * 16.5, Color("ffd37a"), 1.8, true)
	else:
		ci.draw_circle(at, 9.0, Color("eef0ff"), true, -1.0, true)
		ci.draw_circle(at + Vector2(4.6, -3.0), 7.6, Color(0.10, 0.12, 0.22, 0.88), true, -1.0, true)


func close() -> void:
	if is_instance_valid(_node):
		_node.queue_free()
