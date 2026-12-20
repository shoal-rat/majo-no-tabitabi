extends RefCounted
## Exercise both sides of the timber and reload halfway, with the
## first and last branches cut in a different order than their ids.
const Route := preload("res://tests/story/route.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Log := preload("res://systems/story/client/cottage_windfall.gd")
const STEP := "c_e1_day29"
const TEST_DIR := "user://test_apprentice_windfall/"
const CHAPTER := "apprentice"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var folder: String = r.sv.dir
	var disabled: bool = r.sv.disabled
	r.sv.dir = TEST_DIR
	r.sv.disabled = false
	r.sv.erase()
	for bad in [null, {}, "all", -1, 16, 1.2, true]:
		r.eq(Log.saved_bits({Log.PAGE:bad}), 0, "discard unknown or malformed marks")
	r.eq(Log.saved_bits({Log.PAGE:9.0}), 9, "exact integer survives a JSON round trip")
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to(CHAPTER, STEP)
	await r.f(12)
	var b = Stage.of(r.S)
	var tree = b.props.windfall
	var trunk: Node3D = tree.root
	r.ok(trunk.visible and tree.wood.collision_layer == 1, "a walkable physical log during the drill")
	r.eq(trunk.get_node("Birch").mesh.get_surface_count(), 1, "the bark and sawn ends share one surface")
	for i in tree.branches.size():
		var n: Node3D = tree.branches[i].node
		if i not in Log.MARKED:
			r.ok(not n.has_node("Charcoal"), "no mark on a spare branch")
			continue
		var m: Mesh = n.get_node("Charcoal").mesh
		r.eq(m.get_surface_count(), 1, "one draw per movable branch")
		var rows := m.surface_get_arrays(0)
		for side: int in [-1,1]:
			var ink := 0
			for j in m.surface_get_array_len(0):
				if rows[Mesh.ARRAY_VERTEX][j].z * side > 0.125 and rows[Mesh.ARRAY_NORMAL][j].z * side > 0.9:
					ink += 1
			r.ok(ink >= 8, "visible crossed brush strokes on side %d" % side)
	if await Lesson._start(r, STEP, Lesson._task_on(r, "drill")):
		await _round_trip(r, tree, b)
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.ok(not trunk.visible and tree.wood.collision_layer == 0, "no invisible obstacle before the lesson")
	for branch in tree.branches:
		r.ok(not branch.cut and branch.node.position.is_equal_approx(branch.start), "restore the full branch transform")
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false


func _aim(r, tree, i: int, side: float) -> void:
	var b: Dictionary = tree.branches[i]
	var tip: Vector3 = b.node.to_global(Log.CENTRE)
	var at: Vector3 = tree.root.to_global(Vector3(b.start.x,0,side*5.0))
	await Lesson._gust(r,at,tip)
	await Lesson._settle(r, STEP,"drill")


func _round_trip(r, tree, stage) -> void:
	var tip: Vector3 = tree.branches[0].node.to_global(Log.CENTRE)
	var f: Vector3 = tree.root.global_basis.z
	r.eq(tree.judge(tip-f*18.0,f,false), "weak", "not enough reach")
	r.eq(tree.judge(tip+f*1.1,-f,false), "strong", "too close to the bark")
	r.eq(tree.judge(tip+f*5.0,f,false), "aim", "cannot cut behind the caster")
	await _aim(r, tree,1,-1.0)
	r.eq(tree.count(), 0, "a spare branch springs back")
	await _aim(r, tree,6,1.0)
	await _aim(r, tree,0,-1.0)
	r.eq(tree.mask, 9, "the outer two were cut")
	await r.checkpoint("two marked branches")
	r.eq(tree.mask, 9, "restore which branches, not just how many")
	r.eq(tree.count(), 2, "resume two of four")
	for i in [0,6]:
		var b: Dictionary = tree.branches[i]
		r.ok(b.node.transform.is_equal_approx(b.landing), "the cut twig remains on the ground")
	if not await r.until(func(): return stage.task == "drill", 4.0):
		r.ok(false, "resume from the firing position without a walk back")
		return
	await _aim(r,tree,3,-1.0)
	await _aim(r,tree,2,1.0)
	await r.read(func(): return r.step() != STEP)
	r.ok(r.step() != STEP and tree.count() == 4, "the final two finish the exercise")
	r.ok(not r.g.sys("spells").wind_focus.is_valid(), "no reticle override after the drill")
