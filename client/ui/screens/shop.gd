extends Control
## The shop (web `src/ui/shop.js`): a parchment counter under a hanging sign (a night plaque with a brass frame on two
## chains). Wares on the left, the chosen one on the right with what it does and a red 买下; the keeper's word for today,
## the purse and the keys at the foot. Buying presses a wax seal (购) onto the page and lights the next pip of an
## upgrade; too poor → the purse shakes and the line says how much is missing.
## open_shop(o) is awaitable (returns when the stall is left):
##   {title, items: [row], currency: Callable -> int, on_buy: Callable(id) -> bool, currency_icon ("stardust" | "moontear"),
##    refresh: Callable -> [row] (the rows after a purchase: prices, levels and portions move), remark: String,
##    news: Callable -> String (what the last bought news said, shown in place of the description)}
## A row: {id, name, desc, price, icon, owned (int | bool), max, level (true: owned / max are levels, drawn as pips),
##   next (what the next level gives), gives: [[icon, n], …] (what eating it brings), left (portions today), out,
##   out_text, says ("news" | "knot": what stands under the name comes from client.shop.<says>.today | told)}. Without refresh
##   the UI counts owned up itself; owned true with no max = sold out.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const FX = preload("res://ui/screens/foes.gd")
const CER = preload("res://ui/screens/ceremony.gd")

const SW := 940.0
const SH := 570.0
const PAD_X := 46.0
const LIST_W := 430.0
const BODY_Y := 50.0          # under the sign: −24u + 56u + 18u
const BODY_B := 488.0         # above the foot (570 − 24 − 36 − 12 − 10)
const SAY_H := 40.0           # the keeper's word under the list
const EASE := Vector4(0.2, 0.8, 0.2, 1.0)
const STAMP := Vector4(0.3, 1.5, 0.5, 1.0)
const ROW_SEL := Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.13)

signal _closed

var ui
var active = null     # the open stall (Dictionary) or null


func setup(u) -> void:
	ui = u


var is_open: bool:
	get: return active != null


func _sfx(id: String, vol := 1.0) -> void:
	CER.sfx(id, vol)


