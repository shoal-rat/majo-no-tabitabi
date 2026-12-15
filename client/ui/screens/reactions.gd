extends Control
## 元素交织 on screen (web `src/ui/reactions.js`): a callout where two elements meet (the name in the serif on a two-colour
## glass pill, the element pictograms, ×multiplier; fusions get their kind over it and a bigger pill), status marks over
## foes (wet / burning / frozen / shocked / muddy / chilled, each a glass coin with a draining ring), a toast on every
## first discovery, and the toasts announcing newly granted magic. The 元素笔记 journal page is the menu's (notes tab).
## Listens: element:combo, element:discovered, game:start (+ G.mode_changed → title clears the callouts).
## Reads G.sys("elements") (web G.elements): active reactors and statuses_of(r) → [{id, t}] (or the reactor's own
## burning / wet / … seconds). Callouts sit beside the foe's upper body (combo point 2.5 m lower), on the right of it
## near the left edge of the screen.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const FX = preload("res://ui/screens/foes.gd")

const MAX_CALLS := 7
const MAX_PIPS := 10
const PIP_SLOTS := 4
const CALL_DROP := 2.5
const STATUS_IDS := ["burning", "wet", "frozen", "shocked", "muddy", "chilled"]
const POP := [[0.0, 0.0], [0.1, 1.0], [0.72, 1.0], [1.0, 0.0]]
const SWELL := [[0.0, 0.55], [0.1, 1.14], [0.2, 1.0], [1.0, 0.96]]
const RISE := [[0.0, -0.5], [0.2, -0.5], [1.0, -0.9]]
const EASE := Vector4(0.2, 0.8, 0.2, 1.0)
const KIT := ["wind", "water", "fire", "ice", "thunder", "earth"]

var ui
var layer: Control
var combos: Dictionary = {}
var status_color := {}
var status_icon := {}
var status_full := {}
var calls: Array = []
var pips: Array = []
var _cand: Array = []
var _cd: PackedFloat32Array = PackedFloat32Array()
var _st_tmp: Array = []
var _st_list: Array = []
var _st_none: Array = []
var _pip_frame := 0
var pips_on := true            # web api.pips (a cutscene may switch the marks off)
# granted magic
var _snap = null
var _watch_t := 0.0
var _pending: Array = []
var _hero := Rect2()
var _used := 0
var _labels: Array[Rect2] = []
var _probe := {"x":0.0, "y":0.0, "d":0.0}
## gallery: callouts at fixed screen spots ({at: Vector2 fraction}), held at a point of the pop (0..1); fake pips
var hold_p := -1.0
var fake_pips: Array = []


func setup(u) -> void:
	ui = u
	var cat = G.data("elements.catalog", {})
	combos = FX.P(cat, ["COMBOS"], {})
	var rx = G.data("ui.reactions", {})
	for k in STATUS_IDS:
		status_color[k] = Color(str(FX.P(FX.P(rx, ["STATUS_COLOR"], {}), [k], "#ffffff")))
		status_icon[k] = str(FX.P(FX.P(rx, ["STATUS_ICON"], {}), [k], "water"))
		status_full[k] = float(FX.P(FX.P(rx, ["STATUS_FULL"], {}), [k], 5.0))
	layer = U.layer(self, "rx")
	layer.clip_contents = true
	_labels.resize(MAX_CALLS)
	for i in MAX_CALLS:
		calls.append(_build_call())
	for i in MAX_PIPS:
		pips.append(_build_pips())
	for j in 6:
		_st_tmp.append({"id": "", "t": 0.0})
	G.on("element:combo", func(e): _show_combo(e))
	G.on("element:discovered", func(e): _on_discovered(e))
	G.on("game:start", func(_e):
		_snap = null
		_pending.clear()
		_cand.clear()
		for k in calls:
			_kill(k))
	G.mode_changed.connect(func(m):
		if m == "title":
			for k in calls:
				_kill(k))


func _el_col(e: String) -> Color:
	return T.EL_COLOR.get(e, Color.WHITE)


