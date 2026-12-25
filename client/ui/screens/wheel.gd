extends Control
## The 灵诀 wheel (web `src/ui/wheel.js`): hold the `wheel` action, flick the mouse toward one of the eight elements,
## release to select. The world runs in slow motion (time scale .12) underneath; G.mode stays "play"; while it is up
## it eats mouse motion (the camera holds still) and the player should ignore attack / cast (read ui.wheel_open).
## Look: an instrument cut out of paper: a round sheet (512u) with ticks and rays drawn with the pen; eight rounds of
## paper (78u) at 182u, each with its element's wash, its number and its name in ink; what she has not learnt is only
## pencilled in, with a lock. The one pointed at grows, its wash in full strength, in a crimson ring; a small crimson
## hand on the round in the middle points at it, and the middle names it with its forms and mana costs.
## Keys 1–8 pick a slot directly. API: open (bool), open_wheel(hold := false), close_wheel(commit := false), update(rdt).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const HK = preload("res://ui/screens/hud/hk.gd")

const R_SLOT := 182.0
const SLOT := 78.0
const EL_ACTIONS := ["el1", "el2", "el3", "el4", "el5", "el6", "el7", "el8"]
const HUB := 101.0              # radius of the round in the middle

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
var moved := false
var _cancel_until_release := false
var _shown := "~"
var _last_us := 0

var bg: Control
var disc: Control
var ring: Control
var needle: Control
var mid: Control
var m_wash: Control
var _wash_el := ""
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
	bg = MvBox.make(self, "", Rect2(), {"fill_kind": 2, "fill0": T.a(T.NIGHT0, 0.18), "fill1": T.a(T.NIGHT0, 0.30),
		"fill2": T.a(T.NIGHT0, 0.46), "fill_mid": 0.38, "rad_center": Vector2(0.5, 0.5), "rad_size": Vector2(0.7, 0.7)})
	disc = Control.new()
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(disc)
	MvBox.make(disc, "paper_flat", Rect2(-256, -256, 512, 512), {"radius": Vector4.ONE * 256.0, "hand": 0.7, "inner": 40.0,
		"ring_a": Vector2(6.0, 1.5), "ring_a_c": T.a(T.INK, 0.72), "ring_b": Vector2(10.0, 0.8), "ring_b_c": T.a(T.INK, 0.5), "sh_blur": 22.0})
	ring = U.drawer(disc, Rect2(-256, -256, 512, 512), _draw_ring)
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
	# the hand sits under the round, so that only its point shows
	needle = U.drawer(mid, Rect2(-16, -132, 32, 132), func(ci):
		var p := PackedVector2Array([Vector2(16, 3), Vector2(29, 38), Vector2(16, 33), Vector2(3, 38)])
		var sh := PackedVector2Array()
		for q in p:
			sh.append(q + Vector2(1.0, 2.0))
		ci.draw_colored_polygon(sh, T.a(T.INK, 0.3))
		ci.draw_colored_polygon(p, T.WINE)
		p.append(p[0])
		ci.draw_polyline(p, T.a(T.INK, 0.8), 1.1, true))
	needle.pivot_offset = Vector2(16, 132)
	needle.visible = false
	MvBox.make(mid, "medallion", Rect2(-HUB, -HUB, HUB * 2, HUB * 2), {"radius": Vector4.ONE * HUB, "ring_a": Vector2(4.5, 1.3), "ring_b": Vector2(8.5, 0.7), "sh_blur": 9.0})
	m_wash = U.drawer(mid, Rect2(-88, -88, 176, 176), func(ci):
		if _wash_el != "":
			ci.draw_texture_rect(MvArt.painting("blot_" + _wash_el), Rect2(Vector2.ZERO, ci.size), false, Color(1, 1, 1, 0.30)))
	m_kick = U.label(mid, "", "display", 11.5, T.WINE, 600, 0.32, false, 1.4)
	m_nm = U.label(mid, "", "display", 30, T.INK, 700, 0.12, false, 1.25)
	for r in 2:
		var row := Control.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid.add_child(row)
		var lb := U.label(row, "", "body", 13.5, T.INK2, 400, 0.04, false, 1.5)
		var ic := U.icon(row, "spirit", 13, T.EL_WASH.water)
		var n := U.label(row, "", "display", 13.5, T.EL_WASH.water, 600, 0.04, false, 1.5)
		m_rows.append({"row": row, "lb": lb, "ic": ic, "n": n})
	m_wrap = U.label(mid, "", "body", 13.5, T.INK2, 400, 0.04, false, 1.5)
	U.wrap(m_wrap, TextServer.AUTOWRAP_WORD_SMART)
	m_wrap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_slot(i: int) -> Dictionary:
	var a := i * PI / 4.0
	var n := Control.new()
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.size = Vector2(SLOT, SLOT)
	n.pivot_offset = Vector2(SLOT, SLOT) * 0.5
	n.position = Vector2(sin(a) * R_SLOT, -cos(a) * R_SLOT) - Vector2(SLOT, SLOT) * 0.5
	disc.add_child(n)
	var e := {"n": n, "k": 0.0, "kt": 0.0, "id": "", "locked": true, "cur": false, "on": false}
	e.box = MvBox.make(n, "medallion", Rect2(0, 0, SLOT, SLOT), {"ring_a": Vector2(0.4, 1.2), "ring_b": Vector2.ZERO, "sh_off": Vector2(0, 2), "sh_blur": 6.0})
	e.ic_draw = U.drawer(n, Rect2(0, 0, SLOT, SLOT), func(ci): _draw_slot(ci, e))
	e.nm = U.label(n, "", "display", 14, T.INK, 600, 0.12, false, 1.3)
	e.num = U.label(n, str(i + 1), "display", 12, T.INK2, 600, 0.0, false, 1.0)
	e.num.position = Vector2(-3, -1)
	e.num.visible = ui.touch == null
	var lk := MvBox.make(n, "coin", Rect2(SLOT + 1 - 26, SLOT - 26, 26, 26), {"out_a": Vector2(0, 0.9), "out_a_c": T.a(T.INK2, 0.8), "ring_a": Vector2.ZERO, "sh_blur": 2.5})
	var li := U.icon(lk, "lock", 14, T.INK2)
	li.position = Vector2(6, 6)
	e.lk = lk
	return e


