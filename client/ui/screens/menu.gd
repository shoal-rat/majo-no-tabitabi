extends Control
## The pause grimoire (web `src/ui/menu.js`): a night-blue cover (tabs, footer) holding a parchment page with a wine
## ribbon bookmark. Tabs: map · journal (quests / lore / 元素笔记 notes / 旅途见闻 wilds) · spells · items · wardrobe ·
## settings (the panels screen's settings list, embedded). Footer: key hints, 回到旅途, 记下并回到标题.
## Opening it pauses the world (ui.enter_menu_mode) and pushes a modal; closing pops it and gives the world back.
## Keys as the web: Q / E or a click switch tabs, M / J / B open their tab (the open tab's key closes), Tab moves to
## the footer, Esc / Backspace / P close, the page reads ↑ ↓ ← → Enter itself. Each page lives in ui/screens/menu/.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const K = preload("res://ui/screens/menu/kit.gd")
const PAGES := {
	"map": preload("res://ui/screens/menu/map.gd"),
	"journal": preload("res://ui/screens/menu/journal.gd"),
	"spells": preload("res://ui/screens/menu/spells.gd"),
	"items": preload("res://ui/screens/menu/items.gd"),
	"wardrobe": preload("res://ui/screens/menu/wardrobe.gd"),
}

const TABS: Array[String] = ["map", "journal", "spells", "items", "wardrobe", "settings"]
const DIGITS := ["Digit1", "Digit2", "Digit3", "Digit4", "Digit5", "Digit6"]
const NUMS := ["Numpad1", "Numpad2", "Numpad3", "Numpad4", "Numpad5", "Numpad6"]
const SHEET := Vector2(1180, 660)
## sheet padding 22u 34u 20u; the body sits under the tabs (43u) and the sub line (8 + 12 + 10u); the foot is 35u + 12u
const BODY := Rect2(34, 95, 1112, 498)
const PANE := Rect2(28, 22, 1056, 460)   # .mn-pane inset 22u 28u 16u

const BACKDROP_SHADER := """
shader_type canvas_item;
void fragment() {
	// radial-gradient(ellipse at 50% 45%, rgba(10,14,32,.42), rgba(4,6,16,.8)) — farthest-corner ellipse
	float t = clamp(length(vec2((UV.x - 0.5) / 0.7071, (UV.y - 0.45) / 0.7778)), 0.0, 1.0);
	vec4 c = mix(vec4(10.0, 14.0, 32.0, 0.42 * 255.0), vec4(4.0, 6.0, 16.0, 0.8 * 255.0), t) / 255.0;
	COLOR = vec4(c.rgb, c.a * COLOR.a);
}
"""

var ui
var is_open := false
var cur := "map"
var tab: String:
	get: return cur
var focus_foot := false
var foot_sel := 0
var quitting := false
var modal := {}

var _built := false
var backdrop: ColorRect
var sheet: Control
var tabs_box: HBoxContainer
var tab_nodes := {}
var kq: Control
var ke: Control
var info_place: Label
var info_time: Label
var sub_lb: Label
var help_key: Control
var body: Control
var pane_box: Control
var panes := {}           # id -> page Control (settings: a host Control)
var foot_hint: HFlowContainer
var _long := false          # the page open now is longer than its paper (its hint)
var btn_resume
var btn_quit
var _settings_view: Control

var _k := 0.0             # open animation 0..1
var _want := 0.0
var _pane_t := 1.0        # page fade-in (mn-in .25s)


func setup(u) -> void:
	ui = u
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modal = {"node": self, "update": _modal_update, "relabel": _relabel}
	resized.connect(_layout)


# ---------------------------------------------------------------------------------------------------------------
# build (lazily, on first open)

