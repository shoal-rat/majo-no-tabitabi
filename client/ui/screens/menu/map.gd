extends Control
## 地图 — the map page (docs/systems/ui.md "Map"): a sheet of her sketchbook. The baked aerial painting of the island
## (menu/map_bake.gd, tools/map/bake.sh) goes into a viewport of the window's size, map_sheet.gdshader paints it over in
## watercolour and ink on paper; what she has not explored yet (menu/map_fog.gd) is bare paper with a pencil coast.
## Over it, drawn in ink (menu/chart_ink.gd): the names, the little pictures of the sights, pins, routes, her arrow, a
## compass and a scale. Side panel: 此处 (where she is), 旅路 passport stamps grouped by episode (menu/stamps.gd; a stamp
## with an anchor flies the map there), the legend, the key hint.
## Drag pans, the wheel or + − zooms, arrows / WASD pan, Enter recentres on her.
## Without a bake (assets/map/ missing) the page falls back to its relief painter: a 512² hillshade with contours,
## painted a few ms a frame from G.sys("world") height_at (or a stand-in field from data/gen/world.json), with vector
## roads and rivers; the same shader paints it over.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const K = preload("res://ui/screens/menu/kit.gd")
const Stamps = preload("res://ui/screens/menu/stamps.gd")
const Ink := preload("res://ui/screens/menu/chart_ink.gd")
const SHEET := preload("res://ui/screens/menu/map_sheet.gdshader")
const MapBake = preload("res://ui/screens/menu/map_bake.gd")
const MapFog = preload("res://ui/screens/menu/map_fog.gd")
const Names := preload("res://ui/screens/menu/chart_names.gd")

const N := 512                    # base image size (px)
const EXT := 2450.0               # world half-extent painted
const MPP := 2.0 * EXT / N        # metres per pixel
const LAND_C := Color("#83491f")
## the paint of a pin by marker kind (Marker)
const KIND_C := {"quest": Ink.RED, "place": Ink.BLUE, "race": Ink.LEAF, "collectible": Ink.OCHRE, "lantern": Ink.OCHRE}
## Small pictures in the open sea, there since the sheet was new: [picture, x, z, width (m), mirrored]
const SEA_ART := [["sea_ship", -760.0, 1215.0, 460.0, false], ["sea_serpent", 830.0, 1310.0, 560.0, false],
	["sea_whale", -1930.0, 1035.0, 330.0, false], ["sea_wind", 2130.0, -1235.0, 520.0, true], ["sea_gulls", 1660.0, 1290.0, 330.0, false]]
## broad regions are rings or wide fields: a hand-picked spot for their name
const SPOT := {"sunmeadow": Vector2(-300, 330), "duskwood": Vector2(40, 250), "evernight": Vector2(300, 70)}
const DISTRICTS := ["inn", "roof", "gate", "bellkeep", "lookout"]
## From which zoom to which a name of each tier is up; in this order they take their room.
const SHOWN := {0: [0.0, 5.0], 1: [1.35, 99.0], Names.SITE: [1.9, 99.0], Names.LAND: [1.35, 6.0], 2: [3.7, 99.0]}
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


static var _fog_set := false
static var _warm = null                   # names still to shape before the page first opens (null: not listed yet)


## Idle work while playing: the baked base loads in the background and the explored map follows her; without a bake,
## the relief painter paints rows for up to budget_ms (web paintRows).
static func idle_paint(budget_ms: float) -> void:
	if MapBake.ok():
		MapBake.poll()
		if not _fog_set:
			_fog_set = true
			MapFog.set_land(MapBake.man.get("fog", {}))
		MapFog.tick()
		if MapBake.ready_now():
			MapFog.texture()                 # the mask of what is painted ready before the page opens
			_warm_names()
		return
	MapFog.tick()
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


## One name a frame while playing, shaped in the page's label styles and dropped, so the glyphs are in the font
## cache before the page first opens (shaping a dozen CJK names at new sizes is the page's largest first-open cost).
static func _warm_names() -> void:
	if _warm == null:
		_warm = [[" ", 0, G.t("ui.map.explored", {"n": 1234567890})]]   # the explored line's digits
		var st = G.sys("save").get("state") if G.sys("save") else null
		var ids: Array = MapFog.REGIONS + ["forest", "trialLake"] + DISTRICTS
		if st is Dictionary and st.get("discovered") is Dictionary:
			ids.append_array(st.discovered.keys())
		var seen := {}
		for id in ids:
			if seen.has(id) or not G.has_text("world.place." + str(id)):
				continue
			seen[id] = true
			var tier := 0 if MapFog.REGIONS.has(id) else (2 if DISTRICTS.has(id) else 1)
			_warm.append([G.t("world.place." + str(id)), tier, G.t("ui.map.explored", {"n": 0}) if tier == 0 else ""])
		for row in Names.list():
			_warm.append([row.name, row.tier, ""])
	if _warm.is_empty():
		return
	var w: Array = _warm.pop_back()
	var pl := Place.new(w[0], w[1], w[2])
	pl.free()


static func ready_now() -> bool:
	return MapBake.ready_now() if MapBake.ok() else done


# ---------------------------------------------------------------------------------------------------------------
# overlay pieces