## a price: the currency pictogram + the number (display 600, ink)
func _price(parent: Node, n: int, fs: float, ifs: float, cur: String) -> HBoxContainer:
	var p := HBoxContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_constant_override("separation", 4)
	parent.add_child(p)
	var ic := U.icon(p, cur, ifs, T.BRASS3)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := U.label(p, str(n), "display", fs, T.INK, 600, 0.0, false, 1.0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.set_meta("lab", l)
	return p


func open_shop(o: Dictionary = {}) -> void:
	if active != null:
		_finish(active, false)
	var S := {"o": o, "cur": str(o.get("currency_icon", o.get("currencyIcon", "stardust"))), "sel": 0, "done": false,
		"t": 0.0, "out": -1.0, "shake": -1.0, "stamp_t": -1.0, "rows": [], "scroll": 0.0}
	S.items = o.get("items", []) if o.get("items") is Array else []
	S.pop = -1.0      # s since a pip was won
	active = S
	ui.enter_menu_mode()
	ui.prompt("")
	_build(S)
	S.modal = {"node": S.M, "update": func(rdt): _update(S, rdt), "relabel": func(): _hint(S)}
	ui.push_modal(S.modal)
	_sfx("ui_open", 0.7)
	await _closed


func _purse(S: Dictionary) -> int:
	var f = S.o.get("currency")
	if f is Callable and f.is_valid():
		var v = f.call()
		return int(v) if (v is int or v is float) else 0
	return ui.model.inv("stardust")


static func _owned(it: Dictionary) -> int:
	var v = it.get("owned", 0)
	if v is int or v is float:
		return int(v)
	return 1 if v else 0


static func _sold_out(it: Dictionary) -> bool:
	if it.has("out"):
		return bool(it.out)
	var mx = it.get("max")
	if mx is int or mx is float:
		return _owned(it) >= int(mx)
	return mx == null and it.get("owned") is bool and it.owned == true


## The small line under a name: the level (the pips stand before it), or how many she has and how many are left today.
static func _own_text(it: Dictionary) -> String:
	var mx = it.get("max")
	if it.get("level", false):
		return G.t("gameplay.shop.level", {"lv": _owned(it), "max": int(mx)})
	if it.has("says"):
		return G.t("client.shop.%s.%s" % [it.says, "told" if it.get("out", false) else "today"])
	var parts := PackedStringArray()
	if _owned(it) > 0:
		parts.append(G.t("ui.shop.ownedMax", {"n": _owned(it), "max": int(mx)}) if mx is int or mx is float
			else G.t("ui.shop.owned", {"n": _owned(it)}))
	if it.has("left"):
		parts.append(G.t("client.shop.left", {"n": int(it.left)}) if int(it.left) > 0 else G.t("client.shop.none"))
	return "　".join(parts)


## Level pips: small diamonds, the won ones filled; `pop` 0..1 is the newest one landing.
static func _pips(ci: CanvasItem, at: Vector2, n: int, mx: int, r: float, gap: float, pop := 1.0) -> void:
	for i in mx:
		var c := at + Vector2(r + i * gap, 0)
		var k := r * (lerpf(2.1, 1.0, pop) if i == n - 1 else 1.0)
		var quad := PackedVector2Array([c + Vector2(0, -k), c + Vector2(k * 0.78, 0), c + Vector2(0, k), c + Vector2(-k * 0.78, 0)])
		if i < n:
			ci.draw_colored_polygon(quad, T.BRASS3)
			ci.draw_colored_polygon(PackedVector2Array([quad[0], quad[1], c]), T.BRASS2)
		quad.append(quad[0])
		ci.draw_polyline(quad, T.a(T.BRASS3, 1.0 if i < n else 0.55), 1.0, true)


func _build(S: Dictionary) -> void:
	var M := CER._full(self)
	S.M = M
	# .modal backdrop: radial-gradient(ellipse at 50 % 45 %, rgba(10,14,32,.42), rgba(4,6,16,.8))
	S.bg = MvBox.make(M, "", Rect2(), {"fill_kind": 2, "fill0": Color(10 / 255.0, 14 / 255.0, 32 / 255.0, 0.42),
		"fill1": Color(4 / 255.0, 6 / 255.0, 16 / 255.0, 0.8), "rad_center": Vector2(0.5, 0.45), "rad_size": Vector2(0.5 * sqrt(2.0), 0.55 * sqrt(2.0))})
	S.bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sheet := Control.new()
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.size = Vector2(SW, SH)
	sheet.pivot_offset = sheet.size * 0.5
	M.add_child(sheet)
	S.sheet = sheet
	MvBox.make(sheet, "paper", Rect2(0, 0, SW, SH))
	_build_sign(S)
	# list
	S.list_clip = Control.new()
	S.list_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	S.list_clip.clip_contents = true
	S.list_clip.position = Vector2(PAD_X, BODY_Y)
	S.list_clip.size = Vector2(LIST_W, BODY_B - BODY_Y - (SAY_H if _said(S) != "" else 0.0))
	sheet.add_child(S.list_clip)
	S.list = Control.new()
	S.list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	S.list_clip.add_child(S.list)
	_fill(S)
	_build_say(S)
	# detail pane (its left hairline fades at both ends)
	S.det = Control.new()
	S.det.mouse_filter = Control.MOUSE_FILTER_IGNORE
	S.det.position = Vector2(PAD_X + LIST_W + 28.0, BODY_Y)
	S.det.size = Vector2(SW - PAD_X - (PAD_X + LIST_W + 28.0), BODY_B - BODY_Y)
	sheet.add_child(S.det)
	U.drawer(S.det, Rect2(Vector2.ZERO, S.det.size), func(ci):
		var h: float = ci.size.y
		var c := Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.35)
		U.vgrad(ci, Rect2(0, 0, 1, h * 0.12), T.a(c, 0.0), c)
		ci.draw_rect(Rect2(0, h * 0.12, 1, h * 0.76), c)
		U.vgrad(ci, Rect2(0, h * 0.88, 1, h * 0.12), c, T.a(c, 0.0)))
	S.det_body = Control.new()
	S.det_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	S.det_body.position = Vector2(30, 6)
	S.det_body.size = S.det.size - Vector2(30, 6)
	S.det.add_child(S.det_body)
	S.stamp = CER.seal(S.det, G.t("ui.seal.bought"), 74, 30, 6.0, 1.5)
	S.stamp.position = Vector2(S.det.size.x - 30 - 74, 20)
	S.stamp.modulate.a = 0.0
	_build_foot(S)
	M.resized.connect(func(): _layout(S))
	_layout(S)
	_paint_purse(S)
	_paint_rows(S)
	_select(S, 0, true)
	_apply(S)


