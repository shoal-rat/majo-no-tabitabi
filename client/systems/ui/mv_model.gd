extends RefCounted
## Safe readers of live game state for the screens (web `src/ui/model.js`). Every other system may be absent or half
## built: nothing here throws, and the shared objects are reused (no per-frame allocation).
## Sources, in order: `sample` (the gallery / tests), then `G.sys("player")`, `G.sys("spells")`, `G.sys("save")` state,
## then defaults. Property names are read in snake_case or the web's camelCase.

const T = preload("res://ui/theme/mv_tok.gd")

var g: Node
## gallery / test data: {vitals: {...}, spells: [...], selected, gauge, charge, inventory: {...}, abilities: {...},
## stamina: {...}, veil, journal: [...], items: [...], outfits: [...], ...}
var sample: Dictionary = {}

var V := {"has": false, "hp": 100.0, "max_hp": 100.0, "mana": 100.0, "max_mana": 100.0, "on_broom": false, "gliding": false,
	"dead": false, "burning": false, "wet": false, "frozen": false, "shocked": false}
var slots: Array = []


func _init(game: Node = null) -> void:
	g = game
	for i in T.ELEMENTS.size():
		var id: String = T.ELEMENTS[i]
		slots.append({"id": id, "index": i, "element": id, "color": T.EL_COLOR[id], "name": "", "level": 0, "cost": 0.0,
			"cost_big": 0.0, "cd": 0.0, "cd_big": 0.0, "desc": "", "small": "", "big": ""})


func sys(name: String):
	return g.sys(name) if g and g.has_method("sys") else null


static func prop(o, names: Array, d = null):
	if o == null:
		return d
	for n in names:
		if o is Dictionary:
			if o.has(n):
				return o[n]
		elif o is Object and n in o:
			return o.get(n)
	return d


static func num(v, d: float) -> float:
	return float(v) if (v is float or v is int) else d


## The save state (web G.state): the save system's `state` dictionary, or {}.
func state() -> Dictionary:
	if sample.has("state"):
		return sample.state
	var s = sys("save")
	var st = prop(s, ["state"], {})
	return st if st is Dictionary else {}


func vitals() -> Dictionary:
	V["wind_landing"] = false
	V["broom_locked"] = false
	if sample.has("vitals"):
		for k in sample.vitals:
			V[k] = sample.vitals[k]
		V.has = true
		return V
	var p = sys("player")
	var hp = prop(p, ["hp"])
	if hp != null:
		V.has = true
		V.max_hp = maxf(1.0, num(prop(p, ["max_hp", "maxHp"]), 100.0))
		V.hp = maxf(0.0, num(hp, V.max_hp))
		V.max_mana = maxf(1.0, num(prop(p, ["max_mana", "maxMana"]), 100.0))
		V.mana = maxf(0.0, num(prop(p, ["mana"]), V.max_mana))
		var st = prop(p, ["state"], "")
		V.on_broom = bool(prop(p, ["on_broom", "onBroom"], false)) or st == "broom"
		V.gliding = bool(prop(p, ["gliding"], false)) or st == "glide"
		V.wind_landing = V.gliding and bool(p.get("wind_landing"))
		var bells = sys("windbells")
		V.broom_locked = bells != null and bells.locked_at(p.pos) >= 0
		V.dead = bool(prop(p, ["dead"], false))
		var status = prop(p, ["status"], {})
		for k in T.STATUS:
			V[k] = (status is Dictionary and bool(status.get(k, false))) or (status is Array and status.has(k)) or (status is String and status == k)
	else:
		V.has = false
		var up: Dictionary = state().get("upgrades", {})
		V.max_hp = 100.0 + 20.0 * int(up.get("hp", 0))
		V.max_mana = 100.0 + 20.0 * int(up.get("mana", 0))
		var pl: Dictionary = state().get("player", {})
		V.hp = minf(V.max_hp, num(pl.get("hp"), V.max_hp))
		V.mana = minf(V.max_mana, num(pl.get("mana"), V.max_mana))
		V.on_broom = false
		V.gliding = false
		V.dead = false
		for k in T.STATUS:
			V[k] = false
	return V


## The eight element slots in wheel order (web spellSlots), merged from the spells system list and the save.
func spell_slots() -> Array:
	var list = sample.get("spells") if sample.has("spells") else prop(sys("spells"), ["list"], [])
	var st: Dictionary = state().get("spells", {})
	for s in slots:
		var e = null
		if list is Array:
			for x in list:
				if x is Dictionary and x.get("id") == s.id:
					e = x
					break
		s.level = int(e.get("level", 0)) if e else int(st.get(s.id, 0))
		s.name = str(e.get("name", "")) if e and e.get("name", "") != "" else _t("core.element." + s.id)
		s.desc = str(e.get("desc", "")) if e else ""
		s.small = str(e.get("small", "")) if e else ""
		s.big = str(e.get("big", "")) if e else ""
		var c = e.get("cost", 0) if e else 0
		if c is Dictionary:
			s.cost = num(c.get("small"), 0.0)
			s.cost_big = num(c.get("big"), 0.0)
		else:
			s.cost = num(c, 0.0)
			s.cost_big = num(e.get("cost_big", e.get("costBig", 0)) if e else 0, 0.0)
		var d = e.get("cd", 0) if e else 0
		if d is Dictionary:
			s.cd = num(d.get("small"), 0.0)
			s.cd_big = num(d.get("big"), 0.0)
		else:
			s.cd = num(d, 0.0)
			s.cd_big = 0.0
	return slots


