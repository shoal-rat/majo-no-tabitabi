extends RefCounted
## Complement the chapter route (which catches the butterfly and steps
## aside) with the quiet route, a cancelled reach, and room to walk.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const STEP := "c_e1_breakdown"


func play_to_ice(r, y) -> void:
	r.Q.debug_skip_to("apprentice",STEP)
	await r.f(9)
	var at: Vector3 = r.S.target(r.S.current())
	await r.place(at+Vector3.RIGHT*1.67)
	var prompt = r.g.sys("interact")
	r.ok(await r.until(func(): return prompt.current != null,3.0),"the sit prompt at the clearing")
	r.inp.sim_tap("interact")
	await r.f(4)
	await r.read(func(): return y._ice.on)
	r.ok(y._ice.on and y.ice_fly.visible, "the butterfly flies after the lines")
	r.ok(r.P.actor.current=="sit_ground" and r.P.actor.pose.seated_grass > 0.99, "she stays on the grass")
	var task: String = r.Q.objective("apprentice", r.S.current())
	r.ok(task.contains("冰蝴蝶") and not task.contains("{"), "the current interaction, with its binding")
	r.ok(r.Q.targets("apprentice").is_empty(), "the stage takes over from the beam")


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	await r.sv.flow.start_journey("new")
	await r.f(8)
	var y = Stage.of(r.S).year
	var p = r.P
	var c = r.g.sys("cast")
	await play_to_ice(r,y)
	if not y._ice.on:
		return
	r.ok(await r.until(func(): return y._ice.t >= 0.96,1.25), "the butterfly reaches her before testing the pose")
	p.actor.skeleton.skeleton_updated.connect(_sample.bind(p.actor),CONNECT_ONE_SHOT)
	await r.f(2)
	r.eq(_coverage,6,"outer skirt above the full width of both knees")
	r.ok(y.ice_fly.position.distance_to(p.talk_mark()+Vector3.UP*0.64)<0.80, "within the seated frame")
	var start: Vector3 = p.pos
	r.inp.sim_down("right")
	await r.wait(0.216)
	r.inp.sim_up("right")
	r.ok(p.actor.current != "sit_ground" and p.pos.distance_to(start)>0.1, "the first movement also stands her up")
	r.ok(await r.until(func(): return not y._ice.on,8.5), "the butterfly can be left alone")
	r.ok(not y.ice_fly.visible and not y._ice.caught, "the quiet route leaves no ice")
	await r.read(func():return y._crown.on)
	r.eq(r.Q.objective("apprentice", r.S.current()), r.g.t("story.ep1.task.crown"), "next prompt replaces the previous one")
	r.ok(y._crown.on and y.crown.visible,"the toss after the melt")
	r.ok(await r.until(func():return y._crown.head,4.0), "wear it by standing still")
	await r.f(5)
	r.eq(str(Stage.of(r.S).lget("ep1_crown")), "worn", "the other crown result is recorded")
	r.ok(y.crown.global_position.distance_to(p.actor.bone_pos("head"))<0.24, "crown follows the head")
	await r.read(func():return y._fire_t>=0.0)
	r.ok(y._fire_t >= 0.0 and not y._crown.head, "a fresh pair of lights")
	r.ok(await r.until(func(): return y._fire_t >= 0.70,0.96), "the second throw is in flight")
	r.ok(y.tricks.juggler and y.tricks.juggle.size()==2, "one hand per flame")
	r.ok(y.fireballs[0].visible and y.fireballs[1].visible, "both visible mid-throw")
	await r.read(func():return y.pair.mark!=null)
	var n = c.get_npc("fran")
	r.ok(await r.until(func(): return y.pair.elapsed >= 0.73,1.05), "the two hands settle")
	r.ok(n.paired and n.actor.current=="kneel" and p.actor.current=="sit_ground","close kneeling marks")
	r.ok(not y.tricks.juggler and y.tricks.juggle.is_empty(), "both hands are released")
	r.ok(not y.fireballs[0].visible and not y.fireballs[1].visible, "a skipped trick leaves no light")
	r.ok(n.actor.reach.R != null and n.actor.reach.L != null,"the two shoulder holds")
	await r.read(func():return r.step()!=STEP)
	await r.f(6)
	r.eq(r.step(),"honest","the dialogue choice leads back to the trial")
	r.ok(not n.paired and not y.pair.mark and n.actor.reach.R == null and n.actor.reach.L == null, "normal cast separation resumes")
	await play_to_ice(r,y)
	r.ok(await r.until(func(): return y._ice.t >= 1.05,1.4), "the butterfly is within reach")
	r.inp.sim_tap("interact")
	r.ok(await r.until(func(): return p.actor.reach.R != null,0.48), "the hand starts rising")
	await r.wait(0.15)
	r.ok(y._ice.caught and p.actor.reach.R != null,"interruption while the hand is raised")
	# A fixed shot (e.g. an unskippable pan on the square) is normally
	# released by its scene. Changing journeys interrupts the owner.
	r.cam.cinematic(p.pos + Vector3(3, 2, 5), p.pos + Vector3.UP, 0.0)
	await r.f(2)
	r.ok(r.cam.cinematic_active, "a held shot before interruption")
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.ok(not r.cam.cinematic_active and r.cam.cam.global_position.distance_to(p.pos) < 10.0,
		"a fresh journey follows its own player, with no blend from a previous scene")
	var old_session: int = r.S.session
	_interrupt_pan(r, old_session)
	await r.f(2)
	r.ok(_returned == -1, "the second shot is still in flight")
	await r.sv.flow.start_journey("new")
	await r.f(3)
	r.ok(_returned == r.S.session and _returned > old_session and not r.cam.cinematic_active,
		"a cancelled pan only wakes its caller after the old scene has expired")
	r.ok(not p._on_grass and not y._ice.fly and not y.tricks.recipient and not y.pair.mark,"reloading releases the rig")
	r.ok(not p.actor.pose._line and not p.actor.pose.attention.is_finite(), "a cancelled catch cannot leave the pupil listening in the next journey")
	r.inp.sim_release_all()
	r.sv.started = false


