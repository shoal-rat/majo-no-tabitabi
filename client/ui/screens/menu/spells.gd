extends Control
## 魔法簿 — the spellbook page (web `src/ui/menu.js` createSpells): the eight elements as night medallions with a brass
## ring (4 a row, two level pips, the held one sealed 诀), the arts as ivory coins (5 a row); the detail shows the
## spell, its level and its two forms (小式 / 大式) with their mana cost, or an art and the keys it is played with. One
## she does not have yet says where to look for it and how far she is (systems/spells/sources.gd); one she has never used
## says where it is wanted. Sources: ui.providers.spells (web shape), ui.model.spell_slots() / selected_id(), abilities
## from the save (charm and dodge are innate).
## Keys: ← → ↑ ↓ walk the two grids (the web's row mapping between them).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const K = preload("res://ui/screens/menu/kit.gd")

const Cords = preload("res://systems/knots/cords.gd")

const ARTS: Array[String] = ["charm", "dodge", "broom", "guard", "wings", "thread", "rewind", "shikigami", "kinkan"]
const INNATE := ["charm", "dodge"]
const EL_COLS := 4
const ART_COLS := 5

var ui
var menu
var sp: Dictionary
var scroller: ScrollContainer
var box: VBoxContainer
var cells: Array = []
var data: Array = []
var sel := 0


