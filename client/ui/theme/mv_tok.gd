extends RefCounted
## The sketchbook's paintbox (docs/systems/ui.md "Sketchbook"): paper, sepia ink, indigo wash, ochre and crimson, the element
## colours and the shared timing. The names are the web's (`src/ui/style.js`), the colours are not. Lengths everywhere in ui/ are web design units (u): one unit is
## one canvas pixel at the 1280×720 reference; the window stretches the canvas (1.5 at 1080p, 2 at 1440p, 3 at 4K).

const REF := Vector2i(1280, 720)

# ---- palette ----
## indigo, from the shadow of a wash to its light
const NIGHT0 := Color("#19213c")
const NIGHT := Color("#242f52")
const NIGHT2 := Color("#33446f")
const NIGHT3 := Color("#4c6294")
## a thin indigo wash over the picture
const GLASS := Color(36 / 255.0, 48 / 255.0, 84 / 255.0, 0.74)
const GLASS2 := Color(40 / 255.0, 53 / 255.0, 92 / 255.0, 0.9)
## pen lines in pale ochre on indigo
const HAIR := Color(246 / 255.0, 230 / 255.0, 194 / 255.0, 0.42)
const HAIR2 := Color(246 / 255.0, 230 / 255.0, 194 / 255.0, 0.68)
const PARCH := Color("#f9efda")
const PARCH2 := Color("#eedfc0")
const PARCH3 := Color("#d9c39a")
## sepia ink: full, thinned, much thinned
const INK := Color("#33231b")
const INK2 := Color("#64493a")
const INK3 := Color("#94785f")
## ochre: a wash, pale (on indigo), and as a dark ink (on paper)
const BRASS := Color("#c08d42")
const BRASS2 := Color("#f0dba8")
const BRASS3 := Color("#8c5a26")
const STAR := Color("#fff8ea")
const MOON := Color("#d3deff")
## crimson ink: seals, routes, the pen that marks what matters
const WINE := Color("#98262f")
const WINE2 := Color("#c0474a")
const LIFE := Color("#dc5046")
const LIFE2 := Color("#a32d2f")
const MANA := Color("#5e98de")
const MANA2 := Color("#3a63b4")
## the soft dark halo every HUD text over the 3D picture wears
const HALO := Color(24 / 255.0, 16 / 255.0, 26 / 255.0, 0.85)

# ---- elements (icons.js) ----
const ELEMENTS: Array[String] = ["fire", "water", "ice", "wind", "thunder", "earth", "sun", "moon"]
const EL_COLOR := {
	"fire": Color("#ff7b47"), "water": Color("#5cb9ff"), "ice": Color("#b9eeff"), "wind": Color("#8ee6ab"),
	"thunder": Color("#cba6ff"), "earth": Color("#e0aa62"), "sun": Color("#ffd77c"), "moon": Color("#bcc9ff"),
}
## the same elements as a wash on paper: deep enough to read there
const EL_WASH := {
	"fire": Color("#d9532c"), "water": Color("#3178bd"), "ice": Color("#3f9db4"), "wind": Color("#3f9467"),
	"thunder": Color("#7f57b8"), "earth": Color("#a8702b"), "sun": Color("#d1932a"), "moon": Color("#6677b4"),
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
