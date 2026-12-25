extends RefCounted
## save: the web's defaultState / defaultSettings fields, the sanitising merge of a stored journey, a write / load round
## trip, a web save imported, and the boot flow: G.restart() → the title → continue back into the journey.
## Everything is written under user://test_save/ (never the player's save).

const TEST_DIR := "user://test_save/"
const SaveSys = preload("res://systems/save/save.gd")
const Lib2 = preload("res://systems/story/client/ep2_lib.gd")

var t
var g
var sv


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	sv = g.sys("save")
	t.ok(sv != null, "save system registered")
	if sv == null:
		return
	_defaults()
	_sanitize()
	await _round_trip()
	_damaged()
	_import()
	await _restart_to_title()
	# Continuing brings back the crowd with its asynchronous rig loads.
	await t.settle_crowds()
	_cleanup()


func _defaults() -> void:
	var web = g.data("core.save", {})
	var ds: Dictionary = SaveSys.default_state()
	var wd = web.get("defaultState") if web is Dictionary else null
	if wd is Dictionary:
		var missing := []
		for k in wd:
			if not ds.has(k):
				missing.append(k)
		t.eq(missing, [], "every web defaultState field is in the client's state")
	t.eq(ds.get("outfit"), "apprentice", "a new journey wears the apprentice's clothes")
	var st: Dictionary = SaveSys.default_settings()
	var wsd = web.get("defaultSettings") if web is Dictionary else null
	if wsd is Dictionary:
		var missing2 := []
		for k in wsd:
			if not st.has(k):
				missing2.append(k)
		t.eq(missing2, [], "every web defaultSettings field is in the client's settings")
	t.ok(st.has("display") and st.has("vsync"), "desktop settings: display, vsync")
	t.ok(st.get("vibration") == true, "older settings default to controller feedback enabled")


func _sanitize() -> void:
	var stored := {"playTime": "oops", "flags": {"majo_named": true}, "quests": {"apprentice": {"state": "active", "step": 3, "vars": {"evaded": 1}}},
		"spells": {"wind": 1}, "story": {"trialLakeEdition": 1}, "selectedSpell": "wind", "outfit": 7}
	var s: Dictionary = SaveSys.sanitize_merge(SaveSys.default_state(), stored)
	t.ok(s.playTime is float and s.playTime == 0.0, "a wrong-typed number falls back to the default")
	t.ok(s.flags.get("majo_named") == true, "flags are kept")
	t.eq(int(s.quests.apprentice.step), 3, "quest progress is kept")
	t.eq(s.story, {"trialLakeEdition": 1}, "fields a system added itself are kept as stored")
	t.eq(s.selectedSpell, "wind", "nullable fields take a stored value")
	t.eq(s.outfit, "apprentice", "a wrong-typed string falls back")
	s = SaveSys.sanitize_merge(SaveSys.default_state(), {"spells": {"wind": 1, "fire": [], "ice": "2"}, "abilities": {"guard": true, "wings": 1, "moon": {}},
		"inventory": {"stardust": 12, "dango": null}, "quests": {"apprentice": {"state": "active", "step": "x"}, "mages": {"step": 2}, "flowers": 3}})
	t.eq([s.spells, s.abilities], [{"wind": 1}, {"guard": true, "wings": true}], "rows of the wrong kind are left out")
	t.eq([s.inventory.stardust, s.inventory.dango], [12.0, SaveSys.default_state().inventory.dango], "a purse of the wrong kind falls back to the first one")
	t.eq(s.quests, {"apprentice": {"state": "active", "step": 0.0, "vars": {}}}, "a quest without a state is none, one without a step begins")
	var set_: Dictionary = SaveSys.sanitize_merge(SaveSys.default_settings(), {"master": "loud", "invertY": true, "keys": {"map": "KeyN"}})
	t.ok(set_.master is float and set_.invertY == true and set_.keys == {"map": "KeyN"}, "settings of the wrong kind fall back, the rest is kept")