## a place name in ink, the paper left bare round the letters, centred on its point. tier 0 = a region (larger, a line
## under it: how much of it she has explored), 1 = a place, 2 = a district of the city (shown close up); of the open
## country (chart_names.gd), 3 = a land (in brown), 4 = a small place or a hut (a ring on the spot, the name under it)
class Place extends Control:
	var lab: Label
	var sub: Label
	var tier := 1
	var wx := 0.0
	var wz := 0.0
	var id := ""
	const RING := 7.0       # px from the top of a small place's ring to its name

	func _init(text: String, t: int, subline := "") -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		tier = t
		lab = Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lab)
		var sz: float = [19.0, 15.0, 12.5, 15.0, 13.5][t]
		D_.style_label(lab, "body" if t >= Names.LAND else "display", sz, LAND_C if t == Names.LAND else Ink.INK, 700 if t == 0 else 600, 0.10 if t == 0 else 0.04, false, 1.15)
		_bare(lab, 8 if t == 0 else 7)
		U.write(lab, text)
		var s := lab.get_minimum_size()
		lab.size = s
		var w := s.x
		var h := s.y
		if subline != "":
			sub = Label.new()
			sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(sub)
			D_.style_label(sub, "display", 11.5, Color("#7a2a22"), 600, 0.08, false, 1.1)
			_bare(sub, 6)
			sub.text = subline
			var ss := sub.get_minimum_size()
			sub.size = ss
			w = maxf(w, ss.x)
			sub.position = Vector2((w - ss.x) * 0.5, h + 0.5)
			h += ss.y + 0.5
		lab.position.x = (w - s.x) * 0.5
		if t == Names.SITE:
			lab.position.y = RING
			h += RING
		size = Vector2(w, h)

	## the paper left bare round the letters
	static func _bare(l: Label, o: int) -> void:
		l.add_theme_color_override("font_shadow_color", Color(1.0, 0.945, 0.82, 0.60))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 0)
		l.add_theme_constant_override("shadow_outline_size", o)

	## centre the name on p (overlay space)
	## (`sheet`: a name whose point lies on the sheet stays inside the margin)
	func place(p: Vector2, sheet := Vector2.INF) -> void:
		var at := p - Vector2(size.x * 0.5, 4.0 if tier == Names.SITE else lab.size.y * 0.5)
		if sheet.is_finite() and p.x > 12.0 and p.x < sheet.x - 12.0:
			at.x = clampf(at.x, 14.0, maxf(14.0, sheet.x - 14.0 - size.x))
		position = at.round()

	func _draw() -> void:
		if tier == Names.SITE:
			var c := Vector2(size.x * 0.5, 4.0)
			draw_circle(c, 4.6, Color(Ink.PAPER, 0.75), true, -1.0, true)
			draw_arc(c, 3.0, 0, TAU, 20, Ink.INK, 1.15, true)
			draw_circle(c, 1.0, Ink.RED, true, -1.0, true)


## A marker. A sight is a little picture of itself (Ink.sight); a quest, a place, a trial site or a race is a pin cut out of
## paper and painted, its point on the spot, a loose find (chest, lantern, page to read) a small paper diamond.
## Paint: crimson = quests, blue = places, green = races, ochre = finds. Quest names stand under the pin on a paper label.
class Marker extends Control:
	var tx: Control
	var wx := 0.0
	var wz := 0.0
	var kind := ""
	var base := Vector2.ZERO
	var accent := Ink.BLUE
	var glyph: Texture2D
	var small := false
	var site := ""
	var title := ""
	var symbol := ""
	var hot := false
	var priority := 2
	var threshold := 0.8
	var radius := 9.0
	var area := 0.0        # m: somewhere in this circle (the map draws the wash, the badge stands in its middle)
	var quiet := false     # the wash and its name, no badge: weather on its way
	var _poly := PackedVector2Array()
	var _rim := PackedVector2Array()

	func _init(m: Dictionary) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		kind = str(m.get("kind", ""))
		small = kind == "collectible" or kind == "lantern"
		accent = Color(m.color) if m.has("color") and kind in ["quest", "windbell"] else KIND_C.get(kind, Ink.BLUE)
		area = float(m.get("area", 0.0))
		quiet = bool(m.get("quiet", false))
		var icn := str(m.get("icon", "lantern" if kind == "lantern" else "quest"))
		glyph = MvArt.icon(icn, 11.0 if small else 13.0, Color("#fffaf0"))
		if small:
			_poly = PackedVector2Array([Vector2(0, -16), Vector2(8, -8), Vector2(0, 0), Vector2(-8, -8)])
			_rim = PackedVector2Array([Vector2(0, -18.6), Vector2(10.6, -8), Vector2(0, 2.6), Vector2(-10.6, -8)])
		else:
			_poly = _drop(10.5, 7.0)
			_rim = _drop(12.5, 7.8)
		site = str(m.get("landmark",""))
		symbol = str(m.get("symbol",""))
		title = str(m.get("label", ""))
		if kind == "quest":
			priority = 4 if quiet else 0
		elif kind == "windbell":
			priority = 1   # the arch and the offshore island have no route stage or stage colour
		elif site != "":
			match m.scale:
				"large":
					priority = 1
					radius = 11
				"medium":
					priority = 3
					threshold = 1.48
				_:
					priority = 4
					threshold = 2.52
					radius = 7.8
		elif small:
			priority = 4
			threshold = 1.75
		if title != "" and (kind in ["quest", "windbell"] or site!=""):
			tx = MvBox.new("glass_chip", {"torn": Vector4.ZERO, "ring_a_c": Color(accent.darkened(0.2), 0.7)})
			add_child(tx)
			var l := U.label(tx, title, "display", 12.0, T.INK, 600, 0.04, false, 1.2)
			var ls := l.get_minimum_size()
			l.position = Vector2(9, 2)
			l.size = ls
			tx.size = Vector2(ls.x + 18, ls.y + 4)
			tx.position = Vector2(-tx.size.x * 0.5, radius*1.5+1.0 if site!="" else (-tx.size.y * 0.5 if quiet else 6.0))
		size = Vector2(1, 1)

	## a teardrop with its point at (0, 0): a circle of radius r whose centre is r + tip above the point
	static func _drop(r: float, tip: float) -> PackedVector2Array:
		var c := Vector2(0, -(r + tip))
		var d := r + tip
		var b := acos(r / d)
		var pts := PackedVector2Array()
		pts.append(Vector2.ZERO)
		for k in 21:
			var a := PI * 0.5 + b + (TAU - 2.0 * b) * k / 20.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		return pts

	func place(p: Vector2) -> void:
		base = p.round()
		position = base

	func bob(t: float) -> void:
		if site!="":
			return
		position.y = base.y - 1.2 + 1.2 * cos(t / 2.2 * TAU)

	func label_rect() -> Rect2:
		return Rect2(position + tx.position, tx.size) if tx else Rect2()

	func badge_rect() -> Rect2:
		if site!="":
			return Rect2(position-Vector2.ONE*(radius*1.4),Vector2.ONE*(radius*2.8))
		if quiet:
			return label_rect()
		return Rect2(position + Vector2(-13, -34 if not small else -19), Vector2(26, 34 if not small else 22))

	func _draw() -> void:
		if site!="":
			Ink.sight(self, symbol, radius, hot, kind=="clue")
			return
		if quiet:
			return
		Ink.pin(self, _rim, _poly, accent)
		var u := 11.0 if small else 13.0
		var gc := Vector2(0, -8) if small else Vector2(0, -17.5)
		if kind == "windbell":
			draw_circle(gc - Vector2(0, 5), 1.3, Ink.PAPER)
			draw_arc(gc, 4.0, PI, TAU, 12, Ink.PAPER, 1.7, true)
			draw_polyline(PackedVector2Array([gc + Vector2(-4, 0), gc + Vector2(-5.4, 3),
				gc + Vector2(5.4, 3), gc + Vector2(4, 0)]), Ink.PAPER, 1.7, true)
			draw_circle(gc + Vector2(0, 5.1), 1.4, Ink.PAPER)
		else:
			draw_texture_rect(glyph, Rect2(gc - Vector2(u, u) * 0.5, Vector2(u, u)), false)


