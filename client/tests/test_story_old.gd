extends RefCounted
## Saves from before the round-4 story port continue (tests/fixtures/story/, written by main's own code): episode two's
## old 14-step indices move to the same step id in today's 30 steps (web migrateSteps), the counters stay, a finished
## episode two is offered episode three, her own outfit waits through episode three and comes back after it, and an old
## save in the middle of episode two plays on to the end. Each fixture is loaded as the save and continued from the title.

const Route = preload("res://tests/story/route.gd")
const TEST_DIR := "user://test_story_old/"
const FIX := "res://tests/fixtures/story/"
const ROUTE_EP2 := "res://tests/story/route_ep2.gd"

var t
var g
var S
var Q
var P
var sv
var R
var _old_dir := ""


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	sv = g.sys("save")
	if S == null or Q == null or sv == null or P == null:
		t.fail("story systems missing")
		return
	R = Route.new(t)
	_old_dir = sv.dir
	sv.dir = TEST_DIR
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.disabled = false
	await _steps_by_id()
	await _offer_ep3()
	await _plays_on()
	# leave the game quiet for the files that follow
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


## Write fixture `name` as the save (edit: changes to the old state first) and continue the journey from the title.
func _continue(name: String, edit := {}) -> Dictionary:
	var txt := FileAccess.get_file_as_string(FIX + name + ".json")
	var st = JSON.parse_string(txt)
	t.ok(st is Dictionary, "%s: the fixture reads" % name)
	if not (st is Dictionary):
		return {}
	for k in edit:
		st[k] = edit[k]
	st.flags["addenda"] = 1     # the page about what is new has been read (tests/test_addenda.gd)
	sv.erase()
	var f := FileAccess.open(sv.save_path(), FileAccess.WRITE)
	f.store_string(JSON.stringify(st))
	f.close()
	await sv.flow.start_journey("continue")
	await t.frames(10)
	t.ok(sv.loaded, "%s: continue loads the old save" % name)
	return st


func _at(name: String, q: String, sid: String) -> void:
	t.eq("%s/%s" % [R.quest(), R.step()], "%s/%s" % [q, sid], "%s: continues at the same step" % name)
	var m = sv.state.quests.get(q)
	t.ok(m is Dictionary and str(m.get("sid", "")) == sid and int(m.get("step", -1)) == Q.index_of(q, sid),
		"%s: the step is stored by id and today's index (%s)" % [name, m])


func _steps_by_id() -> void:
	await _continue("old-ep1-done")
	await _at("old-ep1-done", "mages", "lake")
	t.eq(S.chapter(), 1, "old-ep1-done: chapter two")
	t.ok(int(S.story_state().get("novelEdition", 0)) == 1, "old-ep1-done: the save is marked moved")
	await _continue("old-ep2-lodge")
	await _at("old-ep2-lodge", "mages", "lodge")
	t.ok(Q.index_of("mages", "lodge") > 6, "old-ep2-lodge: today's index is later than the old one (%d)" % Q.index_of("mages", "lodge"))
	await _continue("old-ep2-course")
	await _at("old-ep2-course", "mages", "course")
	t.eq(int(S.vars().get("rings", 0)), 2, "old-ep2-course: the rings already flown stay")
	var pr = Q.defs.mages.steps[Q.index_of("mages", "course")].get("progress")
	t.ok(pr is Callable and str(pr.call(Q.ctx_of("mages"))) == str([2, 5]), "old-ep2-course: 2 of today's 5 rings")
	# moved once: saved and continued again, it stays where it is
	S.save()
	await sv.flow.start_journey("continue")
	await t.frames(10)
	await _at("old-ep2-course (again)", "mages", "course")
	await _continue("old-ep2-clue")
	await _at("old-ep2-clue", "mages", "clue")


func _offer_ep3() -> void:
	# her own choice (a swimsuit, open after episode two) waits through episode three
	await _continue("old-ep2-done", {"outfit": "swim_a"})
	t.ok(Q.is_done("mages") and sv.flag("majo_finished"), "old-ep2-done: episode two stays done")
	await _at("old-ep2-done", "flowers", "woods")
	t.eq(S.chapter(), 2, "old-ep2-done: chapter three")
	var j: Array = g.sys("ui").providers["journal"].call()
	var ids: Array = []
	for row in j:
		ids.append(str(row.get("id", "")))
	t.ok(ids.has("flowers"), "old-ep2-done: the journal lists episode three (%s)" % [ids])
	await R.until(func(): return P.outfit == "elaina", 8.0)
	t.eq(P.outfit, "elaina", "old-ep2-done: the story dresses her for episode three")
	t.eq(str(S.story_state().get("ownOutfit", "")), "swim_a", "old-ep2-done: her own choice waits in the save")
	# she sets off whenever she likes: the first step is reached like any other
	await R.go(S.anchor("woodEdge"), {"walk": true})
	await R.until(func(): return R.step() != "woods", 6.0)
	t.ok(R.step() != "woods", "old-ep2-done: episode three plays on from the offer (now %s)" % R.step())
	# the end of episode three gives her outfit back and opens free travel
	Q.complete("flowers", {}, true)
	await t.frames(10)
	await R.until(func(): return P.outfit == "swim_a", 8.0)
	t.eq(P.outfit, "swim_a", "old-ep2-done: her own outfit is back after episode three")
	t.eq(str(sv.state.get("outfit", "")), "swim_a", "old-ep2-done: and saved as hers")
	t.ok(sv.flag("story_free") and S.chapter() == 3, "old-ep2-done: free travel after the last chapter")


## An old save in the middle of episode two plays on to the end, and episode three is offered after it.
func _plays_on() -> void:
	if not ResourceLoader.exists(ROUTE_EP2):
		t.fail("route_ep2 missing (%s)" % ROUTE_EP2)
		return
	await _continue("old-ep2-clue")
	var route = load(ROUTE_EP2).new()
	await route.play(R)
	t.ok(Q.is_done("mages") and sv.flag("majo_finished"), "old-ep2-clue: episode two plays on to its end")
	t.ok(sv.flag("majo_brooch"), "old-ep2-clue: with the brooch back")
	await R.until(func(): return R.quest() == "flowers", 6.0)
	t.eq(R.quest(), "flowers", "old-ep2-clue: episode three follows")
