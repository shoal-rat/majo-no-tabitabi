extends Node
## layer — the client's own story (data/story/*.json, text in data/locales_client.json): chapters after the web's three,
## steps inserted between the web's steps, places (anchors), people, weather cues and journal notes. The expansion is
## written here, so it never needs the web repo. docs/systems/story.md "Client story layer".
##
## Data (all optional; G.data("story/<name>") reads res://data/story/<name>.json):
##   chapters.json  {chapters: [{n, quest}], …}        the chapter order; the last one ends in the credits and free travel
##   quests.json    {<quest id>: {main, chapter, prev, next?, autostart?, steps: [step]}}   whole client chapters (or side
##                  quests; autostart: begins with the journey, tracked)
##   steps.json     {inserts: [{quest, after | before, requires?, steps: [step]}]}   client steps between web steps
##   places.json    {<anchor id>: {x, z, y?, face?}}     anchors the world bake does not have (no y: the terrain; roofs give y)
##   steps.json restage: [{quest, id, anchor, prompt, scene}]   reblock a plain interaction, retain its save slot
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
## Chapter modules: a chapter folder data/story/<dir>/ may have res://systems/story/client/<dir>_stage.gd, the
## chapter's own runtime (the shape of S.flowers / S.beats for web steps): `new(S)`; reset(step_id, restore) on the
## first tick after a start (restore = a load) and on every step change (restore false); tick(dt) every frame (the
## layer sets `driven = true` when the module has that var, so it stops ticking itself); optional targets(c) → [Vector3]
## (null / [] = the step's own), handles(step_id) → bool and `await play(step, ok)` (before the layer's own play).
##   requires     "param:<name>" (command line --<name>, or layer.force[name] in tests) | "flag:<name>"
## Objective text: story.quests.<quest>.steps.<id>; ids of client steps start with "c_" (never a web id).
##
##   var L = G.sys("story").layer
##   L.handles(step) · await L.play(step, ok) · L.anchor(id) · L.weather_cue(step_id) · L.chapter_index() · L.is_last(q)
##   L.next_quest(q) · L.notes() · L.journal_extra() · L.force (Dictionary) · static Layer.merge(defs, order, logic)
##   L.module(dir) → the chapter module Node | null · L.modules {dir: module}

const CLIENT_DIR := "res://systems/story/client/"
const STAGE := "_stage.gd"   # a chapter module: CLIENT_DIR + <dir> + STAGE
const Kit = preload("res://systems/story/kit/kit.gd")
const Kinds = preload("res://systems/story/kit/kinds.gd")

var S   # the story system
var kit: Kit   # the story kit (systems/story/kit/): nine more step kinds, props, ledger, board, companions, story time
## requires overrides for tests: {"story_sample": true}
static var force: Dictionary = {}
var _places: Dictionary = {}
## chapter modules (systems/story/client/<dir>_stage.gd), built once at the first start
var modules: Dictionary = {}
var _mods_built := false
var _mod_key = null          # the step id the modules were last reset for (null: reset on the next tick)
var _mod_restore := false    # that next reset is a load's
var _mod_ses := -1


func _init(story) -> void:
	S = story
	name = "layer"
	kit = Kit.new(story)
	add_child(kit)


## data/story/<n>.json, then every chapter folder's data/story/<dir>/<n>.json (dirs in name order: ep1, ep2, ep3 …)
## merged over it, so each chapter's writers own their own files. Lists under the same key are joined (steps.json
## `inserts`, notes.json `notes`); other keys (quest, anchor, person, step ids) are added, and an id two files both
## define is a mistake (warned; the later folder wins).
static var _merged: Dictionary = {}


static func _data(n: String):
	if _merged.has(n):
		return _merged[n]
	var out = G.data("story/" + n, {})
	out = out.duplicate(true) if out is Dictionary else {}
	for dir in chapter_dirs():
		var part = G.data("story/%s/%s" % [dir, n], null)
		if part is Dictionary:
			_join(out, part, "%s/%s" % [dir, n])
	_merged[n] = out
	return out


static func chapter_dirs() -> Array:
	if not DirAccess.dir_exists_absolute("res://data/story"):
		return []
	var dirs := Array(DirAccess.get_directories_at("res://data/story"))
	dirs.sort()
	return dirs


