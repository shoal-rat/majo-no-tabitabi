extends RefCounted
## Episode one day four, real chapter lifecycle and an isolated save slot.
const Route := preload("res://tests/story/route.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Hunt := preload("res://systems/story/client/gecko_hunt.gd")
const Bookmark := preload("res://ui/screens/menu/bookmark.gd")
const TEST_DIR := "user://test_gecko_hunt/"
const CHAPTER := "apprentice"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var folder: String = r.sv.dir
	var disabled: bool = r.sv.disabled
	r.sv.dir = TEST_DIR
	r.sv.disabled = false
	r.sv.erase()
	_records(r)
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to(CHAPTER, Hunt.STEP)
	await r.f(9)
	await _faces(t, r)
	var e = Stage.of(r.S)
	var start: Vector3 = r.S.target(r.S.current())
	await r.place(start + Vector3.RIGHT)
	r.ok(not r.S.busy and e.hunt == null, "an older save without the jar still offers it at breakfast")
	r.ok(e.props.breakfast.jar.visible and not e.props.breakfast.dishes.visible, "jar on the table before the task")
	if await Lesson._start(r, Hunt.STEP, Lesson._task_on(r, "geckos")):
		await _round_trip(r, e)
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(10)
	r.ok(not r.S.busy and e.hunt == null and not e.props.garden.active, "new journey clears the hunt")
	r.ok(not Bookmark.page().has("clue"), "no clue from the previous session")
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false


## Cover the three different approaches to the clustering stone on
## day four. Drive the feet all the way from the clearing to a landing.
func _faces(t, r) -> void:
	var p = r.P
	var world = r.g.sys("world")
	var perch := Vector3(2095.05, 28.175, -66.42)
	t.ok(absf(p.ground_y_at(perch.x, perch.z, 30.0) - perch.y) < 0.02, "the gecko and boots use the same stone")
	var front: Dictionary = p.ray(Vector3(2092.895, 26.41, -71), Vector3(2092.895, 26.41, -67))
	t.ok(not front.is_empty() and absf(front.position.z + 68.64) < 0.03, "the overhanging face catches her before her torso enters the rock")
	var old := Vector3(2093.88, 27.79, -67.0)
	var clear: Vector3 = world.clear_room_spawn(p, old)
	t.ok(clear.y > 28.0 and clear.distance_to(old) < 1.0, "old cap over a cleft resumes on the closest stable shelf")
	t.eq(world.clear_room_spawn(p, clear), clear, "a second load leaves the perch alone")
	t.eq(world.clear_room_spawn(p, old + Vector3.UP * 4.0), old + Vector3.UP * 4.0, "flying over the old cap")
	for track in [Vector3(2087.884, 2.744047, -62.23206), Vector3(2092.395, 0.0, -72.65596), Vector3(2094.99, 0.0, -71.05)]:
		p.climb_cd = 0.0
		p.yaw = track.y
		r.cam.set_behind(track.y)
		await r.place(Vector3(track.x, 25, track.z))
		r.inp.sim_move(0, 1)
		var caught := false
		for i in 235:
			await t.physics_frame
			if p.state == "climb":
				caught = true
			elif caught and p.grounded:
				break
		r.inp.sim_move(0, 0)
		await r.f(22)
		t.ok(caught and p.grounded and p.pos.y > 27.45, "up the bevel and onto solid feet from %s" % track)


func _records(r) -> void:
	r.eq(Hunt.TOTAL, Hunt.GARDEN.HOMES.size(), "one place per animal")
	var messy := Hunt.clean({"caught": ["rock", "rock", 4, "barn"], "read": 7, "hint": "rock",
		"darts": {"plank": "10", "wall": 30, "tree": -2, "ghost": 2}, "boardOpen": "false"})
	r.eq(messy.caught, ["rock"], "unique, known animals only")
	r.ok(messy.read == 0 and messy.hint == "", "no hints for caught animals")
	r.ok(messy.darts.plank == 0 and messy.darts.wall == 5 and messy.darts.tree == 0, "bounded fright counts")
	r.ok(not messy.darts.has("ghost") and not messy.boardOpen, "do not trust malformed data")
	r.eq(Hunt.clean(null), Hunt.clean([]), "pre-feature profiles")
	r.eq(Hunt.clean(null), Hunt.clean(Hunt.clean(null)), "round trip even before the first fright")


func _take(r, e, kind: String) -> void:
	var p = e.props
	var i: int = Hunt.index(kind)
	for attempt in 7:
		if not p.geckos[i].free:
			break
		await Lesson._calm(r)
		r.P.teleport(p.gecko_pos(i) + Vector3(0.39,0.2,0.6), true)
		await r.f(22)
		await Lesson._calm(r)
		if r.g.sys("interact").current:
			r.inp.sim_tap("interact")
			await r.f(6)
			if kind != "plank":
				await Lesson._calm(r)
	r.ok(not p.geckos[i].free and not p.geckos[i].node.visible, "caught " + kind)


func _round_trip(r, e) -> void:
	var p = e.props
	var c = r.g.sys("craft")
	var board := Hunt.index("plank")
	r.ok(not p.breakfast.jar.visible, "one jar, now with the player")
	r.ok(r.Q.targets(CHAPTER).is_empty(), "never send her back for the jar")
	r.ok(is_instance_valid(p.plank) and not p.gecko_free(board), "the covered one cannot be taken")
	r.ok(p.plank.is_ancestor_of(p.garden._knot), "the handle belongs to the physical board")
	r.ok(Bookmark.page().caught == 0, "blank label")
	for g in p.geckos:
		r.ok(g.node.visible and g.node.mesh.get_surface_count() == 1, g.kind + ": one visible batch")
		r.ok(g.node.basis.is_conformal() and g.node.basis.determinant() > 0.99, "proper local frame")
	await _take(r, e, "wall")
	await _take(r, e, "roof")
	var here: Vector3 = p.gecko_pos(board) + Vector3(2.4,0,0.4)
	await r.place(here)
	r.eq(Bookmark.page().caught, 2, "first two distinct catches")
	r.ui.open_menu("journal")
	await r.f(9)
	r.ui.input.press("Enter")
	await r.f(8)
	var first := Bookmark.page()
	r.ok(e.hunt.book.read == 1 and not first.clue.is_empty(), "the bookmark accepts a single confirmation")
	r.ui.close_menu()
	await r.f(9)
	r.eq(e.hunt.book.hint, "plank", "help from beside the board stays local")
	r.ok(r.Q.targets(CHAPTER).is_empty(), "a clue is not a map pin")
	await r.checkpoint("two in the jar")
	r.eq(Hunt.STEP, r.step(), "a missing interaction must not advance the hunt")
	if not await r.until(func(): return e.hunt != null and e.task == "geckos", 2.0):
		r.ok(false, "resume away from breakfast")
		return
	r.ok(not p.breakfast.jar.visible, "no second jar after loading")
	r.ok(Bookmark.page().main == first.main and Bookmark.page().caught == 2, "same clue and catches")
	r.ok(not p.geckos[0].free and not p.geckos[1].free and not p.gecko_free(board), "no duplicates or open board")
	e.request_clue()
	r.ok(Bookmark.page().main != first.main and r.Q.targets(CHAPTER).is_empty(), "second clue, still no pin")
	e.request_clue()
	var targets: Array = r.Q.targets(CHAPTER)
	r.ok(targets.size() == 1 and targets[0].distance_to(p.gecko_pos(board)) < 1.0, "requested one marker")
	e.request_clue()
	r.ok(r.Q.targets(CHAPTER).is_empty(), "dismiss the marker")
	for i in 3:
		e.request_clue()
	c.set_aim(p.plank.global_position, p.plank)
	c.grab(p.plank)
	c.set_aim(c.hand() + Vector3(0, 2.5, -3.0))
	await r.f(33)
	r.ok(p.gecko_free(board) and p.garden.opened and e.hunt.book.boardOpen, "lifting the real board is remembered")
	r.ok(e.hunt._point(board) == null, "hands occupied")
	c.release(false)
	c.clear_aim()
	await r.f(42)
	await r.checkpoint("moved the cover")
	r.ok(p.gecko_free(board) and p.gecko_pos(board).distance_to(p.geckos[board].home) > 0.25, "uncovered one stays in sight")
	r.ok(e.hunt.book.read == 3 and r.Q.targets(CHAPTER).size() == 1, "same requested marker on resume")
	await _take(r, e, "tree")
	await _take(r, e, "rock")
	await r.checkpoint("four in the jar")
	r.ok(Bookmark.page().caught == 4 and p.gecko_free(board), "remaining animal still reachable")
	r.ok(p.garden._bed.visible and p.garden._bed.global_position.distance_to(p.gecko_pos(board)) < 0.04, "near the disturbed leaves")
	r.ok(e.hunt.book.hint == "plank", "two more catches do not reroll the clue")
	r.ok(p.geckos.filter(func(g): return g.free).size() == 1, "no respawn")
	await _take(r, e, "plank")
	await r.read(func(): return p.breakfast.jar.visible, 12)
	r.ok(p.breakfast.jar.visible and p.breakfast.exits.size() == 5, "the five are back at Fran's table")
	await r.read(func(): return p.breakfast.clock >= 0.0, 20)
	await r.f(32)
	r.ok(p.breakfast.clock > 0.0 and p.breakfast.lid.position.distance_to(p.breakfast.CAP) > 0.26, "the lid moves only on its line")
	r.ok(p.breakfast.exits.any(func(n): return n.visible and n.position.length() > 0.23), "the first gecko has reached the tabletop")
	await r.read(func(): return r.step() != Hunt.STEP, 24)
	await r.f(6)
	r.ok(p.breakfast.dishes.visible and not p.breakfast.jar.visible and p.breakfast.clock < 0.0, "a clean table after a quick read")
	r.ok(p.breakfast.exits.all(func(n): return not n.visible), "no stray animals")
	r.ok(r.step() == "c_e1_day9" and not r.S.vars().has(Hunt.JAR), "all caught once, next breakfast")
	r.ok(not e.field_note().has("clue") and not Bookmark.page().has("clue"), "normal bookmark")
