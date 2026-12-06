class_name CombatText
extends Control
## Floating combat text in the web #47 look (web src/fx/text.js): damage numbers, status words and her callouts, laid
## over the 3D view (a child of G.ui_root, so it is drawn in sRGB after the HDR look pass) and kept the same size on
## screen near and far.
##   look   numbers in the display serif at weight 800, condensed to 85 %; words in the brush face with an 8° slant;
##          the fill is a vertical gradient from near-white to the label's colour, a thin dark ink edge tinted to match,
##          a close dark shadow and a faint light glow; big hits carry their element's pictogram (a star for none).
##   kinds  dmg   numbers: big hits (≥ 30, shatter, a broken ward, a crit or reaction ≥ 18) pop 1.6 → 1 and take two
##                lanes; smaller hits of one element on one target roll into ONE number while they keep coming
##                (≤ 0.55 s apart, ≤ 3 s), growing from a faint chip (< 12) to a full number.
##          word  a status word; the same word on the same target within 1 s becomes 「失衡 ×3」.
##          call  her own moment (弹开了): small, beside her left shoulder.
## Labels over a target take lanes above its head (pitch 0.5, lane 0 at 0.34 size units). text_top(target) and
## text_px(top, depth, focal) tell the foe plates how far to rise (the ui asks G.sys("fx") for them; see combat.md).

const TEXT_K := 0.075
const LANE := 0.5
const LANE0 := 0.34
const MAXL := 6
const MERGE_GAP := 0.55
const ROLL_MAX := 3.0
const WORD_GAP := 1.0
const CHIP_MAX := 12.0
const HOLD := {"chip": 0.62, "num": 0.85, "big": 1.25}
const SIZE := {"chip": 0.5, "num": 0.84, "big": 1.48, "word": 0.7, "call": 0.6, "legacy": 0.7}
const CAP := 48
const FONT_PX := 56
const GLYPH := ["fire", "water", "ice", "wind", "thunder", "earth", "moon"]
const GRAD := preload("res://ui/theme/mv_grad.gdshader")
const MvFonts = preload("res://ui/theme/mv_fonts.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")

var time := 0.0
var _pool: Array = []         # entries
var _live: Array = []
var _targets: Dictionary = {} # target instance id -> {lanes: PackedFloat64Array(MAXL), roll: {el: entry}, words: {text: entry}}
var _num_font: Font
var _word_font: Font
var spawned := 0


func _ready() -> void:
	name = "combat_text"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_num_font = MvFonts.display(800, 0.0, FONT_PX)
	_word_font = MvFonts.face("title", 400, 0.0, FONT_PX)
	for i in CAP:
		_pool.append(_make())


func _make() -> Dictionary:
	var root := Node2D.new()
	root.visible = false
	add_child(root)
	var box := Node2D.new()      # condense (numbers) and slant (words) live here; root carries position and pop
	root.add_child(box)
	var back := Label.new()
	back.add_theme_font_size_override("font_size", FONT_PX)
	back.add_theme_constant_override("outline_size", 9)
	back.add_theme_constant_override("shadow_offset_x", 0)
	back.add_theme_constant_override("shadow_offset_y", 4)
	back.add_theme_constant_override("shadow_outline_size", 14)
	back.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(back)
	var front := Label.new()
	front.add_theme_font_size_override("font_size", FONT_PX)
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = GRAD
	m.set_shader_parameter("axis", 1)
	front.material = m
	box.add_child(front)
	var glyph := TextureRect.new()
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.size = Vector2(FONT_PX, FONT_PX) * 0.62
	glyph.visible = false
	box.add_child(glyph)
	return {"root": root, "box": box, "back": back, "front": front, "glyph": glyph, "mat": m, "alive": false,
		"style": "num", "target": null, "tkey": 0, "el": "", "sum": 0.0, "count": 0, "last": 0.0, "born": 0.0, "end": 0.0,
		"lane": -1, "lanes": 1, "text": "", "bump": -9.0, "pos": Vector3.ZERO, "color": Color.WHITE, "size": 0.84, "seed": 0.0,
		"w": 0.0, "word": ""}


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
		if r != null and r.alive and r.target == tgt and time - r.last <= MERGE_GAP and time - r.born < ROLL_MAX and r.style != "big":
			r.sum += n
			r.count += 1
			r.last = time
			r.bump = time
			var st := "chip" if r.sum < CHIP_MAX else "num"
			if st != r.style:
				r.style = st
				r.size = SIZE[st]
			r.end = time + HOLD[st]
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
		e.glyph.texture = MvArt.icon(gname, 22.0, col.lerp(Color.WHITE, 0.35))
		e.glyph.visible = true
	elif T != null:
		T.roll[el] = e


