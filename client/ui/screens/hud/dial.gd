extends Control
## HUD spell dial (web hud.js .hud-spell / .hud-trio / .hud-sp.main / .hud-dango): the selected magic as a night
## medallion (84u) with the brass gauge ring (「契」) and the astrolabe round it, the cooldown sweep, the 「蓄能」 badge
## top-right (gold when the gauge is full and she can gather light, with the ultimate key bobbing above); every magic as a glyph pip on an
## arc above-left (unknown: a faint dot; the selected pip larger with its element's glow); the name and mana cost under
## it; to the left the chip of the food she would eat next, with the heal key, and above it the paper birds once she
## knows them (their ring runs down while they are out, then the pause). Bottom-right corner: right 30u, bottom 24u.
## It rests (.62) after 9 s without a swap, a charge or a fight.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const HK = preload("res://ui/screens/hud/hk.gd")

const S := 84.0
const TRIO := Vector2(-84, -110)          # trio top-left from the anchor (margin-bottom 26u)
const ULT_Y := -62.0                      # the crown's call, clear of the spells that stand round the medallion
const LOCKED := Color("#8a7d70")
const GLOW := [[1.5, 0.12], [1.25, 0.2]]   # icon drop-shadow(0 0 7u sc) as two enlarged faint copies

var ui
var trio: Control
var main: Control
var halo_box: Control
var icon_draw: Control
var ring: Control
var kei: Control
var kei_box: Control
var kei_lb: Label
var ult: Control
var ult_key
var ult_lb: Label
var ult_hold: Label
var cap: Control
var cap_name: Label
var cap_cost_ic: Control
var cap_cost: Label
var pips: Array = []
var pips_root: Control
var food: Control
var food_box: Control
var food_ic: Control
var food_num: Label
var food_key
var food_w := 0.0
var birds: Control
var birds_box: Control
var birds_ic: Control
var birds_ring: Control
var birds_hold: Label
var birds_key
var _birds_out := -1.0
var _birds_wait := -1.0

var sc := LOCKED
var sel_icon := "lock"
var dry := false
var cd := 0.0
var cd_a := 0.0
var gauge := -1.0
var g_ready := false
var _t := 0.0
var _swap := 1.0
var swapped := false                      # set on a swap; the HUD clears it (wakes the dial)
# change detection (no per-frame strings)
var _sel_idx := -2
var _mask := -1
var _name := ""
var _cost := -1.0
var _known := 0
var _last_sel := "~"
var _dg := -1
var _food_ic := ""
var _food_hop := 1.0
var _slot_frame := -100
var _held := 0                            # which keys must be held (bit 0 the gauge's, bit 1 the birds'): a new craft changes that
var slots: Array = []


