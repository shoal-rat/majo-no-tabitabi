extends Control
## The settings form: fixed section index and scrolling parchment, rows of sliders, on/off and
## choice pills, and the key list (rebinding with a swap when the key is taken). Keyboard: ↑ ↓ choose a row, ← → change
## it, Enter / Space act; PgUp / PgDn switch sections, click / drag change. The owner calls keys() each frame while it has focus.
## Desktop rows the web lacks: display mode (window / fullscreen) and vsync, in the picture section.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const MvInput = preload("res://systems/ui/mv_input.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")

const ROW_H := 48.0
const TRACK := 238.0
const LINE_C := Color(0.392, 0.286, 0.227, 0.34)      # T.INK2, thinned
const OCHRE := Color("#e6a945")

var ui
var scroll: ScrollContainer
var content: Control
var defs: Array = []        # row defs in nav order
var sel := 0
var capturing = null        # the key row being chosen, or null
var _cap_t := 0.0
var _took_t := -9.0
var _boot_quality := ""
var _note: Label
var _pulse := 0.0
var _secs: Array = []
var section := 0
var rail: Control
var landscape: Control
var heading: Label
var detail: Label
var _built := false
var hand_guide: Control


func _init(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll = ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(scroll)
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(content)
	rail = U.drawer(self, Rect2(), func(ci):
		D_.pen(ci, Vector2(ci.size.x - 1, 2), Vector2(ci.size.x - 1, ci.size.y - 2), 1.0, LINE_C, 40.0))
	heading = U.label(self, "", "display", 23, T.INK, 700, 0.1)
	heading.position = Vector2(247, 0)
	detail = U.label(self, "", "body", 14, T.INK2, 400, 0.04)
	detail.position = Vector2(248, 36)
	landscape = U.drawer(self, Rect2(), _landscape)
	_boot_quality = str(G.quality.name) if G.quality.get("mobile", false) else str(_val("quality"))
	if G.quality.get("mobile", false):
		var sky = G.sys("sky")
		if sky and sky.view:
			sky.view.size_changed.connect(_quality_note)
	resized.connect(_layout)
	render()


func _val(k: String):
	if k == "_hand" or k == "_mirror":
		var inp = G.sys("input")
		if k == "_mirror" and inp:
			return inp.hand.source.beauty if inp.hand.source.mirror else -1
		return inp != null and inp.hand.enabled
	return ui.settings.get_value(k)


func _sections() -> Array:
	var pct := func(v): return str(roundi(float(v) * 100.0))
	var tog := func(k, l): return {"k": k, "label": l, "type": "toggle"}
	var secs := [
		{"head": "ui.settings.sound", "rows": [_slider("master", "ui.settings.master", 0, 1, 0.05, pct),
			_slider("music", "ui.settings.music", 0, 1, 0.05, pct), _slider("sfx", "ui.settings.sfx", 0, 1, 0.05, pct)]},
		{"head": "ui.settings.view", "rows": [_slider("sens", "ui.settings.sens", 0.2, 3, 0.1, func(v): return "%.1f" % float(v)),
			tog.call("invertY", "ui.settings.invertY"), tog.call("vibration", "android.vibration" if ui.touch != null else "client.settings.vibration")]},
		{"head": "ui.settings.picture", "rows": [
			{"k": "quality", "label": "ui.settings.quality", "type": "choice", "note": true,
				"opts": _opts(_tiers(), "ui.settings.q.")},
			{"k": "look", "label": "ui.settings.look", "type": "choice", "opts": _opts(["soft", "vivid"], "ui.settings.lookOpt.")},
			{"k": "display", "label": "client.settings.display", "type": "choice", "opts": _opts(["window", "fullscreen"], "client.settings.displayOpt.")},
			tog.call("vsync", "client.settings.vsync"),
			tog.call("cap60", "client.settings.cap60"), tog.call("adaptive", "android.adaptive"),
			tog.call("shake", "ui.settings.shake"), tog.call("cinematic", "ui.settings.cinematic"), tog.call("hints", "ui.settings.hints")]},
	]
	var practice := {"k": "_range", "label": "client.range.open", "type": "action"}
	if ui.touch != null:
		secs[1].rows = secs[1].rows.filter(func(row): return row.k != "sens")
		secs[2].rows = secs[2].rows.filter(func(row): return row.k not in ["display", "vsync", "cap60", "adaptive"])
		if G.quality.get("mobile", false):
			secs[2].rows[0].label = "android.quality"
			secs[2].rows[0].opts = _opts(_tiers(), "android.tier.")
			secs[2].rows.insert(1, tog.call("androidAdaptive", "android.adaptive"))
		secs[2].rows.append(tog.call("android60", "android.fps"))
		secs.append({"head": "ui.touch.set.head", "rows": [
			_slider("touchSize", "ui.touch.set.size", 0.8, 1.15, 0.05, pct),
			_slider("touchAlpha", "ui.touch.set.alpha", 0.35, 1, 0.05, pct),
			_slider("touchSens", "ui.touch.set.sens", 0.3, 3, 0.1, func(v): return "%.1f" % float(v))]})
		secs.back().rows.append(practice)
		return secs
	if OS.has_feature("web"):
		secs[2].rows = secs[2].rows.filter(func(row): return row.k not in ["display", "vsync", "cap60", "adaptive"])
	elif preload("res://ui/desktop_update.gd").home() != "":
		secs[2].rows.append(tog.call("desktopUpdates", "client.settings.desktopUpdates"))
	var keys := []
	for a in MvInput.REBIND:
		keys.append({"k": a, "label": "ui.settings.key." + a, "type": "key"})
	keys.append({"k": "_reset", "label": "ui.settings.keyReset", "type": "action"})
	secs.append({"head": "ui.settings.keys", "rows": keys})
	secs.append({"head": "ui.settings.movement", "rows": [{"k": "sprintMode", "label": "ui.settings.sprintMode", "type": "choice",
		"opts": [{"v": "hold", "l": "ui.settings.sprintModeHold"}, {"v": "toggle", "l": "ui.settings.sprintModeToggle"}]}]})
	if not G.quality.get("web_touch", false):
		var inp = G.sys("input")
		if inp and inp.hand.source.available():
			secs.append({"head": "client.hand.title", "rows": [
				{"k": "_hand", "label": "client.hand.mode", "type": "choice",
					"opts": [{"v": false, "l": "ui.settings.off"}, {"v": true, "l": "ui.settings.on"}]},
				{"k": "_mirror", "label": "client.hand.mirror", "type": "choice",
					"opts": [{"v": -1, "l": "client.hand.hide"}, {"v": 0, "l": "client.hand.raw"},
						{"v": 1, "l": "client.hand.natural"}, {"v": 2, "l": "client.hand.soft"}]},
				practice]})
		else:
			secs.back().rows.append(practice)
		secs.append({"head": "client.pad.title", "rows": [
			{"k": "trackpadMode", "label": "client.pad.mode", "type": "choice",
				"opts": _opts(["auto", "on", "off"], "client.pad.")},
			tog.call("trackpadSwipe", "client.pad.swap"),
			_slider("trackpadThreshold", "client.pad.distance", 20, 100, 5, func(v): return str(roundi(v))),
			tog.call("trackpadReverse", "client.pad.reverse"),
			_slider("trackpadAim", "client.pad.aim", 0.4, 1.0, 0.05, func(v): return "%d%%" % roundi(v * 100)),
		]})
	else:
		secs.back().rows.append(practice)
	return secs


## the client's quality tiers (data/quality.json), low to high
func _tiers() -> Array:
	var q = G.data("quality", {})
	var out := []
	for k in ["low", "med", "high"]:
		if not (q is Dictionary) or q.is_empty() or q.has(k):
			out.append(k)
	return out


func _opts(vals: Array, prefix: String) -> Array:
	var out := []
	for v in vals:
		out.append({"v": v, "l": prefix + str(v)})
	return out


func _slider(k: String, label: String, mn: float, mx: float, step: float, fmt: Callable) -> Dictionary:
	return {"k": k, "label": label, "type": "slider", "min": mn, "max": mx, "step": step, "fmt": fmt}


# ---------------------------------------------------------------------------------------------------------------
# build

func render() -> void:
	for parent in [content, rail]:
		for child in parent.get_children():
			parent.remove_child(child)
			child.queue_free()
	capturing = null
	defs.clear()
	_secs.clear()
	_note = null
	hand_guide = null
	for sec in _sections():
		var s := {"rows": [], "btn": _section_button(sec.head, _secs.size()), "key": sec.head, "first": defs.size()}
		for d in sec.rows:
			d.section = _secs.size()
			_row(d)
			s.rows.append(d)
			defs.append(d)
		if sec.head == "client.hand.title":
			hand_guide = preload("res://ui/widgets/hand_guide.gd").guide(content, G.sys("input"))
		_secs.append(s)
	sel = clampi(sel, 0, defs.size() - 1)
	if defs.size():
		defs[sel].k_sel = 1.0     # the chosen row wears its star from the start (navList.bind)
	_built = true
	_layout()
	paint()


func _row(d: Dictionary) -> void:
	var r := Control.new()
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	r.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	content.add_child(r)
	d.node = r
	d.hover = false
	d.k_sel = 0.0
	var bg := U.drawer(r, Rect2(), func(ci): _draw_row_bg(ci, d))
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.bg = bg
	d.lb = U.tlabel(r, d.label, {}, "body", 16, T.INK, 400, 0.06, false, 1.3)
	var idx := defs.size()
	r.mouse_entered.connect(func():
		d.hover = true
		bg.queue_redraw())
	r.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and capturing == null:
			set_sel(idx, true, false))
	r.mouse_exited.connect(func(): d.hover = false; bg.queue_redraw())
	match d.type:
		"slider":
			var trk := Control.new()
			trk.mouse_filter = Control.MOUSE_FILTER_STOP
			trk.size = Vector2(TRACK, 38)
			r.add_child(trk)
			d.trk = trk
			MvBox.make(trk, "track", Rect2(0, 17, TRACK, 4))
			d.fil = MvBox.make(trk, "track_fill", Rect2(0, 17, 0, 4))
			d.knob = MvBox.make(trk, "knob", Rect2(0, 11, 16, 16))
			d.val = U.label(r, "", "display", 13.5, T.INK2, 600, 0.0, false, 1.0)
			d.val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			trk.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
					if e.pressed:
						set_sel(idx, true, false)
						d.drag = true
						_slide_at(d, e.position.x)
					else:
						d.drag = false
						_sfx("ui_move", 0.4)
					trk.accept_event()
				elif e is InputEventMouseMotion and d.get("drag", false):
					_slide_at(d, e.position.x))
		"key":
			d.cap = U.keycap(r, "", true, true)
			d.slot = MvBox.make(r, "keycap_paper", Rect2(), {"ring_a": Vector2(0, 1.6), "ring_a_c": T.WINE, "hand": 0.9})     # an empty cap waits for its letter
			d.wait = U.tlabel(r, "ui.settings.keyPress", {}, "body", 13.5, T.WINE, 400, 0.06, false, 1.4)
			d.slot.visible = false
			d.wait.visible = false
			r.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
					r.accept_event()
					_start_capture(d))
		"action":
			r.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
					r.accept_event()
					_action(d))
		_:
			var opts: Array = [{"v": true, "l": "ui.settings.on"}, {"v": false, "l": "ui.settings.off"}] if d.type == "toggle" else d.opts
			d.vals = []
			d.opt_nodes = []
			for op in opts:
				var n := Control.new()
				n.mouse_filter = Control.MOUSE_FILTER_STOP
				r.add_child(n)
				var on_bg := MvBox.make(n, "opt_on", Rect2(), {"ring_a": Vector2(0.6, 1.2), "ring_a_c": T.a(T.INK, 0.72), "hand": 0.8,
					"fill0": T.a(OCHRE, 0.34), "fill1": T.a(OCHRE, 0.26), "wash": 0.6})
				on_bg.name = "on"
				var l := U.tlabel(n, op.l, {}, "display", 15, T.INK2, 600, 0.06, false, 1.5)
				l.name = "l"
				var v = op.v
				n.mouse_entered.connect(func(): n.set_meta("hov", true); _paint_opts(d))
				n.mouse_exited.connect(func(): n.set_meta("hov", false); _paint_opts(d))
				n.gui_input.connect(func(e):
					if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
						n.accept_event()
						_sfx("ui_select", 0.6)
						set_sel(idx, true, false)
						write(d.k, v))
				d.vals.append(v)
				d.opt_nodes.append(n)
	if d.get("note", false):
		_note = U.label(content, "", "body", 12.5, T.WINE, 400, 0.04, false, 1.5)
		d.note_node = _note