var _returned := -1


func _interrupt_pan(r, session: int) -> void:
	var focus: Vector3 = r.P.pos + Vector3.UP
	await r.cam.cinematic(focus + Vector3(3, 5, 6), focus, 20.0)
	_returned = r.S.session
	r.ok(_returned != session, "the previous scene will not start a conversation")


var _coverage := 0


## Sample the post-modifier skirt at both knee centres and on either
## side of each patella. The fitted leg surface rises up to 48 mm above
## the joint here. The hem must cover the joint and clear the skin.
func _sample(actor) -> void:
	var sk: Skeleton3D = actor.skeleton
	var panel := sk.get_node("traveller_skirt") as MeshInstance3D
	var skin := panel.skin
	var bones: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var name := skin.get_bind_name(i)
		var b := sk.find_bone(name) if name != "" else skin.get_bind_bone(i)
		bones.append(sk.get_bone_global_pose(b)*skin.get_bind_pose(i) if b >= 0 else Transform3D.IDENTITY)
	var a := panel.mesh.surface_get_arrays(1)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var stride := b.size()/v.size()
	for i in v.size():
		var pos := Vector3.ZERO
		for j in range(i*stride,(i+1)*stride):
			pos += (bones[b[j]]*v[i])*w[j]
		v[i] = pos
	_coverage = 0
	for knee in [actor.pose._b.kneeL,actor.pose._b.kneeR]:
		for offset in [-0.016,0.0,0.016]:
			var p: Vector3 = sk.get_bone_global_pose(knee).origin + Vector3.RIGHT*offset
			var h := INF
			for i in range(0,idx.size(),3):
				var at = Geometry3D.segment_intersects_triangle(p,p+Vector3.UP*0.25,v[idx[i]],v[idx[i+1]],v[idx[i+2]])
				if at != null:
					h = minf(h,at.y-p.y)
			if h > 0.051 and h < 0.17:
				_coverage += 1
