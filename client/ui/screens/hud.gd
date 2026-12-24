extends Control
## The in-play HUD (web `src/ui/hud.js`): vitals crest, compass ribbon + markers, the purse coin and the objective card,
## crosshair + charge ring, lock-on, boss / duel / shade bar, the 对波 struggle bar, the interact prompt, key hints and
## the spell dial. It reads live state every frame through ui.model (safe while other systems are absent) and only
## touches nodes when a value changed. The pieces live in ui/screens/hud/*.gd; this file owns the layout, the API
## (prompt / set_tracker / set_markers / boss_bar / struggle), visibility and the quiet-when-idle timers.
##
## Visibility (web .mv-hud): shown in play, talk and cutscene (.35 s); out of play the "cg" parts (crest, compass, purse,
## pins, crosshair, lock-on, hints, dial) fade out (.3 s) and the boss bar, objective card, struggle and prompt stay;
## the objective steps aside during conversations and under the letterbox; the crosshair, pins and prompt hide while the spell wheel is open.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const HK = preload("res://ui/screens/hud/hk.gd")
const Crest = preload("res://ui/screens/hud/crest.gd")
const Compass = preload("res://ui/screens/hud/compass.gd")
const Aim = preload("res://ui/screens/hud/aim.gd")
const Bars = preload("res://ui/screens/hud/bars.gd")
const Dial = preload("res://ui/screens/hud/dial.gd")
const Pins = preload("res://ui/screens/hud/pins.gd")

var finger_cursor := preload("res://ui/widgets/finger_cursor.gd").new()
var hand_indicator := preload("res://ui/widgets/hand_guide.gd").new()
const TR_W := 310.0
const TR_IN := TR_W - 36.0
const RAD2DEG := 180.0 / PI
const AIM_DEF := Color("#ffe2a0")
## property-name lists for ui.model.prop (consts: no array built per frame)
const P_AIM := ["aim"]
const P_TARGET := ["target"]
const P_POS := ["pos"]
const P_DUEL := ["duel"]
const P_LOCK := ["lock_target", "lockTarget"]
const P_KIND := ["type"]
const P_COVER := ["lock_obscured"]
const P_DEAD := ["dead"]
const P_HEIGHT := ["height"]
const P_RADIUS := ["radius"]
const P_HP := ["hp"]
const P_MAXHP := ["max_hp", "maxHp"]
const HELD_ARTS := [["summon", "shikigami"], ["ultimate", "kinkan"]]   # the keys that call something when held

var ui
var cg: Control
var crest
var compass
var pins
var aim
var bars
var dial
# purse
var dust: Control
var dust_box: Control
var dust_num: Label
var dust_shown := -1
var dust_real := -1
var dust_bump := 1.0
# objective card
var tracker: Control
var tr_box: Control
var tr_open: Control
var tr_book: Control
var hint_back: Control
var tr_title: Label
var tr_obj: Label
var tr_prog: Label
var tr_bar: Control
var tr_data := {}
var tr_key := ""
var tr_frac := -1.0
var tr_on_k := 0.0
var tr_rest_k := 0.0
var tr_lb_k := 0.0
var tr_flash := 1.0
var tr_rect := Rect2()
var _tr_h := 0.0
# prompt
var prompt_n: Control
var pr_box: Control
var pr_key: Control
var pr_key_lb: Label
var pr_tx: Label
var pr_text := ""
var pr_on := false
var pr_k := 0.0
var pr_band := Vector2.ZERO
var _pr_re := RegEx.create_from_string("^(\\S{1,6})\\s{2,}(.+)$")
# hints
var hints: Control
var ride: Control
var ride_box: Control
var ride_ic
var ride_lb: Label
var hint_rows: Control
var hint_key := -99
var ride_key := ""
var hints_a := 1.0
# state
var rest := {"vit": 0.0, "hint": 0.0, "tr": 0.0, "dial": 0.0}
var show_a := 0.0
var cg_a := 1.0
var wh_a := 1.0
var yield_a := 1.0
var keys := {}                       # cached key labels (relabel refreshes them)
var gallery_lock = null              # gallery: a fake lock-on target {pos, height, radius, hp, max_hp}
var gallery_aim := false

var boss_on: bool:
	get: return bars != null and bars.b_on