func _draw_row_bg(ci: Control, d: Dictionary) -> void:
	var on: bool = defs.find(d) == sel
	D_.hline(ci, 18, ci.size.x - 18, ci.size.y - 1.5, 0.9, LINE_C, 0.1)
	var k: float = d.k_sel
	if on or k > 0.01:
		# the brush goes along the line that is chosen
		D_.swash(ci, Rect2(-2, 3, (ci.size.x + 10) * lerpf(0.5, 1.0, k), ci.size.y - 7), Color(OCHRE, 0.40 * k), 0)
		U.star(ci, Vector2(13, ci.size.y * 0.5), 10.0 * k, T.BRASS3)
	elif d.hover:
		D_.swash(ci, Rect2(1, 3, ci.size.x - 2, ci.size.y - 7), Color(OCHRE, 0.16), 0)


# ---------------------------------------------------------------------------------------------------------------
# A fixed index keeps the other sections reachable while the binding list scrolls.
const HELP := {
	"client.hand.title": "client.hand.about",
	"ui.settings.sound": "client.ui.sound", "ui.settings.view": "client.ui.view",
	"ui.settings.picture": "client.ui.picture", "ui.settings.keys": "client.ui.keys",
	"ui.settings.movement": "client.ui.movement", "ui.touch.set.head": "client.ui.touch",
}


