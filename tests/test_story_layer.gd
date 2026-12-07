extends RefCounted
## The client story layer (systems/story/layer.gd, data/story/): the chapter list and its links, the sample step
## c_sampleRest inserted after episode three's meadow (switched on with layer.force, as --story_sample does), its place,
## prompt, objective and dialogue, a save on it, and a save on it continued after the step is switched off (it resumes
## at the web step after it); the story's weather cues by step; the free-travel journal entry and note.

const Route = preload("res://tests/story/route.gd")
const Layer = preload("res://systems/story/layer.gd")
const TEST_DIR := "user://test_story_layer/"

var t
var g
var S
var Q
var sv
var R
var _old_dir := ""


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	sv = g.sys("save")
	if S == null or Q == null or sv == null or S.layer == null:
		t.fail("story layer missing")
		return
	R = Route.new(t)
	_old_dir = sv.dir
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	await sv.flow.start_journey("new")
	await t.frames(10)
	_chapters()
	await _sample()
	_cues()
	await _free()
	# leave the game quiet for the files that follow
	Layer.force.erase("story_sample")
	Q.rebuild()
	g.sys("input").sim_release_all()
	var cam = g.sys("camera")
	if cam:
		cam.release()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"


func _ids(q: String) -> Array:
	var out: Array = []
	for st in Q.defs[q].steps:
		out.append(str(st.id))
	return out


func _chapters() -> void:
	t.eq(Layer.chapter_list(), ["apprentice", "mages", "flowers"], "three chapters, in order")
	t.eq(Layer.next_quest("apprentice"), "mages", "chapter one leads to two")
	t.eq(Layer.next_quest("mages"), "flowers", "chapter two leads to three")
	t.ok(Layer.is_last("flowers") and not Layer.is_last("mages"), "episode three is the last chapter today")
	t.eq(S.chapter(), 0, "a new journey is in chapter one")
	t.ok(not _ids("flowers").has("c_sampleRest"), "the sample step is off without its switch")
	_folders()


## Per-chapter folders (data/story/<dir>/, data/locales_client/<file>.json): the folders are found in name order, lists
## are joined and ids are added (Layer._join), so each chapter's writers own their own files.
func _folders() -> void:
	var dirs := Layer.chapter_dirs()
	t.ok(dirs.has("ep1") and dirs.has("ep2") and dirs.has("ep3"), "chapter folders ep1-ep3 are found")
	var sorted := dirs.duplicate()
	sorted.sort()
	t.eq(dirs, sorted, "chapter folders come in name order")
	var into := {"inserts": [{"quest": "a"}], "c_x": {"x": 1}, "note": "base"}
	Layer._join(into, {"inserts": [{"quest": "b"}], "c_y": {"x": 2}, "note": "part"}, "test")
	t.eq(into["inserts"].size(), 2, "lists under the same key are joined")
	t.ok(into.has("c_x") and into.has("c_y"), "ids from both files are kept")
	t.ok(g.raw("story.dlg.client.c_folderProbe") == null, "no stray probe text in the chapter text files")
	# web people placed at client steps (cast.step_homes, from data/story/<epN>/cast.json): exact quest.step only
	var C = g.sys("cast")
	if C != null:
		var active = Q.tracked_id()
		C.step_homes["mother"] = {"%s.c_probeStep" % active: "c_probeAnchor"}
		t.eq(C.homes("c_probeStep").get("mother"), "c_probeAnchor", "a chapter can place a web person at its own step")
		t.ok(C.homes("c_otherStep").get("mother") != "c_probeAnchor", "only the exact quest.step moves her")
		C.step_homes.erase("mother")
	var UI = g.sys("ui")
	if UI != null:
		t.eq(UI.portrait_of("c_noSuchSpeaker"), "", "an unknown speaker has no portrait (chapter folders searched)")


func _sample() -> void:
	Layer.force["story_sample"] = true
	Q.rebuild()
	var ids := _ids("flowers")
	var at := ids.find("c_sampleRest")
	# chapter folders may insert their own steps around it, so only its order against the web steps is fixed
	t.ok(at > 0 and ids.find("meadow") < at and ids.find("girl") > at, "the sample step sits after meadow and before girl (%s)" % [ids])
	var next_id: String = ids[at + 1] if at >= 0 and at + 1 < ids.size() else "girl"
	var stone: Vector3 = S.anchor("c_sampleStone")
	t.ok(is_finite(stone.x) and absf(stone.x - -1351.5) < 0.01 and absf(stone.z - 236.0) < 0.01, "its place resolves (%s)" % stone)
	t.ok(absf(stone.y - S.ground(stone.x, stone.z)) < 0.5, "on the ground (%s)" % stone.y)
	var key := "story.quests.flowers.steps.c_sampleRest"
	t.ok(g.t(key) != key, "its objective has text")
	t.ok(g.t("story.prompt.c_sit") != "story.prompt.c_sit", "its prompt has text")
	t.ok(g.raw("story.dlg.client.c_sampleRest") is Array, "its dialogue is client locale data")
	Q.debug_skip_to("flowers", "c_sampleRest")
	await t.frames(5)
	t.eq(R.step(), "c_sampleRest", "the journey can stand on it")
	await R.checkpoint("sample step")
	await R.talk("c_sampleRest")
	t.eq(R.step(), next_id, "it plays and the next step in the list follows")
	# a save made on the sample step, continued once the step is gone, resumes at the web step after it
	Q.debug_skip_to("flowers", "c_sampleRest")
	await t.frames(5)
	S.save()
	Layer.force.erase("story_sample")
	Q.rebuild()
	await sv.flow.start_journey("continue")
	await t.frames(10)
	var plain := _ids("flowers")
	var resume_id: String = plain[plain.find("meadow") + 1]
	t.eq("%s/%s" % [R.quest(), R.step()], "flowers/" + resume_id, "without the step a save on it resumes after meadow, its anchor")
	t.ok(not _ids("flowers").has("c_sampleRest"), "and the list is the web's again")


func _cues() -> void:
	var c: Array = S.layer.weather_cue("rain")
	t.eq(c.size(), 4, "the rain step has a story weather cue (%s)" % [c])
	t.ok(S.layer.weather_cue("lake").is_empty() or S.layer.weather_cue("lake").size() == 4, "steps without a row fall back to the weather system")


func _free() -> void:
	var j: Array = g.sys("ui").providers["journal"].call()
	t.ok(j.filter(func(r): return str(r.get("id", "")) == "free").is_empty(), "no free-travel entry before the end")
	var heard := [false]
	g.on("story:free", func(_e = null): heard[0] = true)
	S.free_travel()
	await t.frames(2)
	t.ok(sv.flag("story_free") and heard[0], "free travel is a saved flag and an event")
	j = g.sys("ui").providers["journal"].call()
	var free: Array = j.filter(func(r): return str(r.get("id", "")) == "free")
	t.ok(free.size() == 1 and str(free[0].title) == g.t("story.quests.free.title") and g.t("story.quests.free.title") != "story.quests.free.title",
		"the journal says so (%s)" % [free])
	var lore: Array = g.sys("ui").providers["lore"].call()
	t.ok(not lore.filter(func(r): return str(r.get("id", "")) == "story_free").is_empty(), "with a note")
