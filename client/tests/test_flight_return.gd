extends RefCounted
## The normal save remains a dry fallback. Only a guided high pass may
## resume airborne. This is a material round trip through the save loader.
const Route := preload("res://tests/story/route.gd")
const Flight := preload("res://systems/story/kit/flight_return.gd")
const START := "c_e1_chaseRun"
const QID := "apprentice"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var p = r.P
	var base: Vector3 = p.pos
	var sv = r.sv
	var dir: String = sv.dir
	var disabled: bool = sv.disabled
	sv.dir = "user://test_follow_%s/" % str(OS.get_process_id())
	sv.disabled = false
	await sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to(QID, START)
	await r.f(9)
	var kit = r.S.layer.kit
	var route: PackedVector3Array = kit._pts
	r.eq(route.size(),37,"every turn in the lesson")
	if route.size() == 37:
		_marks(r,kit.trail)
		await _flight(r,route)
	sv.erase()
	sv.dir = dir
	sv.disabled = disabled
	await sv.flow.start_journey("new")
	await r.f(10)
	r.sv.started = false
	r.inp.sim_release_all()
	p.teleport(base,true)


func _marks(r,trail) -> void:
	r.ok(trail and trail.count > 0,"draw the air lesson")
	if not trail:
		return
	var points := PackedVector3Array([Vector3(0,0,20),Vector3(0,100,20),Vector3(135,103,28)])
	var layout: Dictionary = trail.layout(points,Vector3.ZERO,true,8)
	var at := 0
	var ok := true
	var last := Vector3.ZERO
	for i in layout.frames.size():
		var frame: Transform3D = layout.frames[i]
		if frame.origin.distance_to(last) < 0.5 or frame.basis.determinant() < 0.99:
			ok = false
		last = frame.origin
		if layout.tags[i].b < 0.99:
			continue
		ok = ok and at < 3 and frame.origin.is_equal_approx(points[at])
		if at < 2:
			ok = ok and frame.basis.z.normalized().dot((points[at+1]-points[at]).normalized()) > 0.998
		at += 1
	r.ok(layout.frames.size() <= 8 and ok and at == 3,
		"preserve each turn and the vertical climb within the instance budget")
	var flat: Dictionary = trail.layout(PackedVector3Array([Vector3(0,0,9)]),Vector3.ZERO,false,7)
	r.ok(flat.frames.size() == 7 and flat.tags[0].a != flat.tags[1].a and
		flat.frames[0].origin.x * flat.frames[1].origin.x < 0.0, "alternating boots within budget")


func _hands(r) -> void:
	var n = r.g.sys("cast").get_npc("fran")
	r.ok(n.actor and n.flight and n.actor.pose.passenger,"leader has her own saddle")
	if not n.actor or not n.flight or not n.actor.pose.passenger:
		return
	var pose = n.actor.pose
	var sk = n.actor.skeleton
	var ride = pose.passenger
	var sample := {"n":0, "worst":0.0}
	var watch := func() -> void:
		if ride.weight > 0.99:
			sample.n += 1
			for i in 2:
				var hand: int = pose._b.handL if i else pose._b.handR
				var wrist: Vector3 = sk.get_bone_global_pose(hand).origin
				sample.worst = maxf(sample.worst,wrist.distance_to(ride.targets[i]))
	pose.modification_processed.connect(watch)
	await r.f(21)
	n.flight.gaze = 1.0
	n.flight.bank = -0.66
	n.flight.pitch = -0.3
	n.flight.dip = 1.0
	await r.f(2)
	n.flight.stop = 1.0
	n.flight.gaze = -1.0
	n.flight.bank = 0.65
	n.flight.pitch = 0.42
	await r.f(2)
	pose.modification_processed.disconnect(watch)
	print("[lesson] saddle samples ",sample.n," largest fitted wrist error (m) ",sample.worst)
	r.ok(sample.n >= 4 and sample.worst < 0.008,"both wrists follow the handle in a bank and a stop")