func _section_button(key: String, idx: int) -> Control:
	var btn := U.drawer(rail, Rect2(0, idx * 59 + 8, 205, 51), func(ci):
		var active := section == idx
		if active:
			D_.swash(ci, Rect2(-3, 1, ci.size.x + 4, ci.size.y - 3), Color(OCHRE, 0.62), 1)
			D_.pen(ci, Vector2(54, ci.size.y - 9), Vector2(ci.size.x - 34, ci.size.y - 9.6), 1.6, T.WINE, 14.0, 0.8)
			U.star(ci, Vector2(ci.size.x - 20, 25), 13, T.WINE, 0.15)
		elif ci.get_meta("hover", false):
			D_.swash(ci, Rect2(-3, 1, ci.size.x + 4, ci.size.y - 3), Color(OCHRE, 0.2), 1)
		else:
			D_.hline(ci, 10, ci.size.x - 10, 49.5, 0.9, LINE_C, 0.15))
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(func(): btn.set_meta("hover", true); btn.queue_redraw())
	btn.mouse_exited.connect(func(): btn.set_meta("hover", false); btn.queue_redraw())
	btn.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			btn.accept_event()
			if capturing == null:
				set_sel(_secs[idx].first))
	var nr := U.label(btn, "%02d" % (idx + 1), "display", 14, T.BRASS3, 600)
	nr.name = "nr"
	nr.position = Vector2(17, 15)
	var name_lb := U.tlabel(btn, key, {}, "display", 17, T.INK, 600, 0.1)
	name_lb.name = "title"
	name_lb.position = Vector2(56, 12)
	return btn


