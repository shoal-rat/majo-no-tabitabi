extends Node
## story — the first two episodes (web src/story/story.js, the S of every story file). Quest steps and their counters
## live in the ordinary save (state.quests); this system plays the beats between them: the talks and object steps
## (dialogue), the scenes (storm, stars, the roof crash, the tile repair, the hoop course), Fran's spar and the meteor
## that makes the trial lake, the eclipse over it, and the story's choice of her clothes. docs/systems/story.md.
##
##   var S = G.sys("story")
##   S.current() → the tracked quest's step (Dictionary) or null · S.vars() → its counters · S.chapter() → 0 | 1 | 2
##   S.anchor(id) → Vector3 · S.near(p, r) · S.target(step) · S.grant({spells, abilities, flags}) · S.save()
##   S.dialogue.play(id | lines, {npc, vars, cam, keep_cam, skippable}) → {result, choice, skipped, id} (awaitable)
##   S.spar.active / .memory / .stats / .last / .lessons · S.finale.active / .time · S.scenes.star_pos(i) / hoop_pos(i)
##   S.begin_eclipse() · S.busy (a beat is playing) · S.session (bumped by every start(): stale awaits bail out)
## Update order each frame (web): cast, scenes, spar, finale, eclipse, quests.

const Dialogue = preload("res://systems/story/dialogue.gd")
const Scenes = preload("res://systems/story/scenes.gd")
const Spar = preload("res://systems/story/spar.gd")
const Meteor = preload("res://systems/story/meteor.gd")
const Eclipse = preload("res://systems/story/eclipse.gd")
const Stubs = preload("res://systems/story/stubs.gd")

## the lore notes the journal shows, in order, once their flag is set (web journalNotes)
const JOURNAL_NOTES := ["majo_trial_lake", "majo_named", "journey_eclipse_peak", "majo_repaired", "majo_saya_hat", "majo_finished"]
const IDLE_TALKS := [["mother", "idleMother"], ["fran", "idleFran"], ["saya", "idleSaya"]]

var busy := false
var session := 0
var dialogue: Dialogue
var scenes: Scenes
var spar: Spar
var finale: Meteor
var eclipse: Eclipse
var stubs: Stubs
var _hot: Array = []


func setup() -> void:
	dialogue = Dialogue.new(self)
	add_child(dialogue)
	scenes = Scenes.new(self)
	add_child(scenes)
	spar = Spar.new(self)
	add_child(spar)
	finale = Meteor.new(self)
	add_child(finale)
	eclipse = Eclipse.new(self)
	add_child(eclipse)
	stubs = Stubs.new(self)
	add_child(stubs)
	G.on("player:outfit", func(_e): accessories())
	_hotspots()


# ---- the S helpers -------------------------------------------------------------------------------------------------

func anchor(id: String) -> Vector3:
	var w = G.sys("world")
	var a: Vector3 = w.anchor(id) if w and w.has_method("anchor") else Vector3.INF
	return a if a != Vector3.INF else Vector3.ZERO


func near(p: Vector3, r: float) -> bool:
	var P = G.sys("player")
	if P == null:
		return false
	var q: Vector3 = P.pos
	return Vector2(q.x - p.x, q.z - p.z).length() < r


## Where she stands at (x, z): the colliders under a point above the terrain (web G.world.groundAt).
func ground(x: float, z: float, y_top = null) -> float:
	var w = G.sys("world")
	var h: float = w.height_at(x, z) if w and w.has_method("height_at") else 0.0
	var P = G.sys("player")
	if P and P.has_method("ground_y_at"):
		return P.ground_y_at(x, z, float(y_top) if y_top != null else h + 1.4)
	return h


func save() -> void:
	var sv = G.sys("save")
	if sv and sv.started and not sv.disabled:
		sv.write(true)


func state() -> Dictionary:
	var sv = G.sys("save")
	return sv.state if sv else {}


func flags() -> Dictionary:
	var sv = G.sys("save")
	return sv.flags() if sv else {}


## state.story (tracked side quest, the edition backfills, practiceBouts)
func story_state() -> Dictionary:
	var st := state()
	if not (st.get("story") is Dictionary):
		st["story"] = {}
	return st.story


func vars():
	var Q = G.sys("quests")
	var id = Q.tracked_id() if Q else null
	if id == null:
		return null
	var s = state().get("quests", {}).get(id)
	if not (s is Dictionary):
		return null
	if not (s.get("vars") is Dictionary):
		s["vars"] = {}
	return s.vars


