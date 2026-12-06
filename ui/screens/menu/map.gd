extends Control
## 地图 — the map page (web `src/ui/map.js`): an ink-wash map of the island painted progressively (a few ms a frame)
## from the world system's fields — height (hillshade, elevation tints, contours every 25 m, ink coastline), the Veil
## (indigo night with lamp-lights), rivers and roads — under vector roads, the Bellcrown wall and an old-paper vignette;
## over it place names, quest markers, the player's arrow, a focus ring. Side panel: 此处 (where she is), 旅路 passport
## stamps grouped by episode (menu/stamps.gd; a stamp with an anchor flies the map there), the legend, the key hint.
## Drag pans, the wheel or + − zooms, arrows / WASD pan, Enter recentres on her.
## World source: G.sys("world") with height_at / veil_at / river_dist / road_dist / region_at (snake or camel case) and
## sea_level. Without one the page paints a stand-in field drawn from data/gen/world.json (POI hills, the mountain,
## the lake, an east-west coast) with the rivers as vectors — so the page and the gallery work before the bake lands.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const K = preload("res://ui/screens/menu/kit.gd")
const Stamps = preload("res://ui/screens/menu/stamps.gd")

const N := 512                    # base image size (px)
const EXT := 2450.0               # world half-extent painted
const MPP := 2.0 * EXT / N        # metres per pixel
const BIG := ["wilds"]
## broad regions are rings or wide fields: a hand-picked spot for their name
const SPOT := {"sunmeadow": Vector2(-300, 330), "duskwood": Vector2(40, 250), "evernight": Vector2(300, 70)}
const DISTRICTS := ["inn", "roof", "gate", "bellkeep", "lookout"]
const SIDE_W := 232.0
const GAP := 22.0

# ---- the shared base painting (web map.js `base`) ----------------------------------------------------------------
static var _data: PackedByteArray
static var _img: Image
static var tex: ImageTexture
static var _row := 0
static var done := false
static var _hp: PackedFloat32Array
static var _hc: PackedFloat32Array
static var cent: Dictionary = {}
static var sea_col := Color("#608096")
static var vec_rivers := false     # the stand-in field draws the rivers as vectors
static var _src = null             # the world system, or a Field
static var _fns: Dictionary = {}
static var _sea := 0.0
static var _version := 0           # bumps when a repaint finishes (pages rebuild their labels)

## the view (web `view`; tests read it): centre (m) and zoom (1 = the whole island fits the height)
static var view := {"cx": -40.0, "cz": 0.0, "zoom": 1.0}


## The stand-in field: rolling ground, hills at the POIs that carry a height, the mountain, the lake, the coast.
class Field extends RefCounted:
	var noise := FastNoiseLite.new()
	var coast := FastNoiseLite.new()
	var hills: Array = []            # [x, z, r, h]
	var mtn := Vector4(-20, -540, 250, 165)
	var lakes: Array = []            # [x, z, r]
	var isles: Array = []

	func _init() -> void:
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.seed = 7
		noise.frequency = 1.0 / 650.0
		noise.fractal_octaves = 4
		coast.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		coast.seed = 19
		coast.frequency = 1.0 / 900.0
		coast.fractal_octaves = 3
		var w = G.data("world", {})
		var poi: Dictionary = w.get("POI", {}) if w is Dictionary else {}
		for id in poi:
			var p: Dictionary = poi[id]
			if id == "lake":
				lakes.append(Vector3(p.x, p.z, p.r))
			elif id == "lakeisle":
				isles.append(Vector4(p.x, p.z, p.r, p.get("h", 5)))
			elif id == "trialLake" or id == "windshrine":
				continue
			elif p.has("h"):
				hills.append(Vector4(p.x, p.z, p.r, minf(float(p.h), 60.0)))
		var m = w.get("MOUNTAIN") if w is Dictionary else null
		if m is Dictionary:
			mtn = Vector4(m.x, m.z, m.rx, m.rz)

	func height(x: float, z: float) -> float:
		var n := noise.get_noise_2d(x, z)
		var h := 15.0 + 22.0 * n
		# the mountain: a dome over the ellipse with ridges
		var mx := (x - mtn.x) / (mtn.z * 1.9)
		var mz := (z - mtn.y) / (mtn.w * 1.9)
		var md := sqrt(mx * mx + mz * mz)
		if md < 1.0:
			var k := pow(1.0 - md, 1.35)
			h = maxf(h, h + 176.0 * k + 22.0 * k * absf(noise.get_noise_2d(x * 3.0, z * 3.0)))
		for hl in hills:
			var dx: float = x - hl.x
			var dz: float = z - hl.y
			var reach: float = hl.z * 2.6
			if absf(dx) > reach or absf(dz) > reach:
				continue
			var d := sqrt(dx * dx + dz * dz)
			if d < reach:
				var s := 1.0 - smoothstep(hl.z * 0.6, reach, d)
				h = maxf(h, lerpf(h, hl.w + 4.0 * n, s))
		for lk in lakes:
			var d := Vector2(x - lk.x, z - lk.y).length()
			if d < lk.z * 1.1:
				h = minf(h, lerpf(-6.0, h, smoothstep(lk.z * 0.72, lk.z * 1.1, d)))
		for il in isles:
			var d := Vector2(x - il.x, z - il.y).length()
			if d < il.z * 1.6:
				h = maxf(h, lerpf(il.w, h, smoothstep(il.z * 0.6, il.z * 1.6, d)))
		# an east-west landmass: the sea north of z ≈ -1150 and south of z ≈ +1150, and past the field's ends
		var cz := 180.0 * coast.get_noise_1d(x)
		var e := minf(minf(EXT - 70.0 - absf(x) + 90.0 * coast.get_noise_1d(z + 9000.0), z - (-1150.0 + cz)), (1150.0 + 160.0 * coast.get_noise_1d(x + 5000.0)) - z)
		if e < 170.0:
			h = lerpf(-22.0, h, smoothstep(-60.0, 170.0, e))
		return h