func _layout() -> void:
	if not _built or size.x <= 0 or defs.is_empty():
		return
	section = defs[sel].section
	var x := 244.0
	scroll.offset_left = x
	scroll.offset_top = 72.0
	var w := size.x - x - 16.0
	var y := 1.0
	for i in _secs.size():
		var s: Dictionary = _secs[i]
		var active := section == i
		var b: Control = s.btn
		b.queue_redraw()
		if active:
			heading.text = G.t(s.key)
			if s.key == "client.pad.title":
				_pad_help()
			else:
				detail.text = G.t(HELP[s.key])
		for d in s.rows:
			d.node.visible = active
			if d.has("note_node"):
				d.note_node.visible = active
			if not active:
				continue
			_place_row(d, Vector2(1, y), w - 2)
			y += ROW_H
			if d.has("note_node"):
				d.note_node.position = Vector2(24, y)
				d.note_node.size = Vector2(w - 26, 18)
				y += 18.0
	if hand_guide:
		hand_guide.visible = _secs[section].key == "client.hand.title"
		if hand_guide.visible:
			hand_guide.position = Vector2(0, y)
			hand_guide.size = Vector2(w, 217)
			y += 217
	content.custom_minimum_size = Vector2(w, y + 2.0)
	content.size = content.custom_minimum_size
	rail.size = Vector2(225, size.y)
	rail.queue_redraw()
	landscape.visible = y + 230 <= size.y
	if landscape.visible:
		landscape.position = Vector2(x, size.y - 145)
		landscape.size = Vector2(w, 145)
		landscape.queue_redraw()