class Cell extends Control:
	const TOP := 7.0
	var art := false
	var locked := false
	var on := false
	var hover := false
	var level := 0
	var col := Color.WHITE
	var orb: Control
	var ic_name := ""
	var name_lb: Label
	var cur_seal: Control
	var od := 49.0
	var cord := false                       # a knot off her broom: drawn, not looked up

	func _init(is_art: bool, id: String, lv: int, nm: String, c: Color, is_cur: bool) -> void:
		art = is_art
		level = lv
		locked = lv <= 0
		col = c
		ic_name = id
		od = 41.0 if art else 49.0
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sk := {}
		if art:
			sk = {"radius": Vector4.ONE * 99, "fill_kind": 2, "fill0": Color("#fffaf0"), "fill1": Color("#e8dabb"), "rad_center": Vector2(0.5, 0.32),
				"rad_size": Vector2(0.7, 0.7), "out_a": Vector2(0, 1.2), "out_a_c": T.BRASS3, "sh_off": Vector2(0, 2), "sh_blur": 6.0, "sh_c": Color(0, 0, 0, 0.18)}
		else:
			sk = {"radius": Vector4.ONE * 99, "fill_kind": 2, "fill0": Color("#33467a"), "fill1": Color("#121a33"), "fill2": Color("#121a33"), "fill_mid": 0.72,
				"rad_center": Vector2(0.5, 0.32), "rad_size": Vector2(0.7, 0.7), "out_a": Vector2(0, 1.5), "out_a_c": T.BRASS,
				"out_b": Vector2(1.5, 2.0), "out_b_c": Color(246 / 255.0, 239 / 255.0, 224 / 255.0, 0.9), "out_c": Vector2(3.5, 1.0),
				"out_c_c": Color(122 / 255.0, 92 / 255.0, 46 / 255.0, 0.35), "sh_off": Vector2(0, 3), "sh_blur": 8.0, "sh_c": Color(0, 0, 0, 0.3)}
		if locked:
			# filter: grayscale(.7); opacity .55
			for k in ["fill0", "fill1", "fill2", "out_a_c"]:
				if sk.has(k):
					var cc: Color = sk[k]
					var g := cc.get_luminance()
					sk[k] = Color(lerpf(cc.r, g, 0.7), lerpf(cc.g, g, 0.7), lerpf(cc.b, g, 0.7), cc.a)
		orb = MvBox.new("", sk)
		add_child(orb)
		orb.size = Vector2(od, od)
		if locked:
			orb.modulate.a = 0.55
		var icd := U.drawer(orb, Rect2(0, 0, od, od), func(ci): _draw_icon(ci))
		icd.name = "ic"
		name_lb = U.label(self, nm, "display", 12.5 if art else 13.5, T.INK3 if locked else T.INK, 600, 0.04 if art else 0.08, false, 1.2)
		name_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if is_cur:
			cur_seal = U.seal(self, U.t("ui.seal.learned"), 20.0)
			cur_seal.lab.add_theme_font_size_override("font_size", 11)
		var h := TOP + od + 5.0 + name_lb.get_minimum_size().y + (12.0 if art and not locked else 17.0)
		custom_minimum_size = Vector2(0, h)
		mouse_entered.connect(func(): hover = true; queue_redraw())
		mouse_exited.connect(func(): hover = false; queue_redraw())
		resized.connect(_lay)

	func _lay() -> void:
		orb.position = Vector2(round((size.x - od) * 0.5), TOP)
		var ns := name_lb.get_minimum_size()
		name_lb.position = Vector2(0, TOP + od + 5)
		name_lb.size = Vector2(size.x, ns.y)
		if cur_seal:
			cur_seal.position = Vector2(size.x - 10 - 20, 4)
		queue_redraw()

	func _draw_icon(ci: Control) -> void:
		var s := 21.0 if art else 26.0
		var c := ci.size * 0.5
		if cord:
			Cords.draw(ci, ic_name, c, 13.5, col)
			return
		var ic_col := T.INK if art else (Color("#77728a") if locked else col)
		if not art and not locked:
			# drop-shadow(0 0 5u var(--sc)): a soft halo of the element colour
			var tg := MvArt.icon(ic_name, s * 1.3, Color.WHITE)
			ci.draw_texture_rect(tg, Rect2(c - Vector2(s, s) * 0.65, Vector2(s, s) * 1.3), false, T.a(col, 0.45))
		var tex := MvArt.icon(ic_name, s, Color.WHITE)
		ci.draw_texture_rect(tex, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, ic_col)

	func set_sel(v: bool) -> void:
		if on != v:
			on = v
			queue_redraw()

	func _draw() -> void:
		if on or hover:
			var sb := StyleBoxFlat.new()
			sb.anti_aliasing = true
			sb.set_corner_radius_all(6)
			sb.bg_color = Color("#bcd8cd") if on else Color("#bc944023")
			if on:
				sb.set_border_width_all(1)
				sb.border_color = Color("#347475")
			draw_style_box(sb, Rect2(Vector2.ZERO, size))
		# the pips: two 8u stars (elements); a locked art shows one dim pip
		var y := TOP + od + 5.0 + name_lb.get_minimum_size().y + 8.0
		if not art:
			var x0 := size.x * 0.5 - 5.5
			D_.star(self, Vector2(x0, y), 8.0, T.BRASS3 if level >= 1 else Color(42 / 255.0, 36 / 255.0, 30 / 255.0, 0.18))
			D_.star(self, Vector2(x0 + 11.0, y), 8.0, T.BRASS3 if level >= 2 else Color(42 / 255.0, 36 / 255.0, 30 / 255.0, 0.18))
		elif locked:
			D_.star(self, Vector2(size.x * 0.5, y), 8.0, Color(42 / 255.0, 36 / 255.0, 30 / 255.0, 0.18))


func setup(u, m) -> void:
	ui = u
	menu = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp = K.split(self, 440.0)
	var sc := K.scroll(sp.list)
	scroller = sc[0]
	box = sc[1]
	K.full(scroller)


func show_page() -> void:
	var held := T.ELEMENTS.find(ui.model.selected_id())
	if held >= 0:
		sel = held
	render()


