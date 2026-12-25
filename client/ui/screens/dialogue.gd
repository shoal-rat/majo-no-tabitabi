extends Control
## The dialogue box (web `src/ui/dialogue.js`): a parchment card with the filigree frame, a night name plate with a brass
## rim, an arched cameo holding the speaker's painted portrait, typewriter text (ui.layout.typeSpeed, pauses after
## ui.layout.pauseChars), a brass star "next" mark, and choices as glass pills with numbered coins.
## Narration (no name, no portrait) is a quiet diary line: centred, on faint ruled lines under a small flourish.
## E / Space / Enter / click advance; ↑ ↓ / 1–9 / click pick a choice.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")

signal _done(result: int)

const Leaf := preload("res://ui/widgets/story_leaf.gd")
const W := 820.0
const MIN_H := 142.0

var ui
var box: Control           # the card (MvBox paper)
var plate: Control         # name plate
var plate_lb: Label
var port_wrap: Control     # cameo: the arch background + the clipped picture
var port_bg: Control
var port_clip: Control
var port_pic: TextureRect
var port_shade: Control
var port_glyph: Label
var text: Label
var narr_orn: Control
var next_mark: Control
var instruction: HBoxContainer
var leaf: Leaf
var choices_box: Control
var choice_nodes: Array = []

var cur = null             # {text, n, acc, wait, done, choices, sel, t}
var visible_on := false
var _show_k := 0.0
var hide_at := -1
var release_at := -1
var own_mode := false
var _right := false
var _narr := false
var _has_port := false
var _bob := 0.0
var _speed := 34.0
var _pauses := ""


func setup(u) -> void:
	ui = u
	_speed = float(G.raw("ui.layout.typeSpeed")) if G.raw("ui.layout.typeSpeed") != null else 34.0
	_pauses = str(G.raw("ui.layout.pauseChars")) if G.raw("ui.layout.pauseChars") != null else ""
	choices_box = Control.new()
	choices_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(choices_box)
	leaf = Leaf.new()
	leaf.hide()
	add_child(leaf)
	box = MvBox.new("paper")
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.gui_input.connect(_on_box_input)
	add_child(box)
	# the cameo
	port_wrap = Control.new()
	port_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	port_wrap.size = Vector2(122, 148)
	box.add_child(port_wrap)
	port_bg = MvBox.make(port_wrap, "cameo", Rect2(0, 0, 122, 148))
	port_clip = U.drawer(port_wrap, Rect2(0, 0, 122, 148), func(ci):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color.WHITE
		sb.corner_radius_top_left = 61
		sb.corner_radius_top_right = 61
		sb.corner_radius_bottom_left = 6
		sb.corner_radius_bottom_right = 6
		sb.corner_detail = 16
		sb.anti_aliasing = true
		ci.draw_style_box(sb, Rect2(Vector2.ZERO, ci.size)))
	port_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	port_pic = TextureRect.new()
	port_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	port_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	port_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	port_pic.size = Vector2(122, 148)
	port_clip.add_child(port_pic)
	# the picture sits in the arch: a dusk at its foot and a soft inner shade (dlg-port:has(img)::after)
	port_shade = MvBox.make(port_clip, "", Rect2(0, 0, 122, 148), {"fill_kind": 2, "fill0": Color(10 / 255.0, 15 / 255.0, 32 / 255.0, 0.55),
		"fill1": Color(10 / 255.0, 15 / 255.0, 32 / 255.0, 0.0), "fill_end": 0.7, "rad_center": Vector2(0.5, 1.15), "rad_size": Vector2(0.9, 0.6),
		"radius": Vector4(61, 61, 6, 6), "inner": 18.0, "inner_c": Color(6 / 255.0, 10 / 255.0, 24 / 255.0, 0.45)})
	port_glyph = U.label(port_wrap, "", "display", 66, T.BRASS2, 600)
	port_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	port_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	port_glyph.size = Vector2(122, 148)
	# name plate
	plate = MvBox.new("plate")
	box.add_child(plate)
	U.drawer(plate, Rect2(8, 11, 10, 10), func(ci): U.star(ci, Vector2(5, 5), 10, T.BRASS2))
	plate_lb = U.label(plate, "", "display", 16.5, T.STAR, 600, 0.16)
	# narration flourish, text, next mark
	narr_orn = U.drawer(box, Rect2(0, 16, 132, 12), func(ci): U.mask(ci, "flourish", ci.size * 0.5, ci.size, T.a(T.BRASS3, 0.55)))
	var ruled := U.drawer(box, Rect2(), func(ci): _draw_rules(ci))
	ruled.name = "rules"
	text = U.label(box, "", "body", 20, T.INK, 400, 0.04, false, 1.75)
	U.wrap(text, TextServer.AUTOWRAP_WORD_SMART)
	next_mark = U.drawer(box, Rect2(0, 0, 14, 14), func(ci): U.star(ci, Vector2(7, 7), 14, T.BRASS3))
	instruction = HBoxContainer.new()
	instruction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(instruction)
	instruction.hide()
	visible = false
	resized.connect(_layout)