class Tab extends Control:
	signal picked
	var id := ""
	var ic: Control
	var lab: Label
	var index: Label
	var on := false
	var hover := false
	var _k := 0.0
	var paper: Control

	func _init(tab_id: String) -> void:
		id = tab_id
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		paper = MvBox.new("tab")
		paper.modulate.a = 0.0
		add_child(paper)
		ic = U.icon(self, tab_id, 18.0, T.STAR)
		lab = U.label(self, "", "display", 17.0, T.STAR, 600, 0.06, false, 1.0)
		index = U.label(self, str(TABS.find(id) + 1), "body", 11.0, T.BRASS2, 600)
		index.position = Vector2(8, 2)
		mouse_entered.connect(func(): hover = true; _paint())
		mouse_exited.connect(func(): hover = false; _paint())
		gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				accept_event()
				picked.emit())

	func set_text(s: String) -> void:
		lab.text = s
		var ls := lab.get_minimum_size()
		var w := maxf(111.0, 62.0 + ls.x)
		custom_minimum_size = Vector2(w, 48)
		size = custom_minimum_size
		paper.position = Vector2(1, 1)
		paper.size = Vector2(w - 2, 46)
		paper.pivot_offset = paper.size * Vector2(0.5, 1.0)
		var start := roundf((w - ls.x - 26) * 0.5 + 2.0)
		ic.position = Vector2(start, 15)
		lab.position = Vector2(start + 26, roundf((48 - ls.y) * 0.5))
		lab.size = ls
		_paint()

	func set_on(v: bool) -> void:
		if on != v:
			on = v
			_paint()

	func _paint() -> void:
		var col := T.INK if on else (T.STAR if hover else Color("#eef0fa"))
		lab.add_theme_color_override("font_color", col)
		index.add_theme_color_override("font_color", T.a(col, 0.7))
		ic.set_color(T.WINE if on else T.BRASS2)
		queue_redraw()

	func step(rdt: float) -> bool:
		var want := 1.0 if on else 0.0
		if _k == want:
			return false
		_k = move_toward(_k, want, rdt / 0.16)
		paper.modulate.a = _k
		paper.scale.y = 0.8 + 0.2 * _k
		queue_redraw()
		return true

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if on:
			D_.pen(self, Vector2(w * 0.5 - 32 * _k, h - 9), Vector2(w * 0.5 + 32 * _k, h - 8.4), 1.6, T.WINE, 14.0, 0.7)
		elif hover:
			D_.swash(self, Rect2(4, 5, w - 8, h - 10), T.a(T.BRASS2, 0.24), 1)