func _round_trip() -> void:
	var old_dir: String = sv.dir
	var old_dis: bool = sv.disabled
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	t.ok(not sv.exists(), "no save in the scratch folder")
	sv.reset()
	sv.set_flag("majo_named", true)
	sv.state.quests["apprentice"] = {"state": "active", "step": 4, "vars": {"stars": 2}}
	sv.state["playTime"] = 123.5
	t.ok(sv.write(true), "write")
	t.ok(sv.exists(), "the save is on disk")
	var info: Dictionary = sv.save_info()
	t.ok(absf(float(info.get("play_time", 0.0)) - 123.5) < 0.01 and info.get("player") is Vector3, "the title's save info %s" % info)
	t.ok(absf(float(info.get("hour", -1.0)) - 11.305) < 0.01, "and the hour her journey stands at (%.2f)" % info.get("hour", -1.0))
	sv.reset()
	t.ok(not sv.flag("majo_named"), "reset clears the state")
	t.ok(sv.load_save(), "load")
	t.ok(sv.flag("majo_named") and int(sv.state.quests.apprentice.step) == 4 and int(sv.state.quests.apprentice.vars.stars) == 2,
		"the journey comes back as written")
	var draft := {"outfit": "nightgown", "story": {"ownOutfit": "nightgown"}}
	t.ok(sv._write_text(sv.save_path(), JSON.stringify(draft)), "save a draft choice in the isolated slot")
	t.eq(sv.peek().outfit, "voile", "the preview recognises the former outfit id")
	t.ok(sv.load_save() and sv.state.story.ownOutfit == "voile", "story restores the new key")
	sv.dir = old_dir
	sv.disabled = old_dis
	await t.frames(1)


## The machine stops while the journey is written, or the disk is full: she goes on from the last one that is whole.
func _damaged() -> void:
	var old_dir: String = sv.dir
	var old_dis: bool = sv.disabled
	var path: String = TEST_DIR + SaveSys.SAVE_KEY + ".json"
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	sv.reset()
	for n in [3.0, 4.0]:
		sv.state.inventory["stardust"] = n
		sv.write(true)
	var whole := FileAccess.get_file_as_string(path)
	var bad := {"empty": "", "half": whole.left(whole.length() / 2), "a list": "[1, 2]", "null": "null", "nothing in it": "{}"}
	for how in bad:
		_put(path, bad[how])
		t.ok(not sv.save_info().is_empty(), "%s: the title still has a journey to go on with" % how)
		t.ok(sv.load_save() and sv.older and sv.item_count("stardust") == 3.0, "%s: it is the one before the last write" % how)
	_put(path + ".tmp", whole)
	t.ok(sv.load_save() and sv.item_count("stardust") == 4.0, "a write that only wanted its name is taken up")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	t.ok(sv.load_save() and sv.write(true), "she plays on and saves")
	t.ok(sv.load_save() and not sv.older, "which mends the file")
	t.eq(FileAccess.get_file_as_string(path + ".broken"), "{}", "the unreadable one is kept beside it")
	t.ok(FileAccess.get_file_as_string(path + ".bak").contains("stardust"), "and never takes the place of the good copy")
	# a folder nobody can write to: false, and what stands there stays
	var there := FileAccess.get_file_as_string(path)
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	sv.state.inventory["stardust"] = 9.0
	t.ok(not sv.write(true) and FileAccess.get_file_as_string(path) == there, "a write that fails leaves the last journey as it was")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	t.ok(sv.write(true) and sv.load_save() and sv.item_count("stardust") == 9.0, "and the next one works again")
	sv.erase()
	t.ok(sv.peek() == null, "a journey that is erased leaves no copy behind")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".broken"))
	sv.dir = old_dir
	sv.disabled = old_dis