func _gather() -> Array:
	var prov := K.provider(ui, "spells")
	var slots: Array = ui.model.spell_slots()
	var out := []
	for i in T.ELEMENTS.size():
		var id: String = T.ELEMENTS[i]
		var p = null
		for x in prov:
			if x is Dictionary and x.get("id") == id:
				p = x
				break
		if p == null:
			for x in prov:
				if x is Dictionary and x.get("element") == id:
					p = x
					break
		var s: Dictionary = slots[i]
		var pv: Dictionary = p if p is Dictionary else {}
		var lv = pv.get("level")
		out.append({"kind": "el", "id": id, "level": int(lv) if (lv is int or lv is float) else int(s.level),
			"name": str(pv.get("name", "")) if str(pv.get("name", "")) != "" else s.name,
			"desc": str(pv.get("desc", "")) if str(pv.get("desc", "")) != "" else s.desc,
			"small": _form_name(pv.get("small"), s.small), "big": _form_name(pv.get("big"), s.big), "cost": s.cost, "cost_big": s.cost_big})
	var ab: Dictionary = ui.model.state().get("abilities", {})
	if ui.model.sample.has("abilities"):
		ab = ui.model.sample.abilities
	for id in ARTS:
		var p = null
		for x in prov:
			if x is Dictionary and x.get("id") == id:
				p = x
				break
		var pv: Dictionary = p if p is Dictionary else {}
		var known: bool = INNATE.has(id) or bool(ab.get(id, false)) or int(pv.get("level", 0)) > 0
		out.append({"kind": "art", "id": id, "level": 1 if known else 0,
			"name": str(pv.get("name", "")) if str(pv.get("name", "")) != "" else G.t("ui.spells.art." + id + ".name"),
			"desc": str(pv.get("desc", "")) if str(pv.get("desc", "")) != "" else G.t("ui.spells.art." + id + ".desc")})
	var knots = G.sys("knots")
	for id: String in (knots.ids if knots else []):         # the knots she owns; they are changed at a fire
		if knots.has(id):
			out.append({"kind": "knot", "id": id, "level": 1, "name": G.t("knots.%s.name" % id), "desc": G.t("knots.%s.does" % id), "on": knots.on(id)})
	return out


static func _form_name(v, d: String) -> String:
	if v is Dictionary:
		return str(v.get("name", d))
	if v is String and v != "":
		return v
	return d


func render() -> void:
	data = _gather()
	K.clear(box)
	cells.clear()
	var any_known := false
	for s in data:
		if s.kind == "el" and s.level > 0:
			any_known = true
	var held: String = ui.model.selected_id()
	K.gap(box, 2)
	K.head(box, G.t("ui.spells.elements"))
	K.gap(box, 6)
	var g1 := GridContainer.new()
	g1.columns = EL_COLS
	g1.mouse_filter = Control.MOUSE_FILTER_PASS
	g1.add_theme_constant_override("h_separation", 10)
	g1.add_theme_constant_override("v_separation", 2)
	box.add_child(g1)
	for s in data:
		if s.kind != "el":
			continue
		var nm: String = s.name if s.level > 0 else G.t("core.element." + s.id)
		var c := Cell.new(false, s.id, s.level, nm, T.EL_COLOR.get(s.id, Color.WHITE), s.id == held)
		g1.add_child(c)
		cells.append(c)
	K.gap(box, 2)
	K.head(box, G.t("ui.spells.arts"))
	K.gap(box, 6)
	var g2 := GridContainer.new()
	g2.columns = ART_COLS
	g2.mouse_filter = Control.MOUSE_FILTER_PASS
	g2.add_theme_constant_override("h_separation", 4)
	g2.add_theme_constant_override("v_separation", 2)
	box.add_child(g2)
	for s in data:
		if s.kind != "art":
			continue
		var c := Cell.new(true, s.id, s.level, s.name, T.INK, false)
		g2.add_child(c)
		cells.append(c)
	var knots = G.sys("knots")
	if data.any(func(s): return s.kind == "knot"):
		K.gap(box, 2)
		K.head(box, G.t("knots.section"))
		K.gap(box, 6)
		var g3 := GridContainer.new()
		g3.columns = ART_COLS
		g3.mouse_filter = Control.MOUSE_FILTER_PASS
		g3.add_theme_constant_override("h_separation", 4)
		g3.add_theme_constant_override("v_separation", 2)
		box.add_child(g3)
		for s in data:
			if s.kind == "knot":
				var c := Cell.new(true, s.id, 1, s.name, knots.tint(s.id), s.on)
				c.cord = true
				if c.cur_seal:
					c.cur_seal.lab.text = G.t("knots.seal")
				g3.add_child(c)
				cells.append(c)
	for i in cells.size():
		var idx := i
		cells[i].gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_set_sel(idx, true))
	var has_any: bool = not K.provider(ui, "spells").is_empty() or not ui.model.state().get("spells", {}).is_empty()
	if not any_known and not has_any:
		K.gap(box, 14)
		K.kick(box, [G.t("ui.spells.emptySub")])
	_set_sel(mini(sel, cells.size() - 1), false, true)


