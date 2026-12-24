class_name CraftData
extends RefCounted
## The craft numbers (web src/data/craft.js), the prop catalog rows of the parts (web src/props/catalog.js) and the
## physics constants (web src/physics/consts.js). Read from data/gen when the converted data is present, else these
## defaults, which are the web 2.1.0 values.

const GRAVITY := 22.0          # web GRAVITY (props and people fall alike); Godot's default is 9.8, parts scale it
const MASS_SCALE := 100.0      # mass = density (water 1) × volume (m³) × MASS_SCALE
const MAX_SPEED := 70.0
const WATER := {"dragH": 1.7, "dragV": 4.2, "dragA": 3.2, "splashSpeed": 2.6}
const WIND := {"c": 5.0, "min": 1.2, "every": 3}
const ROLL := {"hold": 0.45, "roll": 0.3, "box": 0.06, "slow": 0.7}

const THREAD_D := {"RANGE": 20.0, "MAX_MASS": 600.0, "MAX_LIFT": 1800.0, "DIST_MIN": 2.4, "DIST_MAX": 13.0,
	"DIST_STEP": 0.7, "DIST_RATE": 4.0, "MANA": 1.5, "TURN": 0.006, "STEP": PI / 4.0, "WALK": 0.6}
const KNOT_D := {"MANA": 3.0, "REACH": 0.35, "MAX_PREVIEW": 4, "MAX_SHOWN": 96}
const CAPS_D := {"mobile": {"parts": 8, "bodies": 24}, "low": {"parts": 10, "bodies": 32},
	"med": {"parts": 16, "bodies": 48}, "high": {"parts": 24, "bodies": 64}}
const REWIND_D := {"RANGE": 34.0, "PICK": 2.5, "MANA": 16.0, "PER_M": 2.0, "DUR": 1.8, "CD": 1.2, "SCAN": 0.1,
	"SHARDS": 24, "KEEP": {"mobile": 8, "low": 10, "med": 16, "high": 24}}
const SAIL_D := {"K": 4.0, "MAX": 160.0, "GUST": 2.5, "GUST_RANGE": 16.0}
## web flora/life.js CHOP (her ordinary blows wear a trunk down)
const CHOP := {"sun": 0.36, "ice": 0.42, "earth": 0.75, "wind": 0.2, "fire": 0.12, "water": 0.05}
## web consts MATERIALS (density, friction, restitution, wind, linDamp, angDamp)
const MATERIALS_D := {
	"wood": {"density": 0.55, "friction": 0.62, "restitution": 0.12, "wind": 1.0, "linDamp": 0.05, "angDamp": 0.30},
	"stone": {"density": 2.6, "friction": 0.78, "restitution": 0.05, "wind": 0.5, "linDamp": 0.03, "angDamp": 0.25},
	"metal": {"density": 7.0, "friction": 0.42, "restitution": 0.10, "wind": 0.35, "linDamp": 0.03, "angDamp": 0.20},
	"ice": {"density": 0.9, "friction": 0.04, "restitution": 0.05, "wind": 0.8, "linDamp": 0.03, "angDamp": 0.25},
	"paper": {"density": 0.2, "friction": 0.5, "restitution": 0.02, "wind": 1.7, "linDamp": 0.6, "angDamp": 1.2},
	"cloth": {"density": 0.3, "friction": 0.85, "restitution": 0.0, "wind": 1.6, "linDamp": 0.7, "angDamp": 1.5},
	"flesh": {"density": 1.02, "friction": 0.6, "restitution": 0.08, "wind": 0.9, "linDamp": 0.08, "angDamp": 0.6},
}

static var THREAD: Dictionary = {}
static var KNOT: Dictionary = {}
static var CAPS: Dictionary = {}
static var REWIND: Dictionary = {}
static var SAIL: Dictionary = {}
static var PARTS: Dictionary = {}
static var LEARN: Array = []
static var SITES: Array = []
static var BEATS: Array = []
static var CATALOG: Dictionary = {}
static var MATERIALS: Dictionary = {}
static var _loaded := false


static func load_all(g: Node) -> void:
	if _loaded:
		return
	_loaded = true
	var d = g.data("craft", {}) if g else {}
	if not (d is Dictionary):
		d = {}
	THREAD = _merge(THREAD_D, d.get("THREAD", {}))
	KNOT = _merge(KNOT_D, d.get("KNOT", {}))
	CAPS = _merge(CAPS_D, d.get("CAPS", {}))
	REWIND = _merge(REWIND_D, d.get("REWIND", {}))
	SAIL = _merge(SAIL_D, d.get("SAIL", {}))
	# copies: byways bring parts of their own (timber.gd), and the converted tables stay as they are
	PARTS = d.get("PARTS", {}).duplicate() if d.get("PARTS") is Dictionary else {}
	if PARTS.is_empty():
		for k in ["log", "log_short", "plank", "planks", "ladder", "crate", "crate_small", "crate_large", "barrel",
				"barrel_large", "iron_box", "iron_ball", "bench", "stool", "table_low", "boulder_s", "boulder_m"]:
			PARTS[k] = {}
		PARTS["sail"] = {"sail": 2.6}
		for k in ["ice_block", "snowball", "pot", "vase", "jar", "pumpkin"]:
			PARTS[k] = {"tie": false}
	LEARN = d.get("LEARN", []) if d.get("LEARN") is Array else []
	SITES = d.get("SITES", []) if d.get("SITES") is Array else []
	BEATS = d.get("BEATS", []) if d.get("BEATS") is Array else []
	var c = g.data("props.catalog", {}) if g else {}
	CATALOG = c.get("CATALOG", {}).duplicate() if c is Dictionary and c.get("CATALOG") is Dictionary else {}
	var pc = g.data("physics.consts", {}) if g else {}
	MATERIALS = _merge(MATERIALS_D, pc.get("MATERIALS", {}) if pc is Dictionary else {})


static func _merge(a: Dictionary, b) -> Dictionary:
	var o := a.duplicate(true)
	if b is Dictionary:
		for k in b:
			o[k] = b[k]
	return o


## The catalog row of a prop type (web CATALOG), or a small default.
static func row(type: String) -> Dictionary:
	var r = CATALOG.get(type)
	if r is Dictionary:
		return r
	return {"shape": "box", "phys": "wood", "hp": 30, "fragile": 12}


static func material(name: String) -> Dictionary:
	return MATERIALS.get(name, MATERIALS.get("wood", MATERIALS_D.wood))


static func caps(q: Dictionary) -> Dictionary:
	return CAPS.get(str(q.get("name", "med")), CAPS.get("med", CAPS_D.med))


## Colour from a web hex int (0xRRGGBB) or "#rrggbb".
static func col(v, fallback := Color(0.55, 0.4, 0.28)) -> Color:
	if v is float or v is int:
		var i := int(v)
		return Color8((i >> 16) & 255, (i >> 8) & 255, i & 255)
	if v is String and v != "":
		return Color.html(v)
	return fallback
