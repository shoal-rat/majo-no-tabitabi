extends Control
## The coach card (web `src/ui/coach.js`): one short lesson at a time, bottom centre under the interact pill. A
## parchment pill with a wine bar on its left: the speaker's line (name in wine), the task under a brass ✦, and n / of.
## Never takes the pointer; shown only while G.mode is "play".
##   ui.coach({who, line, task, n, of, dur})   show / replace       ui.coach({done: true, hold})   tick it off
##   ui.coach({})                              hide

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")

const MAX_W := 560.0
const PAD := Vector4(16, 7, 22, 8)    # l t r b
const DONE_C := Color("#6a7d3a")

var ui
var card: Control
var ln: RichTextLabel
var tk_mark: Label
var tk: Label
var nn: Label
var vis := false
var done := false
var fade_t := 0.0
var _k := 0.0
var _compact := false
var _subtitle := false
var _band := Vector2.ZERO
var _who := ""
var _line := ""
var _channel := &""
var _beat: Control


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	card = MvBox.new("", {"radius": Vector4(4, 18, 18, 4), "fill_kind": 1, "fill_angle": 90.0,
		"fill0": Color(250 / 255.0, 245 / 255.0, 233 / 255.0, 0.96), "fill1": Color(238 / 255.0, 227 / 255.0, 203 / 255.0, 0.92),
		"ring_a": Vector2(0, 1), "ring_a_c": Color(122 / 255.0, 92 / 255.0, 46 / 255.0, 0.45), "bar_left": 3.0, "bar_left_c": T.WINE,
		"sh_off": Vector2(0, 6), "sh_blur": 16.0, "sh_c": Color(4 / 255.0, 6 / 255.0, 16 / 255.0, 0.3)})
	add_child(card)
	ln = RichTextLabel.new()
	ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ln.bbcode_enabled = false
	ln.fit_content = true
	ln.scroll_active = false
	U.wrap(ln, TextServer.AUTOWRAP_WORD_SMART)
	ln.add_theme_color_override("default_color", T.a(T.INK, 0.9))
	ln.add_theme_constant_override("line_separation", int(13.5 * 0.45 - 4))
	card.add_child(ln)
	tk_mark = U.label(card, "✦", "display", 12, T.BRASS2, 700, 0.0, false, 1.0)
	tk = U.label(card, "", "display", 15, T.INK, 700, 0.04, false, 1.4)
	U.wrap(tk, TextServer.AUTOWRAP_WORD_SMART)
	nn = U.label(card, "", "display", 13, T.WINE, 700, 0.047, false, 1.0)
	card.visible = false
	resized.connect(_layout)


func _fill_line() -> void:
	ln.clear()
	if _who != "":
		var pts := (18 if ui.touch else 16) if _subtitle else 12
		ln.push_font(MvFonts.display(700, 0.12, pts), pts)
		ln.push_color(T.WINE)
		ln.add_text(_who)
		ln.pop()
		ln.pop()
		ln.push_font(MvFonts.body(0.0, 6), 6)
		ln.add_text("  ")     # margin-right 6u
		ln.pop()
	var pt := (21.0 if ui.touch else 18.0) if _subtitle else 13.5
	ln.push_font(MvFonts.body(0.03, pt), pt)
	ln.add_text(_line)
	ln.pop()


## {who, line, task, n, of, dur} | {done: true, hold} | {} hides
func set_card(o, channel: StringName = &"") -> void:
	# A journal hint can still be active the frame a lesson starts.
	# Its delayed dismiss/complete belongs to the old card only.
	var clear: bool = not (o is Dictionary) or o.is_empty()
	if (clear or o.get("done", false)) and channel != &"" and channel != _channel:
		return
	if _beat:
		_beat.phrase = null
		_beat.hide()
	if clear:
		vis = false
		fade_t = 0.0
		return
	if o.get("done", false):
		done = true
		fade_t = float(o.get("hold", 2.2))
		_paint_done()
		return
	if o.has("rhythm"):
		if not _beat:
			_beat = preload("res://ui/screens/coach_beat.gd").new()
			card.add_child(_beat)
		_beat.phrase = o.rhythm
		_beat.show()
	_channel = channel
	done = false
	_compact = o.get("compact", false)
	_subtitle = o.get("subtitle", false)
	_who = str(o.get("who", ""))
	if _who != "" and G.has_text("story.name." + _who):
		_who = G.t("story.name." + _who)
	_line = str(o.get("line", ""))
	_fill_line()
	ln.visible = _who != "" or _line != ""
	var task := str(o.get("task", ""))
	tk.text = task
	tk.visible = task != ""
	tk_mark.visible = tk.visible
	nn.text = "%d / %d" % [int(o.get("n", 0)), int(o.of)] if o.get("of") else ""
	_paint_done()
	vis = true
	fade_t = float(o.get("dur", 0.0))
	_layout()


