extends Control
## Foe plates and the combo meter (web `src/ui/foes.js`, combat type round of docs/api/ui.md).
##   plates: up to 6 engaged foes near her (and the lock target): the name in ink on a torn strip of paper (elites: ochre
##           paper with a wax seal, the lock target in crimson), life as a crimson brush stroke in a trough drawn with the
##           pen and a trailing wash, a thin ochre stroke that grows from the middle as the stance is worn down (full and
##           pulsing while staggered), the elemental ward as a trough with quarter ticks in its element's wash, and small
##           slips: the element that breaks the ward, affixes, 破绽 while the foe is open. Status marks under the plate:
##           ui/screens/reactions.gd.
##   combo:  the chain count in white gouache, 连击 and the rank word of the fight on a dry stroke of crimson; it pops on
##           rank-ups and fades after the window.
## Reads G.sys("combat") (web G.combat) with the web field names or their snake_case twins (docs: .tmp/ui/doc-fx.md).
## World → screen through the viewport's Camera3D; no camera → no plates. Nodes are built once; update() only moves
## them and sets values that changed.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const MvModel = preload("res://systems/ui/mv_model.gd")

const MAX := 6
const AFFIX_SHOW := 2
const PLATE_UP := 1.05      # the plate's anchor above the head (m)
const TEXT_UP := 0.2        # the floating labels' anchor above the head (m)
const W := 124.0            # plate width (u)
const NM_H := 18.75         # ribbon: 11u × 1.25 + padding 2u + 3u
const EASE := Vector4(0.2, 0.8, 0.2, 1.0)        # --ease
const POP := Vector4(0.2, 0.8, 0.2, 1.4)         # foe-pop
const CSS_EASE := Vector4(0.25, 0.1, 0.25, 1.0)  # css `ease` (transitions without a timing function)

const LIFE := Color("#c22f2c")
const LIFE_RALLY := Color("#e0611c")
const GOUACHE := Color("#fffaf0")
const INK_EDGE := Color("#2a1a1c")
const STANCE := Color("#f0b13c")
const CHIP_ANS := 3         # the slip that names the element which breaks the ward

var ui
var layer: Control
var plates: Array = []
# combo meter
var combo: Control
var c_n: Label
var c_l: Label
var c_r: Label
var c_wash: Control
var c_top: Control
var combo_on := false
var combo_k := 0.0
var combo_shown := -1
var rank_shown := -1
var pop_t := -1.0
# picking (reused every frame, no allocation)
var _le: Array = []
var _ld: PackedFloat32Array = PackedFloat32Array()
var _pick: Array = []
## gallery: [{e: {...web foe fields}, at: Vector2 (fraction of the screen), depth: m}] and a fake combo dict
var fake: Array = []
var fake_combo = null


func setup(u) -> void:
	ui = u
	layer = U.layer(self, "plates")
	for i in MAX:
		plates.append(_build_plate())
	_build_combo()
	resized.connect(_layout_combo)


static func P(o, names: Array, d = null):
	return MvModel.prop(o, names, d)


static func N(o, names: Array, d := 0.0) -> float:
	return MvModel.num(MvModel.prop(o, names, d), d)


# ---------------------------------------------------------------------------------------------------------------
# shared helpers (also used by reactions / ceremony / shop)

## css cubic-bezier(x1, y1, x2, y2) at x (0..1)
static func bez(x: float, c: Vector4) -> float:
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	var t := x
	for i in 8:
		var it := 1.0 - t
		var cx := 3.0 * c.x * t * it * it + 3.0 * c.z * t * t * it + t * t * t
		var dx := 3.0 * c.x * it * it + 6.0 * (c.z - c.x) * t * it + 3.0 * (1.0 - c.z) * t * t
		if absf(dx) < 1e-6:
			break
		t = clampf(t - (cx - x) / dx, 0.0, 1.0)
	var u := 1.0 - t
	return 3.0 * c.y * t * u * u + 3.0 * c.w * t * t * u + t * t * t


## a css transition's progress: `dur` seconds after `delay`, through curve c
static func tw(t: float, delay: float, dur: float, c := CSS_EASE) -> float:
	return bez(clampf((t - delay) / maxf(dur, 1e-4), 0.0, 1.0), c)


