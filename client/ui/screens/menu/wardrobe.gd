extends Control
## 衣装 — the wardrobe page (web `src/ui/wardrobe.js`): Elaina's outfits as pictures pasted into the book: the painting
## (`res://assets/web/textures/ui/ui_outfit_<id>.webp`) on a wash with a white rim, held by washi tape, the name, a
## short caption, the worn one stamped 穿着 in crimson. An outfit she may not pick yet is only a pencil sketch on bare
## paper with a lock and when it opens. While the story dresses her a note says so.
## Choosing one calls the player system's set_outfit(id) (behind the paused scroll). ← → move, Enter wears.
## Sources: ui.providers.outfits → [{id, name, desc, pic, icon, unlock, unlocked?}] else data/gen/outfits.json + the
## save flags (unlock = a flag id).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const K = preload("res://ui/screens/menu/kit.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")

## the wash behind each picture: light in the middle, its colour, the colour where it dried
const WASH := {
	"apprentice": [Color("#fdf4dc"), Color("#f0dba9"), Color("#ddbb7a")],
	"elaina": [Color("#f6effa"), Color("#dccdec"), Color("#b9a2d6")],
	"swim_a": [Color("#f1fafa"), Color("#bfe2ea"), Color("#86bfd4")],
	"swim_b": [Color("#f3effb"), Color("#cdc2ea"), Color("#988bcb")],
	"voile": [Color("#faf1f6"), Color("#ecd2df"), Color("#d2a5bd")],
}
const TAPES := ["tape_blue", "tape_ochre", "tape_green", "tape_red"]

var ui
var menu
var row: Control          # the card row (manual layout)
var note: Label
var cards: Array = []
var outfits: Array = []
var sel := 0
var _many := false
var _scroll: ScrollContainer


