extends Node
## layer — the client's own story (data/story/*.json, text in data/locales_client.json): chapters after the web's three,
## steps inserted between the web's steps, places (anchors), people, weather cues and journal notes. The expansion is
## written here, so it never needs the web repo. docs/systems/story.md "Client story layer".
##
## Data (all optional; G.data("story/<name>") reads res://data/story/<name>.json):
##   chapters.json  {chapters: [{n, quest}], …}        the chapter order; the last one ends in the credits and free travel
##   quests.json    {<quest id>: {main, chapter, prev, next?, steps: [step]}}   whole client chapters (or side quests)
##   steps.json     {inserts: [{quest, after | before, requires?, steps: [step]}]}   client steps between web steps
##   places.json    {<anchor id>: {x, z, y?, face?}}     anchors the world bake does not have (y: ground when absent)
##   cast.json      {<person id>: {asset, tint?, hair?, set?, flyer?, homes: {"quest.step" | "quest" | "*": anchor}}}
##   cues.json      {<step id>: [cue name | {cover, rain, warmth, wind}, x, z, radius]}   the story's weather by step
##   notes.json     {notes: [flag]}                      journal notes (story.notes.<flag>.title / .text)
## A step: {id, kind, anchor?, npc?, prompt?, dlg?, scene?, r?, broom?, points?, flag?, hour?, travel?, grant?}
##   kind talk    press interact by `npc` at `anchor` → dialogue story.dlg.client.<dlg | id> (or `scene`)
##   kind object  press interact at `anchor` (prompt story.prompt.<prompt>) → the same
##   kind reach   be within `r` m (default 12) of `anchor`; `broom: true` = on the broom
##   kind visit   be within `r` m of each anchor in `points` (counted, one marker each)
##   kind flag    a save flag is set (by another system, a scene, a grant)
##   scene        "res://…gd" (or a name under res://systems/story/client/): `static func play(S, step, ok) -> void`
##   requires     "param:<name>" (command line --<name>, or layer.force[name] in tests) | "flag:<name>"
## Objective text: story.quests.<quest>.steps.<id>; ids of client steps start with "c_" (never a web id).
##
##   var L = G.sys("story").layer
##   L.handles(step) · await L.play(step, ok) · L.anchor(id) · L.weather_cue(step_id) · L.chapter_index() · L.is_last(q)
##   L.next_quest(q) · L.notes() · L.journal_extra() · L.force (Dictionary) · static Layer.merge(defs, order, logic)

const CLIENT_DIR := "res://systems/story/client/"

var S   # the story system
## requires overrides for tests: {"story_sample": true}
static var force: Dictionary = {}
var _places: Dictionary = {}


func _init(story) -> void:
	S = story
	name = "layer"


static func _data(n: String):
	return G.data("story/" + n, {})


static func enabled(row: Dictionary) -> bool:
	var r = row.get("requires")
	if not (r is String) or r == "":
		return true
	var kv := (r as String).split(":", true, 1)
	var k := kv[1] if kv.size() > 1 else kv[0]
	if force.has(k):
		return bool(force[k])
	if kv[0] == "param":
		return G.params.has(k)
	if kv[0] == "flag":
		var sv = G.sys("save")
		return sv != null and sv.flag(k)
	return false


