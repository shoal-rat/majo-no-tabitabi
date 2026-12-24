extends RefCounted
## Every picture of the interface, drawn in code like the web (`src/ui/icons.js`): the 51 SVG pictograms and the
## grimoire ornaments come from mv_icons.json (generated from the web file by gen_icons.mjs), the client's own foods,
## arts and counters from mv_icons_client.json (they win); all are rasterised here at the pixel size they are shown at
## (crisp at 4K); the parchment grain and the starfield are generated from a seed.
## Textures are cached per (name, pixel size, colour).

const MvTok = preload("res://ui/theme/mv_tok.gd")
const JSON_PATH := "res://ui/theme/mv_icons.json"
const OWN_PATH := "res://ui/theme/mv_icons_client.json"

## window pixels per design unit (set by the ui system on resize; 1.5 at 1080p)
static var k: float = 1.0
static var _db: Dictionary = {}
static var _painted: Dictionary = {}
static var _tex: Dictionary = {}
static var _parch: Texture2D
static var _stars: Texture2D


static func db() -> Dictionary:
	if _db.is_empty():
		var txt := FileAccess.get_file_as_string(JSON_PATH)
		var v = JSON.parse_string(txt)
		_db = v if v is Dictionary else {"icons": {}, "alias": {}, "orn": {}}
		var own = JSON.parse_string(FileAccess.get_file_as_string(OWN_PATH))
		if own is Dictionary:
			_db.icons.merge(own.icons, true)
			for n in own.get("painted", []):
				_painted[n] = true
	return _db


## Does this pictogram carry its own colours (a food)? Then it is drawn as it is, not in the ink around it.
static func painted(name: String) -> bool:
	db()
	return _painted.has(name)


static func has_icon(name: String) -> bool:
	var d := db()
	return d.icons.has(name) or (d.alias.has(name) and d.icons.has(d.alias[name]))


static func _icon_svg(name: String) -> String:
	var d := db()
	if d.icons.has(name):
		return d.icons[name]
	if d.alias.has(name) and d.icons.has(d.alias[name]):
		return d.icons[d.alias[name]]
	return d.icons.get("quest", "")


static func _raster(svg: String, scale: float) -> ImageTexture:
	if not svg.contains("xmlns="):
		svg = svg.replace("<svg ", "<svg xmlns=\"http://www.w3.org/2000/svg\" ")
	var img := Image.new()
	if img.load_svg_from_string(svg, scale) != OK:
		img = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A pictogram tinted `color` (its currentColor), rasterised for `units` design units at the current scale.
static func icon(name: String, units: float, color: Color = Color.WHITE) -> Texture2D:
	var px := maxi(8, int(ceil(units * k)))
	var key := "i|%s|%d|%s" % [name, px, color.to_html()]
	if _tex.has(key):
		return _tex[key]
	var svg := _icon_svg(name).replace("currentColor", "#" + color.to_html(false))
	if color.a < 0.999:
		svg = svg.replace("<svg ", "<svg opacity=\"%.3f\" " % color.a)
	var t := _raster(svg, px / 24.0)
	_tex[key] = t
	return t


## An ornament (filigree_paper, filigree_night, star4, flourish, astrolabe, ribbon) rasterised `oversample` times its
## SVG size at the current scale (`units_w` = the width it is shown at, for the masks). Masks are black: draw them
## through `tinted` or modulate.
static func orn(name: String, units_w: float = 0.0) -> Texture2D:
	var svg: String = db().orn.get(name, "")
	var vb := _viewbox(svg)
	var scale := (units_w * k / vb.x) if units_w > 0.0 else k * 1.5
	scale = maxf(scale, 0.25)
	var key := "o|%s|%.3f" % [name, scale]
	if _tex.has(key):
		return _tex[key]
	# masks are drawn in black in the web (CSS mask); here they become white so `modulate` tints them
	if name in ["star4", "flourish", "astrolabe"]:
		svg = svg.replace("#000", "#fff")
	var t := _raster(svg, scale)
	_tex[key] = t
	return t


static func _viewbox(svg: String) -> Vector2:
	var i := svg.find("viewBox=\"")
	if i < 0:
		return Vector2(24, 24)
	var parts := svg.substr(i + 9, svg.find("\"", i + 9) - i - 9).split(" ")
	return Vector2(float(parts[2]), float(parts[3])) if parts.size() >= 4 else Vector2(24, 24)


## The filigree frame / ribbon as nine slices: `src` = slice widths in SVG units (l, t, r, b), `dst` = shown widths
## in design units. The ornament is rasterised so its slices map 1:1 to window pixels.
static func nine(ci: CanvasItem, name: String, rect: Rect2, src: Vector4, dst: Vector4, modulate := Color.WHITE, fill_center := true) -> void:
	var svg: String = db().orn.get(name, "")
	var vb := _viewbox(svg)
	var scale := maxf(0.25, dst.x * k / maxf(src.x, 0.001))
	var key := "o|%s|%.3f" % [name, scale]
	var tex: Texture2D = _tex.get(key)
	if tex == null:
		tex = _raster(svg, scale)
		_tex[key] = tex
	var ts := Vector2(tex.get_width(), tex.get_height())
	var sx := ts.x / vb.x
	var sy := ts.y / vb.y
	var sl := src.x * sx; var st := src.y * sy; var sr := src.z * sx; var sb := src.w * sy
	var xs := [0.0, sl, ts.x - sr, ts.x]
	var ys := [0.0, st, ts.y - sb, ts.y]
	var dx := [rect.position.x, rect.position.x + dst.x, rect.end.x - dst.z, rect.end.x]
	var dy := [rect.position.y, rect.position.y + dst.y, rect.end.y - dst.w, rect.end.y]
	for j in 3:
		for i in 3:
			if i == 1 and j == 1 and not fill_center:
				continue
			var d := Rect2(dx[i], dy[j], dx[i + 1] - dx[i], dy[j + 1] - dy[j])
			var s := Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j])
			if d.size.x > 0.01 and d.size.y > 0.01 and s.size.x > 0.01 and s.size.y > 0.01:
				ci.draw_texture_rect_region(tex, d, s, modulate)


