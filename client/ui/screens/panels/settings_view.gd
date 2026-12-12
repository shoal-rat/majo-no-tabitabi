extends Control
## The settings form (web panels.js createSettings): two columns of sections on parchment, rows of sliders, on/off and
## choice pills, and the key list (rebinding with a swap when the key is taken). Keyboard: ↑ ↓ choose a row, ← → change
## it, Enter / Space act; mouse: hover selects, click / drag change. The owner calls keys() each frame while it has focus.
## Desktop rows the web lacks: display mode (window / fullscreen) and vsync, in the picture section.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvInput = preload("res://systems/ui/mv_input.gd")

const ROW_H := 40.0
const GAP := 52.0
const PAD := Vector2(6, 4)
const LINE_C := Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.22)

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
var _secs: Array = []       # [{head: Control, rows: [def], h}]
var _rule_x := -1.0
var _built := false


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
	var rule := U.drawer(content, Rect2(), func(ci):
		if _rule_x >= 0.0:
			ci.draw_rect(Rect2(_rule_x, 0, 1, ci.size.y), LINE_C))
	rule.name = "colrule"
	rule.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boot_quality = str(_val("quality"))
	resized.connect(_layout)
	render()


func _val(k: String):
	return ui.settings.get_value(k)


func _sections() -> Array:
	var pct := func(v): return str(roundi(float(v) * 100.0))
	var tog := func(k, l): return {"k": k, "label": l, "type": "toggle"}
	var secs := [
		{"head": "ui.settings.sound", "rows": [_slider("master", "ui.settings.master", 0, 1, 0.05, pct),
			_slider("music", "ui.settings.music", 0, 1, 0.05, pct), _slider("sfx", "ui.settings.sfx", 0, 1, 0.05, pct)]},
		{"head": "ui.settings.view", "rows": [_slider("sens", "ui.settings.sens", 0.2, 3, 0.1, func(v): return "%.1f" % float(v)),
			tog.call("invertY", "ui.settings.invertY"), tog.call("vibration", "client.settings.vibration")]},
		{"head": "ui.settings.picture", "rows": [
			{"k": "quality", "label": "ui.settings.quality", "type": "choice", "note": true,
				"opts": _opts(_tiers(), "ui.settings.q.")},
			{"k": "look", "label": "ui.settings.look", "type": "choice", "opts": _opts(["soft", "vivid"], "ui.settings.lookOpt.")},
			{"k": "display", "label": "client.settings.display", "type": "choice", "opts": _opts(["window", "fullscreen"], "client.settings.displayOpt.")},
			tog.call("vsync", "client.settings.vsync"),
			tog.call("shake", "ui.settings.shake"), tog.call("cinematic", "ui.settings.cinematic"), tog.call("hints", "ui.settings.hints")]},
	]
	if OS.has_feature("web"):
		secs[2].rows = secs[2].rows.filter(func(row): return row.k not in ["display", "vsync"])
	elif preload("res://ui/desktop_update.gd").home() != "":
		secs[2].rows.append(tog.call("desktopUpdates", "client.settings.desktopUpdates"))
	var keys := []
	for a in MvInput.REBIND:
		keys.append({"k": a, "label": "ui.settings.key." + a, "type": "key"})
	keys.append({"k": "_reset", "label": "ui.settings.keyReset", "type": "action"})
	secs.append({"head": "ui.settings.keys", "rows": keys})
	secs.append({"head": "ui.settings.movement", "rows": [{"k": "sprintMode", "label": "ui.settings.sprintMode", "type": "choice",
		"opts": [{"v": "hold", "l": "ui.settings.sprintModeHold"}, {"v": "toggle", "l": "ui.settings.sprintModeToggle"}]}]})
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
	for c in content.get_children():
		if c.name != "colrule":
			content.remove_child(c)
			c.queue_free()
	defs.clear()
	_secs.clear()
	_note = null
	for sec in _sections():
		var s := {"rows": [], "head": _head(sec.head)}
		for d in sec.rows:
			_row(d)
			s.rows.append(d)
			defs.append(d)
		_secs.append(s)
	sel = clampi(sel, 0, defs.size() - 1)
	if defs.size():
		defs[sel].k_sel = 1.0     # the chosen row wears its star from the start (navList.bind)
	_built = true
	_layout()
	paint()