## A learnt spell: its wash on the paper and its sign in the same colour, deeper. The rest: a circle in pencil.
func _draw_slot(ci: Control, e: Dictionary) -> void:
	var c := Vector2(SLOT, SLOT) * 0.5
	var at := Rect2(c - Vector2(19, 19), Vector2(38, 38))
	if e.locked:
		for i in 18:
			var a := TAU * i / 18.0
			D_.arc(ci, c, SLOT * 0.5 - 3.0, a, a + TAU / 18.0 * 0.62, 1.1, T.a(T.INK3, 0.85))
		ci.draw_texture_rect(MvArt.icon(e.id if e.id != "" else "lock", 38, Color.WHITE), at, false, T.a(T.INK3, 0.6))
		return
	var on: bool = e.on
	var d := SLOT * (1.0 if on else 0.9)
	for coat in (2 if on else 1):
		ci.draw_texture_rect(MvArt.painting("blot_" + e.id), Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)), false, Color(1, 1, 1, 0.95 if on else 0.5))
	var ink: Color = T.EL_WASH.get(e.id, T.INK2)
	ink = T.PARCH if on else ink.darkened(0.30)
	if on:
		ci.draw_texture_rect(MvArt.icon(e.id, 38, Color.WHITE), Rect2(at.position + Vector2(0.6, 1.6), at.size), false, T.a(T.INK, 0.5))
	ci.draw_texture_rect(MvArt.icon(e.id, 38, Color.WHITE), at, false, ink)
	if on:
		D_.arc(ci, c, SLOT * 0.5 + 1.0, -1.1, TAU - 1.0, 3.0, T.WINE)
	elif e.cur:
		D_.arc(ci, c, SLOT * 0.5 + 0.5, -0.8, TAU - 0.9, 2.2, T.INK)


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
		e.locked = s.level <= 0 and practice_id == ""
		e.cur = s.id == sel and not e.locked
		e.lk.visible = e.locked
		e.num.visible = not finger and ui.touch == null and not ui.input.using_pad
		e.nm.text = s.name if s.level > 0 else U.t("core.element." + s.id)
		_style_slot(i)


