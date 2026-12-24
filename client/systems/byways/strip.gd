extends CanvasLayer
## strip — a slip of paper low on the screen for what the hands have to keep in step. signs(): long and short lights, filled
## as they are given; pull(): the strain on a line between two ticks; beats(): marks that travel towards a notch; order(): the
## elements a thing has been given one after the other; torn(): a sentence in pieces. Call one of them each frame; fold() puts it away and it frees itself.

const INK := Color("#4a3a44")
const PAPER := Color("#f8eed8")
const WARM := Color("#e08a2e")
const COOL := Color("#3f7fa6")
const RED := Color("#b8473f")
const Fonts := preload("res://ui/theme/mv_fonts.gd")
const Art := preload("res://ui/theme/mv_art.gd")
const Tok := preload("res://ui/theme/mv_tok.gd")

var _c: Control
var _alpha := 0.0
var _away := false
var _mode := ""
var _word := ""
var _sign := ""
var _n := 0
var _a := 0.0
var _b := 0.0
var _x := 0.0
var _y := 0.0
var _marks := PackedFloat32Array()
var _els: Array = []
var _parts := PackedStringArray()
var _have := PackedByteArray()
var _tint := WARM
var _box := StyleBoxFlat.new()
var _shake := 0.0


func _ready() -> void:
	layer = 6
	_box.bg_color = PAPER
	_box.shadow_color = Color(0.1, 0.05, 0.1, 0.30)
	_box.shadow_size = 10
	_box.set_corner_radius_all(4)
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_paint)
	add_child(_c)


## sign: "-..", n of its marks are given; held 0…1 how far the one under the hand has come (1 = long).
func signs(word: String, sign: String, n: int, held: float, theirs := false) -> void:
	_mode = "signs"
	_word = word
	_sign = sign
	_n = n
	_a = held
	_tint = COOL if theirs else WARM


## t: the strain 0…1, good between lo and hi; way: how much of the line is in (0…1).
func pull(t: float, lo: float, hi: float, way: float) -> void:
	_mode = "pull"
	_a = lerpf(_a, t, 0.35)
	_x = lo
	_y = hi
	_b = way


## marks: seconds until each one is due (negative: gone by); wide: how far off still counts.
func beats(marks: PackedFloat32Array, wide: float, word := "") -> void:
	_mode = "beats"
	_marks = marks
	_b = wide
	_word = word


## One of them moves on (beats() has set how many there are).
func beat(i: int, t: float) -> void:
	_marks[i] = t


## els: what is wanted, in its order; the first n of them are given, `open` more can be read already.
func order(els: Array, n: int, open: int) -> void:
	_mode = "order"
	_els = els
	_n = n
	_a = open


## parts: a sentence somebody tore up; the pieces whose `have` is 0 are still out there.
func torn(parts: PackedStringArray, have: PackedByteArray) -> void:
	_mode = "torn"
	_parts = parts
	_have = have


func shake() -> void:
	_shake = 1.0


func fold() -> void:
	_away = true


func _process(dt: float) -> void:
	_alpha = move_toward(_alpha, 0.0 if _away else 1.0, dt * 4.0)
	_shake = maxf(0.0, _shake - dt * 2.6)
	if _away and _alpha <= 0.0:
		queue_free()
		return
	_c.queue_redraw()


func _paint() -> void:
	if _mode == "":
		return
	var s := _c.size
	var k := s.y / 720.0
	var size := Vector2(430.0, 62.0) * k
	var at := Vector2((s.x - size.x) * 0.5 + 9.0 * k * _shake * sin(_shake * 26.0), s.y * (0.76 if _mode == "torn" else 0.635))     # that one is read in flight: below her
	_c.modulate.a = _alpha
	_c.draw_style_box(_box, Rect2(at, size))
	_c.draw_line(at + Vector2(10, 7) * k, at + Vector2(size.x - 10 * k, 7 * k), Color(INK, 0.18), 1.2 * k, true)
	_c.draw_line(at + Vector2(10 * k, size.y - 7 * k), at + size - Vector2(10, 7) * k, Color(INK, 0.18), 1.2 * k, true)
	match _mode:
		"signs":
			_signs(at, size, k)
		"pull":
			_pull(at, size, k)
		"beats":
			_beats(at, size, k)
		"order":
			_order(at, size, k)
		"torn":
			_torn(at, size, k)


func _signs(at: Vector2, size: Vector2, k: float) -> void:
	var f := Fonts.face("title", 600)
	var y := at.y + size.y * 0.5
	if _word != "":
		_c.draw_string(f, Vector2(at.x + 24 * k, y + 9 * k), _word, HORIZONTAL_ALIGNMENT_LEFT, -1, int(25 * k), INK)
	var x := at.x + (150.0 if _word != "" else 40.0) * k
	for i in _sign.length():
		var w := (62.0 if _sign[i] == "-" else 20.0) * k
		var h := 20.0 * k
		if i < _n:
			_pill(x, y, w, h, _tint)
		else:
			_pill(x, y, w, h, Color(INK, 0.16))
			if i == _n and _a > 0.0:
				_pill(x, y, clampf(62.0 * k * _a, h, 62.0 * k), h, Color(_tint, 0.75))
		x += w + 20.0 * k