func _name(id: String) -> String:
	return G.t("elements.combo." + id + ".name") if G.has_text("elements.combo." + id + ".name") else id


## css color-mix(in srgb, a 46%, rgba(14,20,40,.9)) (premultiplied)
static func _mix(a: Color) -> Color:
	var b := Color(14 / 255.0, 20 / 255.0, 40 / 255.0, 0.9)
	var al := 0.46 * a.a + 0.54 * b.a
	var c := (Color(a.r, a.g, a.b) * (0.46 * a.a) + Color(b.r, b.g, b.b) * (0.54 * b.a)) / al
	return Color(c.r, c.g, c.b, al)


# ---------------------------------------------------------------------------------------------------------------
# callouts

func _build_call() -> Dictionary:
	var node := Control.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.visible = false
	layer.add_child(node)
	var inn := Control.new()
	inn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(inn)
	var k := {"node": node, "inn": inn, "id": "", "live": false, "t0": 0.0, "life": 1.6, "pos": Vector3.ZERO,
		"w": 100.0, "h": 34.0, "big": false, "at": null, "lane":-1}
	k.bg = MvBox.make(inn, "", Rect2(), {"radius": Vector4.ONE * 18.0, "fill_kind": 1, "fill_angle": 90.0,
		"ring_a": Vector2(0, 1), "ring_a_c": Color(1, 247 / 255.0, 232 / 255.0, 0.4), "sh_off": Vector2(0, 4), "sh_blur": 12.0, "sh_c": Color(0, 0, 0, 0.3)})
	k.bg.modulate.a = 0.92
	k.icons = []
	for j in 3:
		var ic := U.icon(inn, "fire", 17, Color.WHITE)
		k.icons.append(ic)
	k.nm = U.label(inn, "", "display", 21, Color("#fffaf0"), 600, 0.1, true, 1.1)
	k.mu = U.label(inn, "", "display", 16, T.BRASS2, 700, 0.02, true, 1.0)
	k.kk = U.label(inn, "", "display", 11, T.BRASS2, 600, 0.32, true, 1.0)
	k.kk.modulate.a = 0.95
	return k


func _kill(k: Dictionary) -> void:
	k.live = false
	k.node.visible = false


func _show_combo(e) -> void:
	if e == null or G.mode != "play" and G.mode != "cutscene":
		return
	var pos = FX.P(e, ["pos"])
	if not (pos is Vector3) or FX.P(e, ["quiet"], false):
		return
	if str(FX.P(e, ["team"], "")) != "player":
		return
	var id := str(FX.P(e, ["id"], ""))
	var c = combos.get(id)
	if c == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(pos) > 70.0:
		return
	_open_call(id, c, pos, float(FX.P(e, ["mult"], 1.0)), bool(FX.P(e, ["big"], false)), null)