func _head(key: String) -> Control:
	var h := Control.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(h)
	var l := U.tlabel(h, key, {}, "display", 14, T.BRASS3, 600, 0.24, false, 1.0)
	l.name = "l"
	var line := U.drawer(h, Rect2(), func(ci):
		U.hgrad(ci, Rect2(0, 0, ci.size.x, 1), Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.5), Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.0)))
	line.name = "line"
	return h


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
	d.lb = U.tlabel(r, d.label, {}, "body", 15, T.INK, 400, 0.06, false, 1.3)
	var idx := defs.size()
	r.mouse_entered.connect(func():
		d.hover = true
		bg.queue_redraw()
		if sel != idx:
			set_sel(idx))
	r.mouse_exited.connect(func(): d.hover = false; bg.queue_redraw())
	match d.type:
		"slider":
			var trk := Control.new()
			trk.mouse_filter = Control.MOUSE_FILTER_STOP
			trk.size = Vector2(168, 22)
			r.add_child(trk)
			d.trk = trk
			MvBox.make(trk, "track", Rect2(0, 9, 168, 4))
			d.fil = MvBox.make(trk, "track_fill", Rect2(0, 9, 0, 4))
			d.knob = MvBox.make(trk, "knob", Rect2(0, 3, 16, 16))
			d.val = U.label(r, "", "display", 13.5, T.INK2, 600, 0.0, false, 1.0)
			d.val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			trk.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
					if e.pressed:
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
			d.wait = U.tlabel(r, "ui.settings.keyPress", {}, "body", 13.5, T.WINE, 400, 0.06, false, 1.4)
			d.wait.visible = false
			r.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
					r.accept_event()
					_start_capture(d))
		"action":
			r.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
					r.accept_event()
					_reset_keys())
		_:
			var opts: Array = [{"v": true, "l": "ui.settings.on"}, {"v": false, "l": "ui.settings.off"}] if d.type == "toggle" else d.opts
			d.vals = []
			d.opt_nodes = []
			for op in opts:
				var n := Control.new()
				n.mouse_filter = Control.MOUSE_FILTER_STOP
				r.add_child(n)
				var on_bg := MvBox.make(n, "opt_on")
				on_bg.name = "on"
				var l := U.tlabel(n, op.l, {}, "display", 13.5, T.INK3, 600, 0.06, false, 1.5)
				l.name = "l"
				var v = op.v
				n.mouse_entered.connect(func(): n.set_meta("hov", true); _paint_opts(d))
				n.mouse_exited.connect(func(): n.set_meta("hov", false); _paint_opts(d))
				n.gui_input.connect(func(e):
					if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
						n.accept_event()
						_sfx("ui_select", 0.6)
						write(d.k, v))
				d.vals.append(v)
				d.opt_nodes.append(n)
	if d.get("note", false):
		_note = U.label(content, "", "body", 12.5, T.WINE, 400, 0.04, false, 1.5)
		d.note_node = _note


func _draw_row_bg(ci: Control, d: Dictionary) -> void:
	var on: bool = defs.find(d) == sel
	var a := 0.12 if on else (0.06 if d.hover else 0.0)
	if a > 0.0:
		var sb := _sb(a)
		ci.draw_style_box(sb, Rect2(Vector2.ZERO, ci.size))
	var k: float = d.k_sel
	if k > 0.01:
		U.star(ci, Vector2(12, ci.size.y * 0.5), 10.0 * k, T.BRASS3)


var _sbs := {}


func _sb(a: float) -> StyleBoxFlat:
	if not _sbs.has(a):
		var s := StyleBoxFlat.new()
		s.bg_color = Color(148 / 255.0, 113 / 255.0, 47 / 255.0, a)
		s.set_corner_radius_all(4)
		s.anti_aliasing = true
		_sbs[a] = s
	return _sbs[a]


# ---------------------------------------------------------------------------------------------------------------
# layout: CSS columns 2 with unbreakable sections, column gap 52u and a hairline rule

func _sec_h(s: Dictionary) -> float:
	var h := 6.0 + 14.0 + 10.0
	for d in s.rows:
		h += ROW_H
		if d.has("note_node"):
			h += 20.0
	return h + 18.0