func current():
	var Q = G.sys("quests")
	var id = Q.tracked_id() if Q else null
	if id == null or not Q.defs.has(id):
		return null
	var steps: Array = Q.defs[id].steps
	var i: int = Q.step_index(id)
	return steps[i] if i >= 0 and i < steps.size() else null


func current_id() -> String:
	var c = current()
	return str(c.id) if c is Dictionary else ""


func target(step: Dictionary) -> Vector3:
	var v = vars()
	var sid := str(step.get("id", ""))
	if sid == "practice":
		return scenes.star_pos(int(v.get("stars", 0)) if v is Dictionary else 0)
	if sid == "course":
		return scenes.hoop_pos(int(v.get("rings", 0)) if v is Dictionary else 0)
	var npc := str(step.get("npc", ""))
	if npc != "":
		var C = G.sys("cast")
		var n = C.get_npc(npc) if C else null
		if n and n.anchor == str(step.get("anchor", "")):
			return n.pos
	return anchor(str(step.get("anchor", "")))


func grant(g) -> void:
	if not (g is Dictionary):
		return
	var st := state()
	if not (st.get("spells") is Dictionary):
		st["spells"] = {}
	if not (st.get("abilities") is Dictionary):
		st["abilities"] = {}
	var sp: Dictionary = g.get("spells", {})
	for id in sp:
		st.spells[id] = maxi(int(sp[id]), int(st.spells.get(id, 0)))
	var ab: Dictionary = g.get("abilities", {})
	for k in ab:
		st.abilities[k] = ab[k]
	var fl: Array = g.get("flags", [])
	var sv = G.sys("save")
	for f in fl:
		if sv:
			sv.set_flag(str(f), true)
		else:
			flags()[str(f)] = true
	if fl.has("majo_named"):
		sync_outfit()
	if int(st.spells.get("wind", 0)) > 0 and str(st.get("selectedSpell", "")) == "":
		st["selectedSpell"] = "wind"
	accessories()


func chapter() -> int:
	var Q = G.sys("quests")
	if Q == null or not Q.is_done("apprentice"):
		return 0
	return 2 if Q.is_done("mages") else 1


## The brooch on her, Saya's hat (accessory joints).
func accessories() -> void:
	var C = G.sys("cast")
	if C:
		C.accessories()


## Until both episodes are done the story chooses her clothes (Wardrobe.story_outfit): on load, at her naming and before
## every story beat. Afterwards the player's choice is never overridden; the developer switch --outfit= wins.
func sync_outfit() -> bool:
	var P = G.sys("player")
	if P == null or not P.has_method("set_outfit"):
		return true
	var want := Wardrobe.story_outfit(flags())
	if want == "" or not Wardrobe.by_id(str(G.params.get("outfit", ""))).is_empty():
		return true
	if P.outfit == want and P.actor:
		return true
	return await P.set_outfit(want, true)


func apply_world() -> void:
	sync_outfit()
	var C = G.sys("cast")
	if C:
		C.stage(true)
	accessories()


func fill(text: String, v = null) -> String:
	return Dialogue.fill(text, v)


## The eclipse over the trial lake: the weather system's when there is one, else the story's own clock (eclipse.gd).
func begin_eclipse() -> bool:
	var w = G.sys("weather")
	if w and w.has_method("begin_eclipse"):
		return w.begin_eclipse()
	return eclipse.begin()


# ---- the beats -----------------------------------------------------------------------------------------------------

## The roof collision of episode two (questdefs mages.collision).
func crash(c: Dictionary) -> void:
	if busy:
		return
	busy = true
	var ses := session
	await sync_outfit()
	if ses != session:
		return
	await scenes.crash()
	if ses != session:
		return
	await dialogue.play("collision", {"npc": "saya"})
	var Q = G.sys("quests")
	if ses == session and Q and Q.at(c.id, "collision"):
		var sv = G.sys("save")
		if sv:
			sv.set_flag("majo_brooch", false)
		accessories()
		Q.advance(c.id)
	if ses == session:
		busy = false