static func _world():
	var w = G.sys("world")
	if w and (w.has_method("height_at") or w.has_method("heightAt")):
		return w
	return null


static func _bind_source() -> void:
	var w = _world()
	if w == _src and _src != null:
		return
	_fns.clear()
	if w:
		_src = w
		vec_rivers = false
		for pair in [["h", ["height_at", "heightAt"]], ["v", ["veil_at", "veilAt"]], ["rv", ["river_dist", "riverDist"]],
				["rd", ["road_dist", "roadDist"]], ["rg", ["region_at", "regionAt"]]]:
			for m in pair[1]:
				if w.has_method(m):
					_fns[pair[0]] = Callable(w, m)
					break
		var sl = w.get("sea_level")
		if sl == null:
			sl = w.get("seaLevel")
		_sea = float(sl) if sl != null else 0.0
	else:
		if not (_src is Field):
			_src = Field.new()
		vec_rivers = true
		_fns["h"] = Callable(_src, "height")
		_sea = 0.0


## start over (the world changed under the map: a new source, the trial lake …)
static func repaint() -> void:
	_row = 0
	done = false
	cent.clear()


static func _mix(a: float, b: float, k: float) -> float:
	return a + (b - a) * k


## paint rows for up to budget_ms (web paintRows)
static func idle_paint(budget_ms: float) -> void:
	var prev = _src
	_bind_source()
	if prev != null and prev != _src:
		repaint()
	if done:
		return
	if _data.is_empty():
		_data.resize(N * N * 3)
		_hp.resize(N)
		_hc.resize(N)
	var t0 := Time.get_ticks_usec()
	var hfn: Callable = _fns.h
	var vfn: Callable = _fns.get("v", Callable())
	var rvfn: Callable = _fns.get("rv", Callable())
	var rdfn: Callable = _fns.get("rd", Callable())
	var rgfn: Callable = _fns.get("rg", Callable())
	var sea := _sea
	var first := _row
	while _row < N and (Time.get_ticks_usec() - t0) < budget_ms * 1000.0:
		var j := _row
		var z := -EXT + (j + 0.5) * MPP
		for i in N:
			_hc[i] = hfn.call(-EXT + (i + 0.5) * MPP, z)
		for i in N:
			var x := -EXT + (i + 0.5) * MPP
			var h: float = _hc[i]
			var hl: float = _hc[i - 1] if i > 0 else h
			var hu: float = _hp[i] if j > 0 else h
			var v: float = vfn.call(x, z) if vfn.is_valid() else 0.0
			# hillshade, light from the north-west
			var sh := clampf(((hl - h) + (hu - h)) * 0.16, -1.0, 1.0)
			var r: float
			var g: float
			var b: float
			if h < sea - 0.4:
				var dep := minf(1.0, (sea - h) / 30.0)
				r = _mix(150, 96, dep)
				g = _mix(178, 128, dep)
				b = _mix(184, 150, dep)
				if h > sea - 2.2:   # a pale ripple band along the coast
					r += 30
					g += 26
					b += 18
			else:
				var e := clampf(h / 150.0, 0.0, 1.0)
				# meadow sage -> ochre -> stone
				if e < 0.5:
					r = _mix(206, 214, e * 2)
					g = _mix(208, 190, e * 2)
					b = _mix(160, 138, e * 2)
				else:
					r = _mix(214, 170, (e - 0.5) * 2)
					g = _mix(190, 160, (e - 0.5) * 2)
					b = _mix(138, 150, (e - 0.5) * 2)
				if h > 150.0:
					var s := minf(1.0, (h - 150.0) / 40.0)
					r = _mix(r, 236, s)
					g = _mix(g, 236, s)
					b = _mix(b, 240, s)
				r += sh * 46
				g += sh * 42
				b += sh * 36
				# contour lines every 25 m, coastline in ink
				var c0 := floori(h / 25.0)
				if c0 != floori(hl / 25.0) or c0 != floori(hu / 25.0):
					r *= 0.86
					g *= 0.85
					b *= 0.84
				if hl < sea - 0.4 or hu < sea - 0.4:
					r *= 0.45
					g *= 0.42
					b *= 0.42
				else:
					var rv: float = rvfn.call(x, z) if rvfn.is_valid() else 99.0
					if rv < 7.0:
						var k := 1.0 if rv < 4.5 else (7.0 - rv) / 2.5
						r = _mix(r, 96, k)
						g = _mix(g, 140, k)
						b = _mix(b, 174, k)
					var rd: float = rdfn.call(x, z) if rdfn.is_valid() else 99.0
					if rd < 2.4 and ((i + j) % 5) < 3:
						r = 150
						g = 84
						b = 56
			# the Veil: ink-indigo night laid over the land
			if v > 0.001:
				var k := v * v * (3.0 - 2.0 * v) * 0.78
				r = _mix(r, r * 0.25 + 18, k)
				g = _mix(g, g * 0.25 + 22, k)
				b = _mix(b, b * 0.3 + 70, k)
				if v > 0.6 and (((i * 73856093) ^ (j * 19349663)) % 211) == 0:
					r = 255
					g = 236
					b = 190
			var o := (j * N + i) * 3
			_data[o] = clampi(int(r), 0, 255)
			_data[o + 1] = clampi(int(g), 0, 255)
			_data[o + 2] = clampi(int(b), 0, 255)
			# coarse region centroids for labels
			if rgfn.is_valid() and (i & 7) == 4 and (j & 7) == 4 and h > sea - 3.0:
				var id := str(rgfn.call(x, z))
				var c: Vector3 = cent.get(id, Vector3.ZERO)
				cent[id] = c + Vector3(x, z, 1)
		var tmp := _hp
		_hp = _hc
		_hc = tmp
		_row += 1
	if _row > first:
		if _img == null:
			_img = Image.create_from_data(N, N, false, Image.FORMAT_RGB8, _data)
		else:
			_img.set_data(N, N, false, Image.FORMAT_RGB8, _data)
		if tex == null:
			tex = ImageTexture.create_from_image(_img)
		else:
			tex.update(_img)
	if _row >= N:
		done = true
		sea_col = Color8(_data[0], _data[1], _data[2])
		_version += 1


