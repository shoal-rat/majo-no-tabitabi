extends RefCounted
## Check the final modifier pose, not the restored Jump_Loop sample returned after drawing.
var _p
var _wall := 0.0
var _samples := 0
var _bad := false
var _gap := 0.0
var _over := 0.0


func _read_pose() -> void:
	var a: Actor = _p.actor
	var sk := a.skeleton
	var motion = _p.climb_pose
	if _p.state != "climb" or _p.climb.kind == "mantle" or motion._grip < 1.0:
		return
	for i in 4:
		if motion.planted[i] == 0:
			continue
		var bone: int = a.pose._b[["handR", "handL", "footR", "footL"][i]]
		var xform := sk.get_bone_global_pose(bone)
		var world := sk.global_transform * xform.origin
		_bad = _bad or not xform.is_finite()
		var residual: float = world.distance_to(motion.target[i])
		_gap = maxf(_gap, residual)
		_over = maxf(_over, world.x - _wall)
		_samples += 1


func _place(t, cam, p: Vector3, yaw: float) -> void:
	_p.teleport(p)
	_p.yaw = yaw
	cam.set_behind(yaw)
	cam.snap()
	for i in 20:
		await t.physics_frame


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	_p = g.sys("player")
	var cam = g.sys("camera")
	var input = g.sys("input")
	var o: Vector3 = _p.use_arena()
	var mode: String = g.mode
	g.mode = "play"
	_wall = o.x + 25.0
	var pose: ActorPose = _p.actor.pose
	var wand := pose._held[0]
	var motion = _p.climb_pose
	var story := {"w": 0.0, "target": Vector3.ONE}
	pose.reach.L = story
	await _place(t, cam, o + Vector3(23.2, 2, 0), PI / 2)
	pose.modification_processed.connect(_read_pose)
	input.sim_move(0, 1)
	for i in 68:
		await t.physics_frame
	t.ok(_p.state == "climb" and pose.climbing == motion, "the wall owns the pose while climbing")
	t.ok(wand != null and not wand.visible, "the wand is stowed")
	var phases := 0
	var stable := true
	var supports := 0
	for i in 35:
		var old: PackedVector3Array = motion.target.duplicate()
		var mask: PackedByteArray = motion.planted.duplicate()
		await t.physics_frame
		phases |= int(motion.planted[0]) + 2 * int(motion.planted[1])
		for j in 4:
			if mask[j] and motion.planted[j]:
				supports += 1
				stable = stable and old[j] == motion.target[j]
				stable = stable and absf(_wall - motion.target[j].x - (motion.WRIST if j < 2 else motion.SOLE)) < 0.002
	t.ok(phases == 3 and supports > 38, "both diagonal pairs support the ascent")
	t.ok(stable, "each planted anchor stays on the same point of the measured wall")
	input.sim_move(0, 0)
	for i in 13:
		await t.physics_frame
	var held: PackedVector3Array = motion.target.duplicate()
	for i in 21:
		await t.physics_frame
	t.ok(held == motion.target, "a pause settles the swing and holds all four contacts")
	var before: Vector3 = _p.pos
	input.sim_move(1, 0)
	for i in 32:
		await t.physics_frame
	t.ok(absf(_p.pos.z - before.z) > 0.75 and absf(_p.pos.y - before.y) < 0.02, "lateral traverse")
	input.sim_move(0, -1)
	for i in 18:
		await t.physics_frame
	t.ok(_p.pos.y < before.y - 0.45 and _p.state == "climb", "descent stays on the wall")
	print("[wall] planted bones %d, largest requested-to-solved distance %.4f m" % [_samples, _gap])
	t.ok(_samples >= 20 and not _bad and _over <= 0.002, "the final wrists and ankles stay finite and outside the wall")
	t.ok(_gap < 0.045, "planted limbs reach the wall within the visual interpolation allowance")
	input.sim_move(0, 1)
	var edge := false
	var pressed := false
	for i in 330:
		await t.physics_frame
		if _p.state == "climb" and _p.climb.kind == "mantle":
			edge = true
			if motion.planted[0] and motion.planted[1]:
				pressed = absf(motion.target[0].y - o.y - 8.028) < 0.004 and not wand.visible
		if edge and _p.state == "ground":
			break
	t.ok(pressed, "both palms brace over the lip before release")
	t.ok(edge and _p.state == "ground" and _p.pos.y > o.y + 7.98, "step completes on the upper platform")
	t.ok(not wand.visible and not pose.climbing, "the climb releases empty hands on the ledge")
	t.ok(pose.reach.L == story, "climbing never replaces a dialogue reach target")
	pose.reach.L = null
	pose.modification_processed.disconnect(_read_pose)
	input.sim_release_all()
	wand.hide()
	await _place(t, cam, o + Vector3(-12, 2, 13.9), PI)
	input.sim_move(0, 1)
	for i in 60:
		await t.physics_frame
	t.ok(_p.state == "climb" and _p.climb.kind == "ladder", "a wall on a second axis uses the same solver")
	var start_y: float = _p.pos.y
	input.sim_move(0, 0)
	input.sim_down("jump")
	for i in 24:
		await t.physics_frame
	input.sim_release_all()
	t.ok(absf(_p.pos.y - start_y - Climb.JUMP) < 0.04, "integrated wall jump reaches the configured height")
	t.ok(motion._hop == 0.0 and motion.planted.has(1), "jump catches the next hold")
	_p.teleport(o + Vector3(0, 2, 0))
	t.ok(not wand.visible and not pose.climbing, "teleport releases the grip and respects a previously hidden prop")
	t.ok(pose.motion.grip == 0.0, "no hidden grip remains after teleport")
	await _p.set_outfit("elaina", true)
	var coat: Actor = _p.actor
	# A short lip is an immediate vault. A taller wall at the lake must first support
	# a wet hold without sending the player straight back to the swim state.
	_p._arena._box(Vector3(-41, -4, 0), Vector3(2, 8, 6), Color.GRAY)
	await _place(t, cam, o + Vector3(-44, 0, 0), PI / 2)
	t.eq(_p.state, "swim", "wet grip approach starts in deep water")
	input.sim_move(0, 1)
	var wet := false
	for i in 100:
		await t.physics_frame
		if _p.state == "climb":
			wet = true
			break
	input.sim_move(0, 0)
	for i in 18:
		await t.physics_frame
	t.ok(wet and _p.state == "climb" and _p.pos.y > _p.water_surface_at(_p.pos.x, _p.pos.z) - 0.3,
			"a grip from water stays above the re-entry threshold during a hold")
	var expected := 3 if g.quality.get("name") == "low" else 4
	var tucked := coat._climb_panels.size() == expected
	var trim := coat.skeleton.get_node_or_null("GarmentRelief") as MeshInstance3D
	t.ok(not trim if expected == 3 else trim in coat._climb_panels, "raised trim joins the same wall fold when enabled")
	for panel in coat._climb_panels:
		tucked = tucked and panel.get_blend_shape_value(1) > 0.99
	t.ok(tucked, "all coat surfaces lift together on the cliff")
	input.sim_release_all()
	_p.teleport(o + Vector3(0, 2, 0))
	for i in 20:
		await t.physics_frame
	var released := true
	for panel in coat._climb_panels:
		released = released and panel.get_blend_shape_value(1) < 0.01
	t.ok(released, "the long coat returns to its walking state")
	await _p.set_outfit("apprentice", true)
	_p.use_world()
	g.mode = mode
	await t.settle_crowds()