## css keyframes [[p, v], …] at p, each segment through curve c (css applies the timing function per segment)
static func kf(p: float, keys: Array, c := Vector4(0, 0, 1, 1)) -> float:
	if p <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if p <= keys[i][0]:
			var a: Array = keys[i - 1]
			var b: Array = keys[i]
			return lerpf(a[1], b[1], bez((p - a[0]) / maxf(b[0] - a[0], 1e-5), c))
	return keys[keys.size() - 1][1]


## mv-pulse (opacity 1 → .45 → 1, ease) at time t with period `per`
static func pulse(t: float, per: float) -> float:
	var p := fposmod(t, per) / per
	return 1.0 - 0.55 * bez(p * 2.0 if p < 0.5 else 2.0 - p * 2.0, CSS_EASE)


## A disc of concentric colour stops ([[radius, Color], …], ascending), like a css radial-gradient(circle …).
static func disc(ci: CanvasItem, c: Vector2, stops: Array, seg := 72) -> void:
	var r0: float = stops[0][0]
	var c0: Color = stops[0][1]
	if r0 > 0.0:
		ci.draw_circle(c, r0, c0, true, -1.0, true)
	for i in range(1, stops.size()):
		var ra: float = stops[i - 1][0]
		var rb: float = stops[i][0]
		var ca: Color = stops[i - 1][1]
		var cb: Color = stops[i][1]
		if rb - ra <= 0.001 or (ca.a <= 0.0 and cb.a <= 0.0):
			continue
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for s in seg + 1:
			var a := TAU * s / seg
			var d := Vector2(cos(a), sin(a))
			pts.append(c + d * ra)
			pts.append(c + d * rb)
			cols.append(ca)
			cols.append(cb)
		# a strip of quads (triangle pairs) — draw_polygon needs a simple outline, so draw it in pieces
		for s in seg:
			var k := s * 2
			ci.draw_polygon(PackedVector2Array([pts[k], pts[k + 2], pts[k + 3], pts[k + 1]]),
				PackedColorArray([cols[k], cols[k + 2], cols[k + 3], cols[k + 1]]))


## a soft round glow (css box-shadow 0 0 blur spread / drop-shadow), as a disc fading out
static func glow(ci: CanvasItem, c: Vector2, r: float, blur: float, col: Color) -> void:
	disc(ci, c, [[maxf(0.0, r - blur * 0.5), col], [r, T.a(col, col.a * 0.5)], [r + blur * 0.6, T.a(col, 0.0)]], 48)


# ---------------------------------------------------------------------------------------------------------------
# plates

