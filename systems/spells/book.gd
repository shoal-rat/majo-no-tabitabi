extends RefCounted
## The book of 灵诀 (web src/spells/book.js): numbers only. Player words live under spells.book.<id>.* in the locales.
## small / big: {cost (mana), cd (s), per_sec (mana/s while sustained), anim (player clip), damage}.

const ELEMENT_ORDER := ["fire", "water", "ice", "wind", "thunder", "earth", "sun", "moon"]
const ARTS := ["charm", "guard", "shikigami", "kinkan"]
## damage rule of §3.4: about cost × 2.2; the charm deals 12
const DMG_K := 2.2

const COLORS := {
	"charm": Color("fff0c8"), "fire": Color("ff7a2a"), "water": Color("58c6ff"), "ice": Color("bfefff"),
	"wind": Color("b6f5d0"), "thunder": Color("b98cff"), "earth": Color("c49a6c"), "sun": Color("ffd27a"),
	"moon": Color("b9a8ff"), "guard": Color("ffe6a6"), "shikigami": Color("fff3d6"), "kinkan": Color("ffd060"),
}

const BOOK := {
	"charm": {"id": "charm", "element": "sun", "art": true, "small": {"cost": 0, "cd": 0.3, "damage": 12, "anim": "cast_throw"}},
	"fire": {"id": "fire", "element": "fire", "small": {"cost": 12, "cd": 0.42, "anim": "cast_throw"}, "big": {"cost": 30, "cd": 2.4, "anim": "cast_lob"}},
	"water": {"id": "water", "element": "water", "small": {"cost": 10, "cd": 0.38, "anim": "cast_throw"}, "big": {"cost": 28, "cd": 8, "anim": "cast_raise"}},
	"ice": {"id": "ice", "element": "ice", "small": {"cost": 12, "cd": 0.5, "anim": "cast_throw"}, "big": {"cost": 30, "cd": 3.2, "anim": "cast_raise"}},
	"wind": {"id": "wind", "element": "wind", "small": {"cost": 8, "cd": 0.45, "anim": "cast_throw"}, "big": {"cost": 26, "cd": 6, "anim": "cast_raise"}},
	"thunder": {"id": "thunder", "element": "thunder", "small": {"cost": 16, "cd": 0.7, "anim": "cast_raise"}, "big": {"cost": 36, "cd": 4.5, "anim": "cast_raise"}},
	"earth": {"id": "earth", "element": "earth", "small": {"cost": 14, "cd": 0.9, "anim": "cast_summon"}, "big": {"cost": 45, "cd": 8, "anim": "cast_raise"}},
	"sun": {"id": "sun", "element": "sun", "small": {"cost": 20, "cd": 2.5, "anim": "cast_summon"}, "big": {"cost": 6, "per_sec": 22, "cd": 1.2, "anim": "cast_channel"}},
	"moon": {"id": "moon", "element": "moon", "small": {"cost": 6, "per_sec": 4, "cd": 0.35, "anim": "cast_channel"}, "big": {"cost": 34, "cd": 8, "anim": "cast_raise"}},
	"guard": {"id": "guard", "element": "sun", "art": true, "small": {"cost": 0, "cd": 0.15, "anim": "guard"}},
	"shikigami": {"id": "shikigami", "element": "sun", "art": true, "small": {"cost": 35, "cd": 12, "anim": "cast_summon"}},
	"kinkan": {"id": "kinkan", "element": "sun", "art": true, "small": {"cost": 0, "cd": 2, "anim": "cast_raise"}},
}


## base damage of a form (passed to elements.apply as info.damage)
static func damage_of(id: String, form := "small") -> float:
	var d: Dictionary = BOOK.get(id, {})
	if d.is_empty():
		return 10.0
	var f: Dictionary = d.get(form, d.small)
	if f.has("damage"):
		return float(f.damage)
	return roundf(maxf(6.0, float(f.cost)) * DMG_K)


static func form_of(id: String, form := "small") -> Dictionary:
	var d: Dictionary = BOOK.get(id, {})
	if d.is_empty():
		return {}
	return d.get(form, d.small)


static func color(id: String) -> Color:
	return COLORS.get(id, Color.WHITE)