func selected_id() -> String:
	if sample.has("selected"):
		return str(sample.selected)
	var s = prop(sys("spells"), ["selected"])
	if s is Dictionary:
		s = s.get("id")
	if s == null or str(s) == "":
		s = state().get("selectedSpell", "")
	return str(s) if s != null else ""


func cooldown_left(slot: Dictionary) -> float:
	if sample.has("cooldown"):
		return clampf(float(sample.cooldown), 0, 1)
	var sp = sys("spells")
	if sp == null or not sp.has_method("cooldown"):
		return 0.0
	var f := 0.0
	if slot.cd >= 1.0:
		f = maxf(f, num(sp.cooldown(slot.id, "small"), 0.0) / slot.cd)
	if slot.cd_big >= 1.0:
		f = maxf(f, num(sp.cooldown(slot.id, "big"), 0.0) / slot.cd_big)
	return clampf(f, 0.0, 1.0)


func gauge() -> float:
	if sample.has("gauge"):
		return clampf(float(sample.gauge), 0, 1)
	return clampf(num(prop(sys("spells"), ["gauge"]), num(state().get("gauge"), 0.0)), 0.0, 1.0)


func charge() -> float:
	if sample.has("charge"):
		return clampf(float(sample.charge), 0, 1)
	return clampf(num(prop(sys("spells"), ["charge"]), 0.0), 0.0, 1.0)


func inv(id: String) -> int:
	if sample.has("inventory"):
		return int(sample.inventory.get(id, 0))
	return int(state().get("inventory", {}).get(id, 0))


## The food the eat key would take next, {id, n, icon} (the collect system keeps it fresh; n 0 = none left).
var _no_food := {"id": "", "n": 0, "icon": "dango"}

func food() -> Dictionary:
	if sample.has("food"):
		return sample.food
	if sample.has("inventory"):
		_no_food.n = inv("dango")
		return _no_food
	var c = sys("collect")
	return c.food if c and "food" in c else _no_food


## The paper birds for their chip at the dial: {known, out (0..1 of their stay left), wait (0..1 of the pause left)}.
var _birds := {"known": false, "out": 0.0, "wait": 0.0}

func birds() -> Dictionary:
	if sample.has("birds"):
		return sample.birds
	var s = sys("spells")
	_birds.known = s != null and ability("shikigami")
	if _birds.known:
		var c = s.arts.cranes
		_birds.out = clampf(1.0 - float(c.t) / float(c.life), 0.0, 1.0) if c != null else 0.0
		_birds.wait = clampf(s.cooldown("shikigami") / float(s.Book.BOOK.shikigami.small.cd), 0.0, 1.0)
	return _birds


## The key of `hold` also has an art on a tap ("thread" or "rewind"), so this one is written "hold Z".
func by_holding(hold: String) -> bool:
	if sample.has("abilities"):
		return true
	var c = sys("craft")
	return c != null and c.knows("thread" if hold == "summon" else "rewind")


func ability(id: String) -> bool:
	if sample.has("abilities"):
		return bool(sample.abilities.get(id, false))
	return bool(state().get("abilities", {}).get(id, false))


## How far the eclipse has the sun, 0..1 (the crest's moon slides over its sun); the weather or sample.
func veil() -> float:
	if sample.has("veil"):
		return float(sample.veil)
	return clampf(num(prop(prop(sys("weather"), ["state"]), ["eclipse"]), 0.0), 0.0, 1.0)


## {frac 0..1, show, tired, broom} of the stamina ring (web stamina.js); player system or sample.
func stamina() -> Dictionary:
	if sample.has("stamina"):
		return sample.stamina
	var p = sys("player")
	var st = prop(p, ["stamina"])
	if st == null:
		return {"frac": 1.0, "show": false}
	if st is Dictionary:
		return st
	var mx := num(prop(p, ["max_stamina", "maxStamina"]), 100.0)
	return {"frac": clampf(num(st, mx) / maxf(1.0, mx), 0.0, 1.0), "show": num(st, mx) < mx - 0.5}


func in_combat() -> bool:
	if sample.has("in_combat"):
		return bool(sample.in_combat)
	return bool(prop(sys("combat"), ["in_combat", "inCombat"], false))


func _t(key: String) -> String:
	return g.t(key) if g and g.has_method("t") else key
