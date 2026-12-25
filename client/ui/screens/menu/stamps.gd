extends RefCounted
## Procedural passport stamps for the journey's countries (web `src/ui/stamps.js`, same seeds → same stamps).
## Each country in data/gen/episodes.json carries `stamp: {seed, ink?, shape?, motif?}`; art(country) builds the web's
## one-ink frame (shape + border style), ornaments (motif, little stars, rules) as SVG, rasterises it once
## (Image.load_svg_from_string), and the Stamp control prints it through a speckle shader (the web's feTurbulence:
## fine grain knocked out, a broad lighter patch, a 1.8u wobble). The name is laid over the stamp's clear centre as
## text (name_y / name_w in %). shapes: circle oval octagon scalloped shield rect hexagon notched · borders: double
## heavy dashed dotted ticks rope · motifs: star crescent sun tower key leaf wave bell quill flower · layouts: crown
## emblem band arc · inks: wine forest ochre indigo plum teal sepia slate.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const Stamps = preload("res://ui/screens/menu/stamps.gd")
const K = preload("res://ui/screens/menu/kit.gd")

const W := 140.0
const H := 100.0
const CX := 70.0
const CY := 50.0
const M32 := 0xFFFFFFFF
const INKS := ["#8b3343", "#2f5a4a", "#86621f", "#34467a", "#6a3d6e", "#2b6468", "#6b4a2e", "#4a5262"]
const SHAPE_IDS := ["circle", "oval", "octagon", "scalloped", "shield", "rect", "hexagon", "notched"]
const BORDER_IDS := ["double", "heavy", "dashed", "dotted", "ticks", "rope"]
const MOTIF_IDS := ["star", "crescent", "sun", "tower", "key", "leaf", "wave", "bell", "quill", "flower"]
const LAYOUTS := ["crown", "emblem", "band", "arc"]
## hw / hh: half extents of the outer rim; round: no room for marks beside the name
const SHAPES := {
	"circle": {"hw": 45, "hh": 45, "round": true},
	"oval": {"hw": 65, "hh": 45},
	"octagon": {"hw": 64, "hh": 44},
	"scalloped": {"hw": 44, "hh": 44, "round": true},
	"shield": {"hw": 43, "hh": 45, "round": true, "nameY": 45},
	"rect": {"hw": 64, "hh": 43},
	"hexagon": {"hw": 66, "hh": 43, "side": 0.62},
	"notched": {"hw": 63, "hh": 43},
}
## the rims drawn, outermost first: [inset d, stroke w, dash, dash offset, cap]
const BORDERS := {
	"double": [[0, 3], [6, 1.2]],
	"heavy": [[0, 4.6], [8, 1]],
	"dashed": [[0, 2.2], [5.5, 1.4, "4.5 2.6"]],
	"dotted": [[0, 1.6], [4.8, 2.6, "0 4.4", 0, "round"], [9.4, 1]],
	"ticks": [[0, 2], [5.2, 5, "0.9 2.2"], [9.4, 1.1]],
	"rope": [[0, 1.3], [3.2, 1.4, "1.5 1.9"], [4.5, 1.4, "1.5 1.9", 0.7], [5.8, 1.4, "1.5 1.9", 1.4], [8.2, 1.3]],
}
const MOTIF_PATHS := {
	"tower": "M-6,11V-3H-8.5V-10H-5.2V-7H-1.7V-10H1.7V-7H5.2V-10H8.5V-3H6V11Z M-2.3,11V5.4A2.3,2.3 0 0 1 2.3,5.4V11Z M-1,-1.6H1V2H-1Z",
	"key": "M0,-11.5A4.6,4.6 0 1 1 0,-2.3A4.6,4.6 0 1 1 0,-11.5Z M0,-9.1A2.2,2.2 0 1 0 0,-4.7A2.2,2.2 0 1 0 0,-9.1Z M-1.25,-2.6H1.25V11.5H-1.25Z M1.25,5H5V7.2H1.25Z M1.25,9H3.8V11.2H1.25Z",
	"leaf": "M0,-11.5C7.5,-6 7.2,5.5 0,11.5C-7.2,5.5 -7.5,-6 0,-11.5Z M-0.55,-7.5L0.55,-7.5L0.55,9L-0.55,9Z",
	"wave": "M-11,-5.5q2.75,-3.4 5.5,0t5.5,0t5.5,0t5.5,0M-11,0.5q2.75,-3.4 5.5,0t5.5,0t5.5,0t5.5,0M-11,6.5q2.75,-3.4 5.5,0t5.5,0t5.5,0t5.5,0",
	"bell": "M0,-11.5C-1.3,-11.5 -1.8,-10.4 -1.7,-9.4C-5.6,-8.4 -7.2,-4.8 -7.2,-0.5V4.2L-9.4,7.6H9.4L7.2,4.2V-0.5C7.2,-4.8 5.6,-8.4 1.7,-9.4C1.8,-10.4 1.3,-11.5 0,-11.5Z M-2.6,8.8A2.6,2.6 0 0 0 2.6,8.8Z",
	"quill": "M9.5,-11.5C3,-10 -3.6,-3.8 -6.8,5.2L-9.6,11.5L-7.4,10.6C-5.6,5.2 -1.6,0.6 3.6,-2.4C6.4,-5.4 8.6,-8.4 9.5,-11.5Z M-6.8,5.2L-5.4,6.2L-1.5,-0.3L-2.6,-0.9Z",
}
const ODD := ["tower", "key", "leaf", "quill"]