func _build() -> void:
	_built = true
	U.backdrop_blur(self)   # .modal.on backdrop-filter: blur(3px); fades with this root's modulate
	backdrop = ColorRect.new()
	backdrop.color = Color.WHITE
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BACKDROP_SHADER
	sm.shader = sh
	backdrop.material = sm
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			close())
	add_child(backdrop)
	K.full(backdrop)

	# the cover: a night sky in watercolour, ruled round with a pale pen
	sheet = MvBox.new("cover")
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.size = SHEET
	sheet.pivot_offset = SHEET * 0.5
	add_child(sheet)
	U.drawer(sheet, Rect2(Vector2.ZERO, SHEET), func(ci):
		D_.pen_frame(ci, Rect2(11, 11, SHEET.x - 22, SHEET.y - 22), T.a(T.BRASS2, 0.55), 1.1, 6.0, 4.0))

	# top row: [seal + place / time] [Q tabs E] [ ]
	var seal := U.seal(sheet, G.t("ui.seal.paused"), 32.0)
	seal.lab.add_theme_font_size_override("font_size", 15)
	seal.position = Vector2(40, 26 + (39 - 32) * 0.5)
	seal.name = "seal"
	info_place = U.label(sheet, "", "display", 15.0, T.STAR, 600, 0.1, false, 1.4)
	info_place.position = Vector2(84, 26)
	info_place.size = Vector2(166, 21)
	info_place.clip_text = true
	info_time = U.label(sheet, "", "body", 12.0, Color(1, 247 / 255.0, 232 / 255.0, 0.6), 400, 0.06, false, 1.5)
	info_time.position = Vector2(84, 47)
	info_time.size = Vector2(166, 18)
	_header_action(true)
	_header_action(false)
	tabs_box = K.hbox(sheet, 5)
	tabs_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kq = _cap_btn("Q", -1)
	for id in TABS:
		var tb := Tab.new(id)
		tabs_box.add_child(tb)
		tb.picked.connect(func(): if id != cur: select(id))
		tb.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				tb.accept_event()
				step(-1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
		tab_nodes[id] = tb
	ke = _cap_btn("E", 1)
	if ui.touch != null:
		kq.hide()
		ke.hide()

	sub_lb = U.label(sheet, "", "display", 13.0, T.BRASS2, 600, 0.24, false, 1.0)
	sub_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lb.position = Vector2(34, 74)
	sub_lb.size = Vector2(1112, 12)

	# the page
	body = MvBox.new("paper_flat", {"inner": 40.0, "sh_off": Vector2(0, 6), "sh_blur": 18.0, "sh_c": Color(18 / 255.0, 12 / 255.0, 26 / 255.0, 0.42), "sh2_c": Color(0, 0, 0, 0)})
	body.position = BODY.position
	body.size = BODY.size
	sheet.add_child(body)
	U.drawer(body, Rect2(Vector2.ZERO, BODY.size), func(ci):
		D_.pen_frame(ci, Rect2(9, 9, BODY.size.x - 18, BODY.size.y - 18), T.a(T.INK2, 0.5), 1.05, 6.0, 3.6))
	pane_box = Control.new()
	pane_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane_box.position = PANE.position
	pane_box.size = PANE.size
	body.add_child(pane_box)
	for id in TABS:
		var p: Control
		if PAGES.has(id):
			p = PAGES[id].new()
		else:
			p = Control.new()     # settings: the panels screen fills it
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.name = id
		p.visible = false
		pane_box.add_child(p)
		p.position = Vector2.ZERO
		p.size = PANE.size
		if p.has_method("setup"):
			p.setup(ui, self)
		panes[id] = p
	# a wine ribbon bookmark hanging over the page's top edge (right 64u, top -14u, 18 × 36u)
	U.drawer(body, Rect2(BODY.size.x - 64 - 18, -14, 18, 36), func(ci): _draw_ribbon(ci))

	# foot: hints, then the two buttons
	foot_hint = HFlowContainer.new()
	foot_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot_hint.add_theme_constant_override("h_separation", 12)
	foot_hint.add_theme_constant_override("v_separation", 4)
	sheet.add_child(foot_hint)
	btn_resume = U.button(sheet, G.t("ui.menu.resume"), "resume", true, false, 14.5)
	btn_quit = U.button(sheet, G.t("ui.menu.quit"), "quit", true, true, 14.5)
	btn_resume.ic.set_color(T.BRASS2)
	btn_quit.ic.set_color(Color("#e9a0a8"))
	btn_resume.picked.connect(func(): close())
	btn_quit.picked.connect(func(): _quit())
	btn_resume.hovered.connect(func(): if focus_foot: foot_sel = 0; _mark_foot())
	btn_quit.hovered.connect(func(): if focus_foot: foot_sel = 1; _mark_foot())
	_relabel_static()
	_layout()


func _header_action(help: bool) -> void:
	var at := Vector2(1040 if help else 1096, 19)
	MvBox.make(sheet, "coin", Rect2(at + Vector2(7, 7), Vector2(38, 38)), {"out_a_c": T.a(T.INK2, 0.9)})
	var btn := U.drawer(sheet, Rect2(at, Vector2(52, 52)), func(ci):
		var mid := Vector2(26, 26)
		var over: bool = ci.get_meta("hover", false)
		if over:
			D_.dab(ci, mid, 38, T.a(Color("#e6b45c"), 0.55), 1)
		if help:
			return
		for dy in [-6.5, 6.5]:
			var r := Vector2(6.5, dy)
			D_.pen(ci, mid - r, mid + r, 2.4, T.WINE if over else T.INK, 3.0))
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.tooltip_text = G.t("ui.title.controls" if help else "ui.menu.resume")
	if help:
		var mark := U.label(btn, "?", "display", 22, T.INK, 700)
		mark.position = ((btn.size - mark.get_minimum_size()) * 0.5).round()
		help_key = U.keycap(btn, "F1", true)
		help_key.position = Vector2(32, 31)
	btn.mouse_entered.connect(func(): btn.set_meta("hover", true); btn.queue_redraw())
	btn.mouse_exited.connect(func(): btn.set_meta("hover", false); btn.queue_redraw())
	btn.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			btn.accept_event()
			if help:
				ui.open_sheet("controls")
			else:
				close())


