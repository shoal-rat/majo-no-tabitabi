extends Control
## The 灵诀 wheel (web `src/ui/wheel.js`): hold the `wheel` action, flick the mouse toward one of the eight elements,
## release to select. The world runs in slow motion (time scale .12) underneath; G.mode stays "play"; while it is up
## it eats mouse motion (the camera holds still) and the player should ignore attack / cast (read ui.wheel_open).
## Look: a night-glass ring (512u) with brass hairlines and the astrolabe round it; eight medallion slots (78u) at
## 182u, each with its number key, its name below and a lock badge when unknown; a star needle points at the hovered
## slot; the middle names the hovered (or current) magic with its forms and mana costs over a faint big glyph.
## Keys 1–8 pick a slot directly. API: open (bool), open_wheel(hold := false), close_wheel(commit := false), update(rdt).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const HK = preload("res://ui/screens/hud/hk.gd")

const R_SLOT := 182.0
const SLOT := 78.0
const EL_ACTIONS := ["el1", "el2", "el3", "el4", "el5", "el6", "el7", "el8"]
const LOCK_COL := Color("#6f7590")
const DESC := Color("#a9cfff")
const GLOW := [[1.45, 0.12], [1.2, 0.22]]

var ui
var open := false
var finger := false
var practice_id := ""        # nonempty only on the separate range wheel
var _pointer: Control
var _offset := Vector2.ZERO
var _progress := 0.0
var hold := false                 # stays up without the key (gallery; a touch-style open)
var hover := -1
var vx := 0.0
var vy := 0.0
var on_k := 0.0
var disc_k := 0.0
var whs := 1.0
var prev_scale := 1.0
var moved := false
var _cancel_until_release := false
var _shown := "~"
var _last_us := 0

var bg: Control
var disc: Control
var ring: Control
var needle: Control
var mid: Control
var m_gl: Label
var m_kick: Label
var m_nm: Label
var m_rows: Array = []            # [{row, lb, ic, n}]
var m_wrap: Label
var hint: HBoxContainer
var slots: Array = []             # [{n, box, ic_draw, nm, num, lk, k, kt, id, col, locked, cur}]


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	bg = MvBox.make(self, "", Rect2(), {"fill_kind": 2, "fill0": T.rgba(6, 10, 24, 0.5), "fill1": T.rgba(6, 10, 24, 0.62),
		"fill2": T.rgba(6, 10, 24, 0.3), "fill_mid": 0.38, "rad_center": Vector2(0.5, 0.5), "rad_size": Vector2(0.7, 0.7)})
	disc = Control.new()
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(disc)
	ring = U.drawer(disc, Rect2(-282, -282, 564, 564), _draw_ring)
	needle = U.drawer(disc, Rect2(-15, -132, 30, 132), func(ci):
		var c := Vector2(15, 15)
		U.star(ci, c, 30, T.rgba(236, 217, 164, 0.25))
		U.star(ci, c, 18, T.BRASS2))
	needle.pivot_offset = Vector2(15, 132)
	needle.visible = false
	_build_mid()
	for i in 8:
		slots.append(_build_slot(i))
	_pointer = U.drawer(disc, Rect2(-282,-282,564,564), _draw_finger)
	_pointer.visible = false
	hint = HBoxContainer.new()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	resized.connect(_layout)
	_layout()


