extends RefCounted
## The hours going by, in the dark bar under the picture: a line in the colours the day has at each hour, the sun or the moon
## moving along it and the hour under it. Any key, a click or a touch and she sleeps through the rest.

const U = preload("res://ui/widgets/mv_ui.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const CER = preload("res://ui/screens/ceremony.gd")
const LONG := 380.0
const SIZE := Vector2(LONG + 80.0, 74.0)
const LINE := 20.0             # px from the top of it to the line
const TONES := [[0.0, Color("5566b8")], [4.8, Color("6f73c4")], [6.2, Color("ffab8c")], [8.0, Color("ffe3a4")], [15.5, Color("fff0c2")],
	[18.0, Color("ff9a5e")], [19.6, Color("8f6ec0")], [21.5, Color("5566b8")], [24.0, Color("5566b8")]]

var k := 0.0                   # 0 .. 1 of the hours
var skip := false
var modal := {}
var _ui
var _node: Control
var _bar: Control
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
	_bar = U.drawer(_node, Rect2(Vector2.ZERO, SIZE), _draw)
	_text = U.label(_bar, "", "display", 17, T.STAR, 600, 0.08, false, 1.2)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.size = Vector2(80, 24)
	_hint = U.label(_node, G.t("campfire.lapse.skip" if ui.touch == null else "campfire.lapse.tap"), "body", 12.5, T.a(T.STAR, 0.6), 400, 0.06, false, 1.3)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
	var stage = _ui.screens.get("stage")
	var tall: float = maxf(stage.lb_bot.size.y, SIZE.y) if stage else SIZE.y
	_bar.position = Vector2((s.x - SIZE.x) * 0.5, s.y - tall * 0.5 - SIZE.y * 0.5).round()
	_hint.position = Vector2(s.x - 344.0, s.y - tall * 0.5 - 8.0)
	_hint.size = Vector2(310, 20)
	_hint.modulate.a = clampf(_t - 1.2, 0.0, 1.0)
	_bar.modulate.a = clampf(_t * 2.5, 0.0, 1.0)
	var h := hour()
	_text.text = "%d:%02d" % [int(h), int(h * 6.0) % 6 * 10]
	_text.position = Vector2(LONG * k, LINE + 16.0)
	_bar.queue_redraw()


static func tone(h: float) -> Color:
	for i in range(1, TONES.size()):
		if h <= TONES[i][0]:
			return (TONES[i - 1][1] as Color).lerp(TONES[i][1], inverse_lerp(TONES[i - 1][0], TONES[i][0], h))
	return TONES[0][1]


func _draw(ci: CanvasItem) -> void:
	const N := 60
	for i in N:                                       # the hours to come fainter than those gone by
		var a := float(i) / N
		var gone := a < k
		ci.draw_line(Vector2(40.0 + LONG * a, LINE), Vector2(40.0 + LONG * (i + 1.0) / N, LINE), T.a(tone(fposmod(_from + _hours * a, 24.0)), 0.95 if gone else 0.34), 3.0 if gone else 2.0, true)
	var q := (floorf(_from / 6.0) + 1.0) * 6.0        # dawn, noon, dusk and midnight on the way
	while q < _from + _hours - 0.2:
		var x := 40.0 + LONG * (q - _from) / _hours
		ci.draw_line(Vector2(x, LINE - 6.0), Vector2(x, LINE + 6.0), T.a(T.STAR, 0.5), 1.2, true)
		q += 6.0
	var h := hour()
	var at := Vector2(40.0 + LONG * k, LINE)
	ci.draw_circle(at, 13.5, Color("05070f"), true, -1.0, true)
	if h >= 6.0 and h < 18.0:
		ci.draw_circle(at, 6.6, Color("ffd37a"), true, -1.0, true)
		for i in 8:
			var d := Vector2.from_angle(TAU * i / 8.0 + _t * 0.6)
			ci.draw_line(at + d * 9.0, at + d * 12.4, Color("ffd37a"), 1.6, true)
	else:
		ci.draw_circle(at, 8.0, Color("eef0ff"), true, -1.0, true)
		ci.draw_circle(at + Vector2(4.0, -2.6), 6.6, Color("05070f"), true, -1.0, true)


func close() -> void:
	if is_instance_valid(_node):
		_node.queue_free()