func _fill(S: Dictionary) -> void:
	for r in S.rows:
		r.node.queue_free()
	S.rows = []
	var y := 0.0
	for i in S.items.size():
		var row := _build_row(S, i, y)
		y += row.h
		S.rows.append(row)
	S.list.size = Vector2(LIST_W, y)


static func _said(S: Dictionary) -> String:
	return str(S.o.get("remark", ""))


## The keeper's word for today, under the wares, between two small brass quotation strokes.
func _build_say(S: Dictionary) -> void:
	if _said(S) == "":
		return
	var top := BODY_B - SAY_H
	U.drawer(S.sheet, Rect2(PAD_X + 14.0, top + 4.0, LIST_W - 28.0, SAY_H - 4.0), func(ci):
		U.star(ci, Vector2(5, (SAY_H - 4.0) * 0.5), 8, T.a(T.BRASS3, 0.8)))
	var l := U.label(S.sheet, _said(S), "hand", 15.0, T.INK2, 400, 0.02, false, 1.3)
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = Vector2(PAD_X + 32.0, top + 4.0)
	l.size = Vector2(LIST_W - 46.0, SAY_H - 4.0)


func _build_sign(S: Dictionary) -> void:
	var sheet: Control = S.sheet
	var title := str(S.o.get("title", ""))
	if title == "":
		title = G.t("ui.shop.title")
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	for k in 2:
		var st := U.drawer(null, Rect2(), func(ci): U.star(ci, ci.size * 0.5, 10, T.BRASS2))
		st.custom_minimum_size = Vector2(10, 10)
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(st)
		if k == 0:
			var l := U.label(row, title, "display", 24, T.STAR, 600, 0.3, false, 1.0)
			l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
			l.add_theme_constant_override("shadow_offset_y", 2)
			l.add_theme_constant_override("shadow_outline_size", 4)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sheet.add_child(row)                 # its fonts come with the tree: measure it there
	var rs := row.get_combined_minimum_size()
	# the label's trailing .3em is eaten by margin-right −.3em, the second star's margin-left −.3em
	var w := maxf(340.0, rs.x + 108.0 - 24 * 0.3 * 2.0)
	var x0 := (SW - w) * 0.5
	# chains: 1.5u × 18u at 22 % from each side, brass fading in downwards
	U.drawer(sheet, Rect2(x0, -24 - 18, w, 18), func(ci):
		for fx in [0.22, 0.78]:
			U.vgrad(ci, Rect2(ci.size.x * fx - 0.75, 0, 1.5, 18), Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.0), T.BRASS2))
	MvBox.make(sheet, "", Rect2(x0, -24, w, 56), {"radius": Vector4.ONE * 6.0, "fill_kind": 1, "fill0": Color("#26355e"),
		"fill1": Color("#10172c"), "grain": "stars", "grain_mode": 2, "grain_px": 256.0,
		"glow_c": Color(92 / 255.0, 116 / 255.0, 190 / 255.0, 0.38), "glow_center": Vector2(0.5, 0.0), "glow_size": Vector2(0.8, 0.8), "glow_end": 0.7,
		"ring_a": Vector2(0, 1), "ring_a_c": T.HAIR2, "ring_b": Vector2(1, 3), "ring_b_c": Color("#131b33"),
		"ring_c": Vector2(4, 1), "ring_c_c": Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.32),
		"sh_off": Vector2(0, 8), "sh_blur": 18.0, "sh_c": Color(0, 0, 0, 0.35)})
	sheet.move_child(row, -1)
	row.size = rs
	row.position = Vector2((SW - rs.x + 24 * 0.3) * 0.5, -24 + (56 - rs.y) * 0.5)