func _set_sel(i: int, mouse := false, quiet := false) -> void:
	if cells.is_empty():
		return
	i = clampi(i, 0, cells.size() - 1)
	if i != sel and not quiet:
		K.sfx("ui_move", 0.45)
	sel = i
	for j in cells.size():
		cells[j].set_sel(j == i)
	if not mouse:
		U.reveal.call_deferred(scroller, cells[i])
	_detail(i)


func _detail(i: int) -> void:
	var flow: Control = sp.det
	K.free_ghost(flow)
	K.clear(flow)
	var s: Dictionary = data[i]
	var v := K.det_flow(flow)
	if s.kind == "knot":
		_knot(v, s)
		return
	var gk: String = "ui.glyph." + str(s.id)
	if G.has_text(gk):
		K.ghost(flow, G.t(gk))
	else:
		K.ghost(flow, s.id, true)
	var held: String = ui.model.selected_id()
	var parts := [G.t("ui.spells.elements" if s.kind == "el" else "ui.spells.arts")]
	if s.kind == "el":
		parts.append(G.t("core.element." + s.id))
		if s.id == held:
			parts.append(K.seal(null, G.t("ui.seal.learned")))
	K.kick(v, parts)
	var locked: bool = s.level <= 0
	K.big(v, G.t("ui.spells.lockedName") if locked and s.kind == "el" else str(s.name))
	if s.kind == "el":
		K.kick(v, [G.t("ui.spells.level%d" % clampi(s.level, 0, 2))])
	var src = G.sys("spells").sources if G.sys("spells") else null
	var sourced: bool = src != null and src.ARTS.has(s.id)
	var desc := G.t("ui.spells.lockedDesc") if locked and s.kind == "el" else (str(s.desc) if str(s.get("desc", "")) != "" else G.t("ui.spells.el." + s.id))
	if sourced:
		desc = src.hint(s.id) if locked else (src.words(G.t("client.arts." + s.id + ".desc")) if s.kind == "art" else desc)
	K.txt(v, desc)
	if sourced and locked and G.has_text("client.arts." + s.id + ".count"):
		var p: Vector2i = src.progress(s.id)
		if p.x < p.y:
			K.kick(v, [G.t("client.arts." + s.id + ".count", {"n": p.x, "left": p.y - p.x})], 12)
	elif not locked and G.has_text("client.arts.keys." + s.id):
		_keys(v, src.words(G.t("client.arts.keys." + s.id)) if src else "")
	if sourced and not locked and not src.tried(s.id):
		K.txt(v, src.words(G.t("client.arts." + s.id + ".tip.task")), 10).add_theme_color_override("font_color", T.INK3)
	if s.kind == "el":
		K.gap(v, 16)
		var f := K.hbox(v, 18)
		_form(f, s, 1, "ui.spells.small", str(s.small), float(s.cost))
		_form(f, s, 2, "ui.spells.big", str(s.big), float(s.cost_big))
		if s.id == held:
			K.kick(v, [G.t("ui.spells.equipped")], 14)
		elif not locked:
			K.gap(v, 12)
			var use := U.button(K.hbox(v), G.t("client.ui.equip"), s.id, false, false, 16)
			use.set_sel(true)
			use.picked.connect(_equip.bind(i))