static func _join(into: Dictionary, part: Dictionary, where: String) -> void:
	for k in part:
		var v = part[k]
		if into.has(k) and into[k] is Array and v is Array:
			into[k].append_array(v)
			continue
		if into.has(k) and str(k) != "note":
			push_warning("[story] %s redefines %s" % [where, k])
		into[k] = v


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
	# Keep the original id, position in the quest, grants and callbacks.
	# Re-blocking a talk as an object must move both the marker and the
	# actual interaction, including old journeys loaded into that step.
	if ins is Dictionary:
		for row in ins.get("restage", []):
			if not (row is Dictionary) or not enabled(row):
				continue
			var qid := str(row.get("quest", ""))
			var id := str(row.get("id", ""))
			var steps: Array = defs.get(qid, {}).get("steps", [])
			var at := steps.find_custom(func(step): return step.get("id") == id)
			if at < 0 or steps[at].get("action") not in ["talk", "object"] or steps[at].get("layer", false):
				push_warning("[layer] no base interaction %s.%s" % [qid, id])
				continue
			if not row.has("anchor") or not row.has("prompt") or not row.has("scene"):
				push_warning("[layer] incomplete staging for %s.%s" % [qid, id])
				continue
			var step: Dictionary = steps[at]
			step.merge({"layer": true, "kind": "object", "action": "object", "anchor": row.anchor,
				"prompt": row.prompt, "scene": row.scene}, true)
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
			for a in c.step.get("points", []):
				if not (seen is Dictionary and seen.has(str(a))):
					left.append(s.anchor(str(a)))
			if left.size():
				return left
		return [s.target(c.step)]
	match kind:
		"reach":
			st["check"] = func(c):
				var s = G.sys("story")
				var P = G.sys("player")
				if s == null or P == null or s.busy:
					return false
				if c.step.get("broom", false) and not P.on_broom:
					return false
				return s.near(s.anchor(str(c.step.get("anchor", ""))), float(c.step.get("r", 12.0)), float(c.step.get("dy", INF)))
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
					if not c.vars.visited.has(str(a)) and s.near(s.anchor(str(a)), float(c.step.get("r", 8.0)), float(c.step.get("dy", INF))):
						c.vars.visited[str(a)] = 1
						var Q = G.sys("quests")
						if Q:
							Q.refresh()
				return c.vars.visited.size() >= pts.size()
		"flag":
			st["check"] = func(c):
				var sv = G.sys("save")
				var s = G.sys("story")
				return sv != null and sv.flag(str(c.step.get("flag", ""))) and s != null and not s.busy
	# the story kit: set / add / clue / card / season on any layer step, and its nine kinds
	Kinds.attach(qid, st)
	# a chapter module's places for the step come first (its targets(c); null = the step's own)
	var own_target = st.get("target")
	st["target"] = func(c):
		var s = G.sys("story")
		var t = s.layer.module_targets(c) if s and s.layer else null
		if t is Array:
			return t
		return own_target.call(c) if own_target is Callable and own_target.is_valid() else []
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

func start(loaded: bool) -> void:
	_places.clear()
	var p = _data("places")
	if p is Dictionary:
		for id in p:
			if p[id] is Dictionary:
				_places[id] = p[id]
	# client quests marked `autostart` (switched on by their `requires`) begin with the journey and take the tracker
	var Q = G.sys("quests")
	if Q:
		for id in Q.defs:
			var d: Dictionary = Q.defs[id]
			if d.get("layer", false) and d.get("autostart", false) and not Q.is_active(id) and not Q.is_done(id):
				Q.start(str(id), {"silent": true, "track": true})
	if kit:
		kit.start(loaded)
	_build_modules()
	_mod_key = null
	_mod_restore = loaded


func tick(dt: float) -> void:
	if kit:
		kit.tick(dt)
	if modules.is_empty():
		return
	var cid: String = S.current_id() if S else ""
	if _mod_key == null or cid != _mod_key or (S and S.session != _mod_ses):
		var restore := _mod_restore and _mod_key == null
		_mod_key = cid
		_mod_restore = false
		_mod_ses = S.session if S else -1
		for dir in modules:
			modules[dir].reset(cid, restore)
	for dir in modules:
		modules[dir].tick(dt)


