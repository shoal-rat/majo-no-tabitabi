extends RefCounted
## Where her five extra arts come from, and the quiet moment in which each becomes hers. All of them are optional, each
## has one source in the world and one place that asks for it (tryouts/):
##
##   wings      the first return bell that wakes up             five feathers of light down the hill from that bell
##   shikigami  the 24th stray star                             five shy crumbs of stardust overhead
##   sun        the cape's lamp and the keep's fire, both lit   the pierced hour plates beside them
##   moon       the moon in the reed tarn on a clear night      two wells under a stone lid
##              (or the byway walking_stones)
##   kinkan     the third guardian page                         seven seals of ink around that page's stone
##
## A condition met in play waits in `due` until she stands still somewhere safe; then moments.gd plays the scene. A save
## that already meets it gets the art on load, silently. Data: data/arts_sources.json. Saved in state.arts:
## {<art>: {at, tried}, spots: {<spot>: true}}. Events: arts:learned {id, at}, arts:tried {id, spot}.
##
##   met(id) · progress(id) -> Vector2i(n, of) · hint(id) · knows(id) · tried(id) · due · busy
##   catch_moon() (tryouts/water_moon.gd) · finish(spot, from) (a try-out is done)

const ARTS := ["wings", "shikigami", "sun", "moon", "kinkan"]
const DUST := 30                 # stardust in every try-out
const BELLS := ["post", "snow", "pass", "south", "sea"]
const LEVEL := {"sun": 2, "moon": 2}
const CALM := 0.8                # s of standing about before a scene may begin

var S
var D: Dictionary = {}
var due: Array[Dictionary] = []      # {id, at}: earned, waiting for a quiet moment
var fresh := {}                      # learned in this session: the tip and the try-out speak up
var busy := false
var moments
var spots: Array = []                # tryouts/*.gd
var _calm_t := 0.0
var _told := {}
var _game := 0                       # counts start(): a scene cut short by a load belongs to the save before it


func _init(spells) -> void:
	S = spells
	var d = G.data("arts_sources", {})
	D = d if d is Dictionary else {}
	moments = preload("res://systems/spells/moments.gd").new(self)
	G.on("wind:awake", func(e): _earn("wings", str(e.get("id", "")) if e is Dictionary else ""))
	G.on("wilds:star", func(_e): _earn("shikigami", ""))
	G.on("wilds:solved", func(e): _earn("sun", str(e.get("id", "")) if e is Dictionary else ""))
	G.on("wilds:pageWon", func(e): _earn("kinkan", str(e.get("id", "")) if e is Dictionary else ""))
	G.on("byway:done", _on_byway)
	G.booted.connect(_ready_world, CONNECT_ONE_SHOT)


func _ready_world() -> void:
	if G.sys("world") == null:
		return
	const T := "res://systems/spells/tryouts/"
	for file in ["feathers", "crumbs", "seals", "water_moon"]:
		spots.append(load(T + file + ".gd").new(self))
	for row in D.get("dials", []):
		spots.append(load(T + "dial.gd").new(self, row))
	for row in D.get("wells", []):
		spots.append(load(T + "well.gd").new(self, row))
	var L = G.sys("wilds")
	if L:
		L.add_marker_source(_markers)
	var O = G.sys("onboarding")
	if O:
		for id in ARTS:
			O.add({"id": "art_" + id, "ctx": func(_st): return fresh.has(id) and not tried(id) and not busy,
				"check": func(_st): return tried(id), "max": 24.0, "key": "client.arts." + id + ".tip"})


# ---- what she has done ----------------------------------------------------------------------------------------------------

func _save() -> Dictionary:
	var sv = G.sys("save")
	return sv.state if sv and sv.get("state") is Dictionary else {}


func state() -> Dictionary:
	var st := _save()
	if not (st.get("arts") is Dictionary):
		st["arts"] = {}
	if not (st.arts.get("spots") is Dictionary):
		st.arts["spots"] = {}
	return st.arts


func _wilds(k: String) -> Dictionary:
	var w = _save().get("wilds", {})
	var v = w.get(k, {}) if w is Dictionary else {}
	if v is Array:                                 # the stars are kept as a list in some saves
		var out := {}
		for x in v:
			out[str(x)] = true
		return out
	return v if v is Dictionary else {}