static func ready_now() -> bool:
	return done


# ---------------------------------------------------------------------------------------------------------------
# overlay pieces

## a place name: centred over its point (big) or standing on a wine dot (poi)
class Place extends Control:
	var lab: Label
	var big := false
	var night := false
	var poi := true
	var wx := 0.0
	var wz := 0.0
	var district := false

	func _init(text: String, is_big: bool, is_night: bool) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		big = is_big
		poi = not is_big
		night = is_night
		lab = Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lab)
		var col := T.INK
		var sz := 13.0
		var sp := 0.08
		if big:
			sz = 19.0
			sp = 0.42
			col = Color(220 / 255.0, 215 / 255.0, 1, 0.5) if night else Color(42 / 255.0, 36 / 255.0, 30 / 255.0, 0.5)
		elif night:
			col = Color("#f1e6ff")
		D_.style_label(lab, "display", sz, col, 600, sp, false, 1.2)
		# text-shadow: a parchment halo (a night one on the Veil side)
		if not (big and night):
			lab.add_theme_color_override("font_shadow_color", Color(10 / 255.0, 10 / 255.0, 30 / 255.0, 0.9) if night else Color(246 / 255.0, 239 / 255.0, 224 / 255.0, 0.95 if not big else 0.6))
			lab.add_theme_constant_override("shadow_offset_x", 0)
			lab.add_theme_constant_override("shadow_offset_y", 0)
			lab.add_theme_constant_override("shadow_outline_size", 5 if not big else 6)
		lab.text = text
		var s := lab.get_minimum_size()
		lab.size = s
		size = s

	## put the anchor point at p (overlay space)
	func place(p: Vector2) -> void:
		if poi:
			# translate(-50%, calc(-100% - 9u)); the dot (8u) sits on the point
			position = Vector2(p.x - size.x * 0.5, p.y - size.y - 9.0).round()
		else:
			position = (p - size * 0.5).round()

	func _draw() -> void:
		if poi:
			var c := Vector2(size.x * 0.5, size.y + 9.0 - 1.0 + 0.0)
			draw_circle(c + Vector2(0, 1), 5.0, Color(0, 0, 0, 0.18), true, -1.0, true)
			draw_circle(c, 5.5, Color(246 / 255.0, 239 / 255.0, 224 / 255.0, 0.9), true, -1.0, true)
			draw_circle(c, 4.0, T.WINE, true, -1.0, true)


## a provider marker: a glass coin in its colour (wine by default), a pictogram, a night label under it; it bobs
class Marker extends Control:
	var coin: Control
	var ic: Control
	var tx: Control
	var wx := 0.0
	var wz := 0.0
	var kind := ""
	var base := Vector2.ZERO

	func _init(m: Dictionary) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mc := T.WINE
		if m.get("color") is Color:
			mc = m.color
		elif m.get("color") is String and Color.html_is_valid(str(m.color)):
			mc = Color(str(m.color))
		coin = MvBox.new("", {"radius": Vector4.ONE * 99, "fill_kind": 2, "fill0": mc.lerp(Color.WHITE, 0.38), "fill1": mc, "fill2": mc.lerp(Color.BLACK, 0.38),
			"fill_mid": 0.52, "rad_center": Vector2(0.36, 0.3), "rad_size": Vector2(0.95, 0.95), "out_a": Vector2(0, 1.5), "out_a_c": Color("#f7f0e2"),
			"out_b": Vector2(1.5, 1.0), "out_b_c": Color(122 / 255.0, 92 / 255.0, 46 / 255.0, 0.4), "sh_off": Vector2(0, 2), "sh_blur": 6.0, "sh_c": Color(0, 0, 0, 0.45)})
		coin.size = Vector2(26, 26)
		add_child(coin)
		var icn := str(m.get("icon", "lantern" if m.get("kind") == "lantern" else "quest"))
		ic = U.icon(coin, icn, 14.0, Color("#fff8ee"))
		ic.position = Vector2(6, 6)
		kind = str(m.get("kind", ""))
		var label := str(m.get("label", ""))
		if label != "":
			tx = MvBox.new("", {"radius": Vector4.ONE * 10, "fill_kind": 1, "fill0": Color(18 / 255.0, 26 / 255.0, 47 / 255.0, 0.9),
				"fill1": Color(18 / 255.0, 26 / 255.0, 47 / 255.0, 0.9), "ring_a": Vector2(0, 1), "ring_a_c": T.HAIR})
			add_child(tx)
			var l := U.label(tx, label, "display", 12.0, T.STAR, 600, 0.04, false, 1.2)
			var ls := l.get_minimum_size()
			l.position = Vector2(9, 3)
			l.size = ls
			tx.size = Vector2(ls.x + 18, ls.y + 6)
			tx.position = Vector2(13 - tx.size.x * 0.5, 26 + 6)
		size = Vector2(26, 26)

	func place(p: Vector2) -> void:
		base = (p - Vector2(13, 13)).round()
		position = base

	func bob(t: float) -> void:
		# mv-bob 2.2s ease-in-out: 0 → 3u → 0
		position.y = base.y + 1.5 - 1.5 * cos(t / 2.2 * TAU)

	func label_rect() -> Rect2:
		return Rect2(position + tx.position, tx.size) if tx else Rect2()