## her arrow: a breathing ring, a crimson wedge folded down the middle on a rim of paper, turned to her heading; her name
class Me extends Control:
	var yaw := 0.0
	var pulse := 1.0
	var nm: Label

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(34, 34)
		nm = Label.new()
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		D_.style_label(nm, "display", 12.5, Ink.RED, 700, 0.14, false, 1.0)
		Place._bare(nm, 7)
		nm.text = U.t("ui.map.you")
		add_child(nm)
		var s := nm.get_minimum_size()
		nm.size = s
		nm.position = Vector2(17 - s.x * 0.5, 34 + 1)

	func _draw() -> void:
		var c := Vector2(17, 17)
		for i in 4:
			draw_circle(c, 16.0 - i * 2.6, Color(Ink.PAPER, 0.20), true, -1.0, true)
		D_.arc(self, c, 14.2, 0.6, 0.6 + TAU * 1.04, 1.5, Color(Ink.RED, 0.25 + 0.65 * pulse))
		var pts := [Vector2(0, -22 * 0.62), Vector2(8, 22 * 0.38), Vector2(0, 22 * 0.2), Vector2(-8, 22 * 0.38)]
		var xf := Transform2D(yaw, c)
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(xf * p)
			outer.append(xf * (p + p.normalized() * 2.6))
		draw_colored_polygon(outer, Ink.PAPER)
		draw_colored_polygon(PackedVector2Array([inner[0], inner[1], inner[2]]), Ink.RED)
		draw_colored_polygon(PackedVector2Array([inner[0], inner[2], inner[3]]), Color("#d5524e"))
		outer.append(outer[0])
		draw_polyline(outer, Ink.INK, 1.1, true)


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
		# the pen goes round once and a bit more, and does not quite meet itself
		var ring := PackedVector2Array()
		for i in 81:
			var q := i / 80.0
			ring.append(c + Vector2.from_angle(-1.2 + q * TAU * 1.12) * rr * (1.0 + 0.02 * sin(q * 9.0) - 0.035 * q))
		D_.stroke(self, ring, 5.0, Color(Ink.PAPER, 0.5 * a), 30.0, 30.0)
		D_.stroke(self, ring, 2.4, Color(Ink.RED, 0.95 * a), 24.0, 60.0)


## the zoom buttons (+ / −): 28u rounds of paper, washed with ochre under the pointer
class ZoomBtn extends Control:
	signal pressed_down
	var bg: Control
	var lab: Label

	func _init(text: String) -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size = Vector2(28, 28)
		bg = MvBox.new("coin", _skin(false))
		bg.size = size
		add_child(bg)
		lab = U.label(self, text, "display", 17.0, T.INK, 600, 0.0, false, 1.0)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lab.size = size
		mouse_entered.connect(func(): bg.set_skin("coin", _skin(true)); bg.size = size)
		mouse_exited.connect(func(): bg.set_skin("coin", _skin(false)); bg.size = size)
		gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				accept_event()
				pressed_down.emit())

	static func _skin(on: bool) -> Dictionary:
		return {"out_a_c": T.INK2} if not on else {"out_a_c": T.WINE, "fill0": Color("#fbe3a8"), "fill1": Color("#efc67c"),
			"fill2": Color("#e6b45c"), "wash": 0.7, "wash_rim": 5.0}


# ---------------------------------------------------------------------------------------------------------------
# the page

var ui
var menu
var vw: Control           # the map window (clips)
var raw: SubViewport      # the aerial painting of the part in view …
var canvas: Control       # … and what draws it
var art: SubViewport      # the sheet painted from it (menu/map_sheet.gdshader); both only draw when the view changes
var paint: ShaderMaterial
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
var _bake_v := -1
var _fog_v := -1
var _routes: Control
var _trim: Control
var _reticle: Control
var _help: Label
var _legs: Array[Dictionary] = []
var _over: Marker
var _home := ""
var _sub := ""
var _target := Vector2.INF
var here_k: Label


