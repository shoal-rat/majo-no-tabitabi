class_name CombatText
extends Control
## Floating combat text in the web #47 look (web src/fx/text.js): damage numbers, status words and her callouts, laid
## over the 3D view (a child of G.ui_root, so it is drawn in sRGB after the HDR look pass) and kept the same size on
## screen near and far.
##   look   lettering by hand (docs/systems/ui.md "Sketchbook"): the kai face pressed hard in white body colour with a thin
##          edge of ink, tilted a few degrees, on a short dry stroke of the brush in the label's colour, no two of the
##          same length; a chip has no stroke, its own white is tinted. Big hits carry their element's pictogram (a star
##          for none).
##   kinds  dmg   numbers: big hits (≥ 30, shatter, a broken ward, a crit or reaction ≥ 18) pop 1.6 → 1 and take two
##                lanes; smaller hits of one element on one target roll into ONE number while they keep coming
##                (≤ 0.55 s apart, ≤ 3 s), growing from a faint chip (< 12) to a full number.
##          word  a status word; the same word on the same target within 1 s becomes 「失衡 ×3」.
##          call  her own moment (弹开了): small, beside her left shoulder; the one before it moves up a row.
## Two stacks flank each target's name plate. Keep the centre free for
## the ward, status icons and enemy telegraphs, even during a long combo.

const TEXT_K := 0.060
const LANE := 0.78
const LANE0 := 0.40
const ROWS := 3
const MAXL := ROWS * 2
const DMG_ORDER := [0, 3, 1, 4, 2, 5]
const WORD_ORDER := [3, 0, 4, 1, 5, 2]
const MERGE_GAP := 0.55
const ROLL_MAX := 3.0
const WORD_GAP := 1.0
const CHIP_MAX := 12.0
const HOLD := {"chip": 0.62, "num": 0.85, "big": 1.25}
const SIZE := {"chip": 0.46, "num": 0.68, "big": 1.08, "word": 0.50, "call": 0.57, "legacy": 0.59}
const CAP := 48
const FONT_PX := 56
const GLYPH := ["fire", "water", "ice", "wind", "thunder", "earth", "moon"]
const GOUACHE := Color("#fffaf0")
const INK := Color("#2a1a1c")
const Tok = preload("res://ui/theme/mv_tok.gd")
const Brush = preload("res://ui/widgets/mv_draw.gd")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")

var time := 0.0
var _pool: Array = []         # entries
var _live: Array = []
var _targets: Dictionary = {} # target instance id -> {lanes: PackedFloat64Array(MAXL), roll: {el: entry}, words: {text: entry}}
var _font: Font
var spawned := 0


func _ready() -> void:
	name = "combat_text"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_priority = 110   # after the lens and all impacts, before foe plates
	_font = MvFonts.display(800, 0.0, FONT_PX)
	for i in CAP:
		_pool.append(_make())


func _make() -> Dictionary:
	var root := Node2D.new()
	root.visible = false
	add_child(root)
	var box := Node2D.new()      # condense (numbers) and slant (words) live here; root carries position and pop
	root.add_child(box)
	var e := {"paint": Color.WHITE, "seed": 0.0, "style": "num"}
	var wash := Control.new()    # drawn when the text changes, not every frame
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.draw.connect(func():
		Brush.brush(wash, Rect2(Vector2.ZERO, wash.size), e.paint, e.paint.lightened(0.08), e.seed * 9.0, 1.0, 4 if e.style == "big" else 3))
	box.add_child(wash)
	var front := Label.new()
	front.add_theme_font_override("font", _font)
	front.add_theme_font_size_override("font_size", FONT_PX)
	front.add_theme_constant_override("outline_size", 9)
	front.add_theme_color_override("font_outline_color", INK)
	front.add_theme_constant_override("shadow_offset_x", 0)
	front.add_theme_constant_override("shadow_offset_y", 3)
	front.add_theme_constant_override("shadow_outline_size", 13)
	front.add_theme_color_override("font_shadow_color", Color(INK, 0.35))
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(front)
	var glyph := TextureRect.new()
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.size = Vector2(FONT_PX, FONT_PX) * 0.7
	glyph.visible = false
	box.add_child(glyph)
	e.merge({"root": root, "box": box, "wash": wash, "front": front, "glyph": glyph, "alive": false,
		"target": null, "tkey": 0, "el": "", "sum": 0.0, "count": 0, "last": 0.0, "born": 0.0, "end": 0.0,
		"lane": -1, "lanes": 1, "text": "", "bump": -9.0, "pos": Vector3.ZERO, "color": Color.WHITE, "size": 0.84,
		"w": 0.0, "word": "", "lift": 0.0, "lifted": 0.0})
	return e


