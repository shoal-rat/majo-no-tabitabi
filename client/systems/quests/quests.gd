extends Node
## quests — the quest engine (web src/story/quests.js). Quests are ordered steps; a step completes on a polled check
## (4× a second while playing), on an event (`on`), or from a talk / scripted beat that calls advance(). State lives in
## the save: state.quests[id] = {state: "active" | "done", step, sid, vars} (sid = the step's id: a save resumes at that id
## when steps are later inserted before it, restore_all()). A step's enter(c) runs again on load
## (c.restore = true), so a save made at any step rebuilds its world. docs/systems/story.md "Quests".
##
## The steps' data (id, npc, anchor, action, prompt, grant) is the web's own (data/gen/quests.json, makeQuests(S));
## their logic (check, progress, target, done, onComplete) is ported in systems/quests/questdefs.gd.
##
##   var Q = G.sys("quests")
##   Q.start(id, {silent, track}) · Q.advance(id, to = null) · Q.complete(id, {silent}) · Q.is_done(id) · Q.is_active(id)
##   Q.active() · Q.step_id(id) · Q.step_index(id) · Q.passed(id, step_id) · Q.at(id, step_id) · Q.tracked_id()
##   Q.tracker() → {title, objective, progress} | {} · Q.targets(id) → [Vector3] · Q.journal() · Q.refresh()
##   Q.restore_all() · Q.debug_skip_to(id, step) · Q.defs
## The tracker card and the pins are drawn here for everybody: a followed byway (systems/byways) comes first, then a wind
## bell's detour, the errand she is near (or follows), the main quest. tracked_id() speaks of quests only and does not
## change while a byway is followed.
## Events: "quest:started" {id}, "quest:updated" {id, step}, "quest:completed" {id}.

const Defs = preload("res://systems/quests/questdefs.gd")
const StoryLayer = preload("res://systems/story/layer.gd")

var defs: Dictionary = {}     # id -> {main, chapter, next, prev, steps: [step dict + logic Callables]}
var order: Array = []
var logic: Defs
var search := preload("res://systems/quests/search_help.gd").new()
var entered: Dictionary = {}  # quest id -> step index whose enter() ran this session
var markers_dirty := true
var _poll_t := 0.0
var _ui_t := 0.0
var _tracker_key = null
var _marker_key = null
var _subs: Dictionary = {}


func setup() -> void:
	logic = Defs.new()
	G.on("game:start", search.reset)
	G.on("player:respawn", search.reset)
	_build()
	_bind()


func _build() -> void:
	defs.clear()
	order.clear()
	var raw = G.data("quests", {})
	if not (raw is Dictionary):
		raw = {}
	for id in raw:
		var q: Dictionary = raw[id].duplicate(true)
		var steps: Array = []
		for sd in q.get("steps", []):
			var st: Dictionary = {}
			for k in sd:
				if not (sd[k] is Dictionary and sd[k].has("$fn")):
					st[k] = sd[k]
			logic.attach(id, st)
			steps.append(st)
		q["steps"] = steps
		q.erase("onComplete")
		logic.attach_quest(id, q)
		defs[id] = q
		order.append(id)
	# the client's own steps and chapters (data/story/, systems/story/layer.gd)
	StoryLayer.merge(defs, order, logic)


## Build the definitions again (a test switching a client layer step on / off) and put every saved quest back on its
## step id.
func rebuild() -> void:
	_build()
	remap_steps()
	entered.clear()
	refresh()


func _st(id: String):
	var s = G.sys("save")
	if s == null:
		return null
	var qs = s.state.get("quests")
	if not (qs is Dictionary):
		qs = {}
		s.state["quests"] = qs
	var v = qs.get(id)
	return v if v is Dictionary else null


func _quests() -> Dictionary:
	var s = G.sys("save")
	if s == null:
		return {}
	if not (s.state.get("quests") is Dictionary):
		s.state["quests"] = {}
	return s.state.quests


## The context a step's logic sees (web ctxOf).
func ctx_of(id: String, restore := false) -> Dictionary:
	var s = _st(id)
	var d: Dictionary = defs.get(id, {})
	var i: int = int(s.get("step", 0)) if s else 0
	if s and not (s.get("vars") is Dictionary):
		s["vars"] = {}
	var steps: Array = d.get("steps", [])
	return {"id": id, "q": d, "s": s, "step": steps[i] if i >= 0 and i < steps.size() else null, "index": i,
		"vars": s.vars if s else {}, "restore": restore}


func title(id: String) -> String:
	return G.t("story.quests.%s.title" % id)


