extends RefCounted
## The page must be discoverable, readable and still in the journal once
## the wind dies. Navigate via the public interact rather than calling play.
const Route := preload("res://tests/story/route.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const ID := "c_e1_room"
const LEAF := "c_e1_page"


func _prompt(r, point: Vector3, key: String) -> void:
	await r.place(point)
	await r.f(9)
	var focus = r.g.sys("interact").current
	r.ok(focus != null and focus.prompt.call() == r.g.t("story.prompt." + key), key + " from " + str(point))


func _notes(r) -> Array:
	return r.g.sys("ui").providers.lore.call().filter(func(n): return n.get("id") == LEAF)


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	await r.sv.flow.start_journey("new")
	await r.f(6)
	r.Q.debug_skip_to("apprentice", ID)
	var e = Stage.of(r.S)
	var base: Vector3 = r.S.target(r.S.current())
	var center := base + Vector3(0, 0, 8.25)
	# the house's own windows sit 4.96 m either side of the middle of this wall, 3.22 m wide with their shutters open
	for side: int in [-1, 1]:
		r.ok(absf(2220.0 + side * 4.96 - base.x) > 1.61 + 1.46, "the book window hangs clear of the house's own")
	await r.place(base + Vector3.BACK * 3.2)
	await r.f(9)
	r.eq(r.Q.objective("apprentice", r.S.current()), r.g.t("story.ep1.task.garden"), "the HUD names the rear garden before interaction")
	r.ok(r.S._step_pos(null) == null, "books in the garden cannot be opened through the wall")
	r.ok(not e._shutter(1.0) and not e._shutter(-1.0), "optional shutter marks also belong outside")
	r.ok(r.Q.targets("apprentice")[0].z > center.z + 8.0, "from the study, guide her to the open door")
	for side: int in [-1, 1]:
		await r.place(center + Vector3(3.0 * side, 0, 11.0))
		var turn: Vector3 = r.Q.targets("apprentice")[0]
		r.ok((turn.x - center.x) * side > 9.0 and turn.z > center.z + 8.0, "first corner on her own side of the house")
		await r.place(center + Vector3(10.0 * side, 0, 1.0))
		turn = r.Q.targets("apprentice")[0]
		r.ok((turn.x - center.x) * side > 9.0 and turn.z < base.z, "far corner opens the garden")
	var eye: Vector3 = base + Vector3.FORWARD * 2.10
	await _prompt(r, eye + Vector3.RIGHT, "c_e1_notice")
	await _prompt(r, eye + Vector3.LEFT, "c_e1_scorch")
	await _prompt(r, eye, "c_e1_shelf")
	r.ok(r.Q.targets("apprentice")[0].distance_to(base) < 0.01, "no corner checks for arrivals from the garden")
	r.eq(_notes(r).size(), 0, "no spoiler on a new journey")
	for item in ["page", "shelf", "scorch", "notice", "volumes"]:
		var shot: Dictionary = e.props.close_up(item)
		r.ok(not r.cam.dialogue_blocked(shot.aim, shot.eye), "clear close-up of " + item)
	for side in [-1, 0, 1]:
		var y := 1.36 if side else 1.0
		var point := base + Vector3(side, y, 0)
		var hit: Dictionary = r.P.ray(point + Vector3.FORWARD, point, true)
		r.ok(not hit.is_empty() and hit.position.distance_to(point) > 0.22, "the sill and shutters stop a climb")
	r.inp.sim_tap("interact")
	await r.f(4)
	await r.read(Lesson._task_on(r, "wind"))
	if e.task == "wind":
		await _return_leaf(r, e)
	else:
		r.ok(false, "shelf starts the wind lesson")
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(8)
	r.eq(_notes(r).size(), 0, "a different journey starts with a blank book")
	r.sv.started = false


func _return_leaf(r, e) -> void:
	var p = e.props
	r.ok(p.page_floating(), "the page starts from the shelf")
	r.eq(e._leaf_hint, "pageBehind", "step past the paper into the yard")
	r.ok(not e._shutter(1.0) and not e._shutter(-1.0), "the notice cannot start mid-wind")
	var shelf: Vector3 = p.at("sill")
	var paper: Vector3 = p.at("page")
	await Lesson._gust(r, Lesson._flat_from(paper, paper + paper - shelf, 3.9), paper)
	var spoken: bool = await r.until(func(): return r.S.dialogue.active, 4.0)
	r.ok(spoken and r.sv.flag(LEAF), "rescue marks the leaf before dismissing the line")
	if not spoken:
		return
	r.ok(p.page.visible and p.page.global_position.distance_to(shelf) < 0.005, "the leaf stays beside the lantern")
	var leaf = r.g.sys("ui").screens.dialogue.leaf
	r.ok(leaf.visible and leaf.passage == r.g.t("story.notes.c_e1_page.text"), "a complete page at first sight")
	r.ok(_notes(r).size() == 1 and _notes(r)[0].text == leaf.passage, "the journal holds the identical passage")
	await r.read(func(): return r.step() != ID)
	r.eq(r.step(), "c_e1_tea", "one line as before, with no second gate")
	r.sv.set_flag(LEAF, false)
	r.eq(_notes(r).size(), 1, "an older save past the window can also reread it")
