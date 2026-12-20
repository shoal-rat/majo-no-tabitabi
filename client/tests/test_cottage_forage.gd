extends RefCounted
## Books, clues, stage objects and partial saves all refer to the same
## three specimens. A mistaken identification cannot poison a save.
const Route := preload("res://tests/story/route.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Forage := preload("res://systems/story/client/cottage_forage.gd")
const Bookmark := preload("res://ui/screens/menu/bookmark.gd")
const TEST_DIR := "user://test_apprentice_pressings/"
const CHAPTER := "apprentice"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var folder: String = r.sv.dir
	var disabled: bool = r.sv.disabled
	r.sv.dir = TEST_DIR
	r.sv.disabled = false
	r.sv.erase()
	var fixed := Forage.clean({"basket": {"lily": true, "garlic": true, "unknown": true, "chick": 1.0},
		"seen": ["sorrel"], "pin": "garlic"})
	r.eq(fixed.basket.keys(), ["garlic"], "only positively identified edible ids")
	r.ok(fixed.pin == "" and fixed.seen.is_empty(), "ignore a stale pin or an invalid page")
	r.eq(Forage.clean(null).basket.size(), 0, "an older save starts empty")
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to(CHAPTER, Forage.STEP)
	await r.f(12)
	var b = Stage.of(r.S)
	var p = b.props
	r.ok(b.forage == null and p.folio.visible, "no auto-play until the reader opens the book")
	r.ok(p.folio.get_node("Pressings").mesh.get_surface_count() == 1, "one opaque model for the study desk")
	var samples := {}
	for id in p.plant_ids():
		var n: Node3D = p.plants[id].node
		var mesh: Mesh = n.get_node("WildLeaves").mesh
		r.ok(n.has_meta("grass_hold") and n.visible, id + " has its own grass clearing")
		r.eq(mesh.get_surface_count(), 1, id + " uses one draw for all petals and foliage")
		samples[mesh.surface_get_array_len(0)] = true
	r.ok(samples.size() >= 4, "distinct botanic structures")
	if await Lesson._start(r, Forage.STEP, Lesson._task_on(r, "greens")):
		await _round_trip(r, b)
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.ok(b.forage == null and not r.S.busy and not p.folio.visible, "no activity from last journey")
	r.ok(not Bookmark.page().has("pressed"), "no old leaves on a new page")
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false


func _pick(r, stage, id: String) -> void:
	var p = stage.props
	await r.place(p.plant_pos(id) + Vector3(0.10, 0.02, 0.05))
	await r.f(5)
	r.inp.sim_tap("interact")
	await r.f(5)
	r.ok(r.S.dialogue.active, id + " can be examined")
	await r.read(func(): return not r.S.dialogue.active, 12)
	await r.f(3)


func _round_trip(r, b) -> void:
	var p = b.props
	r.eq(Bookmark.page().caught, 0, "an empty sketchbook")
	await _pick(r, b, "arum")
	r.ok(p.plant_there("arum") and b.forage.page.seen.has("arum"), "a look-alike can be re-examined")
	await _pick(r, b, "garlic")
	r.ok(not p.plant_there("garlic") and Bookmark.page().caught == 1, "the first plant goes in the basket")
	r.ui.open_menu("journal")
	await r.f(7)
	r.ui.input.press("Enter")
	await r.f(7)
	r.ui.close_menu()
	await r.f(6)
	r.eq(b.forage.page.pin, "sorrel", "voluntary help from the journal")
	r.eq(r.Q.targets(CHAPTER), [p.plant_pos("sorrel")], "a single live target")
	await r.checkpoint("one leaf, a look-alike and a bookmark")
	if not await r.until(func(): return b.forage != null and b.task == "greens", 4.0):
		r.ok(false, "load straight back into the clearing")
		return
	r.ok(not p.plant_there("garlic") and p.plant_there("arum"), "restore only unpicked specimens")
	r.eq(Bookmark.page().caught, 1, "stable count on reload")
	r.eq(b.forage.page.pin, "sorrel", "resume the marked leaf")
	await _pick(r, b, "sorrel")
	r.eq(b.forage.page.pin, "", "remove the marker after gathering")
	r.eq(Bookmark.page().caught, 2, "two different leaves")
	await _pick(r, b, "chick")
	await r.read(func(): return r.step() != Forage.STEP, 24)
	r.ok(r.step() == "c_e1_day22" and not r.S.vars().has(Forage.PAGE), "no repeated harvest after the last reply")