func _pad_help() -> void:
	var inp = G.sys("input")
	if inp == null:
		return
	if not inp.trackpad.enabled:
		detail.text = G.t("client.pad.idle")
		return
	var hints := {"reset": ""}
	for action in ["attack", "cast"]:
		var assist: String = inp.trackpad.SHORTCUTS[action]
		var list: Array = inp.bindings[action]
		var code: String = assist if list.has(assist) else list[0]
		hints["key" if action == "cast" else action] = inp.code_label(code)
	if not inp.keys.values().has("Digit0"):
		hints.reset = G.t("client.pad.reset", {"key": inp.code_label("Digit0")})
	detail.text = G.t("client.pad.help", hints)


## The road she is on, in watercolour at the foot of a short page.
func _landscape(ci: Control) -> void:
	var w := ci.size.x
	var h := ci.size.y
	var foot := h - 16.0
	D_.dab(ci, Vector2(w * 0.80, 42), 62, Color("#f0b64e8c"), 1)
	for r in [[0.30, 30.0, 120.0], [0.42, 38.0, 150.0], [0.62, 22.0, 170.0], [0.74, 34.0, 130.0], [0.93, 26.0, 120.0]]:   # clouds
		ci.draw_texture_rect(MvArt.painting("dab1"), Rect2(w * r[0] - r[2] * 0.5, r[1] - 9.0, r[2], 20.0), false, Color("#9cb7dc4d"))
	for r in [[0.36, 150.0, 0.5], [0.53, 210.0, 0.62], [0.71, 170.0, 0.45], [0.88, 230.0, 0.6]]:                          # far hills
		D_.paint(ci, "mark_hill", Rect2(w * r[0] - r[1] * 0.5, foot - r[1] * 0.66, r[1], r[1]), Color(0.86, 0.95, 1.0, r[2]))
	D_.swash(ci, Rect2(w * 0.05, foot - 8, w * 0.95, 20), Color("#a9b86a8c"), 3)
	D_.swash(ci, Rect2(w * 0.24, foot - 3, w * 0.70, 14), Color("#7f9a566e"), 1)
	for r in [["mark_grove", 0.40, 66.0], ["mark_roof", 0.555, 62.0], ["mark_mill", 0.70, 92.0], ["mark_grove", 0.86, 74.0], ["mark_cart", 0.255, 46.0]]:
		D_.paint(ci, r[0], Rect2(w * r[1] - r[2] * 0.5, foot - r[2] * 0.88, r[2], r[2]), Color(1, 1, 1, 0.92))
	D_.hline(ci, w * 0.02, w * 0.98, foot + 7.0, 1.0, LINE_C, 0.3)
	D_.paint(ci, "witch", Rect2(w * 0.10, 0, 92, 57), Color(1, 1, 1, 0.94), -0.06)
	for i in 7:                                                              # where she came from
		var a := Vector2(w * 0.10 - 6.0 - i * 9.0, 41.0 + i * i * 0.55)
		D_.pen(ci, a, a + Vector2(-5.0, 1.0 + i * 0.25), 1.1, T.a(T.WINE, 0.6 - i * 0.07), 1.5, 0.2)


func jump_section(direction: int) -> void:
	if capturing == null:
		set_sel(_secs[posmod(section + direction, _secs.size())].first)


func _place_row(d: Dictionary, p: Vector2, w: float) -> void:
	var r: Control = d.node
	r.position = p
	r.size = Vector2(w, ROW_H)
	var lh: float = d.lb.get_minimum_size().y
	d.lb.position = Vector2(24, (ROW_H - lh) * 0.5)
	d.lb.size = Vector2(w * 0.5, lh)
	var right := w - 10.0
	match d.type:
		"slider":
			d.val.size = Vector2(36, 16)
			d.val.position = Vector2(right - 36, (ROW_H - 16) * 0.5)
			d.trk.position = Vector2(right - 36 - 10 - TRACK, (ROW_H - 38) * 0.5)
		"key":
			var cap: Control = d.cap
			cap.position = Vector2(right - cap.size.x, (ROW_H - cap.size.y) * 0.5)
			var wl: Label = d.wait
			var ws := wl.get_minimum_size()
			wl.position = Vector2(right - ws.x, (ROW_H - ws.y) * 0.5)
			wl.position.x -= 14.0
			wl.size = ws
			d.slot.position = wl.position - Vector2(14, 4)
			d.slot.size = ws + Vector2(28, 8)
		"action":
			pass
		_:
			var x := right
			for i in range(d.opt_nodes.size() - 1, -1, -1):
				var n: Control = d.opt_nodes[i]
				var l: Label = n.get_node("l")
				var ls := l.get_minimum_size()
				n.size = Vector2(ls.x + 34, 36)
				x -= n.size.x
				n.position = Vector2(x, (ROW_H - 36) * 0.5)
				x -= 4.0
				l.position = Vector2(17, (36 - ls.y) * 0.5)
				l.size = ls
				var on: Control = n.get_node("on")
				on.size = n.size