func build(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ---- the next bite ----
	food = Control.new()
	food.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(food)
	food_box = MvBox.make(food, "glass_chip", Rect2(), {"radius": Vector4.ONE * 15.0})
	food_ic = U.icon(food, "dango", 22, T.STAR)
	food_ic.pivot_offset = Vector2(11, 11)
	food_num = U.label(food, "0", "display", 14, T.STAR, 700, 0, true, 1.0)
	food_key = U.keycap(food, "", true)
	# ---- the paper birds ----
	birds = Control.new()
	birds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	birds.visible = false
	add_child(birds)
	birds_box = MvBox.make(birds, "glass_chip", Rect2(), {"radius": Vector4.ONE * 15.0})
	birds_ic = U.icon(birds, "shikigami", 19, T.STAR)
	birds_ring = U.drawer(birds, Rect2(0, 0, 30, 30), _draw_birds)
	birds_hold = U.tlabel(birds, "client.arts.hold", {}, "body", 12, T.STAR, 500, 0.02, true, 1.0)
	birds_key = U.keycap(birds, "", true)
	# ---- trio ----
	trio = Control.new()
	trio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trio.position = TRIO
	trio.size = Vector2(S, S)
	add_child(trio)
	pips_root = Control.new()
	pips_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trio.add_child(pips_root)
	for i in 8:
		var a := deg_to_rad(162.0 + i * (124.0 / 7.0))
		var p := Control.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.size = Vector2(22, 22)
		p.pivot_offset = Vector2(11, 11)
		p.position = Vector2(42, 42) + Vector2(cos(a), sin(a)) * 66.0 - Vector2(11, 11)
		var b := MvBox.make(p, "coin", Rect2(0, 0, 22, 22), {"out_a": Vector2.ZERO, "ring_a": Vector2(0, 1), "ring_a_c": T.rgba(236, 217, 164, 0.4),
			"sh_off": Vector2(0, 1), "sh_blur": 4.0, "sh_c": T.rgba(0, 0, 0, 0.45)})
		var dot := U.drawer(p, Rect2(0, 0, 22, 22), func(ci): ci.draw_circle(Vector2(11, 11), 11, T.rgba(236, 217, 164, 0.55), true, -1.0, true))
		var ic := U.icon(p, "lock", 12, T.STAR)
		ic.position = Vector2(5, 5)
		pips_root.add_child(p)
		pips.append({"p": p, "box": b, "dot": dot, "ic": ic, "id": "", "on": null, "sel": null, "k": 0.0, "kt": 0.36})
	# ---- the medallion ----
	main = Control.new()
	main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.size = Vector2(S, S)
	main.pivot_offset = Vector2(S, S) * 0.5
	trio.add_child(main)
	MvBox.make(main, "medallion", Rect2(0, 0, S, S))
	halo_box = MvBox.make(main, "", Rect2(10, 10, 64, 64), {"radius": Vector4.ONE * 32.0, "fill_kind": 2, "fill0": T.a(LOCKED, 0.3),
		"fill1": T.a(LOCKED, 0.0), "fill_end": 0.7, "rad_center": Vector2(0.5, 0.5), "rad_size": Vector2(0.5, 0.5)})
	icon_draw = U.drawer(main, Rect2(0, 0, S, S), _draw_icon)
	ring = U.drawer(main, Rect2(-14, -14, S + 28, S + 28), _draw_ring)
	kei = Control.new()
	kei.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kei.position = Vector2(S + 8 - 26, -8)
	kei.size = Vector2(26, 26)
	main.add_child(kei)
	kei_box = MvBox.make(kei, "coin", Rect2(0, 0, 26, 26), {"out_a": Vector2(0, 1.2), "out_a_c": T.BRASS2, "sh_off": Vector2(0, 1), "sh_blur": 4.0})
	kei_lb = U.tlabel(kei, "ui.hud.gauge", {}, "display", 12, T.BRASS2, 700, 0, false, 1.0)
	ult = Control.new()
	ult.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ult.visible = false
	main.add_child(ult)
	ult_hold = U.tlabel(ult, "client.arts.hold", {}, "body", 12, T.BRASS2, 500, 0.02, true, 1.0)
	ult_key = U.keycap(ult, "", true)
	ult_lb = U.tlabel(ult, "ui.hud.gaugeReady", {}, "display", 12.5, T.BRASS2, 600, 0.12, true, 1.0)
	# ---- the caption ----
	cap = Control.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trio.add_child(cap)
	cap_name = U.label(cap, "", "display", 14, T.STAR, 700, 0.1, true, 1.0)
	cap_cost_ic = U.icon(cap, "spirit", 11.5, Color("#a9cfff"))
	cap_cost = U.label(cap, "", "display", 11.5, Color("#a9cfff"), 600, 0.02, true, 1.0)
	relabel()


func relabel() -> void:
	food_key.set_text(ui.input.key_label("heal"))
	ult_key.set_text(ui.input.key_label("ultimate"))
	HK.place(kei_lb, roundf((26 - HK.text_w(kei_lb)) * 0.5), 0, 26)
	ult_hold.visible = ui.touch == null and ui.model.by_holding("ultimate")
	var x := HK.place(ult_hold, 0, 0, 22) + 5 if ult_hold.visible else 0.0
	ult_key.position = Vector2(x, 2)
	x += ult_key.size.x + 6
	var w: float = x + HK.place(ult_lb, x, 0, 22)
	ult.size = Vector2(w, 22)
	ult.position = Vector2(roundf(S * 0.5 - w * 0.5), ULT_Y)
	_dg = -1
	_sel_idx = -2
	_layout_food()
	birds_key.set_text(ui.input.key_label("summon"))
	birds_hold.visible = ui.touch == null and ui.model.by_holding("summon")
	x = 33.0
	if birds_hold.visible:
		x += HK.place(birds_hold, x, 0, 30) + 5
	birds_key.visible = ui.touch == null
	birds_key.position = Vector2(x, 6)
	birds.size = Vector2(x + birds_key.size.x + 6 if ui.touch == null else 30.0, 30)
	birds_box.size = birds.size
	birds_ic.position = Vector2(5.5, 5.5)
	birds.position = Vector2(TRIO.x - 62 - birds.size.x, -30 - 30 - 37)


func _layout_food() -> void:
	var nw := HK.place(food_num, 7 + 20 + 6, 0, 30)
	var kx := 7 + 20 + 6 + nw + 6
	food_key.position = Vector2(kx, 6)
	food_w = kx + food_key.size.x + 6
	food_ic.position = Vector2(6, 4)
	food.size = Vector2(food_w, 30)
	food_box.size = food.size
	# margin-bottom 30u, then the 62u gap to the trio
	food.position = Vector2(TRIO.x - 62 - food_w, -30 - 30)


## once per frame; returns the selected slot (or {}) for the crosshair's colour, and the known count via `known`
func update(rdt: float, v: Dictionary) -> Dictionary:
	_t += rdt
	var model = ui.model
	if slots.is_empty() or ui.frame - _slot_frame >= 12:
		_slot_frame = ui.frame
		slots = model.spell_slots()
		var held := (1 if model.by_holding("ultimate") else 0) | (2 if model.by_holding("summon") else 0)
		if held != _held:
			_held = held
			relabel()
	var sel: String = model.selected_id()
	var known := 0
	var sel_idx := -1
	var mask := 0
	for i in slots.size():
		if slots[i].level > 0:
			known += 1
			mask |= 1 << i
		if slots[i].id == sel:
			sel_idx = i
	if sel_idx >= 0 and slots[sel_idx].level <= 0:
		sel_idx = -1
	_known = known
	var s: Dictionary = slots[sel_idx] if sel_idx >= 0 else {}
	var nm: String = s.get("name", "")
	var cost: float = s.get("cost", 0.0)
	if sel_idx != _sel_idx or mask != _mask or nm != _name or cost != _cost:
		_sel_idx = sel_idx
		_mask = mask
		_name = nm
		_cost = cost
		_restyle(s, known)
		var sid: String = s.get("id", "")
		if _last_sel != "~" and sid != _last_sel:
			_swap = 0.0
			swapped = true
		_last_sel = sid
	# dry: not enough mana for the small form
	var is_dry: bool = not s.is_empty() and s.cost > 0 and v.mana < s.cost
	if is_dry != dry:
		dry = is_dry
		icon_draw.queue_redraw()
	# cooldown sweep
	var cdf := roundf(model.cooldown_left(s) * 60.0) / 60.0 if not s.is_empty() else 0.0
	var cda := HK.tw(cd_a, 1.0 if cdf > 0.0 else 0.0, 0.15, rdt)
	if cdf != cd or cda != cd_a:
		if cdf > 0.0:
			cd = cdf
		cd_a = cda
		icon_draw.queue_redraw()
	# the gauge ring; g_ready only once she holds 金环 (play-test)
	var g := roundf(model.gauge() * 200.0) / 200.0
	var rd: bool = g >= 0.999 and model.ability("kinkan")
	if g != gauge or rd != g_ready or rd:
		gauge = g
		if rd != g_ready:
			g_ready = rd
			kei_box.set_skin("" if rd else "coin", _kei_ready() if rd else {"out_a": Vector2(0, 1.2), "out_a_c": T.BRASS2, "sh_off": Vector2(0, 1), "sh_blur": 4.0})
			kei_lb.add_theme_color_override("font_color", T.INK if rd else T.BRASS2)
			ult.visible = rd
		ring.queue_redraw()
	if g_ready:
		ult.position.y = ULT_Y + 3.0 * (0.5 - 0.5 * cos(_t / 1.0 * TAU))
	# swap: from scale .75, −25°, overshooting back (.3 s)
	if _swap < 1.0:
		_swap = minf(1.0, _swap + rdt / 0.3)
		var e := HK.ease_back(_swap, 2.2)
		main.scale = Vector2.ONE * lerpf(0.75, 1.0, e)
		main.rotation = deg_to_rad(lerpf(-25.0, 0.0, e))
	# pips ease (.25 s)
	for pp in pips:
		if pp.k != pp.kt:
			pp.k = move_toward(pp.k, pp.kt, rdt / 0.25 * 1.2)
			pp.p.scale = Vector2.ONE * pp.k
	# the next bite: another food takes the chip with a small hop
	var fd: Dictionary = model.food()
	var dg: int = fd.n
	if dg != _dg or fd.icon != _food_ic:
		if fd.icon != _food_ic:
			if _food_ic != "":
				_food_hop = 0.0
			_food_ic = fd.icon
			food_ic.set_icon(fd.icon, T.STAR)
		_dg = dg
		food_num.text = str(dg)
		_layout_food()
		food.modulate.a = 0.5 if dg <= 0 else 1.0
	var bd: Dictionary = model.birds()
	if bd.known != birds.visible:
		birds.visible = bd.known
		relabel()
	if bd.known:
		var left := roundf(bd.out * 90.0) / 90.0
		var pause := roundf(bd.wait * 48.0) / 48.0
		if left != _birds_out or pause != _birds_wait:
			_birds_out = left
			_birds_wait = pause
			birds_ic.modulate.a = 1.0 if left > 0.0 or pause <= 0.0 else 0.45
			birds_ring.queue_redraw()
	if _food_hop < 1.0:
		_food_hop = minf(1.0, _food_hop + rdt / 0.32)
		food_ic.scale = Vector2.ONE * lerpf(0.6, 1.0, HK.ease_back(_food_hop, 2.4))
	return s


## .hud-spell.rest: opacity .62 (.8 s)
func set_rest(on: bool, rdt: float) -> void:
	modulate.a = move_toward(modulate.a, 0.62 if on else 1.0, rdt * 0.38 / 0.8)


func known() -> int:
	return _known


func _kei_ready() -> Dictionary:
	return {"radius": Vector4.ONE * 13.0, "fill_kind": 1, "fill0": Color("#fff3cf"), "fill1": T.BRASS, "fill_angle": 180.0,
		"out_a": Vector2(0, 1.2), "out_a_c": T.BRASS2, "sh_off": Vector2(0, 1), "sh_blur": 4.0, "sh_c": T.rgba(0, 0, 0, 0.5)}


func _restyle(s: Dictionary, known: int) -> void:
	if not s.is_empty():
		sel_icon = s.id
		sc = s.color
	else:
		sel_icon = "lock"
		sc = LOCKED
	halo_box.set_param("fill0", T.a(sc, 0.3))
	halo_box.set_param("fill1", T.a(sc, 0.0))
	icon_draw.queue_redraw()
	for i in pips.size():
		var pp: Dictionary = pips[i]
		var sl: Dictionary = slots[i] if i < slots.size() else {}
		var on: bool = not sl.is_empty() and sl.level > 0
		var is_sel: bool = i == _sel_idx
		if pp.on != on or pp.sel != is_sel or (on and pp.id != sl.id):
			pp.on = on
			pp.sel = is_sel
			pp.box.visible = on
			pp.dot.visible = not on
			pp.ic.visible = on
			if on:
				pp.id = sl.id
				var col: Color = sl.color
				pp.ic.set_icon(sl.id, T.a(col, 0.9))
				if is_sel:
					pp.box.set_param("ring_a", Vector2(0, 1.5))
					pp.box.set_param("ring_a_c", col)
					pp.box.set_param("sh2_off", Vector2.ZERO)
					pp.box.set_param("sh2_blur", 9.0)
					pp.box.set_param("sh2_c", T.a(col, 0.8))
				else:
					pp.box.set_param("ring_a", Vector2(0, 1))
					pp.box.set_param("ring_a_c", T.rgba(236, 217, 164, 0.4))
					pp.box.set_param("sh2_c", Color(0, 0, 0, 0))
			pp.kt = (1.2 if is_sel else 1.0) if on else 0.36
	pips_root.visible = known >= 2
	# the caption: the name and the small form's mana cost; dim "未习得" / "尚无魔法" otherwise
	if not s.is_empty():
		U.style_label(cap_name, "display", 14, T.STAR, 700, 0.1, true, 1.0)
		cap_name.text = s.name
		cap.modulate.a = 1.0
		cap_cost.text = str(int(s.cost))
	else:
		U.style_label(cap_name, "display", 13, T.STAR, 700, 0.08, true, 1.0)
		cap_name.text = U.t("ui.hud.locked" if known > 0 else "ui.hud.noSpell")
		cap.modulate.a = 0.75
	var show_cost: bool = not s.is_empty() and s.cost > 0
	cap_cost_ic.visible = show_cost
	cap_cost.visible = show_cost
	var nw := HK.text_w(cap_name)
	var cw := (8 + 11.5 + 2 + HK.text_w(cap_cost)) if show_cost else 0.0
	var w := nw + cw
	var x := roundf(S * 0.5 - w * 0.5)
	cap.position = Vector2(0, S + 26 - 20)
	HK.place(cap_name, x, 0, 20)
	if show_cost:
		cap_cost_ic.position = Vector2(x + nw + 8, 4.5)
		HK.place(cap_cost, x + nw + 8 + 11.5 + 2, 0, 20)


## Their stay as a gold ring that runs down; then the pause before they can be called again, thin and pale.
func _draw_birds(ci: Control) -> void:
	var c := Vector2(15, 15)
	if _birds_out > 0.0:
		ci.draw_arc(c, 13.0, -PI * 0.5, -PI * 0.5 + TAU * _birds_out, 40, T.BRASS2, 2.2, true)
	elif _birds_wait > 0.0:
		ci.draw_arc(c, 13.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - _birds_wait), 40, T.rgba(236, 217, 164, 0.4), 1.4, true)