# ---- generated tiles ----

## Parchment grain (web parchTexture): warm mottling and faint fibres on near-white, tiled with multiply.
static func parch() -> Texture2D:
	if _parch:
		return _parch
	const N := 256
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var buf := PackedFloat32Array()
	buf.resize(N * N * 3)
	for i in N * N:
		var v := (244.0 + rng.randf() * 11.0) / 255.0
		buf[i * 3] = v
		buf[i * 3 + 1] = v - 2.0 / 255.0
		buf[i * 3 + 2] = v - 7.0 / 255.0
	var mott := Color(170 / 255.0, 128 / 255.0, 70 / 255.0)
	for _b in 26:   # soft mottling (source-over blobs, wrapped)
		var cx := rng.randf() * N
		var cy := rng.randf() * N
		var rad := 18.0 + rng.randf() * 46.0
		var al := 0.025 + rng.randf() * 0.035
		for y in range(int(cy - rad), int(cy + rad) + 1):
			for x in range(int(cx - rad), int(cx + rad) + 1):
				var dd := Vector2(x - cx, y - cy).length() / rad
				if dd >= 1.0:
					continue
				var aa := al * (1.0 - dd)
				var i := (posmod(y, N) * N + posmod(x, N)) * 3
				buf[i] = lerpf(buf[i], mott.r, aa)
				buf[i + 1] = lerpf(buf[i + 1], mott.g, aa)
				buf[i + 2] = lerpf(buf[i + 2], mott.b, aa)
	for _f in 90:   # fibres
		var x0 := rng.randf() * N
		var y0 := rng.randf() * N
		var ang := rng.randf() * TAU
		var l := 5.0 + rng.randf() * 18.0
		var white := rng.randf() < 0.5
		var al := (0.2 + rng.randf() * 0.3) if white else (0.04 + rng.randf() * 0.06)
		var c := Color.WHITE if white else Color(130 / 255.0, 100 / 255.0, 60 / 255.0)
		var steps := int(l * 2.0)
		for s in steps:
			var px := posmod(int(x0 + cos(ang) * l * s / steps), N)
			var py := posmod(int(y0 + sin(ang) * l * s / steps), N)
			var i := (py * N + px) * 3
			buf[i] = lerpf(buf[i], c.r, al)
			buf[i + 1] = lerpf(buf[i + 1], c.g, al)
			buf[i + 2] = lerpf(buf[i + 2], c.b, al)
	var bytes := PackedByteArray()
	bytes.resize(N * N * 4)
	for i in N * N:
		bytes[i * 4] = int(clampf(buf[i * 3], 0, 1) * 255)
		bytes[i * 4 + 1] = int(clampf(buf[i * 3 + 1], 0, 1) * 255)
		bytes[i * 4 + 2] = int(clampf(buf[i * 3 + 2], 0, 1) * 255)
		bytes[i * 4 + 3] = 255
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	_parch = ImageTexture.create_from_image(img)
	return _parch


## A sparse starfield (transparent tile) for night covers (web starfield).
static func stars() -> Texture2D:
	if _stars:
		return _stars
	const N := 256
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for _s in 70:
		var x := rng.randf() * N
		var y := rng.randf() * N
		var big := rng.randf() < 0.12
		var cool := rng.randf() < 0.3
		var al := (0.5 + rng.randf() * 0.3) if big else (0.12 + rng.randf() * 0.25)
		var r := (0.9 + rng.randf() * 0.5) if big else (0.35 + rng.randf() * 0.45)
		var c := Color(220 / 255.0, 230 / 255.0, 1.0) if cool else Color(1.0, 244 / 255.0, 220 / 255.0)
		for py in range(int(y - 2), int(y + 3)):
			for px in range(int(x - 2), int(x + 3)):
				var d := Vector2(px + 0.5 - x, py + 0.5 - y).length()
				var cov := clampf(r + 0.5 - d, 0.0, 1.0) * al
				if cov <= 0.0:
					continue
				var qx := posmod(px, N)
				var qy := posmod(py, N)
				var o := img.get_pixel(qx, qy)
				var na := cov + o.a * (1.0 - cov)
				img.set_pixel(qx, qy, Color(c.r, c.g, c.b, na))
	img.generate_mipmaps()
	_stars = ImageTexture.create_from_image(img)
	return _stars


## Forget rasterised pictures (after the window scale changed a lot).
static func flush() -> void:
	_tex.clear()
