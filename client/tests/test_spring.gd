extends RefCounted
## A player may close the game between the two lessons. Load the actual
## disk checkpoint without writing anything else on the way out.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const STEP := "c_e1_spring"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var sv = r.sv
	var old_dir: String = sv.dir
	var old_disabled: bool = sv.disabled
	var here: Vector3 = r.P.pos
	sv.dir = "user://test_spring_%d/" % OS.get_process_id()
	sv.disabled = false
	await sv.flow.start_journey("new")
	await r.f(10)
	r.Q.debug_skip_to("apprentice", STEP)
	await r.f(12)
	await _lesson(r)
	r.inp.sim_release_all()
	# the bottles stay for the ice that comes next, and so does what they stand on (they hung in the air)
	r.Q.debug_skip_to("apprentice", "c_e1_springThaw")
	await r.f(30)
	var year = Stage.of(r.S).year
	for i in 2:
		var bottle = year._bottle(i)
		r.ok(bottle == null or (year.spring_set.visible and year.spring_set.get_child(i).collision_layer == 1), "bottle %d still has its stump" % i)
	await sv.flow.start_journey("new")
	await r.f(9)
	var stumps = Stage.of(r.S).year.spring_set
	r.ok(not stumps.visible and stumps.get_children().all(func(n): return n.collision_layer == 0),
		"the invisible lesson is not a wall in a different season")
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(sv.dir))
	sv.dir = old_dir
	sv.disabled = old_disabled
	sv.started = false
	r.P.teleport(here, true)


func _lesson(r) -> void:
	var b = Stage.of(r.S)
	var y = b.year
	var live := Lesson._task_on(r, "wind")
	if not await Lesson._start(r, STEP, live, Vector3.FORWARD*1.6):
		return
	var c := {"step": {"id": STEP}}
	for i in 2:
		var stump = y.spring_set.get_child(i)
		var prop = y._bottle(i)
		var shape: CylinderShape3D = stump.get_child(0).shape
		r.ok(stump.collision_layer == 1 and absf(stump.global_position.y+shape.height-prop.holder.global_position.y) < 0.002,
			"carafe %d is supported at its real base" % i)
		r.ok(shape.radius >= prop.size.y+prop.size.x*0.45, "the fallen bottle fits on its block")
		r.ok(prop.body.get_node_or_null("Carafe") != null, "folded silk and enamel surface")
	var a: Vector3 = y.bottle_top(0)
	var d: Vector3 = y.bottle_top(1)
	r.eq(b.targets(c), [a], "the pin follows the round bottle")
	r.eq(b.live_objective(STEP), r.g.t("story.ep1.task.bottle"), "show the ground exercise")
	await Lesson._gust(r, d + Vector3.FORWARD*5.7, d)
	await r.f(74)
	r.ok(y._bottle(1).strikes == 1 and b._prec.other == 1 and y._bottle(0).strikes == 0,
		"a gust at the other bottle gives feedback exactly once")
	r.ok(live.call() and int(b.lget("ep1_bottle")) == 0, "the other bottle never passes this task")
	var writes: int = r.sv.writes
	await Lesson._gust(r, a + Vector3.FORWARD*5.7, a)
	await r.until(func(): return int(b.lget("ep1_bottle")) == 1, 3.0)
	r.ok(r.sv.writes > writes and r.sv.exists(), "save as soon as the pupil's bottle stands")
	await Lesson._settle(r, STEP, "wind")
	r.eq(b.targets(c), [d], "second exercise shows the fluted bottle")
	await r.sv.flow.start_journey("continue")
	await r.f(12)
	r.ok(r.sv.loaded and r.step() == STEP and int(b.lget("ep1_bottle")) == 1, "resume from disk during the fly-by")
	if await Lesson._start(r, STEP, live, Vector3.FORWARD*1.6):
		r.eq(b.targets(c), [y.bottle_top(1)], "keep the second target on re-entry")
		r.eq(b.live_objective(STEP), r.g.t("story.ep1.task.bottlePass"), "do not require another standing shot")
		r.eq(y.pass_speed, 0.0, "still require an actual moving cast")