func setup(u, m) -> void:
	ui = u
	menu = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_vectors()
	# the sheet lies on the page
	var frame := MvBox.new("", {"radius": Vector4.ONE * 2, "fill_kind": 1, "fill0": Color("#efe0bf"), "fill1": Color("#e6d3ab"), "edge": 1.0,
		"sh_off": Vector2(1, 4), "sh_blur": 12.0, "sh_c": Color(60 / 255.0, 40 / 255.0, 20 / 255.0, 0.34)})
	frame.name = "frame"
	add_child(frame)
	vw = Control.new()
	vw.clip_contents = true
	vw.mouse_filter = Control.MOUSE_FILTER_STOP
	vw.mouse_default_cursor_shape = Control.CURSOR_DRAG
	vw.gui_input.connect(_on_view_input)
	add_child(vw)
	art = _easel(self)
	art.transparent_bg = true      # the sheet's edge is cut by hand
	raw = _easel(art)            # inside the other: drawn before it
	canvas = Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	canvas.draw.connect(_draw_map)
	raw.add_child(canvas)
	vw.mouse_exited.connect(func(): _hover(null))
	paint = ShaderMaterial.new()
	paint.shader = SHEET
	paint.set_shader_parameter("pigment", MvArt.pigment())
	paint.set_shader_parameter("paper", MvArt.parch())
	paint.set_shader_parameter("fine", not G.quality.get("mobile", false))
	var world = _world()
	var relief = world.get("_data_tex") if world else null
	paint.set_shader_parameter("relief", relief)
	paint.set_shader_parameter("ground", relief != null)
	_picture(art, raw).material = paint
	_picture(vw, art)
	_routes = Control.new()
	_routes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_routes.draw.connect(_ink_routes)
	vw.add_child(_routes)
	ov = Control.new()
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vw.add_child(ov)
	_trim = Control.new()
	_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trim.draw.connect(_ornament)
	vw.add_child(_trim)
	_reticle = U.drawer(vw, Rect2(0, 0, 42, 42), func(ci):
		var mid := Vector2(21, 21)
		for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			ci.draw_line(mid + dir * 7, mid + dir * 18, Color(Ink.PAPER, 0.8), 4.6, true)
			ci.draw_line(mid + dir * 8, mid + dir * 17, Ink.INK, 1.8, true)
		ci.draw_circle(mid, 2.4, Ink.RED))
	_reticle.hide()
	wait_lb = U.label(vw, G.t("ui.map.painting"), "display", 14.0, T.INK2, 600, 0.24, false, 1.0)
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


## A viewport the size of the map window, drawn only when it is told to.
func _easel(parent: Node) -> SubViewport:
	var v := SubViewport.new()
	v.disable_3d = true
	v.gui_disable_input = true
	v.size_2d_override_stretch = true
	v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(v)
	return v


func _picture(parent: Node, of: SubViewport) -> TextureRect:
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture = of.get_texture()
	r.name = "picture"
	parent.add_child(r)
	return r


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
	var hv := K.scrap(side, "tape_red")
	here_k = U.tlabel(hv, "ui.map.here", {}, "display", 12.0, T.WINE, 600, 0.24, false, 1.5)
	here_v = U.label(hv, "", "display", 20.0, T.INK, 700, 0.05, false, 1.3)
	here_v.clip_text = true
	here_v.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	here_s = K.para(hv, "", "body", 13, T.INK2, 400, 0.01, 1.25)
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
	_legend("place", "chart.visited")
	_legend("clue", "chart.legend")
	_legend("q", "ui.map.legendQuest")
	_help = U.label(side, "", "body", 13, T.INK2, 500, 0.0, false, 1.3)
	foot = K.hbox(side)


func _legend(kind: String, key: String) -> void:
	var r := K.hbox(side, 8)
	r.custom_minimum_size.y = 22
	var sw := U.drawer(r, Rect2(0, 0, 22, 22), _legend_draw.bind(kind))
	sw.custom_minimum_size = Vector2(22, 22)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := U.tlabel(r, key, {}, "body", 13.0, T.INK2, 400, 0.0, false, 1.5)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


static func _legend_draw(ci: CanvasItem, kind: String) -> void:
	if kind == "place":
		D_.paint(ci, "mark_spire", Rect2(0, 0, 22, 22))
	elif kind == "clue":
		D_.arc(ci, Vector2(11, 11), 8.6, -1.2, TAU - 1.0, 1.3, Ink.RED)
		Ink.text(ci, Vector2(11, 16), "?", 14, Ink.RED, 40.0)
	else:
		var off := Vector2(11, 20.5)
		var rim := PackedVector2Array()
		var body := PackedVector2Array()
		for p in Marker._drop(7.6, 4.4):
			rim.append(p + off)
		for p in Marker._drop(6.2, 3.9):
			body.append(p + off)
		Ink.pin(ci, rim, body, KIND_C.quest)


func _layout() -> void:
	if vw == null:
		return
	var vwid := size.x - GAP - SIDE_W
	get_node("frame").position = Vector2.ZERO
	get_node("frame").size = Vector2(vwid, size.y)
	vw.position = Vector2.ZERO
	vw.size = Vector2(vwid, size.y)
	canvas.size = vw.size
	for v: SubViewport in [raw, art]:
		v.size = Vector2i((vw.size * MvArt.k).ceil()).clampi(2, 4096)
		v.size_2d_override = Vector2i(vw.size.round())
	art.get_node("picture").size = vw.size.round()
	vw.get_node("picture").size = vw.size
	ov.size = vw.size
	_trim.size = vw.size
	_reticle.position = (vw.size - _reticle.size) * 0.5
	_routes.size = vw.size
	zoom_in.position = Vector2(vwid - 18 - 28, size.y - 18 - 28 - 6 - 28)
	zoom_out.position = Vector2(vwid - 18 - 28, size.y - 18 - 28)
	var ws := wait_lb.get_minimum_size()
	wait_lb.size = ws
	wait_lb.position = Vector2((vwid - ws.x) * 0.5, size.y - 18 - ws.y)
	side.position = Vector2(vwid + GAP, 0)
	side.size = Vector2(SIDE_W, size.y)
	_dirty = true


# ---------------------------------------------------------------------------------------------------------------

func show_page() -> void:
	if MapBake.ok():
		MapBake.load_now()
		if not _fog_set:
			_fog_set = true
			MapFog.set_land(MapBake.man.get("fog", {}))
	elif not done:
		idle_paint(40.0)
	_bind_fog()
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


## The explored map follows the journey in play; outside one (the gallery) it takes the sample journey, seeded from
## the places that journey has seen.
func _bind_fog() -> void:
	var st = ui.model.state() if ui else null
	if not (st is Dictionary) or is_same(st, MapFog._state):
		return
	var sv = G.sys("save")
	var playing: bool = sv != null and bool(sv.get("started"))
	if playing and not is_same(sv.state, st):
		return
	MapFog.bind(st, bool(sv.get("loaded")) if playing else true)