func _build_plate() -> Dictionary:
	var p := Control.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	p.size = Vector2(W, 60)
	layer.add_child(p)
	var pl := {"p": p, "e": null, "key": false, "key_el": "", "f": -1.0, "g": 1.0, "gw": -1.0, "pf": -1.0, "ps_k": 0.0,
		"wf": -1.0, "wf_shown": 0.0, "wel": "", "wlow": false, "wdown": false, "rl": false, "br": false, "elite": false, "lock": false,
		"ward_on": false, "x": -1.0, "y": -1.0, "s": -1.0, "lift": 0.0, "lift_t": -9.0, "h": 50.0,
		"wc": Color.WHITE, "look": plates.size()}
	pl.strip = MvBox.make(p, "strip", Rect2(0, 0, W, NM_H), {"torn": Vector4(3.4, 0, 3.4, 0), "edge": 0.6, "sh_blur": 4.0, "sh_off": Vector2(0, 1.5)})
	pl.nm = U.label(p, "", "display", 11, T.INK, 600, 0.05, false, 1.25)
	pl.nm.clip_text = true
	pl.nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pl.nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pl.nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pl.hp = MvBox.make(p, "rod", Rect2(6, NM_H + 2, W - 12, 8), {"sh_blur": 3.0, "sh_off": Vector2(0, 1), "out_a": Vector2(0, 1.0)})
	pl.ghost = MvBox.make(pl.hp, "", Rect2(1, 1, W - 14, 6), {"radius": Vector4.ONE * 1.5, "fill_kind": 1,
		"fill0": Color("#e8a58d"), "fill1": Color("#dd9079")})
	pl.fill = U.drawer(pl.hp, Rect2(1, 0.4, W - 14, 7.2), func(ci):
		var c: Color = LIFE_RALLY if pl.rl else LIFE
		# two coats: one alone lets the paper through
		for i in 2:
			D_.lay(ci, Rect2(0, 0, ci.size.x * maxf(0.0, pl.f), ci.size.y), c, c.darkened(0.12), pl.look + i))
	# what pulses or flickers is a piece of its own: it changes by its modulate, not by drawing it again
	pl.ps = U.drawer(p, Rect2(12, NM_H + 11.5, W - 24, 4), func(ci):
		var w: float = ci.size.x * maxf(0.001, pl.pf)
		var r := Rect2((ci.size.x - w) * 0.5, 0, w, ci.size.y)
		D_.lay(ci, r.grow_individual(1.2, 0.8, 1.2, 1.0), T.a(T.INK, 0.85), T.a(T.INK, 0.85), 1)
		for i in 2:
			D_.lay(ci, r, STANCE, STANCE, 1 + i))
	pl.ps.modulate.a = 0.0
	# ward row: a round with its element, and the trough
	pl.wrow = U.drawer(p, Rect2(0, 0, W, 12), func(ci): _draw_ward(ci, pl))
	pl.wfill = U.drawer(pl.wrow, Rect2(18, 3, W - 25, 6), func(ci):
		for i in 2:
			D_.lay(ci, Rect2(0, 0, ci.size.x * pl.wf_shown, ci.size.y), pl.wc, pl.wc, pl.look + 2 + i))
	pl.wic = U.icon(pl.wrow, "fire", 9, Color.WHITE)
	pl.wic.position = Vector2(4.5, 1.5)
	# slips: 破绽 + affixes + what breaks the ward
	pl.chips = []
	for k in 2 + AFFIX_SHOW:
		var chip := {}
		var ink: Color = T.WINE if k == 0 else T.INK
		chip.box = MvBox.make(p, "status", Rect2(0, 0, 30, 14), {"radius": Vector4(3, 4, 3, 5), "ring_a": Vector2(0, 0.9), "ring_a_c": T.a(ink, 0.75 if k == 0 else 0.45),
			"sh_blur": 3.0})
		chip.lb = U.label(chip.box, "", "display", 9.5, ink, 600, 0.0, false, 1.0)
		chip.lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip.box.visible = false
		chip.on = false
		pl.chips.append(chip)
	# the wax seal of an elite, on the upper edge of its strip
	pl.seal = U.drawer(p, Rect2(W * 0.5 - 6.5, -8.5, 13, 13), func(ci):
		var c: Vector2 = ci.size * 0.5
		ci.draw_circle(c + Vector2(0.4, 1.0), 6.0, T.a(T.INK, 0.4), true, -1.0, true)
		ci.draw_circle(c, 6.0, T.WINE, true, -1.0, true)
		D_.dab(ci, c, 12.6, T.WINE2)
		U.star(ci, c, 8.0, T.PARCH))
	return pl