func input_changed() -> void:
	if not active:
		return
	var caps := {"ok": ui.input.code_label("Enter"), "up": "↑", "down": "↓"}
	U.hint_line(instruction, "ui.dialogue.choose" if choosing else "client.ui.next", caps, 13, T.INK2)
	instruction.visible = ui.touch == null and cur.done
	_layout()


func _draw_rules(ci: Control) -> void:
	if not _narr:
		return
	var lh := 19.0 * 1.9
	var y := lh - 1.0
	while y < ci.size.y:
		ci.draw_rect(Rect2(0, y, ci.size.x, 1.0), Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.2))
		y += lh


func _layout() -> void:
	if cur == null and not visible_on:
		return
	var pl := 52.0
	var pr := 52.0
	var pt := 34.0
	var pb := 39.0
	if _narr:
		pl = 76.0
		pr = 76.0
		pt = 38.0
		pb = 39.0
	elif _has_port:
		if _right:
			pr = 180.0
		else:
			pl = 180.0
	var tw := W - pl - pr
	text.position = Vector2(pl, pt)
	text.size = Vector2(tw, 10)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _narr else HORIZONTAL_ALIGNMENT_LEFT
	var lines := maxi(1, text.get_line_count())
	var wide := tw
	if _narr and lines > 1:
		# the centred lines of the narrator end about alike: no word is left over for the last one
		var em := text.get_theme_font_size("font_size")
		var full := text.get_theme_font("font").get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, em).x
		wide = minf(tw, full / lines + em * 2.5)
		text.size = Vector2(wide, 10)
		if text.get_line_count() > lines:
			wide = tw
			text.size = Vector2(wide, 10)
		text.position.x = pl + (tw - wide) * 0.5
	var lh: float = text.get_line_height() + text.get_theme_constant("line_spacing")
	var th := maxf(lines * lh, 70.0 if not _narr else lh)
	text.size = Vector2(wide, th)
	var h := maxf(MIN_H, pt + th + pb)
	var by := size.y - 38.0 - h + (1.0 - _show_k) * 14.0
	box.position = Vector2((size.x - W) * 0.5, by)
	box.size = Vector2(W, h)
	if leaf.visible:
		var room := by - 52.0
		var fit := minf(1.08, minf(room / Leaf.PAPER.y, (size.x * 0.49 - 20.0) / Leaf.PAPER.x))
		leaf.size = Leaf.PAPER * fit
		leaf.position = Vector2(size.x * 0.746 - leaf.size.x * 0.5, (room - leaf.size.y) * 0.5 + 29.0)
	var rules: Control = box.get_node("rules")
	rules.position = Vector2(pl, pt)
	rules.size = Vector2(tw, th)
	rules.queue_redraw()
	narr_orn.visible = _narr
	narr_orn.position = Vector2((W - 132) * 0.5, 16)
	port_wrap.visible = _has_port
	port_wrap.position = Vector2(W - 32 - 122 if _right else 32.0, h - 22 - 148)
	plate.visible = plate_lb.text != ""
	var ps := plate_lb.get_minimum_size()
	plate.size = Vector2(26 + ps.x + 22, 32)
	plate_lb.position = Vector2(26, (32 - ps.y) * 0.5)
	plate_lb.size = ps
	var px := 44.0
	if _has_port:
		px = 168.0
	plate.position = Vector2(W - px - plate.size.x if _right else px, -16)
	next_mark.position = Vector2(W - (174.0 if (_has_port and _right) else 34.0) - 14, h - 20 - 14)
	if instruction.visible:
		instruction.size = instruction.get_combined_minimum_size()
		instruction.position = Vector2(W - pr - instruction.size.x - 12, h - 36)
	_layout_choices()


