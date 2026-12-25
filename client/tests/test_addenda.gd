extends RefCounted
## 补记 (systems/onboarding/addenda.gd, ui/screens/menu/addenda.gd): a journal from before the land grew gets its page once, in
## a quiet moment after its first load: never over a talk, never in danger, never before she has left home. It stays the first
## of the lore, and every entry rings the nearest place of its kind on the map. A journey that begins now has no such page.
## The journals are those of test_story_old and one with both episodes finished; saves in user://test_addenda/ only.

const Addenda := preload("res://systems/onboarding/addenda.gd")
const Page := preload("res://ui/screens/menu/addenda.gd")
const TEST_DIR := "user://test_addenda/"
const FIX := "res://tests/fixtures/story/"

var t
var g
var sv
var ui
var P
var O


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	sv = g.sys("save")
	ui = g.sys("ui")
	P = g.sys("player")
	O = g.sys("onboarding")
	var old_dir: String = sv.dir
	sv.dir = TEST_DIR
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.disabled = false
	await _begins_now()
	await _from_before("old-ep1-done", {})
	await _from_before("old-ep2-course", {})
	await _from_before("old-ep2-done", {})
	await _from_before("old-ep2-done", {"flowers": true}, {"story_free": true})
	await _waits()
	_words()
	await _marks()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"


func _open() -> bool:
	return ui.menu_open


## Seconds of the game, as its frames count them.
func _until(cond: Callable, sec: float) -> void:
	var spent := 0.0
	while spent < sec and not cond.call():
		await t.frames()
		spent += t.root.get_process_delta_time()


func _wait(sec: float) -> void:
	await _until(func(): return false, sec)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await t.frames(2)


## What is in its way.
func _why() -> String:
	var S = g.sys("story")
	return "" if _open() else " (mode %s, busy %s: story %s, talk %s, step %s, card %s, danger %.1f, flag %d)" % [g.mode, O._busy(),
		S.busy, S.dialogue.active, S.current_id(), O.s.cur, O._danger_t, Addenda.flag()]


func _shut() -> void:
	if _open():
		await _key(KEY_ESCAPE)
		await _until(func(): return not _open(), 3.0)
	t.ok(not _open(), "Esc closes the journal")
	await t.frames(30)


## A state as an older build wrote it. finished: these quests are done as well.
func _load(name: String, finished: Dictionary, flags := {}) -> void:
	var st: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIX + name + ".json"))
	for q: String in finished:
		st.quests[q] = {"state": "done", "step": 40, "vars": {}}
	st.flags.merge(flags, true)
	sv.erase()
	var f := FileAccess.open(sv.save_path(), FileAccess.WRITE)
	f.store_string(JSON.stringify(st))
	f.close()
	await sv.flow.start_journey("continue")
	await t.frames(5)


func _begins_now() -> void:
	await sv.flow.start_journey("new")
	await t.frames(10)
	t.eq(Addenda.flag(), -1, "a journey that begins now knows nothing else")
	O.addenda.tick(60.0, true)
	t.ok(not _open() and Page.rows().is_empty(), "and has no such page")


func _from_before(name: String, finished: Dictionary, flags := {}) -> void:
	var tag := name + ("" if finished.is_empty() else " and episode three")
	await _load(name, finished, flags)
	t.eq(Addenda.flag(), 0, tag + ": not shown yet")
	await _until(_open, 40.0)
	t.ok(_open(), tag + ": the page opens by itself" + _why())
	if not _open():
		return
	var menu = ui.scr("menu")
	var J = menu.panes.journal
	t.eq("%s/%s" % [menu.cur, J.mode], "journal/lore", tag + ": at the lore")
	t.eq(str(J.data[J.nav.i].get("addenda", "?")), "", tag + ": on the page itself")
	t.eq(Addenda.flag(), 1, tag + ": and is noted as shown")
	var n := 0
	for q in J.data:
		n += int(q.has("addenda"))
	t.eq(n, Addenda.IDS.size() + 1, tag + ": seven entries under it")
	await _shut()
	O.addenda.tick(60.0, true)
	t.ok(not _open(), tag + ": once")
	sv.write(true)
	await sv.flow.start_journey("continue")
	await t.frames(5)
	O.addenda.tick(60.0, true)
	t.ok(not _open() and not Page.rows().is_empty(), tag + ": and only to be looked up the next time")