class Card extends Control:
	signal hovered
	signal picked
	var o: Dictionary
	var lock := false
	var worn := false
	var on := false
	var hover := false
	var pic: Control
	var back: Control
	var ground: Control
	var tape: Control
	var img: TextureRect
	var ico: Control
	var lk: Control
	var nm: Label
	var rule: Control
	var desc: Label
	var stamp: Control
	var go: HBoxContainer
	var _lift := 0.0
	var _shake := -1.0
	var strip: ScrollContainer
	var _pressed := false
	var _dragging := false
	var _start := Vector2.ZERO
	var _offset := 0

	func _init(od: Dictionary, is_lock: bool, i: int) -> void:
		o = od
		lock = is_lock
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_ARROW if lock else Control.CURSOR_POINTING_HAND
		pic = Control.new()
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pic)
		pic.rotation = deg_to_rad(0.9 * sin(i * 2.3 + 1.0))
		if lock:
			back = MvBox.new("scrap", {"fill0": Color("#fdf7ea"), "fill1": Color("#f5e8cd"), "torn": Vector4(0, 0, 0, 3.0), "sh_c": Color(0.11, 0.063, 0.086, 0.24)})
			pic.add_child(back)
			ico = U.drawer(pic, Rect2(0, 0, 100, 150), _sketch)
			lk = U.icon(pic, "lock", 22.0, T.INK2)
		else:
			var w: Array = WASH.get(str(o.id), WASH.elaina)
			back = MvBox.new("cameo", {"radius": Vector4(4, 3, 4, 3), "fill0": w[0], "fill1": w[1], "fill2": w[2], "fill_mid": 0.72,
				"rad_center": Vector2(0.5, 0.42), "rad_size": Vector2(0.78, 0.66), "wash": 1.0, "wash_rim": 18.0, "out_a": Vector2(0, 6.5), "out_b": Vector2(6.5, 0.9)})
			pic.add_child(back)
			ground = U.drawer(pic, Rect2(), func(ci):
				ci.draw_texture_rect(MvArt.painting("dab0"), Rect2(Vector2.ZERO, ci.size), false, T.a(w[2].darkened(0.45), 0.42)))
			var path := "res://assets/web/textures/ui/%s.webp" % str(o.get("pic", "ui_outfit_" + str(o.id)))
			var tex = load(path) if ResourceLoader.exists(path) else null
			if tex is Texture2D:
				img = TextureRect.new()
				img.mouse_filter = Control.MOUSE_FILTER_IGNORE
				img.texture = tex
				img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				pic.add_child(img)
			else:
				ico = U.icon(pic, str(o.get("icon", "wardrobe")), 116.0, T.INK)
		tape = U.drawer(pic, Rect2(0, 0, 66, 24), func(ci): D_.paint(ci, TAPES[i % TAPES.size()], Rect2(Vector2.ZERO, ci.size), Color(1, 1, 1, 0.94), 0.06 * (1 if i % 2 else -1)))
		nm = U.label(self, U.t(str(o.name)), "display", 21.0, T.INK2 if lock else T.INK, 600, 0.16, false, 1.3)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rule = U.drawer(self, Rect2(), func(ci):
			D_.hline(ci, 0, ci.size.x, 0, 1.0, T.a(T.INK2, 0.55), 0.4))
		desc = U.label(self, U.t("ui.wardrobe.lock." + str(o.get("unlock", ""))) if lock else U.t(str(o.desc)), "body", 12.5, T.INK2, 400, 0.02, false, 1.38)
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		U.wrap(desc, TextServer.AUTOWRAP_WORD_SMART)
		desc.max_lines_visible = 3
		desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		stamp = U.drawer(self, Rect2(0, 0, 58, 30), _draw_stamp)
		stamp.pivot_offset = stamp.size * 0.5
		stamp.rotation = -0.16
		var sl := U.label(stamp, U.t("ui.wardrobe.worn"), "display", 15.0, T.WINE, 700, 0.12, false, 1.0)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		go = HBoxContainer.new()
		go.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(go)
		mouse_entered.connect(func(): hover = true; queue_redraw(); hovered.emit())
		mouse_exited.connect(func(): hover = false; queue_redraw())
		gui_input.connect(_point)
		resized.connect(_lay)

	# The touch controller sends mouse events to menu cards. A swipe must
	# never equip the outfit underneath the finger when the gesture starts.
	func _point(e: InputEvent) -> void:
		if not (e is InputEventMouse) or not strip:
			return
		var point: Vector2 = get_global_transform() * e.position
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_pressed = true
				_dragging = false
				_start = point
				_offset = strip.scroll_horizontal
			else:
				var click: bool = _pressed and not _dragging and not e.canceled and point.distance_to(_start) < 10.0
				_pressed = false
				if click and Rect2(Vector2.ZERO, size).has_point(e.position):
					picked.emit()
		elif _pressed and e is InputEventMouseMotion:
			if point.distance_to(_start) >= 10.0:
				_dragging = true
			if _dragging:
				strip.scroll_horizontal = _offset + roundi(_start.x - point.x)

	func set_state(is_sel: bool, is_worn: bool, go_key: String, go_caps: Dictionary) -> void:
		on = is_sel
		worn = is_worn
		stamp.visible = worn
		for c in go.get_children():
			go.remove_child(c)
			c.queue_free()
		if go_key != "":
			if go_caps.is_empty():
				U.label(go, U.t(go_key), "display", 12.5, T.BRASS3, 600, 0.14, false, 1.0)
			else:
				U.hint_line(go, go_key, go_caps, 12.5, T.BRASS3, true, true, 0.14)
				for l in go.get_children():
					if l is Label:
						U.style_label(l, "display", 12.5, T.BRASS3, 600, 0.14, false, 1.0)
		# .wd-go shows on the selected card (not the worn one)
		go.modulate.a = 1.0 if (on and not worn) else 0.0
		_lay()
		queue_redraw()

	func refuse() -> void:
		_shake = 0.0

	func _process(dt: float) -> void:
		var want := -3.0 if on else 0.0
		var moved := false
		if _lift != want:
			_lift = move_toward(_lift, want, dt * 3.0 / 0.22)
			moved = true
		if _shake >= 0.0:
			_shake += dt
			if _shake > 0.32:
				_shake = -1.0
			moved = true
		if moved:
			_lay()
			queue_redraw()

	func _lay() -> void:
		var w := size.x
		var sx := 0.0
		if _shake >= 0.0:
			# wd-no: 0 → -4u (25 %) → 3u (60 %) → 0
			var k := _shake / 0.32
			sx = -4.0 * (k / 0.25) if k < 0.25 else (lerpf(-4.0, 3.0, (k - 0.25) / 0.35) if k < 0.6 else lerpf(3.0, 0.0, (k - 0.6) / 0.4))
		var y0 := _lift
		# padding 12u 12u 10u: picture (flex), name (margin-top 12u), rule (7u 1u 7u), desc (3 lines), go (6u + 21u)
		var ns := nm.get_minimum_size()
		var desc_h := 57.0
		var tail := 12.0 + ns.y + 15.0 + desc_h + 27.0
		var ph := maxf(110.0, size.y - 12.0 - 10.0 - tail)
		pic.position = Vector2(20 + sx, 20 + y0)
		pic.size = Vector2(w - 40, ph - 15)
		pic.pivot_offset = pic.size * 0.5
		back.size = pic.size
		tape.position = Vector2((pic.size.x - 66.0) * 0.5, -17)
		if img:
			img.position = Vector2(0, pic.size.y * 0.055)
			img.size = Vector2(pic.size.x, pic.size.y * 0.9)
			ground.size = Vector2(pic.size.x * 0.56, 13)
			ground.position = Vector2(pic.size.x * 0.22, pic.size.y * 0.955 - 9.0)
		if ico:
			ico.position = (pic.size - ico.size) * Vector2(0.5, 0.42)
		if lk:
			lk.position = Vector2((pic.size.x - 22) * 0.5, pic.size.y * 0.93 - 22)
		var y := 12.0 + ph + y0 + 12.0
		nm.position = Vector2(sx, y)
		nm.size = Vector2(w, ns.y)
		y += ns.y + 7.0
		rule.position = Vector2(w * 0.15 + sx, y)
		rule.size = Vector2(w * 0.7, 1)
		y += 8.0
		desc.position = Vector2(12 + sx, y)
		desc.size = Vector2(w - 24, desc_h)
		y += desc_h + 6.0
		var gs := go.get_combined_minimum_size()
		go.position = Vector2((w - gs.x) * 0.5 + sx, y + (21.0 - gs.y) * 0.5)
		go.size = gs
		stamp.position = Vector2(w - 21 - stamp.size.x + sx, 30 + y0)

	func _draw() -> void:
		var r := Rect2(Vector2(2, _lift + 2), size - Vector2(4, 4))
		if on:
			draw_texture_rect(MvArt.painting("dab2"), r.grow(5.0), false, T.a(Color("#eab558"), 0.10))
			draw_rect(r, T.a(Color("#eab558"), 0.24))
			D_.pen_frame(self, r, T.a(T.INK, 0.8), 1.3, 5.0, 3.5)
		elif hover:
			draw_rect(r, T.a(Color("#eab558"), 0.12))

	## A ring of ink from a rubber stamp, not quite evenly pressed.
	func _draw_stamp(ci: Control) -> void:
		var s := ci.size
		ci.draw_texture_rect(MvArt.painting("dab1"), Rect2(-4, -5, s.x + 8, s.y + 10), false, T.a(Color("#fff8ea"), 0.8))
		D_.pen_frame(ci, Rect2(1, 1, s.x - 2, s.y - 2), T.a(T.WINE, 0.9), 2.0, 0.6, 3.4)

	## The dress she has only heard of, on its hanger, in pencil.
	func _sketch(ci: Control) -> void:
		var c := T.a(T.INK2, 0.85)
		var f := T.a(T.INK2, 0.5)
		D_.arc(ci, Vector2(50, 13), 5.5, -3.0, 1.5, 1.1, c)
		D_.stroke(ci, PackedVector2Array([Vector2(50, 18), Vector2(50, 23), Vector2(27, 34)]), 1.1, c, 0, 4)
		D_.stroke(ci, PackedVector2Array([Vector2(50, 23), Vector2(73, 34)]), 1.1, c, 0, 4)
		for m in [1.0, -1.0]:        # one side, then the other
			var at := func(x: float, y: float) -> Vector2: return Vector2(50.0 + m * x, y)
			D_.stroke(ci, PackedVector2Array([at.call(9, 27), at.call(20, 31), at.call(29, 39), at.call(35, 53), at.call(37, 66), at.call(26, 69), at.call(21, 55)]), 1.4, c, 5, 5)
			D_.stroke(ci, PackedVector2Array([at.call(21, 50), at.call(18, 64), at.call(16, 74), at.call(22, 92), at.call(31, 114), at.call(38, 134)]), 1.4, c, 5, 5)
			D_.stroke(ci, PackedVector2Array([at.call(9, 27), at.call(5, 34), at.call(0, 38)]), 1.0, c, 3, 3)
			D_.stroke(ci, PackedVector2Array([at.call(7, 78), at.call(12, 102), at.call(18, 131)]), 0.9, f, 8, 14)
			D_.stroke(ci, PackedVector2Array([at.call(39, 133), at.call(28, 139), at.call(17, 136), at.call(8, 141), at.call(0, 138)]), 1.2, c, 5, 3)
			for k in 4:              # the shade of a sleeve
				D_.pen(ci, at.call(27.0 + k * 2.2, 45.0 + k * 5.0), at.call(23.0 + k * 2.4, 52.0 + k * 4.4), 0.7, f, 3.0)
		D_.pen(ci, Vector2(33, 75), Vector2(67, 74), 1.2, c, 5.0)
		D_.pen(ci, Vector2(34, 79), Vector2(66, 78), 0.8, f, 5.0)
		for k in 6:                  # and of the skirt
			D_.pen(ci, Vector2(57 + k * 3.4, 92 + k * 6.0), Vector2(51 + k * 3.6, 104 + k * 5.4), 0.7, f, 3.0)
		D_.stroke(ci, PackedVector2Array([Vector2(12, 147), Vector2(46, 145), Vector2(90, 147)]), 0.8, f, 16, 16)