func setup(u) -> void:
	ui = u
	cg = U.layer(self, "cg")
	crest = Crest.new()
	cg.add_child(crest)
	crest.build()
	crest.position = Vector2(22, 16)
	compass = Compass.new()
	cg.add_child(compass)
	compass.build()
	bars = Bars.new()
	add_child(bars)
	bars.build()
	_build_purse()
	_build_tracker()
	pins = Pins.new()
	cg.add_child(pins)
	pins.setup(ui, compass)
	aim = Aim.new()
	cg.add_child(aim)
	aim.build()
	_build_prompt()
	_build_hints()
	dial = Dial.new()
	cg.add_child(dial)
	dial.build(ui)
	cg.add_child(hand_indicator)
	finger_cursor.setup(cg, hand_indicator)
	if ui.touch != null:
		dial.visible = false
		hints.visible = false
	move_child(bars, -1)
	relabel()
	resized.connect(_layout)
	_layout()
	modulate.a = 0.0
	visible = false


func _layout() -> void:
	var s := size
	compass.position = Vector2(roundf(s.x * 0.5 - 238.0), 12)
	bars.layout(s)
	aim.layout(s)
	_layout_purse()
	tracker.position.x = s.x - (123.0 if ui.touch != null else 22.0) - TR_W + 12.0 * (1.0 - HK.ease(tr_on_k))
	_layout_prompt()
	_layout_hints()
	dial.position = Vector2(s.x - 30.0, s.y - 24.0)


func input_changed() -> void:
	_refresh_keys()
	dial.relabel()
	bars.relabel()


func _refresh_keys() -> void:
	tr_book.visible = ui.touch != null or ui.input.using_pad
	tr_open.visible = not tr_book.visible
	tr_open.set_text(ui.input.key_label("journal"))
	tr_open.position = Vector2(TR_W - 13 - tr_open.size.x, 14)
	for a in ["attack", "interact"]:
		keys[a] = ui.input.key_label(a)
	hint_key = -99
	ride_key = ""
	if not tr_data.is_empty():
		_layout_tracker()


func relabel() -> void:
	_refresh_keys()
	crest.relabel()
	compass.relabel()
	pins.relabel()
	bars.relabel()
	dial.relabel()
	if pr_text != "":
		prompt(pr_text, true)
	if not tr_data.is_empty():
		tr_key = ""
		set_tracker(tr_data)


# ---------------------------------------------------------------------------------------------------------------
# purse (.hud-count): a glass pill, the stardust coin, the count rolling toward the real number

func _build_purse() -> void:
	dust = Control.new()
	dust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cg.add_child(dust)
	dust_box = MvBox.make(dust, "glass_chip", Rect2())
	var coin := MvBox.make(dust, "", Rect2(5, 4, 20, 20), {"radius": Vector4.ONE * 10.0, "fill_kind": 2, "fill0": Color("#fff3cf"),
		"fill1": T.BRASS, "fill2": T.BRASS, "fill_mid": 0.7, "rad_center": Vector2(0.4, 0.34), "rad_size": Vector2(0.5, 0.5)})
	var ic := U.icon(coin, "stardust", 14, Color("#2a1f12"))
	ic.position = Vector2(3, 3)
	dust_num = U.label(dust, "0", "display", 14.5, T.STAR, 700, 0.02, false, 1.0)


func _layout_purse() -> void:
	var nw := HK.place(dust_num, 5 + 20 + 6, 0, 28)
	var w := 31.0 + nw + 13.0
	dust.size = Vector2(w, 28)
	dust_box.size = dust.size
	dust.pivot_offset = dust.size * 0.5
	dust.position = Vector2(size.x - (123.0 if ui.touch != null else 22.0) - w, 18)


func _update_purse(rdt: float) -> void:
	var sd: int = ui.model.inv("stardust")
	if dust_real != sd:
		if dust_real >= 0 and sd > dust_real:
			dust_bump = 0.0
		dust_real = sd
		if dust_shown < 0:
			dust_shown = sd
	if dust_shown != sd:
		var step := maxi(1, int(ceil(absi(sd - dust_shown) * minf(1.0, rdt * 6.0))))
		dust_shown += signi(sd - dust_shown) * mini(step, absi(sd - dust_shown))
		dust_num.text = str(dust_shown)
		_layout_purse()
	elif dust_num.text == "0" and sd != 0:
		dust_num.text = str(sd)
		_layout_purse()
	if dust_bump < 1.0:
		# hud-bump .35s: scale 1.16 at 30 %
		dust_bump = minf(1.0, dust_bump + rdt / 0.35)
		var k := dust_bump / 0.3 if dust_bump < 0.3 else 1.0 - (dust_bump - 0.3) / 0.7
		dust.scale = Vector2.ONE * (1.0 + 0.16 * HK.ease(k))


# ---------------------------------------------------------------------------------------------------------------
# objective card (.hud-tracker): a night-blue slip, folded to the heading when quiet or fighting