func _device_caps() -> void:
	var pad: bool = ui.input.using_pad
	help_key.visible = ui.touch == null
	help_key.set_text("LS" if pad else "F1")
	kq.get_child(0).set_text("LB" if pad else "Q")
	ke.get_child(0).set_text("RB" if pad else "E")
	for id in TABS:
		tab_nodes[id].index.visible = not pad and ui.touch == null


func input_changed() -> void:
	if not _built:
		return
	_device_caps()
	if is_open:
		if panes[cur].has_method("input_changed"):
			panes[cur].input_changed()
		_paint_hints()


func _cap_btn(text: String, d: int) -> Control:
	var wrap := MarginContainer.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	wrap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	wrap.add_theme_constant_override("margin_left", 8)
	wrap.add_theme_constant_override("margin_right", 8)
	tabs_box.add_child(wrap)
	var k := U.keycap(wrap, text, true, false)
	k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrap.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			step(d))
	return wrap


func _draw_ribbon(ci: Control) -> void:
	# linear-gradient(90deg, #6a2231, wine2 48%, #74283a); clip-path: polygon(0 0, 100% 0, 100% 100%, 50% 78%, 0 100%)
	var w := ci.size.x
	var h := ci.size.y
	var c0 := Color("#6a2231")
	var c1 := T.WINE2
	var c2 := Color("#74283a")
	var xm := w * 0.48
	var ym := h * 0.78
	# left half: (0,0) (xm,0) (xm, y at xm on the notch edge) (0,h)
	var y_xm := h + (ym - h) * (xm / (w * 0.5))
	ci.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(xm, 0), Vector2(xm, y_xm), Vector2(0, h)]),
		PackedColorArray([c0, c1, c1, c0]))
	var y_r := ym + (h - ym) * ((xm - w * 0.5) / (w * 0.5))
	ci.draw_polygon(PackedVector2Array([Vector2(xm, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.5, ym), Vector2(xm, y_r)]),
		PackedColorArray([c1, c2, c2, c1.lerp(c2, 0.04), c1]))


func _layout() -> void:
	if not _built:
		return
	var e := 1.0 - pow(1.0 - _k, 3.0)
	sheet.position = ((size - SHEET) * 0.5).round() + Vector2(0, 8.0 * (1.0 - e))
	sheet.scale = Vector2.ONE * (0.985 + 0.015 * e)
	# Leave the region seal and close control outside the tab strip.
	var ts := tabs_box.get_combined_minimum_size()
	var x0 := 40.0 + 210.0 + 8.0
	var x1 := 1036.0
	tabs_box.size = ts
	tabs_box.position = Vector2(round(x0 + (x1 - x0 - ts.x) * 0.5), 18 + (48 - ts.y) * 0.5)
	# foot: margin-top 12u, padding 0 4u, gap 10u; buttons at the right
	var fy: float = SHEET.y - 20.0 - btn_resume.size.y
	btn_quit.position = Vector2(34 + 1112 - 4 - btn_quit.size.x, fy)
	btn_resume.position = Vector2(btn_quit.position.x - 10 - btn_resume.size.x, fy)
	var hw: float = btn_resume.position.x - 10 - 38
	foot_hint.position = Vector2(38, fy)
	foot_hint.size = Vector2(hw, btn_resume.size.y)
	var hm := foot_hint.get_combined_minimum_size()
	foot_hint.position.y = fy + (btn_resume.size.y - hm.y) * 0.5


# ---------------------------------------------------------------------------------------------------------------
# open / close / tabs

## The scroll on a tab: "" (the last one, map at first) | map | journal | notes | wilds | spells | items | wardrobe | settings.
func open(t: String = "") -> void:
	if quitting:
		return
	if not _built:
		_build()
	var page := t
	var jmode := ""
	if t == "notes" or t == "wilds":
		page = "journal"
		jmode = t
	if page != "" and not TABS.has(page):
		page = ""
	if jmode != "":
		panes.journal.mode = jmode
	elif t == "journal":
		panes.journal.mode = "quests"
		panes.journal.filter = "all"
	if is_open:
		select(page if page != "" else cur)
		return
	is_open = true
	ui.enter_menu_mode()
	if ui.has_method("prompt"):
		ui.prompt("")
	ui.push_modal(modal)
	_paint_info()
	select(page if page != "" else cur, true)
	visible = true
	_want = 1.0
	K.sfx("ui_open", 0.7)