# ---- chapter modules -------------------------------------------------------------------------------------------------

## Each chapter folder's module, once: CLIENT_DIR + <dir> + "_stage.gd" when it exists (none = nothing to do).
func _build_modules() -> void:
	if _mods_built:
		return
	_mods_built = true
	for dir in chapter_dirs():
		var path: String = CLIENT_DIR + str(dir) + STAGE
		if not ResourceLoader.exists(path):
			continue
		var scr = load(path)
		var m = scr.new(S) if scr is Script else null
		if m == null or not m.has_method("reset") or not m.has_method("tick"):
			push_warning("[layer] %s needs reset(step_id, restore) and tick(dt)" % path)
			continue
		if "driven" in m:
			m.driven = true
		if m is Node:
			(m as Node).name = str(dir) + "_stage"
			add_child(m)
			if not ("driven" in m):
				# no flag to read: its own _process stops (after ready, which turns it on), the layer's tick is its only one
				if m.is_node_ready():
					m.set_process(false)
				else:
					m.ready.connect(func(): m.set_process(false), CONNECT_ONE_SHOT)
		modules[str(dir)] = m


## The chapter module of data/story/<dir>/ (null when it has none).
func module(dir: String):
	_build_modules()
	return modules.get(dir)


## A running scene may temporarily change what the player is looking
## for. The step id, saved progress and completed journal rows stay put.
func module_objective(id: String) -> String:
	for m in modules.values():
		if m.has_method("live_objective"):
			var text: String = m.live_objective(id)
			if not text.is_empty():
				return text
	return ""


## A module's places for the step. An empty list deliberately removes the
## marker (for instance after taking the jar). Only null means no override.
func module_targets(c):
	for dir in modules:
		var m = modules[dir]
		if m.has_method("targets"):
			var t = m.targets(c)
			if t is Array:
				return t
	return null


## The module that plays this step itself (its handles(id)), else null.
func _module_for(step: Dictionary):
	var id := str(step.get("id", ""))
	for dir in modules:
		var m = modules[dir]
		if m.has_method("handles") and m.has_method("play") and m.handles(id):
			return m
	return null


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
		# no y: the terrain there (a room's floor or the street); roofs and terraces give their own y
		var w = G.sys("world")
		y = w.height_at(x, z) if w and w.has_method("height_at") else 0.0
	return Vector3(x, float(y), z)


func face(id: String) -> float:
	var r = _places.get(id)
	return float(r.get("face", 0.0)) if r is Dictionary else 0.0


func handles(step) -> bool:
	return step is Dictionary and step.get("layer", false)


## A client talk / object step: a chapter module that handles it, else its scene script, else its dialogue
## (story.dlg.client.<dlg | id>).
func play(step: Dictionary, ok: Callable) -> void:
	var m = _module_for(step)
	if m != null:
		await m.play(step, ok)
		return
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
	var opts := {"npc": str(step.get("npc", "")), "vars": kit.ledger.all() if kit else {}}
	var r = await S.dialogue.play(str(step.get("dlg", step.id)), opts)
	if kit and str(step.get("kind", "")) == "choose":
		kit.chose(step, r)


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


## Journal notes of the layer's flags (notes.json), in order; then her clue cards (kit K3).
func notes() -> Array:
	var out: Array = []
	var d = _data("notes")
	var sv = G.sys("save")
	if d is Dictionary and d.get("notes") is Array and sv != null:
		var q = G.sys("quests")
		for f in d.notes:
			# Recover a formerly unreadable leaf for existing travellers.
			if sv.flag(str(f)) or (f == "c_e1_page" and q and q.passed("apprentice", "c_e1_room")):
				out.append({"id": str(f), "title": G.t("story.notes.%s.title" % f), "text": G.t("story.notes.%s.text" % f)})
	if kit and kit.board:
		out.append_array(kit.board.notes())
	return out


## The journal's free-travel entry once every chapter is done (shaped like a quest's journal row).
func journal_extra() -> Array:
	var sv = G.sys("save")
	if sv == null or not sv.flag("story_free"):
		return []
	return [{"id": "free", "title": G.t("story.quests.free.title"), "desc": G.t("story.quests.free.desc"), "state": "active",
		"main": true, "objectives": [{"text": G.t("story.quests.free.steps.roam"), "done": false}]}]