## her arrow: a pulsing brass glow, a wine wedge turned to her heading, her name under it
class Me extends Control:
	var yaw := 0.0
	var pulse := 1.0
	var nm: Label

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(34, 34)
		nm = Label.new()
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		D_.style_label(nm, "display", 12.0, T.STAR, 600, 0.14, true, 1.0)
		nm.text = U.t("ui.map.you")
		add_child(nm)
		var s := nm.get_minimum_size()
		nm.size = s
		nm.position = Vector2(17 - s.x * 0.5, 34 + 2)

	func _draw() -> void:
		var c := Vector2(17, 17)
		# ::before: radial-gradient(circle, rgba(236,217,164,.55), transparent 70%), pulsing
		for i in 8:
			var k := 1.0 - i / 8.0
			draw_circle(c, 17.0 * 0.7 * k + 0.5, Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.55 * pulse / 8.0 * 1.6), true, -1.0, true)
		# the wedge: 16u wide, 22u tall, turned about 50% 62%
		var piv := c
		var pts := [Vector2(0, -22 * 0.62), Vector2(8, 22 * 0.38), Vector2(-8, 22 * 0.38)]
		var xf := Transform2D(yaw, piv)
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(xf * p)
			outer.append(xf * (p * 1.0 + p.normalized() * 1.6))
		var sh := PackedVector2Array()
		for p in outer:
			sh.append(p + Vector2(0, 2))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.45))
		draw_colored_polygon(outer, Color("#fff8ec"))
		draw_colored_polygon(inner, T.WINE2)


class Focus extends Control:
	var t := 0.0
	var r := 90.0
	var wx := 0.0
	var wz := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		# mp-focus 1.9s: 0% {0, .6} 20% {1, 1} 70% {.8} 100% {0, 1.08}
		var k := t / 1.9
		var a := 0.0
		var s := 1.0
		if k < 0.2:
			a = k / 0.2
			s = 0.6 + 0.4 * (k / 0.2)
		elif k < 0.7:
			a = lerpf(1.0, 0.8, (k - 0.2) / 0.5)
			s = 1.0 + 0.08 * (k - 0.2) / 0.8
		else:
			a = lerpf(0.8, 0.0, (k - 0.7) / 0.3)
			s = 1.0 + 0.08 * (k - 0.2) / 0.8
		var c := size * 0.5
		var rr := size.x * 0.5 * s
		for i in 4:
			draw_arc(c, rr + 2.0 + i * 2.5, 0, TAU, 64, Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.55 * a * (1.0 - i / 4.0) * 0.5), 2.5, true)
		draw_arc(c, rr, 0, TAU, 72, Color(201 / 255.0, 164 / 255.0, 94 / 255.0, 0.95 * a), 2.0, true)
		for i in 3:
			draw_arc(c, rr - 2.0 - i * 3.0, 0, TAU, 64, Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.45 * a * (1.0 - i / 3.0) * 0.4), 3.0, true)


## the zoom coins (+ / −): 28u ivory, night on hover
class ZoomBtn extends Control:
	signal pressed_down
	var bg: Control
	var lab: Label

	func _init(text: String) -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size = Vector2(28, 28)
		bg = MvBox.new("", _skin(false))
		bg.size = size
		add_child(bg)
		lab = U.label(self, text, "display", 17.0, T.INK, 600, 0.0, false, 1.0)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lab.size = size
		mouse_entered.connect(func(): bg.set_skin("", _skin(true)); bg.size = size; lab.add_theme_color_override("font_color", T.BRASS2))
		mouse_exited.connect(func(): bg.set_skin("", _skin(false)); bg.size = size; lab.add_theme_color_override("font_color", T.INK))
		gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				accept_event()
				pressed_down.emit())

	static func _skin(night: bool) -> Dictionary:
		return {"radius": Vector4.ONE * 99, "fill_kind": 2, "fill0": Color("#33467a") if night else Color("#fffaf0"),
			"fill1": Color("#121a33") if night else Color("#eadcbe"), "rad_center": Vector2(0.5, 0.35), "rad_size": Vector2(0.7, 0.7),
			"out_a": Vector2(0, 1), "out_a_c": T.BRASS3, "sh_off": Vector2(0, 2), "sh_blur": 5.0, "sh_c": Color(0, 0, 0, 0.35)}


# ---------------------------------------------------------------------------------------------------------------
# the page

var ui
var menu
var vw: Control           # the map window (clips)
var canvas: Control
var ov: Control           # overlay
var wait_lb: Label
var zoom_in: Control
var zoom_out: Control
var side: VBoxContainer
var here_v: Label
var here_s: Label
var atlas_n: Label
var stamps_box: VBoxContainer
var stamps_scroll: ScrollContainer
var foot: HBoxContainer

var places: Array = []
var marks: Array = []
var me: Me
var focus: Focus
var _scale := 1.0
var _dirty := true
var _fly = null           # {t, x0, z0, k0, x1, z1, k1}
var _drag = null          # {x, y, cx, cz}
var _t := 0.0
var _rdt := 1.0 / 60.0
var _built_version := -1
var _roads: Array = []    # [world pts PackedVector2Array, screen buffer PackedVector2Array]
var _rivers: Array = []
var _wall: Array = []     # [world pts, screen buffer]
var _vig: GradientTexture2D
var _taken: Array[Rect2] = []


func setup(u, m) -> void:
	ui = u
	menu = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_vectors()
	# the window: rings 1u brass3 · 4u ivory · 5u, a soft shade inside, the painting clipped
	var frame := MvBox.new("", {"radius": Vector4.ONE * 3, "fill_kind": 1, "fill0": Color("#1c2333"), "fill1": Color("#1c2333"),
		"out_a": Vector2(0, 1), "out_a_c": T.BRASS3, "out_b": Vector2(1, 3), "out_b_c": Color("#f7f0e2"), "out_c": Vector2(4, 1),
		"out_c_c": Color(122 / 255.0, 92 / 255.0, 46 / 255.0, 0.45), "sh_off": Vector2(0, 4), "sh_blur": 14.0, "sh_c": Color(60 / 255.0, 40 / 255.0, 20 / 255.0, 0.22)})
	frame.name = "frame"
	add_child(frame)
	vw = Control.new()
	vw.clip_contents = true
	vw.mouse_filter = Control.MOUSE_FILTER_STOP
	vw.mouse_default_cursor_shape = Control.CURSOR_DRAG
	vw.gui_input.connect(_on_view_input)
	add_child(vw)
	canvas = Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_map)
	vw.add_child(canvas)
	ov = Control.new()
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vw.add_child(ov)
	var shade := MvBox.new("", {"radius": Vector4.ONE * 3, "fill_kind": 0, "inner": 40.0, "inner_c": Color(0, 0, 0, 0.3)})
	shade.name = "shade"
	vw.add_child(shade)
	wait_lb = U.label(vw, G.t("ui.map.painting"), "display", 14.0, T.STAR, 600, 0.24, true, 1.0)
	zoom_in = ZoomBtn.new("+")
	zoom_out = ZoomBtn.new("−")
	vw.add_child(zoom_in)
	vw.add_child(zoom_out)
	zoom_in.pressed_down.connect(func(): _zoom_by(1.3))
	zoom_out.pressed_down.connect(func(): _zoom_by(1.0 / 1.3))
	_build_side()
	_vig = GradientTexture2D.new()
	_vig.fill = GradientTexture2D.FILL_RADIAL
	_vig.fill_from = Vector2(0.5, 0.5)
	_vig.fill_to = Vector2(1.0, 0.5)
	_vig.width = 256
	_vig.height = 256
	resized.connect(_layout)
	_layout()


