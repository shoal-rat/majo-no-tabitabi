extends Control
## The calendar card (EXPANSION §3 K7; docs/systems/story.md §kit K7): a story cut between scenes, not a timer. The
## screen dims to one page of the sketchbook: a small painting in the season's colour, the day large, the days of the stay
## in boxes ruled with the pen, those before it struck off and this one ringed in crimson, an optional line. Enter / E / a click after 0.8 s, or 4 s on its own, and it fades back.
## Built on demand by kit.time (systems/story/kit/story_time.gd) under the ui's host layer (like the newspaper).
##   await show_card({day, of?, season?, text?})  · is_open · shown (tests)
## Long stays show three weeks around the current date. The little crimson star shows progress through the whole stay.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")

const W := 404.0
const OCHRE := Color("#e2a94c")
const SEASON_COL := {"spring": Color("#e08fa6"), "summer": Color("#6fae5f"), "autumn": Color("#d98236"),
	"winter": Color("#86a9d0"), "": Color("#d9a04a")}
const FIELD := {"spring": Color("#93b56c"), "summer": Color("#4f8f5b"), "autumn": Color("#d9ab45"), "winter": Color("#6f8db4"), "": Color("#93b56c")}
const SEASON_TAPE := {"spring": "tape_red", "summer": "tape_green", "winter": "tape_blue"}
const PIC := Rect2(18, 16, W - 36, 62)
const AUTO := 4.0
const READY := 0.8
const COLS := 7
const CELL := Vector2(47.0, 35.0)
const GRID_Y := 196.0

signal closed

var ui
var is_open := false
var shown := 0
var _m: Control
var _sheet: Control
var _age := 0.0
var _done := false
var _modal := {}
var _o := {}
var _menu := false          # this card holds a menu mode it has not left yet
var _tw: Tween


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Show the page; returns when it has faded back. A second call while it is open waits for the same close.
func show_card(o: Dictionary) -> void:
	if is_open:
		await closed
		return
	is_open = true
	if ui.screens.has("stage"):
		ui.screens.stage.leave_banner()
	shown += 1
	_o = o
	_age = 0.0
	_done = false
	ui.enter_menu_mode()
	_menu = true
	_build()
	_sfx("ui_page")
	_modal = {"node": _m, "update": _update}
	ui.push_modal(_modal)
	await closed


func _update(rdt: float) -> void:
	_age += rdt
	var inp = ui.input
	if (_age > READY and (inp.confirm() or inp.cancel())) or _age > AUTO:
		_finish()
	inp.eat()


func _finish() -> void:
	if _done:
		return
	_done = true
	ui.pop_modal(_modal)
	var m := _m
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tw = m.create_tween()
	_tw.tween_property(m, "modulate:a", 0.0, 0.5)
	_tw.tween_callback(_closed)


func _closed() -> void:
	if is_instance_valid(_m):
		_m.queue_free()
	if _menu:
		_menu = false
		ui.leave_menu_mode()
	is_open = false
	closed.emit()


## Put an open card away at once (a journey starts or loads under it): no fade, its menu mode left, its waiters let go.
func drop() -> void:
	if not is_open:
		return
	if _tw and _tw.is_valid():
		_tw.kill()
	if not _done:
		_done = true
		ui.pop_modal(_modal)
	_closed()


