extends RefCounted
## fx procedural textures for the ground decals, made once per run and cached (no files, no downloads). Patterns come
## from FastNoiseLite images (C++, fast); the colouring loop is GDScript over 128² (256² for the rune circles).
## Colours follow the web fields (src/elements/fields.js) and decal looks (src/fx/decals.js, circles.js).
##
##   get(style) -> {albedo: Texture2D, emission: Texture2D or null}

static var _cache := {}


static func get_tex(style: String) -> Dictionary:
	if _cache.has(style):
		return _cache[style]
	var d := _make(style)
	_cache[style] = d
	return d


static func _c(hex: int) -> Color:
	return Color.hex((hex << 8) | 0xff)


static func _noise(kind: int, freq: float, seed: int, size: int, cell_ret := FastNoiseLite.RETURN_DISTANCE) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.noise_type = kind
	n.frequency = freq
	n.seed = seed
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if kind != FastNoiseLite.TYPE_CELLULAR else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = 4
	n.cellular_return_type = cell_ret
	n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	var img := n.get_seamless_image(size, size, false, false, 0.1, true)
	img.convert(Image.FORMAT_L8)
	return img.get_data()


static func _tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make(style: String) -> Dictionary:
	match style:
		"ring_fine":
			return _radial(160, func(r: float, a: float, _i: int) -> Color:
				var k := 0.84 + 0.08 * sin(a * 7.0) + 0.075 * cos(a * 4.0)
				var d := r - 0.877 + 0.009 * sin(7.0 * a) + 0.007 * cos(11.0 * a)
				var glint := 0.42 * smoothstep(0.3, 0.9, cos(5.0 * a)) * exp(-pow((d + 0.061) / 0.015, 2.0))
				var line := 0.82 * exp(-pow(d / 0.019, 2.0)) + 0.13 * exp(-pow(d / 0.047, 2.0))
				return Color(1, 1, 1, minf(1.0, glint + k * line)), true)
		"ring":
			return _radial(128, func(r: float, _a: float, _i: int) -> Color:
				var d := (r - 0.86) / 0.07
				var k := exp(-d * d) + 0.1 * exp(-pow((r - 0.8) / 0.18, 2.0))
				return Color(1, 1, 1, clampf(k, 0.0, 1.0)), true)
		"glow":
			return _radial(64, func(r: float, _a: float, _i: int) -> Color:
				return Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.8)), true)
		"soft", "disc":
			return _radial(64, func(r: float, _a: float, _i: int) -> Color:
				return Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.6)), false)
		"sigil_outer":
			return _sigil(true)
		"sigil_inner":
			return _sigil(false)
	return _field(style)


## Radial helper: fn(r 0..1, angle, pixel index) -> Color (rgba). emission = the same image when glow.
static func _radial(size: int, fn: Callable, glow: bool) -> Dictionary:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var h := size * 0.5
	for y in size:
		for x in size:
			var dx := (x + 0.5 - h) / h
			var dy := (y + 0.5 - h) / h
			img.set_pixel(x, y, fn.call(sqrt(dx * dx + dy * dy), atan2(dy, dx), y * size + x))
	var t := _tex(img)
	if not glow:
		return {"albedo": t, "emission": null}
	var em := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var c := img.get_pixel(x, y)
			em.set_pixel(x, y, Color(c.r * c.a, c.g * c.a, c.b * c.a, 1.0))
	return {"albedo": t, "emission": _tex(em)}