func _build_mid() -> void:
	mid = Control.new()
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(mid)
	m_gl = U.label(mid, "", "display", 140, T.STAR, 700, 0, false, 1.0)
	m_gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m_kick = U.label(mid, "", "display", 11.5, T.BRASS2, 600, 0.32, false, 1.4)
	m_nm = U.label(mid, "", "display", 30, Color("#fffaf0"), 600, 0.12, false, 1.25)
	m_nm.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	m_nm.add_theme_constant_override("shadow_offset_y", 2)
	m_nm.add_theme_constant_override("shadow_outline_size", 8)
	for r in 2:
		var row := Control.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid.add_child(row)
		var lb := U.label(row, "", "body", 13.5, T.STAR, 400, 0.04, false, 1.5)
		var ic := U.icon(row, "spirit", 13, DESC)
		var n := U.label(row, "", "display", 13.5, DESC, 600, 0.04, false, 1.5)
		m_rows.append({"row": row, "lb": lb, "ic": ic, "n": n})
	m_wrap = U.label(mid, "", "body", 13.5, T.STAR, 400, 0.04, false, 1.5)
	U.wrap(m_wrap, TextServer.AUTOWRAP_ARBITRARY)
	m_wrap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_slot(i: int) -> Dictionary:
	var a := i * PI / 4.0
	var n := Control.new()
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.size = Vector2(SLOT, SLOT)
	n.pivot_offset = Vector2(SLOT, SLOT) * 0.5
	n.position = Vector2(sin(a) * R_SLOT, -cos(a) * R_SLOT) - Vector2(SLOT, SLOT) * 0.5
	disc.add_child(n)
	var e := {"n": n, "k": 0.0, "kt": 0.0, "id": "", "col": T.STAR, "locked": true, "cur": false}
	e.box = MvBox.make(n, "", Rect2(0, 0, SLOT, SLOT), _slot_skin(T.HAIR, 1.2, Color(0, 0, 0, 0)))
	e.ic_draw = U.drawer(n, Rect2(0, 0, SLOT, SLOT), func(ci):
		var c := Vector2(SLOT, SLOT) * 0.5
		var col: Color = LOCK_COL if e.locked else e.col
		if not e.locked:
			for g in GLOW:
				var s: float = 38.0 * g[0]
				ci.draw_texture_rect(MvArt.icon(e.id, s, Color.WHITE), Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, T.a(col, g[1]))
		ci.draw_texture_rect(MvArt.icon(e.id if e.id != "" else "lock", 38, Color.WHITE), Rect2(c - Vector2(19, 19), Vector2(38, 38)), false,
			T.a(col, 0.55 if e.locked else 1.0)))
	e.nm = U.label(n, "", "display", 14, T.STAR, 600, 0.12, true, 1.3)
	var num := U.keycap(n, str(i + 1), true)
	num.position = Vector2(-4, -4)
	num.visible = ui.touch == null
	e.num = num
	var lk := MvBox.make(n, "coin", Rect2(SLOT + 4 - 26, SLOT + 2 - 26, 26, 26), {"out_a": Vector2(0, 1), "out_a_c": T.HAIR2, "sh_c": Color(0, 0, 0, 0)})
	var li := U.icon(lk, "lock", 13, T.BRASS2)
	li.position = Vector2(6.5, 6.5)
	e.lk = lk
	return e


## .wh-slot surfaces: the medallion, its inset ring (hair | brass for the current | the colour when hovered) and glow
static func _slot_skin(ring_c: Color, ring_w: float, glow: Color) -> Dictionary:
	return {"radius": Vector4.ONE * 39.0, "fill_kind": 2, "fill0": T.rgba(50, 68, 116, 0.96), "fill1": T.rgba(12, 18, 36, 0.96),
		"fill2": T.rgba(12, 18, 36, 0.96), "fill_mid": 0.74, "rad_center": Vector2(0.5, 0.32), "rad_size": Vector2(0.86, 0.86),
		"ring_a": Vector2(0, ring_w), "ring_a_c": ring_c, "sh_off": Vector2(0, 4), "sh_blur": 12.0, "sh_c": T.rgba(0, 0, 0, 0.5),
		"sh2_off": Vector2.ZERO, "sh2_blur": 22.0, "sh2_c": glow}


func _layout() -> void:
	var s := size
	bg.position = Vector2.ZERO
	bg.size = s
	# radial-gradient(circle …) = farthest corner: a circle as big as the half diagonal
	var r := s.length() * 0.5
	bg.set_param("rad_size", Vector2(r / maxf(s.x, 1.0), r / maxf(s.y, 1.0)))
	disc.position = (s * 0.5).round()
	# a short screen gets a smaller wheel: names and the hint stay on screen
	whs = minf(1.0, (s.y - 16.0) / 600.0)
	_place_hint()
	_apply_disc()


func _place_hint() -> void:
	var hs := hint.get_combined_minimum_size()
	hint.size = hs
	hint.position = Vector2(roundf(size.x * 0.5 - hs.x * 0.5), roundf(size.y * 0.5 + 292.0 * whs))


func input_changed() -> void:
	if open:
		relabel()


