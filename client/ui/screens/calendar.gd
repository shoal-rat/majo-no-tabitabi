extends Control
## The calendar card (EXPANSION §3 K7; docs/systems/story.md §kit K7): a story cut between scenes, not a timer. The
## screen dims to one calendar page: the season's mark, the day large, the days of the stay with those before it crossed
## out and this one ringed, an optional line. Enter / E / a click after 0.8 s, or 4 s on its own, and it fades back.
## Built on demand by kit.time (systems/story/kit/story_time.gd) under the ui's host layer (like the newspaper).
##   await show_card({day, of?, season?, text?})  · is_open · shown (tests)
## Long stays show three weeks around the current date. The little brass star shows progress through the whole stay.

const U = preload("res://ui/widgets/mv_ui.gd")

const W := 404.0
const INK := Color("#2a2419")
const INK_SOFT := Color("#5d5240")
const CROSS := Color("a55a4689")
const RING := Color("#a8803a")
const SEASON_COL := {"spring": Color("#d98aa0"), "summer": Color("#5f9e6e"), "autumn": Color("#c4793a"),
	"winter": Color("#7d9cc0"), "": Color("#a8803a")}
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
	_sheet = U.drawer(_m, Rect2(0, 0, W, h), func(ci): _paint(ci, col, day, of, span))
	if line != "":
		var note := _line(line, foot + 6.0, "body", 17, INK, 400, 0.04)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		foot += maxf(34.0, note.get_combined_minimum_size().y + 10.0)
		_sheet.size.y = foot + 57.0
	_line(mark if mark != "" else G.t("story.kit.cal.title"), 18, "display", 23, Color("fff3cf"), 700, 0.16)
	_line(G.t("story.kit.cal.day", {"day": day}), 82, "display", 42, INK, 700, 0.05)
	if of > 0:
		_line(G.t("story.kit.cal.of", {"of": of}), 146, "body", 14, INK_SOFT, 400, 0.12)
	if ui.touch != null or G.quality.get("web_touch", false):
		_line(G.t("story.kit.cal.tap"), foot + 15.0, "body", 15, INK_SOFT, 400, 0.10)
	else:
		var go := U.hint_line(null, "story.kit.cal.close", {"key": ui.input.code_label("Enter")}, 13.5, INK_SOFT, true, true, 0.1)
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


func _paint(ci: Control, col: Color, day: int, of: int, span: Vector2i) -> void:
	var r := Rect2(Vector2.ZERO, ci.size)
	ci.draw_rect(r.grow(6.0), Color(0, 0, 0, 0.18))
	ci.draw_rect(r.grow(2.0), Color("dcc692"))
	U.vgrad(ci, r, Color("fff9e9"), Color("eee3cb"))
	_hills(ci, col)
	ci.draw_rect(r.grow(-6), Color("be9b6199"), false, 1.0)
	U.hline(ci, 40, W - 40, r.end.y - 54, 1.0, Color("b89359ae"))
	if of <= 0:
		return
	var left := (W - COLS * CELL.x) * 0.5
	var ink := Color("937344")
	var x := lerpf(left, W - left, clampf(float(day) / of, 0.0, 1.0))
	ci.draw_line(Vector2(left, 181), Vector2(W - left, 181), Color("ccb890"), 1.0)
	ci.draw_line(Vector2(left, 181), Vector2(x, 181), ink, 2.0)
	for i in 13:
		var at := Vector2(lerpf(left, W - left, i / 12.0), 181)
		ci.draw_circle(at, 2.2, ink if at.x <= x else Color("ccb890"), true, -1.0, true)
	U.star(ci, Vector2(x, 181), 10, Color("fff7de"))
	U.star(ci, Vector2(x, 181), 7, Color("863a32"))
	var font := ci.get_theme_default_font()
	for i in span.y:
		var n := i + span.x
		var c := Vector2(left, GRID_Y) + (Vector2(i % COLS, i / COLS) + Vector2(0.5, 0.5)) * CELL
		var s := str(n)
		var ts := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		if n == day:
			ci.draw_circle(c, 16, Color("783930"), true, -1.0, true)
			ci.draw_arc(c, 17.5, -0.5, 5.48, 36, RING, 1.3, true)
		ci.draw_string(font, c + Vector2(-ts.x * 0.5, 5.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			Color("fff7db") if n == day else (INK if n > day else INK_SOFT))
		if n < day:
			ci.draw_line(c + Vector2(-12, -9), c + Vector2(11, 8), CROSS, 1.4, true)
			ci.draw_line(c + Vector2(11, -9), c + Vector2(-11, 10), CROSS, 1.7, true)


## A two-colour engraving under the season name. The horizon changes ink with the seasons.
func _hills(ci: Control, col: Color) -> void:
	var sky := Color("162642")
	U.vgrad(ci, Rect2(0, 0, W, 76), sky, col.lerp(sky, 0.24))
	var gold := Color("f6dc9f")
	for p in [Vector2(27, 38), Vector2(46, 26), Vector2(97, 40), Vector2(124, 19), Vector2(270, 31),
			Vector2(340, 23), Vector2(374, 35), Vector2(301, 46)]:
		U.star(ci, p, 2.3 if p.y > 30 else 3.8, gold)
	ci.draw_circle(Vector2(315, 31), 10, gold, true, -1, true)
	ci.draw_circle(Vector2(319, 27), 8.5, sky.lerp(col, 0.27), true, -1, true)
	for i in 2:
		var path := PackedVector2Array()
		for j in 81:
			var u := float(j) / 80.0
			var y := 55.0 + 8.0 * i - 21.0 * absf(2 * u - 1) + 4.0 * sin(u * 23.0 + i * 4.1)
			y += 2.5 * sin(u * 63.0 + i * 5.3) + sin(u * 186.0)
			path.append(Vector2(u * W, y))
		path.append(Vector2(W, 76))
		path.append(Vector2(0, 76))
		ci.draw_colored_polygon(path, sky.lerp(col, 0.36 if i == 0 else 0.12))
	for x in [68.0, W - 68.0]:
		ci.draw_circle(Vector2(x, 10), 5, Color("10192a"))
		ci.draw_line(Vector2(x, -6), Vector2(x, 10), gold, 3.0, true)
	ci.draw_line(Vector2(0, 76), Vector2(W, 76), RING, 1.5)


func _sfx(name_s: String) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name_s, {"vol": 0.6})