# ---- spawn ---------------------------------------------------------------------------------------------------------

## text(pos, str, opts): opts {kind: dmg | word | call, target, n, el, big, color, size, dur}
func text(pos: Vector3, s: String, o: Dictionary = {}) -> void:
	if s == "":
		return
	var kind: String = str(o.get("kind", ""))
	var col: Color = CombatFx.color_of(o.get("color", Color("#ffc24e")))
	var tgt = o.get("target")
	if kind == "dmg":
		_dmg(pos, s, col, o, tgt)
	elif kind == "word" or kind == "call":
		_word(pos, s, col, o, tgt, kind == "call")
	else:
		var e := _take()
		_setup(e, pos, s, col, "legacy", null, float(o.get("dur", 1.1)), float(o.get("size", 1.0)) * SIZE.legacy)


func _dmg(pos: Vector3, s: String, col: Color, o: Dictionary, tgt) -> void:
	var n := float(o.get("n", float(s)))
	var el: String = str(o.get("el", ""))
	var big: bool = o.get("big", false)
	var T = _tinfo(tgt)
	if not big and T != null:
		var r = T.roll.get(el)
		if r != null and r.alive and r.target == tgt and r.el == el and (r.style == "chip" or r.style == "num") \
				and time - r.last <= MERGE_GAP and time - r.born < ROLL_MAX:
			r.sum += n
			r.count += 1
			r.last = time
			r.bump = time
			var st := "chip" if r.sum < CHIP_MAX else "num"
			if st != r.style:
				r.style = st
				r.size = SIZE[st]
			r.end = time + HOLD[st]
			T.lanes[r.lane] = maxf(T.lanes[r.lane], r.end)
			r.pos = pos
			_set_text(r, str(int(r.sum)), col, true)
			return
	var e := _take()
	var st2 := "big" if big else ("chip" if n < CHIP_MAX else "num")
	_setup(e, pos, s, col, st2, tgt, HOLD[st2], SIZE[st2], true)
	e.sum = n
	e.count = 1
	e.el = el
	if big:
		var gname: String = el if GLYPH.has(el) else "star"
		e.glyph.texture = MvArt.icon(gname, 28.0, GOUACHE)
	elif T != null:
		T.roll[el] = e


func _word(pos: Vector3, s: String, col: Color, o: Dictionary, tgt, call: bool) -> void:
	var T = _tinfo(tgt) if not call else null
	if T != null:
		var w = T.words.get(s)
		if w != null and w.alive and w.target == tgt and w.style == "word" and w.word == s and time - w.last <= WORD_GAP:
			w.count += 1
			w.last = time
			w.bump = time
			w.end = time + float(o.get("dur", 1.2))
			T.lanes[w.lane] = maxf(T.lanes[w.lane], w.end)
			_set_text(w, s + " " + G.t("fx.repeat", {"n": w.count}), col, false)
			return
	var e := _take()
	var st := "call" if call else "word"
	_setup(e, pos, s, col, st, tgt, float(o.get("dur", 0.9 if call else 1.2)), SIZE[st] * float(o.get("size", 1.0)), false)
	e.count = 1
	e.word = s
	if T != null:
		T.words[s] = e
	if call:                      # what she called out a moment ago makes room above
		for x in _live:
			if x.style == "call" and not is_same(x, e):
				x.lift += 1.15 * maxf(1.0, e.size / maxf(x.size, 0.01))