func _build_tracker() -> void:
	tracker = Control.new()
	tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tracker.size = Vector2(TR_W, 80)
	tracker.position = Vector2(0, 18 + 28 + 12)
	tracker.modulate.a = 0.0
	tracker.visible = false
	add_child(tracker)
	tr_box = MvBox.make(tracker, "", Rect2(0, 0, TR_W, 80), {
		"radius": Vector4.ONE * 9.0, "fill_kind": 1, "fill_angle": 90.0,
		"fill0": Color("#0c1a31ec"), "fill1": Color("#1c3547da"),
		"out_a": Vector2(0, 2), "out_a_c": Color.TRANSPARENT,
		"ring_a": Vector2(0, 1), "ring_a_c": T.a(T.BRASS2, 0.6),
		"sh_blur": 12.0, "sh_off": Vector2(0, 4), "sh_c": Color(0, 0, 0, 0.24)})
	var accent := U.drawer(tracker, Rect2(), func(ci):
		var mid: float = minf(23.0, ci.size.y * 0.5)
		ci.draw_rect(Rect2(0, 10, 2, maxf(0, ci.size.y - 20)), T.BRASS)
		U.star(ci, Vector2(1, mid), 14, T.BRASS2))
	accent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr_open = U.keycap(tracker, "", true)
	tr_book = U.icon(tracker, "journal", 20, T.BRASS2)
	tr_book.position = Vector2(TR_W - 32, 13)
	tr_title = U.label(tracker, "", "display", 17, T.BRASS2, 700, 0.04, false, 1.35)
	U.wrap(tr_title, TextServer.AUTOWRAP_WORD_SMART)
	tr_obj = U.label(tracker, "", "body", 16, T.STAR, 400, 0.03, false, 1.5)
	U.wrap(tr_obj, TextServer.AUTOWRAP_WORD_SMART)
	tr_prog = U.label(tracker, "", "display", 14, Color("#a6ecdc"), 700, 0.04, false, 1.3)
	var sb := StyleBoxFlat.new()
	sb.bg_color = T.a(T.MOON, 0.20)
	sb.set_corner_radius_all(2)
	tr_bar = U.drawer(tracker, Rect2(18, 0, TR_IN, 4), func(ci):
		var r := Rect2(Vector2.ZERO, ci.size)
		ci.draw_style_box(sb, r)
		if tr_frac > 0.0:
			U.hgrad(ci, Rect2(0, 0, r.size.x * tr_frac, r.size.y), Color("#52c5b8"), Color("#b7f4df")))


static func _lines(l: Label, w: float) -> int:
	l.size = Vector2(w, l.size.y)
	return maxi(1, l.get_line_count()) if l.text != "" else 0


func _layout_tracker() -> void:
	var y := 11.0
	var head_width := TR_IN - (26.0 if tr_book.visible else tr_open.size.x + 6.0)
	var n := _lines(tr_title, head_width)
	_ml(tr_title, 18, y, head_width, n, 23)
	y += n * 23
	var c := 1.0 - HK.ease(tr_rest_k)
	if tr_obj.text != "":
		var m := _lines(tr_obj, TR_IN)
		y += 5.0 * c
		_ml(tr_obj, 18, y, TR_IN, m, 24)
		y += m * 24.0 * c
	tr_obj.modulate.a = c
	if tr_prog.visible:
		y += 3.0 * c
		HK.place(tr_prog, 18, y, 16.25)
		y += 16.25 * c
	tr_prog.modulate.a = c
	if tr_bar.visible:
		y += 7.0 * c
		tr_bar.position.y = y
		y += 4.0 * c
	tr_bar.modulate.a = c
	y += 11.0
	_tr_h = y
	tracker.size.y = y
	tr_box.size = Vector2(TR_W, y)
	tracker.clip_contents = false


## a wrapped label placed on CSS lines: n lines of lh from y (the first baseline at the half-leading)
static func _ml(l: Label, x: float, y: float, w: float, n: int, lh: float) -> void:
	l.size = Vector2(w, n * lh)
	l.position = Vector2(x, y + HK.line_baseline(l, lh) - HK.ascent(l))