## The gallery's late journey: the land beside these ways ([[x, z], …] each) is seen.
func walk(ways: Array) -> void:
	_bind_fog()
	for w: Array in ways:
		for i in range(1, w.size()):
			var a := Vector2(w[i - 1][0], w[i - 1][1])
			var b := Vector2(w[i][0], w[i][1])
			var n := maxi(1, int(a.distance_to(b) / 90.0))
			for j in n + 1:
				var p := a.lerp(b, float(j) / n)
				MapFog.reveal(p.x, p.y, 290.0)


func _region() -> String:
	return menu._region() if menu else ""


func _build() -> void:
	_built_version = _version
	_hover(null)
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
	var lake_on: bool = wsys != null and bool(wsys.get("flooded"))     # the exam's lake lies there from episode two on
	var ids := ["hometown", "forest", "wilds", "bellcrown"]
	if lake_on:
		ids.append("trialLake")
	# a region's name once she has set foot in it
	for id in MapFog.REGIONS:
		if MapFog.progress(id) > 0.0:
			ids.append(id)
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
		var tier := 0 if MapFog.REGIONS.has(id) else (2 if DISTRICTS.has(id) else 1)
		var sub := ""
		var pr := MapFog.progress(id) if tier == 0 and MapBake.ok() else -1.0
		if pr >= 0.0:
			sub = G.t("ui.map.explored", {"n": int(floor(pr * 100.0))})
		_name(id, name, p, tier, sub)
	for row in Names.list():
		if not used.has(row.name):
			used[row.name] = true
			_name(row.id, row.name, Vector2(row.x, row.z), row.tier)
	# provider markers
	for m in K.provider(ui, "map_markers"):
		if not (m is Dictionary) or not (m.get("x") is float or m.get("x") is int) or not (m.get("z") is float or m.get("z") is int):
			continue
		var mk := Marker.new(m)
		mk.wx = float(m.x)
		mk.wz = float(m.z)
		ov.add_child(mk)
		marks.append(mk)
	_field_notes()
	me = Me.new()
	ov.add_child(me)
	if focus:
		ov.move_child(focus, ov.get_child_count() - 1)
	# side panel
	_home = G.t("world.place." + region) if region != "" and G.has_text("world.place." + region) else G.t("world.name")
	_sub = ""
	var wild = G.sys("wilds")
	if wild and wild.has_method("wstate"):
		var pp: Vector3 = _player().get("pos",Vector3.ZERO)
		if region == "":
			_home = G.t("gameplay.wilds.region."+wild.region_of(pp.x,pp.z))
		_sub = G.t("chart.count",{"n":wild.wstate().lm.size(),"max":wild.lms.size(),"s":wild.star_count(),"total":wild.star_total()})
	var bells = G.sys("windbells")
	if bells:
		var guide: Dictionary = bells.guidance()
		if not guide.is_empty():
			_home = guide.card.title
			_sub = guide.card.objective
	_caption()
	_paint_stamps()
	input_changed()
	_dirty = true


func _name(id: String, text: String, at: Vector2, tier: int, sub := "") -> void:
	var pl := Place.new(text, tier, sub)
	pl.id = id
	pl.wx = at.x
	pl.wz = at.y
	ov.add_child(pl)
	places.append(pl)


func input_changed() -> void:
	if not foot:
		return
	var input = G.sys("input")
	var chart_help := "client.pad.chart" if input and input.trackpad.enabled else "chart.help"
	_help.text = G.t("android.map.help" if ui.touch != null else ("client.ui.padFocus" if ui.input.using_pad else chart_help))
	_reticle.visible = ui.input.using_pad
	for c in foot.get_children():
		foot.remove_child(c)
		c.queue_free()
	if ui.touch != null:
		var center := U.button(foot, G.t("android.map.center"), "", false, false, 15)
		var clear := U.button(foot, G.t("android.map.clear"), "", false, false, 15)
		center.custom_minimum_size = Vector2(108, 40)
		clear.custom_minimum_size = Vector2(108, 40)
		center.picked.connect(_recenter)
		clear.picked.connect(func(): pin_at(Vector2.INF))
	else:
		var msg := "client.ui.padMap" if ui.input.using_pad else "ui.menu.hintMap"
		if not ui.input.using_pad and input and input.trackpad.enabled:
			msg = "client.pad.center"
		var hl := U.hint_line(null, msg, {"ok": ui.input.code_label("Enter")}, 13.0, T.INK2, true, true, 0.04)
		foot.add_child(hl)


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


func _recenter() -> void:
	_fly = null
	_focus_player()
	view.zoom = maxf(view.zoom, 1.6)
	_clamp_view()
	_dirty = true


func _focus_player() -> void:
	var p: Vector3 = _player().get("pos", Vector3.ZERO)
	view.cx = p.x
	view.cz = p.z


func _base_scale() -> float:
	return minf(vw.size.x / (2.0 * EXT + 400.0), vw.size.y / 3000.0)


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


# Optional field bearing. It is a separate HUD layer, so clearing it never
# drops a quest, a race gate or her current objective.
func pin_at(at: Vector2) -> void:
	var wild = G.sys("wilds")
	if not wild or not wild.get("roads"):
		return
	if at.is_finite() and (absf(at.x)>EXT or absf(at.y)>EXT):
		return
	wild.roads.set_target(at,wild.wstate())
	_target = at
	_dirty = true
	_hover(null)
	_caption()


func _click(pos: Vector2) -> void:
	if _target.is_finite() and to_screen(_target.x,_target.y).distance_to(pos)<17.0:
		pin_at(Vector2.INF)
		return
	var mk = _pick(pos)
	var at := Vector2(view.cx,view.cz) + (pos-vw.size*0.5)/_scale
	if mk:
		at = Vector2(mk.wx,mk.wz)
	pin_at(at)