func close(_gesture := true) -> void:
	if not is_open:
		return
	is_open = false
	ui.pop_modal(modal)
	_want = 0.0
	# An app pause followed by Back may close us before the first fade frame.
	if _k <= 0.0:
		hide()
	K.sfx("ui_close", 0.6)
	ui.leave_menu_mode()
	PAGES.map.MapBake.trim()          # the painted map's finer tiles go; level 0 stays


func select(id: String, quiet := false) -> void:
	if not panes.has(id):
		return
	if id != cur and not quiet:
		K.sfx("ui_page", 0.7)
	cur = id
	for k in TABS:
		tab_nodes[k].set_on(k == id)
		panes[k].visible = k == id
	sub_lb.text = G.t("ui.menu.sub." + id)
	focus_foot = false
	_mark_foot()
	var p: Control = panes[id]
	if id == "settings":
		_embed_settings()
	elif p.has_method("show_page"):
		p.show_page()
	_pane_t = 0.0
	_paint_hints()
	G.emit("ui:page", {"id": id})


## Resolve gestures at the actual canvas transform, including wide windows
## and the sheet's opening animation. Only the tab strip owns page swipes.
func trackpad_input(e: InputEventGesture, pad, now: int) -> bool:
	if not is_open or not _built:
		return false
	var panels = ui.scr("panels")
	if panels and panels.settings_capturing:
		pad.block(now)
		return true
	var local := tabs_box.get_global_transform_with_canvas().affine_inverse() * e.position
	if Rect2(Vector2.ZERO, tabs_box.size).has_point(local):
		if e is InputEventPanGesture:
			var direction: int = pad.swipe(e.delta * pad.POINTS, "tabs", now)
			if direction:
				step(direction)
		else:
			pad.block(now)
		return true
	if cur == "map" and panes.map.trackpad_input(e, pad.POINTS):
		pad.block(now)
		return true
	return false


func step(d: int) -> void:
	select(TABS[(TABS.find(cur) + d + TABS.size()) % TABS.size()])


func _embed_settings() -> void:
	var host: Control = panes.settings
	var p = ui.scr("panels")
	if p and p.has_method("embed_settings"):
		_settings_view = p.embed_settings(host)
	# missing → the page stays empty


func _mark_foot() -> void:
	if btn_resume == null:
		return
	btn_resume.set_sel(focus_foot and foot_sel == 0)
	btn_quit.set_sel(focus_foot and foot_sel == 1)


func _paint_info() -> void:
	var region := _region()
	info_place.text = G.t("world.place." + region) if region != "" and G.has_text("world.place." + region) else G.t("world.name")
	var pt: float = ui.model.num(ui.model.state().get("playTime", 0.0), 0.0)
	info_time.text = G.t("ui.menu.played", {"time": U.fmt_time(pt)})


func _region() -> String:
	if ui.model.sample.has("region"):
		return str(ui.model.sample.region)
	var r = ui.model.prop(G.sys("world"), ["region"], "")
	return str(r) if r != null else ""


func refresh_hints() -> void:
	if is_open:
		_paint_hints()


func _paint_hints() -> void:
	for c in foot_hint.get_children():
		foot_hint.remove_child(c)
		c.queue_free()
	if ui.touch != null:
		return
	if ui.input.using_pad:
		_hint("ui.menu.hintTabs", {"prev": "LB", "next": "RB"})
	else:
		_hint("ui.menu.hintTabs", {"prev": "Q", "next": "E"})
	var p: Control = panes[cur]
	if p.has_method("hints"):
		for h in p.hints():
			_hint(h[0], h[1])
	if cur == "settings":
		_hint("ui.menu.hintMove", {"up": "↑", "down": "↓"})
		_hint("ui.menu.hintAdjust", {"left": "←", "right": "→"})
		_hint("client.ui.sections", {"prev": "LT" if ui.input.using_pad else "PgUp", "next": "RT" if ui.input.using_pad else "PgDn"})
	if _long:
		_hint("client.ui.leaf", {"prev": "LT" if ui.input.using_pad else "PgUp", "next": "RT" if ui.input.using_pad else "PgDn"})
	_hint("ui.menu.hintFoot", {"key": ui.input.code_label("Tab")})
	_hint("ui.menu.hintClose", {"key": ui.input.code_label("Escape")})
	_layout()


