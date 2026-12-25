extends Node
## story — the three episodes (web src/story/story.js @079f11a, the S of every story file) and the post-game free
## travel. Quest steps and their counters live in the ordinary save (state.quests); this system plays the beats between
## them: the talks and object steps (dialogue), the scenes (storm, stars, the roof crash, the tile repair, the hoop
## course), episode two's city beats (mages_beats.gd), episode three's (flowers_beats.gd), Fran's spar and the meteor
## that makes the trial lake, the eclipse over it, and the story's choice of her clothes. The client's own steps come from
## data/story/ (layer.gd); the per-chapter play clock is play_clock.gd. docs/systems/story.md.
##
##   var S = G.sys("story")
##   S.current() → the tracked quest's step (Dictionary) or null · S.vars() → its counters
##   S.chapter() → 0 | 1 | 2 (episodes one to three) | 3 (free travel) · S.staged() · S.free_travel() · S.story_outfit()
##   S.anchor(id) → Vector3 · S.near(p, r) · S.target(step) · S.grant({spells, abilities, flags}) · S.save()
##   S.dialogue.play(id | lines, {npc, vars, cam, keep_cam, skippable}) → {result, choice, skipped, id} (awaitable)
##   S.spar.active / .memory / .stats / .last / .lessons · S.finale.active / .time · S.scenes.star_pos(i) / hoop_pos(i)
##   S.begin_eclipse() · S.busy (a beat is playing) · S.session (bumped by every start(): stale awaits bail out)
##   S.beats (episode two) · S.flowers (episode three) · S.layer (client steps) · S.clock (per-chapter play time)
## Update order each frame (web): cast, scenes, beats, flowers, layer, spar, finale, eclipse, quests, clock.

const Dialogue = preload("res://systems/story/dialogue.gd")
const Scenes = preload("res://systems/story/scenes.gd")
const Spar = preload("res://systems/story/spar.gd")
const Meteor = preload("res://systems/story/meteor.gd")
const Eclipse = preload("res://systems/story/eclipse.gd")
const Stubs = preload("res://systems/story/stubs.gd")
const MagesBeats = preload("res://systems/story/mages_beats.gd")
const FlowersBeats = preload("res://systems/story/flowers_beats.gd")
const Layer = preload("res://systems/story/layer.gd")
const PlayClock = preload("res://systems/story/play_clock.gd")

## the lore notes the journal shows, in order, once their flag is set (web journalNotes)
const JOURNAL_NOTES := ["majo_trial_lake", "majo_named", "journey_eclipse_peak", "majo_signs", "majo_repaired", "majo_coin",
	"majo_saya_hat", "majo_finished", "majo_bouquet", "majo_crown", "majo_paper"]
## quests whose steps are staged scenes (no coach cards during them, except steps marked travel)
const STAGED_QUESTS := ["mages", "flowers"]
## Episode two before the novel round (web 2.1.0 and client 0.1.0 up to this port): its step ids in their old order.
## Saves from then keep only the index; they resume at the same step id in today's list (migrate_steps).
const OLD_MAGES := ["lake", "wilds", "gate", "collision", "repair", "inquire", "lodge", "teach", "course", "praise", "clue",
	"return", "hat", "depart"]
const IDLE_TALKS := [["mother", "idleMother"], ["fran", "idleFran"], ["saya", "idleSaya"]]
## a step's prompt needs a clear line from her eyes to it (_in_sight)
const STEP_R := 3.5              # m: the reach of the step's hotspot
const EYES := 1.36               # m over her feet
const SIGHT := [0.95, 1.5, 0.35] # m over the target
const SIGHT_ROOM := 0.8          # m: a line stopped this close to its end has arrived (the thing itself, a table's edge)
const SIGHT_FRAMES := 12         # physics frames the answer stands while neither of them moves