func _open_call(id: String, c: Dictionary, pos: Vector3, mult: float, big_ev: bool, at) -> void:
	var now: float = ui.real_time
	# the same reaction again close by: bump the live callout instead of stacking a new one
	var k = null
	for q in calls:
		if q.live and q.id == id and q.pos.distance_to(pos) < 6.0 and now - q.t0 < 0.9:
			k = q
			break
	if k == null:
		for q in calls:
			if not q.live:
				k = q
				break
	if k == null:
		k = calls[0]
		for q in calls:
			if q.t0 < k.t0:
				k = q
	var big: bool = bool(c.get("big", false)) or big_ev
	if not k.live or k.id != id:
		k.lane = -1
	k.id = id
	k.live = true
	k.t0 = now
	k.life = 2.3 if big else 1.6
	k.pos = pos
	k.at = at
	k.big = big
	var els: Array = c.get("els", [])
	var fs := 30.0 if big else 21.0
	var isz := 22.0 if big else 17.0
	var pad := Vector4(14, 7, 24, 8) if big else Vector4(10, 5, 16, 6)   # l t r b
	U.style_label(k.nm, "display", fs, Color("#fffaf0"), 600, 0.16 if big else 0.1, true, 1.1)
	U.style_label(k.mu, "display", 20.0 if big else 16.0, T.BRASS2, 700, 0.02, true, 1.0)
	k.nm.text = _name(id)
	k.mu.text = G.t("elements.ui.mult", {"m": _fmt_mult(mult)}) if mult > 1.01 else ""
	k.kk.text = G.t("elements.kind." + str(c.get("kind", ""))) if big else ""
	k.kk.visible = big
	var a := _el_col(els[0]) if els.size() > 0 else Color.WHITE
	var b := _el_col(els[1]) if els.size() > 1 else a
	k.bg.set_param("fill0", _mix(a))
	k.bg.set_param("fill1", _mix(b))
	# lay out: [icons gap 1u] 6u [name] 6u [mult +2u]
	var lh: float = k.nm.get_minimum_size().y
	var h: float = pad.y + maxf(lh, isz) + pad.w
	var x: float = pad.x
	for j in 3:
		var ic: Control = k.icons[j]
		ic.visible = j < els.size()
		if not ic.visible:
			continue
		ic.set_icon(str(els[j]), _el_col(str(els[j])))
		ic.units = isz
		ic.size = Vector2(isz, isz)
		ic.custom_minimum_size = ic.size
		ic.position = Vector2(x, (h - isz) * 0.5)
		x += isz + 1.0
	x += 6.0 - 1.0
	var ns: Vector2 = k.nm.get_minimum_size()
	k.nm.position = Vector2(x, (h - ns.y) * 0.5)
	k.nm.size = ns
	x += ns.x
	if k.mu.text != "":
		var ms: Vector2 = k.mu.get_minimum_size()
		x += 6.0 + 2.0
		k.mu.position = Vector2(x, (h - ms.y) * 0.5 + 1.0)
		k.mu.size = ms
		x += ms.x
	k.mu.visible = k.mu.text != ""
	var w: float = x + pad.z
	k.w = w
	k.h = h
	k.inn.size = Vector2(w, h)
	k.bg.position = Vector2(-4, 0)
	k.bg.size = Vector2(w + 8, h)
	if big:
		var ks: Vector2 = k.kk.get_minimum_size()
		k.kk.position = Vector2((w - ks.x) * 0.5, -15.0)
		k.kk.size = ks
	k.node.visible = false


static func _fmt_mult(m: float) -> String:
	var r := snappedf(m, 0.1)
	return str(int(r)) if is_equal_approx(r, roundf(r)) else ("%.1f" % r)


func _project(p: Vector3, cam: Camera3D, out: Dictionary) -> bool:
	if cam == null:
		return false
	var local := cam.global_transform.affine_inverse() * p
	if local.z > -0.4:
		return false
	out.d = -local.z
	var vs := cam.get_viewport().get_visible_rect().size
	var sp := cam.unproject_position(p)
	if absf(sp.x / vs.x * 2.0 - 1.0) > 1.2 or absf(sp.y / vs.y * 2.0 - 1.0) > 1.2:
		return false
	out.x = sp.x * size.x / vs.x
	out.y = sp.y * size.y / vs.y
	return true


var _pp := {"x": 0.0, "y": 0.0, "d": 0.0}


# Reserve the on-screen hat, body and sleeves. Use the same interpolated
# foot position as the rendered player, once per frame with live calls.
func _protect(cam: Camera3D) -> void:
	_hero = Rect2()
	var actor = G.sys("player")
	if actor == null or cam == null:
		return
	var foot: Vector3 = actor.visual_pos
	if not _project(foot + Vector3.UP*0.98,cam,_probe):
		return
	var centre := Vector2(_probe.x,_probe.y)
	var reach := size.y*0.17
	if _project(foot + Vector3.UP*1.98,cam,_probe):
		reach = clampf(centre.y - _probe.y, 26.0, size.y * 0.43)
	var extent := Vector2(reach * (1.01 if actor.state == "broom" else 0.68) + 10.0, reach*1.17+12.0)
	_hero = Rect2(centre - extent, extent * 2.0)