# ---------------------------------------------------------------------------------------------------------------
# values

func write(k: String, v) -> void:
	if _val(k) == v:
		return
	if k == "_hand" or k == "_mirror":
		var inp = G.sys("input")
		if inp and k == "_hand":
			inp.hand.set_enabled(inp, v)
		elif inp:
			inp.hand.source.mirror = int(v) >= 0
			inp.hand.source.beauty = maxi(int(v), 0)
	else:
		ui.settings.set_value(k, v)
	if k == "trackpadMode":
		_pad_help()
	if k == "display" or k == "vsync":
		ui.settings.apply_window()
	paint()


func _snap(d: Dictionary, v: float) -> float:
	var s: float = d.step
	return snappedf(clampf(roundf(v / s) * s, d.min, d.max), 0.001)


func _slide_at(d: Dictionary, x: float) -> void:
	var f := clampf(x / TRACK, 0.0, 1.0)
	write(d.k, _snap(d, d.min + f * (d.max - d.min)))


func paint() -> void:
	for d in defs:
		var v = _val(d.k) if d.type != "action" else null
		match d.type:
			"slider":
				var fv: float = float(v) if (v is float or v is int) else d.min
				var f: float = (fv - d.min) / (d.max - d.min)
				d.fil.size = Vector2(TRACK * f, 4)
				d.knob.position = Vector2(TRACK * f - 8.0, 11)
				d.val.text = d.fmt.call(fv)
			"key":
				var on: bool = capturing == d
				d.wait.visible = on
				d.slot.visible = on
				d.cap.visible = not on
				if not on:
					var b: Array = ui.input.bindings(d.k)
					d.cap.set_text(ui.input.code_label(b[0] if b.size() else ""))
			"action":
				pass
			_:
				_paint_opts(d)
		d.bg.queue_redraw()
	_quality_note()
	if _built and size.x > 0:
		for d in defs:
			if d.type == "key":
				_place_row(d, d.node.position, d.node.size.x)


func _quality_note() -> void:
	if not is_instance_valid(_note):
		return
	var changed := str(ui.settings.get_value("quality")) != _boot_quality
	if G.quality.get("mobile", false):
		var sky = G.sys("sky")
		if sky and sky.view:
			var px: Vector2i = sky.view.size
			_note.add_theme_color_override("font_color", T.WINE if changed else T.INK2)
			_note.text = G.t("android.resolution", {"w": px.x, "h": px.y}) + ("　" + G.t("android.restart") if changed else "")
			return
	_note.text = G.t("ui.settings.qualityNote") if changed else ""


func _paint_opts(d: Dictionary) -> void:
	var v = _val(d.k)
	var cur = bool(v) if d.type == "toggle" else v
	for i in d.opt_nodes.size():
		var n: Control = d.opt_nodes[i]
		var on: bool = d.vals[i] == cur
		n.get_node("on").visible = on
		var hov: bool = n.get_meta("hov", false)
		n.get_node("l").add_theme_color_override("font_color", T.INK if (on or hov) else T.INK2)


func set_sel(i: int, quiet := false, reveal := true) -> void:
	if defs.is_empty():
		return
	i = posmod(i, defs.size())
	if i != sel and not quiet:
		_sfx("ui_move", 0.45)
	var old := sel
	sel = i
	if defs[sel].section != section:
		_layout()
		scroll.scroll_vertical = 0
	if reveal:
		U.reveal.call_deferred(scroll, defs[sel].node)
	if old == sel:
		return
	for j in [old, sel]:
		if j >= 0 and j < defs.size():
			var d: Dictionary = defs[j]
			var tw: Tween = d.node.create_tween()
			tw.tween_method(func(k): d.k_sel = k; d.bg.queue_redraw(), d.k_sel, 1.0 if j == sel else 0.0, 0.18) \
				.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func _adjust(dir: int) -> void:
	var d: Dictionary = defs[sel]
	if d.type == "key" or d.type == "action":
		return
	var v = _val(d.k)
	if d.type == "slider":
		write(d.k, _snap(d, (float(v) if (v is float or v is int) else d.min) + dir * d.step))
	else:
		var cur = bool(v) if d.type == "toggle" else v
		var i: int = d.vals.find(cur)
		i = clampi((0 if i < 0 else i) + dir, 0, d.vals.size() - 1)
		write(d.k, d.vals[i])
	_sfx("ui_move", 0.45)


