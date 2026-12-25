extends RefCounted
## The hours going by, in the dark bar under the picture: a brush stroke in the colours the day has at each hour, the sun or
## the moon moving along it and the hour under it. Any key, a click or a touch and she sleeps through the rest.

const U = preload("res://ui/widgets/mv_ui.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const CER = preload("res://ui/screens/ceremony.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const Art = preload("res://ui/theme/mv_art.gd")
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
var _gone: Control               # the hours gone by: a window over the full stroke that widens
var _sun: Control
var _moon: Control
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
	_bar = U.layer(_node, "hours")
	_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_bar.size = SIZE
	U.drawer(_bar, Rect2(Vector2.ZERO, SIZE), _marks)
	U.drawer(_bar, Rect2(40, LINE - 6, LONG, 12), _stroke).modulate.a = 0.34
	_gone = Control.new()
	_gone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gone.clip_contents = true
	_gone.position = Vector2(40, LINE - 8)
	_bar.add_child(_gone)
	U.drawer(_gone, Rect2(0, 0, LONG, 16), _stroke)
	_sun = U.drawer(_bar, Rect2(0, 0, 32, 32), func(ci):
		var c := Vector2(16, 16)
		for i in 8:
			var d := Vector2.from_angle(TAU * i / 8.0)
			ci.draw_line(c + d * 10.0, c + d * 14.0, Color("ffd37a"), 1.8, true)
		ci.draw_circle(c, 7.4, Color("ffdf96"), true, -1.0, true)
		D_.dab(ci, c, 17.0, Color("f0a63c"), 1))
	_moon = U.drawer(_bar, Rect2(0, 0, 32, 32), func(ci):
		var c := Vector2(16, 16)
		ci.draw_circle(c, 8.4, Color("eef0ff"), true, -1.0, true)
		D_.dab(ci, c, 18.0, Color("8d9cd0", 0.7), 2)
		D_.arc(ci, c, 11.4, -0.9, 1.3, 1.6, T.a(T.MOON, 0.8)))
	_sun.pivot_offset = Vector2(16, 16)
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
	_gone.size = Vector2(LONG * k, 16)
	var day := h >= 6.0 and h < 18.0
	_sun.visible = day
	_moon.visible = not day
	_sun.position = Vector2(40.0 + LONG * k, LINE) - Vector2(16, 16)
	_moon.position = _sun.position
	_sun.rotation = _t * 0.6


static func tone(h: float) -> Color:
	for i in range(1, TONES.size()):
		if h <= TONES[i][0]:
			return (TONES[i - 1][1] as Color).lerp(TONES[i][1], inverse_lerp(TONES[i - 1][0], TONES[i][0], h))
	return TONES[0][1]


## The whole stroke, a slice of the brush in the colour of every little while.
func _stroke(ci: Control) -> void:
	const N := 76
	var tex := Art.painting("stroke0")
	var ts := tex.get_size()
	var h: float = ci.size.y
	for i in N:
		ci.draw_texture_rect_region(tex, Rect2(LONG * i / N, 0, LONG / N, h), Rect2(ts.x * i / N, 0, ts.x / N, ts.y),
			tone(fposmod(_from + _hours * (i + 0.5) / N, 24.0)))


## Dawn, noon, dusk and midnight on the way, ticked in with the pen.
func _marks(ci: CanvasItem) -> void:
	var q := (floorf(_from / 6.0) + 1.0) * 6.0
	while q < _from + _hours - 0.2:
		var x := 40.0 + LONG * (q - _from) / _hours
		ci.draw_line(Vector2(x, LINE - 10.0), Vector2(x + 0.6, LINE + 10.0), T.a(T.STAR, 0.6), 1.2, true)
		q += 6.0


func close() -> void:
	if is_instance_valid(_node):
		_node.queue_free()