func _pick(p: Vector2):
	for mk in marks:
		if mk.visible and mk.badge_rect().grow(3).has_point(p):
			return mk
	return null


func _hover(mk) -> void:
	if mk == _over:
		return
	if is_instance_valid(_over):
		_over.hot = false
		_over.queue_redraw()
	_over = mk
	if mk:
		mk.hot = true
		mk.queue_redraw()
	vw.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if mk else Control.CURSOR_DRAG
	_caption()
	_routes.queue_redraw()


func _caption() -> void:
	var name: String = _home
	var desc := _sub
	if _target.is_finite() or _over:
		var at := _target
		name = G.t("chart.pin")
		if not _over:
			for mk in marks:
				if mk.title != "" and at.distance_squared_to(Vector2(mk.wx,mk.wz)) < 1.0:
					name = mk.title
					break
		if _over:
			at = Vector2(_over.wx,_over.wz)
			name = _over.title if _over.title != "" else G.t("chart.find")
		var player_at: Vector3 = _player().get("pos",Vector3.ZERO)
		var ground = _world()
		var height := maxf(0.0,ground.height_at(at.x,at.y)) if ground else 0.0
		var delta := at - Vector2(player_at.x,player_at.z)
		var intervals := roundi(atan2(delta.x,-delta.y) * 4.0/PI)
		desc = G.t("chart.bearing",{"dir":G.t("chart.d"+str(posmod(intervals,8))),"m":roundi(delta.length()),"h":roundi(height)})
	U.write(here_v, name)
	here_s.text = desc
	here_s.visible = desc != ""
	here_k.text = G.t("chart.near" if _over else ("chart.track" if _target.is_finite() else "ui.map.here"))


func _field_notes() -> void:
	_legs.clear()
	_target = Vector2.INF
	var wild = G.sys("wilds")
	if not wild or not wild.get("roads"):
		return
	var state: Dictionary = wild.wstate()
	_target = wild.roads.target
	for leg in wild.roads.legs:
		if not wild.roads.ink(state,leg.id):
			continue
		_legs.append(leg)
		if state.lm.has(leg.id):
			continue
		var path: PackedVector2Array = leg.path
		var m := Marker.new({"kind":"clue","symbol":"clue","scale":"large",
			"label":G.t("chart.hint"+str(leg.family)),"landmark":leg.id})
		m.wx = path[-1].x
		m.wz = path[-1].y
		ov.add_child(m)
		marks.append(m)


func _ink_routes() -> void:
	_draw_sea_art()
	# the footpaths she knows, dotted; from afar they would only be dust
	var near := smoothstep(1.15, 1.6, float(view.zoom))
	if near > 0.0:
		var dots := Names.dots(vw.size, to_screen(0.0, 0.0), _scale, 5.6, 1.7)
		if not dots.is_empty():
			_routes.draw_multiline(dots, Color(Ink.PAPER, 0.55 * near), 3.4)
			_routes.draw_multiline(dots, Color(Ink.INK, 0.80 * near), 1.7)
	_draw_wind()
	for mk in marks:
		if mk.area > 0.0:
			_wash(mk)
	for leg in _legs:
		var selected: bool = _over != null and _over.site == leg.id
		var path: PackedVector2Array = leg.path
		var goal := path[-1]
		selected = selected or (_target.is_finite() and goal.distance_to(_target)<2.0)
		if not selected and view.zoom<1.85:
			continue
		for j in range(1,path.size()):
			var a := to_screen(path[j-1].x,path[j-1].y)
			var b := to_screen(path[j].x,path[j].y)
			if not Rect2(Vector2.ZERO,vw.size).grow(20).intersects(Rect2(a,b-a).abs(),true):
				continue
			if selected:
				Ink.dashed(_routes,a,b,Ink.RED)
			else:
				Ink.dashed(_routes,a,b,Color(Ink.INK,0.75),6.0,1.1)
	if _target.is_finite():
		var pos: Vector3 = _player().get("pos", Vector3.ZERO)
		var a := to_screen(pos.x,pos.z)
		var b := to_screen(_target.x,_target.y)
		Ink.dashed(_routes,a,b,Ink.RED,12.0,2.6,clampf(a.distance_to(b)*0.07,-26.0,26.0)*(1.0 if b.x>a.x else -1.0))


func _ornament() -> void:
	var c := _trim
	Ink.compass(c, Rect2(17, 27, 66, 66))
	Ink.ruler(c,_scale,vw.size.y)
	if _target.is_finite():
		# where the line ends: a cross in a ring
		var p := to_screen(_target.x,_target.y)
		D_.arc(c, p, 12.5, -0.4, TAU + 0.1, 4.2, Color(Ink.PAPER, 0.6))
		D_.arc(c, p, 12.5, -0.4, TAU + 0.1, 1.9, Ink.RED)
		for q: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
			D_.pen(c, p - q * 6.0, p + q * 6.0, 2.6, Ink.RED, 3.0)


## The pictures of the open sea, as large as the sheet; gone when the pen gets close.
func _draw_sea_art() -> void:
	var a := 0.86 * (1.0 - smoothstep(3.6, 5.0, float(view.zoom)))
	if a <= 0.0 or not MapBake.ok():
		return
	var sheet := Rect2(Vector2.ZERO, vw.size)
	for q: Array in SEA_ART:
		var t := MvArt.painting(q[0])
		var w: float = q[3] * _scale
		var r := Rect2(to_screen(q[1], q[2]) - Vector2(w, w * t.get_height() / t.get_width()) * 0.5, Vector2(w, w * t.get_height() / t.get_width()))
		if not sheet.intersects(r):
			continue
		if q[4]:
			r = Rect2(r.position, Vector2(-r.size.x, r.size.y))
		_routes.draw_texture_rect(t, r, false, Color(1, 1, 1, a))


func _wheel(p: Vector2,factor: float) -> void:
	var before := _base_scale()*float(view.zoom)
	_zoom_by(factor)
	var shift := (p-vw.size*0.5)*(1.0/before-1.0/(_base_scale()*float(view.zoom)))
	view.cx += shift.x
	view.cz += shift.y
	_clamp_view()