func _build() -> void:
	var day := maxi(1, int(_o.get("day", 1)))
	var of := maxi(0, int(_o.get("of", 0)))
	var season := str(_o.get("season", ""))
	_m = Control.new()
	_m.name = "calendar"
	_m.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_m)
	_m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_m.gui_input.connect(func(e):
		if (e is InputEventScreenTouch or (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT)) \
				and e.pressed and _age > READY:
			_finish())
	var shade := ColorRect.new()
	shade.color = Color(8 / 255.0, 10 / 255.0, 18 / 255.0, 0.6)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col: Color = SEASON_COL.get(season, SEASON_COL[""])
	var span := window(day, of)
	var rows := ceili(float(span.y) / COLS)
	var foot := GRID_Y + rows * CELL.y + 12.0 if of > 0 else 158.0
	var sk := "story.kit.cal.season." + season
	var mark := G.t(sk) if season != "" and G.raw(sk) != null else ""
	var key := str(_o.get("text", ""))
	var line := G.t(key) if key != "" else ""
	if line == mark:
		line = ""
	var h := foot + 57.0
	_sheet = Control.new()
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.size = Vector2(W, h)
	_m.add_child(_sheet)
	var paper := MvBox.make(_sheet, "paper", Rect2(0, 0, W, h))
	var sky := MvBox.make(_sheet, "plate", PIC, {"fill0": Color("#8fbcd6").lerp(col, 0.12), "fill1": Color("#fbe6c0"), "fill_angle": 180.0, "wash_rim": 9.0, "sh_c": Color(0, 0, 0, 0)})
	U.drawer(sky, Rect2(Vector2.ZERO, PIC.size), func(ci): _hills(ci, col, FIELD.get(season, FIELD[""])))
	var ink := U.drawer(_sheet, Rect2(0, 0, W, h), func(ci): _paint(ci, col, day, of, span, str(SEASON_TAPE.get(season, "tape_ochre"))))
	if line != "":
		var note := _line(line, foot + 6.0, "body", 17, T.INK, 400, 0.04)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		foot += maxf(34.0, note.get_combined_minimum_size().y + 10.0)
		for c in [_sheet, paper, ink]:
			c.size.y = foot + 57.0
	_line(mark if mark != "" else G.t("story.kit.cal.title"), 17, "display", 25, T.INK, 700, 0.16)
	_line(G.t("story.kit.cal.day", {"day": day}), 82, "display", 42, T.INK, 700, 0.05)
	if of > 0:
		_line(G.t("story.kit.cal.of", {"of": of}), 146, "body", 14, T.INK2, 400, 0.12)
	if ui.touch != null or G.quality.get("web_touch", false):
		_line(G.t("story.kit.cal.tap"), foot + 15.0, "body", 15, T.INK2, 400, 0.10)
	else:
		var go := U.hint_line(null, "story.kit.cal.close", {"key": ui.input.code_label("Enter")}, 13.5, T.INK2, true, true, 0.1)
		go.alignment = BoxContainer.ALIGNMENT_CENTER
		go.position = Vector2(0, foot + 16)
		go.size.x = W
		_sheet.add_child(go)
	_m.modulate.a = 0.0
	_m.resized.connect(_place)
	_place()
	var tw := _m.create_tween()
	tw.tween_property(_m, "modulate:a", 1.0, 0.45)


func _line(s: String, y: float, role: String, pt: float, color: Color, weight: int, spacing: float) -> Label:
	var label := U.label(_sheet, s, role, pt, color, weight, spacing, false, 1.3)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(30, y)
	label.size.x = W - 60
	return label


## First day (one-based), number of visible dates. Never allocate or draw one cell per day of a year.
static func window(day: int, total: int) -> Vector2i:
	if total <= COLS * 5:
		return Vector2i(1, maxi(0, total))
	var count := COLS * 3
	return Vector2i(clampi(day - count / 2, 1, total - count + 1), count)


func _place() -> void:
	if not is_instance_valid(_sheet) or not is_instance_valid(_m):
		return
	var room := (_m.size - Vector2(28, 36)) / _sheet.size
	var preferred := 1.42 if ui.touch != null or G.quality.get("web_touch", false) else 1.0
	_sheet.scale = Vector2.ONE * clampf(minf(room.x, room.y), 0.01, preferred)
	_sheet.position = ((_m.size - _sheet.size * _sheet.scale) * 0.5).round()