## `on`: the one she points at; while she points at none, the one she holds
func _style_slot(i: int) -> void:
	var e: Dictionary = slots[i]
	var hov: bool = i == hover
	e.on = not e.locked and (hov or (hover < 0 and e.cur))
	e.box.visible = not e.locked
	e.ic_draw.queue_redraw()
	var col: Color = T.WINE if hov or e.on else (T.a(T.INK2, 0.75) if e.locked else T.INK)
	U.style_label(e.nm, "display", 14, col, 500 if e.locked else 700, 0.12, false, 1.3)
	var w := HK.text_w(e.nm)
	# margin-right −.12em balances the letter-spacing
	HK.place(e.nm, roundf(SLOT * 0.5 - (w - 14 * 0.12) * 0.5), SLOT + (0.0 if i == 4 else 4.0), 18.2)      # the lowest keeps clear of the rim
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
	_wash_el = str(s.get("id", ""))
	m_wash.queue_redraw()
	if s.is_empty():
		m_kick.text = ""
		m_nm.text = U.t("ui.wheel.title")
	else:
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


func _set_hover(i: int) -> void:
	if i == hover:
		return
	hover = i
	for j in 8:
		_style_slot(j)
	if i >= 0:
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
	# the world in slow motion underneath (web G.time.scale = min(scale, .12)); a hit-stop or a slow beat it cuts into is over
	Engine.time_scale = 0.12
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
	Engine.time_scale = 1.0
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
		ci.draw_arc(at, 52, 0, TAU, 64, T.a(T.INK2, 0.5), 1.2, true)
		if _progress > 0:
			ci.draw_arc(at, 52, -PI/2, -PI/2 + _progress*TAU, 64, T.WINE, 4.5, true)
	var tip := c + _offset
	ci.draw_circle(tip, 10.0, T.PARCH, true, -1, true)
	ci.draw_circle(tip, 7.5, T.WINE, true, -1, true)
	ci.draw_arc(tip, 10, 0, TAU, 32, T.INK, 1.2, true)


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


## What the pen drew on the round sheet: a scale at the rim, a ray between any two spells, a dotted circle.
func _draw_ring(ci: Control) -> void:
	var c := ci.size * 0.5
	for i in 72:
		if i == 36:
			continue       # the lowest name stands there
		var d := Vector2.UP.rotated(TAU * i / 72.0)
		var big := i % 9 == 0
		ci.draw_line(c + d * 246.0, c + d * (240.0 if big else 242.5), T.a(T.INK, 0.8 if big else 0.55), 1.4 if big else 0.9, true)
	for i in 8:
		var d := Vector2.UP.rotated(TAU * (i + 0.5) / 8.0)
		D_.pen(ci, c + d * (HUB + 9.0), c + d * 226.0, 1.0, T.a(T.INK2, 0.5), 30.0)
		U.star(ci, c + d * 234.0, 9.0, T.a(T.INK2, 0.8), d.angle())
	for i in 96:
		var a := TAU * i / 96.0
		ci.draw_circle(c + Vector2.from_angle(a) * (HUB + 7.0), 0.75, T.a(T.INK2, 0.6), true, -1.0, true)


# ---------------------------------------------------------------------------------------------------------------

## gallery "wheel": open with water hovered (held open)
func gallery(scene: String) -> bool:
	if scene != "wheel":
		return false
	open_wheel(true)
	vx = sin(PI / 4.0) * 90.0
	vy = -cos(PI / 4.0) * 90.0
	return true