func trackpad_input(e: InputEventGesture, points: float) -> bool:
	if not is_instance_valid(vw) or vw.size.x <= 0.0 or vw.size.y <= 0.0:
		return false
	var at := vw.get_global_transform_with_canvas().affine_inverse() * e.position
	if not Rect2(Vector2.ZERO, vw.size).has_point(at):
		return false
	_reticle.hide()
	_pan_or_zoom(e, at, points)
	return true


func _pan_or_zoom(e: InputEventGesture, at: Vector2, units: float) -> void:
	# Two fingers take over from a pending click and any stamp animation.
	_drag = null
	_fly = null
	_hover(null)
	if e is InputEventMagnifyGesture and is_finite(e.factor) and e.factor > 0.0:
		_wheel(at, clampf(e.factor, 0.65, 1.5))
	elif e is InputEventPanGesture and e.delta.is_finite():
		var delta: Vector2 = e.delta * units / maxf(0.00001, _base_scale() * float(view.zoom))
		view.cx += delta.x
		view.cz += delta.y
		_clamp_view()
		_dirty = true


func _on_view_input(e: InputEvent) -> void:
	if e is InputEventMouseButton or e is InputEventMouseMotion:
		_reticle.hide()
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_wheel(e.position,1.2)
			accept_event()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_wheel(e.position,1.0/1.2)
			accept_event()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_fly = null
				_drag = {"x": e.position.x, "y": e.position.y, "cx": view.cx, "cz": view.cz,"moved":false}
			else:
				if not e.canceled and _drag!=null and not _drag.moved and e.position.distance_to(Vector2(_drag.x,_drag.y))<4.0:
					_click(e.position)
				_drag = null
			accept_event()
		elif e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
			pin_at(Vector2.INF)
			accept_event()
	elif e is InputEventMouseMotion and _drag != null:
		if not _drag.moved and e.position.distance_to(Vector2(_drag.x,_drag.y)) < 4.0:
			return
		_drag.moved = true
		_hover(null)
		view.cx = _drag.cx - (e.position.x - _drag.x) / _scale
		view.cz = _drag.cz - (e.position.y - _drag.y) / _scale
		_clamp_view()
		_dirty = true
	elif e is InputEventMouseMotion:
		_hover(_pick(e.position))
	elif e is InputEventGesture:
		_pan_or_zoom(e, e.position, 8.0)
		accept_event()


func update(rdt: float) -> void:
	_rdt = rdt
	_t += rdt
	if MapBake.ok():
		MapBake.poll()
		if MapBake.version != _bake_v:
			_bake_v = MapBake.version
			_dirty = true
		if MapFog.version != _fog_v:
			_fog_v = MapFog.version
			_dirty = true
	elif not done:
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
	wait_lb.visible = not ready_now()
	if wait_lb.visible:
		wait_lb.modulate.a = 0.725 + 0.275 * cos(_t / 1.4 * TAU)
	_redraw()


func _redraw() -> void:
	if not _dirty or vw.size.x < 2.0:
		return
	_dirty = false
	_scale = _base_scale() * float(view.zoom)
	paint.set_shader_parameter("closed", MapFog.texture() if MapBake.ok() and MapFog.has_land() else null)
	paint.set_shader_parameter("win", vw.size)
	paint.set_shader_parameter("corner", Vector2(view.cx, view.cz) - vw.size * 0.5 / _scale)
	paint.set_shader_parameter("mpu", 1.0 / _scale)
	paint.set_shader_parameter("grid", 500.0 if _scale < 0.32 else (200.0 if _scale < 0.8 else 100.0))
	raw.render_target_update_mode = SubViewport.UPDATE_ONCE
	art.render_target_update_mode = SubViewport.UPDATE_ONCE
	_trim.queue_redraw()
	_routes.queue_redraw()
	canvas.queue_redraw()
	for pl in places:
		pl.place(to_screen(pl.wx, pl.wz), vw.size)
	for mk in marks:
		mk.place(to_screen(mk.wx, mk.wz))
		mk.bob(_t)
	if focus and focus.visible:
		var d := maxf(14.0, 2.0 * focus.r * _scale)
		focus.size = Vector2(d, d)
		focus.position = to_screen(focus.wx, focus.wz) - focus.size * 0.5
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
	_declutter()


# At island scale reserve the skyline, active tasks and the traveller.
# A local view reveals minor landmarks. At street scale keep individual finds.
func _declutter() -> void:
	_taken.clear()
	var z := float(view.zoom)
	_taken.append(Rect2(10,12,80,86))
	_taken.append(Rect2(9,vw.size.y-46,205,38))
	_taken.append(Rect2(vw.size.x-52,vw.size.y-86,46,78))
	if me:
		_taken.append(Rect2(me.position,Vector2(34,35+me.nm.size.y)))
	for mk in marks:
		mk.visible = false
		if mk.tx:
			mk.tx.visible = false
	# The camera scale gates the badges themselves as well as the names.
	for priority in 5:
		for mk in marks:
			if mk.priority != priority or z < mk.threshold:
				continue
			var box: Rect2 = mk.badge_rect()
			if not Rect2(Vector2.ZERO,vw.size).grow(4).intersects(box):
				continue
			if priority>0 and _hit(box.grow(1.0)):
				continue
			mk.visible = true
			_taken.append(box)
			if mk.tx and (mk.kind=="quest" or (mk.kind=="windbell" and z>=1.55) or (mk.site!="" and z>=2.1)):
				var label: Rect2 = mk.label_rect()
				mk.tx.visible = (mk.quiet or not _hit(label)) and Rect2(Vector2.ZERO,vw.size).encloses(label)      # a quiet one is only its name: it has found room above
				if mk.tx.visible:
					_taken.append(label)
	for tier: int in SHOWN:
		for pl in places:
			if pl.tier != tier:
				continue
			pl.visible = z >= SHOWN[tier][0] and z < SHOWN[tier][1]
			if not pl.visible:
				continue
			var r := Rect2(pl.position, pl.size).grow(2.0)
			if _hit(r):
				# a badge or a name in the way: try just above it, then just below (within 70 px), before giving up
				var moved := false
				var q := _first_hit(r)
				var tries := [q.position.y - r.end.y - 1.0, q.end.y - r.position.y + 1.0]
				if absf(tries[1]) < absf(tries[0]):
					tries.reverse()
				for dy in tries:
					var r2 := Rect2(r.position + Vector2(0, dy), r.size)
					if absf(dy) <= 70.0 and not _hit(r2):
						pl.position.y += dy
						r = r2
						moved = true
						break
				if not moved:
					pl.visible = false
					continue
			_taken.append(r)
	if _over and not _over.visible:
		_hover(null)