# Try either shoulder, then one row above or below. Protect the caster
# and prior labels. Keep the chosen side until a real obstruction occurs.
func _place(k: Dictionary, target: Vector2) -> Vector2:
	var span := Vector2(k.w*1.14 + 14.0, k.h*1.14 + (26.0 if k.big else 12.0))
	var right_first := target.x >= (_hero.get_center().x if _hero.has_area() else size.x*0.5)
	var best := Rect2()
	var lane := -1
	var cost := INF
	for slot in 8:
		var right := slot % 2 == 0
		var shift := 0.0 if slot < 2 else (-1.0 if slot < 4 else (1.0 if slot < 6 else -2.0))
		var x := target.x + 24.0 if right else target.x - 24.0 - span.x
		var y := target.y - span.y*0.5 + shift*span.y
		var origin := Vector2(clampf(x,12.0,maxf(12.,size.x-span.x-12.0)),clampf(y,76.0,maxf(76.,size.y-span.y-86.0)))
		var box := Rect2(origin,span)
		var loss := (0.0 if right == right_first else 4.0) + absf(shift)*11.0
		loss += 3.0 * (absf(origin.x-x) + absf(origin.y-y))
		if k.lane == slot:
			loss -= 10.0
		if _hero.intersects(box):
			loss += 460.0 + _hero.intersection(box).get_area()
		for j in _used:
			if _labels[j].intersects(box):
				loss += 320.0 + _labels[j].intersection(box).get_area()
		if loss < cost:
			cost = loss
			best = box
			lane = slot
	k.lane = lane
	_labels[_used] = best
	_used += 1
	return Vector2(best.position.x - 23.0 if lane % 2 == 0 else best.end.x + 23.0,
		best.get_center().y + (6.0 if k.big else 0.0))


func _update_calls(cam: Camera3D) -> void:
	_used = 0
	var now: float = ui.real_time
	for k in calls:
		if not k.live:
			continue
		var age: float = now - k.t0
		if hold_p >= 0.0 and k.at != null:
			age = hold_p * k.life
		if age > k.life:
			_kill(k)
			continue
		if k.at != null:
			_pp.x = k.at.x * size.x
			_pp.y = k.at.y * size.y
		elif not _project(k.pos - Vector3(0, CALL_DROP, 0), cam, _pp):
			k.node.visible = false
			continue
		k.node.visible = true
		var right: bool = _pp.x < size.x * 0.32
		var anchor := Vector2(_pp.x, _pp.y)
		if k.at == null:
			if _used == 0:
				_protect(cam)
			anchor = _place(k,anchor)
			right = k.lane % 2 == 0
		k.node.position = anchor.round()
		# rx-pop: opacity 0 → 1 (10 %) … 1 (72 %) → 0; scale .55 → 1.14 (10 %) → 1 (20 %) → .96; rises −50 % → −90 %
		var p: float = age / k.life
		var op := FX.kf(p, POP, EASE)
		var sc := FX.kf(p, SWELL, EASE)
		var ty := FX.kf(p, RISE, EASE)
		var inn: Control = k.inn
		inn.modulate.a = op
		inn.scale = Vector2(sc, sc)
		inn.pivot_offset = Vector2(0.0 if right else k.w, k.h * 0.5)
		inn.position = Vector2(30.0 if right else -k.w - 30.0, k.h * ty)


# ---------------------------------------------------------------------------------------------------------------
# status marks over foes

func _build_pips() -> Dictionary:
	var node := Control.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.visible = false
	layer.add_child(node)
	var p := {"node": node, "on": false, "slots": [], "n": 0, "sx": -1.0, "sy": -1.0, "sc": -1.0}
	for j in PIP_SLOTS:
		var q := {"id": "", "k": -1.0, "col": Color.WHITE}
		q.s = U.drawer(node, Rect2(j * 25.0, 0, 22, 22), func(ci): _draw_pip(ci, q))
		q.s.visible = false
		q.ic = U.icon(q.s, "water", 13, Color.WHITE)
		q.ic.position = Vector2(4.5, 4.5)
		p.slots.append(q)
	return p