func _layout_choices() -> void:
	var right_edge := size.x * 0.5 + 410.0
	var left_edge := size.x * 0.5 - 410.0
	var y := minf(size.y - 200.0, box.position.y - 22.0)
	for i in range(choice_nodes.size() - 1, -1, -1):
		var c: Dictionary = choice_nodes[i]
		var n: Control = c.node
		y -= n.size.y
		var shift: float = c.k * 10.0
		n.position = Vector2((left_edge + shift) if _right else (right_edge - n.size.x - shift), y)
		y -= 9.0


# ---------------------------------------------------------------------------------------------------------------

var active: bool:
	get: return cur != null
## choices are up (a click elsewhere must not pick one)
var choosing: bool:
	get: return cur != null and cur.done and cur.choices.size() > 0


## Show one line: {name, text, portrait (res path | glyph | ""), choices: [texts], side: "right"}.
## Returns the chosen index, or -1 for a plain line.
func say(o: Dictionary) -> int:
	if cur != null:
		var c = cur
		cur = null
		_clear_choices()
		_done.emit(-1)
	var s := str(o.get("text", ""))
	_right = str(o.get("side", "")) == "right"
	var nm := str(o.get("name", ""))
	var portrait = o.get("portrait", "")
	_narr = nm == "" and (portrait == null or str(portrait) == "")
	U.write(plate_lb, nm)
	_set_portrait(portrait, nm)
	text.text = s
	leaf.visible = o.has("leaf")
	if leaf.visible:
		var note := "story.notes." + str(o.leaf)
		leaf.write(G.t(note + ".title"), G.t(note + ".text"), G.t("story.ep1.leafKept"))
	instruction.hide()
	text.visible_characters = 0
	box.set_skin("paper")
	hide_at = -1
	release_at = -1
	if not visible_on:
		visible_on = true
		visible = true
		_show_k = 0.0
	if G.mode == "play":
		own_mode = true
		G.mode = "talk"
	var ch = o.get("choices", [])
	cur = {"text": s, "n": 0, "len": s.length(), "acc": 0.0, "wait": 0.0, "done": false,
		"end_reading": o.get("end_reading", Callable()),
		"accent_at": o.get("accent_at", -1), "accent": o.get("accent", Callable()),
		"choices": ch if ch is Array else [], "sel": 0, "t": ui.real_time}
	_layout()
	if cur.len == 0:
		_complete()
	var r: int = await _done
	return r


func _set_portrait(p, name: String) -> void:
	_has_port = false
	port_pic.texture = null
	port_pic.visible = false
	port_glyph.visible = false
	port_shade.visible = false
	if p is Texture2D:
		port_pic.texture = p
		_has_port = true
	elif p is String and p != "":
		if p.begins_with("res://") or p.begins_with("user://"):
			var tex = load(p) if ResourceLoader.exists(p) else null
			if tex is Texture2D:
				port_pic.texture = tex
			elif name != "":
				port_glyph.text = name.substr(0, 1)
				port_glyph.visible = true
			_has_port = true
		elif p.length() <= 2:
			port_glyph.text = p
			port_glyph.visible = true
			_has_port = true
	elif p is bool and p and name != "":
		port_glyph.text = name.substr(0, 1)
		port_glyph.visible = true
		_has_port = true
	if port_pic.texture:
		port_pic.visible = true
		port_shade.visible = true
		# object-fit: cover, anchored at the top (her face stays in the arch)
		var ts := port_pic.texture.get_size()
		var sc := maxf(122.0 / ts.x, 148.0 / ts.y)
		port_pic.stretch_mode = TextureRect.STRETCH_SCALE
		port_pic.size = ts * sc
		port_pic.position = Vector2((122.0 - ts.x * sc) * 0.5, 0)