func _load_vectors() -> void:
	var w = G.data("world", {})
	for r in (w.get("ROADS", []) if w is Dictionary else []):
		_roads.append(_poly(r.get("pts", []), Vector2.ZERO))
	for r in (w.get("RIVERS", []) if w is Dictionary else []):
		_rivers.append(_poly(r.get("pts", []), Vector2.ZERO))
	var bc = G.data("bellcrown", {})
	if bc is Dictionary and bc.has("BELL") and bc.has("BELL_WALL"):
		var pts: Array = bc.BELL_WALL.duplicate()
		if pts.size():
			pts.append(pts[0])
		_wall = _poly(pts, Vector2(bc.BELL.x, bc.BELL.z))


static func _poly(pts: Array, off: Vector2) -> Array:
	var wp := PackedVector2Array()
	for p in pts:
		if p is Array and p.size() >= 2:
			wp.append(Vector2(p[0], p[1]) + off)
	var buf := PackedVector2Array()
	buf.resize(wp.size())
	return [wp, buf]


func _build_side() -> void:
	side = K.vbox(self, 5)
	# 此处: where she is
	var here := PanelContainer.new()
	here.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = K.br(0.08)
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(1)
	sb.border_color = K.br(0.3)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.anti_aliasing = true
	here.add_theme_stylebox_override("panel", sb)
	side.add_child(here)
	var hv := K.vbox(here)
	U.tlabel(hv, "ui.map.here", {}, "display", 11.5, T.BRASS3, 600, 0.24, false, 1.5)
	here_v = U.label(hv, "", "display", 21.0, T.INK, 700, 0.08, false, 1.3)
	here_s = K.para(hv, "", "body", 12.5, T.INK2, 400, 0.04, 1.5)
	K.gap(side, 6 - 5)
	# 旅路: the passport stamps
	K.gap(side, 8 - 5)
	atlas_n = U.label(null, "", "display", 11.0, T.INK3, 500, 0.04, false, 1.0)
	K.head(side, G.t("world.atlas"), 12.5, atlas_n)
	var sc := K.scroll(null)
	stamps_scroll = sc[0]
	stamps_box = sc[1]
	var sw := MarginContainer.new()     # margin 2u -8u 4u 0; padding 0 8u 4u 0
	sw.mouse_filter = Control.MOUSE_FILTER_PASS
	sw.add_theme_constant_override("margin_top", 2)
	sw.add_theme_constant_override("margin_right", -8)
	sw.add_theme_constant_override("margin_bottom", 4)
	sw.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(sw)
	sw.add_child(stamps_scroll)
	stamps_scroll.custom_minimum_size.y = 110
	var inner := stamps_box
	inner.add_theme_constant_override("separation", 0)
	# 图例: the legend
	K.gap(side, 8 - 5)
	K.head(side, G.t("ui.map.legend"), 12.5)
	_legend("me", "ui.map.legendYou")
	_legend("place", "ui.map.legendPlace")
	_legend("q", "ui.map.legendQuest")
	foot = K.hbox(side)


func _legend(kind: String, key: String) -> void:
	var r := K.hbox(side, 8)
	r.custom_minimum_size.y = 20
	var sw := U.drawer(r, Rect2(0, 0, 16, 16), _legend_draw.bind(kind))
	sw.custom_minimum_size = Vector2(16, 16)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := U.tlabel(r, key, {}, "body", 13.0, T.INK2, 400, 0.0, false, 1.5)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


static func _legend_draw(ci: CanvasItem, kind: String) -> void:
	var c := Vector2(8, 8)
	if kind == "me":
		ci.draw_colored_polygon(PackedVector2Array([Vector2(8, 0.5), Vector2(14, 15.5), Vector2(2, 15.5)]), T.WINE2)
	elif kind == "place":
		ci.draw_circle(c, 4.0, T.WINE, true, -1.0, true)
	else:
		ci.draw_circle(c, 8.0, T.WINE, true, -1.0, true)
		ci.draw_circle(c + Vector2(-1.5, -2), 4.5, Color("#c86373").lerp(T.WINE, 0.3), true, -1.0, true)
		ci.draw_texture_rect(MvArt.icon("quest", 10.0, Color.WHITE), Rect2(3, 3, 10, 10), false, Color.WHITE)


func _layout() -> void:
	if vw == null:
		return
	var vwid := size.x - GAP - SIDE_W
	get_node("frame").position = Vector2.ZERO
	get_node("frame").size = Vector2(vwid, size.y)
	vw.position = Vector2.ZERO
	vw.size = Vector2(vwid, size.y)
	canvas.size = vw.size
	ov.size = vw.size
	vw.get_node("shade").size = vw.size
	zoom_in.position = Vector2(vwid - 12 - 28, size.y - 12 - 28 - 6 - 28)
	zoom_out.position = Vector2(vwid - 12 - 28, size.y - 12 - 28)
	var ws := wait_lb.get_minimum_size()
	wait_lb.size = ws
	wait_lb.position = Vector2((vwid - ws.x) * 0.5, size.y - 18 - ws.y)
	side.position = Vector2(vwid + GAP, 0)
	side.size = Vector2(SIDE_W, size.y)
	_dirty = true