## How far she has come towards an art.
func progress(id: String) -> Vector2i:
	match id:
		"wings":
			return Vector2i(0 if _bell() == "" else 1, 1)
		"shikigami":
			return Vector2i(_wilds("stars").size(), int(D.get("stars", 24)))
		"sun":
			var n := 0
			var pz := _wilds("puzzles")
			for k in D.get("beacons", []):
				if str(pz.get(k, "")) in ["solved", "open"]:
					n += 1
			return Vector2i(n, 2)
		"moon":
			return Vector2i(1 if state().get("caught", false) or _byway() else 0, 1)
		"kinkan":
			var n := 0
			var pg := _wilds("pages")
			for k in pg:
				if str(pg[k]) in ["won", "read"]:
					n += 1
			return Vector2i(n, int(D.get("pages", 3)))
	return Vector2i(0, 1)


func met(id: String) -> bool:
	var p := progress(id)
	return p.x >= p.y


## The first bell that is awake.
func _bell() -> String:
	var fl = _save().get("flags", {})
	if fl is Dictionary:
		for id in BELLS:
			if fl.get("wind_" + id + "_awake", false):
				return id
	return ""


func _byway() -> bool:
	var b = _save().get("byways", {})
	var l = b.get("list", {}) if b is Dictionary else {}
	var r = l.get(str(D.get("byway", "")), {}) if l is Dictionary else {}
	return r is Dictionary and str(r.get("s", "")) == "done"


func knows(id: String) -> bool:
	return S.state().abilities.get("wings", false) == true if id == "wings" else S.knows(id)


func tried(id: String) -> bool:
	var a = state().get(id)
	return a is Dictionary and a.get("tried", false)


## What the spells page says about an art she does not have: where to look.
func hint(id: String) -> String:
	return G.t("client.arts." + id + ".hint")


# ---- earning one ----------------------------------------------------------------------------------------------------------

func start(_loaded := false) -> void:
	_game += 1
	busy = false
	moments.finish()
	due.clear()
	fresh.clear()
	_told.clear()
	_calm_t = 0.0
	for s in spots:
		s.clear()
	for id in ARTS:
		if not knows(id) and met(id):
			_give(id)
			state()[id] = {"at": _place_of(id)}


func _place_of(id: String) -> String:
	match id:
		"wings":
			return _bell()
		"kinkan":
			var pg := _wilds("pages")
			for k in pg:
				if str(pg[k]) in ["won", "read"]:
					return str(k)
	return ""


func _on_byway(e) -> void:
	if e is Dictionary and str(e.get("id", "")) == str(D.get("byway", "")):
		_earn("moon", "stones")


func _earn(id: String, at: String) -> void:
	if knows(id) or not met(id):
		return
	for q in due:
		if q.id == id:
			return
	due.append({"id": id, "at": at if at != "" else _place_of(id)})
	_calm_t = 0.0


## Her hand has closed on the moon in the tarn.
func catch_moon() -> void:
	state()["caught"] = true
	_earn("moon", "tarn")
	_calm_t = CALM                   # she is standing there already


func _calm() -> bool:
	var P = G.sys("player")
	if P == null or G.mode != "play" or P.dead or not P.control or not P.grounded or P.speed > 6.2 or P.dodge_t > 0.0:
		return false
	var cb = G.sys("combat")
	var st = G.sys("story")
	var ui = G.sys("ui")
	var cr = G.sys("craft")
	var T = G.sys("trials")
	return not (cb and cb.in_combat) and not (st and (st.busy or st.dialogue.active)) and not (ui and (ui.talking or ui.is_open)) \
		and not (cr and cr.busy) and not (T and T.get("rings_running") == true) and S.arts.holding == null


func update(dt: float) -> void:
	var P = G.sys("player")
	if P == null or G.mode == "boot" or G.mode == "title":
		return
	moments.update(dt)
	for s in spots:
		s.step(dt, P)
	if due.is_empty() or busy or G.mode != "play":
		return
	if not met(due[0].id):           # another save has taken the place of the one that earned it
		due.pop_front()
		return
	if _calm():
		_calm_t += dt
		if _calm_t >= CALM:
			_learn(due.pop_front())
		return
	_calm_t = 0.0
	var id: String = due[0].id
	if not P.grounded and not _told.has(id):
		_told[id] = true
		_toast(G.t("client.arts." + id + ".due"))