func _paint(ci: Control, col: Color, day: int, of: int, span: Vector2i, tape: String) -> void:
	D_.paint(ci, tape, Rect2(W * 0.5 - 38, -12, 76, 26), Color(1, 1, 1, 0.95), 0.03)
	U.hline(ci, 40, W - 40, ci.size.y - 54, 1.0, T.a(T.INK2, 0.6))
	if of <= 0:
		return
	# how far along the stay she is: a pen line with a brush drawn along it up to today
	var left := (W - COLS * CELL.x) * 0.5
	var x := lerpf(left, W - left, clampf(float(day) / of, 0.0, 1.0))
	D_.pen(ci, Vector2(left, 181), Vector2(W - left, 181), 1.0, T.a(T.INK2, 0.7), 4.0)
	D_.swash(ci, Rect2(left - 2, 176.5, x - left + 4, 9), T.a(OCHRE.lerp(col, 0.4), 0.9), 2)
	for i in 13:
		var tx := lerpf(left, W - left, i / 12.0)
		D_.pen(ci, Vector2(tx, 178), Vector2(tx, 184), 1.0, T.a(T.INK2, 0.75), 0.0, 0.2)
	U.star(ci, Vector2(x, 181), 14, T.WINE, 0.15)
	# the boxes
	var rows := ceili(float(span.y) / COLS)
	var line := T.a(T.INK2, 0.42)
	for i in rows + 1:
		var n := COLS if i == 0 or i * COLS <= span.y else span.y % COLS
		var gy := GRID_Y + i * CELL.y
		D_.pen(ci, Vector2(left - 3, gy), Vector2(left + n * CELL.x + 3, gy), 0.9, line)
	for i in COLS + 1:
		var n := rows if i == 0 or (rows - 1) * COLS + i <= span.y else rows - 1
		if n > 0:
			D_.pen(ci, Vector2(left + i * CELL.x, GRID_Y - 3), Vector2(left + i * CELL.x, GRID_Y + n * CELL.y + 3), 0.9, line)
	for i in span.y:
		var n := i + span.x
		var c := Vector2(left, GRID_Y) + (Vector2(i % COLS, i / COLS) + Vector2(0.5, 0.5)) * CELL
		var s := str(n)
		var font := MvFonts.face("display", 700 if n == day else 400, 0.0, 15)
		var ts := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		if n == day:
			D_.dab(ci, c, 40, T.a(OCHRE, 0.55), 1)
		elif n == of:                                # the last day has the season's colour already
			D_.dab(ci, c, 34, T.a(col, 0.5), 0)
		ci.draw_string(font, c + Vector2(-ts.x * 0.5, 5.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, T.INK3 if n < day else T.INK)
		if n < day:
			D_.pen(ci, c + Vector2(-14, 9), c + Vector2(14, -9), 1.2, T.a(T.INK2, 0.8), 6.0, 0.8)
		elif n == day:
			D_.loop(ci, c, Vector2(20.5, 16.5), 1.9, T.WINE)


## The painting under the season's name: hills in three washes, their ridges drawn with the pen, and somebody on her way.
func _hills(ci: Control, col: Color, field: Color) -> void:
	var w := PIC.size.x
	var h := PIC.size.y
	ci.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	D_.dab(ci, Vector2(70, 21), 25, Color("#fbd877"), 1)
	for r in [Rect2(96, 11, 58, 5), Rect2(108, 15, 66, 5), Rect2(212, 17, 62, 5), Rect2(202, 21, 50, 4)]:
		D_.lay(ci, r, T.a(T.STAR, 0.8), T.a(T.STAR, 0.5), int(r.size.x), true)
	for i in 3:
		var ridge := PackedVector2Array()
		for j in 61:
			var u := float(j) / 60.0
			var y := h - 27.0 + 8.0 * i - (15.0 - 5.0 * i) * absf(2.0 * u - 1.0) + 3.6 * sin(u * 23.0 + i * 4.1) + 1.8 * sin(u * 53.0 + i * 5.3)
			ridge.append(Vector2(4.0 + u * (w - 8.0), y))
		var area := ridge.duplicate()
		for j in 41:                                  # the brush stops short of the edge, never quite straight
			var u := float(j) / 40.0
			area.append(Vector2(w - 4.0 - u * (w - 8.0), h - 4.6 + 1.1 * sin(u * 31.0 + i) + 0.7 * sin(u * 87.0)))
		var uv := PackedVector2Array()
		for q in area:
			uv.append(q / 170.0)
		var wash: Color = [col.lerp(Color("#a9bcd8"), 0.55), col.lerp(T.STAR, 0.18), field][i]
		ci.draw_polygon(area, PackedColorArray([wash]), uv, MvArt.parch())
		D_.stroke(ci, ridge, 1.0, T.a(T.INK, 0.6), 0.0, 0.0, i * 0.4)
	D_.paint(ci, "witch", Rect2(w - 98, 4, 66, 41), Color.WHITE, -0.05)


func _sfx(name_s: String) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name_s, {"vol": 0.6})