var busy := false
var session := 0
var dialogue: Dialogue
var scenes: Scenes
var spar: Spar
var finale: Meteor
var eclipse: Eclipse
var stubs: Stubs
var beats: MagesBeats
var flowers: FlowersBeats
var layer: Layer
var clock: PlayClock
var _hot: Array = []
var _leaving := false
var _seen := true                # _in_sight's last answer, when it was asked, from where and for what
var _seen_f := -1000
var _seen_from := Vector3.INF
var _seen_to := Vector3.INF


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
	beats = MagesBeats.new(self)
	add_child(beats)
	flowers = FlowersBeats.new(self)
	add_child(flowers)
	layer = Layer.new(self)
	add_child(layer)
	clock = PlayClock.new(self)
	add_child(clock)
	G.on("player:outfit", func(_e): accessories())
	G.on("quest:completed", func(e): if e is Dictionary and e.get("id") == "flowers": restore_own_outfit())
	_hotspots()
	G.on("game:restart", _on_leaving)
	if G.ui_root:
		G.ui_root.tree_exiting.connect(_on_leaving, CONNECT_ONE_SHOT)


## The scene owns the dialogue controls. G owns the coroutines awaiting
## them. Invalidate the chapter before waking a pending choice, while both
## sides still exist. Nothing may advance, grant a reward or reopen a box.
func _on_leaving(_why = null) -> void:
	if _leaving:
		return
	_leaving = true
	session += 1
	busy = false
	dialogue.shutdown()
	for m in layer.modules.values():
		if m.has_method("abort"):
			m.abort()


# ---- the S helpers -------------------------------------------------------------------------------------------------

func anchor(id: String) -> Vector3:
	var w = G.sys("world")
	var a: Vector3 = w.anchor(id) if w and w.has_method("anchor") else Vector3.INF
	if a == Vector3.INF and layer:
		a = layer.anchor(id)
	return a if a != Vector3.INF else Vector3.ZERO


## Within r of p on the map, and no farther above or below than dy (a step reached on foot is not passed by flying over it).
func near(p: Vector3, r: float, dy := INF) -> bool:
	var P = G.sys("player")
	if P == null:
		return false
	var q: Vector3 = P.pos
	return Vector2(q.x - p.x, q.z - p.z).length() < r and absf(q.y - p.y) < dy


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


## A staged story step is on (episode two's city scenes and lessons, episode three; travel steps excepted): the
## onboarding coach holds its cards until it ends (web S.staged()).
func staged() -> bool:
	var Q = G.sys("quests")
	var id = Q.tracked_id() if Q else null
	if not (id is String) or not STAGED_QUESTS.has(id):
		return false
	var c = current()
	return c is Dictionary and not c.get("travel", false)


func target(step: Dictionary) -> Vector3:
	var v = vars()
	var sid := str(step.get("id", ""))
	if step.get("meet_at_end", false):
		return anchor(str(step.anchor))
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
	var sel = st.get("selectedSpell")
	if int(st.spells.get("wind", 0)) > 0 and (sel == null or str(sel) == ""):   # web: if (!state.selectedSpell)
		st["selectedSpell"] = "wind"
	accessories()


## 0 episode one · 1 episode two · 2 episode three · 3 free travel after it (web chapter(); later chapters of the client
## extend this through data/story/chapters.json, layer.gd chapter_of()).
func chapter() -> int:
	if layer:
		return layer.chapter_index()
	var Q = G.sys("quests")
	if Q == null or not Q.is_done("apprentice"):
		return 0
	if not Q.is_done("mages"):
		return 1
	return 3 if Q.is_done("flowers") else 2


## The brooch on her, Saya's hat (accessory joints).
func accessories() -> void:
	var C = G.sys("cast")
	if C:
		C.accessories()


## The outfit the story puts her in now, or "" when the choice is hers: everyday clothes in episode one, the witch's
## robe from her naming, hers after episode two (majo_finished), the robe again while episode three runs (web storyOutfit).
func story_outfit() -> String:
	var Q = G.sys("quests")
	if Q and Q.is_active("flowers"):
		return "elaina"
	return Wardrobe.story_outfit(flags())


## Until episode two is done the story chooses her clothes: on load, at her naming and before every story beat.
## Afterwards the player's choice is kept, except while episode three runs: then it waits in the save
## (state.story.ownOutfit) and is worn again when the episode ends. The developer switch --outfit= wins.
func sync_outfit() -> bool:
	var P = G.sys("player")
	if P == null or not P.has_method("set_outfit"):
		return true
	var want := story_outfit()
	if want == "" or not Wardrobe.by_id(str(G.params.get("outfit", ""))).is_empty():
		return true
	var st := state()
	var own := str(st.get("outfit", ""))
	var ss := story_state()
	if flags().get("majo_finished", false) and own != "" and own != want and not Wardrobe.by_id(own).is_empty() \
			and str(ss.get("ownOutfit", "")) == "":
		ss["ownOutfit"] = own
	if P.outfit == want and P.actor:
		return true
	return await P.set_outfit(want, true)