func relabel() -> void:
	var msg := "ui.touch.wheelHint" if ui.touch != null else "client.ui.wheel"
	if ui.input.using_pad:
		msg = "client.ui.padWheel"
	if finger:
		msg = "client.hand.wheelHint"
	U.hint_line(hint, msg, {"key": ui.input.key_label("wheel"), "cancel": ui.input.code_label("Escape")}, 14, T.STAR, false, true, 0.1)
	for c in hint.get_children():
		if c is Label:
			U.style_label(c, "body", 14, T.STAR, 400, 0.1, true, 1.0)
	_place_hint()
	if open:
		_fill()
		_shown = "~"
		_show_mid(hover)


# ---------------------------------------------------------------------------------------------------------------

func _fill() -> void:
	var sl: Array = ui.model.spell_slots()
	var sel: String = practice_id if practice_id != "" else ui.model.selected_id()
	for i in 8:
		var s: Dictionary = sl[i]
		var e: Dictionary = slots[i]
		e.id = s.id
		e.col = s.color
		e.locked = s.level <= 0 and practice_id == ""
		e.cur = s.id == sel and not e.locked
		e.lk.visible = e.locked
		e.num.visible = not finger and ui.touch == null and not ui.input.using_pad
		e.nm.text = s.name if s.level > 0 else U.t("core.element." + s.id)
		_style_slot(i)
		e.ic_draw.queue_redraw()


func _style_slot(i: int) -> void:
	var e: Dictionary = slots[i]
	var hov: bool = i == hover
	var ring_c: Color = T.HAIR
	var ring_w := 1.2
	var glow := Color(0, 0, 0, 0)
	if hov:
		ring_w = 2.0
		ring_c = Color("#8d90a8") if e.locked else e.col
		if not e.locked:
			glow = T.a(e.col, 0.7)
	elif e.cur:
		ring_w = 2.0
		ring_c = T.BRASS2
	e.box.set_param("ring_a", Vector2(0, ring_w))
	e.box.set_param("ring_a_c", ring_c)
	e.box.set_param("sh2_c", glow)
	var col: Color = T.BRASS2 if hov else (Color("#a9adbf") if e.locked else T.STAR)
	U.style_label(e.nm, "display", 14, col, 500 if e.locked else 600, 0.12, true, 1.3)
	var w := HK.text_w(e.nm)
	# margin-right −.12em balances the letter-spacing
	HK.place(e.nm, roundf(SLOT * 0.5 - (w - 14 * 0.12) * 0.5), SLOT + 6, 18.2)
	e.kt = 1.0 if hov else 0.0


func _show_mid(i: int) -> void:
	var sl: Array = ui.model.spell_slots()
	var idx := i
	if idx < 0:
		var sel: String = practice_id if practice_id != "" else ui.model.selected_id()
		for j in sl.size():
			if sl[j].id == sel:
				idx = j
	var key := "%d|%s" % [idx, i >= 0]
	if key == _shown:
		return
	_shown = key
	for r in m_rows:
		r.row.visible = false
	m_wrap.visible = false
	var s: Dictionary = sl[idx] if idx >= 0 else {}
	if s.is_empty():
		m_gl.text = ""
		m_kick.text = ""
		m_nm.text = U.t("ui.wheel.title")
	else:
		var sc: Color = s.color
		m_gl.add_theme_color_override("font_color", T.a(sc, 0.1))
		var gk: String = "ui.glyph." + s.id
		m_gl.text = U.t(gk) if U.t(gk) != gk else ""
		if practice_id != "":
			m_kick.text = U.t("client.hand.practiceMagic")
			m_nm.text = U.t("core.element." + s.id)
			m_wrap.text = U.t("client.hand.practiceNote")
			m_wrap.visible = true
		elif s.level <= 0:
			m_kick.text = U.t("ui.wheel.locked")
			m_nm.text = U.t("core.element." + s.id)
			m_wrap.text = U.t("ui.wheel.lockedDesc")
			m_wrap.visible = true
		else:
			m_kick.text = U.t("ui.wheel.current") if i < 0 else U.t("core.element." + s.id)
			m_nm.text = s.name
			_form(0, s.small if s.small != "" else U.t("ui.wheel.small"), s.cost)
			if s.level > 1:
				_form(1, s.big if s.big != "" else U.t("ui.wheel.big"), s.cost_big)
	_layout_mid()