## The objective text of a step, with its {key} placeholders filled (web fill()).
func objective(id: String, step) -> String:
	if not (step is Dictionary):
		return ""
	var story = G.sys("story")
	if id == "mages" and step.id == step_id(id):
		var bells = G.sys("windbells")
		if bells:
			var goal: String = bells.story_goal(step.id)
			if not goal.is_empty():
				return goal
	if story and id == "apprentice" and step.id == "storm" and step_id(id) == step.id and story.near(story.anchor("franTrial"),16.0):
		return story.fill(G.t("story.ep1.storm.guard"))
	if story and (story.busy or step.id in ["c_e1_room", "c_e1_trunk"]) and story.layer and step.get("layer", false) and step.id == step_id(id):
		var live: String = story.layer.module_objective(step.id)
		if not live.is_empty():
			return live
	var txt := G.t("story.quests.%s.steps.%s" % [id, step.id])
	return story.fill(txt) if story else txt


func _enter(id: String, restore: bool) -> void:
	var c := ctx_of(id, restore)
	if c.step == null or entered.get(id, -1) == c.index:
		return
	entered[id] = c.index
	var f = c.step.get("enter")
	if f is Callable:
		f.call(c)
	markers_dirty = true


func _exit(id: String) -> void:
	var c := ctx_of(id)
	if entered.get(id, -1) != c.index:
		return
	entered.erase(id)
	if c.step is Dictionary:
		var f = c.step.get("exit")
		if f is Callable:
			f.call(c)


func _autosave() -> void:
	var s = G.sys("save")
	if s and s.started and not s.disabled:
		s.write(true)


## ★ Start a quest (no-op when already started or done). track: a side quest taken from an offer gets the tracker.
func start(id: String, opts: Dictionary = {}) -> bool:
	var d = defs.get(id)
	if d == null or G.sys("save") == null or _st(id) != null:
		return false
	_quests()[id] = {"state": "active", "step": 0, "sid": _sid_at(d, 0), "vars": {}}
	var story = G.sys("story")
	if not d.get("main", false) and opts.get("track", false) and story:
		var ss = story.story_state()
		if not ss.get("tracked"):
			ss["tracked"] = id
	G.emit("quest:started", {"id": id})
	if not opts.get("silent", false):
		_toast(G.t("story.ui.questNew", {"title": title(id)}), "main" if d.get("main", false) else "side", 3.2)
	_enter(id, false)
	refresh()
	_autosave()
	return true


## ★ Advance one step (or to the step index / id `to`). Completes the quest after its last step.
func advance(id: String, to = null) -> bool:
	var s = _st(id)
	var d = defs.get(id)
	if s == null or s.get("state") != "active" or d == null:
		return false
	var from := int(s.step)
	_exit(id)
	var steps: Array = d.steps
	if from >= 0 and from < steps.size():
		var f = steps[from].get("done")
		if f is Callable:
			f.call(ctx_of(id))
	var nxt := from + 1
	if to is int or to is float:
		nxt = int(to)
	elif to is String:
		for k in steps.size():
			if steps[k].id == to:
				nxt = k
				break
	if nxt >= steps.size():
		return complete(id)
	s["step"] = nxt
	s["sid"] = _sid_at(d, nxt)
	G.emit("quest:updated", {"id": id, "step": nxt})
	_enter(id, false)
	refresh()
	_autosave()
	return true


## Mark done (runs on_complete, starts `next`).
func complete(id: String, opts: Dictionary = {}, skipped := false) -> bool:
	var d = defs.get(id)
	if d == null or G.sys("save") == null:
		return false
	var s = _st(id)
	if s and s.get("state") == "done":
		return false
	if s == null:
		s = {"state": "active", "step": 0, "vars": {}}
		_quests()[id] = s
	_exit(id)
	s["state"] = "done"
	s["step"] = d.steps.size()
	s.erase("sid")
	var story = G.sys("story")
	if story and story.story_state().get("tracked") == id:
		story.story_state()["tracked"] = null
	var f = d.get("on_complete")
	if f is Callable:
		f.call(ctx_of(id), skipped)
	G.emit("quest:completed", {"id": id})
	if not opts.get("silent", false):
		_toast(G.t("story.ui.questDone", {"title": title(id)}), "main" if d.get("main", false) else "side", 3.5)
	if d.get("next", "") != "":
		start(str(d.next), {"silent": opts.get("silent", false)})
	refresh()
	_autosave()
	return true