## Nothing opens while somebody talks, while danger is near, or before she has left home.
func _waits() -> void:
	await _load("old-ep1-done", {}, {"addenda": 1})
	sv.set_flag("addenda", 0)
	O.addenda.tick(3.0, true)
	O.addenda.tick(3.0, false)
	O.addenda.tick(3.0, true)
	t.ok(not _open(), "a word or a foe in between: the quiet is counted anew")
	O._danger_t = 6.0
	await _wait(5.0)
	t.ok(not _open(), "not while danger is near")
	O._danger_t = 0.0
	g.mode = "talk"
	await _wait(5.0)
	t.ok(not _open(), "not over a talk")
	g.mode = "play"
	var Q = g.sys("quests")
	var was: Dictionary = sv.state.quests.duplicate(true)
	sv.flags().erase("majo_named")
	sv.state.quests.erase("apprentice")
	t.ok(not Addenda.has() or Q.is_done("apprentice"), "not before she has left home")
	sv.state.quests = was
	sv.flags()["majo_named"] = true
	await _until(_open, 12.0)
	t.ok(_open(), "then it opens" + _why())
	await _shut()


func _words() -> void:
	for id: String in Addenda.IDS:
		var e: Dictionary = Addenda.entry(id)
		for k: String in ["title", "short", "text"]:
			t.ok(str(e[k]) != "" and not str(e[k]).contains("addenda.") and not str(e[k]).contains("{"), "%s: %s reads (%s)" % [id, k, e[k]])
		t.ok(e.at is Vector2 and str(e.where) != "" and not str(e.where).contains("{"), "%s: says where (%s)" % [id, e.where])
	# the way there, by the compass of her map (north is -z)
	var here := Vector2(P.pos.x, P.pos.z)
	for c: Array in [[Vector2(0, -400), "北", "400"], [Vector2(400, 0), "东", "400"], [Vector2(-900, 900), "西南", "1300"]]:
		var s: String = Addenda._where({"at": here + c[0], "name": ""})
		t.ok(s.contains(c[1] + "边") and s.contains(c[2]), "%s from her: %s" % [c[0], s])
	# a land she has seen is no longer the nearest new one; all seen, there is none
	var R = g.sys("regions")
	var first: Vector2 = Addenda.nearest("lands").at
	for row in R.rows:
		if Vector2(row.centre[0], row.centre[1]) == first:
			R.state(str(row.id)).seen = true
	t.ok(Addenda.nearest("lands").at != first, "a land she has seen makes room for the next")
	for row in R.rows:
		R.state(str(row.id)).seen = true
	var none: Dictionary = Addenda.entry("lands")
	t.ok(none.at == null and none.where == "" and none.text == g.t("addenda.lands.all"), "all seen: the entry says so")
	for row in R.rows:
		R.state(str(row.id)).seen = false


## Enter on an entry, by the keyboard: her map, the place in the middle and ringed.
func _marks() -> void:
	ui.open_menu("journal")
	var menu = ui.scr("menu")
	var J = menu.panes.journal
	J.open_addenda()
	await t.frames(3)
	for i in Addenda.IDS.size():
		J.nav.set_i(i + 1)
		var q: Dictionary = J.data[i + 1]
		await t.frames(2)
		await _key(KEY_ENTER)
		await _until(func(): return menu.cur == "map", 3.0)
		t.eq(menu.cur, "map", "%s: Enter turns to the map" % q.addenda)
		t.ok(menu.panes.map._target.is_equal_approx(q.at), "%s: ringed at %s" % [q.addenda, q.at])
		menu.select("journal")
		J.open_addenda()
		await t.frames(2)
	menu.panes.map.pin_at(Vector2.INF)
	await _shut()