func set_tracker(d: Dictionary = {}) -> void:
	if d.is_empty():
		tr_data = {}
		tr_key = ""
		return
	tr_data = d
	var pg := ""
	var frac := -1.0
	var p = d.get("progress")
	if p is String:
		pg = p
	elif p is float or p is int:
		frac = clampf(float(p), 0.0, 1.0)
	elif p is Dictionary:
		var n = p.get("n", p.get("cur", p.get("value", p.get("count", 0))))
		var mx = p.get("max", p.get("total", p.get("of", 0)))
		pg = ("%s / %s" % [str(n), str(mx)]) if float(mx) > 0 else str(n)
		if float(mx) > 0:
			frac = clampf(float(n) / float(mx), 0.0, 1.0)
	var k := "%s|%s|%s|%s" % [str(d.get("title", "")), str(d.get("objective", "")), pg, frac]
	if k == tr_key:
		return
	rest.tr = 0.0
	var first := tr_key == ""
	tr_key = k
	U.write(tr_title, str(d.get("title", "")))
	tr_obj.text = str(d.get("objective", ""))
	tr_obj.visible = tr_obj.text != ""
	tr_prog.text = pg
	tr_prog.visible = pg != ""
	tr_bar.visible = frac >= 0.0
	tr_frac = frac
	tr_bar.queue_redraw()
	tracker.visible = true
	_layout_tracker()
	if not first:
		tr_flash = 0.0


func _update_tracker(rdt: float, fight: bool, lb: bool) -> void:
	var on := not tr_data.is_empty()
	var ok := HK.tw(tr_on_k, 1.0 if on else 0.0, 0.4, rdt)
	# A missed flight gate is exactly when the pilot still needs the written direction.
	var collapse: bool = on and not tr_data.get("keep_open", false) and (rest.tr > 14.0 or (fight and rest.tr > 2.5))
	var rk := HK.tw(tr_rest_k, 1.0 if collapse else 0.0, 0.5, rdt)
	var lk := HK.tw(tr_lb_k, 1.0 if lb else 0.0, 0.4, rdt)
	if ok != tr_on_k or rk != tr_rest_k or lk != tr_lb_k:
		tr_on_k = ok
		tr_lb_k = lk
		if rk != tr_rest_k:
			tr_rest_k = rk
			_layout_tracker()
		var e := HK.ease(ok)
		tracker.modulate.a = e * (1.0 - lk) * lerpf(1.0, 0.82, HK.ease(rk))
		tracker.position.x = size.x - (123.0 if ui.touch != null else 22.0) - TR_W + 12.0 * (1.0 - e)
		tracker.visible = ok > 0.0
	if tr_flash < 1.0:
		tr_flash = minf(1.0, tr_flash + rdt)
		tr_box.set_param("out_a_c", T.rgba(236, 217, 164, 0.8 * (1.0 - HK.ease(tr_flash))))
	tr_rect = Rect2(tracker.position, tracker.size) if (on and tracker.modulate.a > 0.05) else Rect2()


# ---------------------------------------------------------------------------------------------------------------
# prompt (.hud-prompt): a parchment pill, the key in a night medallion

func _build_prompt() -> void:
	prompt_n = Control.new()
	prompt_n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_n.modulate.a = 0.0
	prompt_n.visible = false
	add_child(prompt_n)
	pr_box = MvBox.make(prompt_n, "parch_pill", Rect2(0, 0, 100, 42))
	pr_key = MvBox.make(prompt_n, "medal_key", Rect2(5, 5, 32, 32))
	pr_key_lb = U.label(pr_key, "", "display", 13, T.BRASS2, 600, 0.02, false, 1.0)
	pr_tx = U.label(prompt_n, "", "display", 15.5, T.INK, 700, 0.06, false, 1.4)


## "E  调查" (key, two spaces, verb) or a plain text; "" hides it.
func prompt(text: String, force := false) -> void:
	if text == pr_text and not force:
		return
	pr_text = text
	pr_on = text != ""
	if not pr_on:
		return
	var m := _pr_re.search(text)
	pr_key.visible = m != null and ui.touch == null
	var tx := text
	if m:
		pr_key_lb.text = m.get_string(1)
		tx = m.get_string(2)
	U.write(pr_tx, tx)
	prompt_n.visible = true
	_layout_prompt()


func _layout_prompt() -> void:
	var x := 5.0
	if pr_key.visible:
		var kw := maxf(32.0, HK.text_w(pr_key_lb) + 12.0)
		pr_key.size = Vector2(kw, 32)
		HK.place(pr_key_lb, roundf((kw - HK.text_w(pr_key_lb)) * 0.5), 0, 32)
		x += kw + 10.0
	var tw := HK.place(pr_tx, x, 0, 21.7)
	pr_tx.position.y += (42.0 - 21.7) * 0.5
	var w := x + tw + 22.0
	pr_box.size = Vector2(w, 42)
	prompt_n.size = Vector2(w, 42)
	var at := roundf(size.x * 0.5 - w * 0.5)
	if ui.touch != null:                # out from under the thumb buttons
		pr_band = ui.touch.prompt_band
		if pr_band.y > 0.0:
			at = maxf(pr_band.x, minf(at, pr_band.y - w))
	prompt_n.position = Vector2(at, size.y - 150.0 - 42.0 + 8.0 * (1.0 - HK.ease(pr_k)))