func _draw_pip(ci: Control, q: Dictionary) -> void:
	var c := Vector2(11, 11)
	var col: Color = q.col
	if q.id == "frozen":
		# box-shadow 0 0 8u 1u rgba(185,238,255,.55)
		FX.glow(ci, c, 12.0, 8.0, Color(185 / 255.0, 238 / 255.0, 1, 0.55))
	# radial-gradient(circle, rgba(14,20,40,.88) 0 58%, transparent 60%) — % of the corner distance (15.6u)
	ci.draw_circle(c, 9.1, Color(14 / 255.0, 20 / 255.0, 40 / 255.0, 0.88), true, -1.0, true)
	# the ring (60 % … the edge): conic, the status colour for k·360° from the top, faint white for the rest
	var r := (9.35 + 11.0) * 0.5
	var w := 11.0 - 9.35
	var k: float = q.k
	ci.draw_arc(c, r, -PI * 0.5 + TAU * k, -PI * 0.5 + TAU, 48, Color(1, 1, 1, 0.14), w, true)
	if k > 0.0:
		ci.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * k, maxi(4, int(48 * k)), col, w, true)
	# drop-shadow 0 0 2u var(--sc) on the pictogram
	FX.glow(ci, c, 5.0, 5.0, T.a(col, 0.35))


## the reactor's statuses: elements.statuses_of(r) → [{id, t}], else its own burning / wet / … seconds (into _st_tmp)
func _statuses(E, r) -> Array:
	if E != null and E.has_method("statuses_of"):
		var l = E.statuses_of(r)
		return l if l is Array else _st_none
	_st_list.clear()
	for id in STATUS_IDS:
		var v := FX.N(r, [id], 0.0)
		if v > 0.0 and _st_list.size() < _st_tmp.size():
			var q: Dictionary = _st_tmp[_st_list.size()]
			q.id = id
			q.t = v
			_st_list.append(q)
	return _st_list


func _gather(E, cam: Camera3D) -> void:
	_cand.clear()
	_cd.resize(0)
	var player = G.sys("player")
	var cp: Vector3 = cam.global_position if cam else Vector3.ZERO
	for r in FX.P(E, ["active"], []):
		if FX.P(r, ["dead"], false):
			continue
		var owner = FX.P(r, ["owner"])
		if (owner != null and player != null and is_same(owner, player)) or str(FX.P(r, ["team"], "")) == "player":
			continue
		if not (FX.P(r, ["living"], false) or str(FX.P(r, ["kind"], "")) == "creature"):
			continue
		var any := false
		for id in STATUS_IDS:
			var v = FX.P(r, [id], false)
			if v is bool and v or (v is float or v is int) and v > 0:
				any = true
				break
		if not any:
			continue
		var rp = FX._pos(r)
		if rp == null:
			continue
		var d: float = rp.distance_to(cp) if cam else 0.0
		if d > 40.0:
			continue
		_cand.append(r)
		_cd.append(d)
	# the MAX_PIPS nearest
	var n := mini(MAX_PIPS, _cand.size())
	for i in n:
		var best := i
		for j in range(i + 1, _cand.size()):
			if _cd[j] < _cd[best]:
				best = j
		if best != i:
			var tr = _cand[i]
			_cand[i] = _cand[best]
			_cand[best] = tr
			var td := _cd[i]
			_cd[i] = _cd[best]
			_cd[best] = td
	if _cand.size() > n:
		_cand.resize(n)