func _first_hit(r: Rect2) -> Rect2:
	for q in _taken:
		if r.intersects(q):
			return q
	return r


func _hit(r: Rect2) -> bool:
	for q in _taken:
		if r.intersects(q):
			return true
	return false


## Somewhere in here: a thin wash and a pencil line that went round one and a half times. Rain has slanted strokes in it
## and no line. The circle never gets smaller than its badge.
func _wash(mk: Marker) -> void:
	var c := to_screen(mk.wx, mk.wz)
	var r := maxf(mk.area * _scale, 15.0)
	if not Rect2(Vector2.ZERO, vw.size).grow(r).has_point(c):
		return
	D_.dab(_routes, c, r * 2.06, Color(mk.accent, 0.40 if mk.quiet else 0.34), 1, mk.wx)
	if mk.quiet:
		var n := clampi(int(r / 7.0), 3, 12)
		for i in n:
			var a := i * 2.4
			var p := c + Vector2.from_angle(a) * r * 0.82 * sqrt((i + 0.5) / n)
			var s := Vector2(-2.2, 6.0)
			D_.pen(_routes, p - s, p + s, 1.5, mk.accent.darkened(0.35), 3.0)
		return
	var ring := PackedVector2Array()
	for i in 73:
		var a := i * TAU * 1.5 / 72.0
		ring.append(c + Vector2.from_angle(a - 1.0) * r * (1.0 + 0.022 * sin(a * 2.0 / 3.0) + 0.012 * sin(a * 3.0 + mk.wx)))
	D_.stroke(_routes, ring, 1.7, Color(mk.accent.darkened(0.12), 0.95), 12.0, 30.0)


## Show closed passes even before the first crossing. Use the same ellipses and
## elevation samples as movement and leave the open country's parchment clear.
func _draw_wind() -> void:
	var bells = G.sys("windbells")
	if not bells:
		return
	# A bearing with no destination pin, label or countdown until the first sighting.
	var q = G.sys("quests")
	var rider = G.sys("player")
	if rider and q and q.at("mages", "lake") and not bells.story_goal("lake").is_empty():
		var origin := to_screen(rider.pos.x, rider.pos.z)
		var heading := (to_screen(bells.ARCH.x, bells.ARCH.z) - origin).normalized()
		for j in 3:
			var tip := origin + heading * (30.0 + j * 12.0)
			var foot := tip - heading * 6.5
			var wing := heading.orthogonal() * 6.0
			var path := PackedVector2Array([foot + wing, tip, foot - wing])
			_routes.draw_polyline(path, Color(Ink.PAPER, 0.7), 4.4, true)
			_routes.draw_polyline(path, Ink.RED, 2.1, true)
	for i in bells.routes.size():
		if bells.stage(i) == 3 or (not bells.discovered(i) and bells.approaching() != i):
			continue
		var r: Dictionary = bells.routes[i]
		var c := to_screen(r.center.x, r.center.y)
		var radii: Vector2 = r.radius * _scale
		var ring := PackedVector2Array()
		for j in 64:
			ring.append(c + Vector2.from_angle(j * TAU / 64.0) * radii)
		_routes.draw_colored_polygon(ring, Color(Ink.OCHRE, 0.13))
		ring.append(ring[0])
		D_.stroke(_routes, ring, 1.4, Color(Ink.OCHRE.darkened(0.2), 0.85))
		if not bells.discovered(i):
			continue
		if r.id == "post" or r.has("inner"):
			for trail in ([r.path, r.inner] if r.has("inner") else [r.path]):
				var path := PackedVector2Array()
				for p: Vector3 in trail:
					path.append(to_screen(p.x, p.z))
				_routes.draw_polyline(path, Color(Ink.PAPER, 0.7), 4.0, true)
				_routes.draw_polyline(path, Color(Ink.INK, 0.9), 1.7, true)
		for p: Vector3 in (r.points if r.id == "post" else [r.points[2]]):
			var at := to_screen(p.x, p.z)
			_routes.draw_circle(at, 3.8, Ink.INK)
			_routes.draw_circle(at, 2.4, Ink.PAPER)


func _draw_districts() -> void:
	var w = _world()
	if w and w.get("districts") and w.districts.chart.mesh:
		var xf := Transform2D(Vector2.RIGHT * _scale, Vector2.DOWN * _scale, to_screen(0, 0))
		canvas.draw_mesh(w.districts.chart.mesh, null, xf)


func _draw_map() -> void:
	var Wd := vw.size.x
	var Hd := vw.size.y
	if MapBake.ok():
		canvas.draw_rect(Rect2(0, 0, Wd, Hd), MapBake.sea)
		MapBake.draw(canvas, to_screen(-MapBake.half, -MapBake.half), _scale, Rect2(0, 0, Wd, Hd))
		_draw_districts()
		return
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
	_draw_districts()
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
	if inp.code_pressed("KeyF"):
		pin_at(Vector2(view.cx,view.cz))
	if inp.code_pressed("KeyX"):
		pin_at(Vector2.INF)
	if inp.confirm(false):
		_recenter()
	if moved:
		_reticle.show()
		_fly = null
		_clamp_view()
		_dirty = true


func hints() -> Array:
	return [["client.ui.pin", {"pin": "X" if ui.input.using_pad else "F", "clear": "RS" if ui.input.using_pad else "X"}]]