## the plate's rows top-down (u): strip 0–18.75 · life +2 (8) · stance +1 (4) · ward +2 (12, when on) · slips +3 (14)
func _layout_plate(pl: Dictionary) -> void:
	var y := NM_H + 15.0
	pl.wrow.visible = pl.ward_on
	if pl.ward_on:
		pl.wrow.position = Vector2(0, y + 1.0)
		y += 13.0
	var cy := y + 2.0
	pl.h = cy + 14.0
	pl.p.size = Vector2(W, pl.h)
	pl.p.pivot_offset = Vector2(W * 0.5, pl.h * 0.5)
	# the strip is as long as the name + 12u each side, at most the plate and a bit
	var most := W + 16.0
	var nw: float = minf(most, pl.nm.get_theme_font("font").get_string_size(pl.nm.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 25.0)
	pl.strip.position = Vector2((W - nw) * 0.5, 0)
	pl.strip.size = Vector2(nw, NM_H)
	pl.nm.position = Vector2((W - nw) * 0.5 + 12.0, 1.0)
	pl.nm.size = Vector2(nw - 24.0, NM_H - 2.0)
	pl.seal.visible = pl.elite
	# slips, centred with 3u gaps
	var tot := 0.0
	var n := 0
	for ch in pl.chips:
		if not ch.on:
			continue
		var lw: float = ch.lb.get_minimum_size().x
		ch.w = lw + 10.0
		tot += ch.w
		n += 1
	tot += maxf(0, n - 1) * 3.0
	var x := (W - tot) * 0.5
	for ch in pl.chips:
		ch.box.visible = ch.on
		if not ch.on:
			continue
		ch.box.position = Vector2(x, cy)
		ch.box.size = Vector2(ch.w, 14)
		ch.lb.position = Vector2(5, 0)
		ch.lb.size = Vector2(ch.w - 10.0, 14)
		x += ch.w + 3.0


func _draw_ward(ci: Control, pl: Dictionary) -> void:
	var r := Rect2(17, 2.5, W - 23, 7)
	ci.draw_rect(r.grow(0.6), T.a(T.INK, 0.9))
	ci.draw_rect(r, T.PARCH2)
	for q: float in [0.25, 0.5, 0.75]:
		ci.draw_line(Vector2(r.position.x + r.size.x * q, r.position.y), Vector2(r.position.x + r.size.x * q, r.end.y + 2.4), T.a(T.INK, 0.8), 0.9, true)
	var c := Vector2(9, 6)
	ci.draw_circle(c, 7.4, T.a(T.INK, 0.9), true, -1.0, true)
	ci.draw_circle(c, 6.5, T.PARCH, true, -1.0, true)


func _name_of(e) -> String:
	var ty := str(P(e, ["type"], ""))
	var n := G.t("story.spar.lesson.wolf") if P(e, ["stardust_wolf"], false) else G.t("combat.enemy." + ty)
	var el = P(P(e, ["data"]), ["el"])
	if (ty == "caster" or ty == "raider") and el:
		n = G.t("combat.plate.mage", {"name": n, "el": G.t("core.element." + str(el))})
	var named = P(e, ["named"])
	var aff = P(e, ["affixes"], [])
	if named:
		n = G.t("combat.plate.named", {"title": G.t("combat.elite." + str(named)), "name": n})
	elif P(e, ["elite"], false) and aff is Array and aff.size():
		n = G.t("combat.plate.elite", {"affix": G.t("combat.affix." + str(aff[0])), "name": n})
	return n


static func _pos(e):
	if e is Node3D:
		return e.global_position
	var p = P(e, ["pos", "position"])
	return p if p is Vector3 else null


func _pick_list() -> int:
	_pick.clear()
	if G.mode != "play":
		return 0
	var C = G.sys("combat")
	var Pl = G.sys("player")
	if C == null or Pl == null:
		return 0
	var lt = P(C, ["lock_target", "lockTarget"])
	var ppos = _pos(Pl)
	if ppos == null:
		return 0
	var now := N(C, ["time", "now"], ui.real_time)
	var list = P(C, ["enemies"], [])
	_le.clear()
	_ld.resize(0)
	for e in list:
		if P(e, ["dead"], false) or P(e, ["dormant"], false) or P(e, ["boss"], false) or P(e, ["hidden"], false):
			continue
		if P(P(e, ["def"]), ["no_bar", "noBar"], false):
			continue
		var ep = _pos(e)
		if ep == null:
			continue
		var d: float = ep.distance_to(ppos)
		var is_lock: bool = lt != null and is_same(e, lt)
		var hot: bool = P(e, ["aggro"], false) or now - N(e, ["last_hit_t", "lastHitT"], -99.0) < 4.0 or is_lock
		if not hot or d > 48.0:
			continue
		_le.append(e)
		_ld.append(-1.0 if is_lock else d)
	# the MAX nearest (lock target first): a partial selection sort, no allocation
	var n := mini(MAX, _le.size())
	for i in n:
		var best := i
		for j in range(i + 1, _le.size()):
			if _ld[j] < _ld[best]:
				best = j
		if best != i:
			var te = _le[i]
			_le[i] = _le[best]
			_le[best] = te
			var td := _ld[i]
			_ld[i] = _ld[best]
			_ld[best] = td
		_pick.append(_le[i])
	return n


func _lift_over(e, depth: float, sc: float, cam: Camera3D) -> float:
	# the floating labels over this foe (fx text lanes): the plate rises over them (web liftOver, here in u)
	var fx = G.sys("fx")
	if fx == null or not fx.has_method("text_top") or cam == null or depth <= 0.0:
		return 0.0
	var top: float = fx.text_top(e)
	if not (top > 0.0):
		return 0.0
	var focal := size.y * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
	var gap := ((PLATE_UP - TEXT_UP) * focal) / depth
	var px: float = fx.text_px(top, depth, focal) if fx.has_method("text_px") else 0.0
	return maxf(0.0, px - gap + 26.0 * sc)


## how far the plate over `owner` rose over floating labels just now (reactions.gd lifts the status marks with it)
func lift_for(owner) -> float:
	for pl in plates:
		if pl.e != null and is_same(pl.e, owner) and ui.real_time - pl.lift_t < 0.25:
			return pl.lift
	return 0.0


func update(rdt: float) -> void:
	_update_combo(rdt)
	var cam: Camera3D = get_viewport().get_camera_3d() if fake.is_empty() else null
	var n := 0
	if fake.is_empty():
		n = _pick_list() if cam != null else 0
	else:
		n = mini(MAX, fake.size())
	var vs := get_viewport().get_visible_rect().size
	var to_u := size / vs if vs.x > 0.0 and vs.y > 0.0 else Vector2.ONE
	var C = G.sys("combat")
	var lt = P(C, ["lock_target", "lockTarget"])
	for i in MAX:
		var pl: Dictionary = plates[i]
		if i >= n:
			if pl.e != null:
				pl.e = null
				pl.p.visible = false
			continue
		var e
		var sx: float
		var sy: float
		var depth: float
		if fake.is_empty():
			e = _pick[i]
			var ep: Vector3 = _pos(e)
			var wp := ep + Vector3(0, N(e, ["height"], 1.6) + PLATE_UP, 0)
			var local := cam.global_transform.affine_inverse() * wp
			if local.z > -0.3:
				pl.p.visible = false
				continue
			depth = -local.z
			var sp := cam.unproject_position(wp)
			var ndc := Vector2(sp.x / vs.x * 2.0 - 1.0, sp.y / vs.y * 2.0 - 1.0)
			if absf(ndc.x) > 1.1 or absf(ndc.y) > 1.1:
				pl.p.visible = false
				continue
			sx = sp.x * to_u.x
			sy = sp.y * to_u.y
		else:
			e = fake[i].e
			sx = fake[i].at.x * size.x
			sy = fake[i].at.y * size.y
			depth = float(fake[i].get("depth", 12.0))
		pl.p.visible = true
		var fresh := false
		if pl.e == null or not is_same(pl.e, e):
			pl.e = e
			pl.key = false
			pl.f = -1.0
			pl.g = clampf(N(e, ["hp"], 1.0) / maxf(1.0, N(e, ["max_hp", "maxHp"], 1.0)), 0.0, 1.0)
			pl.gw = -1.0
			pl.wf = -1.0
			pl.pf = -1.0
			pl.ps_k = 0.0
			pl.wel = ""
			pl.lift = 0.0
			if not fake.is_empty():
				pl.g = float(fake[i].get("ghost", pl.g))
			fresh = true
		var sc := roundf(clampf(1.25 - depth / 60.0, 0.72, 1.1) * 20.0) / 20.0
		var want := _lift_over(e, depth, sc, cam) if cam else 0.0
		pl.lift = lerpf(pl.lift, want, 1.0 - exp(-12.0 * rdt))
		pl.lift_t = ui.real_time
		sx = roundf(sx)
		sy = roundf(sy - pl.lift)
		var is_lock: bool = lt != null and is_same(e, lt)
		# the name / colours / chips change with the foe, its element and the lock (no string building per frame)
		var kel = P(P(e, ["data"]), ["el"], "")
		var relayout := fresh
		if not pl.key or kel != pl.key_el or is_lock != pl.lock:
			pl.key = true
			pl.key_el = kel
			pl.nm.text = _name_of(e)
			pl.elite = bool(P(e, ["elite"], false))
			pl.lock = is_lock
			pl.nm.add_theme_color_override("font_color", T.WINE if is_lock else T.INK)
			pl.nm.add_theme_font_override("font", U.MvFonts.display(700 if pl.elite or is_lock else 600, 0.05, 11))
			pl.strip.set_param("fill0", Color("#f6d58f") if pl.elite else Color("#fcf5e6"))
			pl.strip.set_param("fill1", Color("#e9b65e") if pl.elite else Color("#f3e7cd"))
			var aff = P(e, ["affixes"], [])
			var named = P(e, ["named"])
			for k in AFFIX_SHOW:
				var a = aff[k + (0 if named else 1)] if aff is Array and aff.size() > k + (0 if named else 1) else null
				var ch: Dictionary = pl.chips[k + 1]
				ch.on = a != null
				if a != null:
					ch.lb.text = G.t("combat.affix." + str(a))
			pl.chips[0].lb.text = G.t("combat.exposed")
			relayout = true
		if sx != pl.x or sy != pl.y or sc != pl.s or relayout:
			pl.x = sx
			pl.y = sy
			pl.s = sc
		_bar(pl, N(e, ["hp"], 0.0) / maxf(1.0, N(e, ["max_hp", "maxHp"], 1.0)), rdt)
		var rallied := bool(P(e, ["rallied"], false))
		if pl.rl != rallied:
			pl.rl = rallied
			pl.fill.queue_redraw()
		pl.fill.modulate.a = pulse(ui.real_time, 0.8) if rallied else 1.0
		# posture
		var broke: bool = N(e, ["_poise_lock_t", "poise_lock_t", "_poiseLockT"], 0.0) > 0.0 and N(e, ["stun_t", "stunT"], 0.0) > 0.0
		var pmax := N(e, ["poise_max", "poiseMax"], 0.0)
		var pf := 1.0 if broke else (roundf(clampf(1.0 - N(e, ["poise"], pmax) / pmax, 0.0, 1.0) * 50.0) / 50.0 if pmax > 0.0 else 0.0)
		var ps_on := pf > 0.02
		var ps_t := move_toward(pl.ps_k, 1.0 if ps_on else 0.0, rdt / 0.25)
		if pf != pl.pf and pf > 0.0:
			pl.ps.queue_redraw()
		pl.ps.modulate.a = ps_t * (pulse(ui.real_time, 0.35) if broke else (pulse(ui.real_time, 0.3) if pf > 0.8 and pf < 1.0 else 1.0))
		pl.pf = pf
		pl.ps_k = ps_t
		pl.br = broke
		# ward
		var w = P(e, ["ward"])
		var ward_on: bool = w != null and (w is Dictionary or w is Object)
		if ward_on != pl.ward_on:
			pl.ward_on = ward_on
			relayout = true
		if ward_on:
			var wel := str(P(w, ["el"], ""))
			if wel != pl.wel:
				pl.wel = wel
				pl.wc = T.EL_WASH.get(wel, T.INK2)
				var c := ""
				if C != null and C.has_method("counter_of"):
					var ca = C.counter_of(wel)
					c = str(ca[0]) if ca is Array and ca.size() else ""
				elif C != null and P(C, ["counter_of", "counterOf"]) is Callable:
					var ca2 = P(C, ["counter_of", "counterOf"]).call(wel)
					c = str(ca2[0]) if ca2 is Array and ca2.size() else ""
				else:
					# the web table (combat/wards.js COUNTER, data/gen/combat.wards.json)
					var ca3 = P(P(G.data("combat.wards", {}), ["COUNTER"], {}), [wel])
					c = str(ca3[0]) if ca3 is Array and ca3.size() else ""
				pl.wic.set_icon(wel if U.MvArt.has_icon(wel) else "", pl.wc)
				var ans: Dictionary = pl.chips[CHIP_ANS]
				var ac: Color = T.EL_WASH.get(c, T.INK2).darkened(0.22)
				ans.lb.text = G.t("combat.ward.resist", {"el": G.t("core.element." + c)}) if c != "" else ""
				ans.lb.add_theme_color_override("font_color", ac)
				ans.box.set_param("ring_a_c", T.a(ac, 0.7))
				pl.wfill.queue_redraw()
				relayout = true
			var whp := N(w, ["hp"], 0.0)
			var wmax := maxf(0.001, N(w, ["max"], 1.0))
			var wf := roundf(clampf(whp / wmax, 0.0, 1.0) * 100.0) / 100.0
			var down := whp <= 0.0
			var shown := wf
			if down:
				shown = snappedf(clampf(1.0 - N(w, ["down_t", "downT"], 0.0) / maxf(0.001, N(w, ["regen"], 1.0)), 0.0, 1.0), 0.01)
			var low := not down and wf < 0.25
			if shown != pl.wf_shown:
				pl.wfill.queue_redraw()
			pl.wfill.modulate.a = (0.35 if down else 1.0) * (0.45 if low and fmod(ui.real_time, 0.13) < 0.065 else 1.0)
			pl.wf = wf
			pl.wf_shown = shown
			pl.wdown = down
			pl.wlow = low
		else:
			pl.wf_shown = 0.0
			pl.wel = ""
		var ans_on: bool = ward_on and pl.chips[CHIP_ANS].lb.text != ""
		if ans_on != pl.chips[CHIP_ANS].on:
			pl.chips[CHIP_ANS].on = ans_on
			relayout = true
		var ex: bool = N(e, ["exposed_t", "exposedT"], 0.0) > 0.0
		if ex != pl.chips[0].on:
			pl.chips[0].on = ex
			relayout = true
		if ex:
			pl.chips[0].box.modulate.a = 0.5 + 0.5 * pulse(ui.real_time, 0.5)
		if relayout:
			_layout_plate(pl)
		# translate(sx, sy) translateY(-100%) scale(sc), origin at the plate's centre
		pl.p.position = Vector2(sx - W * 0.5, sy - pl.h)
		pl.p.scale = Vector2(sc, sc)


func _bar(pl: Dictionary, frac: float, rdt: float) -> void:
	frac = clampf(frac, 0.0, 1.0)
	if not fake.is_empty():
		rdt = 0.0   # the gallery holds the trailing ghost where it is
	if pl.g < frac:
		pl.g = frac
	elif pl.g - frac > 0.001:
		pl.g = maxf(frac, pl.g - maxf(0.05, (pl.g - frac) * 1.6) * rdt)
	else:
		pl.g = frac
	var f := roundf(frac * 200.0) / 200.0
	var g := roundf(pl.g * 200.0) / 200.0
	var inner := W - 14.0
	if f != pl.f:
		pl.f = f
		pl.fill.queue_redraw()
	if g != pl.gw:
		pl.gw = g
		pl.ghost.size.x = maxf(0.0, inner * g)
		pl.ghost.visible = g > 0.0


# ---------------------------------------------------------------------------------------------------------------
# combo meter: right 34u, top 46 %, right-aligned

func _build_combo() -> void:
	combo = Control.new()
	combo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo.modulate.a = 0.0
	add_child(combo)
	c_top = Control.new()
	c_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo.add_child(c_top)
	c_n = U.label(c_top, "", "display", 50, GOUACHE, 800, 0.0, false, 1.0)
	c_l = U.label(c_top, "", "display", 15, GOUACHE, 700, 0.12, false, 1.2)
	c_r = U.label(combo, "", "display", 25, GOUACHE, 800, 0.16, false, 1.3)
	for l: Label in [c_n, c_l, c_r]:
		gouache(l)
	c_wash = U.drawer(c_r, Rect2(), func(ci):
		D_.brush(ci, Rect2(Vector2.ZERO, ci.size), T.WINE, T.WINE2, rank_shown * 0.37 + 0.2))
	c_wash.show_behind_parent = true
	c_top.rotation = deg_to_rad(-5.0)


## White body colour with a thin edge of ink: the lettering of a fight, on the open picture or on a stroke of colour.
static func gouache(l: Label, edge := 0.13) -> void:
	var fs := l.get_theme_font_size("font_size")
	l.add_theme_color_override("font_outline_color", INK_EDGE)
	l.add_theme_constant_override("outline_size", maxi(3, roundi(fs * edge)))
	l.add_theme_color_override("font_shadow_color", Color(INK_EDGE, 0.35))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(1, roundi(fs * 0.05)))
	l.add_theme_constant_override("shadow_outline_size", maxi(4, roundi(fs * 0.22)))