func _update_prompt(rdt: float) -> void:
	if ui.touch != null and ui.touch.prompt_band != pr_band:
		_layout_prompt()
	var k := HK.tw(pr_k, 1.0 if pr_on else 0.0, 0.18, rdt)
	if k != pr_k:
		pr_k = k
		prompt_n.position.y = size.y - 150.0 - 42.0 + 8.0 * (1.0 - HK.ease(k))
		prompt_n.visible = k > 0.0
	prompt_n.modulate.a = HK.ease(pr_k) * wh_a


# ---------------------------------------------------------------------------------------------------------------
# key hints (.hud-hints): bottom left; the ride chip on the broom / gliding; they rest after 12 s on the same set

func _build_hints() -> void:
	hints = Control.new()
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cg.add_child(hints)
	ride = Control.new()
	ride.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ride.visible = false
	hints.add_child(ride)
	ride_box = MvBox.make(ride, "glass_chip2", Rect2(), {"radius": Vector4.ONE * 13.0})
	ride_ic = U.icon(ride, "broom", 15, T.BRASS2)
	ride_ic.position = Vector2(9, 5.5)
	ride_lb = U.label(ride, "", "display", 12.5, T.BRASS2, 600, 0.14, false, 1.0)
	hint_back = MvBox.make(hints, "", Rect2(), {
		"radius": Vector4.ONE * 9, "fill_kind": 1, "fill_angle": 90.0,
		"fill0": Color("#0a142fd8"), "fill1": Color("#102336b2"),
		"ring_a": Vector2(0, 1), "ring_a_c": T.a(T.BRASS2, 0.33)})
	hint_rows = Control.new()
	hint_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints.add_child(hint_rows)


func _layout_hints() -> void:
	var rows := hint_rows.get_children()
	var columns := 2 if rows.size() > 3 else 1
	var line_count := ceili(float(rows.size()) / columns)
	var left := 0.0
	var right := 0.0
	for i in rows.size():
		if i % columns == 0:
			left = maxf(left, rows[i].size.x)
		else:
			right = maxf(right, rows[i].size.x)
	var h := line_count * 31.0 + 13.0
	var top := 34.0 if ride.visible and line_count else 0.0
	hints.position = Vector2(22, size.y - 22.0 - top - (h if line_count else 26.0))
	ride.position = Vector2(0, 0)
	hint_rows.position = Vector2(13, top + 11)
	hint_back.position = Vector2(0, top)
	hint_back.visible = line_count > 0
	hint_back.size = Vector2(left + right + (22 if columns > 1 else 0) + 32, h)
	for i in rows.size():
		rows[i].position = Vector2(0 if i % columns == 0 else left + 22, floorf(float(i) / columns) * 31.0)


func _hint_row(action: String, text_key: String) -> void:
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_rows.add_child(row)
	var kc := U.keycap(row, ui.input.key_label(action))
	var l := U.tlabel(row, "ui.hint." + text_key, {}, "body", 15, T.STAR, 500, 0.04, false, 1.0)
	HK.place(l, kc.size.x + 9.0, 0, 22)
	row.size = Vector2(kc.size.x + 9.0 + HK.text_w(l), 22)


func _build_hint_rows(v: Dictionary, known: int) -> void:
	var on: bool = ui.settings.get_value("hints", true) != false if ui.settings else true
	var g: bool = ui.model.ability("guard")
	var b: bool = ui.model.ability("broom") and not v.broom_locked
	var k := -1 if not on else (-2 if v.on_broom else (-3 if v.gliding else known * 4 + (2 if g else 0) + (1 if b else 0)))
	if on and v.wind_landing:
		k = -4
	elif k >= 0:
		var craft = G.sys("craft")
		if craft:
			if craft.mode == "aim":
				k = -5
			elif craft.mode == "hold":
				k = -7 if craft.ready_to_tie else -6
			elif craft.rewind and craft.rewind.mode != "off":
				k = -8
	if k == hint_key:
		return
	hint_key = k
	rest.hint = 0.0
	for c in hint_rows.get_children():
		hint_rows.remove_child(c)
		c.queue_free()
	if on and not v.wind_landing:
		if k in [-5, -6, -7]:
			_hint_row("attack", "threadGrab" if k == -5 else ("threadTie" if k == -7 else "threadPlace"))
			if k != -5:
				_hint_row("guard", "threadRotate")
				_hint_row("cast", "threadCut")
			_hint_row("thread", "threadOff")
		elif k == -8:
			_hint_row("attack", "rewindTarget")
			_hint_row("rewind", "rewindOff")
		elif v.on_broom:
			_hint_row("jump", "ascend")
			_hint_row("descend", "descend")
			_hint_row("sprint", "boost")
			_hint_row("broom", "dismount")
		elif v.gliding:
			_hint_row("jump", "glide")
		else:
			_hint_row("attack", "attack")
			if known > 0:
				_hint_row("cast", "cast")
			_hint_row("dodge", "dodge")
			if g:
				_hint_row("guard", "guard")
			if b:
				_hint_row("broom", "broom")
			if known > 1:
				_hint_row("wheel", "wheel")
	_layout_hints()