## Episode three is over: she wears her own choice again (stored by sync_outfit), if it is still hers to pick.
func restore_own_outfit() -> void:
	var ss := story_state()
	var own := str(ss.get("ownOutfit", ""))
	ss.erase("ownOutfit")
	if own == "" or Wardrobe.by_id(own).is_empty() or story_outfit() != "" or not Wardrobe.by_id(str(G.params.get("outfit", ""))).is_empty():
		return
	state()["outfit"] = own
	var P = G.sys("player")
	if P and P.has_method("set_outfit"):
		P.set_outfit(own, true)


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
	if checkpoint.call():
		await beats.relight()
	if not checkpoint.call():
		_unbusy(ses)
		return
	var P = G.sys("player")
	var sid := str(step.id)
	if layer.handles(step):
		# a client layer step (data/story/): its dialogue or scene, then its grant
		await layer.play(step, checkpoint)
		if not checkpoint.call():
			_unbusy(ses)
			return
		grant(step.get("grant"))
	elif sid == "repair":
		await dialogue.play("repairStart", {"npc": "saya"})
		if not checkpoint.call():
			_unbusy(ses)
			return
		await scenes.repair()
		if not checkpoint.call():
			_unbusy(ses)
			return
		var sv = G.sys("save")
		if sv:
			sv.set_flag("majo_repaired", true)
		await dialogue.play("repair", {"npc": "saya"})
		if not checkpoint.call():
			_unbusy(ses)
			return
	elif flowers.handles(sid):
		# episode three's talk and look steps (flowers_beats.gd play: the inn's night, the paper, the bouquet)
		await flowers.play(step, checkpoint)
		if not checkpoint.call():
			_unbusy(ses)
			return
		grant(step.get("grant"))
	elif sid == "roofWindow":
		await dialogue.play("roofWindow", {"cam": false})
		if not checkpoint.call():
			_unbusy(ses)
			return
		await beats.ladder()
		if not checkpoint.call():
			_unbusy(ses)
			return
	else:
		if sid == "heal":
			await beats.heal()
			if not checkpoint.call():
				_unbusy(ses)
				return
		if str(step.get("action", "")) == "object" and P:
			P.play_action("interact", {"face": target(step)})
		if sid == "hat" and P:
			P.play_action("offer", {"face": target(step)})   # the web's "give" (no such clip here)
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
			var chapter = layer.module("ep1")
			if chapter and chapter.key == "invest":
				# The change of costume and light share one cut. The
				# upcoming walk's clock then finds it is afternoon.
				beats.hour("afternoon")
				chapter.clasp.begin(chapter)
			else:
				ui.banner(G.t("story.ui.title"), G.t("story.ui.badge"))
		if sid == "hat" and ui:
			ui.toast(G.t("story.ui.gift"), {"icon": "item"})
			_later(1.6, func(): ui.toast(G.t("story.ui.brooch"), {"icon": "item", "dur": 3.0}))
		if sid == "lodge" and ui:
			ui.toast(G.t("story.ui.lost"), {"icon": "item", "dur": 3.5})
		if sid == "lastNight":
			beats.hour("dawn", true)
	var after = step.get("after")
	if after is Callable:
		after.call()
	if Q and quest != null:
		Q.advance(quest)
	_unbusy(ses)


func _unbusy(ses: int) -> void:
	if ses == session:
		busy = false


## Run fn after `sec` game seconds unless the journey was restarted meanwhile (web setTimeout).
func _later(sec: float, fn: Callable) -> void:
	var ses := session
	await get_tree().create_timer(sec, false).timeout
	if ses == session:
		fn.call()