# ---------------------------------------------------------------------------------------------------------------
# key capture: the next key or mouse button becomes the action's key; Esc cancels; a taken key asks to swap

func _start_capture(d: Dictionary) -> void:
	if ui.real_time - _took_t < 0.4:
		return    # the click that ended a mouse-button capture must not start another
	capturing = d
	_cap_t = ui.real_time
	_sfx("ui_select", 0.5)
	paint()


func _end_capture() -> void:
	if capturing == null:
		return
	capturing = null
	paint()


func _poll_capture() -> void:
	var inp = ui.input
	if capturing == null:
		return
	if inp.code_pressed("Escape"):
		_sfx("ui_move", 0.4)
		_end_capture()
		return
	if not inp.any_pressed:
		return
	for c in inp.pressed:
		var code := str(c)
		if code in MvInput.NO_BIND:
			continue
		if code.begins_with("Mouse"):
			if not (code in ["Mouse0", "Mouse1", "Mouse2"]) or ui.real_time - _cap_t < 0.25:
				continue
			_took_t = ui.real_time
		_take(code)
		return


func _take(code: String) -> void:
	var d = capturing
	if d == null:
		return
	_end_capture()
	var inp = ui.input
	var owner: String = inp.key_owner(d.k, code)
	if owner != "":
		var b: Array = inp.bindings(d.k)
		var mine: String = b[0] if b.size() else ""
		var yes: bool = await ui.confirm({"title": G.t("ui.settings.keyTakenTitle"),
			"text": G.t("ui.settings.keyTakenText", {"key": inp.code_label(code), "action": G.t("ui.settings.key." + owner), "mine": inp.code_label(mine)}),
			"yes": G.t("ui.settings.keySwapYes"), "no": G.t("ui.settings.keySwapNo")})
		if yes and inp.rebind(d.k, code) != "same":
			_sfx("ui_select", 0.6)
		paint()
		return
	if inp.rebind(d.k, code) != "same":
		_sfx("ui_select", 0.6)
	paint()


func _action(d: Dictionary) -> void:
	if d.k == "_range":
		ui.input.eat()
		var room := preload("res://ui/screens/panels/hand_range.gd").new()
		room.open(ui)
		# A denied permission turns off the session switch while the form is covered.
		room.tree_exited.connect(paint, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	else:
		_reset_keys()


func _reset_keys() -> void:
	var k = ui.settings.get_value("keys", {})
	if k is Dictionary and k.size():
		ui.input.reset_keys()
	_sfx("ui_select", 0.6)
	paint()


# ---------------------------------------------------------------------------------------------------------------

## keyboard, each frame while the form has focus
func keys() -> void:
	var inp = ui.input
	if capturing != null:
		_pulse += get_process_delta_time()
		capturing.wait.modulate.a = 0.45 + 0.55 * (0.5 - 0.5 * cos(_pulse / 0.9 * PI))
		_poll_capture()
		inp.eat()
		return
	if inp.code_pressed("PageUp"):
		jump_section(-1)
		return
	if inp.code_pressed("PageDown"):
		jump_section(1)
		return
	if inp.U:
		set_sel(sel - 1)
	if inp.D:
		set_sel(sel + 1)
	if inp.L:
		_adjust(-1)
	if inp.R:
		_adjust(1)
	if inp.confirm(false):
		var d: Dictionary = defs[sel]
		match d.type:
			"key":
				_start_capture(d)
			"action":
				_action(d)
			"toggle":
				write(d.k, not bool(_val(d.k)))
			"choice":
				var i: int = d.vals.find(_val(d.k))
				write(d.k, d.vals[(i + 1) % d.vals.size()])


func index_of(k: String) -> int:
	for i in defs.size():
		if defs[i].k == k:
			return i
	return -1


func _sfx(name: String, vol := 1.0) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name, {"vol": vol})
