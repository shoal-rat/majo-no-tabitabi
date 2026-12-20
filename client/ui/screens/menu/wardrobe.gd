extends Control
## 衣装 — the wardrobe page (web `src/ui/wardrobe.js`): Elaina's outfits as tall cards: the painted picture
## (`res://assets/web/textures/ui/ui_outfit_<id>.webp`) on a softly lit plate in an arched brass frame (wine for the
## worn one), the name, a short caption, the worn one badged 着. An outfit she may not pick yet is a folded-away card
## (pale frame, the robe-stand pictogram, a lock, when it opens). While the story dresses her a note says so.
## Choosing one calls the player system's set_outfit(id) (behind the paused scroll). ← → move, Enter wears.
## Sources: ui.providers.outfits → [{id, name, desc, pic, icon, unlock, unlocked?}] else data/gen/outfits.json + the
## save flags (unlock = a flag id).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const K = preload("res://ui/screens/menu/kit.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")

## the colour wash behind each picture (web WASH)
const WASH := {
	"apprentice": [Color(236 / 255.0, 224 / 255.0, 196 / 255.0, 0.55), Color(184 / 255.0, 166 / 255.0, 140 / 255.0, 0.6)],
	"elaina": [Color(208 / 255.0, 192 / 255.0, 224 / 255.0, 0.55), Color(140 / 255.0, 120 / 255.0, 168 / 255.0, 0.6)],
	"swim_a": [Color(182 / 255.0, 214 / 255.0, 228 / 255.0, 0.55), Color(128 / 255.0, 176 / 255.0, 204 / 255.0, 0.6)],
	"swim_b": [Color(190 / 255.0, 176 / 255.0, 222 / 255.0, 0.55), Color(108 / 255.0, 94 / 255.0, 158 / 255.0, 0.6)],
	"voile": [Color("#d1c5e9a8"), Color("#8072a9b8")],
}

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
	var fr: ColorRect
	var wash: ColorRect
	var img: TextureRect
	var ico: Control
	var lk: Control
	var nm: Label
	var rule: Control
	var desc: Label
	var badge: Control
	var go: HBoxContainer
	var _lift := 0.0
	var _shake := -1.0
	var strip: ScrollContainer
	var _pressed := false
	var _dragging := false
	var _start := Vector2.ZERO
	var _offset := 0

	func _init(od: Dictionary, is_lock: bool) -> void:
		o = od
		lock = is_lock
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_ARROW if lock else Control.CURSOR_POINTING_HAND
		pic = Control.new()
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pic)
		var w: Array = WASH.get(str(o.id), WASH.elaina)
		fr = K.arch(pic, {"mode": 0, "ry": 0.16, "rb": 6.0, "ring_c": Color(1, 248 / 255.0, 226 / 255.0, 0.6), "ring_w": 1.0})
		wash = K.arch(pic, {"mode": 1, "ry": 0.15, "rb": 4.0, "base_c": T.PARCH, "grain": MvArt.parch(), "use_grain": 1.0,
			"c0": Color(1, 252 / 255.0, 242 / 255.0, 0.95), "c1": w[0], "c2": w[1], "ground": 1.0,
			"ring_c": Color(122 / 255.0, 92 / 255.0, 46 / 255.0, 0.35), "ring_w": 1.0, "inner": 22.0, "inner_c": Color(122 / 255.0, 92 / 255.0, 46 / 255.0, 0.18)})
		if lock:
			wash.material.set_shader_parameter("c0", Color(246 / 255.0, 240 / 255.0, 228 / 255.0, 0.9))
			wash.material.set_shader_parameter("c1", Color(200 / 255.0, 194 / 255.0, 184 / 255.0, 0.5))
			wash.material.set_shader_parameter("c2", Color(160 / 255.0, 154 / 255.0, 146 / 255.0, 0.55))
			wash.material.set_shader_parameter("ground", 0.0)
			ico = U.icon(pic, "wardrobe", 92.0, T.INK3)
			ico.modulate.a = 0.4
			lk = U.icon(pic, "lock", 24.0, T.INK2)
			lk.modulate.a = 0.7
		else:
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
		nm = U.label(self, U.t(str(o.name)), "display", 21.0, T.INK3 if lock else T.INK, 600, 0.16, false, 1.3)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rule = U.drawer(self, Rect2(), func(ci):
			var c := Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.6)
			D_.hline(ci, 0, ci.size.x, 0, 1.0, c, 0.5))
		desc = U.label(self, U.t("ui.wardrobe.lock." + str(o.get("unlock", ""))) if lock else U.t(str(o.desc)), "body", 12.5, T.INK3 if lock else T.INK2, 400, 0.02, false, 1.38)
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		U.wrap(desc, TextServer.AUTOWRAP_WORD_SMART)
		desc.max_lines_visible = 3
		desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		# the worn badge: a night pill, the 着 seal and 穿着
		badge = MvBox.new("", {"radius": Vector4.ONE * 14, "fill_kind": 1, "fill0": Color(18 / 255.0, 26 / 255.0, 47 / 255.0, 0.9),
			"fill1": Color(18 / 255.0, 26 / 255.0, 47 / 255.0, 0.9), "ring_a": Vector2(0, 1), "ring_a_c": T.HAIR,
			"sh_off": Vector2(0, 2), "sh_blur": 6.0, "sh_c": Color(0, 0, 0, 0.25)})
		add_child(badge)
		var sl := U.seal(badge, U.t("ui.seal.worn"), 22.0)
		sl.lab.add_theme_font_size_override("font_size", 11)
		sl.position = Vector2(4, 4)
		var bl := U.label(badge, U.t("ui.wardrobe.worn"), "display", 12.0, T.BRASS2, 600, 0.16, false, 1.0)
		var bs := bl.get_minimum_size()
		bl.position = Vector2(4 + 22 + 6, (30 - bs.y) * 0.5)
		bl.size = bs
		badge.size = Vector2(4 + 22 + 6 + bs.x + 10, 30)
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
		badge.visible = worn
		if not lock:
			# .worn: the wine frame
			var m: ShaderMaterial = fr.material
			if worn:
				m.set_shader_parameter("c0", Color("#f0cbd0"))
				m.set_shader_parameter("c1", T.WINE2)
				m.set_shader_parameter("c2", T.WINE)
			else:
				m.set_shader_parameter("c0", Color("#f3e2b4"))
				m.set_shader_parameter("c1", T.BRASS)
				m.set_shader_parameter("c2", T.BRASS3)
		else:
			var m: ShaderMaterial = fr.material
			m.set_shader_parameter("c0", Color("#e2d8c4"))
			m.set_shader_parameter("c1", Color("#cdc1ab"))
			m.set_shader_parameter("c2", Color("#b9ab92"))
			fr.modulate.a = 0.7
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
		pic.position = Vector2(12 + sx, 12 + y0)
		pic.size = Vector2(w - 24, ph)
		fr.position = Vector2.ZERO
		fr.size = pic.size
		wash.position = Vector2(5, 5)
		wash.size = pic.size - Vector2(10, 10)
		if img:
			img.position = Vector2(0, ph * 0.05)
			img.size = Vector2(pic.size.x, ph * 0.915)
		if ico:
			var s: float = ico.size.x
			ico.position = (pic.size - Vector2(s, s)) * 0.5
		if lk:
			lk.position = Vector2((pic.size.x - 24) * 0.5, ph * 0.88 - 24)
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
		badge.position = Vector2(w - 12 - badge.size.x + sx, 8 + y0)

	func _draw() -> void:
		var r := Rect2(Vector2(0, _lift), size)
		var sb := StyleBoxFlat.new()
		sb.anti_aliasing = true
		sb.set_corner_radius_all(8)
		sb.bg_color = Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.05 if (hover and not on) else 0.0)
		if on:
			sb.shadow_color = Color(80 / 255.0, 60 / 255.0, 30 / 255.0, 0.18)
			sb.shadow_size = 12
			sb.shadow_offset = Vector2(0, 6)
		draw_style_box(sb, r)
		# radial-gradient(ellipse at 50% 30%, rgba(255,253,246,.7), rgba(148,113,47,.06)) — a soft lit card
		var n := 24
		var c := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.3)
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var inner := Color(1, 253 / 255.0, 246 / 255.0, 0.7)
		var outer := Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.06)
		var sb2 := StyleBoxFlat.new()
		sb2.anti_aliasing = true
		sb2.set_corner_radius_all(8)
		sb2.bg_color = outer
		draw_style_box(sb2, r)
		for i in n:
			var a := TAU * i / n
			pts.append(c + Vector2(cos(a) * r.size.x * 0.55, sin(a) * r.size.y * 0.45))
			cols.append(T.a(inner, 0.0))
		# centre fan
		for i in n:
			var p0 := pts[i]
			var p1 := pts[(i + 1) % n]
			draw_polygon(PackedVector2Array([c, p0, p1]), PackedColorArray([inner, T.a(inner, 0.0), T.a(inner, 0.0)]))
		var ring := StyleBoxFlat.new()
		ring.anti_aliasing = true
		ring.set_corner_radius_all(8)
		ring.draw_center = false
		ring.set_border_width_all(2 if on else 1)
		ring.border_color = T.BRASS3 if on else Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.28)
		draw_style_box(ring, r)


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
	note = U.label(self, "", "body", 13.0, T.INK3, 400, 0.08, false, 1.4)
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
		var c := Card.new(o, lock)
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