func setup(u, m) -> void:
	ui = u
	menu = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sc := ScrollContainer.new()
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(sc)
	_scroll = sc
	row = Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(row)
	note = U.label(self, "", "body", 13.0, T.INK2, 400, 0.08, false, 1.4)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resized.connect(_lay)


func show_page() -> void:
	render()


func _worn() -> String:
	var p = G.sys("player")
	var w = ui.model.prop(p, ["outfit"], null)
	if w == null or str(w) == "":
		w = ui.model.state().get("outfit", "")
	if (w == null or str(w) == "") and outfits.size():
		w = outfits[0].id
	return str(w)


func _flags() -> Dictionary:
	var f = ui.model.state().get("flags", {})
	return f if f is Dictionary else {}


func _open(o: Dictionary) -> bool:
	if o.has("unlocked"):
		return bool(o.unlocked)
	var u := str(o.get("unlock", ""))
	return u == "" or bool(_flags().get(u, false))


func _gather() -> Array:
	var prov := K.provider(ui, "outfits")
	if not prov.is_empty():
		return prov
	var d = G.data("outfits", {})
	var list: Array = d.get("OUTFITS", []) if d is Dictionary else []
	return list


func render() -> void:
	outfits = _gather()
	for c in cards:
		c.queue_free()
	cards.clear()
	var w := _worn()
	for o in outfits:
		var lock: bool = not _open(o) and o.id != w
		var c := Card.new(o, lock, cards.size())
		c.strip = _scroll
		row.add_child(c)
		var idx := cards.size()
		c.hovered.connect(func(): _set_sel(idx, true))
		c.picked.connect(func(): _set_sel(idx, true); _wear(idx))
		cards.append(c)
	# episodes one to three: she may change, but the story dresses her for its own scenes (story.story_outfit(): the
	# witch's clothes again while episode three runs)
	var f := _flags()
	var story = null if f.get("majo_finished", false) else ("elaina" if f.get("majo_named", false) else "apprentice")
	var S = G.sys("story")
	if S and S.has_method("story_outfit"):
		story = S.story_outfit() if S.story_outfit() != "" else null
	var free := false
	for o in outfits:
		if _open(o):
			free = true
	note.text = G.t("ui.wardrobe.storyNote") if story != null and free else ""
	var at := -1
	for i in outfits.size():
		if outfits[i].id == w:
			at = i
	sel = at if at >= 0 else 0
	_lay()
	_paint()