func _form(r: int, label: String, cost: float) -> void:
	var e: Dictionary = m_rows[r]
	e.row.visible = true
	e.lb.text = label
	e.n.text = str(int(cost)) if cost > 0 else ""
	e.ic.visible = cost > 0
	var x := HK.place(e.lb, 0, 0, 20.25)
	if cost > 0:
		e.ic.position = Vector2(x + 6, 3.6)
		x += 6 + 13 + 2
		x += HK.place(e.n, x, 0, 20.25)
	e.row.size = Vector2(x, 20.25)


func _layout_mid() -> void:
	# a centred column (192u): kicker (16.1u), name (37.5u), forms (+4u, 20.25u each) | the locked line (180u wide)
	var h := 0.0
	var kick_on := m_kick.text != ""
	if kick_on:
		h += 16.1
	h += 37.5
	var rows := 0
	for r in m_rows:
		if r.row.visible:
			rows += 1
	var wrap_lines := 0
	if m_wrap.visible:
		m_wrap.size = Vector2(180, 0)
		wrap_lines = maxi(1, m_wrap.get_line_count())
	if rows > 0 or wrap_lines > 0:
		h += 4.0 + (rows + wrap_lines) * 20.25
	var y := roundf(-h * 0.5)
	m_kick.visible = kick_on
	if kick_on:
		var kw := HK.text_w(m_kick)
		HK.place(m_kick, roundf(-(kw - 11.5 * 0.32) * 0.5), y, 16.1)
		y += 16.1
	var nw := HK.text_w(m_nm)
	HK.place(m_nm, roundf(-(nw - 30 * 0.12) * 0.5), y, 37.5)
	y += 37.5 + 4.0
	for r in m_rows:
		if r.row.visible:
			r.row.position = Vector2(roundf(-r.row.size.x * 0.5), y)
			y += 20.25
	if m_wrap.visible:
		m_wrap.size = Vector2(180, wrap_lines * 20.25)
		m_wrap.position = Vector2(-90, y + HK.line_baseline(m_wrap, 20.25) - HK.ascent(m_wrap))
	var gw := HK.text_w(m_gl)
	m_gl.size = Vector2(gw + 4, 140)
	m_gl.position = Vector2(roundf(-gw * 0.5), roundf(-140 * 0.52 + HK.line_baseline(m_gl, 140) - HK.ascent(m_gl)))


func _set_hover(i: int) -> void:
	if i == hover:
		return
	var old := hover
	hover = i
	if old >= 0:
		_style_slot(old)
	if i >= 0:
		_style_slot(i)
		_sfx("ui_move", 0.5)
	needle.visible = i >= 0
	if i >= 0:
		needle.rotation = i * PI / 4.0
	_show_mid(i)


# ---------------------------------------------------------------------------------------------------------------

func open_wheel(keep := false, by_finger := false) -> void:
	if open:
		return
	open = true
	finger = by_finger
	_offset = Vector2.ZERO
	_progress = 0.0
	_pointer.visible = finger
	_pointer.queue_redraw()
	hold = keep
	vx = 0.0
	vy = 0.0
	moved = false
	_shown = "~"
	relabel()
	_fill()
	hover = -2
	_set_hover(-1)
	visible = true
	_sfx("ui_open", 0.6)
	if practice_id != "":
		return
	# the world in slow motion underneath (web G.time.scale = min(scale, .12))
	var tm = G.sys("time")
	if tm and "scale" in tm:
		prev_scale = tm.scale
		tm.scale = minf(prev_scale, 0.12)
	else:
		prev_scale = Engine.time_scale
		Engine.time_scale = minf(prev_scale, 0.12)
	G.emit("wheel:open", null)


func _exit_tree() -> void:
	# a rebuilt UI must not leave the world in slow motion
	if open:
		close_wheel(false)