func _update_ride(v: Dictionary) -> void:
	var rk := "broom" if v.on_broom else ("glide" if v.gliding else "")
	if v.wind_landing:
		rk = "returnWind"
	if rk == ride_key:
		return
	ride_key = rk
	ride.visible = rk != ""
	if rk != "":
		ride_ic.set_icon("wind" if v.wind_landing else ("broom" if rk == "broom" else "wings"), T.BRASS2)
		ride_lb.text = U.t("ui.hud." + rk)
		var tw := HK.place(ride_lb, 9 + 15 + 7, 0, 26)
		ride.size = Vector2(31 + tw + 12, 26)
		ride_box.size = ride.size
	_layout_hints()


# ---------------------------------------------------------------------------------------------------------------
# API (ui.gd forwards here)

func set_markers(list: Array, layer: String = "main") -> void:
	pins.set_markers(list, layer)


## {name, sub, hp, max, kind: boss|duel|shade, color|element}; {} hides
func boss_bar(d: Dictionary = {}) -> void:
	bars.boss_set(d)


## {value: 0..1 (her share)}; {} hides
func struggle(d: Dictionary = {}) -> void:
	bars.struggle_set(d)


# ---------------------------------------------------------------------------------------------------------------
# frame

func update(rdt: float) -> void:
	var mode: String = G.mode
	var play := mode == "play"
	var inp = G.sys("input")
	hand_indicator.refresh(inp.hand if play and inp else null, size, tr_rect.end.y)
	finger_cursor.refresh(inp.hand if play and inp else null)
	var show := play or mode == "talk" or mode == "cutscene"
	var lens = G.sys("camera") if play else null
	var inset: bool = lens != null and lens.get("showing_detail") == true
	var pair: bool = lens != null and lens.get("showing_pair") == true
	var sa := 0.0 if inset else HK.tw(show_a, 1.0 if show else 0.0, 0.35, rdt)
	if sa != show_a:
		show_a = sa
		modulate.a = sa
		visible = sa > 0.0
	cg_a = HK.tw(cg_a, 1.0 if play and not pair else 0.0, 0.3, rdt)
	cg.modulate.a = cg_a
	var wh = ui.scr("wheel")
	var wheel_on: bool = wh != null and wh.get("open") == true
	wh_a = HK.tw(wh_a, 0.0 if wheel_on else 1.0, 0.15, rdt)
	aim.cross.modulate.a = wh_a
	pins.modulate.a = wh_a
	var st = ui.scr("stage")
	var lb: bool = pair or mode == "talk" or (st != null and st.get("letterboxed") == true)
	# marker names yield to the place-name card (web --mv-yield)
	var card_on: bool = st != null and st.get("ban_t") is float and st.get("ban_t") >= 0.0
	yield_a = HK.tw(yield_a, 0.0 if card_on else 1.0, 0.4, rdt)
	_update_prompt(rdt)
	if not show:
		_update_tracker(rdt, false, lb)
		return
	var model = ui.model
	var v: Dictionary = model.vitals()
	var fight: bool = model.in_combat() or bars.b_on
	compass.marks.visible = not bars.b_on
	var ch: float = model.charge()
	var whole: bool = v.hp >= v.max_hp - 0.5 and v.mana >= v.max_mana - 0.5 and not v.dead
	rest.vit = 0.0 if (fight or not whole) else rest.vit + rdt
	rest.hint += rdt
	rest.tr += rdt
	rest.dial = 0.0 if (fight or not whole or ch > 0.02) else rest.dial + rdt
	crest.update(v, model.veil(), rest.vit > 4.0, rdt)
	_update_purse(rdt)
	var s: Dictionary = dial.update(rdt, v)
	if dial.swapped:
		dial.swapped = false
		rest.dial = 0.0
	dial.set_rest(rest.dial > 9.0, rdt)
	_build_hint_rows(v, dial.known())
	_update_ride(v)
	if ui.touch != null:
		ride.visible = false
	hints_a = move_toward(hints_a, 0.64 if (rest.hint > 12.0 and not fight) else 1.0, rdt * 0.72 / 0.8)
	hints.modulate.a = hints_a * wh_a
	_update_tracker(rdt, fight, lb)
	# crosshair: warm when the aim rests on something that can be hit; the charge ring in the element's colour
	var player = model.sys("player")
	var aim_o = model.prop(player, P_AIM)
	var hot: bool = gallery_aim or (aim_o != null and model.prop(aim_o, P_TARGET) != null)
	var tint: Color = s.get("color", AIM_DEF)
	if inp and ch <= 0.0:
		# a shared key held down: the ring fills until its second art answers
		for a in HELD_ARTS:
			var k: float = inp.split.progress(a[0])
			if k > 0.25:
				ch = k
				tint = G.sys("spells").Book.color(a[1])
	aim.update_cross(hot, ch, tint, rdt)
	bars.update(rdt, keys.get("attack", ""))
	_late(rdt, player, fight or ch > 0.02)