## Merge the client layer into the quest defs (quests._build): whole client quests, then the inserted steps. A client
## step gets its logic from its kind (attach_step); a web step keeps questdefs.gd's.
static func merge(defs: Dictionary, order: Array, logic) -> void:
	var own = _data("quests")
	if own is Dictionary:
		for id in own:
			var q = own[id]
			if not (q is Dictionary) or defs.has(id) or not enabled(q):
				continue
			var d: Dictionary = q.duplicate(true)
			var steps: Array = []
			for sd in d.get("steps", []):
				if sd is Dictionary:
					steps.append(attach_step(str(id), sd.duplicate(true)))
			d["steps"] = steps
			d["layer"] = true
			defs[id] = d
			order.append(id)
	var ins = _data("steps")
	var rows: Array = ins.get("inserts", []) if ins is Dictionary else []
	for row in rows:
		if not (row is Dictionary) or not enabled(row):
			continue
		var qid := str(row.get("quest", ""))
		if not defs.has(qid):
			continue
		var steps: Array = defs[qid].steps
		var at := -1
		for k in steps.size():
			if row.has("after") and str(steps[k].id) == str(row.after):
				at = k + 1
			elif row.has("before") and str(steps[k].id) == str(row.before):
				at = k
		if at < 0:
			push_warning("[layer] %s: no step %s" % [qid, row.get("after", row.get("before", "?"))])
			continue
		var add: Array = []
		for sd in row.get("steps", []):
			if sd is Dictionary:
				add.append(attach_step(qid, sd.duplicate(true)))
		for k in add.size():
			steps.insert(at + k, add[k])
	# chapters: each listed quest leads to the next one (a web quest without `next` gets it here)
	var ch := chapter_list()
	for i in ch.size() - 1:
		var a: String = ch[i]
		var b: String = ch[i + 1]
		if defs.has(a) and defs.has(b) and str(defs[a].get("next", "")) == "":
			defs[a]["next"] = b
			if str(defs[b].get("prev", "")) == "":
				defs[b]["prev"] = a
	if logic:
		for id in defs:
			if defs[id].get("layer", false) and not defs[id].has("on_complete"):
				defs[id]["on_complete"] = func(c, skipped): _layer_done(str(id), skipped)


## The quest ids of the chapters in order (chapters.json; the web's three when it is absent).
static func chapter_list() -> Array:
	var d = _data("chapters")
	var out: Array = []
	if d is Dictionary and d.get("chapters") is Array:
		for c in d.chapters:
			if c is Dictionary and enabled(c) and str(c.get("quest", "")) != "":
				out.append(str(c.quest))
	return out if out.size() else ["apprentice", "mages", "flowers"]


## A client step's logic from its kind (the same fields questdefs.gd gives a web step).
static func attach_step(qid: String, st: Dictionary) -> Dictionary:
	st["layer"] = true
	var kind := str(st.get("kind", "object"))
	if kind == "talk" or kind == "object":
		st["action"] = kind
	st["target"] = func(c):
		var s = G.sys("story")
		if s == null:
			return []
		if kind == "visit":
			var left: Array = []
			var seen = c.vars.get("visited", {})
			for a in st.get("points", []):
				if not (seen is Dictionary and seen.has(str(a))):
					left.append(s.anchor(str(a)))
			if left.size():
				return left
		return [s.target(c.step)]
	match kind:
		"reach":
			st["check"] = func(_c):
				var s = G.sys("story")
				var P = G.sys("player")
				if s == null or P == null or s.busy:
					return false
				if st.get("broom", false) and not P.on_broom:
					return false
				return s.near(s.anchor(str(st.get("anchor", ""))), float(st.get("r", 12.0)))
		"visit":
			var pts: Array = st.get("points", [])
			st["progress"] = func(c): return [(c.vars.get("visited", {}) as Dictionary).size() if c.vars.get("visited") is Dictionary else 0, pts.size()]
			st["check"] = func(c):
				var s = G.sys("story")
				if s == null or s.busy:
					return false
				if not (c.vars.get("visited") is Dictionary):
					c.vars["visited"] = {}
				for a in pts:
					if not c.vars.visited.has(str(a)) and s.near(s.anchor(str(a)), float(st.get("r", 8.0))):
						c.vars.visited[str(a)] = 1
						var Q = G.sys("quests")
						if Q:
							Q.refresh()
				return c.vars.visited.size() >= pts.size()
		"flag":
			st["check"] = func(_c):
				var sv = G.sys("save")
				var s = G.sys("story")
				return sv != null and sv.flag(str(st.get("flag", ""))) and s != null and not s.busy
	return st


## A client quest is over: the next chapter starts (the quest's next); after the last chapter, the epilogue, the credits
## and free travel, as at the end of episode three.
static func _layer_done(qid: String, skipped: bool) -> void:
	var s = G.sys("story")
	if s == null:
		return
	if not is_last(qid):
		var ui = G.sys("ui")
		if ui and not skipped:
			ui.banner(G.t("story.quests.%s.title" % qid), G.t("story.ui.road"))
		return
	s.finish_journey(skipped)


