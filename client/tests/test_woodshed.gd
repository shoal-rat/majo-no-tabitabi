extends RefCounted
## Physical shelter, winter puzzle and a reload while away from the porch.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Store := preload("res://systems/story/client/wood_store.gd")
const STEP := "c_e1_eave"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var sv = r.sv
	var old_dir: String = sv.dir
	var old_disabled: bool = sv.disabled
	var here: Vector3 = r.P.pos
	sv.dir = "user://test_woodshed_%d/" % OS.get_process_id()
	sv.disabled = false
	await sv.flow.start_journey("new")
	await r.f(9)
	var b = Stage.of(r.S)
	var room: Node3D = b.props.shelter
	r.ok(room and room.is_visible_in_tree(), "the woodshed exists before the winter term")
	if room:
		await _support(r, room)
		r.Q.debug_skip_to("apprentice", STEP)
		await r.f(12)
		await _roof(r, b)
		r.Q.debug_skip_to("apprentice", "c_e1_chase")     # past the ice on the path: spring
		await r.f(12)
		r.ok(room == b.props.shelter and room.is_visible_in_tree() and not b.year.roof.is_visible_in_tree(),
			"the timber stays when the thaw takes the drifts away")
	r.inp.sim_release_all()
	await sv.flow.start_journey("new")
	await r.f(9)
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(sv.dir))
	sv.dir = old_dir
	sv.disabled = old_disabled
	sv.started = false
	r.P.teleport(here, true)


func _support(r, room: Node3D) -> void:
	var p = r.P
	var c := room.global_position
	await r.place(c + Vector3(3.0, 0, 0))
	for z: float in [-2.27, 0, 2.67]:
		for x: float in [-0.39, 0.04, 0.76]:
			var y: float = p.ground_y_at(c.x + x, c.z + z, c.y + 3.48)
			r.ok(absf(y - c.y - Store.MID - x * tan(Store.pitch)) < 0.014, "raked boards support feet (%s, %s)" % [x, z])
		var probe := c + Vector3(0, 0.93, z)
		var hit: Dictionary = p.ray(probe + Vector3.RIGHT * 2.0, probe)
		r.ok(hit and hit.collider.name == "Woodshed" and absf(hit.position.x - c.x - 0.50) < 0.04, "walking into course %s" % z)
	p.teleport(c + Vector3(0.0, 0.028, 0), false)
	Store.recover(room, p)
	r.ok(p.pos.x > c.x + 1.50 and p.pos.y < c.y + 0.1, "an older save inside the stack can step clear (%s)" % p.pos)
	var on_top := c + Store.CENTRE
	p.teleport(on_top, false)
	Store.recover(room, p)
	r.ok(p.pos.distance_to(on_top) < 0.01, "spare a player on the roof")
	await r.place(c + Vector3(3.0, 0, 0))


func _roof(r, b) -> void:
	var y = b.year.roof
	var live := func(): return y.active and not r.S.dialogue.active
	if not await Lesson._start(r, STEP, live):
		return
	var kp = b.kit_props()
	var mid: Vector3 = kp.center(y.EAVE[1])
	for id in y.EAVE + y.EAVE_ICE:
		r.ok(kp.node(id).get_child_count() == 0 and kp.precise(id) and kp.center(id).is_finite(),
			"a wind sensor is not a white bead over the boards")
	var ice_x: float = kp.center(y.EAVE_ICE[1]).x
	var c := {"step":{"id":STEP}}
	r.eq(b.targets(c).size(),3,"three unbroken crests")
	await Lesson._gust(r, Vector3(ice_x + 5.9,mid.y,mid.z), mid,0.25)
	r.ok(await r.until(func(): return r.S.dialogue.active,2.4),"a lost tooth gets a reply")
	r.ok(not y.runs[1].on and y.drops == 1, "one gust clears boards and drops the adjacent thin tooth")
	var mask: int = y.mask
	var count: int = y.left()
	var before: Vector3 = r.P.pos
	await r.sv.flow.start_journey("continue")
	await r.f(15)
	r.ok(r.sv.loaded and r.step() == STEP and await r.until(live,3.0),"reload from the field, not the porch")
	r.ok(y.mask == mask and y.drops == 1 and not y.runs[1].on and y.runs[1].landed.visible, "the middle pack stays down")
	r.ok(r.P.pos.distance_to(before) < 0.6,"stand by the snowbank")
	r.ok(not b.targets(c).has(mid) and b.targets(c).size() == count,"only the remaining runs are marked")
	var deep: Vector3 = kp.center(y.EAVE[2])
	for i in 3:
		if y.left() == 0 or r.step() != STEP:
			break
		await Lesson._settle_eave(r,STEP)
		var aim: Vector3 = deep if y.runs[2].on else kp.center(y.EAVE[0])
		var at: Vector3 = deep + Vector3(4.3,0,-2.7) if y.runs[2].on else aim + Vector3(8,0,0)
		await Lesson._gust(r,at,aim,0.25)
		await r.f(10)
	await r.read(func(): return r.step() != STEP)
	r.eq(r.step(),"c_e1_winterThaw","after all three runs, the ice in front of the door")
	r.eq(int(b.lget("ep1_eave")),1,"the ending remembers the icicle before the reload")
