extends RefCounted
## Physical fixtures only. The journey itself still ties the knot via
## the magnet, in test_story_x_ep1. Here also lose and break the load.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Kit := preload("res://systems/story/client/luggage.gd")
const TEST_DIR := "user://test_apprentice_baggage/"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var folder: String = r.sv.dir
	var disabled: bool = r.sv.disabled
	r.sv.dir = TEST_DIR
	r.sv.disabled = false
	r.sv.erase()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to("apprentice", Kit.THREAD)
	var b = Stage.of(r.S)
	r.P.teleport(b.place("c_e1_packFran") + Vector3(-1.3,0,1.8), true)
	await r.f(24)
	var loadout = b.year.luggage
	var p = r.S.layer.kit.props
	var c = r.g.sys("craft")
	var a = p.node(Kit.CASE)
	var stick = p.node(Kit.BROOM)
	r.ok(a is CraftPart and stick is CraftPart, "both fittings are live physics parts")
	if a and stick:
		r.ok(a.mate == stick and stick.mate == a, "either part can lead")
		r.eq(a.mass,9.0,"packed weight")
		r.eq(stick.mass,4.0,"broom weight")
		r.ok(a.visual.has_node("TravelChest"), "the threaded chest uses the travelling model")
		r.eq(stick.get_child_count(),4,"shaft, ferrule, brush and display")
		r.ok(stick.half.z > 0.9 and stick.half.x < 0.2,"thread can reach the end of the handle")
		r.ok(not loadout._can_recall(),"no accidental reset at the start")
		r.eq(r.Q.tracker().objective,r.S.fill(G.t("story.ep1.luggage.start")),"the tracker follows the current input")
		r.ok(r.Q.tracker().keep_open,"a quiet moment keeps the instructions visible")
		for obj in [a,stick]:
			c.set_aim(obj.global_position,obj)
			r.ok(c.grab(obj),"pick up either member")
			r.eq(loadout._step(),"case" if obj == a else "broom","name the part in hand")
			r.ok(not loadout._can_recall(),"a held part is never taken away")
			loadout.tick(0.01)
			c.release(false)
			loadout.tick(0.01)
			r.ok(loadout._can_recall(),"help available on a miss")
		c.drop()
		loadout._recall()
		r.ok(not loadout._can_recall(),"the option retires after a reset")
		a = p.node(Kit.CASE)
		stick = p.node(Kit.BROOM)
		stick.global_position += Vector3.RIGHT * 20.0
		r.eq(loadout._step(),"recall","an out of reach broom has a way back")
		loadout._recall()
		r.ok(not stick.alive and not a.alive,"discard both stale bodies")
		a = p.node(Kit.CASE)
		stick = p.node(Kit.BROOM)
		var history: int = c.rewind.broken.size()
		a.damage(100000.0)
		await r.f(4)
		r.ok(p.node(Kit.CASE) == null and loadout._can_recall(),"the owner can recover a broken case")
		r.eq(c.rewind.broken.size(),history,"no generic spare case left in rewind")
		loadout._recall()
		await r.f(8)
		a = p.node(Kit.CASE)
		stick = p.node(Kit.BROOM)
		r.ok(a and stick and a.mate == stick and stick.mate == a,"bind the returned pair to each other")
		r.eq(r.step(),Kit.THREAD,"a return does not skip the exercise")
		r.ok(not c.tie(a,stick).is_empty(),"the returned pair accepts a knot")
		await r.f(24)
		r.eq(r.step(),Kit.TURN,"the kit watches the new parts")

		if r.step() == Kit.TURN:
			await _departure(r,loadout,p)
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.ok(not loadout._can_recall(),"leave no recall in a new journey")
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false


func _departure(r, loadout, props) -> void:
	var cast = r.g.sys("cast")
	var n = cast.get_npc("fran")
	r.ok(props.node(Kit.CASE) == null and props.node(Kit.BROOM) == null,"the kit releases both movable parts")
	r.ok(loadout.parked.is_visible_in_tree() and not loadout.parcel.is_visible_in_tree(),"one packed load at rest")
	r.ok(loadout.parcel.get_parent() == n.broom,"load inherits the broom transform")
	r.ok(loadout.parcel.has_node("CrossLashing"),"the traveller can see the completed knot")
	var pos: Vector3 = n.pos
	var hot = r.g.sys("interact")
	r.ok(await r.until(func(): return hot.current and hot.current.get("priority",0) >= 8, 2.0),"the flight can be started at the door")
	r.inp.sim_tap("interact")
	await r.f(34)
	r.ok(n.mounted and loadout.parcel.is_visible_in_tree() and not loadout.parked.visible,"only the load on the flying broom is visible")
	var cam = r.g.sys("camera")
	r.ok(cam.showing_pair,"the pupil can watch this tight turn")
	if cam.showing_pair:
		r.inp.sim_look(50.0,0.0)
		await r.f(4)
		r.ok(not cam.showing_pair, "looking away retires the pan")
		await r.f(10)
		r.ok(not cam.cinematic_active, "no forced recapture")
	await r.read(func(): return r.step() == Kit.GLADE)
	r.eq(r.step(), Kit.GLADE,"off to the clover")
	if r.step() != Kit.GLADE:
		return
	await r.f(2)
	r.ok(n.holder.global_position.distance_to(pos) < 0.3,"no jump to the clearing for one frame")
	var group = r.S.layer.kit.companions
	r.ok(group.arriving("fran") and not r.S._step_enabled(),"no farewell at the doorstep")
	var goal: Vector3 = r.S.target(r.S.current())
	r.ok(goal.distance_to(pos) > 10.0, "the route stays visible when its leader is next to the pupil")
	await r.f(89)
	var before: Vector3 = n.pos
	r.ok(before.distance_to(pos) > 1.0 and before.distance_to(goal) > 6.0,"walk from the cottage")
	r.S.save()
	await r.sv.flow.start_journey("continue")
	await r.f(8)
	n = cast.get_npc("fran")
	r.ok(r.sv.loaded and group.arriving("fran") and n.pos.distance_to(before) < 0.68,"continue within a pace of the saved bend")
	await r.until(func(): return group.state("fran").waiting, 6.0)
	r.ok(group.state("fran").waiting,"she waits for a straggler")
	await r.place(goal+Vector3(0,0,-1.7))
	await r.until(func(): return not group.arriving("fran"), 5.0)
	r.ok(n.pos.distance_to(goal) < 0.16 and r.S._step_enabled(),"overtaking is safe and the conversation opens")
	r.ok(not r.S.vars().has(Kit.PATH_KEY),"the saved walk ends at the meeting place")
	await r.checkpoint("the clover before the farewell")
	r.ok(not group.arriving("fran") and r.S._step_enabled(),"a legacy glade save stays at the glade")