func _build_row(S: Dictionary, i: int, y: float) -> Dictionary:
	var it: Dictionary = S.items[i]
	var r := {"i": i, "k": 0.0, "hover": 0.0, "poor": false, "out": false}
	var n := Control.new()
	n.mouse_filter = Control.MOUSE_FILTER_STOP
	n.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	S.list.add_child(n)
	r.node = n
	r.deco = U.drawer(n, Rect2(), func(ci): _draw_row(ci, r))
	r.ic = U.icon(n, str(it.get("icon", it.get("id", ""))), 24, T.INK)
	r.nm = U.label(n, str(it.get("name", "")), "display", 15.5, T.INK, 600, 0.04, false, 1.3)
	r.own = U.label(n, "", "body", 12, T.INK3, 400, 0.0, false, 1.0)
	r.pr = _price(n, int(it.get("price", 0)), 15, 14, S.cur)
	r.strike = U.drawer(r.pr, Rect2(), func(ci): ci.draw_rect(Rect2(18, ci.size.y * 0.55, ci.size.x - 18, 1.2), T.INK))
	r.strike.visible = false
	r.pips = U.drawer(n, Rect2(), func(ci):
		var row: Dictionary = S.items[r.i]
		_pips(ci, Vector2(1, ci.size.y * 0.5), _owned(row), int(row.get("max", 0)), 4.6, 13.0, _pop(S) if S.sel == r.i else 1.0))
	n.mouse_entered.connect(func():
		r.hover_on = true
		if S.sel != i:
			_select(S, i, false))
	n.mouse_exited.connect(func(): r.hover_on = false)
	n.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			n.accept_event()
			_select(S, i, true))   # a click picks the row; buying is the 买下 button (web navList onPick(i, mouse))
	r.y = y
	_layout_row(S, r)
	return r


func _layout_row(S: Dictionary, r: Dictionary) -> void:
	var it: Dictionary = S.items[r.i]
	r.own.text = _own_text(it)
	var pw := 13.0 * int(it.get("max", 0)) + 6.0 if it.get("level", false) else 0.0
	var nh: float = r.nm.get_minimum_size().y
	var oh: float = r.own.get_minimum_size().y if r.own.text != "" else 0.0
	r.own.visible = r.own.text != ""
	var ch := maxf(24.0, nh + oh)
	var h := ch + 14.0
	r.h = h
	r.node.position = Vector2(0, r.y)
	r.node.size = Vector2(LIST_W, h)
	r.deco.size = r.node.size
	r.ic.position = Vector2(18, (h - 24) * 0.5)
	var ps: Vector2 = r.pr.get_combined_minimum_size()
	r.pr.size = ps
	r.pr.position = Vector2(LIST_W - 14 - ps.x, (h - ps.y) * 0.5)
	r.strike.size = ps
	var tx := 18.0 + 24.0 + 12.0
	var tw: float = r.pr.position.x - 12.0 - tx
	var ty := (h - nh - oh) * 0.5
	r.nm.position = Vector2(tx, ty)
	r.nm.size = Vector2(tw, nh)
	r.own.position = Vector2(tx + pw, ty + nh)
	r.own.size = Vector2(tw - pw, oh)
	r.pips.position = Vector2(tx, ty + nh)
	r.pips.size = Vector2(pw, oh)
	r.pips.visible = pw > 0.0
	r.pips.queue_redraw()


func _draw_row(ci: Control, r: Dictionary) -> void:
	var w: float = ci.size.x
	var h: float = ci.size.y
	# the hairline under every row (14u in from each side)
	ci.draw_rect(Rect2(14, h - 1, w - 28, 1), Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.18))
	var hv: float = r.hover * 0.06
	var a: float = lerpf(hv, 0.13, r.k)
	if a > 0.002:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(148 / 255.0, 113 / 255.0, 47 / 255.0, a)
		sb.set_corner_radius_all(4)
		sb.anti_aliasing = true
		if r.k > 0.0:
			sb.border_color = Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.35 * r.k)
			sb.set_border_width_all(1)
		ci.draw_style_box(sb, Rect2(0, 0, w, h))
	if r.k > 0.01:
		U.star(ci, Vector2(4 + 4.5, h * 0.5), 9, T.a(T.BRASS3, r.k))


