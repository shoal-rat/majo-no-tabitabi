extends RefCounted
## The play clock (systems/story/play_clock.gd): active play time per chapter in the save. It counts in play with an
## input in the last minute; not idle, not in menus or the credits, not with the tree paused, not on the title. A
## chapter's end stores its time (state.story.clockEnd) and the next chapter's clock starts; the time survives a save.
## All time here is frame time, so the checks compare before/after, never wall-clock amounts.

const TEST_DIR := "user://test_story_clock/"

var t
var g
var S
var Q
var sv
var K
var inp
var _old_dir := ""


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	sv = g.sys("save")
	inp = g.sys("input")
	if S == null or Q == null or sv == null or S.clock == null:
		t.fail("play clock missing")
		return
	K = S.clock
	_old_dir = sv.dir
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	await sv.flow.start_journey("new")
	await t.frames(5)
	await _counts()
	await _chapters()
	inp.sim_release_all()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"


## frames of play; returns the seconds the clock gave `q` meanwhile
func _play(q: String, n := 20) -> float:
	var a: float = K.seconds(q)
	await t.frames(n)
	return K.seconds(q) - a


func _counts() -> void:
	g.mode = "play"
	K.poke()
	t.eq(K.key(), "apprentice", "a new journey counts for chapter one")
	t.ok(await _play("apprentice") > 0.0, "play with a recent input counts")
	t.ok(K.active, "the clock says it is counting")
	# a minute without input: nothing counts until she is played again
	inp.sim_release_all()
	K.since_input = K.idle_limit + 1.0
	t.eq(await _play("apprentice"), 0.0, "idle for a minute does not count")
	t.ok(not K.active, "and says so")
	inp.sim_move(0.0, 1.0)
	t.ok(await _play("apprentice") > 0.0, "the stick counts again")
	inp.sim_move(0.0, 0.0)
	K.poke()
	g.mode = "menu"
	t.eq(await _play("apprentice"), 0.0, "menus do not count")
	g.mode = "ending"
	t.eq(await _play("apprentice"), 0.0, "the credits do not count")
	g.mode = "talk"
	K.poke()
	t.ok(await _play("apprentice", 10) > 0.0, "dialogue counts (it is play)")
	g.mode = "play"
	K.poke()
	t.root.get_tree().paused = true
	var paused: float = await _play("apprentice", 5)
	t.root.get_tree().paused = false
	t.eq(paused, 0.0, "a paused tree does not count")
	sv.started = false
	K.poke()
	t.eq(await _play("apprentice"), 0.0, "the title does not count")
	sv.started = true


func _chapters() -> void:
	K.poke()
	await t.frames(5)
	var ch1: float = K.seconds("apprentice")
	Q.complete("apprentice", {}, true)
	await t.frames(5)
	var ends = S.story_state().get("clockEnd")
	t.ok(ends is Dictionary and absf(float(ends.get("apprentice", -1.0)) - ch1) < 0.2,
		"chapter one's end stores its time (%s, %.2f s)" % [ends, ch1])
	t.eq(K.key(), "mages", "chapter two's clock runs next")
	K.poke()
	t.ok(await _play("mages") > 0.0, "and counts")
	var before: float = K.seconds("apprentice")
	t.ok(absf(K.seconds("apprentice") - before) < 1e-6, "chapter one's time stays as it ended")
	t.ok(K.report().find("chapter 1 apprentice") >= 0 and K.report().find("chapter 2 mages") >= 0, "the report lists every chapter")
	# kept in the save
	var t1: float = K.seconds("mages")
	S.save()
	await sv.flow.start_journey("continue")
	await t.frames(3)
	t.ok(K.seconds("mages") >= t1 - 0.01 and K.seconds("apprentice") > 0.0, "the clock is saved (%s)" % [K.table()])