func _hint(key: String, caps: Dictionary) -> void:
	var h := U.hint_line(null, key, caps, 13.0, Color("#e0e5ef"), false, true, 0.06)
	foot_hint.add_child(h)


func _relabel_static() -> void:
	_device_caps()
	for id in TABS:
		tab_nodes[id].set_text(G.t("ui.menu.tabs." + id))
	btn_resume.set_text(G.t("ui.menu.resume"))
	btn_quit.set_text(G.t("ui.menu.quit"))


func _relabel() -> void:
	if not _built:
		return
	_relabel_static()
	if is_open:
		_paint_info()
		select(cur, true)
	else:
		for k in TABS:
			if panes[k].has_method("render"):
				panes[k].render()


func relabel() -> void:
	if not is_open:
		_relabel()


## repaint the open page (web refresh)
func refresh() -> void:
	if is_open:
		select(cur, true)


## Paint a little of the map in the background while playing (web map.js idlePaint; ui calls it when no modal is up).
func idle_paint(ms: float) -> void:
	PAGES.map.idle_paint(ms)


# ---------------------------------------------------------------------------------------------------------------
# frame

func _process(rdt: float) -> void:
	if not _built:
		return
	if _k != _want:
		# the modal fades over .24s, the sheet settles over .3s
		_k = move_toward(_k, _want, rdt / (0.3 if _want > 0.0 else 0.24))
		modulate.a = clampf(_k / 0.8, 0.0, 1.0)
		_layout()
		if _k <= 0.0:
			visible = false
	if _pane_t < 1.0:
		_pane_t = minf(1.0, _pane_t + rdt / 0.25)
		var p: Control = panes[cur]
		var e := 1.0 - pow(1.0 - _pane_t, 2.0)
		p.modulate.a = e
		p.position.y = 6.0 * (1.0 - e)
	if visible:
		for id in tab_nodes:
			tab_nodes[id].step(rdt)
		if (K.long_page(_detail()) != null) != _long:
			_long = not _long
			refresh_hints()


## The right-hand column of a page that has one (kit.split), else null.
func _detail() -> Control:
	return panes[cur].sp.det if "sp" in panes[cur] else null


func _modal_update(rdt: float) -> void:
	var inp = ui.input
	if cur == "map":
		panes.map.update(rdt)
	# Opening edges are consumed in _hotkeys. The next frame is already a fresh input.
	var p = ui.scr("panels")
	# a key being chosen in the settings takes every key (M / J / B / Q / E / Tab / Esc included)
	if cur == "settings" and not focus_foot and p and p.get("settings_capturing"):
		p.settings_input()
		inp.eat()
		return
	var hk := ""
	if inp.action_pressed("map"):
		hk = "map"
	elif inp.action_pressed("journal"):
		hk = "journal"
	elif inp.action_pressed("spellbook"):
		hk = "spells"
	if hk != "":
		if hk == cur:
			close()
		else:
			select(hk)
		inp.eat()
		return
	if inp.cancel() or inp.action_pressed("pause"):
		close()
		inp.eat()
		return
	if inp.code_pressed("F1"):
		inp.eat()
		ui.open_sheet("controls")
		return
	for i in TABS.size():
		if inp.code_pressed(DIGITS[i]) or inp.code_pressed(NUMS[i]):
			if TABS[i] != cur:
				select(TABS[i])
			inp.eat()
			return
	if inp.code_pressed("KeyQ"):
		step(-1)
	elif inp.code_pressed("KeyE"):
		step(1)
	elif inp.code_pressed("Tab"):
		focus_foot = not focus_foot
		foot_sel = 0
		_mark_foot()
		K.sfx("ui_move", 0.45)
	elif focus_foot:
		if inp.L or inp.U:
			foot_sel = 0
			_mark_foot()
		if inp.R or inp.D:
			foot_sel = 1
			_mark_foot()
		if inp.confirm(false):
			if foot_sel == 0:
				close()
			else:
				_quit()
	elif cur == "settings":
		if p and p.has_method("settings_input"):
			p.settings_input()
	elif not K.turn(_detail(), inp) and panes[cur].has_method("keys"):
		panes[cur].keys(inp)
	inp.eat()


