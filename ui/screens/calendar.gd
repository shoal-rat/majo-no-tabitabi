extends Control
## The calendar card (EXPANSION §3 K7; docs/systems/story.md §kit K7): a story cut between scenes, not a timer. The
## screen dims to one calendar page: the season's mark, the day large, the days of the stay with those before it crossed
## out and this one ringed, an optional line. Enter / E / a click after 0.8 s, or 4 s on its own, and it fades back.
## Built on demand by kit.time (systems/story/kit/story_time.gd) under the ui's host layer (like the newspaper).
##   await show_card({day, of?, season?, text?})  · is_open · shown (tests)
## Text: story.kit.cal.day {day} · story.kit.cal.of {day, of} · story.kit.cal.season.<s> · story.kit.cal.close {key}.

const U = preload("res://ui/widgets/mv_ui.gd")

const W := 360.0
const INK := Color("#2a2419")
const INK_SOFT := Color("#5d5240")
const CROSS := Color(150 / 255.0, 60 / 255.0, 48 / 255.0, 0.75)
const RING := Color("#a8803a")
const SEASON_COL := {"spring": Color("#d98aa0"), "summer": Color("#5f9e6e"), "autumn": Color("#c4793a"),
	"winter": Color("#7d9cc0"), "": Color("#a8803a")}
const AUTO := 4.0
const READY := 0.8
const COLS := 7
const CELL := 40.0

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
		if e is InputEventMouseButton and e.pressed and _age > READY:
			_finish())
	var shade := ColorRect.new()
	shade.color = Color(8 / 255.0, 10 / 255.0, 18 / 255.0, 0.6)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col: Color = SEASON_COL.get(season, SEASON_COL[""])
	var rows := int(ceil(float(of) / COLS)) if of > 0 else 0
	var grid_h := rows * CELL
	var text := str(_o.get("text", ""))
	var h := 70.0 + 96.0 + (28.0 if of > 0 else 0.0) + grid_h + (54.0 if text != "" else 0.0) + 46.0
	_sheet = U.drawer(_m, Rect2(0, 0, W, h), func(ci): _paint(ci, col, day, of))
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 0)
	body.position = Vector2(0, 12)
	body.custom_minimum_size = Vector2(W, 0)
	_sheet.add_child(body)
	var sk := "story.kit.cal.season." + season
	var mark := U.label(body, G.t(sk) if season != "" and G.raw(sk) != null else "", "display", 20, Color.WHITE, 700, 0.3, false, 1.6)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.custom_minimum_size = Vector2(W, 46)
	_gap(body, 12)
	var big := U.label(body, G.t("story.kit.cal.day", {"day": day}), "display", 52, INK, 700, 0.06, false, 1.2)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.custom_minimum_size = Vector2(W, 84)
	if of > 0:
		var sub := U.label(body, G.t("story.kit.cal.of", {"day": day, "of": of}), "body", 13, INK_SOFT, 400, 0.12, false, 1.6)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.custom_minimum_size = Vector2(W, 24)
		_gap(body, grid_h + 4.0)
	if text != "":
		var line := U.label(body, G.t(text), "body", 15, INK, 400, 0.0, false, 1.6)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		line.custom_minimum_size = Vector2(W - 48.0, 46)
		line.position.x = 24.0
	_gap(body, 8)
	var go := U.hint_line(null, "story.kit.cal.close", {"key": ui.input.code_label("Enter")}, 12.5, INK_SOFT, true, true, 0.12)
	go.alignment = BoxContainer.ALIGNMENT_CENTER
	go.custom_minimum_size = Vector2(W, 0)
	body.add_child(go)
	_m.modulate.a = 0.0
	_place.call_deferred()
	var tw := _m.create_tween()
	tw.tween_property(_m, "modulate:a", 1.0, 0.45)


func _place() -> void:
	if _sheet == null or not is_instance_valid(_sheet):
		return
	_sheet.position = ((_m.size - _sheet.size) * 0.5).round()


## The page: paper, the season's band with two binding rings, the grid of the stay (days before crossed, today ringed).
func _paint(ci: Control, col: Color, day: int, of: int) -> void:
	var r := Rect2(Vector2.ZERO, ci.size)
	ci.draw_rect(r.grow(6.0), Color(0, 0, 0, 0.18))
	U.vgrad(ci, r, Color("#f5eddb"), Color("#eadfc6"))
	ci.draw_rect(Rect2(0, 0, r.size.x, 58), col)
	for x in [W * 0.28, W * 0.72]:
		ci.draw_circle(Vector2(x, 6), 7.0, Color("#3b3326"))
		ci.draw_circle(Vector2(x, 6), 4.0, Color("#d8cdb4"))
	if of <= 0:
		return
	var top := 58.0 + 12.0 + 84.0 + 24.0
	var left := (W - COLS * CELL) * 0.5
	var font := ci.get_theme_default_font()
	for i in of:
		var n := i + 1
		var c := Vector2(left + (i % COLS) * CELL + CELL * 0.5, top + (i / COLS) * CELL + CELL * 0.5)
		var s := str(n)
		var ts := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		ci.draw_string(font, c + Vector2(-ts.x * 0.5, 5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			INK if n >= day else INK_SOFT)
		if n < day:
			ci.draw_line(c + Vector2(-11, -9), c + Vector2(11, 9), CROSS, 2.0, true)
			ci.draw_line(c + Vector2(11, -9), c + Vector2(-11, 9), CROSS, 2.0, true)
		elif n == day:
			ci.draw_arc(c, 15.0, 0.0, TAU, 32, RING, 2.5, true)


func _gap(parent: Control, h: float) -> void:
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.custom_minimum_size = Vector2(1, h)
	parent.add_child(g)


func _sfx(name_s: String) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name_s, {"vol": 0.6})