func _paint_rows(S: Dictionary) -> void:
	var money := _purse(S)
	for r in S.rows:
		var it: Dictionary = S.items[r.i]
		var poor: bool = money < int(it.get("price", 0))
		var out := _sold_out(it)
		r.poor = poor
		r.out = out
		r.pr.get_meta("lab").text = _price_text(it)
		r.pr.get_meta("lab").add_theme_color_override("font_color", T.WINE if poor else T.INK)
		r.strike.visible = out
		r.node.modulate.a = 0.45 if out else 1.0
		_layout_row(S, r)
	# rows can change height (the "已有" line): restack
	var y := 0.0
	for r in S.rows:
		r.y = y
		r.node.position.y = y
		y += r.h
	S.list.size = Vector2(LIST_W, y)


static func _price_text(it: Dictionary) -> String:
	return str(int(it.get("price", 0))) if int(it.get("price", 0)) > 0 else G.t("client.shop.free")


static func _pop(S: Dictionary) -> float:
	return 1.0 if S.pop < 0.0 else FX.tw(S.pop, 0.0, 0.42, STAMP)


func _select(S: Dictionary, i: int, quiet: bool) -> void:
	if S.rows.is_empty():
		_detail(S, -1)
		return
	i = posmod(i, S.rows.size())
	if i != S.sel and not quiet:
		_sfx("ui_move", 0.45)
	S.sel = i
	# keep the row in view (scrollIntoView nearest)
	var r: Dictionary = S.rows[i]
	var vh: float = S.list_clip.size.y
	if r.y < S.scroll:
		S.scroll = r.y
	elif r.y + r.h > S.scroll + vh:
		S.scroll = r.y + r.h - vh
	S.list.position.y = -S.scroll
	_detail(S, i)


func _detail(S: Dictionary, i: int) -> void:
	var D: Control = S.det_body
	for c in D.get_children():
		D.remove_child(c)
		c.queue_free()
	S.msg = null
	var W: float = D.size.x
	if i < 0 or i >= S.items.size():
		# .empty: the astrolabe ring, faint, and the line
		var e1 := U.tlabel(D, "ui.shop.empty", {}, "display", 19, T.INK, 600, 0.1, false, 1.5)
		var es := e1.get_minimum_size()
		var cy := D.size.y * 0.5
		U.mask_node(D, "astrolabe", Rect2((W - 92) * 0.5, cy - (92 + 6 + 10 + es.y) * 0.5, 92, 92), T.a(T.BRASS3, 0.32))
		e1.position = Vector2((W - es.x) * 0.5, cy - (92 + 6 + 10 + es.y) * 0.5 + 92 + 16)
		e1.size = es
		return
	var it: Dictionary = S.items[i]
	# the round picture: ivory disc, brass hairline, a cream ring and a faint brass one
	MvBox.make(D, "", Rect2(0, 0, 92, 92), {"radius": Vector4.ONE * 46.0, "fill_kind": 2, "fill0": Color("#fffaf0"), "fill1": Color("#eadcbe"),
		"rad_center": Vector2(0.5, 0.38), "rad_size": Vector2(0.81, 0.81), "out_a": Vector2(0, 1), "out_a_c": T.BRASS3,
		"out_b": Vector2(1, 4), "out_b_c": Color(246 / 255.0, 239 / 255.0, 224 / 255.0, 0.8), "out_c": Vector2(5, 1),
		"out_c_c": Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.3), "sh_off": Vector2(0, 4), "sh_blur": 10.0, "sh_c": Color(80 / 255.0, 60 / 255.0, 30 / 255.0, 0.15)})
	var ic := U.icon(D, str(it.get("icon", it.get("id", ""))), 52, T.INK)
	ic.position = Vector2(20, 20)
	var y := 92.0 + 14.0
	var nm := U.label(D, str(it.get("name", "")), "display", 25, T.INK, 700, 0.06, false, 1.3)
	nm.position = Vector2(0, y)
	nm.size = Vector2(W, nm.get_minimum_size().y)
	y += nm.size.y + 2.0
	var ot := _own_text(it)
	var levels: bool = it.get("level", false)
	if ot != "":
		var px := 0.0
		if levels:
			px = 16.0 * int(it.max) + 8.0
			S.big = U.drawer(D, Rect2(0, y, px, 18), func(ci): _pips(ci, Vector2(1, 9), _owned(it), int(it.max), 6.0, 16.0, _pop(S)))
		var ow := U.label(D, ot, "display", 12, T.BRASS3, 600, 0.08, false, 1.5)
		ow.position = Vector2(px, y)
		ow.size = Vector2(W - px, 18)
		y += 18.0
	y += 8.0
	y = _effects(D, it, y, W) + 4.0
	# the foot of the pane: [price · 买下] then the message line (20u, margin-top 8u)
	var msg_y: float = D.size.y - 20.0
	var act_h := 36.0
	var act_y := msg_y - 8.0 - act_h
	var told: String = str(S.o.news.call()) if it.get("out", false) and S.o.get("news") is Callable and it.get("says") == "news" else ""
	var ds := U.label(D, told if told != "" else str(it.get("desc", "")), "body", 15.5, T.INK2, 400, 0.03, false, 1.75)
	U.wrap(ds, TextServer.AUTOWRAP_WORD_SMART)
	ds.clip_text = true
	ds.position = Vector2(0, y)
	ds.size = Vector2(W, maxf(20.0, act_y - y))
	var act := HBoxContainer.new()
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	act.add_theme_constant_override("separation", 18)
	D.add_child(act)
	var out := _sold_out(it)
	if not out:
		var pr := _price(act, int(it.get("price", 0)), 20, 18, S.cur)
		pr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pr.get_meta("lab").text = _price_text(it)
		if _purse(S) < int(it.get("price", 0)):
			pr.get_meta("lab").add_theme_color_override("font_color", T.WINE)
	var b := U.button(act, str(it.get("out_text", G.t("ui.shop.soldOut"))) if out else G.t("ui.shop.buy"), "" if out else S.cur, false, true, 15)
	b.custom_minimum_size = b.size   # the widget sizes itself; tell the row
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if out:
		b.off = true
		b.modulate.a = 0.35
	else:
		b.picked.connect(func(): _buy(S, i))
		b.hovered.connect(func(): b.set_sel(true))
		b.mouse_exited.connect(func(): b.set_sel(false))
	act.position = Vector2(0, act_y)
	act.size = Vector2(W, act_h)
	S.msg = U.label(D, "", "body", 13.5, T.WINE, 400, 0.04, false, 1.5)
	S.msg.position = Vector2(0, msg_y)
	S.msg.size = Vector2(W, 20)