func _layout() -> void:
	if not _built or size.x <= 0:
		return
	var W := size.x - 10.0      # leave the thin scrollbar room
	var cw := (W - PAD.x * 2.0 - GAP) * 0.5
	# the shortest column height that fits every section in two columns, in order
	var total := 0.0
	var tallest := 0.0
	for s in _secs:
		total += _sec_h(s)
		tallest = maxf(tallest, _sec_h(s))
	var H := maxf(tallest, total * 0.5)
	var split := _secs.size()
	while true:
		var acc := 0.0
		split = _secs.size()
		var ok := true
		for i in _secs.size():
			var h := _sec_h(_secs[i])
			if acc + h > H + 0.5:
				split = i
				break
			acc += h
		var rest := 0.0
		for i in range(split, _secs.size()):
			rest += _sec_h(_secs[i])
		if rest <= H + 0.5:
			break
		H += 8.0
	var y := PAD.y
	var x := PAD.x
	for i in _secs.size():
		if i == split:
			x = PAD.x + cw + GAP
			y = PAD.y
		var s: Dictionary = _secs[i]
		var hd: Control = s.head
		hd.position = Vector2(x, y + 6.0)
		hd.size = Vector2(cw, 14)
		var l: Label = hd.get_node("l")
		var lw := l.get_minimum_size().x
		l.position = Vector2(0, -3)
		l.size = Vector2(lw, 20)
		var line: Control = hd.get_node("line")
		line.position = Vector2(lw + 10.0, 7)
		line.size = Vector2(maxf(0.0, cw - lw - 10.0), 1)
		line.queue_redraw()
		y += 30.0
		for d in s.rows:
			_place_row(d, Vector2(x, y), cw)
			y += ROW_H
			if d.has("note_node"):
				d.note_node.position = Vector2(x + 24, y + 2)
				d.note_node.size = Vector2(cw - 24, 18)
				y += 20.0
		y += 18.0
	_rule_x = PAD.x + cw + GAP * 0.5 if split < _secs.size() else -1.0
	content.custom_minimum_size = Vector2(W, H + PAD.y * 2.0)
	content.size = content.custom_minimum_size
	content.get_node("colrule").queue_redraw()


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
			d.trk.position = Vector2(right - 36 - 10 - 168, (ROW_H - 22) * 0.5)
		"key":
			var cap: Control = d.cap
			cap.position = Vector2(right - cap.size.x, (ROW_H - cap.size.y) * 0.5)
			var wl: Label = d.wait
			var ws := wl.get_minimum_size()
			wl.position = Vector2(right - ws.x, (ROW_H - ws.y) * 0.5)
			wl.size = ws
		"action":
			pass
		_:
			var x := right
			for i in range(d.opt_nodes.size() - 1, -1, -1):
				var n: Control = d.opt_nodes[i]
				var l: Label = n.get_node("l")
				var ls := l.get_minimum_size()
				n.size = Vector2(ls.x + 22, 26)
				x -= n.size.x
				n.position = Vector2(x, (ROW_H - 26) * 0.5)
				x -= 4.0
				l.position = Vector2(11, (26 - ls.y) * 0.5)
				l.size = ls
				var on: Control = n.get_node("on")
				on.size = n.size


# ---------------------------------------------------------------------------------------------------------------
# values

func write(k: String, v) -> void:
	if ui.settings.get_value(k) == v:
		return
	ui.settings.set_value(k, v)
	if k == "display" or k == "vsync":
		ui.settings.apply_window()
	paint()


func _snap(d: Dictionary, v: float) -> float:
	var s: float = d.step
	return snappedf(clampf(roundf(v / s) * s, d.min, d.max), 0.001)


func _slide_at(d: Dictionary, x: float) -> void:
	var f := clampf(x / 168.0, 0.0, 1.0)
	write(d.k, _snap(d, d.min + f * (d.max - d.min)))


func paint() -> void:
	for d in defs:
		var v = ui.settings.get_value(d.k) if d.k != "_reset" else null
		match d.type:
			"slider":
				var fv: float = float(v) if (v is float or v is int) else d.min
				var f: float = (fv - d.min) / (d.max - d.min)
				d.fil.size = Vector2(168.0 * f, 4)
				d.knob.position = Vector2(168.0 * f - 8.0, 3)
				d.val.text = d.fmt.call(fv)
			"key":
				var on: bool = capturing == d
				d.wait.visible = on
				d.cap.visible = not on
				if not on:
					var b: Array = ui.input.bindings(d.k)
					d.cap.set_text(ui.input.code_label(b[0] if b.size() else ""))
			"action":
				pass
			_:
				_paint_opts(d)
		d.bg.queue_redraw()
	if _note:
		_note.text = G.t("ui.settings.qualityNote") if str(ui.settings.get_value("quality")) != _boot_quality else ""
	if _built and size.x > 0:
		for d in defs:
			if d.type == "key":
				_place_row(d, d.node.position, d.node.size.x)


func _paint_opts(d: Dictionary) -> void:
	var v = ui.settings.get_value(d.k)
	var cur = bool(v) if d.type == "toggle" else v
	for i in d.opt_nodes.size():
		var n: Control = d.opt_nodes[i]
		var on: bool = d.vals[i] == cur
		n.get_node("on").visible = on
		var hov: bool = n.get_meta("hov", false)
		n.get_node("l").add_theme_color_override("font_color", T.INK if (on or hov) else T.INK3)


func set_sel(i: int, quiet := false) -> void:
	if defs.is_empty():
		return
	i = posmod(i, defs.size())
	if i != sel and not quiet:
		_sfx("ui_move", 0.45)
	var old := sel
	sel = i
	for j in [old, sel]:
		if j >= 0 and j < defs.size():
			var d: Dictionary = defs[j]
			var tw: Tween = d.node.create_tween()
			tw.tween_method(func(k): d.k_sel = k; d.bg.queue_redraw(), d.k_sel, 1.0 if j == sel else 0.0, 0.18) \
				.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	scroll.ensure_control_visible(defs[sel].node)


func _adjust(dir: int) -> void:
	var d: Dictionary = defs[sel]
	if d.type == "key" or d.type == "action":
		return
	var v = ui.settings.get_value(d.k)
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
	if capturing == null or ui.real_time - _cap_t < 0.2:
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
				_reset_keys()
			"toggle":
				write(d.k, not bool(ui.settings.get_value(d.k)))
			"choice":
				var i: int = d.vals.find(ui.settings.get_value(d.k))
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