func _quit() -> void:
	if quitting:
		return
	var ok := true
	var p = ui.scr("panels")
	if p and p.has_method("confirm_box"):
		ok = await ui.confirm({"title": G.t("ui.menu.quitTitle"), "text": G.t("ui.menu.quitText"), "yes": G.t("ui.menu.quitYes"),
			"no": G.t("ui.menu.quitNo"), "seal": G.t("ui.seal.paused")})
	if not ok:
		return
	quitting = true
	var sv = G.sys("save")
	if sv and sv.has_method("write"):
		sv.write()
	if sv and sv.has_method("clear_resume"):
		sv.clear_resume()   # back to the title on purpose: the restart must not resume
	await ui.fade(1.0, 0.7, Color("#07060e"))
	G.emit("ui:quit", null)
	if G.has_method("restart"):
		G.restart()
	else:
		get_tree().reload_current_scene()


# ---------------------------------------------------------------------------------------------------------------
# gallery: believable sample state, then the scroll on the scene's page

func gallery(scene: String) -> bool:
	if not ["menu", "map", "map-region", "map-town", "map-late", "journal", "notes", "wilds", "spells", "items", "wardrobe", "settings"].has(scene):
		return false
	_stage_sample()
	var map_view: Array = {"map": [0.0, 0.0, 1.0], "map-region": [-1640.0, -330.0, 2.8], "map-town": [-2150.0, -560.0, 7.5]}.get(scene, [])
	var late := scene == "map-late"
	if scene.begins_with("map-"):
		scene = "map"
	open("" if scene == "menu" else scene)
	if scene == "map" or scene == "menu":
		if late:
			panes.map.walk(LATE_WAYS)
		PAGES.map.idle_paint(20000.0)   # the shot shows the finished painting
		panes.map.show_page()
		if map_view.size() == 3:        # the island, a region, a town
			PAGES.map.view.cx = map_view[0]
			PAGES.map.view.cz = map_view[1]
			PAGES.map.view.zoom = map_view[2]
			panes.map._dirty = true
	if scene == "menu":
		# the footer focused (Tab), its first button marked
		focus_foot = true
		foot_sel = 1
		_mark_foot()
	_k = 1.0
	_want = 1.0
	modulate.a = 1.0
	_layout()
	return true


## Where she has been late in a journey: the north road out to the city and the south road home. The far corners stay white.
const LATE_WAYS := [[[2200, 40], [2040, 330], [1720, 700], [1412, 528], [949, 416], [820, 860], [420, 800], [160, 402], [-186, 408], [-330, 90],
	[-810, -160], [-994, -560], [-1249, -694], [-1470, -1060]], [[1850, 60], [1702, -232], [1650, -900]], [[1429, 104], [814, 196], [420, -150], [-302, -358]],
	[[694, -544], [342, -1160], [-100, -1170], [-640, -880], [-994, -560]], [[-1249, -694], [-1700, -560], [-2150, -500], [-2040, -30], [-1890, 350], [-1193, 270], [-810, -160]]]