## The layered rune circle of the web (circles.js CIRCLE), two layers that turn against each other:
## outer = double band with glyph ticks between; inner = star polygon (hexagram) + glyph ring + core ring.
static func _sigil(outer: bool) -> Dictionary:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var em := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var h := size * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if outer else 11
	var glyphs := PackedFloat32Array()
	for i in 32:
		glyphs.append(rng.randf())
	for y in size:
		for x in size:
			var dx := (x + 0.5 - h) / h
			var dy := (y + 0.5 - h) / h
			var r := sqrt(dx * dx + dy * dy)
			var a := atan2(dy, dx)
			var k := 0.0
			var w := 1.8 / size * 2.0
			if outer:
				k = maxf(k, exp(-pow((r - 0.95) / w, 2.0)))
				k = maxf(k, exp(-pow((r - 0.79) / w, 2.0)))
				k = maxf(k, exp(-pow((r - 0.75) / (w * 0.7), 2.0)) * 0.7)
				# glyphs in 24 cells between the bands
				var cells := 24.0
				var u := (a / TAU + 0.5) * cells
				var ci := int(floorf(u)) % 24
				var fu := u - floorf(u)
				var g := glyphs[ci]
				var v := (r - 0.8) / 0.14
				if v > 0.08 and v < 0.92:
					var gx := (fu - 0.5) * 2.0
					var gy := (v - 0.5) * 2.0
					var s := 0.0
					s = maxf(s, exp(-pow(gx / 0.09, 2.0)) * (1.0 if absf(gy) < 0.7 else 0.0))
					if g > 0.3:
						s = maxf(s, exp(-pow((gy - (g - 0.6)) / 0.1, 2.0)) * (1.0 if absf(gx) < 0.55 else 0.0))
					if g > 0.6:
						s = maxf(s, exp(-pow((sqrt(gx * gx + gy * gy) - 0.45) / 0.1, 2.0)))
					if g < 0.2:
						s = maxf(s, exp(-pow((gx - gy * 0.8) / 0.1, 2.0)) * (1.0 if absf(gy) < 0.7 else 0.0))
					k = maxf(k, s * 0.9)
				# small round dots on the outer band every 30°
				var dd := fmod(a + TAU, TAU / 12.0) - TAU / 24.0
				var dpx := dd * 0.95
				k = maxf(k, exp(-(dpx * dpx + pow(r - 0.95, 2.0)) / (w * w * 5.0)))
			else:
				# hexagram: two triangles inscribed in r .66
				for tri in 2:
					var off := tri * PI / 3.0
					for e in 3:
						var t0 := off + e * TAU / 3.0 - PI / 2.0
						var t1 := t0 + TAU / 3.0
						var p0 := Vector2(cos(t0), sin(t0)) * 0.66
						var p1 := Vector2(cos(t1), sin(t1)) * 0.66
						var pa := Vector2(dx, dy) - p0
						var ba := p1 - p0
						var hh := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
						var dist := (pa - ba * hh).length()
						k = maxf(k, exp(-pow(dist / w, 2.0)))
				k = maxf(k, exp(-pow((r - 0.66) / w, 2.0)))
				k = maxf(k, exp(-pow((r - 0.34) / w, 2.0)))
				k = maxf(k, exp(-pow((r - 0.28) / (w * 0.7), 2.0)) * 0.7)
				# glyph ring between .36 and .62 (12 cells)
				var u := (a / TAU + 0.5) * 12.0
				var fu := u - floorf(u)
				var v := (r - 0.42) / 0.14
				if v > 0.0 and v < 1.0:
					var gx := (fu - 0.5) * 2.0
					var gy := (v - 0.5) * 2.0
					var gc := sqrt(gx * gx + gy * gy)
					k = maxf(k, exp(-pow((gc - 0.42) / 0.12, 2.0)) * 0.8)
					k = maxf(k, exp(-pow(gx / 0.1, 2.0)) * (1.0 if absf(gy) < 0.45 else 0.0) * 0.8)
				# core sparkle
				k = maxf(k, exp(-r * r / 0.004) * 0.9)
			var edge := clampf((1.0 - r) * 40.0, 0.0, 1.0)
			var kk := clampf(k, 0.0, 1.0) * edge
			img.set_pixel(x, y, Color(1, 1, 1, kk))
			em.set_pixel(x, y, Color(kk, kk, kk, 1.0))
	return {"albedo": _tex(img), "emission": _tex(em)}