## The end of episode three (questdefs flowers on_complete): 1.2 s later the epilogue and the credits, then free travel.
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
	_hot.append(I.add({"get_pos": _step_pos, "radius": STEP_R, "priority": 8, "broom": true, "enabled": _step_enabled,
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
	return _quest_done("mages") and not spar.active and not dialogue.active and not busy


func _replay() -> void:
	spar.start(false)


func _step_pos(_o):
	var s = current()
	if not (s is Dictionary) or str(s.get("action", "")) == "":
		return null
	# These interactions face the back garden. The shelf, window panes and
	# plaster are within the same distance sphere on the room side.
	if s.get("anchor") in ["c_e1_window", "c_e1_teaMother"]:
		var player = G.sys("player")
		if player and player.pos.z > anchor("c_e1_window").z + 0.05:
			return null
	elif s.get("anchor") == "c_e1_packShelf":
		var player = G.sys("player")
		if player and player.pos.z < target(s).z:
			return null
	var at := target(s)
	return at if _in_sight(at) else null


## Nothing is read, taken or said through a wall or a floor: one of three lines from her eyes to the step has to arrive.
## The interact registry asks on every tick: the answer stands for SIGHT_FRAMES while she and the step stay where they are.
func _in_sight(at: Vector3) -> bool:
	var P = G.sys("player")
	if P == null:
		return true
	var her: Vector3 = P.pos
	if Vector2(at.x - her.x, at.z - her.z).length() > STEP_R + 0.1:
		return true   # out of reach: the prompt's own distance says so
	var now := Engine.get_physics_frames()
	if now - _seen_f < SIGHT_FRAMES and her.distance_squared_to(_seen_from) < 0.04 and at.distance_squared_to(_seen_to) < 0.01:
		return _seen
	_seen_f = now
	_seen_from = her
	_seen_to = at
	_seen = false
	var eye := her + Vector3(0, EYES, 0)
	for h: float in SIGHT:
		var to := at + Vector3(0, h, 0)
		var hit: Dictionary = P.ray(eye, to)
		if hit.is_empty() or (hit.position as Vector3).distance_to(to) < SIGHT_ROOM:
			_seen = true
			break
	return _seen


func _step_enabled() -> bool:
	var s = current()
	if s is Dictionary and s.get("meet_at_end", false) and layer.kit and layer.kit.companions:
		if layer.kit.companions.arriving(str(s.npc)):
			return false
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
	var lens = G.sys("camera")
	if lens and lens.has_method("reset_journey"):
		lens.reset_journey()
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
	# episode two retold at the novel's depth (web 079f11a): saves from before keep their step by id
	if not ss.get("novelEdition"):
		migrate_steps(st)
		ss["novelEdition"] = 1
	# the invest grant (thunder and earth, small forms) for saves named before Fran taught them; never lowered
	if fl.get("majo_named", false):
		if not (st.get("spells") is Dictionary):
			st["spells"] = {}
		for id in ["earth", "thunder"]:
			st.spells[id] = maxi(1, int(st.spells.get(id, 0)))
	var Q = G.sys("quests")
	# a save from before episode three that already finished episode two: the new episode is offered (journal + a
	# note), nothing is replayed and she can set off whenever she likes
	var offer := false
	if Q:
		if not st.quests.has("apprentice"):
			Q.start("apprentice", {"silent": true})
		if Q.is_done("apprentice") and not st.quests.has("mages"):
			Q.start("mages", {"silent": true})
		if Q.is_done("mages") and not st.quests.has("flowers"):
			offer = Q.start("flowers", {"silent": true})
	layer.start(loaded)
	_providers()
	if Q:
		Q.restore_all()
	# a loaded journey that is over wears her own choice again (web player start: journeyOutfit)
	var P = G.sys("player")
	if loaded and P and P.has_method("set_outfit") and story_outfit() == "" and Wardrobe.by_id(str(G.params.get("outfit", ""))).is_empty():
		await P.set_outfit(Wardrobe.journey_outfit(fl, str(st.get("outfit", ""))), true)
	apply_world()
	var cid := current_id()
	scenes.reset(cid)
	beats.reset(cid, true)
	flowers.reset(cid, true)
	eclipse.start()
	clock.start(loaded)
	var ui = G.sys("ui")
	if offer and ui:
		ui.toast(G.t("story.ui.ep3", {"title": G.t("story.quests.flowers.title")}), {"icon": "main", "dur": 5.0})
	# the game was closed during the epilogue or the credits: the last chapter is done, but free travel never came
	if loaded and Q and Q.is_done(layer.chapter_list().back()) and not fl.get("story_free", false):
		finish_journey()


## Move a pre-novel episode-two save (no step id stored) to the same step id in today's list (web migrateSteps).
## Pure on the state; returns true when it moved the quest. Called once per save (state.story.novelEdition).
func migrate_steps(st: Dictionary) -> bool:
	var qs = st.get("quests")
	var m = qs.get("mages") if qs is Dictionary else null
	if not (m is Dictionary) or m.get("sid") is String or m.get("state") != "active":
		return false
	var i := int(m.get("step", 0))
	if i < 0 or i >= OLD_MAGES.size():
		return false
	var Q = G.sys("quests")
	var k: int = Q.index_of("mages", OLD_MAGES[i]) if Q else -1
	if k < 0:
		return false
	m["step"] = k
	m["sid"] = OLD_MAGES[i]
	return true


## The last chapter is over (episode three today; data/story/chapters.json names the last one): 1.2 s later the
## epilogue and the credits, then the banner and free travel. skipped (a test jump): no credits.
func finish_journey(skipped := false) -> void:
	var banner := func():
		var ui2 = G.sys("ui")
		if ui2:
			var inp = G.sys("input")
			var key: String = inp.key_label("journal") if inp and inp.has_method("key_label") else "J"
			ui2.banner(G.t("story.ui.end"), G.t("story.ui.paths", {"journal": key}))
		free_travel()
	var ui = G.sys("ui")
	if skipped or ui == null or not ui.has_method("show_ending"):
		banner.call()
		return
	run_epilogue(banner)


## Free travel after the last chapter: every activity stays open (nothing in the client is gated on an unfinished
## chapter after this), the journal gains its free-travel entry and note (flag story_free: layer journal_extra / notes),
## and "story:free" tells the systems that want to know. Later chapters (data/story/chapters.json) move this point.
func free_travel() -> void:
	var sv = G.sys("save")
	if sv:
		sv.set_flag("story_free", true)
	G.emit("story:free", {"chapter": chapter()})
	save()


func _providers() -> void:
	var ui = G.sys("ui")
	if ui == null or not (ui.get("providers") is Dictionary):
		return
	ui.providers["journal"] = func():
		var Q = G.sys("quests")
		var out: Array = Q.journal() if Q else []
		var B = G.sys("byways")
		return layer.journal_extra() + out + (B.journal() if B else [])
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
	for name in ["travel_notes", "wilds", "trials", "errands", "byways", "windbells"]:
		var s = G.sys(name)
		if s and s.has_method("markers"):
			out.append_array(s.markers())
	return out


## The apprentice chapter owns the wording. Rebuild the note from its
## points, even for an older journey with no saved caption cursor.
func _homeward_lines() -> Array:
	var q = G.sys("quests")
	var out := []
	if not q:
		return out
	var route: Array = q.defs.get("apprentice", {}).get("steps", [])
	for index in route.size():
		var walk: Dictionary = route[index]
		if walk.id != "c_e1_walkBack":
			continue
		var reached: bool = index < int(q.step_index("apprentice")) or q.is_done("apprentice")
		var progress = state().get("quests", {}).get("apprentice", {}).get("vars")
		var heard := 0
		if progress is Dictionary and index == int(q.step_index("apprentice")):
			heard = int(progress.get("heard", 0))
		var points: Array = walk.points
		for i in range(points.size() if reached else clampi(heard, 0, points.size())):
			if points[i].get("line", "") != "":
				out.append([G.t("story.name." + str(points[i].who)), G.t("story.ep1.lead." + str(points[i].line))])
		break
	return out


func _lore() -> Array:
	var out: Array = []
	var fl := flags()
	for id in JOURNAL_NOTES:
		if fl.get(id, false):
			out.append({"id": id, "title": G.t("story.notes.%s.title" % id), "text": G.t("story.notes.%s.text" % id)})
			if id == "majo_named":
				out.back()["exchange"] = _homeward_lines()
	out.append_array(layer.notes())
	for provider in ["travel_notes", "windbells"]:
		var tn = G.sys(provider)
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
	beats.tick(dt)
	flowers.tick(dt)
	layer.tick(dt)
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
