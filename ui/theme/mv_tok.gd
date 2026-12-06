extends RefCounted
## Grimoire design tokens: the web `src/ui/style.js` BASE palette (docs/api/ui.md "Grimoire round"), the element
## colours (`icons.js EL_COLOR`) and the shared timing. Lengths everywhere in ui/ are web design units (u): one unit is
## one canvas pixel at the 1280×720 reference; the window stretches the canvas (1.5 at 1080p, 2 at 1440p, 3 at 4K).

const REF := Vector2i(1280, 720)

# ---- palette (style.js BASE) ----
const NIGHT0 := Color("#0a0f1e")
const NIGHT := Color("#121a2f")
const NIGHT2 := Color("#1c2744")
const NIGHT3 := Color("#2c3a5e")
const GLASS := Color(15 / 255.0, 21 / 255.0, 40 / 255.0, 0.62)
const GLASS2 := Color(20 / 255.0, 28 / 255.0, 52 / 255.0, 0.8)
const HAIR := Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.36)
const HAIR2 := Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.6)
const PARCH := Color("#f6efe0")
const PARCH2 := Color("#ebdfc6")
const PARCH3 := Color("#d8c6a1")
const INK := Color("#2a241e")
const INK2 := Color("#5d5144")
const INK3 := Color("#8e806f")
const BRASS := Color("#c9a45e")
const BRASS2 := Color("#ecd9a4")
const BRASS3 := Color("#94712f")
const STAR := Color("#fff7e8")
const MOON := Color("#cfdcff")
const WINE := Color("#8b3343")
const WINE2 := Color("#b6495b")
const LIFE := Color("#e8685c")
const LIFE2 := Color("#b23a39")
const MANA := Color("#78b2ff")
const MANA2 := Color("#4f74d8")
## the soft dark halo every HUD text over the 3D picture wears (style.js --halo)
const HALO := Color(6 / 255.0, 8 / 255.0, 18 / 255.0, 0.85)

# ---- elements (icons.js) ----
const ELEMENTS: Array[String] = ["fire", "water", "ice", "wind", "thunder", "earth", "sun", "moon"]
const EL_COLOR := {
	"fire": Color("#ff7b47"), "water": Color("#5cb9ff"), "ice": Color("#b9eeff"), "wind": Color("#8ee6ab"),
	"thunder": Color("#cba6ff"), "earth": Color("#e0aa62"), "sun": Color("#ffd77c"), "moon": Color("#bcc9ff"),
}
const STATUS: Array[String] = ["burning", "wet", "frozen", "shocked"]
const STATUS_ICON := {"burning": "fire", "wet": "water", "frozen": "ice", "shocked": "thunder"}

# ---- motion ----
## --ease: cubic-bezier(.2,.8,.2,1) approximated by an exponential ease-out for tweens
const EASE := Tween.EASE_OUT
const TRANS := Tween.TRANS_EXPO


static func a(c: Color, alpha: float) -> Color:
	return Color(c.r, c.g, c.b, alpha)


static func rgba(r: int, g: int, b: int, alpha: float = 1.0) -> Color:
	return Color(r / 255.0, g / 255.0, b / 255.0, alpha)


static func el_color(id: String, fallback := Color("#fff7e8")) -> Color:
	return EL_COLOR.get(id, fallback)