func close_wheel(commit := false) -> void:
	if not open:
		return
	open = false
	hold = false
	finger = false
	_pointer.visible = false
	if practice_id != "":
		if commit and hover >= 0:
			practice_id = slots[hover].id
			_sfx("ui_select", 0.8)
		return
	var tm = G.sys("time")
	if tm and "scale" in tm:
		if tm.scale <= 0.1201:
			tm.scale = prev_scale if prev_scale > 0.0 else 1.0
	elif Engine.time_scale <= 0.1201:
		Engine.time_scale = prev_scale if prev_scale > 0.0 else 1.0
	if commit and hover >= 0:
		var s: Dictionary = ui.model.spell_slots()[hover]
		if s.level > 0:
			if s.id != ui.model.selected_id():
				_select(s.id)
			_sfx("ui_select", 1.0)
		else:
			_sfx("ui_error", 0.6)
	G.emit("wheel:close", null)


## web model.js selectSpell: the spells system, else remember it in the save state and announce it
func _select(id: String) -> void:
	var sp = G.sys("spells")
	if sp and sp.has_method("select"):
		sp.select(id)
		return
	if ui.model.sample.has("selected"):
		ui.model.sample["selected"] = id
	else:
		var st: Dictionary = ui.model.state()
		if not st.is_empty():
			st["selectedSpell"] = id
	G.emit("spell:select", {"id": id})


func _sfx(id: String, vol: float) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(id, {"vol": vol})


## Also update on the release event: a flick can end before the next frame.
func touch_point(delta: Vector2) -> void:
	if not open:
		return
	vx = delta.x
	vy = delta.y
	_set_hover(posmod(roundi(atan2(vx, -vy) * 4.0 / PI), 8) if delta.length() >= 34.0 else -1)


# The anchor is the first upright fingertip, not the top of the wheel.
# A small neutral circle and a wider exit sector absorb finger tremor.
func move_finger(offset: Vector2) -> int:
	_offset = (offset * 1650.0).limit_length(234.0)
	var i := -1
	if offset.length() >= (0.046 if hover >= 0 else 0.066):
		var a := atan2(offset.x, -offset.y)
		i = posmod(roundi(a * 4.0 / PI), 8)
		if hover >= 0 and absf(angle_difference(hover*PI/4, a)) < 0.51:
			i = hover
		# Ease the star towards the centre of the chosen icon, leaving
		# the unsnapped offset in control of sector changes.
		_offset = _offset.lerp(Vector2.UP.rotated(i*PI/4) * R_SLOT, 0.38)
	_set_hover(i)
	_pointer.queue_redraw()
	return i


func set_finger_progress(value: float) -> void:
	_progress = value
	_pointer.queue_redraw()


func _draw_finger(ci: Control) -> void:
	var c := ci.size * 0.5
	if hover >= 0:
		var at := c + Vector2.UP.rotated(hover*PI/4.0) * R_SLOT
		ci.draw_arc(at, 52, 0, TAU, 64, Color("#ffe4aa73"), 1.5, true)
		if _progress > 0:
			ci.draw_arc(at, 52, -PI/2, -PI/2 + _progress*TAU, 64, Color("#92ffe4"), 4.5, true)
	var tip := c + _offset
	ci.draw_circle(tip, 9.0, Color("#11243dd9"), true, -1, true)
	ci.draw_arc(tip, 9, 0, TAU, 32, T.BRASS2, 1.4, true)
	U.star(ci, tip, 12, T.STAR)


func _input(e: InputEvent) -> void:
	if not open or not (e is InputEventMouseMotion):
		return
	if finger:
		get_viewport().set_input_as_handled()
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		vx += e.relative.x
		vy += e.relative.y
		var l := sqrt(vx * vx + vy * vy)
		if l > 150.0:
			vx *= 150.0 / l
			vy *= 150.0 / l
	else:
		var p: Vector2 = get_local_mouse_position() - size * 0.5
		vx = p.x
		vy = p.y
		moved = true
	# the camera stays put while choosing
	get_viewport().set_input_as_handled()