## The count with 连击 at its foot, tilted; under it the rank word on its stroke, leaning the other way a little.
func _layout_combo() -> void:
	var ns := c_n.get_minimum_size()
	var ls := c_l.get_minimum_size()
	var rs := c_r.get_minimum_size()
	var tw := ns.x + 5.0 + ls.x
	var w := maxf(tw, rs.x + 34.0)
	combo.size = Vector2(w, 96.0)
	combo.position = Vector2(size.x - 34.0 - w, size.y * 0.46)
	c_top.size = Vector2(tw, 50.0)
	c_top.position = Vector2(w - tw, 0)
	c_top.pivot_offset = c_top.size * 0.5
	c_n.position = Vector2(0, (50.0 - ns.y) * 0.5)     # the digits in the middle of their 50, whatever line the face wants
	c_n.size = ns
	c_l.position = Vector2(ns.x + 5.0, 45.0 - ls.y)
	c_l.size = ls
	c_r.position = Vector2(w - rs.x - 17.0, 54.0)
	c_r.size = rs
	c_r.pivot_offset = rs * 0.5
	c_r.rotation = deg_to_rad(-2.5)
	c_wash.visible = c_r.text != ""
	c_wash.position = Vector2(-20.0, rs.y * 0.14)
	c_wash.size = Vector2(rs.x + 44.0, rs.y * 0.8)
	c_wash.queue_redraw()