func _tinfo(tgt):
	if tgt == null or not (tgt is Object):
		return null
	var k: int = tgt.get_instance_id()
	if not _targets.has(k):
		var lanes := PackedFloat64Array()
		lanes.resize(MAXL)
		lanes.fill(-1.0)
		_targets[k] = {"lanes": lanes, "roll": {}, "words": {}}
	return _targets[k]


func _take() -> Dictionary:
	var e: Dictionary
	if not _pool.is_empty():
		e = _pool.pop_back()
	else:
		# every label is on screen: end the one that ends first
		var best = null
		for x in _live:
			if best == null or x.end < best.end:
				best = x
		_release(best)
		e = _pool.pop_back()
	_live.append(e)
	spawned += 1
	return e


func _setup(e: Dictionary, pos: Vector3, s: String, col: Color, style: String, tgt, hold: float, sz: float, num := false) -> void:
	e.alive = true
	e.style = style
	e.target = tgt
	e.tkey = tgt.get_instance_id() if tgt is Object else 0
	e.pos = pos
	e.born = time
	e.last = time
	e.end = time + hold
	e.size = sz
	e.bump = -9.0
	e.lift = 0.0
	e.lifted = 0.0
	e.seed = randf()
	e.glyph.visible = style == "big"    # reserve its width before centring the text
	e.lanes = 2 if style == "big" else 1
	e.lane = -1
	if tgt is Object and style != "call":
		var T = _tinfo(tgt)
		var lanes: PackedFloat64Array = T.lanes
		var best := INF
		for i in (WORD_ORDER if style == "word" else DMG_ORDER):
			if i % ROWS + e.lanes > ROWS:
				continue
			var until := 0.0
			for j in e.lanes:
				until = maxf(until, lanes[i + j])
			if until < best:
				best = until
				e.lane = i
			if best <= time:
				break
		# More hits than available rows. Retire only the labels in the
		# first span due to expire, so the newest hit can still be read.
		if best > time:
			for k in range(_live.size() - 1, -1, -1):
				var old: Dictionary = _live[k]
				if old.tkey != e.tkey or is_same(old, e) or old.lane < 0:
					continue
				if old.lane < e.lane + e.lanes and old.lane + old.lanes > e.lane:
					_release(old)
		for j in e.lanes:
			lanes[e.lane + j] = e.end
	_set_text(e, s, col, num)
	e.root.visible = false   # wait for the current camera projection


func _set_text(e: Dictionary, s: String, col: Color, num: bool) -> void:
	e.text = s
	e.color = col
	e.paint = _paint(col)
	e.front.text = s
	e.front.size = Vector2.ZERO
	e.front.reset_size()
	var chip: bool = e.style == "chip"
	e.front.add_theme_color_override("font_color", GOUACHE.lerp(col, 0.4 if chip else 0.0))
	# centre the label on the box origin; numbers a little condensed
	var ls: Vector2 = e.front.size
	var w := ls.x
	var gw: float = e.glyph.size.x * 1.05 if e.glyph.visible else 0.0
	e.front.position = Vector2(-w * 0.5 + gw * 0.5, -ls.y * 0.5)
	e.glyph.position = Vector2(-w * 0.5 - gw * 0.5 - 2.0, -e.glyph.size.y * 0.5)
	e.box.scale = Vector2(0.9 if num else 1.0, 1.0)
	e.box.rotation = deg_to_rad(lerpf(-6.5, -2.0, e.seed))
	# the stroke under it: a number stands on it, a word lies in it
	e.wash.visible = not chip
	if not chip:
		var full: bool = e.style != "num"
		var long: float = w + gw + FONT_PX * lerpf(1.0, 1.8, fposmod(e.seed * 7.0, 1.0))
		e.wash.size = Vector2(long, FONT_PX * (1.12 if full else 0.62))
		e.wash.position = Vector2(-(w + gw) * 0.5 - FONT_PX * 0.36, -FONT_PX * (0.54 if full else 0.08))
		e.wash.queue_redraw()
	e.w = (w + gw) * (0.9 if num else 1.0) / float(FONT_PX)   # width in heights