func _update_pips(cam: Camera3D) -> void:
	var E = G.sys("elements")
	var fake := not fake_pips.is_empty()
	if not fake and (not pips_on or E == null or G.mode == "title" or cam == null):
		for p in pips:
			if p.on:
				p.on = false
				p.node.visible = false
		return
	if not fake:
		_pip_frame += 1
		if (_pip_frame & 1) == 0 or _cand.is_empty():
			_gather(E, cam)
	var foes = ui.scr("foes")
	for i in MAX_PIPS:
		var p: Dictionary = pips[i]
		var ok := false
		var list: Array = []
		var sx := 0.0
		var sy := 0.0
		var dist := 12.0
		var owner = null
		if fake:
			if i < fake_pips.size():
				ok = true
				list = fake_pips[i].list
				sx = fake_pips[i].at.x * size.x
				sy = fake_pips[i].at.y * size.y
				dist = float(fake_pips[i].get("depth", 12.0))
		elif i < _cand.size():
			var r = _cand[i]
			var rp = FX._pos(r)
			if rp != null and not FX.P(r, ["dead"], false):
				var y0 := FX.N(r, ["y0"], rp.y)
				if _project(Vector3(rp.x, y0 + FX.N(r, ["height"], 1.6) + 1.05, rp.z), cam, _pp):
					list = _statuses(E, r)
					ok = list.size() > 0
					sx = _pp.x
					sy = _pp.y
					dist = _pp.d
					owner = FX.P(r, ["owner"], r)
		if ok:
			var n := mini(PIP_SLOTS, list.size())
			for j in PIP_SLOTS:
				var q: Dictionary = p.slots[j]
				if j >= n:
					if q.id != "":
						q.id = ""
						q.s.visible = false
					continue
				var st = list[j]
				var sid := str(FX.P(st, ["id"], ""))
				if q.id != sid:
					q.id = sid
					q.col = status_color.get(sid, Color.WHITE)
					q.s.visible = true
					q.ic.set_icon(status_icon.get(sid, "water"), q.col)
					q.ic.modulate.a = 0.7 if sid == "chilled" else 1.0
					q.k = -1.0
				var k := roundf(clampf(FX.N(st, ["t"], 0.0) / float(status_full.get(sid, 5.0)), 0.0, 1.0) * 24.0) / 24.0
				if k != q.k:
					q.k = k
					q.s.queue_redraw()
			var lift: float = foes.lift_for(owner) if foes and owner != null and foes.has_method("lift_for") else 0.0
			var sc := roundf(clampf(18.0 / maxf(6.0, dist), 0.62, 1.15) * 20.0) / 20.0
			sx = roundf(sx)
			sy = roundf(sy - lift)
			if n != p.n or sx != p.sx or sy != p.sy or sc != p.sc:
				p.n = n
				p.sx = sx
				p.sy = sy
				p.sc = sc
				var w := n * 22.0 + maxf(0, n - 1) * 3.0
				p.node.size = Vector2(w, 22)
				p.node.pivot_offset = Vector2(w * 0.5, 0)
				p.node.position = Vector2(sx - w * 0.5, sy + 3.0)
				p.node.scale = Vector2(sc, sc)
		if ok != p.on:
			p.on = ok
			p.node.visible = ok


# ---------------------------------------------------------------------------------------------------------------
# discoveries and newly granted magic

func _on_discovered(e) -> void:
	var id := str(FX.P(e, ["id"], ""))
	var c = combos.get(id)
	if c == null:
		return
	var els: Array = c.get("els", [])
	var last := str(els[els.size() - 1]) if els.size() else "star"
	ui.toast(G.t("elements.ui.discovered", {"name": _name(id)}), {"reading": true, "icon": last, "dur": 3.6, "color": _el_col(last)})
	if int(FX.N(e, ["total"], 0.0)) == 1:
		ui.toast(G.t("elements.ui.first", {"key": ui.input.key_label("journal") if ui.input else "J"}), {"reading": true, "icon": "journal", "dur": 6.0})
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx("ui_chime", {"vol": 0.5})
	# a first discovery gets a held breath: a short slow beat (vfx duel pacing)
	var fx = G.sys("fx")
	if G.mode == "play" and fx and fx.has_method("slowmo"):
		fx.slowmo(0.45, 0.12, 0.3)


