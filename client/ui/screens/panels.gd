extends Control
## Panels shared by the title screen and the pause scroll (web `src/ui/panels.js`): the settings form, the controls
## table, a titled parchment sheet holding either (the title screen's sub-pages), and the confirm slip under a wax seal.
## Every panel is keyboard (arrows / WASD / Enter / Esc) and mouse operable.
##   await open_sheet("settings" | "controls")     await confirm_box({title, text, yes, no, seal}) -> bool
##   embed_settings(host) -> Control + settings_input() each frame (the pause scroll's settings tab)

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const SettingsView = preload("res://ui/screens/panels/settings_view.gd")
const ControlsView = preload("res://ui/screens/panels/controls_view.gd")


class Wait extends RefCounted:
	signal done(v)


var ui
var _embedded = null     # the settings form inside the pause scroll
var _views: Array = []   # live settings / controls views (relabel)

## a key is being chosen in the pause scroll's settings
var settings_capturing: bool:
	get: return _embedded != null and is_instance_valid(_embedded) and _embedded.capturing != null


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func relabel() -> void:
	for v in _views:
		if is_instance_valid(v):
			v.render()


# ---------------------------------------------------------------------------------------------------------------
# the pause scroll's settings tab

## Build the settings form filling `host` (on parchment). Returns it.
func embed_settings(host: Control) -> Control:
	if is_instance_valid(_embedded):
		if _embedded.get_parent() == host and _embedded.capturing == null:
			_embedded.paint()
			return _embedded
		_embedded.queue_free()
	var v = SettingsView.new(ui)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(v)
	_embedded = v
	_track(v)
	return v


## Each frame while the settings tab has focus. "capture" while a key is being chosen (the caller then gives it every
## key and skips its own hotkeys), "" otherwise.
func settings_input() -> String:
	if _embedded == null or not is_instance_valid(_embedded):
		return ""
	var was: bool = _embedded.capturing != null
	_embedded.keys()
	return "capture" if was or _embedded.capturing != null else ""


func input_changed() -> void:
	for m in ui.modals:
		if m.has("device"):
			m.device.call()


func _track(v) -> void:
	_views = _views.filter(func(x): return is_instance_valid(x))
	_views.append(v)


# ---------------------------------------------------------------------------------------------------------------
# modal shell: a dimmed, softly vignetted veil with a parchment card that settles in (web .modal)