## everything pinned to a point of the world (web late(); here in the same frame, after the model reads)
func _late(rdt: float, player, focused: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null and G.camera != null and is_instance_valid(G.camera):
		cam = G.camera
	var heading := 0.0
	if cam:
		var fwd := -cam.global_transform.basis.z
		heading = atan2(fwd.x, -fwd.z) * RAD2DEG
		if heading < 0.0:
			heading += 360.0
	compass.set_heading(heading)
	var fp := Vector3.ZERO
	var has_fp := false
	var pp = ui.model.prop(player, P_POS)
	if pp is Vector3:
		fp = pp
		has_fp = true
	elif player is Node3D:
		fp = player.global_position
		has_fp = true
	elif cam:
		fp = cam.global_position
		has_fp = true
	if pins.count:
		var combat = ui.model.sys("combat")
		var duel = ui.model.prop(combat, P_DUEL)
		var in_duel: bool = duel != null and duel != false
		var occupied := tr_rect
		if hand_indicator.visible:
			var card := hand_indicator.get_rect()
			occupied = occupied.merge(card) if occupied.has_area() else card
		pins.update(cam, size, fp, has_fp, heading, occupied, in_duel, yield_a, focused)
	_update_lock(cam, rdt)


func _update_lock(cam: Camera3D, rdt: float) -> void:
	var tg = gallery_lock
	if tg == null:
		tg = ui.model.prop(ui.model.sys("combat"), P_LOCK)
	if tg == null or cam == null or ui.model.prop(tg, P_DEAD, false) == true:
		aim.update_lock(false, Vector2.ZERO, 1.0, -1.0, rdt)
		return
	var pos = ui.model.prop(tg, P_POS)
	if not (pos is Vector3):
		pos = tg.global_position if tg is Node3D else null
	if pos == null:
		aim.update_lock(false, Vector2.ZERO, 1.0, -1.0, rdt)
		return
	var hgt := float(ui.model.prop(tg, P_HEIGHT, 1.4))
	var wp: Vector3 = pos + Vector3(0, hgt * 0.55, 0)
	var vv := cam.global_transform.affine_inverse() * wp
	if vv.z > -0.2:
		aim.update_lock(false, Vector2.ZERO, 1.0, -1.0, rdt)
		return
	var vs := get_viewport().get_visible_rect().size
	var sp := cam.unproject_position(wp)
	var nx := sp.x / vs.x * 2.0 - 1.0
	var ny := 1.0 - sp.y / vs.y * 2.0
	if absf(nx) > 1.05 or absf(ny) > 1.05:
		aim.update_lock(false, Vector2.ZERO, 1.0, -1.0, rdt)
		return
	var sc := clampf(float(ui.model.prop(tg, P_RADIUS, 0.6)) * 2.4 * size.y / (-vv.z * 1.15 * 56.0), 0.7, 2.6)
	var hp = ui.model.prop(tg, P_HP)
	var mx := float(ui.model.prop(tg, P_MAXHP, 0.0))
	var f := clampf(float(hp) / mx, 0.0, 1.0) if (hp != null and mx > 0.0) else 1.0
	aim.update_lock(true, Vector2((nx * 0.5 + 0.5) * size.x, (-ny * 0.5 + 0.5) * size.y), sc, f, rdt,
		gallery_lock == null and bool(ui.model.prop(ui.model.sys("combat"), P_COVER, false)),
		(tg is Dictionary and tg.get("fran", false)) or ui.model.prop(tg, P_KIND) == "fran_spar")


# ---------------------------------------------------------------------------------------------------------------
# gallery (ui/gallery/gallery.gd): hud, hud-boss, hud-duel, hud-struggle

func gallery(scene: String) -> bool:
	if not scene in ["hud", "hud-boss", "hud-duel", "hud-struggle"]:
		return false
	var smp: Dictionary = ui.model.sample
	var inv: Dictionary = smp.get("inventory", {}).duplicate()
	inv["stardust"] = 1280
	inv["dango"] = 3
	smp["inventory"] = inv
	var vit: Dictionary = smp.get("vitals", {}).duplicate()
	vit["wet"] = scene == "hud"
	smp["vitals"] = vit
	var cam := _gallery_cam()
	set_tracker({"title": G.t("story.quests.apprentice.title"), "objective": G.t("story.quests.apprentice.steps.chores"),
		"progress": {"n": 2, "max": 5}})
	match scene:
		"hud":
			set_markers([
				{"id": "q", "pos": Vector3(14, 0, -60), "kind": "quest", "label": G.t("world.place.bellkeep")},
				{"id": "fran", "pos": Vector3(-9, -1.2, -22), "kind": "npc", "label": G.t("story.name.fran")},
				{"id": "lan", "pos": Vector3(50, 0, 30), "kind": "lantern"},
				{"id": "boss", "pos": Vector3(-40, 0, 25), "kind": "boss", "label": G.t("combat.boss.oboroga")},
				{"id": "save", "pos": Vector3(-60, 0, -40), "kind": "save"},
			])
			ui.prompt_action("interact", "core.interact.default")
		"hud-boss":
			vit["hp"] = 30.0
			smp["in_combat"] = true
			smp["cooldown"] = 0.35
			boss_bar({"name": G.t("combat.boss.oboroga"), "sub": G.t("combat.boss.sub.oboroga"), "hp": 640.0, "max": 1000.0, "kind": "boss"})
			gallery_lock = {"pos": Vector3(1.6, 0, -18), "height": 1.8, "radius": 0.9, "hp": 640.0, "max_hp": 1000.0}
			set_markers([{"id": "boss", "pos": Vector3(1.6, 0, -18), "kind": "boss"}])
		"hud-duel":
			smp["in_combat"] = true
			smp["selected"] = "wind"
			smp["charge"] = 0.72
			smp["gauge"] = 1.0
			var ab: Dictionary = smp.get("abilities", {}).duplicate()
			ab["kinkan"] = true
			smp["abilities"] = ab
			gallery_aim = true
			ui.duel_bars({"enemy": {"name": G.t("story.name.fran"), "sub": G.t("ui.hud.duel"), "hp": 380.0, "max": 600.0, "element": "sun"}})
			gallery_lock = {"pos": Vector3(-0.4, 0, -9), "height": 1.6, "radius": 0.6, "hp": 380.0, "max_hp": 600.0}
		"hud-struggle":
			smp["in_combat"] = true
			smp["selected"] = "sun"
			boss_bar({"name": G.t("combat.boss.oboroyo"), "sub": G.t("combat.boss.sub.oboroyo"), "hp": 720.0, "max": 1000.0, "kind": "shade"})
			struggle({"value": 0.58})
	if cam and scene == "hud":
		_x_check(cam)
	return true


func _gallery_cam() -> Camera3D:
	var cam := get_viewport().get_camera_3d()
	if cam:
		return cam
	if G.world_root == null:
		return null
	cam = Camera3D.new()
	cam.name = "HudGalleryCam"
	cam.fov = 70.0
	G.world_root.add_child(cam)
	cam.position = Vector3(0, 1.6, 0)
	cam.current = true
	return cam


## X check: Camera3D.unproject_position vs canvas units under canvas_items stretch (written to .tmp/ui/hud/xcheck.txt)
func _x_check(cam: Camera3D) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var d := 10.0
	var top := cam.global_transform * Vector3(0, tan(deg_to_rad(cam.fov * 0.5)) * d, -d)
	var ahead := cam.global_transform * Vector3(0, 0, -d)
	var vr := get_viewport().get_visible_rect().size
	var lines := [
		"window px %s · visible_rect %s · hud size %s" % [str(get_window().size), str(vr), str(size)],
		"ahead → %s (expect centre of visible_rect %s)" % [str(cam.unproject_position(ahead)), str(vr * 0.5)],
		"top edge → %s (expect y 0)" % str(cam.unproject_position(top)),
	]
	var f := FileAccess.open("res://.tmp/ui/hud/xcheck.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")
	for l in lines:
		print("[hud-x] ", l)