func _complete() -> void:
	if cur == null or cur.done:
		return
	if (cur.n < cur.len or cur.choices.size()) and cur.end_reading.is_valid():
		cur.end_reading.call()
	cur.n = cur.len
	cur.done = true
	text.visible_characters = -1
	if cur.choices.size():
		_show_choices()
	input_changed()


func _clear_choices() -> void:
	for c in choice_nodes:
		c.node.queue_free()
	choice_nodes.clear()


func _show_choices() -> void:
	_clear_choices()
	var i := 0
	for label in cur.choices:
		var idx := i
		var n := MvBox.new("choice")
		n.mouse_filter = Control.MOUSE_FILTER_STOP
		n.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		choices_box.add_child(n)
		var coin := U.drawer(n, Rect2(9, 0, 26, 26), func(ci): _draw_coin(ci, idx))
		var num := U.label(coin, str(i + 1), "display", 12.5, T.BRASS2, 600)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.size = Vector2(26, 26)
		var l := U.label(n, str(label), "body", 17, T.STAR, 400, 0.04, false, 1.5)
		U.wrap(l, TextServer.AUTOWRAP_WORD_SMART)
		var font: Font = l.get_theme_font("font")
		var tw := minf(font.get_string_size(str(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 4.0, 540.0 - 9 - 26 - 12 - 26)
		l.size = Vector2(tw, 10)
		l.position = Vector2(9 + 26 + 12, 8)
		var lh := maxf(26.0, l.get_line_count() * (l.get_line_height() + l.get_theme_constant("line_spacing")))
		l.size.y = lh
		var w := maxf(300.0, 9 + 26 + 12 + tw + 26)
		n.size = Vector2(w, lh + 24)
		coin.position.y = (n.size.y - 26) * 0.5
		l.position.y = (n.size.y - lh) * 0.5
		n.mouse_entered.connect(func(): if cur and cur.sel != idx: cur.sel = idx; _mark(); _sfx("ui_move", 0.5))
		n.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: _sfx("ui_select"); _finish(idx))
		choice_nodes.append({"node": n, "coin": coin, "num": num, "k": 0.0, "t": -0.06 * i})
		i += 1
	cur.sel = 0
	_mark()
	_layout_choices()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # the pointer is needed to click a choice


func _draw_coin(ci: Control, idx: int) -> void:
	var sel: bool = cur != null and cur.sel == idx
	var c := ci.size * 0.5
	if sel:
		ci.draw_circle(c, 13, T.BRASS, true, -1.0, true)
		ci.draw_circle(c + Vector2(0, -2), 10.5, Color("#fff2cc").lerp(T.BRASS, 0.35), true, -1.0, true)
	else:
		ci.draw_arc(c, 12.5, 0, TAU, 48, T.HAIR2, 1.0, true)


func _mark() -> void:
	if cur == null:
		return
	for i in choice_nodes.size():
		var c: Dictionary = choice_nodes[i]
		var on: bool = i == cur.sel
		var n: Control = c.node
		if n.skin != ("choice_sel" if on else "choice"):
			n.set_skin("choice_sel" if on else "choice")
		c.num.add_theme_color_override("font_color", T.INK if on else T.BRASS2)
		c.coin.queue_redraw()


func _finish(result: int) -> void:
	if cur == null:
		return
	cur = null
	_clear_choices()
	hide_at = ui.frame + 2       # a chained say() in the same breath keeps the box up
	release_at = ui.frame + 2
	ui.input.eat()
	_done.emit(result)


func _advance() -> void:
	if cur == null:
		return
	if not cur.done:
		_complete()
		return
	if cur.choices.size():
		_sfx("ui_select")
		_finish(cur.sel)
		return
	_sfx("ui_page", 0.6)
	_finish(-1)


func _on_box_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and cur and ui.real_time - cur.t > 0.12:
		# Mouse0 is also the confirm action. Consume it once, never auto-pick a reply.
		box.accept_event()
		ui.input.eat()
		if not choosing:
			_advance()


## Drop the box at once (scene change, game over); a waiting say() returns -1.
func cancel() -> void:
	if cur:
		_finish(-1)
	hide_at = 0


func _sfx(name: String, vol := 1.0) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name, {"vol": vol})