## The field / mark looks: albedo (with coverage in alpha) and an optional emission image.
static func _field(style: String) -> Dictionary:
	var size := 128
	var fbm := _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.035, hash(style) % 1000, size)
	var cells := PackedByteArray()
	var edges := PackedByteArray()
	if style in ["icesheet", "mud", "lava", "charged", "crack"]:
		cells = _noise(FastNoiseLite.TYPE_CELLULAR, 0.06 if style != "crack" else 0.045, 3 + style.length(), size, FastNoiseLite.RETURN_CELL_VALUE)
		edges = _noise(FastNoiseLite.TYPE_CELLULAR, 0.06 if style != "crack" else 0.045, 3 + style.length(), size, FastNoiseLite.RETURN_DISTANCE2_SUB)
	var streak := PackedByteArray()
	if style in ["frost", "icesheet"]:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX
		n.frequency = 0.02
		n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		n.fractal_octaves = 3
		n.seed = 5
		var im := Image.create(size, size, false, Image.FORMAT_L8)
		for y in size:
			for x in size:
				im.set_pixel(x, y, Color.from_hsv(0, 0, clampf(n.get_noise_2d(x * 0.35, y * 2.2) * 0.5 + 0.5, 0.0, 1.0)))
		streak = im.get_data()
	var alb := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var emi: Image = null
	if style in ["lava", "charged", "puddle", "icesheet"]:
		emi = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var h := size * 0.5
	for y in size:
		for x in size:
			var i := y * size + x
			var dx := (x + 0.5 - h) / h
			var dy := (y + 0.5 - h) / h
			var r := sqrt(dx * dx + dy * dy)
			var n := fbm[i] / 255.0
			var edge_r := r + (n - 0.5) * 0.35
			var cov := clampf((0.92 - edge_r) / 0.08, 0.0, 1.0)
			var c := Color(1, 1, 1, cov)
			var e := Color(0, 0, 0, 1)
			var ce := (edges[i] / 255.0) if edges.size() > 0 else 0.0
			var cv := (cells[i] / 255.0) if cells.size() > 0 else 0.0
			var st := (streak[i] / 255.0) if streak.size() > 0 else 0.0
			match style:
				"puddle", "charged":
					var rim := clampf(1.0 - absf(edge_r - 0.84) / 0.07, 0.0, 1.0)
					var base := _c(0x1b4560).lerp(_c(0x2a6a8c), n * 0.6)
					c = base.lerp(_c(0xa8e6ff), rim * 0.55)
					c.a = cov * 0.92
					e = _c(0xa8e6ff) * (rim * 0.35 + pow(n, 6.0) * 0.6)
					if style == "charged":
						var seam := clampf(1.0 - ce * 6.0, 0.0, 1.0)
						c = c.lerp(_c(0x9a6cff), seam * 0.7)
						e = e + _c(0x9a6cff) * seam * 1.4
					e.a = 1.0
				"icesheet":
					var ed := clampf(1.0 - ce * 5.0, 0.0, 1.0)
					c = _c(0x8cc4e6).lerp(_c(0xd8f0ff), ed * 0.7 + cv * 0.15 + st * 0.2)
					c.a = clampf((0.95 - edge_r) / 0.05, 0.0, 1.0) * 0.9
					e = _c(0xd8f0ff) * (ed * 0.25 + st * 0.1)
					e.a = 1.0
				"frost":
					c = _c(0xa8d8f4).lerp(_c(0xffffff), st * 0.6)
					c.a = cov * clampf(0.35 + st * 0.8, 0.0, 1.0) * 0.85
				"mud":
					var ed := clampf(1.0 - ce * 5.0, 0.0, 1.0)
					c = _c(0x2b1e14).lerp(_c(0x6e5238), cv * 0.7 + n * 0.3)
					c = c.lerp(_c(0x1e140c), ed * 0.6)
					c.a = cov * 0.95
				"lava":
					var crack := clampf(1.0 - ce * 4.5, 0.0, 1.0)
					var hot := clampf(1.0 - r * 1.1, 0.0, 1.0)
					var glow := clampf(crack + hot * 0.45 * (0.6 + 0.4 * n), 0.0, 1.0)
					c = _c(0x1a1210).lerp(_c(0x3a2418), cv * 0.5)
					c = c.lerp(_c(0xf2460a), glow * 0.85)
					c.a = cov
					e = _c(0xf2460a).lerp(_c(0xffb848), clampf(crack * 0.8 + hot * 0.5, 0.0, 1.0)) * glow
					e.a = 1.0
				"steam":
					c = Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.3) * (0.5 + 0.5 * n))
				"scorch":
					var k := clampf((1.0 - edge_r) / 0.45, 0.0, 1.0)
					c = Color(0.05, 0.04, 0.035).lerp(Color(0.16, 0.11, 0.07), clampf(n * 1.2 - 0.2 + r * 0.4, 0.0, 1.0))
					c.a = pow(k, 1.3) * (0.7 + 0.3 * n)
				"char":
					var k := clampf((1.0 - edge_r) / 0.3, 0.0, 1.0)
					c = Color(0.025, 0.02, 0.02).lerp(Color(0.09, 0.07, 0.06), n * 0.8)
					c.a = pow(k, 0.8) * (0.85 + 0.15 * n)
				"wet":
					var k := clampf((0.95 - edge_r) / 0.35, 0.0, 1.0)
					c = Color(0.07, 0.09, 0.11, k * 0.55)
				"crack":
					var ed := clampf(1.0 - ce * 7.0, 0.0, 1.0)
					var k := clampf((1.0 - edge_r) / 0.4, 0.0, 1.0)
					c = Color(0.08, 0.065, 0.05).lerp(Color(0.25, 0.2, 0.15), 1.0 - ed)
					c.a = clampf(ed * k * 1.1 + k * 0.25, 0.0, 1.0)
				_:
					c = Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.6))
			# never reach the square's edge: the box sides would cut a straight line through tall grass
			c.a *= clampf((1.0 - r) / 0.14, 0.0, 1.0)
			alb.set_pixel(x, y, c)
			if emi:
				var m := c.a
				emi.set_pixel(x, y, Color(clampf(e.r * m, 0, 1), clampf(e.g * m, 0, 1), clampf(e.b * m, 0, 1), 1.0))
	return {"albedo": _tex(alb), "emission": _tex(emi) if emi else null}
