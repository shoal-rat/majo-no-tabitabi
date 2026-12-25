extends RefCounted
## The locale's faces, under the web's role names (docs/api/ui.md "Type"):
##   display  `MV WenKai`  — headings, names, labels, buttons, numerals: the same hand as the body, pressed harder (`kai`).
##              Until the sketchbook round this was the serif; it stays under `print` for what is printed: a newspaper
##   body     `MV WenKai`  — dialogue, descriptions, objectives, hints (the diary voice)
##   title    `MV Brush`   — world signs, place cards on canvases (the interface itself no longer uses it)
##   sign     `MV Running` — signboards
## Desktop has no size limit, so the full TTFs from assets/web/fonts/zh-CN are used. Noto Serif SC exists there only as
## the web's WOFF2 subset; the client's own cut (tools/fonts/serif.py) has GB 2312 and every character of its text.
## Letter-spacing (CSS em) and weight are FontVariations, cached per (role, weight, spacing).

const DIR := "res://assets/web/fonts/zh-CN/"
## role -> candidate files (in DIR unless the path is whole), first that exists wins
const FILES := {
	"print": ["res://assets/fonts/NotoSerifSC-Client.woff2", "NotoSerifSC-UI.woff2"],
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
		var p: String = name if name.begins_with("res://") else DIR + name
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
	if role == "display":
		return kai(weight, sp)
	var key := "%s|%d|%d" % [role, weight, sp]
	if _var.has(key):
		return _var[key]
	var fv := FontVariation.new()
	fv.base_font = base(role)
	if role == "print":
		fv.variation_opentype = {WGHT: clampi(weight, 200, 900)}
	fv.spacing_glyph = sp
	# the roles fall back to one another: a character the serif lacks is drawn in the kai face
	var fb: Array[Font] = [kai(weight) if role == "print" else base("print")]
	fv.fallbacks = fb
	_var[key] = fv
	return fv


## Her hand, pressed harder: the kai face has one weight only and is thickened. sp: letter-spacing in px.
static func kai(weight: int, sp := 0) -> Font:
	var key := "kai|%d|%d" % [weight, sp]
	if not _var.has(key):
		var fv := FontVariation.new()
		fv.base_font = base("body")
		fv.variation_embolden = clampf((weight - 400) / 700.0, 0.0, 0.6)
		fv.spacing_glyph = sp
		var fb: Array[Font] = [base("print")]
		fv.fallbacks = fb
		_var[key] = fv
	return _var[key]


## Has the hand every character of it? (Latin, digits and marks it always has.)
static func whole(text: String) -> bool:
	var f := base("body")
	for i in text.length():
		var c := text.unicode_at(i)
		if c > 0x2e7f and not f.has_char(c):
			return false
	return true


static func display(weight: int = 600, spacing_em: float = 0.0, size: float = 15.0) -> Font:
	return face("display", weight, spacing_em, size)


static func body(spacing_em: float = 0.0, size: float = 15.0) -> Font:
	return face("body", 400, spacing_em, size)