# ---------------------------------------------------------------------------------------------------------------

func show_page() -> void:
	if not done:
		idle_paint(40.0)
	_build()
	if float(view.zoom) > 1.05:
		_focus_player()
	else:
		view.cx = 0.0
		view.cz = 0.0
	_dirty = true
	_redraw()


func render() -> void:
	_build()


func _region() -> String:
	return menu._region() if menu else ""


func _build() -> void:
	_built_version = _version
	for n in places + marks:
		n.queue_free()
	places.clear()
	marks.clear()
	if me:
		me.queue_free()
		me = null
	var wd = G.data("world", {})
	var poi: Dictionary = wd.get("POI", {}) if wd is Dictionary else {}
	var st: Dictionary = ui.model.state()
	var disc: Dictionary = st.get("discovered", {}) if st.get("discovered") is Dictionary else {}
	var region := _region()
	var wsys = G.sys("world")
	var lake_on := false
	if wsys and wsys.has_method("trial_lake_active"):
		lake_on = bool(wsys.trial_lake_active())
	var ids := ["hometown", "forest", "wilds", "bellcrown"]
	if lake_on:
		ids.append("trialLake")
	ids.append_array(DISTRICTS)
	for k in disc:
		if disc[k]:
			ids.append(k)
	if region != "":
		ids.append(region)
	var used := {}
	var seen := {}
	for id in ids:
		if seen.has(id):
			continue
		seen[id] = true
		if not G.has_text("world.place." + id) or id == "sea":
			continue
		var name := G.t("world.place." + id)
		if used.has(name):
			continue
		var p = null
		if SPOT.has(id):
			p = SPOT[id]
		elif poi.has(id):
			p = Vector2(poi[id].x, poi[id].z)
		elif id == "mirrorlake" and poi.has("lake"):
			p = Vector2(poi.lake.x, poi.lake.z)
		if id == "frostpeak" and wd.get("MOUNTAIN") is Dictionary:
			p = Vector2(wd.MOUNTAIN.x - 90, wd.MOUNTAIN.z + 40)
		if p == null and cent.has(id):
			var c: Vector3 = cent[id]
			p = Vector2(c.x / c.z, c.y / c.z)
		if p == null:
			continue
		used[name] = true
		var night := _veil_at(p.x, p.y) > 0.45
		var pl := Place.new(name, BIG.has(id), night)
		pl.wx = p.x
		pl.wz = p.y
		pl.district = DISTRICTS.has(id)
		ov.add_child(pl)
		places.append(pl)
	# provider markers
	for m in K.provider(ui, "map_markers"):
		if not (m is Dictionary) or not (m.get("x") is float or m.get("x") is int) or not (m.get("z") is float or m.get("z") is int):
			continue
		var mk := Marker.new(m)
		mk.wx = float(m.x)
		mk.wz = float(m.z)
		ov.add_child(mk)
		marks.append(mk)
	me = Me.new()
	ov.add_child(me)
	if focus:
		ov.move_child(focus, ov.get_child_count() - 1)
	# side panel
	here_v.text = G.t("world.place." + region) if region != "" and G.has_text("world.place." + region) else G.t("world.name")
	here_s.text = G.t("world.sub." + region) if region != "" and G.has_text("world.sub." + region) else ""
	here_s.visible = here_s.text != ""
	_paint_stamps()
	for c in foot.get_children():
		foot.remove_child(c)
		c.queue_free()
	var hl := U.hint_line(null, "ui.menu.hintMap", {"ok": ui.input.code_label("Enter")}, 12.0, T.INK3, true, true, 0.04)
	foot.add_child(hl)
	_dirty = true


func _veil_at(x: float, z: float) -> float:
	var w = _world()
	if w:
		for m in ["veil_at", "veilAt"]:
			if w.has_method(m):
				return float(w.call(m, x, z))
	return 0.0


## An episode shows once it is under way (a stamp from it, or one of its quests in the journal); the ones after it
## stay one line, so the panel grows with the journey and names no country before its time.
func _paint_stamps() -> void:
	K.clear(stamps_box)
	var st: Dictionary = ui.model.state()
	var got: Dictionary = st.get("stamps", {}) if st.get("stamps") is Dictionary else {}
	var started := {}
	for q in K.provider(ui, "journal"):
		if q is Dictionary:
			started[q.get("id", "")] = true
	var ep: Dictionary = G.data("episodes", {})
	var eps: Array = ep.get("EPISODES", [])
	var cs: Array = ep.get("COUNTRIES", [])
	var n := 0
	var ahead := false
	var first := true
	for e in eps:
		var list := []
		for c in cs:
			if c.get("episode") == e.id:
				list.append(c)
		if list.is_empty():
			continue
		var open := false
		for c in list:
			if got.get(c.id):
				open = true
		for q in e.get("quests", []):
			if started.has(q):
				open = true
		if not open:
			ahead = true
			continue
		n += _stamp_group(G.t(e.title) if str(e.get("title", "")) != "" else "", list, got, first)
		first = false
	var loose := []
	for c in cs:
		var listed := false
		for e in eps:
			if e.id == c.get("episode"):
				listed = true
		if not listed:
			loose.append(c)
	if loose.size():
		n += _stamp_group("", loose, got, first)
	if ahead:
		K.gap(stamps_box, 8)
		var l := K.para(stamps_box, G.t("ui.map.roadAhead"), "body", 12.0, T.INK3, 400, 0.06, 1.5)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		K.gap(stamps_box, 2)
	atlas_n.text = G.t("ui.map.stampCount", {"n": n})