const PRINT_SHADER := """
shader_type canvas_item;
// the web's stamp filter: fine grain knocked out of the ink, a broad patch pressed lighter, a wobble at the edges
uniform float seed = 1.0;
uniform vec2 art = vec2(140.0, 100.0);
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21) + seed * 0.1317); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y); }
float fbm(vec2 p) { return 0.62 * vn(p) + 0.38 * vn(p * 2.03 + 7.1); }
void fragment() {
	vec2 q = UV * art;
	vec2 disp = (vec2(vn(q * 0.06 + 3.1), vn(q * 0.06 + 17.7)) - 0.5) * 1.8;
	vec4 t = texture(TEXTURE, UV + disp / art);
	float a1 = clamp(2.8 * fbm(q * 0.9) - 0.62, 0.0, 1.0);
	float a2 = clamp(3.2 * fbm(q * 0.028 + 5.0) - 0.62, 0.0, 1.0);
	COLOR = vec4(t.rgb, t.a * a1 * a2) * COLOR;
}
"""

static var _cache: Dictionary = {}
static var _print: Shader


# ---- numbers and the seeded random (bit-exact with the web's Math.imul / >>> arithmetic) -------------------------

static func f(n: float) -> String:
	return String.num(snappedf(n, 0.01), 2)


static func imul(a: int, b: int) -> int:
	a &= M32
	b &= M32
	return (a * (b & 0xFFFF) + (((a * (b >> 16)) & 0xFFFF) << 16)) & M32