## The label's colour as pigment: an element's wash, any other colour as deep as white letters need.
static func _paint(col: Color) -> Color:
	for el in Tok.EL_COLOR:
		if col.is_equal_approx(Tok.EL_COLOR[el]):
			return Tok.EL_WASH[el]
	var c := Color.from_hsv(col.h, minf(1.0, col.s * 1.5 + 0.12), col.v)
	var l := c.get_luminance()
	return c.darkened(1.0 - 0.48 / l) if l > 0.48 else c


func _release(e) -> void:
	if e == null or not e.alive:
		return
	e.alive = false
	if e.lane >= 0 and _targets.has(e.tkey):
		var lanes: PackedFloat64Array = _targets[e.tkey].lanes
		for j in e.lanes:
			if lanes[e.lane + j] == e.end:
				lanes[e.lane + j] = -1.0
	e.target = null
	e.root.visible = false
	_live.erase(e)
	_pool.append(e)


func clear() -> void:
	for e in _live.duplicate():
		_release(e)
	_targets.clear()


func live_count() -> int:
	return _live.size()


## How high the labels over target reach, in size units above its anchor (0 = none).
func text_top(target) -> float:
	if not (target is Object):
		return 0.0
	var T = _targets.get(target.get_instance_id())
	if T == null:
		return 0.0
	var top := 0.0
	for i in MAXL:
		if T.lanes[i] > time:
			top = maxf(top, LANE0 + ((i % ROWS) + 1) * LANE)
	return top


## top (size units) in screen pixels at depth for a camera of focal length focal (px).
func text_px(top: float, depth: float, focal: float) -> float:
	var u := clampf(depth * TEXT_K, 0.3, 9.0)
	return top * u / maxf(depth, 0.01) * focal


# ---- per frame (real time: labels keep moving through hit-stop) ------------------------------------------------------

func _process(dt: float) -> void:
	var combat = G.sys("combat")
	step(combat.rdt if combat and combat.get("rdt") != null else dt)