func _stamp_group(label: String, list: Array, got: Dictionary, first: bool) -> int:
	if label != "":
		# .mp-ch: margin 7u 0 3u; a 7u star, 600 11u/1.35 ink2 .08em
		K.gap(stamps_box, 7)
		var h := K.hbox(stamps_box, 6)
		var stc := U.drawer(h, Rect2(0, 0, 7, 7), func(ci): D_.star(ci, ci.size * 0.5, 7.0, T.BRASS3))
		stc.custom_minimum_size = Vector2(7, 7)
		stc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var l := U.label(h, label, "display", 11.0, T.INK2, 600, 0.08, false, 1.35)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		K.gap(stamps_box, 3)
	var g := GridContainer.new()
	g.columns = 2
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 4)
	stamps_box.add_child(g)
	var n := 0
	for c in list:
		var on := bool(got.get(c.id, false))
		if on:
			n += 1
		var at = _anchor_at(str(c.get("anchor", "")))
		var sp = Stamps.Stamp.new(c, on, at != null, G.t(c.name) if str(c.get("name", "")) != "" else str(c.id))
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(sp)
		if at != null:
			sp.picked.connect(func(): fly_to(at); K.sfx("ui_move", 0.5))
	return n


## world position (+ radius) a country's map anchor names: journey places first, then the world's, then story anchors
func _anchor_at(id: String):
	if id == "":
		return null
	var jm = G.data("journey-map", {})
	var wd = G.data("world", {})
	var p = null
	if jm is Dictionary and jm.get("JOURNEY_POI", {}).has(id):
		p = jm.JOURNEY_POI[id]
	elif wd is Dictionary and wd.get("POI", {}).has(id):
		p = wd.POI[id]
	elif jm is Dictionary and jm.get("JOURNEY_ANCHORS", {}).has(id):
		p = jm.JOURNEY_ANCHORS[id]
	if not (p is Dictionary) or not p.has("x") or not p.has("z"):
		return null
	var r := float(p.get("r", 90.0))
	return Vector3(float(p.x), float(p.z), r if r > 0.0 else 90.0)


# ---------------------------------------------------------------------------------------------------------------
# view

func _player() -> Dictionary:
	var s = ui.model.sample.get("player")
	if s is Dictionary:
		return s
	var p = G.sys("player")
	var pos = ui.model.prop(p, ["pos", "position", "global_position"], null)
	if pos is Vector3:
		var y = ui.model.prop(p, ["yaw"], null)
		return {"pos": pos, "yaw": y}
	if G.camera:
		var f := -G.camera.global_transform.basis.z
		return {"pos": G.camera.global_position, "cam_yaw": atan2(f.x, -f.z)}
	return {"pos": Vector3.ZERO}


func _focus_player() -> void:
	var p: Vector3 = _player().get("pos", Vector3.ZERO)
	view.cx = p.x
	view.cz = p.z


func _base_scale() -> float:
	return minf(vw.size.x / (2.0 * EXT + 200.0), vw.size.y / 2450.0)


func to_screen(x: float, z: float) -> Vector2:
	return Vector2((x - view.cx) * _scale + vw.size.x * 0.5, (z - view.cz) * _scale + vw.size.y * 0.5)


func _clamp_view() -> void:
	view.cx = clampf(view.cx, -EXT, EXT)
	view.cz = clampf(view.cz, -EXT, EXT)


func _zoom_by(f: float) -> void:
	_fly = null
	view.zoom = clampf(view.zoom * f, 0.8, 12.0)
	_clamp_view()
	_dirty = true


## a travel stamp clicked: glide (pan + zoom) so the anchor circle fills about 40 % of the view, ring it once
func fly_to(at: Vector3) -> void:
	var w := vw.size.x
	var h := vw.size.y
	var base := _base_scale()
	var k1 := clampf((minf(w, h) * 0.4) / (maxf(8.0, at.z) * base), 0.8, 12.0)
	_fly = {"t": 0.0, "x0": view.cx, "z0": view.cz, "k0": view.zoom, "x1": at.x, "z1": at.y, "k1": k1}
	if focus == null:
		focus = Focus.new()
		ov.add_child(focus)
	focus.t = 0.0
	focus.wx = at.x
	focus.wz = at.y
	focus.r = at.z
	focus.visible = true
	_dirty = true


func _on_view_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom_by(1.2)
			accept_event()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom_by(1.0 / 1.2)
			accept_event()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_fly = null
				_drag = {"x": e.position.x, "y": e.position.y, "cx": view.cx, "cz": view.cz}
			else:
				_drag = null
			accept_event()
	elif e is InputEventMouseMotion and _drag != null:
		view.cx = _drag.cx - (e.position.x - _drag.x) / _scale
		view.cz = _drag.cz - (e.position.y - _drag.y) / _scale
		_clamp_view()
		_dirty = true
	elif e is InputEventMagnifyGesture:
		_zoom_by(e.factor)
	elif e is InputEventPanGesture:
		view.cx += e.delta.x * 8.0 / _scale
		view.cz += e.delta.y * 8.0 / _scale
		_clamp_view()
		_dirty = true


func update(rdt: float) -> void:
	_rdt = rdt
	_t += rdt
	if not done:
		idle_paint(9.0)
		if done:
			_build()
		_dirty = true
	elif _built_version != _version:
		_build()
	if _fly != null:
		_fly.t += rdt
		var k := minf(1.0, _fly.t / 0.56)
		var e := 1.0 - pow(1.0 - k, 3.0)
		view.cx = _fly.x0 + (_fly.x1 - _fly.x0) * e
		view.cz = _fly.z0 + (_fly.z1 - _fly.z0) * e
		view.zoom = exp(log(_fly.k0) + (log(_fly.k1) - log(_fly.k0)) * e)
		_clamp_view()
		if k >= 1.0:
			_fly = null
		_dirty = true
	if focus and focus.visible:
		focus.t += rdt
		if focus.t >= 2.0:
			focus.visible = false
		focus.queue_redraw()
	# CSS animations: the markers bob (2.2s), her glow pulses (1.6s), the painting note pulses (1.4s)
	for mk in marks:
		mk.bob(_t)
	if me:
		me.pulse = 0.725 + 0.275 * cos(_t / 1.6 * TAU)
		me.queue_redraw()
	wait_lb.visible = not done
	if wait_lb.visible:
		wait_lb.modulate.a = 0.725 + 0.275 * cos(_t / 1.4 * TAU)
	_redraw()