func is_done(id: String) -> bool:
	var s = _st(id)
	return s != null and s.get("state") == "done"


func is_active(id: String) -> bool:
	var s = _st(id)
	return s != null and s.get("state") == "active"


## ★ Active quest ids, main first.
func active() -> Array:
	var out: Array = []
	for id in order:
		if is_active(id) and defs[id].get("main", false):
			out.append(id)
	for id in order:
		if is_active(id) and not defs[id].get("main", false):
			out.append(id)
	return out


func step_id(id: String):
	var s = _st(id)
	if s == null or s.get("state") != "active":
		return null
	var steps: Array = defs.get(id, {}).get("steps", [])
	var i := int(s.step)
	return steps[i].id if i >= 0 and i < steps.size() else null


func step_index(id: String) -> int:
	var s = _st(id)
	return int(s.step) if s else -1


## Has quest `id` gone past its step `sid` (or finished)? (craft LEARN rules)
func passed(id: String, sid: String) -> bool:
	var s = _st(id)
	if s == null:
		return false
	if s.get("state") == "done":
		return true
	var steps: Array = defs.get(id, {}).get("steps", [])
	for k in steps.size():
		if steps[k].id == sid:
			return int(s.step) > k
	return false


func at(id: String, sid: String) -> bool:
	return step_id(id) == sid


## The quest whose objective is shown (a tracked side quest, else the main quest).
func tracked_id():
	var story = G.sys("story")
	var tr = story.story_state().get("tracked") if story else null
	if tr is String and is_active(tr):
		return tr
	var act := active()
	return act[0] if act.size() else null


## ★ {title, objective, progress} of the tracked quest, or {}.
func tracker() -> Dictionary:
	var id = tracked_id()
	if id == null:
		return {}
	var c := ctx_of(id)
	var out := {"title": title(id), "objective": objective(id, c.step)}
	if c.step is Dictionary and c.step.id == "c_e1_trunk":
		out["keep_open"] = true
	if c.step is Dictionary and c.step.get("progress") is Callable:
		var p = c.step.progress.call(c)
		if p is Array and p.size() >= 2:
			out["progress"] = G.t("story.ui.progress", {"n": int(p[0]), "max": int(p[1])})
		elif p != null:
			out["progress"] = p
	return out


## Marker targets of a quest's current step: [Vector3]
func targets(id: String) -> Array:
	var c := ctx_of(id)
	if not (c.step is Dictionary) or not (c.step.get("target") is Callable):
		return []
	if id == "mages":
		var bells = G.sys("windbells")
		if bells:
			var approach: Array = bells.story_targets(c.step.id)
			if not approach.is_empty() or (c.step.id == "lake" and not bells.story_goal("lake").is_empty()):
				return approach
	var v = c.step.target.call(c)
	return v if v is Array else []


## Journal entries for ui.providers.journal (web shape).
func journal() -> Array:
	var out: Array = []
	for id in order:
		var s = _st(id)
		if s == null:
			continue
		var d: Dictionary = defs[id]
		var steps: Array = d.steps
		var n: int = steps.size() if s.get("state") == "done" else int(s.step)
		var objectives: Array = []
		for i in mini(n, steps.size() - 1) + 1:
			objectives.append({"text": objective(id, steps[i]), "done": i < n or s.get("state") == "done"})
		out.append({"id": id, "title": title(id), "desc": G.t("story.quests.%s.desc" % id), "state": s.get("state"),
			"main": d.get("main", false), "objectives": objectives})
	out.sort_custom(func(a, b):
		var ad := 1 if a.state == "done" else 0
		var bd := 1 if b.state == "done" else 0
		if ad != bd:
			return ad < bd
		return int(a.main) > int(b.main))
	return out


func refresh() -> void:
	markers_dirty = true
	_tracker_key = null
	_marker_key = null


## Re-enter every active step (a load). A step list that changed since the save (steps inserted before it, a client
## layer step switched off) finds the saved step again by its id (sid); a save without sid keeps its index.
func restore_all() -> void:
	remap_steps()
	entered.clear()
	for id in active():
		_enter(id, true)
	refresh()


func _sid_at(d: Dictionary, i: int):
	var steps: Array = d.get("steps", [])
	return str(steps[i].get("id", "")) if i >= 0 and i < steps.size() else null


## The index of step `sid` in quest `id`, or -1.
func index_of(id: String, sid: String) -> int:
	var steps: Array = defs.get(id, {}).get("steps", [])
	for k in steps.size():
		if str(steps[k].get("id", "")) == sid:
			return k
	return -1