func _flight(r,pts: PackedVector3Array) -> void:
	var p = r.P
	var sv = r.sv
	var k = r.S.layer.kit
	var turn := pts[12]
	var ground := Vector3(turn.x, p.ground_y_at(turn.x,turn.z,turn.y),turn.z)
	# On foot she can go to the right tree, but she has to take off.
	p.teleport(pts[0],true)
	await r.f(9)
	r.eq(int(k._v.get("next",0)),0,"walking underneath a low gate cannot advance a flight")
	await _hands(r)
	var first_save: int = sv.writes
	p.teleport(pts[0],false)
	if not p.on_broom:
		p.mount_broom()
	await r.f(6)
	r.eq(int(k._v.get("next",0)),1,"first flying mark")
	r.ok(sv.writes > first_save,"make a quiet checkpoint before the first turn")
	# by the marks that are shown, three ahead at most
	for i in [3, 6, 9]:
		p.teleport(pts[i],false)
		await r.f(5)
	p.teleport(turn+Vector3.UP*2.35,false)
	p.broom.heading = -1.05
	await r.f(5)
	r.eq(int(k._v.get("next",0)),13,"the return over the forest")
	var resume: Vector3 = p.pos
	var heading: float = p.broom.heading
	r.ok(sv.write(true),"save in mid-air")
	var stored: Dictionary = sv.peek()
	var vars: Dictionary = stored.quests[QID].vars
	r.ok(stored.player.y < resume.y-15.0 and vars.get(Flight.KEY) is Dictionary,
		"keep the ground save, with a separate height hint")
	await sv.flow.start_journey("continue")
	await r.f(10)
	r.ok(p.on_broom and absf(p.pos.y-resume.y) < 0.06 and absf(angle_difference(heading,p.yaw)) < 0.02,
		"hover in place at the saved heading, no rebound or second launch")
	r.eq(int(k._v.get("next",0)),13,"a resume earns no mark")
	r.ok(p.safe.y < p.pos.y-12.0,"never turn a hovering character into an airborne respawn")
	p.dismount_broom("start")
	p.teleport(ground,true)
	await r.f(9)
	r.ok(sv.write(true),"record a deliberate landing")
	await sv.flow.start_journey("continue")
	await r.f(10)
	r.ok(not p.on_broom and p.pos.y < resume.y-12.0,"walking saves stay on foot")
	var st = r.S.current()
	var v: Dictionary = k._v.duplicate(true)
	v.erase(Flight.KEY)
	sv.state.abilities["broom"] = false
	r.ok(not Flight.restore(p,v,st,pts) and not p.on_broom,"a return never grants a broom")
	sv.state.abilities["broom"] = true
	var invalid := v.duplicate(true)
	invalid[Flight.KEY] = {"height":turn.y+210.0,"heading":0.0}
	r.ok(not Flight.restore(p,invalid,st,pts) and not p.on_broom,"ignore a height far from the lesson")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.134,0.93,0.134)
	shape.shape = box
	wall.add_child(shape)
	wall.position = turn+Vector3(0.02,0.44,-1.035)
	G.world_root.add_child(wall)
	await r.f(3)
	r.ok(not p.resume_hover(turn.y,0.0) and not p.on_broom,"a post beside the bristles blocks a resume")
	wall.position = turn+Vector3.UP*1.1
	await r.f(3)
	r.ok(not p.resume_hover(turn.y,0.0) and not p.on_broom,"a post through the rider blocks a resume")
	wall.queue_free()
	await r.f(3)
	r.ok(Flight.restore(p,v,st,pts) and p.on_broom and absf(p.pos.y-turn.y)<0.08,
		"an old high-pass save rejoins the same turn")
	v.kit_step = START
	v[Flight.KEY] = {"height":turn.y,"heading":p.yaw}
	k.own({"id":"next"},v)
	r.ok(not v.has(Flight.KEY) and not v.has("next"),"another lesson inherits neither the mark nor the altitude")