## A talk or object step, when she presses interact at its target.
func interact() -> void:
	var step = current()
	var Q = G.sys("quests")
	var quest = Q.tracked_id() if Q else null
	var ses := session
	if busy or not (step is Dictionary) or G.mode != "play":
		return
	busy = true
	var checkpoint := func() -> bool: return ses == session and is_same(current(), step)
	await sync_outfit()
	if not checkpoint.call():
		_unbusy(ses)
		return
	var P = G.sys("player")
	var sid := str(step.id)
	if sid == "repair":
		await scenes.repair()
		if not checkpoint.call():
			_unbusy(ses)
			return
		var sv = G.sys("save")
		if sv:
			sv.set_flag("majo_repaired", true)
	else:
		if str(step.get("action", "")) == "object" and P:
			P.play_action("interact", {"face": target(step)})
		if sid == "hat" and P:
			P.play_action("give", {"face": target(step)})
		var v = vars()
		var script := sid
		if sid == "invest" and (not (v is Dictionary) or str(v.get("franResult", "")) != "break"):
			script = "investHeld"
		await dialogue.play(script, {"npc": str(step.get("npc", ""))})
		if not checkpoint.call():
			_unbusy(ses)
			return
		if sid == "honest":
			await dialogue.play("year", {"cam": false})
		if not checkpoint.call():
			_unbusy(ses)
			return
		grant(step.get("grant"))
		var ui = G.sys("ui")
		if sid == "honest":
			state()["selectedSpell"] = "wind"
		if sid == "invest" and ui:
			ui.banner(G.t("story.ui.title"), G.t("story.ui.badge"))
		if sid == "hat" and ui:
			ui.toast(G.t("story.ui.gift"), {"icon": "item"})
	var after = step.get("after")
	if after is Callable:
		after.call()
	if Q and quest != null:
		Q.advance(quest)
	_unbusy(ses)


func _unbusy(ses: int) -> void:
	if ses == session:
		busy = false


## The end of episode two (questdefs mages on_complete): 1.2 s later the epilogue and the credits, then free travel.
func run_epilogue(banner: Callable) -> void:
	var ses := session
	await get_tree().create_timer(1.2, false).timeout
	if ses != session:
		return
	var ui = G.sys("ui")
	var lines = G.raw("story.ui.epilogue")
	if ui:
		await ui.show_ending({"lines": lines if lines is Array else []})
	if ses != session:
		return
	if G.mode == "ending":
		G.mode = "play"
	banner.call()
	save()


# ---- hotspots (web story init) -------------------------------------------------------------------------------------

func _hotspots() -> void:
	var I = G.sys("interact")
	if I == null:
		return
	# the recollection: once the journey is done, Fran's clearing offers the rematch
	_hot.append(I.add({"get_pos": _replay_pos, "radius": 4.0, "priority": 5, "enabled": _replay_enabled,
		"prompt": func(): return G.t("story.spar.replay"), "on_interact": _replay}))
	# the current talk / object step
	_hot.append(I.add({"get_pos": _step_pos, "radius": 3.5, "priority": 8, "broom": true, "enabled": _step_enabled,
		"prompt": _step_prompt, "on_interact": interact}))
	# idle talks after the journey
	for pair in IDLE_TALKS:
		var who: String = pair[0]
		_hot.append(I.add({"get_pos": _idle_pos.bind(who), "radius": 2.5, "priority": 1, "enabled": _idle_enabled.bind(who),
			"prompt": func(): return G.t("story.prompt.talkTo", {"name": G.t("story.name." + who)}),
			"on_interact": _idle_talk.bind(who, str(pair[1]))}))


func _replay_pos(_o):
	return anchor("franTrial")


func _replay_enabled() -> bool:
	return _quest_done("mages") and not spar.active and not dialogue.active


func _replay() -> void:
	spar.start(false)
	var C = G.sys("cast")
	if C:
		C.stage(true)


func _step_pos(_o):
	var s = current()
	return target(s) if s is Dictionary and str(s.get("action", "")) != "" else null


func _step_enabled() -> bool:
	var s = current()
	return not busy and not dialogue.active and s is Dictionary and str(s.get("action", "")) != ""


func _step_prompt() -> String:
	var s = current()
	if not (s is Dictionary):
		return ""
	if str(s.get("prompt", "")) != "":
		return G.t("story.prompt." + str(s.prompt))
	return G.t("story.prompt.talkTo", {"name": G.t("story.name." + str(s.get("npc", "")))})


func _idle_pos(_o, who: String):
	var C = G.sys("cast")
	return C.pos_of(who) if C else null


func _idle_enabled(who: String) -> bool:
	var C = G.sys("cast")
	return _quest_done("mages") and not busy and not dialogue.active and C != null and C.is_present(who) and not spar.active