func update(_rdt: float) -> void:
	# the wheel slows the world clock, so it keeps its own real-time step
	var now := Time.get_ticks_usec()
	var rdt := clampf((now - _last_us) / 1e6, 0.0, 0.1) if _last_us > 0 else 0.016
	_last_us = now
	var inp = ui.input
	if practice_id != "":
		_animate(rdt)
		return
	if not inp.action_held("wheel"):
		_cancel_until_release = false
	if open and inp.cancel():
		_cancel_until_release = true
		close_wheel(false)
		inp.eat()
	var want: bool = not _cancel_until_release and G.mode == "play" and (hold or inp.action_held("wheel")) and ui.modals.is_empty()
	if want and not open:
		open_wheel()
	elif not want and open:
		close_wheel(not finger and G.mode == "play")
	_animate(rdt)
	if not open or finger:
		return
	var h := hover
	if inp.using_pad and inp.right_stick.length_squared() > 0.26:
		vx = inp.right_stick.x * 108.0
		vy = inp.right_stick.y * 108.0
	if sqrt(vx * vx + vy * vy) > 34.0:
		var a := atan2(vx, -vy)
		h = posmod(int(roundf(a / (PI / 4.0))), 8)
	for i in 8:
		if inp.action_pressed(EL_ACTIONS[i]):
			h = i
			vx = sin(i * PI / 4.0) * 150.0 * 0.6
			vy = -cos(i * PI / 4.0) * 150.0 * 0.6
	_set_hover(h)


func _animate(rdt: float) -> void:
	var k := HK.tw(on_k, 1.0 if open else 0.0, 0.14, rdt)
	if k != on_k:
		on_k = k
		modulate.a = k
		visible = k > 0.0
	var dk := HK.tw(disc_k, 1.0 if open else 0.0, 0.26, rdt)
	if dk != disc_k:
		disc_k = dk
		_apply_disc()
	if not visible:
		return
	for e in slots:
		if e.k != e.kt:
			e.k = move_toward(e.k, e.kt, rdt / 0.14)
			e.n.scale = Vector2.ONE * lerpf(1.0, 1.18, HK.ease_back(e.k, 2.0) if e.kt > 0.0 else HK.ease(e.k))


func _apply_disc() -> void:
	# scale(whs * .86) rotate(−10°) → scale(whs), cubic-bezier(.2,.9,.2,1.25)
	var e := HK.ease_back(disc_k, 1.4) if open else HK.ease(disc_k)
	disc.scale = Vector2.ONE * whs * lerpf(0.86, 1.0, e)
	disc.rotation = deg_to_rad(lerpf(-10.0, 0.0, e))


func _draw_ring(ci: Control) -> void:
	var c := ci.size * 0.5
	# .wh-ring: radial-gradient(circle …) over the 362u half diagonal — a clear middle (.3) to 143u, then the night band
	ci.draw_circle(c, 143.0, T.rgba(10, 15, 32, 0.3), true, -1.0, true)
	var c0 := T.rgba(14, 20, 42, 0.84)
	var c1 := T.rgba(22, 30, 58, 0.88)
	var n := 96
	var r0 := 144.8
	var r1 := 256.0
	var cm := c0.lerp(c1, (r1 - r0) / (260.6 - r0))
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		ci.draw_polygon(PackedVector2Array([c + d0 * 143.0, c + d1 * 143.0, c + d1 * r1, c + d0 * r1]), PackedColorArray([c0, c0, cm, cm]))
	# inset 1.2u hairline at the rim
	ci.draw_arc(c, r1 - 0.6, 0, TAU, 160, T.rgba(236, 217, 164, 0.45), 1.2, true)
	# ::before — the inner circle (inset 153u → r 103u): a 1.2u brass ring with a faint glow outward
	for i in 4:
		ci.draw_arc(c, 103.0 + 1.2 + 3.0 + i * 5.0, 0, TAU, 128, T.rgba(236, 217, 164, 0.05 - i * 0.01), 6.0, true)
	ci.draw_arc(c, 103.6, 0, TAU, 128, T.rgba(236, 217, 164, 0.5), 1.2, true)
	# ::after — the astrolabe (inset −24u → 560u), brass at .5
	U.mask(ci, "astrolabe", c, Vector2(560, 560), T.a(T.BRASS2, 0.5))


# ---------------------------------------------------------------------------------------------------------------

## gallery "wheel": open with water hovered (held open)
func gallery(scene: String) -> bool:
	if scene != "wheel":
		return false
	open_wheel(true)
	vx = sin(PI / 4.0) * 90.0
	vy = -cos(PI / 4.0) * 90.0
	return true