func _lay() -> void:
	if _scroll == null:
		return
	# Fit five paintings on desktop. A partial fourth card signals the
	# horizontal strip on touch screens, with larger tap targets.
	var bottom := 34.0 if note.text != "" else 6.0
	_scroll.position = Vector2.ZERO
	_scroll.size = Vector2(size.x, size.y - bottom)
	_many = cards.size() > 5 or (cards.size() > 3 and (_touch_layout() or size.x < 860.0))
	var gap := 12.0 if cards.size() >= 5 else 18.0
	var cols := 3.45 if _many else float(maxi(cards.size(), 1))
	var cw := maxf(156.0, (size.x - 20.0 + gap) / cols - gap)
	var ch := size.y - bottom - 6.0
	for i in cards.size():
		var c: Control = cards[i]
		c.position = Vector2(10 + i * (cw + gap), 6)
		c.size = Vector2(cw, ch)
	row.custom_minimum_size = Vector2(20 + cards.size() * (cw + gap) - gap, size.y - bottom)
	if _many and sel < cards.size():
		U.reveal.call_deferred(_scroll, cards[sel])
	elif not _many:
		_scroll.scroll_horizontal = 0
	note.position = Vector2(0, size.y - 4 - 18)
	note.size = Vector2(size.x, 18)