func _shell(w: float) -> Dictionary:
	var m := Control.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.layers.host.add_child(m)    # above whatever is open (title, pause scroll)
	U.backdrop_blur(m)
	MvBox.make(m, "", Rect2(), {"fill_kind": 2, "fill0": Color(10 / 255.0, 14 / 255.0, 32 / 255.0, 0.42),
		"fill1": Color(4 / 255.0, 6 / 255.0, 16 / 255.0, 0.8), "rad_center": Vector2(0.5, 0.45), "rad_size": Vector2(0.72, 0.8)}) \
		.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := MvBox.new("paper")
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.size = Vector2(w, 100)
	card.pivot_offset = card.size * 0.5
	m.add_child(card)
	m.modulate.a = 0.0
	var tw := m.create_tween().set_parallel(true)
	tw.tween_property(m, "modulate:a", 1.0, 0.24)
	card.scale = Vector2(0.985, 0.985)
	tw.tween_property(card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	return {"m": m, "card": card, "dy": 8.0}


func _place(sh: Dictionary) -> void:
	var m: Control = sh.m
	var card: Control = sh.card
	card.pivot_offset = card.size * 0.5
	card.position = ((m.size - card.size) * 0.5).round() + Vector2(0, sh.dy)


func _settle(sh: Dictionary) -> void:
	var tw: Tween = sh.m.create_tween()
	tw.tween_method(func(y): sh.dy = y; _place(sh), 8.0, 0.0, 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func _close_shell(sh: Dictionary) -> void:
	var m: Control = sh.m
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := m.create_tween()
	tw.tween_property(m, "modulate:a", 0.0, 0.24)
	tw.tween_callback(m.queue_free)


# ---------------------------------------------------------------------------------------------------------------
# the titled sheet (title screen → settings / controls)

## A titled parchment sheet holding the settings form or the controls table. Awaitable; resolves when closed.
func open_sheet(kind: String) -> void:
	var w := Wait.new()
	var sh := _shell(1000.0)
	var card: Control = sh.card
	var pad := Vector4(56, 40, 56, 30)   # l t r b
	# header: the seal, the title, an ink rule
	var hd := Control.new()
	hd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(hd)
	var seal := U.seal(hd, G.t("ui.seal.title") if G.has_text("ui.seal.title") else "", 30)
	var tt := U.tlabel(hd, "ui.title.settings" if kind == "settings" else "ui.title.controls", {}, "display", 26, T.INK, 700, 0.16, false, 1.0)
	var rule := U.rule(hd, true)
	# the close cross
	var x := _cross(card)
	# body
	var view = SettingsView.new(ui) if kind == "settings" else ControlsView.new(ui)
	card.add_child(view)
	_track(view)
	# footer: a hairline, the hint, the back button
	var ft := Control.new()
	ft.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(ft)
	var ft_line := U.drawer(ft, Rect2(), func(ci): D_.hline(ci, 0, ci.size.x, 0, 1.0, T.a(T.INK2, 0.5), 0.12))
	var hs := {"box": null}       # (a lambda cannot assign an outer local)
	var paint_hint := func():
		hs.box = U.hint_line(hs.box, "ui.menu.hintAdjust" if kind == "settings" else "ui.menu.hintClose",
			{"left": "←", "right": "→"} if kind == "settings" else {"key": ui.input.code_label("Escape")})
		if kind == "settings":
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(14, 1)
			hs.box.add_child(gap)
			var more := U.hint_line(null, "ui.menu.hintClose", {"key": ui.input.code_label("Escape")})
			for c in more.get_children():
				more.remove_child(c)
				hs.box.add_child(c)
			more.free()
	paint_hint.call()
	var hint: HBoxContainer = hs.box
	ft.add_child(hint)
	hint.visible = ui.touch == null
	var back := U.button(ft, G.t("ui.title.back"), "resume")
	# size: 1000u wide, at most 640u tall
	var body_h := 470.0
	if kind != "settings":
		view.size = Vector2(1000.0 - pad.x - pad.z + 10.0, body_h)   # lays the table out at its width first
		body_h = minf(470.0, view.content_height())
	var hd_h := 30.0
	var ft_h := 16.0 + 12.0 + back.size.y
	var H := pad.y + hd_h + 18.0 + body_h + ft_h + pad.w
	card.size = Vector2(1000, minf(640.0, H))
	var iw := 1000.0 - pad.x - pad.z
	hd.position = Vector2(pad.x, pad.y)
	hd.size = Vector2(iw, hd_h)
	seal.position = Vector2(0, 0)
	var ts := tt.get_minimum_size()
	tt.position = Vector2(30 + 16, (hd_h - ts.y) * 0.5)
	tt.size = ts
	rule.position = Vector2(tt.position.x + ts.x + 16, (hd_h - 11) * 0.5)
	rule.size = Vector2(iw - rule.position.x - 16, 11)
	x.position = Vector2(1000 - 24 - 34, 22)
	view.position = Vector2(pad.x, pad.y + hd_h + 18)
	view.size = Vector2(iw + 10, card.size.y - view.position.y - ft_h - pad.w)
	ft.position = Vector2(pad.x, card.size.y - pad.w - ft_h + 16)
	ft.size = Vector2(iw, ft_h - 16)
	ft_line.size = Vector2(iw, 1)
	back.position = Vector2(iw - back.size.x, 12)
	hint.position = Vector2(0, 12)
	hint.size = Vector2(iw - back.size.x - 20, back.size.y)
	_place(sh)
	_settle(sh)
	var modal := {}
	var done := func():
		if not modal.has("node"):
			return
		ui.pop_modal(modal)
		# Break modal -> update -> done -> modal, including the pending Wait.
		modal.clear()
		_sfx("ui_close", 0.6)
		_close_shell(sh)
		w.done.emit(null)
	modal["node"] = sh.m
	modal["device"] = func():
		if kind == "controls":
			view.render()
		paint_hint.call()
	modal["update"] = func(_rdt):
		var cap: bool = view.get("capturing") != null if kind == "settings" else false
		if view.has_method("keys"):
			view.keys()
		if not cap and (ui.input.cancel() or (kind == "controls" and ui.input.code_pressed("F1"))):
			done.call()
		ui.input.eat()
	modal["relabel"] = func():
		view.render()
		paint_hint.call()
	back.hovered.connect(func(): back.set_sel(true))
	back.mouse_exited.connect(func(): back.set_sel(false))
	back.picked.connect(func(): done.call())
	x.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			done.call())
	ui.push_modal(modal)
	_sfx("ui_open", 0.6)
	await w.done


## the close cross at the sheet's corner: a round of paper, like the book's
func _cross(parent: Control) -> Control:
	var x := Control.new()
	x.mouse_filter = Control.MOUSE_FILTER_STOP
	x.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	x.size = Vector2(34, 34)
	parent.add_child(x)
	MvBox.make(x, "coin", Rect2(1, 1, 32, 32), {"out_a_c": T.a(T.INK2, 0.9)})
	var pen := U.drawer(x, Rect2(0, 0, 34, 34), func(ci):
		var hov: bool = ci.get_meta("hov", false)
		var mid := Vector2(17, 17)
		if hov:
			D_.dab(ci, mid, 32, T.a(Color("#e6b45c"), 0.55), 1)
		for dy in [-5.5, 5.5]:
			var r := Vector2(5.5, dy)
			D_.pen(ci, mid - r, mid + r, 2.1, T.WINE if hov else T.INK, 3.0))
	x.mouse_entered.connect(func(): pen.set_meta("hov", true); pen.queue_redraw())
	x.mouse_exited.connect(func(): pen.set_meta("hov", false); pen.queue_redraw())
	return x


# ---------------------------------------------------------------------------------------------------------------
# the confirm slip

## A small parchment card under an optional wax seal. Awaitable: true / false. The safe answer is preselected.
func confirm_box(o: Dictionary = {}) -> bool:
	var w := Wait.new()
	var sh := _shell(520.0)
	var card: Control = sh.card
	var iw := 520.0 - 96.0
	var y := 42.0
	if str(o.get("seal", "")) != "":
		var s := U.seal(card, str(o.seal), 36)
		s.position = Vector2(260 - 18, -17)
	var tt := U.label(card, str(o.get("title", "")), "display", 22, T.INK, 700, 0.14, false, 1.3)
	tt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	U.wrap(tt, TextServer.AUTOWRAP_WORD_SMART)
	tt.position = Vector2(48, y)
	tt.size = Vector2(iw, 10)
	tt.size.y = tt.get_minimum_size().y
	y += tt.size.y + 14.0
	var tx := U.label(card, str(o.get("text", "")), "body", 15.5, T.INK2, 400, 0.04, false, 1.8)
	tx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	U.wrap(tx, TextServer.AUTOWRAP_WORD_SMART)
	tx.position = Vector2(48, y)
	tx.size = Vector2(iw, 10)
	tx.size.y = tx.get_minimum_size().y
	y += tx.size.y + 24.0
	var by := U.button(card, str(o.get("yes", G.t("ui.common.yes"))), "", false, true)
	var bn := U.button(card, str(o.get("no", G.t("ui.common.no"))))
	var bw := by.size.x + 24.0 + bn.size.x
	by.position = Vector2((520 - bw) * 0.5, y)
	bn.position = Vector2(by.position.x + by.size.x + 24.0, y)
	y += maxf(by.size.y, bn.size.y) + 30.0
	card.size = Vector2(520, y)
	_place(sh)
	_settle(sh)
	var btns := [by, bn]
	var st := {"i": 1}
	var mark := func():
		for j in 2:
			btns[j].set_sel(j == st.i)
	mark.call()
	var modal := {}
	var finish := func(v: bool):
		if not modal.has("node"):
			return
		ui.pop_modal(modal)
		modal.clear()  # update captures finish, which holds the modal
		_sfx("ui_select" if v else "ui_close", 0.6)
		_close_shell(sh)
		ui.input.eat()
		w.done.emit(v)
	for j in 2:
		var jj := j
		btns[j].hovered.connect(func():
			if st.i != jj:
				st.i = jj
				mark.call()
				_sfx("ui_move", 0.4))
		btns[j].picked.connect(func(): finish.call(jj == 0))
	modal["node"] = sh.m
	modal["update"] = func(_rdt):
		var inp = ui.input
		if inp.L or inp.U:
			st.i = 0
			mark.call()
			_sfx("ui_move", 0.4)
		if inp.R or inp.D:
			st.i = 1
			mark.call()
			_sfx("ui_move", 0.4)
		if inp.confirm():
			finish.call(st.i == 0)
		elif inp.cancel():
			finish.call(false)
		inp.eat()
	ui.push_modal(modal)
	_sfx("ui_open", 0.5)
	var r = await w.done
	return bool(r)


func _sfx(name: String, vol := 1.0) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name, {"vol": vol})


# ---------------------------------------------------------------------------------------------------------------
# gallery

func gallery(scene: String) -> bool:
	match scene:
		"controls":
			open_sheet("controls")
		"sheet-settings":
			open_sheet("settings")
		"confirm":
			confirm_box({"title": G.t("ui.title.overwriteTitle"), "text": G.t("ui.title.overwriteText"),
				"yes": G.t("ui.title.overwriteYes"), "no": G.t("ui.title.overwriteNo"), "seal": G.t("ui.seal.title")})
		"rebind":
			open_sheet("settings")
			_gallery_rebind()
		_:
			return false
	return true


## The swap question: choose 跳 (Space), then press E (互动's key).
func _gallery_rebind() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var v = null
	for x in _views:
		if is_instance_valid(x) and x is SettingsView:
			v = x
	if v == null:
		return
	var i: int = v.index_of("jump")
	v.set_sel(i, true)
	v._start_capture(v.defs[i])
	await get_tree().create_timer(0.35).timeout
	v._take("KeyE")