func _stage_sample() -> void:
	var s: Dictionary = ui.model.sample
	var st: Dictionary = s.get("state", {}).duplicate(true)
	st["playTime"] = 3.0 * 3600.0 + 42.0 * 60.0
	st["stamps"] = {"hometown": 1, "forest": 1, "wilds": 1}
	st["flags"] = {"majo_named": true}
	st["outfit"] = "elaina"
	st["inventory"] = {"stardust": 128, "dango": 3, "moontear": 2, "apple": 4, "berry": 7, "sun_tea": 1, "glowshroom": 5, "kite": 1}
	st["discovered"] = {"trial": true, "farewell": true, "eastmoor": true, "highpass": true, "bellcrown": true, "practice": true}
	st["elementNotes"] = {"steam": 4, "conduct": 2, "freeze": 1, "melt": 3, "fan": 6, "firewhirl": 1, "mud": 2}
	st["abilities"] = {"broom": true, "guard": true, "wings": true}
	st["spells"] = {"fire": 2, "water": 1, "wind": 2, "ice": 1, "thunder": 1, "earth": 1}
	s["state"] = st
	s["inventory"] = st.inventory
	s["abilities"] = st.abilities
	# the spells system's list() (web spells.js entry(): names from spells.book.<id>.*, costs from the book)
	var book: Dictionary = G.data("spells.book", {}).get("BOOK", {})
	var sl := []
	for id in ["fire", "water", "ice", "wind", "thunder", "earth", "sun", "moon"]:
		var d: Dictionary = book.get(id, {})
		var sm: Dictionary = d.get("small", {})
		var bg: Dictionary = d.get("big", {})
		sl.append({"id": id, "level": int(st.spells.get(id, 0)), "name": G.t("spells.book." + id + ".name"),
			"desc": G.t("spells.book." + id + ".desc"), "small": G.t("spells.book." + id + ".small"),
			"big": G.t("spells.book." + id + ".big") if not bg.is_empty() else "",
			"cost": {"small": sm.get("cost", 0), "big": bg.get("cost", 0)}})
	s["spells"] = sl
	s["selected"] = "wind"
	s["region"] = "wilds"
	s["player"] = {"pos": Vector3(420, 0, -150), "yaw": 2.2}
	# the journal as the quest system would list it (web G.quests.journal): ep1 done, ep2 under way
	var ap := []
	for k in ["book", "refusal", "request", "invitation", "chores", "honest", "invest", "promise"]:
		ap.append({"text": G.t("story.quests.apprentice.steps." + k), "done": true})
	var mg := []
	var steps := ["inquire", "lodge", "hat", "clue", "return"]
	for i in steps.size():
		mg.append({"text": G.t("story.quests.mages.steps." + steps[i]), "done": i < steps.size() - 1})
	s["journal"] = [
		{"id": "mages", "title": G.t("story.quests.mages.title"), "desc": G.t("story.quests.mages.desc"), "state": "active", "main": true, "objectives": mg},
		{"id": "er_hat", "title": _first_text(["gameplay.errands.title.er_hat", "gameplay.errands.name.er_hat"], "gameplay.errands.desc.er_hat"),
			"desc": G.t("gameplay.errands.desc.er_hat"), "state": "active", "main": false, "objectives": []},
		{"id": "apprentice", "title": G.t("story.quests.apprentice.title"), "desc": G.t("story.quests.apprentice.desc"), "state": "done", "main": true, "objectives": ap},
		{"id": "er_letter", "title": _first_text(["gameplay.errands.title.er_letter", "gameplay.errands.name.er_letter"], "gameplay.errands.desc.er_letter"),
			"desc": G.t("gameplay.errands.desc.er_letter"), "state": "done", "main": false, "objectives": []},
	]
	var lore := []
	for id in ["majo_named", "journey_eclipse_peak"]:
		if G.has_text("story.notes." + id + ".title"):
			lore.append({"id": id, "title": G.t("story.notes." + id + ".title"), "text": G.t("story.notes." + id + ".text")})
	for i in [1, 2, 3]:
		var id := "ema_%02d" % i
		if G.has_text("gameplay.lore." + id + ".title"):
			lore.append({"id": id, "title": G.t("gameplay.lore." + id + ".title"), "text": G.t("gameplay.lore." + id + ".text")})
	s["lore"] = lore
	s["map_markers"] = [
		{"x": -2160.0, "z": -501.0, "kind": "quest", "icon": "quest", "label": G.t("world.place.bellcrown")},
		{"x": -1235.0, "z": -286.0, "kind": "lantern", "icon": "lantern", "color": "#94712f"},
	]
	s["wilds"] = PAGES.journal.sample_wilds()


func _first_text(keys: Array, fallback: String) -> String:
	for k in keys:
		if G.has_text(k):
			return G.t(k)
	var t := G.t(fallback)
	var cut := t.find("。")
	return t.substr(0, cut) if cut > 0 and cut < 18 else t.substr(0, 12)