func _pill(x: float, y: float, w: float, h: float, col: Color) -> void:
	var r := h * 0.5
	_c.draw_circle(Vector2(x + r, y), r, col, true, -1.0, true)
	if w > h:
		_c.draw_circle(Vector2(x + w - r, y), r, col, true, -1.0, true)
		_c.draw_rect(Rect2(x + r, y - r, w - h, h), col)


func _pull(at: Vector2, size: Vector2, k: float) -> void:
	var x0 := at.x + 34 * k
	var w := size.x - 68 * k
	var y := at.y + size.y * 0.52
	_c.draw_line(Vector2(x0, y), Vector2(x0 + w, y), Color(INK, 0.35), 3.0 * k, true)
	_c.draw_line(Vector2(x0 + w * _x, y), Vector2(x0 + w * _y, y), Color(WARM, 0.55), 11.0 * k, true)
	for t: float in [_x, _y]:
		_c.draw_line(Vector2(x0 + w * t, y - 12 * k), Vector2(x0 + w * t, y + 12 * k), INK, 2.0 * k, true)
	var p := Vector2(x0 + w * clampf(_a, 0.0, 1.0), y)
	_c.draw_circle(p, 11 * k, INK, true, -1.0, true)
	_c.draw_circle(p, 8 * k, WARM if _a > _x and _a < _y else RED, true, -1.0, true)
	_c.draw_rect(Rect2(at.x, at.y + size.y - 5 * k, size.x * clampf(_b, 0.0, 1.0), 5 * k), Color(COOL, 0.8))


func _beats(at: Vector2, size: Vector2, k: float) -> void:
	var y := at.y + size.y * 0.5
	var x0 := at.x + 104 * k
	var per := 118.0 * k             # px a second
	_c.draw_rect(Rect2(x0 - per * _b, at.y + 9 * k, 2.0 * per * _b, size.y - 18 * k), Color(WARM, 0.28))
	_c.draw_line(Vector2(x0, at.y + 7 * k), Vector2(x0, at.y + size.y - 7 * k), INK, 2.4 * k, true)
	for t in _marks:
		var x := x0 + t * per
		if x < at.x + 14 * k or x > at.x + size.x - 14 * k:
			continue
		var near := 1.0 - clampf(absf(t) / 0.5, 0.0, 1.0)
		_c.draw_circle(Vector2(x, y), (9.0 + 5.0 * near) * k, WARM if t > -_b else Color(INK, 0.25), true, -1.0, true)
		_c.draw_arc(Vector2(x, y), (9.0 + 5.0 * near) * k, 0.0, TAU, 20, INK, 1.8 * k, true)


func _order(at: Vector2, size: Vector2, k: float) -> void:
	var step := minf(62.0 * k, (size.x - 60.0 * k) / _els.size())
	var p := Vector2(at.x + size.x * 0.5 - step * (_els.size() - 1) * 0.5, at.y + size.y * 0.5)
	for i in _els.size():
		if i > 0:
			_c.draw_line(p - Vector2(step - 19 * k, 0), p - Vector2(19 * k, 0), Color(INK, 0.45 if i < _n else 0.18), 1.6 * k, true)
		if i < _n:
			_c.draw_circle(p, 17 * k, Color(Tok.EL_COLOR[_els[i]], 0.55), true, -1.0, true)
		_c.draw_arc(p, 17 * k, 0.0, TAU, 28, Color(INK, 0.75 if i <= _n else 0.30), (2.2 if i == _n else 1.4) * k, true)
		if i < _n + int(_a):
			_c.draw_texture_rect(Art.icon(_els[i], 24.0, INK), Rect2(p - Vector2.ONE * 12.0 * k, Vector2.ONE * 24.0 * k), false, Color(1, 1, 1, 1.0 if i < _n else 0.42))
		p.x += step


func _torn(at: Vector2, size: Vector2, k: float) -> void:
	var f := Fonts.face("title", 600)
	var gap := 12.0 * k
	var wide := 0.0
	for s in _parts:
		wide += f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0
	var px := int(minf(21.0 * k, (size.x - 36.0 * k - gap * (_parts.size() - 1)) / maxf(wide, 0.1)))
	var x := at.x + (size.x - wide * px - gap * (_parts.size() - 1)) * 0.5
	var y := at.y + size.y * 0.5
	for i in _parts.size():
		var w := f.get_string_size(_parts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if _have[i]:
			_c.draw_string(f, Vector2(x, y + px * 0.36), _parts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, INK)
		else:
			_c.draw_rect(Rect2(x - 2.0 * k, at.y + 11.0 * k, w + 4.0 * k, size.y - 22.0 * k), Color(INK, 0.10))
		if i > 0:
			var tear := PackedVector2Array()
			for j in 8:
				tear.append(Vector2(x - gap * 0.5 + (2.4 if j % 2 else -2.4) * k, lerpf(at.y + 7.0 * k, at.y + size.y - 7.0 * k, j / 7.0)))
			_c.draw_polyline(tear, Color(INK, 0.35), 1.3 * k, true)
		x += w + gap