func update(rdt: float) -> void:
	# show / hide (.2 s fade, the card rises 14u)
	# A hard cut to a detail shot after a line has no room for a
	# translucent portrait. Preserve the normal input and mode handoff.
	if cur == null and visible_on and G.mode == "play":
		var lens = G.sys("camera")
		if lens and lens.get("showing_detail") == true:
			visible_on = false
			_show_k = 0.0
			modulate.a = 0.0
			hide()
	var want := 1.0 if visible_on else 0.0
	if _show_k != want:
		_show_k = move_toward(_show_k, want, rdt / 0.25)
		modulate.a = clampf(_show_k / 0.8, 0, 1)
		_layout()
		if _show_k <= 0.0:
			visible = false
	for c in choice_nodes:
		c.t += rdt
		var k := clampf(c.t / 0.3, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)
		c.node.modulate.a = e
		var target := 1.0 if (cur and choice_nodes.find(c) == cur.sel) else 0.0
		c.k = move_toward(c.k, target, rdt / 0.16)
	if choice_nodes.size():
		_layout_choices()
		for c in choice_nodes:
			c.node.position.x += (26.0 * (1.0 - clampf(c.t / 0.3, 0, 1))) * (-1.0 if _right else 1.0)
	_bob += rdt
	next_mark.visible = cur != null and cur.done and cur.choices.is_empty()
	if next_mark.visible:
		next_mark.position.y = box.size.y - 34.0 + 1.5 + 1.5 * sin(_bob / 0.9 * TAU)
	if cur == null:
		if visible_on and hide_at >= 0 and ui.frame >= hide_at:
			visible_on = false
			hide_at = -1
		if own_mode and release_at >= 0 and ui.frame >= release_at:
			own_mode = false
			release_at = -1
			if G.mode == "talk":
				G.mode = "play"
		return
	var c = cur
	# typewriter
	if not c.done:
		if c.wait > 0.0:
			c.wait -= rdt
		else:
			c.acc += rdt * _speed
			var moved := false
			while c.acc >= 1.0 and c.n < c.len:
				c.acc -= 1.0
				c.n += 1
				moved = true
				if _pauses.contains(c.text[c.n - 1]) and c.n < c.len:
					c.wait = 0.13
					c.acc = 0.0
					break
			if moved:
				# The typewriter is the only clock, including punctuation
				# pauses. Completing a line with a tap skips a pending beat.
				if c.accent_at > 0 and c.n >= c.accent_at:
					c.accent_at = -1
					if c.accent.is_valid():
						c.accent.call()
				if c.n >= c.len:
					_complete()
				else:
					text.visible_characters = c.n
					if (c.n & 3) == 1:
						_sfx("ui_text", 0.35)
	# input (ignored for a blink after the line appears, so the key that opened it does not skip it)
	if ui.real_time - c.t < 0.12 or ui.modals.size():
		return
	var inp = ui.input
	if c.done and c.choices.size():
		var n: int = c.choices.size()
		if inp.U:
			c.sel = (c.sel + n - 1) % n
			_mark()
			_sfx("ui_move", 0.5)
		if inp.D:
			c.sel = (c.sel + 1) % n
			_mark()
			_sfx("ui_move", 0.5)
		for i in mini(n, 9):
			if inp.code_pressed("Digit%d" % (i + 1)) or inp.code_pressed("Numpad%d" % (i + 1)):
				c.sel = i
				_mark()
				_sfx("ui_select")
				_finish(i)
				return
		if inp.confirm():
			_advance()
		return
	if inp.confirm() or inp.action_pressed("confirm"):
		_advance()