func step(rdt: float) -> void:
	time += rdt
	if _live.is_empty():
		if not _targets.is_empty():
			_targets.clear()
		return
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp else null
	if cam == null:
		return
	var vs := vp.get_visible_rect().size
	# unproject_position returns viewport coordinates. A CanvasLayer can
	# carry a separate UI scale, including in off-screen and ultrawide views.
	var canvas := get_global_transform_with_canvas().affine_inverse()
	var focal := vs.y * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
	var P = G.sys("player")
	for i in range(_live.size() - 1, -1, -1):
		var e: Dictionary = _live[i]
		var left: float = e.end - time
		if left <= 0.0:
			_release(e)
			continue
		var tg = e.target
		var wp: Vector3 = e.pos
		if e.style == "call" and P != null:
			wp = P.pos + Vector3(0, 2.1, 0)
		elif tg is Object and is_instance_valid(tg) and not tg.get("dead"):
			var tp = tg.get("pos")
			if tp is Vector3:
				wp = Vector3(tp.x, tp.y + float(tg.get("height")) + 0.25, tp.z)
				e.pos = wp
		if cam.is_position_behind(wp):
			e.root.visible = false
			continue
		var depth := -(cam.global_transform.affine_inverse() * wp).z
		var sp := cam.unproject_position(wp)
		var u := clampf(depth * TEXT_K, 0.04 if e.style == "call" else 0.3, 9.0)
		var unit := u / maxf(depth, 0.01) * focal         # one size unit in pixels
		var age: float = time - e.born
		var pop := 1.0
		var fade_in := 0.04
		var fade_out := 0.22
		var row := float(maxi(0, e.lane) % ROWS) + (0.5 if e.lanes == 2 else 0.0)
		var off := Vector2(0.0, LANE0 + row * LANE)
		match e.style:
			"chip":
				var s: float = e.seed * 2.0 - 1.0
				var a := minf(age / 0.55, 1.0)
				off += Vector2(s * 0.3 * a, 0.16 * sin(a * 2.4))
				pop = lerpf(0.75, 1.0, smoothstep(0.0, 0.08, age))
				fade_out = 0.16
			"num":
				pop = lerpf(0.6, 1.22, age / 0.07) if age < 0.07 else lerpf(1.22, 1.0, clampf((age - 0.07) / 0.12, 0.0, 1.0))
				off.y += 0.12 * (1.0 - exp(-age * 6.0))
			"big":
				pop = 1.0 + 0.6 * exp(-age * 6.5) * cos(age * 21.0)
				fade_in = 0.02
				off.y += 0.14 * (1.0 - exp(-age * 5.0))
			"word":
				var k := smoothstep(0.0, 0.18, age)
				off.x -= 0.22 * (1.0 - k)
				pop = lerpf(1.14, 1.0, k)
				off.y += 0.1 * (1.0 - exp(-age * 6.0))
			"call":
				e.lifted = lerpf(e.lifted, e.lift, 1.0 - exp(-rdt * 16.0))
				off = Vector2(-(0.5 * e.w * e.size + 0.12), 0.3 + 0.2 * (1.0 - exp(-age * 5.0)) + e.lifted * e.size)
				pop = lerpf(1.18, 1.0, smoothstep(0.0, 0.14, age))
			_:
				var dur: float = e.end - e.born
				var rise := 1.0 - pow(1.0 - minf(age / (dur * 0.8), 1.0), 3.0)
				off = Vector2((e.seed - 0.5) * 1.2 * rise * e.size, 0.2 / maxf(u, 0.01) + 1.1 * rise / maxf(u, 0.01))
				pop = lerpf(0.3, 1.3, age / 0.12) if age < 0.12 else lerpf(1.3, 1.0, clampf((age - 0.12) / 0.14, 0.0, 1.0))
				fade_out = 0.3 * dur
		var b: float = time - e.bump
		if b >= 0.0:
			pop *= 1.0 + 0.26 * exp(-b * 15.0)
		var gone := 1.0 - smoothstep(0.0, fade_out, left)
		off.y += 0.22 * gone
		var h: float = e.size * unit * pop
		var px := sp + Vector2(off.x, -off.y) * unit
		if e.lane >= 0:
			var side := 1.0 if e.lane < ROWS else -1.0
			var half_width: float = h * e.w * 0.5
			var gap := minf(vs.x * 0.09, vs.y * 0.098)
			px.x += side * (gap + half_width + unit * smoothstep(0.0, 0.32, age) * 0.32)
			# Move the whole stack together if the enemy crowds the compass.
			px.y += maxf(0.0, vs.y * 0.095 + (LANE0 + ROWS * LANE) * unit - sp.y)
			if sp.x >= 0.0 and sp.x < vs.x:
				px.x = clampf(px.x, half_width, vs.x - half_width)
		if e.style == "call":
			px.x -= 0.6 / maxf(depth, 0.01) * focal
			px = px.clamp(vs * Vector2(0.1, 0.14), vs * Vector2(0.9, 0.86))
		if e.wash.visible:
			e.wash.scale.x = lerpf(0.25, 1.0, smoothstep(0.0, 0.12, age))      # the brush pulls it out
		e.root.visible = true
		e.root.position = canvas * px
		e.root.scale = Vector2.ONE * (h / float(FONT_PX)) * canvas.y.length()
		var al: float = (0.84 if e.style == "chip" else 1.0) * lerpf(0.55, 1.0, smoothstep(0.0, fade_in, age)) * (1.0 - gone)
		e.root.modulate.a = al