func input_changed() -> void:
	_lay()
	_paint()


func _touch_layout() -> bool:
	# A touch browser uses the page's controller instead of the native overlay.
	return ui.touch != null or G.quality.get("web_touch", false)


func _paint() -> void:
	var w := _worn()
	var touch := _touch_layout()
	for i in cards.size():
		var c = cards[i]
		var key := ""
		var caps := {}
		if c.lock:
			key = "ui.wardrobe.locked"
		elif touch:
			key = "ui.wardrobe.tapWear"
		else:
			key = "ui.wardrobe.wear"
			caps = {"key": ui.input.code_label("Enter")}
		c.set_state(i == sel, outfits[i].id == w, key, caps)


func _set_sel(i: int, mouse := false, quiet := false) -> void:
	if cards.is_empty():
		return
	i = clampi(i, 0, cards.size() - 1)
	if i != sel and not quiet:
		K.sfx("ui_move", 0.45)
	sel = i
	_paint()
	if not mouse and _many:
		U.reveal.call_deferred(_scroll, cards[i])


func _wear(i: int) -> void:
	if i < 0 or i >= outfits.size():
		return
	var o: Dictionary = outfits[i]
	var p = G.sys("player")
	var fn := ""
	if p:
		fn = "set_outfit" if p.has_method("set_outfit") else ("setOutfit" if p.has_method("setOutfit") else "")
	if fn == "":
		return
	if o.id == _worn():
		K.sfx("ui_cancel_soft", 0.4)
		return
	if not _open(o):
		K.sfx("ui_error", 0.45)
		cards[i].refuse()
		return
	K.sfx("ui_select", 0.6)
	var ok = await p.call(fn, o.id)
	if ok == false:
		K.sfx("ui_error", 0.5)
		if not is_visible_in_tree():
			ui.toast(G.t("ui.wardrobe.unavailable"))
	if is_inside_tree():
		_paint()


func keys(inp) -> void:
	if inp.L:
		_set_sel(sel - 1)
	if inp.R:
		_set_sel(sel + 1)
	if inp.confirm(false):
		_wear(sel)


func hints() -> Array:
	return [["ui.menu.hintMove", {"up": "←", "down": "→"}], ["ui.wardrobe.hintWear", {"key": ui.input.code_label("Enter")}]]