func _learn(q: Dictionary) -> void:
	busy = true
	var id: String = q.id
	var game := _game
	await moments.play(id, q.at)
	if not _still(game):
		return
	_give(id)                            # also when the scene was skipped
	state()[id] = {"at": q.at}
	fresh[id] = true
	_store()
	var ui = G.sys("ui")
	if ui:
		var own := id in ["sun", "moon"]
		await ui.learn_spell({"id": id, "element": id if own else ("wind" if id == "wings" else ""), "icon": id,
			"name": G.t("spells.book." + id + ".name") if own else G.t("ui.spells.art." + id + ".name") if id != "wings" else G.t("client.arts.wings.name"),
			"desc": words(G.t("client.arts." + id + ".desc"))})
	if not _still(game):
		return
	moments.finish()
	busy = false
	_calm_t = 0.0                        # the next one, if there is one, takes a breath first
	var O = G.sys("onboarding")
	if O:
		O.s.gap_t = minf(O.s.gap_t, 1.2)
	G.emit("arts:learned", {"id": id, "at": q.at})


## The game this scene began in goes on: nobody has loaded another or gone back to the title. What was due then is in the
## save as a deed done, and hers on the next load.
func _still(game: int) -> bool:
	return game == _game and is_instance_valid(S) and S.is_inside_tree()


func _give(id: String) -> void:
	if id == "wings":
		S.state().abilities["wings"] = true
		G.emit("spell:learned", {"id": id, "level": 1})
	else:
		S.learn(id, int(LEVEL.get(id, 1)), true)
	var L = G.sys("wilds")
	if L:
		L.markers_dirty = true


## A text with its keys as they are bound now. The birds are called by holding a key that has another art on a tap;
## under a thumb the key of a shared pair is the button of that other art.
static func words(text: String) -> String:
	var ui = G.sys("ui")
	if ui and text.contains("{summon}") and ui.model.by_holding("summon"):
		text = text.replace("{summon}", G.t("client.arts.hold") + (" {summon}" if ui.touch == null else "{thread}"))
	if ui and ui.touch != null and ui.model.by_holding("ultimate"):
		text = text.replace("{ultimate}", "{rewind}")
	var st = G.sys("story")
	return st.fill(text) if st and st.has_method("fill") else text


func _toast(text: String, icon := "journal") -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(text, {"icon": icon, "dur": 4.5})


func _store() -> void:
	var sv = G.sys("save")
	if sv:
		sv.write(true)


# ---- the try-outs ------------------------------------------------------------------------------------------------------------

## A first try that wants still air (systems/winds): the feathers of the light wings.
func wants_calm(p: Vector3) -> bool:
	for s in spots:
		if s.key == "feathers":
			return s.about(p)
	return false


func spot_done(key: String) -> bool:
	return state().spots.get(key, false) == true


## A try-out has been answered: a small gift, once.
func finish(spot, from: Vector3) -> void:
	var st := state()
	if st.spots.get(spot.key, false):
		return
	st.spots[spot.key] = true
	if not (st.get(spot.art) is Dictionary):
		st[spot.art] = {"at": ""}
	st[spot.art]["tried"] = true
	var C = G.sys("collect")
	if C:
		C.grant_reward("stardust", from, DUST)
		if spot.gift != "":
			C.grant_reward(spot.gift, from, 1)
	_toast(G.t("client.arts." + spot.art + ".done"), spot.icon)
	S.sfx("crystal_chime", from)
	var L = G.sys("wilds")
	if L:
		L.markers_dirty = true
	_store()
	G.emit("arts:tried", {"id": spot.art, "spot": spot.key})


func _markers(out: Array) -> void:
	for s in spots:
		var at = s.marker()
		if at is Vector3:
			out.append({"x": at.x, "z": at.z, "icon": s.icon, "label": G.t("client.arts." + s.art + ".mark"), "kind": "collectible", "color": "#f2cf7a"})


func clear() -> void:
	moments.finish()
	for s in spots:
		s.clear()