## Every active quest whose saved index no longer points at its saved step id moves to that id (web restoreAll).
func remap_steps() -> int:
	var moved := 0
	for id in order:
		var s = _st(id)
		if s == null or s.get("state") != "active" or not (s.get("sid") is String):
			continue
		if _sid_at(defs[id], int(s.get("step", 0))) == s.sid:
			continue
		var k := index_of(id, s.sid)
		if k < 0:
			k = _resume_after(id, str(s.sid))
		if k >= 0:
			s["step"] = k
			s["sid"] = _sid_at(defs[id], k)
			moved += 1
	return moved


## A saved client step that is no longer in the list (its layer row switched off): the web step it was inserted
## after / before, so the journey goes on from there.
func _resume_after(id: String, sid: String) -> int:
	var ins = StoryLayer._data("steps")   # merged with the chapter folders
	for row in (ins.get("inserts", []) if ins is Dictionary else []):
		if not (row is Dictionary) or str(row.get("quest", "")) != id:
			continue
		for sd in row.get("steps", []):
			if sd is Dictionary and str(sd.get("id", "")) == sid:
				if row.has("before"):
					return index_of(id, str(row.before))
				var k := index_of(id, str(row.get("after", "")))
				return k + 1 if k >= 0 else -1
	return -1


## Test hook: jump to quest `id` (step index or id), granting what earlier quests and steps would have given.
func debug_skip_to(id: String, step = 0) -> bool:
	var d = defs.get(id)
	if d == null or G.sys("save") == null:
		return false
	var story = G.sys("story")
	var target := 0
	if step is String:
		for k in d.steps.size():
			if d.steps[k].id == step:
				target = k
	else:
		target = int(step)
	var chain: Array = []
	var q = d.get("prev")
	while q is String and defs.has(q):
		chain.push_front(q)
		q = defs[q].get("prev")
	for qid in chain:
		for sd in defs[qid].steps:
			if story:
				story.grant(sd.get("grant"))
		if not is_done(qid):
			_exit(qid)
			_quests()[qid] = {"state": "done", "step": defs[qid].steps.size(), "vars": {}}
			var f = defs[qid].get("on_complete")
			if f is Callable:
				f.call(ctx_of(qid), true)
	_exit(id)
	for i in target:
		if story:
			story.grant(d.steps[i].get("grant"))
	_quests()[id] = {"state": "active", "step": target, "sid": _sid_at(d, target), "vars": {}}
	entered.erase(id)
	if story:
		story.apply_world()
	_enter(id, true)
	G.emit("quest:updated", {"id": id, "step": target})
	G.emit("quest:skipped", {"id": id, "step": target})
	refresh()
	return true


## Engine tick (the story system calls it after its scenes, spar and finale, as the web's story update does).
func tick(dt: float) -> void:
	var sv = G.sys("save")
	if sv == null or not sv.started:
		return
	_poll_t -= dt
	if _poll_t <= 0.0 and G.mode == "play":
		_poll_t = 0.25
		for id in active():
			_enter(id, false)
			var c := ctx_of(id)
			if not (c.step is Dictionary) or not (c.step.get("check") is Callable):
				continue
			if c.step.check.call(c):
				advance(id)
				break
	search.elapsed += dt
	_sync_ui(dt)


## Subscribe once to every event a step's `on` uses.
func _bind() -> void:
	var names := {}
	for id in order:
		for sd in defs[id].steps:
			if sd.get("on") is Dictionary:
				for k in sd.on:
					names[k] = true
	for n in names:
		if _subs.has(n):
			continue
		var fn := func(p): _on_event(n, p)
		_subs[n] = fn
		G.on(n, fn)
	for n in ["race:finish", "inventory:changed", "item:collected", "lantern:lit", "quest:updated"]:
		var fn2 := func(_p) -> void:
			markers_dirty = true
			_tracker_key = ""
		_subs["_" + n] = fn2
		G.on(n, fn2)


func _on_event(n: String, p) -> void:
	for id in active():
		var c := ctx_of(id)
		if not (c.step is Dictionary) or not (c.step.get("on") is Dictionary):
			continue
		var f = c.step.on.get(n)
		if f is Callable and f.call(p if p != null else {}, c):
			advance(id)


func _toast(text: String, icon: String, dur: float) -> void:
	var ui = G.sys("ui")
	if ui and ui.has_method("toast"):
		ui.toast(text, {"icon": icon, "dur": dur})


# ---- UI sync: the tracker card and the quest pins, twice a second or when something changed ----------------------