## Somebody speaks or teaches here. The travel notes' own tips (systems/onboarding) give way to others.
func speaks() -> bool:
	return vis and _channel != &"onboarding"


func _paint_done() -> void:
	tk.add_theme_color_override("font_color", DONE_C if done else T.INK)
	tk_mark.text = "✓" if done else "✦"
	U.style_label(tk_mark, "display", 14 if done else 12, DONE_C if done else T.BRASS2, 700, 0.0, false, 1.0)


func _bottom() -> float:
	if ui and ui.touch:
		return 25.0
	return 14.0 if _compact else 66.0


func _layout() -> void:
	var full := minf(MAX_W, maxf(240.0, size.x * 0.46)) if _compact else MAX_W
	if _subtitle:
		full = clampf(size.x * 0.47, 272.0, 598.0)
	_band = ui.touch.caption_band if ui and ui.touch else Vector2.ZERO
	if _band.y > _band.x:
		full = minf(full, maxf(174.0, _band.y - _band.x))
	var inner := full - PAD.x - PAD.z
	var w := 0.0
	var y := PAD.y
	var ns := nn.get_minimum_size()
	# A task alone is also the first row. Keep the counter in a column
	# of its own even while narrow layouts wrap the task below it.
	var gutter := ns.x + 14.0 if nn.text != "" else 0.0
	if ln.visible:
		# the line keeps clear of the n / of mark in the corner
		ln.size = Vector2(inner - gutter, 0)
		ln.position = Vector2(PAD.x, y)
		var cw := ln.get_content_width()
		w = maxf(w, cw + gutter)
		ln.size = Vector2(cw + 2.0, ln.get_content_height())
		y += ln.get_content_height()
	if tk.visible:
		y += 3.0
		var ms := tk_mark.get_minimum_size()
		var font: Font = tk.get_theme_font("font")
		var reserved := gutter if not ln.visible else 0.0
		var tw := minf(font.get_string_size(tk.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 2.0, inner - reserved - ms.x - 7.0)
		tk.size = Vector2(tw, 10)
		tk.size.y = tk.get_minimum_size().y
		tk_mark.position = Vector2(PAD.x, y + (21.0 - ms.y) * 0.5 - 1.0)
		tk_mark.size = ms
		tk.position = Vector2(PAD.x + ms.x + 7.0, y)
		w = maxf(w, ms.x + 7.0 + tw + reserved)
		y += tk.size.y
	if _beat and _beat.visible:
		w = maxf(w, minf(inner, 224.0))
		_beat.position = Vector2(PAD.x, y + 1.0)
		_beat.size = Vector2(w, 24.0)
		y += 25.0
	y += PAD.w
	if nn.text != "":
		w = maxf(w, nn.get_minimum_size().x + 30.0)
	var W := minf(full, w + PAD.x + PAD.z)
	card.size = Vector2(W, y)
	nn.position = Vector2(W - PAD.z - ns.x, PAD.y + (0.0 if ln.visible else 4.0))
	nn.size = ns
	var left := (size.x - W) * 0.5
	if _band.y > _band.x:
		left = clampf(left, _band.x, maxf(_band.x, _band.y - W))
	card.position = Vector2(left, size.y - _bottom() - y + (1.0 - _k) * 6.0)


func update(rdt: float) -> void:
	if fade_t > 0.0:
		fade_t -= rdt
		if fade_t <= 0.0:
			vis = false
	if vis and _beat and _beat.visible and G.mode == "play":
		_beat.queue_redraw()
	if vis and ui.touch and ui.touch.caption_band != _band:
		_layout()
	var want := 1.0 if (vis and G.mode == "play") else 0.0
	if _k != want:
		_k = move_toward(_k, want, rdt / 0.35)
		card.visible = _k > 0.0
		card.modulate.a = _k
		card.position.y = size.y - _bottom() - card.size.y + (1.0 - _k) * 6.0


func gallery(scene: String) -> bool:
	if scene != "coach":
		return false
	var arr = G.raw("story.dlg.main.teach")
	var line := ""
	if arr is Array and arr.size() and arr[0] is Dictionary:
		line = str(arr[0].get("text", ""))
	set_card({"who": "fran", "line": line, "task": G.t("ui.controls.guard"), "n": 2, "of": 5})
	return true