func _draw_icon(ci: Control) -> void:
	var c := Vector2(S, S) * 0.5
	var a := 0.4 if dry else 1.0
	if not dry and sel_icon != "lock":
		# drop-shadow(0 0 7u sc)
		for k in GLOW:
			var s: float = 40.0 * k[0]
			ci.draw_texture_rect(MvArt.icon(sel_icon, s, Color.WHITE), Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, T.a(sc, k[1]))
	ci.draw_texture_rect(MvArt.icon(sel_icon, 40, Color.WHITE), Rect2(c - Vector2(20, 20), Vector2(40, 40)), false, T.a(sc, a))
	# the cooldown sweep: a dark pie from the top, clockwise
	if cd_a > 0.001 and cd > 0.0:
		var n := maxi(3, int(48 * cd))
		var pts := PackedVector2Array([c])
		for i in n + 1:
			var ang := -PI * 0.5 + TAU * cd * i / n
			pts.append(c + Vector2(cos(ang), sin(ang)) * 42.0)
		ci.draw_colored_polygon(pts, T.rgba(6, 8, 18, 0.72 * cd_a))


func _draw_ring(ci: Control) -> void:
	var c := ci.size * 0.5
	# the gauge ring (r 47u, from the top clockwise), a faint full track
	ci.draw_arc(c, 47, 0, TAU, 96, T.rgba(236, 217, 164, 0.2), 1.6, true)
	if gauge > 0.0:
		var glow := T.rgba(236, 217, 164, 0.6)
		var w := 3.2
		if g_ready:
			var p := 0.5 - 0.5 * cos(_t / 1.1 * TAU)
			HK.glow_arc(ci, c, 47, -PI * 0.5, -PI * 0.5 + TAU * gauge, w + 2.0 * p, T.rgba(255, 191, 98, 0.35 * p), T.rgba(255, 191, 98, 0.5 * p), 12.0 * p)
			glow = T.rgba(236, 217, 164, 0.6 + 0.4 * p)
		HK.glow_arc(ci, c, 47, -PI * 0.5, -PI * 0.5 + TAU * gauge, w, T.BRASS2, glow, 2.0)
	# ::after — the astrolabe round it (inset −14u → 112u), brass at .4
	U.mask(ci, "astrolabe", c, Vector2(112, 112), T.a(T.BRASS2, 0.4))