func _sync_ui(dt: float) -> void:
	var ui = G.sys("ui")
	if ui == null:
		return
	_ui_t -= dt
	if _ui_t > 0.0 and not markers_dirty:
		return
	_ui_t = 0.5
	var gp = G.sys("trials")
	if gp == null:
		gp = G.sys("gameplay")
	if gp and gp.get("race_running"):
		search.reset()
		return   # the race owns the tracker while it runs (trials: "" when none)
	var bells = G.sys("windbells")
	var story = G.sys("story")
	var lesson := ""
	if at("mages", "c_e2_lesson") and story and story.busy and story.layer:
		lesson = story.layer.module_objective("c_e2_lesson")
	# what she follows (the journal; "" = the game chooses: a near errand first, else the main quest)
	var byways = G.sys("byways")
	var follow: String = byways.pinned() if byways else ""
	var aside: Dictionary = byways.tracker() if byways and lesson.is_empty() else {}
	var detour: Dictionary = bells.guidance() if bells and lesson.is_empty() and aside.is_empty() else {}
	var errand := ""
	var tr: Dictionary = detour.get("card", aside)
	if not lesson.is_empty():
		tr = {"title": title("mages"), "objective": lesson, "keep_open": true}
	var er = G.sys("errands")
	if tr.is_empty() and er and er.has_method("tracker") and follow != "main":
		var e = er.tracker()
		if follow != "" and er.step_of(follow) != null:
			e = {"source_id": follow, "title": er.tt("title." + follow), "objective": er.objective(follow)}
		if e is Dictionary:
			tr = e
			errand = str(e.get("source_id", ""))
	if tr.is_empty():
		tr = tracker()
	var list: Array = []
	if detour.has("pin"):
		list.append(detour.pin)
	var tracked = tracked_id()
	var w = G.sys("world")
	for id in (active() if detour.is_empty() else []):
		var main: bool = defs[id].get("main", false)
		if not main and id != tracked:
			continue
		var step = ctx_of(id).step
		# The approach marker would hang in the empty sky during free aim.
		# Keep the world map and the quest target intact if she looks away.
		if step is Dictionary and step.get("hide_pin_during_scene",false) and id == tracked and story and story.busy:
			continue
		var tg := targets(id)
		var precise: bool = step is Dictionary and (step.get("kind") == "cast_at" or
			(step.get("aim_pin",false) and id == tracked and story and story.busy))
		for i in mini(4, tg.size()):
			var p: Vector3 = tg[i]
			var y: float = p.y if p.y == p.y else ((w.height_at(p.x, p.z) if w else 0.0) + 2.0)
			list.append({"id": "q_%s_%d" % [id, i], "pos": Vector3(p.x, y, p.z), "icon": "main" if main else "side",
				"kind": "quest", "label": title(id), "color": ("#ffd77c" if main else "#ffe2a0") + ("" if aside.is_empty() else "70")})
			if precise:
				var point: Dictionary = list.back()
				point.aim_pin = true
				point.lift = 0.0
			if step is Dictionary and step.get("flight_lesson",false):
				var wing: Dictionary = list.back()
				wing.air_gate = true
				wing.guide = true
				wing.lift = 0.65
				wing.label = ""
			elif step is Dictionary and step.get("kind") == "talk" and step.has("npc") and not precise:
				list.back()["above_speaker"] = true
			if id == "mages" and not lesson.is_empty():
				var gate: Dictionary = list.back()
				gate.air_gate = true
				gate.lift = 3.2
				gate.label = ""
				gate.color = "#86e4ff"
	var help: Dictionary = search.suggest(self, detour, errand, list) if lesson.is_empty() else {}
	if not help.is_empty():
		tr = help
	var key := "%s|%s|%s" % [tr.get("title", ""), tr.get("objective", ""), str(tr.get("progress", ""))] if not tr.is_empty() else ""
	if key != _tracker_key:
		_tracker_key = key
		if ui.has_method("set_tracker"):
			ui.set_tracker(tr)
	var mk := ""
	for m in list:
		mk += "%s:%d,%d,%d,%d,%d,%d,%d,%d;" % [m.id,roundi(m.pos.x),roundi(m.pos.y),roundi(m.pos.z),
			int(m.get("focus",false)),int(m.get("aim_pin",false)),int(m.get("air_gate",false)),
			int(m.get("guide",false)),int(m.get("above_speaker",false))]
	markers_dirty = false
	if mk != _marker_key:
		_marker_key = mk
		if ui.has_method("set_markers"):
			ui.set_markers(list, "story")