func _rank_name(K, r: int) -> String:
	if K is Object and K.has_method("rank_name"):
		return str(K.rank_name(r))
	var f = P(K, ["rank_name", "rankName"])
	if f is Callable:
		return str(f.call(r))
	var ranks = G.raw("combat.combo.ranks")
	return str(ranks[r]) if ranks is Array and r >= 0 and r < ranks.size() else ""


func _update_combo(rdt: float) -> void:
	var K = fake_combo if fake_combo != null else P(G.sys("combat"), ["combo"])
	var on: bool = K != null and G.mode == "play" and N(K, ["count"], 0.0) >= 3.0 and N(K, ["t"], 99.0) < 3.0
	combo_k = move_toward(combo_k, 1.0 if on else 0.0, rdt / 0.35)
	combo.modulate.a = bez(combo_k, CSS_EASE)
	combo.visible = combo_k > 0.0
	var dirty := false
	var rank := int(N(K, ["rank"], 0.0))
	if on:
		var cnt := int(N(K, ["count"], 0.0))
		if cnt != combo_shown:
			combo_shown = cnt
			c_n.text = str(cnt)
			c_l.text = G.t("combat.combo.label")
			dirty = true
		if rank != rank_shown:
			rank_shown = rank
			c_r.text = _rank_name(K, rank)
			if rank > 0:
				pop_t = 0.0
			dirty = true
	elif K != null and rank != rank_shown and rank == 0:
		rank_shown = 0
		c_r.text = ""
		dirty = true
	if dirty:
		_layout_combo()
	if pop_t >= 0.0:
		pop_t += rdt
		var k := bez(clampf(pop_t / 0.5, 0.0, 1.0), POP)
		c_r.scale = Vector2.ONE * lerpf(1.7, 1.0, k)
		c_r.modulate.a = lerpf(0.2, 1.0, k)
		if pop_t >= 0.5:
			pop_t = -1.0
			c_r.scale = Vector2.ONE
			c_r.modulate.a = 1.0


