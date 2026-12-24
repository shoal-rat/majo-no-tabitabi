extends RefCounted
## The locale's faces, under the web's role names (docs/api/ui.md "Type"):
##   display  `MV Serif`   — headings, names, labels, buttons, every numeral (Noto Serif SC, variable 200–900)
##   body     `MV WenKai`  — dialogue, descriptions, objectives, hints (the diary voice)
##   title    `MV Brush`   — world signs, place cards on canvases (the interface itself no longer uses it)
##   sign     `MV Running` — signboards
## Desktop has no size limit, so the full TTFs from assets/web/fonts/zh-CN are used. Noto Serif SC exists there only
## as the web's WOFF2 subset (the locale's characters); a full face can be dropped in later (FILES below).
## Letter-spacing (CSS em) and weight are FontVariations, cached per (role, weight, spacing).

const DIR := "res://assets/web/fonts/zh-CN/"
## role -> candidate files, first that exists wins (put a full NotoSerifSC-*.otf first when it is added)
const FILES := {
	"display": ["NotoSerifSC-VF.ttf", "NotoSerifSC-Regular.otf", "NotoSerifSC-UI.woff2"],
	"body": ["LXGWWenKaiLite-Regular.ttf", "LXGWWenKaiLite-UI.woff2"],
	"title": ["MaShanZheng-Regular.ttf", "MaShanZheng-UI.woff2"],
	"sign": ["ZhiMangXing-Regular.ttf", "ZhiMangXing-UI.woff2"],
}
const WGHT := 2003265652   # OpenType tag 'wght'

static var _base: Dictionary = {}      # role -> FontFile
static var _var: Dictionary = {}       # key -> FontVariation
static var _fallback: Array[Font] = []


static func base(role: String) -> Font:
	if _base.has(role):
		return _base[role]
	var f: FontFile = null
	for name in FILES.get(role, FILES["body"]):
		var p: String = DIR + name
		# Exports contain a remap to .fontdata, not the original file bytes.
		if ResourceLoader.exists(p):
			f = ResourceLoader.load(p, "FontFile") as FontFile
			if f != null:
				break
		elif FileAccess.file_exists(p):
			f = FontFile.new()
			if f.load_dynamic_font(p) == OK:
				break
			f = null
	if f == null:
		f = ThemeDB.fallback_font as FontFile
	else:
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		f.hinting = TextServer.HINTING_LIGHT
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		f.generate_mipmaps = true
		f.allow_system_fallback = true
		f.oversampling = 0.0
	_base[role] = f
	return f


## A face with weight (100–900; only the variable serif honours it) and letter-spacing in em at `size`.
static func face(role: String, weight: int = 400, spacing_em: float = 0.0, size: float = 15.0) -> Font:
	var sp := int(round(spacing_em * size))
	var key := "%s|%d|%d" % [role, weight, sp]
	if _var.has(key):
		return _var[key]
	var fv := FontVariation.new()
	fv.base_font = base(role)
	if role == "display":
		fv.variation_opentype = {WGHT: clampi(weight, 200, 900)}
	fv.spacing_glyph = sp
	# every role falls back to the others: a character missing from the serif subset is drawn in the kai face, which has one
	# weight only and is thickened to that of its neighbours
	var fb: Array[Font] = []
	for r in ["display", "body"]:
		if r == role:
			continue
		if role == "display" and weight > 400:
			var thick := FontVariation.new()
			thick.base_font = base(r)
			thick.variation_embolden = minf((weight - 400) / 700.0, 0.6)
			fb.append(thick)
		else:
			fb.append(base(r))
	fv.fallbacks = fb
	_var[key] = fv
	return fv


## Has the serif subset every character of it? (Latin, digits and marks it always has.)
static func whole(text: String) -> bool:
	var f := base("display")
	for i in text.length():
		var c := text.unicode_at(i)
		if c > 0x2e7f and not f.has_char(c):
			return false
	return true


static func display(weight: int = 600, spacing_em: float = 0.0, size: float = 15.0) -> Font:
	return face("display", weight, spacing_em, size)


static func body(spacing_em: float = 0.0, size: float = 15.0) -> Font:
	return face("body", 400, spacing_em, size)