func _put(path: String, txt: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(txt)
	f.close()


func _import() -> void:
	var old_dir: String = sv.dir
	var old_dis: bool = sv.disabled
	sv.dir = TEST_DIR
	sv.disabled = false
	var web_state := {"flags": {"majo_named": true, "majo_trial_lake": true}, "quests": {"apprentice": {"state": "done", "step": 11, "vars": {}},
		"mages": {"state": "active", "step": 6, "vars": {}}}, "spells": {"wind": 1, "earth": 1}, "playTime": 900}
	web_state.outfit = "nightgown"
	web_state.story = {"ownOutfit": "nightgown"}
	var dump := {SaveSys.SAVE_KEY: JSON.stringify(web_state)}
	var path := TEST_DIR + "web-dump.json"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(dump))
	f.close()
	t.ok(sv.import_web(path), "a web localStorage dump imports")
	t.eq(sv.state.story.ownOutfit, "voile", "a web import also migrates the chosen outfit")
	t.ok(sv.flag("majo_trial_lake") and int(sv.state.quests.mages.step) == 6 and float(sv.state.playTime) == 900.0, "with its flags, quests and play time")
	var w = g.sys("world")
	if w:
		t.ok(w.flooded, "the trial lake comes with it")
		w.set_flooded(false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	sv.dir = old_dir
	sv.disabled = old_dis


## G.restart(): every system is rebuilt, the flow shows the title (--title), Enter continues the scratch save.
func _restart_to_title() -> void:
	# the scratch save from the round trip / import is in TEST_DIR; the rebuilt save system reads from there
	g.params["save-dir"] = TEST_DIR
	g.params["title"] = "1"
	# The next flying lesson can start a clock fade just as the player leaves.
	var beats = g.sys("story").beats
	var fading: bool = beats.hour("night", true) or beats.hour("morning", true)
	t.ok(fading, "there is a story transition to interrupt")
	var said := [false]   # and somebody may be calling out beside her
	(func():
		await Lib2.bark(func(): return true, "c_e2_lesson_bump")
		said[0] = true).call()
	await t.frames(12)
	g.restart()
	await t.frames(2)
	var end := Time.get_ticks_msec() + 120000
	while not (g.booted_ok and g.mode == "title") and Time.get_ticks_msec() < end:
		await t.process_frame
	t.eq(g.mode, "title", "after G.restart() the title comes up")
	sv = g.sys("save")
	var ui = g.sys("ui")
	t.ok(sv != null and sv.dir == TEST_DIR and sv.disabled, "a fresh save system, reading the scratch folder, writing nothing")
	var houses: Array = g.sys("world")._static.values()
	await t.frames(60)
	t.ok(houses.size() > 3 and houses.all(func(n): return is_instance_valid(n) and n is Node3D and n.is_inside_tree()),
		"the houses the start has put up round her stay (%d)" % houses.size())
	if ui:
		t.ok(is_zero_approx(ui.screens.stage.fade_alpha), "an old lesson cannot cover the new title")
		var tries := 0
		while g.mode == "title" and tries < 200:
			tries += 1
			ui.input.press("Enter")
			await t.frames(3)
	end = Time.get_ticks_msec() + 30000
	while not (sv.started and g.mode == "play") and Time.get_ticks_msec() < end:
		await t.process_frame
	t.ok(sv.started and g.mode == "play", "continue starts the journey (mode %s)" % g.mode)
	t.ok(sv.loaded and sv.flag("majo_trial_lake"), "from the stored save")
	for i in 900:
		if said[0]:
			break
		await t.process_frame
	t.ok(said[0], "words called out as she left end with the journey they belong to")
	g.params.erase("title")
	g.params.erase("save-dir")


func _cleanup() -> void:
	var p := ProjectSettings.globalize_path(TEST_DIR)
	var d := DirAccess.open(p)
	if d:
		for f in d.get_files():
			DirAccess.remove_absolute(p.path_join(f))
		DirAccess.remove_absolute(p)
	if sv:
		# the rebuilt save system as a plain boot has it: the default folder, a fresh state, the lake dry
		sv.started = false
		sv.dir = "user://"
		sv.reset()
	g.mode = "play"