## What it does, as numbers: hearts and spirit for a meal; "最大体力 120 → 140" for the next level of an upgrade.
func _effects(D: Control, it: Dictionary, y: float, W: float) -> float:
	var gives: Array = it.get("gives", [])
	var next := str(it.get("next", ""))
	if gives.is_empty() and next == "":
		return y
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	D.add_child(row)
	row.position = Vector2(0, y)
	for g in gives:
		var ic := U.icon(row, str(g[0]), 16, T.WINE if g[0] == "heart" else T.MANA2)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var n := U.label(row, "+%d" % int(g[1]), "display", 15, T.INK, 600, 0.0, false, 1.3)
		n.custom_minimum_size.x = n.get_minimum_size().x + 10.0
	if next != "":
		U.label(row, next, "display", 15, T.INK, 600, 0.02, false, 1.3)
	row.size = Vector2(W, 22)
	return y + 26.0


func _build_foot(S: Dictionary) -> void:
	var sheet: Control = S.sheet
	var fy := BODY_B + 10.0
	U.drawer(sheet, Rect2(PAD_X, fy, SW - PAD_X * 2.0, 1), func(ci): ci.draw_rect(Rect2(0, 0, ci.size.x, 1), Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.25)))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	row.position = Vector2(PAD_X, fy + 12.0)
	row.size = Vector2(SW - PAD_X * 2.0, 36)
	sheet.add_child(row)
	S.purse_box = HBoxContainer.new()
	S.purse_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	S.purse_box.add_theme_constant_override("separation", 10)
	row.add_child(S.purse_box)
	var pl := U.tlabel(S.purse_box, "ui.shop.purse", {}, "display", 12, T.BRASS3, 600, 0.16, false, 1.0)
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	S.purse_pr = _price(S.purse_box, 0, 20, 14, S.cur)
	S.purse_pr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	S.hint = HBoxContainer.new()
	S.hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	S.hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	S.hint.alignment = BoxContainer.ALIGNMENT_END
	S.hint.add_theme_constant_override("separation", 0)
	row.add_child(S.hint)
	_hint(S)
	var leave := U.button(row, G.t("ui.shop.leave"), "resume", false, false, 15)
	leave.custom_minimum_size = leave.size
	leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leave.picked.connect(func(): _finish(S, true))
	leave.hovered.connect(func(): leave.set_sel(true))
	leave.mouse_exited.connect(func(): leave.set_sel(false))