class Rng:
	var a := 0

	func _init(seed: int) -> void:
		a = (Stamps.imul(seed, 2654435761) ^ 0x5bd1e995) & 0xFFFFFFFF

	func next() -> float:
		a = (a + 0x6d2b79f5) & 0xFFFFFFFF
		var x := a
		x = Stamps.imul(x ^ (x >> 15), x | 1)
		x = (x ^ ((x + Stamps.imul(x ^ (x >> 7), x | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF
		return float((x ^ (x >> 14)) & 0xFFFFFFFF) / 4294967296.0


static func hash_str(s: String) -> int:
	var h := 7
	for c in s:
		h = (imul(h, 31) + c.unicode_at(0)) & M32
	return h


# ---- outlines ------------------------------------------------------------------------------------------------------

static func pts2d(pts: Array) -> String:
	var s := "M"
	for i in pts.size():
		s += ("L" if i else "") + f(pts[i].x) + "," + f(pts[i].y)
	return s + "Z"


## a convex polygon with every edge moved inwards by d
static func inset(pts: Array, d: float) -> Array:
	var n := pts.size()
	var lines := []
	for i in n:
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[(i + 1) % n]
		var dv := p2 - p1
		var ln := dv.length()
		lines.append([p1.x - (dv.y / ln) * d, p1.y + (dv.x / ln) * d, dv.x, dv.y])
	var out := []
	for i in n:
		var P: Array = lines[(i + n - 1) % n]
		var L: Array = lines[i]
		var den: float = P[2] * L[3] - P[3] * L[2]
		var t: float = ((L[0] - P[0]) * L[3] - (L[1] - P[1]) * L[2]) / den
		out.append(Vector2(P[0] + t * P[2], P[1] + t * P[3]))
	return out


static func circ(r: float) -> String:
	return "M%s,%sa%s,%s 0 1,0 %s,0a%s,%s 0 1,0 %s,0Z" % [f(CX - r), f(CY), f(r), f(r), f(2 * r), f(r), f(r), f(-2 * r)]


static func ell(rx: float, ry: float) -> String:
	return "M%s,%sa%s,%s 0 1,0 %s,0a%s,%s 0 1,0 %s,0Z" % [f(CX - rx), f(CY), f(rx), f(ry), f(2 * rx), f(rx), f(ry), f(-2 * rx)]


static func rrect(a: float, b: float, r: float) -> String:
	var x0 := f(CX - a)
	var x1 := f(CX + a)
	var y0 := f(CY - b)
	var y1 := f(CY + b)
	var rs := f(r)
	return ("M%s,%sH%sA%s,%s 0 0 1 %s,%sV%sA%s,%s 0 0 1 %s,%sH%sA%s,%s 0 0 1 %s,%sV%sA%s,%s 0 0 1 %s,%sZ" % [
		f(CX - a + r), y0, f(CX + a - r), rs, rs, x1, f(CY - b + r), f(CY + b - r), rs, rs, f(CX + a - r), y1,
		f(CX - a + r), rs, rs, x0, f(CY + b - r), f(CY - b + r), rs, rs, f(CX - a + r), y0])


static func notch(a: float, b: float, k: float) -> String:
	var x0 := f(CX - a)
	var x1 := f(CX + a)
	var y0 := f(CY - b)
	var y1 := f(CY + b)
	var ks := f(k)
	return ("M%s,%sH%sA%s,%s 0 0 0 %s,%sV%sA%s,%s 0 0 0 %s,%sH%sA%s,%s 0 0 0 %s,%sV%sA%s,%s 0 0 0 %s,%sZ" % [
		f(CX - a + k), y0, f(CX + a - k), ks, ks, x1, f(CY - b + k), f(CY + b - k), ks, ks, f(CX + a - k), y1,
		f(CX - a + k), ks, ks, x0, f(CY + b - k), f(CY - b + k), ks, ks, f(CX - a + k), y0])


static func shield(d: float) -> String:
	var w := 43.0 - d
	var t := 5.0 + d
	var m := CY - 4.0
	var b := 96.0 - d * 1.45
	var k := w / 43.0
	return ("M%s,%sQ%s,%s %s,%sL%s,%sC%s,%s %s,%s %s,%sC%s,%s %s,%s %s,%sZ" % [
		f(CX - w), f(t), f(CX), f(t + 7 * k), f(CX + w), f(t), f(CX + w), f(m),
		f(CX + w), f(m + (b - m) * 0.55), f(CX + w * 0.42), f(b - (b - m) * 0.14), f(CX), f(b),
		f(CX - w * 0.42), f(b - (b - m) * 0.14), f(CX - w), f(m + (b - m) * 0.55), f(CX - w), f(m)])


static func scallop(R: float) -> String:
	var N := 22
	var Mn := 220
	var s := ""
	for i in Mn:
		var a := float(i) / Mn * TAU
		var r := R - 2.8 + 3.2 * pow(absf(cos(a * N / 2.0)), 0.45)
		s += ("L" if i else "M") + f(CX + r * cos(a)) + "," + f(CY + r * sin(a))
	return s + "Z"


static func _oct() -> Array:
	var a := 64.0
	var b := 44.0
	var c := 17.0
	return [Vector2(CX - a + c, CY - b), Vector2(CX + a - c, CY - b), Vector2(CX + a, CY - b + c), Vector2(CX + a, CY + b - c),
		Vector2(CX + a - c, CY + b), Vector2(CX - a + c, CY + b), Vector2(CX - a, CY + b - c), Vector2(CX - a, CY - b + c)]


static func _hex() -> Array:
	var a := 66.0
	var b := 43.0
	var p := 21.0
	return [Vector2(CX - a + p, CY - b), Vector2(CX + a - p, CY - b), Vector2(CX + a, CY), Vector2(CX + a - p, CY + b),
		Vector2(CX - a + p, CY + b), Vector2(CX - a, CY)]


static func outline(shape: String, d: float) -> String:
	match shape:
		"circle":
			return circ(45 - d)
		"oval":
			return ell(65 - d, 45 - d)
		"octagon":
			return pts2d(inset(_oct(), d))
		"scalloped":
			return scallop(45) if d < 0.5 else circ(42 - d)
		"shield":
			return shield(d)
		"rect":
			return rrect(64 - d, 43 - d, maxf(1.5, 9 - d * 0.7))
		"hexagon":
			return pts2d(inset(_hex(), d))
		_:
			return notch(63 - d, 43 - d, 11 + d)


# ---- motifs (24 × 24 box centred on 0,0) -------------------------------------------------------------------------

static func star_pts(n: int, r1: float, r2: float, rot := -PI / 2) -> Array:
	var p := []
	for i in n * 2:
		var a := rot + i * PI / n
		var r := r2 if i % 2 else r1
		p.append(Vector2(r * cos(a), r * sin(a)))
	return p


static func pts_path(p: Array) -> String:
	var s := "M"
	for i in p.size():
		s += ("L" if i else "") + f(p[i].x) + "," + f(p[i].y)
	return s + "Z"


static func crescent() -> String:
	var Ar := 11.0
	var B := Vector3(5, -3.4, 9.2)
	var out := []
	var inn := []
	for i in 96:
		var a := float(i) / 96.0 * TAU
		var x := Ar * cos(a)
		var y := Ar * sin(a)
		if Vector2(x - B.x, y - B.y).length() > B.z:
			out.append(Vector3(x, y, a))
		var bx := B.x + B.z * cos(a)
		var by := B.y + B.z * sin(a)
		if Vector2(bx, by).length() < Ar:
			inn.append(Vector3(bx, by, a))
	var gap := func(arr: Array) -> Array:
		var k := 0
		for i in range(1, arr.size()):
			if arr[i].z - arr[i - 1].z > 0.2:
				k = i
		return arr.slice(k) + arr.slice(0, k)
	var o: Array = gap.call(out)
	var n: Array = gap.call(inn)
	n.reverse()
	var pts := []
	for v in o + n:
		pts.append(Vector2(v.x, v.y))
	return pts_path(pts)


static func sun() -> String:
	var s := "M-4.6,0a4.6,4.6 0 1,0 9.2,0a4.6,4.6 0 1,0 -9.2,0Z"
	for i in 8:
		var a := i * PI / 4.0
		var b := 0.2
		s += pts_path([Vector2(6.4 * cos(a - b), 6.4 * sin(a - b)), Vector2(11.6 * cos(a), 11.6 * sin(a)), Vector2(6.4 * cos(a + b), 6.4 * sin(a + b))])
	return s


static func flower() -> String:
	var s := "M-2.4,0a2.4,2.4 0 1,0 4.8,0a2.4,2.4 0 1,0 -4.8,0Z"
	for i in 5:
		var a := -PI / 2 + i * TAU / 5.0
		var c := cos(a)
		var sn := sin(a)
		var deg := a * 180.0 / PI + 90.0
		var x := 7.6 * c
		var y := 7.6 * sn
		var ux := 4.0 * cos((deg - 90.0) * PI / 180.0)
		var uy := 4.0 * sin((deg - 90.0) * PI / 180.0)
		s += "M%s,%sA3,4 %s 1,0 %s,%sA3,4 %s 1,0 %s,%sZ" % [f(x - ux), f(y - uy), f(deg), f(x + ux), f(y + uy), f(deg), f(x - ux), f(y - uy)]
	return s


static func motif_d(id: String) -> String:
	match id:
		"star":
			return pts_path(star_pts(5, 11.5, 4.7))
		"crescent":
			return crescent()
		"sun":
			return sun()
		"flower":
			return flower()
	return MOTIF_PATHS.get(id, "")


static func motif(id: String, x: float, y: float, sz: float, ink: String, op := 1.0) -> String:
	var k := f(sz / 24.0)
	var o := " opacity='%s'" % f(op) if op < 1.0 else ""
	var tr := "translate(%s %s) scale(%s)" % [f(x), f(y), k]
	if id == "wave":
		return "<path transform='%s' d='%s' fill='none' stroke='%s' stroke-width='1.9' stroke-linecap='round'%s/>" % [tr, motif_d(id), ink, o]
	return "<path transform='%s' d='%s' stroke='none' fill='%s'%s%s/>" % [tr, motif_d(id), ink, " fill-rule='evenodd'" if ODD.has(id) else "", o]


static func small_star(x: float, y: float, s: float, ink: String) -> String:
	return "<path transform='translate(%s %s) scale(%s)' d='%s' stroke='none' fill='%s'/>" % [f(x), f(y), f(s / 24.0), motif_d("star"), ink]


static func dot(x: float, y: float, r: float, ink: String) -> String:
	return "<circle cx='%s' cy='%s' r='%s' stroke='none' fill='%s'/>" % [f(x), f(y), f(r), ink]


# ---- the stamp -----------------------------------------------------------------------------------------------------

## {tex, ink: Color, ink_hex, tilt (deg), shape, border, motif, layout, name_y (%), name_w (%), seed}
static func art(country: Dictionary, units_w := 112.0) -> Dictionary:
	var st: Dictionary = country.get("stamp", {}) if country.get("stamp") is Dictionary else {}
	var seed: int = int(st.seed) if (st.get("seed") is int or st.get("seed") is float) else hash_str(str(country.get("id", "stamp")))
	var px := snappedf(maxf(1.0, units_w / W * MvArt.k * 1.25), 0.25)
	var key := "%s|%d|%s|%s|%s|%s" % [country.get("id", ""), seed, st.get("ink", ""), st.get("shape", ""), st.get("motif", ""), px]
	if _cache.has(key):
		return _cache[key]
	var r := Rng.new(seed)
	var walk := func(arr: Array, k: float) -> String:
		return arr[int(floor(fmod(fmod(seed * k, 1.0) + 1.0, 1.0) * arr.size())) % arr.size()]
	var pick := func(arr: Array) -> String:
		return arr[int(floor(r.next() * arr.size())) % arr.size()]
	var shape_id: String = st.shape if SHAPES.has(st.get("shape", "")) else walk.call(SHAPE_IDS, 0.6180339887)
	var motif_id: String = st.motif if MOTIF_IDS.has(st.get("motif", "")) else walk.call(MOTIF_IDS, 0.3183098862)
	var ink_pick: String = walk.call(INKS, 0.4142135624)
	var border_id: String = pick.call(BORDER_IDS)
	var layout: String = pick.call(LAYOUTS)
	var ink: String = st.ink if (str(st.get("ink", "")).begins_with("#") and Color.html_is_valid(str(st.ink))) else ink_pick
	var sgn := -1.0 if r.next() < 0.5 else 1.0
	var tilt := snappedf(sgn * (2.5 + r.next() * 6.0), 0.01)
	var S: Dictionary = SHAPES[shape_id]
	var rims: Array = BORDERS[border_id]
	var body := ""
	for q in rims:
		body += "<path d='%s' fill='none' stroke='%s' stroke-width='%s'" % [outline(shape_id, q[0]), ink, f(q[1])]
		if q.size() > 2:
			body += " stroke-dasharray='%s'" % q[2]
		if q.size() > 3 and float(q[3]) != 0.0:
			body += " stroke-dashoffset='%s'" % f(q[3])
		if q.size() > 4:
			body += " stroke-linecap='%s'" % q[4]
		body += "/>"
	var in_d: float = float(rims[rims.size() - 1][0]) + 2.5
	var iw: float = S.hw - in_d
	var ih: float = S.hh - in_d
	var NY: float = float(S.get("nameY", 50)) / 100.0 * H
	var top_y := CY - ih * 0.66
	var bot_y := CY + ih * (0.5 if shape_id == "shield" else 0.66)
	var side_x: float = iw * float(S.get("side", 0.8))
	var rnd: bool = S.get("round", false)
	var orn := ""
	var clip := ""
	match layout:
		"crown":
			orn += motif(motif_id, CX, top_y, 13, ink)
			if not rnd:
				orn += small_star(CX - side_x, NY, 7, ink) + small_star(CX + side_x, NY, 7, ink)
			else:
				orn += dot(CX - 6, bot_y, 1.3, ink) + dot(CX, bot_y, 1.3, ink) + dot(CX + 6, bot_y, 1.3, ink)
		"emblem":
			orn += motif(motif_id, CX, NY, minf(ih * 1.55, 50), ink, 0.2)
			orn += small_star(CX, top_y, 7, ink) + small_star(CX, bot_y, 7, ink)
			if not rnd:
				orn += dot(CX - side_x, NY, 1.4, ink) + dot(CX + side_x, NY, 1.4, ink)
		"band":
			var y1 := NY - ih * 0.54
			var y2 := NY + ih * 0.54
			clip = "<clipPath id='c'><path d='%s'/></clipPath>" % outline(shape_id, in_d - 1)
			orn += "<g clip-path='url(#c)'><path d='M0,%sH%sM0,%sH%s' fill='none' stroke='%s' stroke-width='1.1'/><path d='M0,%sH%sM0,%sH%s' fill='none' stroke='%s' stroke-width='.5'/></g>" % [
				f(y1), f(W), f(y2), f(W), ink, f(y1 - 2.2), f(W), f(y2 + 2.2), f(W), ink]
			orn += motif(motif_id, CX, (y1 + (CY - ih)) / 2.0 + 0.5, 9.5, ink)
			var by := (y2 + (CY + ih)) / 2.0 - (2.0 if shape_id == "shield" else 0.0)
			orn += small_star(CX - 7, by, 4.6, ink) + small_star(CX, by, 5.6, ink) + small_star(CX + 7, by, 4.6, ink)
		_:
			var R := ih * 0.92
			for i in range(-2, 3):
				var a := -PI / 2 + i * 0.3
				orn += small_star(CX + R * cos(a) * (1.0 if rnd else 1.25), CY + R * sin(a) + 3, 6.4 if i == 0 else 4.8, ink)
			orn += motif(motif_id, CX, bot_y, 11, ink)
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'><defs>%s</defs><g>%s%s</g></svg>" % [W, H, W, H, clip, body, orn]
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, px) == OK:
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
	var name_w := roundi((2.0 * (iw - 3.0) if rnd else 2.0 * (iw * float(S.get("side", 0.8)) - 6.0)) / W * 100.0)
	var out := {"tex": tex, "ink": Color(ink), "ink_hex": ink, "tilt": tilt, "shape": shape_id, "border": border_id, "motif": motif_id,
		"layout": layout, "name_y": float(S.get("nameY", 50)), "name_w": float(name_w), "seed": seed, "svg": svg}
	_cache[key] = out
	return out


static func print_material(seed: int) -> ShaderMaterial:
	if _print == null:
		_print = Shader.new()
		_print.code = PRINT_SHADER
	var m := ShaderMaterial.new()
	m.shader = _print
	m.set_shader_parameter("seed", float(seed % 997))
	return m


## A stamp on the atlas page: inked, tilted and printed once visited (on), a dashed outline in pencil before.
class Stamp extends Control:
	signal picked
	var a: Dictionary
	var on := false
	var go := false
	var lab: Label
	var ink_node: Control
	var hover := false

	func _init(country: Dictionary, visited: bool, can_go: bool, name_text: String) -> void:
		on = visited
		go = can_go
		mouse_filter = Control.MOUSE_FILTER_PASS if go else Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if go else Control.CURSOR_ARROW
		a = Stamps.art(country)
		ink_node = Control.new()
		ink_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ink_node.draw.connect(_draw_art)
		add_child(ink_node)
		if on:
			ink_node.material = Stamps.print_material(int(a.seed))
		lab = U.label(self, name_text, "display", 11.0, T.a(a.ink, 0.95) if on else T.INK2, 600, 0.02, false, 1.15)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		U.wrap(lab, TextServer.AUTOWRAP_WORD_SMART)
		mouse_entered.connect(func(): hover = true; _lay())
		mouse_exited.connect(func(): hover = false; _lay())
		gui_input.connect(func(e):
			if go and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				picked.emit())
		resized.connect(_lay)

	func _lay() -> void:
		var s := size
		custom_minimum_size.y = s.x / 1.4    # aspect-ratio 1.4
		pivot_offset = s * 0.5
		rotation = deg_to_rad(float(a.tilt)) if on else 0.0
		scale = Vector2.ONE * (1.05 if (go and hover) else 1.0)
		ink_node.position = Vector2.ZERO
		ink_node.size = s
		var nw: float = s.x * float(a.name_w) / 100.0
		# text-wrap: balance — two lines of 3 + 2 rather than 4 + 1
		var f := lab.get_theme_font("font")
		var w1: float = f.get_string_size(lab.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lab.get_theme_font_size("font_size")).x
		var n := lab.text.length()
		if w1 > nw and n > 1:
			var lines := ceili(w1 / nw)
			nw = minf(nw, ceilf(float(n) / lines) * (w1 / n) + 0.5)
		var ls := Vector2(nw, 0)
		lab.size = Vector2(nw, 10)
		var lh := lab.get_line_count() * (lab.get_line_height() + lab.get_theme_constant("line_spacing"))
		ls.y = lh
		lab.size = ls
		lab.position = Vector2((s.x - nw) * 0.5, s.y * float(a.name_y) / 100.0 - lh * 0.5)
		ink_node.queue_redraw()

	func _draw_art() -> void:
		var s := ink_node.size
		if on:
			if a.tex:
				# background: center / contain — the 140 × 100 art in a 1.4 box fills it
				ink_node.draw_texture_rect(a.tex, Rect2(Vector2.ZERO, s), false, Color(1, 1, 1, 0.9))
			return
		# not yet: the place for it, dashed in pencil (inset 7% 5%, radius 10u; round shapes a circle inset 5% 18%; oval an ellipse)
		var col := T.a(K.PENCIL, 0.62)
		var pts := PackedVector2Array()
		var shape: String = a.shape
		if shape == "circle" or shape == "scalloped":
			var r := Rect2(s.x * 0.18, s.y * 0.05, s.x * 0.64, s.y * 0.9)
			pts = _ellipse(r)
		elif shape == "oval":
			pts = _ellipse(Rect2(s.x * 0.05, s.y * 0.07, s.x * 0.9, s.y * 0.86))
		else:
			pts = _rrect(Rect2(s.x * 0.05, s.y * 0.07, s.x * 0.9, s.y * 0.86), 10.0)
		Stamps.dash(ink_node, pts, col, 1.15, 4.6, 3.4)

	static func _ellipse(r: Rect2) -> PackedVector2Array:
		var p := PackedVector2Array()
		var c := r.get_center()
		for i in 73:
			var t := TAU * i / 72.0
			p.append(c + Vector2(cos(t) * r.size.x * 0.5, sin(t) * r.size.y * 0.5))
		return p

	static func _rrect(r: Rect2, rad: float) -> PackedVector2Array:
		var p := PackedVector2Array()
		var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad), Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
		for k in 4:
			for i in 7:
				var t := -PI / 2 + (k + i / 6.0) * PI / 2
				p.append(cs[k] + Vector2(cos(t), sin(t)) * rad)
		p.append(p[0])
		return p


## a dashed polyline: dash / gap lengths along the path (CSS `1u dashed`)
static func dash(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float, d: float, g: float) -> void:
	var on := true
	var left := d
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		var t := 0.0
		while t < seg:
			var step := minf(left, seg - t)
			if on:
				ci.draw_line(a.lerp(b, t / seg), a.lerp(b, (t + step) / seg), col, w, true)
			t += step
			left -= step
			if left <= 0.0001:
				on = not on
				left = d if on else g