func _word(pos: Vector3, s: String, col: Color, o: Dictionary, tgt, call: bool) -> void:
	var T = _tinfo(tgt) if not call else null
	if T != null:
		var w = T.words.get(s)
		if w != null and w.alive and w.target == tgt and time - w.last <= WORD_GAP:
			w.count += 1
			w.last = time
			w.bump = time
			w.end = time + float(o.get("dur", 1.2))
			_set_text(w, s + " " + G.t("fx.repeat", {"n": w.count}), col, false)
			return
	var e := _take()
	var st := "call" if call else "word"
	_setup(e, pos, s, col, st, tgt, float(o.get("dur", 0.9 if call else 1.2)), SIZE[st] * float(o.get("size", 1.0)), false)
	e.count = 1
	e.word = s
	if T != null:
		T.words[s] = e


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
	e.seed = randf()
	e.glyph.visible = false
	e.lanes = 2 if style == "big" else 1
	e.lane = -1
	if tgt is Object and style != "call":
		var T = _tinfo(tgt)
		var lanes: PackedFloat64Array = T.lanes
		for i in MAXL - e.lanes + 1:
			var free := true
			for j in e.lanes:
				if lanes[i + j] > time:
					free = false
			if free:
				e.lane = i
				break
		if e.lane < 0:
			e.lane = MAXL - e.lanes
		for j in e.lanes:
			lanes[e.lane + j] = maxf(lanes[e.lane + j], e.end)
	_set_text(e, s, col, num)
	e.root.visible = true


func _set_text(e: Dictionary, s: String, col: Color, num: bool) -> void:
	e.text = s
	e.color = col
	var f: Font = _num_font if num else _word_font
	for l in [e.back, e.front]:
		l.text = s
		l.add_theme_font_override("font", f)
		l.size = Vector2.ZERO
		l.reset_size()
	# the label's colour: a gradient from near-white to it, an ink edge tinted to match (web shader vTop / vBot / vInk)
	var top := col.lerp(Color.WHITE, 0.62)
	var bot := Color(col.r * 0.92, col.g * 0.88, col.b * 0.86, 1.0)
	var ink := Color(col.r * 0.09 + 0.022, col.g * 0.09 + 0.016, col.b * 0.09 + 0.045, 0.92)
	e.back.add_theme_color_override("font_color", ink)
	e.back.add_theme_color_override("font_outline_color", ink)
	var ls: Vector2 = e.front.size
	e.mat.set_shader_parameter("c0", top)
	e.mat.set_shader_parameter("c1", top.lerp(bot, 0.5))
	e.mat.set_shader_parameter("c2", bot)
	e.mat.set_shader_parameter("s0", 0.24)
	e.mat.set_shader_parameter("s1", 0.5)
	e.mat.set_shader_parameter("s2", 0.74)
	e.mat.set_shader_parameter("span", ls)
	# centre the label on the box origin; numbers condensed, words slanted
	var w := ls.x
	var gw: float = e.glyph.size.x * 1.05 if e.glyph.visible else 0.0
	e.back.position = Vector2(-w * 0.5 + gw * 0.5, -ls.y * 0.5)
	e.front.position = e.back.position
	e.glyph.position = Vector2(-w * 0.5 - gw * 0.5 - 2.0, -e.glyph.size.y * 0.5)
	e.box.scale = Vector2(0.85 if num else 1.0, 1.0)
	e.box.skew = 0.0 if num else deg_to_rad(-8.0)
	e.w = (w + gw) * (0.85 if num else 1.0) / float(FONT_PX)   # width in heights


func _release(e) -> void:
	if e == null or not e.alive:
		return
	e.alive = false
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
			top = LANE0 + i * LANE + LANE
	return top


## top (size units) in screen pixels at depth for a camera of focal length focal (px).
func text_px(top: float, depth: float, focal: float) -> float:
	var u := clampf(depth * TEXT_K, 0.3, 9.0)
	return top * u / maxf(depth, 0.01) * focal


# ---- per frame (real time: labels keep moving through hit-stop) ------------------------------------------------------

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
	var to_local := size / vs if vs.x > 0.0 and vs.y > 0.0 else Vector2.ONE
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
		var off := Vector2(0.0, LANE0 + maxf(0, e.lane) * LANE)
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
				off = Vector2(-(0.5 * e.w * e.size + 0.12), 0.3 + 0.2 * (1.0 - exp(-age * 5.0)))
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
		var px := sp + Vector2(off.x, -off.y) * unit
		if e.style == "call":
			px.x -= 0.6 / maxf(depth, 0.01) * focal
			px = px.clamp(vs * Vector2(0.1, 0.14), vs * Vector2(0.9, 0.86))
		var h: float = e.size * unit * pop             # label height in pixels
		e.root.visible = true
		e.root.position = px * to_local
		e.root.scale = Vector2.ONE * (h / float(FONT_PX)) * to_local.y
		var al: float = (0.7 if e.style == "chip" else 1.0) * smoothstep(0.0, fade_in, age) * (1.0 - gone)
		e.root.modulate.a = al