func _redraw() -> void:
	if not _dirty or vw.size.x < 2.0:
		return
	_dirty = false
	_scale = _base_scale() * float(view.zoom)
	canvas.queue_redraw()
	for pl in places:
		pl.place(to_screen(pl.wx, pl.wz))
	for mk in marks:
		mk.place(to_screen(mk.wx, mk.wz))
		mk.bob(_t)
	if focus and focus.visible:
		var d := maxf(14.0, 2.0 * focus.r * _scale)
		focus.size = Vector2(d, d)
		focus.position = to_screen(focus.wx, focus.wz) - focus.size * 0.5
	_declutter()
	if me:
		var pl := _player()
		var p: Vector3 = pl.get("pos", Vector3.ZERO)
		me.position = (to_screen(p.x, p.z) - Vector2(17, 17)).round()
		var yaw := 0.0
		if pl.get("yaw") != null:
			yaw = PI - float(pl.yaw)
		elif pl.get("cam_yaw") != null:
			yaw = float(pl.cam_yaw)
		me.yaw = yaw
		me.queue_redraw()


## Around the shrine and the village a handful of names printed over each other: keep the first of any overlapping
## text — quest labels, then place names, then the rest — and hide the others until the view separates them.
func _declutter() -> void:
	_taken.clear()
	var zoomed: bool = float(view.zoom) >= 3.7
	for pass_i in 3:
		if pass_i == 1:
			for pl in places:
				pl.visible = not (pl.district and not zoomed)
				if not pl.visible or pl.big:
					continue
				var r := Rect2(pl.position, pl.size)
				if _hit(r):
					pl.visible = false
				else:
					_taken.append(r)
		else:
			for mk in marks:
				if mk.tx == null or (pass_i == 0) != (mk.kind == "quest"):
					continue
				var r: Rect2 = mk.label_rect()
				mk.tx.visible = not _hit(r)
				if mk.tx.visible:
					_taken.append(r)


func _hit(r: Rect2) -> bool:
	for q in _taken:
		if r.intersects(q):
			return true
	return false


func _draw_map() -> void:
	var Wd := vw.size.x
	var Hd := vw.size.y
	# the paper sea
	canvas.draw_rect(Rect2(0, 0, Wd, Hd), sea_col if done else Color("#608096"))
	if tex:
		var o := to_screen(-EXT, -EXT)
		canvas.draw_texture_rect(tex, Rect2(o, Vector2(2.0 * EXT * _scale, 2.0 * EXT * _scale)), false)
	var lw := maxf(0.85, _scale * 1.9)
	if vec_rivers:
		for r in _rivers:
			_draw_line(r, Color(96 / 255.0, 140 / 255.0, 174 / 255.0, 0.9), maxf(1.2, _scale * 9.0))
	for r in _roads:
		_draw_line(r, Color(112 / 255.0, 76 / 255.0, 53 / 255.0, 0.55), lw)
	if _wall.size() and _wall[0].size() > 2:
		_to_screen_buf(_wall)
		canvas.draw_colored_polygon(_wall[1], Color(151 / 255.0, 112 / 255.0, 89 / 255.0, 0.12))
		canvas.draw_polyline(_wall[1], Color("#8f735c"), lw, true)
	# the vignette of old paper: radial from 0.35 × min to 0.75 × max
	var R := maxf(Wd, Hd) * 0.75
	var r0 := minf(Wd, Hd) * 0.35
	if _vig.gradient == null or absf(_vig.gradient.offsets[0] - r0 / R) > 0.001:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([r0 / R, 1.0])
		g.colors = PackedColorArray([Color(60 / 255.0, 40 / 255.0, 20 / 255.0, 0.0), Color(40 / 255.0, 28 / 255.0, 14 / 255.0, 0.35)])
		_vig.gradient = g
	# outside the gradient's circle the corners keep the last colour
	canvas.draw_rect(Rect2(0, 0, Wd, Hd), Color(0, 0, 0, 0))
	canvas.draw_texture_rect(_vig, Rect2(Vector2(Wd, Hd) * 0.5 - Vector2(R, R), Vector2(R, R) * 2.0), false)


func _to_screen_buf(p: Array) -> void:
	var wp: PackedVector2Array = p[0]
	var buf: PackedVector2Array = p[1]
	var hx: float = vw.size.x * 0.5 - float(view.cx) * _scale
	var hz: float = vw.size.y * 0.5 - float(view.cz) * _scale
	for i in wp.size():
		buf[i] = Vector2(wp[i].x * _scale + hx, wp[i].y * _scale + hz)


func _draw_line(p: Array, col: Color, w: float) -> void:
	if p[0].size() < 2:
		return
	_to_screen_buf(p)
	canvas.draw_polyline(p[1], col, w, true)


func keys(inp) -> void:
	var arrows: bool = inp.code_held("ArrowLeft") or inp.code_held("ArrowRight") or inp.code_held("ArrowUp") or inp.code_held("ArrowDown")
	if _fly != null and arrows:
		_fly = null
	var sp: float = 260.0 / (float(view.zoom) * 6.0) * clampf(_rdt * 60.0, 0.25, 4.0)
	var moved := false
	if inp.code_held("ArrowLeft") or inp.code_held("KeyA"):
		view.cx -= sp
		moved = true
	if inp.code_held("ArrowRight") or inp.code_held("KeyD"):
		view.cx += sp
		moved = true
	if inp.code_held("ArrowUp") or inp.code_held("KeyW"):
		view.cz -= sp
		moved = true
	if inp.code_held("ArrowDown") or inp.code_held("KeyS"):
		view.cz += sp
		moved = true
	if inp.code_pressed("Equal") or inp.code_pressed("NumpadAdd"):
		_zoom_by(1.3)
	if inp.code_pressed("Minus") or inp.code_pressed("NumpadSubtract"):
		_zoom_by(1.0 / 1.3)
	if inp.confirm(false):
		_fly = null
		_focus_player()
		view.zoom = maxf(view.zoom, 1.6)
		moved = true
	if moved:
		_clamp_view()
		_dirty = true


func hints() -> Array:
	return []