func input_changed() -> void:
	if active != null:
		_hint(active)


func _hint(S: Dictionary) -> void:
	if ui.touch != null:
		return
	var inp = ui.input
	CER.fill_hint(S.hint, "ui.shop.hint", {"up": "↑", "down": "↓", "ok": inp.code_label("Enter") if inp else "Enter",
		"back": inp.code_label("Escape") if inp else "Esc"}, 12.5, T.INK2, 0.04, true, 3.0)
	S.hint.alignment = BoxContainer.ALIGNMENT_END


func _paint_purse(S: Dictionary) -> void:
	S.purse_pr.get_meta("lab").text = str(_purse(S))


func _layout(S: Dictionary) -> void:
	var s: Vector2 = S.M.size
	S.bg.position = Vector2.ZERO
	S.bg.size = s
	S.sheet.position = ((s - Vector2(SW, SH)) * 0.5).round()
	S.base_y = S.sheet.position.y


func _buy(S: Dictionary, i: int) -> void:
	if i < 0 or i >= S.items.size():
		return
	var it: Dictionary = S.items[i]
	if _sold_out(it):
		_sfx("ui_error", 0.6)
		return
	if _purse(S) < int(it.get("price", 0)):
		_poor(S)
		return
	var before := _owned(it)
	var ok := false
	var f = S.o.get("on_buy", S.o.get("onBuy"))
	if f is Callable and f.is_valid():
		ok = bool(f.call(str(it.get("id", ""))))
	if not ok:
		_poor(S)
		return
	var fresh = S.o.get("refresh")
	if fresh is Callable and fresh.is_valid():
		var n: int = S.items.size()
		S.items = fresh.call()
		if S.items.size() != n:
			_fill(S)
		i = mini(i, S.items.size() - 1)
	elif _owned(it) == before:
		it["owned"] = before + 1
	if it.get("level", false):
		S.pop = 0.0
		_sfx("levelup", 0.5)
	_sfx("buy")
	_sfx("ui_select", 0.6)
	ui.toast(G.t("ui.shop.bought", {"name": str(it.get("name", ""))}), {"icon": str(it.get("icon", it.get("id", ""))), "dur": 2.2})
	_paint_purse(S)
	_paint_rows(S)
	_detail(S, i)
	S.stamp_t = 0.0


func _poor(S: Dictionary) -> void:
	_sfx("ui_error", 0.7)
	if S.msg and S.sel < S.items.size():
		var short: int = int(S.items[S.sel].get("price", 0)) - _purse(S)
		S.msg.text = G.t("client.shop.short", {"n": short}) if short > 0 else G.t("ui.shop.poor")
	S.shake = 0.0


func _update(S: Dictionary, rdt: float) -> void:
	S.t += rdt
	var inp = ui.input
	if inp:
		if inp.cancel():
			_finish(S, true)
			inp.eat()
			return
		if not S.rows.is_empty():
			if inp.U:
				_select(S, S.sel - 1, false)
			if inp.D:
				_select(S, S.sel + 1, false)
			if inp.confirm(true):
				_buy(S, S.sel)
		inp.eat()
	_apply(S, rdt)