func _watch_grants(rdt: float) -> void:
	if G.mode != "play":
		return
	var st: Dictionary = ui.model.state()
	var spells = st.get("spells")
	if not (spells is Dictionary):
		return
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i].t -= rdt
		if _pending[i].t > 0.0:
			continue
		var q: Dictionary = _pending[i]
		_pending.remove_at(i)
		ui.toast(q.text, {"reading": true, "icon": q.icon, "dur": q.get("dur", 5.0)})
	_watch_t -= rdt
	if _watch_t > 0.0:
		return
	_watch_t = 0.5
	var cast_key: String = ui.input.key_label("cast") if ui.input else ""
	if not st.has("flags") or not (st.flags is Dictionary):
		st["flags"] = {}
	var flags: Dictionary = st.flags
	if _snap == null:
		_snap = {}
		for id in KIT:
			_snap[id] = int(FX.N(spells, [id], 0.0))
		# an older save already past Fran's last lesson: say once what the book gained
		if flags.get("majo_named", false) and not flags.get("elementsKit", false) and not G.params.has("allspells"):
			flags["elementsKit"] = true
			_pending.append({"t": 2.5, "text": G.t("elements.grant.oldSave", {"key": cast_key}), "icon": "thunder", "dur": 7.0})
		return
	var thunder := false
	var big := false
	for id in KIT:
		var a: int = _snap[id]
		var b := int(FX.N(spells, [id], 0.0))
		if b <= a:
			continue
		_snap[id] = b
		if id == "thunder" and a == 0:
			thunder = true
		if b >= 2 and a < 2 and id != "earth":
			big = true
		G.emit("spell:learned", {"id": id, "level": b})
	if thunder or big:
		flags["elementsKit"] = true
		# after the story's own banner has had its moment
		if thunder:
			_pending.append({"t": 3.5, "text": G.t("elements.grant.thunder"), "icon": "thunder", "dur": 6.0})
		if big:
			_pending.append({"t": 5.0 if thunder else 3.5, "text": G.t("elements.grant.big", {"key": cast_key}), "icon": "spells", "dur": 7.0})


func update(rdt: float) -> void:
	_watch_grants(rdt)
	var show := G.mode == "play" or G.mode == "cutscene"
	layer.visible = show
	if not show:
		return
	var cam := get_viewport().get_camera_3d()
	_update_calls(cam)
	_update_pips(cam)


## what is on screen (tests): {calls: [{id, text, shown}], pips: [[ids]]}
func debug() -> Dictionary:
	var cs := []
	for k in calls:
		if k.live:
			cs.append({"id": k.id, "text": k.nm.text + k.mu.text, "shown": k.node.visible})
	var ps := []
	for p in pips:
		if p.on:
			var ids := []
			for q in p.slots:
				if q.id != "":
					ids.append(q.id)
			ps.append(ids)
	return {"calls": cs, "pips": ps}


# ---------------------------------------------------------------------------------------------------------------
# gallery

func gallery(scene: String) -> bool:
	if scene != "reactions":
		return false
	# two plates for context, their status marks under them, a fusion callout beside one and a reaction by the other
	var foes = ui.scr("foes")
	if foes and foes.has_method("stage_sample"):
		foes.stage_sample(false)
		foes.fake.resize(2)
	fake_pips = [
		{"at": Vector2(0.3, 0.4), "depth": 14.0, "list": [{"id": "wet", "t": 8.0}, {"id": "shocked", "t": 0.9}]},
		{"at": Vector2(0.53, 0.33), "depth": 9.0, "list": [{"id": "frozen", "t": 4.0}, {"id": "burning", "t": 1.5}, {"id": "chilled", "t": 3.0}]},
	]
	hold_p = 0.3
	_open_call("conduct", combos.get("conduct", {"kind": "reaction", "els": ["water", "thunder"], "mult": 1.6}), Vector3.ZERO, 1.6, false, Vector2(0.27, 0.5))
	_open_call("thunderstorm", combos.get("thunderstorm", {"kind": "fusion", "els": ["water", "thunder"], "big": true}), Vector3(50, 0, 0), 1.0, false, Vector2(0.68, 0.53))
	_on_discovered({"id": "conduct", "total": 1})
	return true