# ---------------------------------------------------------------------------------------------------------------
# gallery

## three plates at fixed spots (a plain foe with a ward, an elite with affixes and a worn stance, a mage), the meter
func stage_sample(with_combo := true) -> void:
	fake = [
		{"e": {"id": "g1", "type": "blob", "hp": 34.0, "maxHp": 60.0, "affixes": [], "poise": 40.0, "poiseMax": 100.0,
			"ward": {"el": "fire", "hp": 18.0, "max": 40.0, "downT": 0.0, "regen": 6.0}}, "at": Vector2(0.3, 0.4), "depth": 14.0, "ghost": 0.74},
		{"e": {"id": "g2", "type": "froststag", "elite": true, "named": "whitecrown", "hp": 210.0, "maxHp": 320.0,
			"affixes": ["frenzy", "warded"], "poise": 12.0, "poiseMax": 100.0, "exposedT": 1.0}, "at": Vector2(0.53, 0.33), "depth": 9.0, "ghost": 0.8},
		{"e": {"id": "g3", "type": "caster", "data": {"el": "thunder"}, "hp": 52.0, "maxHp": 70.0, "affixes": []},
			"at": Vector2(0.72, 0.45), "depth": 22.0},
	]
	if with_combo:
		fake_combo = {"count": 14, "t": 0.6, "rank": 3}