func _apply(S: Dictionary, rdt := 0.0) -> void:
	# open: backdrop .24 s, the sheet rises 8u and grows from .985 over .3 s
	var M: Control = S.M
	if S.out >= 0.0:
		M.modulate.a = 1.0 - clampf(S.out / 0.24, 0.0, 1.0)
	else:
		M.modulate.a = FX.tw(S.t, 0.0, 0.24)
	var k := FX.tw(S.t, 0.0, 0.3, EASE)
	S.sheet.scale = Vector2.ONE * lerpf(0.985, 1.0, k)
	S.sheet.position.y = S.get("base_y", S.sheet.position.y) + 8.0 * (1.0 - k)
	# rows: selection and hover washes (.15 s)
	for r in S.rows:
		var want: float = 1.0 if r.i == S.sel else 0.0
		var hv: float = 1.0 if r.get("hover_on", false) else 0.0
		if r.k != want or r.hover != hv:
			r.k = move_toward(r.k, want, rdt / 0.15) if rdt > 0.0 else want
			r.hover = move_toward(r.hover, hv, rdt / 0.15) if rdt > 0.0 else hv
			r.deco.queue_redraw()
	# the newly won pip lands from twice its size
	if S.pop >= 0.0:
		S.pop += rdt
		if S.pop > 0.5:
			S.pop = -1.0
		if S.sel < S.rows.size():
			S.rows[S.sel].pips.queue_redraw()
		if S.get("big") != null and is_instance_valid(S.big):
			S.big.queue_redraw()
	# purse shake: −6 5 −4 2 0 (u) over .4 s
	if S.shake >= 0.0:
		S.shake += rdt
		S.purse_box.position.x = FX.kf(S.shake / 0.4, [[0.0, 0.0], [0.2, -6.0], [0.4, 5.0], [0.6, -4.0], [0.8, 2.0], [1.0, 0.0]], Vector4(0.25, 0.1, 0.25, 1.0))
		if S.shake >= 0.4:
			S.shake = -1.0
			S.purse_box.position.x = 0.0
	# the 购 seal: pressed from 2.2× at −14° to 1× at −8° by 30 %, held, gone by 100 % (.9 s)
	if S.stamp_t >= 0.0:
		S.stamp_t += rdt
		var p: float = S.stamp_t / 0.9
		var st: Control = S.stamp
		st.modulate.a = FX.kf(p, [[0.0, 0.0], [0.3, 1.0], [0.75, 1.0], [1.0, 0.0]], STAMP)
		st.scale = Vector2.ONE * FX.kf(p, [[0.0, 2.2], [0.3, 1.0], [1.0, 1.0]], STAMP)
		st.rotation = deg_to_rad(FX.kf(p, [[0.0, -14.0], [0.3, -8.0], [1.0, -8.0]], STAMP))
		if p >= 1.0:
			S.stamp_t = -1.0
			st.modulate.a = 0.0


func _finish(S: Dictionary, _gesture: bool) -> void:
	if S.done:
		return
	S.done = true
	if active == S:
		active = null
	ui.pop_modal(S.modal)
	S.modal.clear()  # The update and relabel closures both capture S.
	var M: Control = S.M
	M.mouse_filter = Control.MOUSE_FILTER_IGNORE
	S.out = 0.0
	var tw := M.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_method(func(v): S.out = v; _apply(S), 0.0, 0.26, 0.26)
	tw.tween_callback(M.queue_free)
	_sfx("ui_close", 0.6)
	ui.leave_menu_mode()
	_closed.emit()


# ---------------------------------------------------------------------------------------------------------------
# gallery: the web capture's stall (first row selected)

func gallery(scene: String) -> bool:
	if scene != "shop":
		return false
	var items := []
	for d in [["dango", 12, 2, -1], ["grilled_fish", 12, 0, 3], ["sun_tea", 18, 1, 0]]:
		var it := {"id": d[0], "name": G.t("gameplay.item.%s.name" % d[0]), "desc": G.t("gameplay.item.%s.desc" % d[0]), "price": d[1],
			"icon": d[0], "owned": d[2], "gives": [["heart", 30]]}
		if d[3] >= 0:
			it["left"] = d[3]
			it["out"] = d[3] == 0
		items.append(it)
	for d in [["hp", "amulet", 2, 300, G.t("client.shop.next.hp", {"from": 140, "to": 160})], ["broom", "straw", 0, 100, G.t("client.shop.next.broom", {"from": 0, "to": 8})]]:
		items.append({"id": d[0], "name": G.t("gameplay.upgrade.%s.name" % d[0]), "desc": G.t("gameplay.upgrade.%s.desc" % d[0]),
			"price": d[3], "icon": d[1], "owned": d[2], "max": 5, "level": true, "next": d[4]})
	open_shop({"title": G.t("gameplay.shop.city_shop"), "items": items, "currency": func(): return 240, "remark": G.t("client.shop.city.day0")})
	return true