func _idle_talk(who: String, script: String) -> void:
	dialogue.play(script, {"npc": who})


func _quest_done(id: String) -> bool:
	var Q = G.sys("quests")
	return Q != null and Q.is_done(id)


# ---- start (after load / reset) -------------------------------------------------------------------------------------

func start(loaded: bool = false) -> void:
	session += 1
	busy = false
	dialogue.reset()
	spar.reset()
	finale.reset()
	var st := state()
	var ss := story_state()
	if not (st.get("quests") is Dictionary):
		st["quests"] = {}
	var fl := flags()
	var w = G.sys("world")
	# The lake objective is new at the start of episode two. Old saves further along in the city keep their exact
	# objective; the past landscape is restored.
	if not ss.get("trialLakeEdition"):
		var prior = st.quests.get("mages")
		if prior is Dictionary and (int(prior.get("step", 0)) > 0 or prior.get("state") == "done"):
			prior["step"] = int(prior.get("step", 0)) + 1
		if fl.get("majo_named", false) and not fl.get("majo_trial_lake", false):
			fl["majo_trial_lake"] = true
			if w and w.has_method("set_flooded"):
				w.set_flooded(true)
		ss["trialLakeEdition"] = 1
	# the invest grant (thunder and earth, small forms) for saves named before Fran taught them; never lowered
	if fl.get("majo_named", false):
		if not (st.get("spells") is Dictionary):
			st["spells"] = {}
		for id in ["earth", "thunder"]:
			st.spells[id] = maxi(1, int(st.spells.get(id, 0)))
	var Q = G.sys("quests")
	if Q:
		if not st.quests.has("apprentice"):
			Q.start("apprentice", {"silent": true})
		if Q.is_done("apprentice") and not st.quests.has("mages"):
			Q.start("mages", {"silent": true})
	_providers()
	if Q:
		Q.restore_all()
	# a loaded journey that is over wears her own choice again (web player start: journeyOutfit)
	var P = G.sys("player")
	if loaded and P and P.has_method("set_outfit") and Wardrobe.story_outfit(fl) == "" and Wardrobe.by_id(str(G.params.get("outfit", ""))).is_empty():
		await P.set_outfit(Wardrobe.journey_outfit(fl, str(st.get("outfit", ""))), true)
	apply_world()
	scenes.reset(current_id())
	eclipse.start()


func _providers() -> void:
	var ui = G.sys("ui")
	if ui == null or not (ui.get("providers") is Dictionary):
		return
	ui.providers["journal"] = func():
		var Q = G.sys("quests")
		return Q.journal() if Q else []
	ui.providers["map_markers"] = func(): return _map_markers()
	ui.providers["lore"] = func(): return _lore()


func _map_markers() -> Array:
	var out: Array = []
	var Q = G.sys("quests")
	if Q:
		for id in Q.active():
			for p in Q.targets(id):
				if p is Vector3:
					out.append({"x": p.x, "z": p.z, "icon": "main", "kind": "quest", "label": G.t("story.quests.%s.title" % id)})
	for name in ["travel_notes", "wilds", "trials", "errands"]:
		var s = G.sys(name)
		if s and s.has_method("markers"):
			out.append_array(s.markers())
	return out


func _lore() -> Array:
	var out: Array = []
	var fl := flags()
	for id in JOURNAL_NOTES:
		if fl.get(id, false):
			out.append({"id": id, "title": G.t("story.notes.%s.title" % id), "text": G.t("story.notes.%s.text" % id)})
	var tn = G.sys("travel_notes")
	if tn and tn.has_method("journal"):
		out.append_array(tn.journal())
	var tr = G.sys("trials")
	if tr and tr.has_method("page_notes"):
		out.append_array(tr.page_notes())
	return out


# ---- update ----------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	var sv = G.sys("save")
	if sv == null or not sv.started:
		return
	var C = G.sys("cast")
	if C:
		C.tick(dt)
	scenes.tick(dt)
	spar.tick(dt)
	finale.tick(dt)
	eclipse.tick(dt)
	var Q = G.sys("quests")
	if Q:
		Q.tick(dt)


## Tests / debug overlay (web S.debug()).
func debug() -> Dictionary:
	var Q = G.sys("quests")
	var v = vars()
	return {"active": Q.tracked_id() if Q else null, "step": current_id() if current_id() != "" else "free",
		"chapter": chapter(), "progress": v.duplicate() if v is Dictionary else {}, "busy": busy}