func gallery(scene: String) -> bool:
	if scene != "foes":
		return false
	stage_sample(true)
	_stage_words()
	return true


## the lettering of a fight (systems/combat/ctext.gd), laid out by hand: there is no fight here to throw it up
func _stage_words() -> void:
	var words := CombatText.new()
	add_child(words)
	words.set_process(false)
	var row := [["128", "dmg", "fire", Vector2(0.37, 0.30), true], ["46", "dmg", "water", Vector2(0.375, 0.40), false], ["7", "dmg", "wind", Vector2(0.36, 0.47), false],
		["51", "dmg", "ice", Vector2(0.62, 0.24), true], ["33", "dmg", "", Vector2(0.62, 0.33), false], [G.t("combat.armorBreak"), "word", "", Vector2(0.445, 0.25), false],
		[G.t("combat.exposed"), "word", "thunder", Vector2(0.22, 0.34), false], [G.t("combat.goal.wave"), "call", "sun", Vector2(0.56, 0.62), false]]
	for w: Array in row:
		words.text(Vector3.ZERO, w[0], {"kind": w[1], "n": float(w[0]), "el": w[2], "big": w[4], "color": T.el_color(w[2], Color("#ffc24e"))})
		var e: Dictionary = words._live.back()
		e.root.visible = true
		e.root.position = w[3] * size
		e.root.scale = Vector2.ONE * e.size * 38.0 / CombatText.FONT_PX