func _knot(v: Control, s: Dictionary) -> void:
	var knots = G.sys("knots")
	K.kick(v, [G.t("knots.section")] + ([G.t("knots.page.on")] if s.on else []))
	K.big(v, str(s.name))
	K.gap(v, 6)
	var pic := U.drawer(v, Rect2(0, 0, 150, 150), func(ci): Cords.draw(ci, s.id, Vector2(75, 75), 62.0, knots.tint(s.id)))
	pic.custom_minimum_size = Vector2(150, 150)
	K.txt(v, str(s.desc))
	_keys(v, G.t("knots.%s.how" % s.id, {"thread": ui.input.key_label("thread")}))
	K.txt(v, G.t("knots.page.at_fire"), 12).add_theme_color_override("font_color", T.INK3)


## How it is played: the art's keys as they are bound now, on a brass-washed slip.
func _keys(v: Control, text: String) -> void:
	if text == "":
		return
	K.gap(v, 14)
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pc.add_theme_stylebox_override("panel", _slip(8.0))
	v.add_child(pc)
	U.label(pc, text, "display", 13.5, T.INK, 600, 0.04, false, 1.5)


static func _slip(pad: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = K.br(0.07)
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(1)
	sb.border_color = K.br(0.3)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.anti_aliasing = true
	return sb


func _equip(i: int) -> void:
	if i < 0 or i >= data.size():
		return
	var s: Dictionary = data[i]
	if s.kind != "el" or s.level <= 0 or s.id == ui.model.selected_id():
		return
	var spells = G.sys("spells")
	if spells and spells.select(s.id):
		sel = i
		render()
		menu.refresh_hints()


## `.sp-form`: flex 1 (≤ 280u), padding 12u 16u, a brass-washed slip; off (not learned) at 40 %
func _form(parent: Control, s: Dictionary, lv: int, kk: String, nm: String, cost: float) -> void:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_theme_stylebox_override("panel", _slip(12.0))
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.custom_minimum_size.x = 0
	parent.add_child(pc)
	var on: bool = s.level >= lv
	if not on:
		pc.modulate.a = 0.4
	var v := K.vbox(pc)
	U.label(v, G.t(kk), "display", 11.5, T.BRASS3, 600, 0.24, false, 1.4)
	U.label(v, (nm if nm != "" else G.t(kk)) if on else G.t("ui.spells.lockedName"), "display", 17.0, T.INK, 600, 0.06, false, 1.5)
	if on and cost > 0.0:
		U.label(v, G.t("ui.spells.cost", {"n": int(cost) if cost == floorf(cost) else cost}), "display", 12.0, Color("#3d6fa8"), 600, 0.0, false, 1.4)


func keys(inp) -> void:
	if inp.confirm(false):
		_equip(sel)
		return
	# two grids: the elements (EL_COLS a row) then the arts (ART_COLS a row)
	var n_el := 0
	for s in data:
		if s.kind == "el":
			n_el += 1
	var n := cells.size()
	var el_last := int((n_el - 1) / EL_COLS) * EL_COLS
	if inp.L:
		_set_sel(sel - 1)
	if inp.R:
		_set_sel(sel + 1)
	if inp.U:
		if sel >= n_el + ART_COLS:
			_set_sel(sel - ART_COLS)
		elif sel >= n_el:
			_set_sel(mini(n_el - 1, el_last + int(floor(float((sel - n_el) * EL_COLS) / ART_COLS))))
		elif sel >= EL_COLS:
			_set_sel(sel - EL_COLS)
	if inp.D:
		if sel < n_el and sel + EL_COLS < n_el:
			_set_sel(sel + EL_COLS)
		elif sel < n_el:
			_set_sel(mini(n - 1, n_el + int(round(float((sel - el_last) * ART_COLS) / EL_COLS))))
		elif sel + ART_COLS < n:
			_set_sel(sel + ART_COLS)


func hints() -> Array:
	return [["ui.menu.hintMove", {"up": "↑ ↓", "down": "← →"}], ["client.ui.spellHint", {"key": ui.input.code_label("Enter")}]]