static func is_last(qid: String) -> bool:
	var ch := chapter_list()
	return ch.size() > 0 and ch[ch.size() - 1] == qid


static func next_quest(qid: String) -> String:
	var ch := chapter_list()
	var i := ch.find(qid)
	return ch[i + 1] if i >= 0 and i + 1 < ch.size() else ""


# ---- runtime ---------------------------------------------------------------------------------------------------------

func start(_loaded: bool) -> void:
	_places.clear()
	var p = _data("places")
	if p is Dictionary:
		for id in p:
			if p[id] is Dictionary:
				_places[id] = p[id]


func tick(_dt: float) -> void:
	pass


## A place of the layer (places.json) → Vector3 (y = the ground there when the row has none), or Vector3.INF.
func anchor(id: String) -> Vector3:
	if _places.is_empty():
		start(false)
	var r = _places.get(id)
	if not (r is Dictionary):
		return Vector3.INF
	var x := float(r.get("x", 0.0))
	var z := float(r.get("z", 0.0))
	var y = r.get("y")
	if y == null:
		y = S.ground(x, z, 2000.0) if S else 0.0
	return Vector3(x, float(y), z)


func face(id: String) -> float:
	var r = _places.get(id)
	return float(r.get("face", 0.0)) if r is Dictionary else 0.0


func handles(step) -> bool:
	return step is Dictionary and step.get("layer", false)


## A client talk / object step: its scene script, else its dialogue (story.dlg.client.<dlg | id>).
func play(step: Dictionary, ok: Callable) -> void:
	var sc := str(step.get("scene", ""))
	if sc != "":
		var path := sc if sc.begins_with("res://") else CLIENT_DIR + sc + ".gd"
		if ResourceLoader.exists(path):
			var scr = load(path)
			await scr.play(S, step, ok)
			return
		push_warning("[layer] no scene " + path)
	var P = G.sys("player")
	if str(step.get("action", "")) == "object" and P:
		P.play_action("interact", {"face": S.target(step)})
	await S.dialogue.play(str(step.get("dlg", step.id)), {"npc": str(step.get("npc", ""))})


## The weather the story asks for at a step: [fields {cover, rain, warmth, wind}, x, z, radius] or [] (weather.gd).
func weather_cue(step_id: String) -> Array:
	var d = _data("cues")
	var c = d.get(step_id) if d is Dictionary else null
	if not (c is Array) or c.size() < 4:
		return []
	var f = c[0]
	if f is String:
		var named = G.data("world.journey-weather", {})
		f = named.get(f) if named is Dictionary else null
	if not (f is Dictionary):
		return []
	return [f, float(c[1]), float(c[2]), float(c[3])]


## 0-based chapter now: the first listed chapter not done; all done → the count (free travel).
func chapter_index() -> int:
	var Q = G.sys("quests")
	var ch := chapter_list()
	if Q == null:
		return 0
	for i in ch.size():
		if not Q.is_done(ch[i]):
			return i
	return ch.size()


## Journal notes of the layer's flags (notes.json), in order.
func notes() -> Array:
	var out: Array = []
	var d = _data("notes")
	var sv = G.sys("save")
	if not (d is Dictionary) or not (d.get("notes") is Array) or sv == null:
		return out
	for f in d.notes:
		if sv.flag(str(f)):
			out.append({"id": str(f), "title": G.t("story.notes.%s.title" % f), "text": G.t("story.notes.%s.text" % f)})
	return out


## The journal's free-travel entry once every chapter is done (shaped like a quest's journal row).
func journal_extra() -> Array:
	var sv = G.sys("save")
	if sv == null or not sv.flag("story_free"):
		return []
	return [{"id": "free", "title": G.t("story.quests.free.title"), "desc": G.t("story.quests.free.desc"), "state": "active",
		"main": true, "objectives": [{"text": G.t("story.quests.free.steps.roam"), "done": false}]}]

