extends RefCounted
## Record solved joints, not the clip skeleton restored after each draw.
## The two flights and the stairs use actual player input and Jolt contacts.
var t
var g
var p
var inp
var o: Vector3
var cam
var motion
var stair := false
var lowest := INF
var seat_checks := false
var grip_frames := 0
var worst_hold := 0.0
var worst_turn := 0.0
var raised := 0
var worst_gap := INF
var samples := 0
var bad := false
var brake := 0.0
var pivot := false
var step_count := 0
var loaded := 0
var step_origin := Vector3.ZERO
var step_width := 0.5
var step_height := 0.18


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _floor_delta(at: Vector3) -> float:
	var z := step_origin.z - at.z
	var step := clampf(1.0 + floorf(z / step_width), 0.0, 9.0)
	return at.y - step_origin.y - step * step_height


func _sample() -> void:
	var pose: ActorPose = p.actor.pose
	var sk := pose.get_skeleton()
	var b := pose._b
	if seat_checks and p.actor._u >= 0.94 and p.actor.upper_state in ["talk_b","wave","listen"]:
		var left := sk.get_bone_global_pose(b.handL).origin
		var head := sk.get_bone_global_pose(b.head)
		worst_hold = maxf(worst_hold, left.distance_to(motion.ride.targets[1]))
		worst_turn = maxf(worst_turn, absf(atan2(head.basis.z.x,head.basis.z.z)))
		var wrist := sk.get_bone_global_pose(b.handR).origin
		if wrist.y > head.origin.y:
			raised += 1
		grip_frames += 1
	var l := sk.get_bone_global_pose(b.kneeL).origin
	var r := sk.get_bone_global_pose(b.kneeR).origin
	bad = bad or not l.is_finite() or not r.is_finite()
	if p.speed > 8.3 and p.sprinting and absf(motion.turn) < 0.1 and p.grounded:
		worst_gap = minf(worst_gap, l.x - r.x)
		samples += 1
	brake = maxf(brake, motion.brake)
	pivot = pivot or (motion._pivot >= 0 and motion._turn_step > 0.25)
	if stair and p.grounded:
		for foot in [b.footL, b.footR]:
			var xf := sk.global_transform * sk.get_bone_global_pose(foot)
			var heel := xf * Vector3(0, -0.119, -0.048)
			var toe := xf * Vector3(0, -0.089, 0.135)
			var gap := minf(_floor_delta(heel), _floor_delta(toe))
			lowest = minf(lowest, gap)
			if absf(gap) < 0.025 and p.speed > 0.2 and p.pos.y > step_origin.y + 0.06 and p.pos.y < step_origin.y + 1.59:
				loaded += 1
		step_count += 1


func _place(local: Vector3, snap := true) -> void:
	inp.sim_release_all()
	if p.on_broom:
		p.dismount_broom("test")
	p.teleport(o + local, snap)
	p.yaw = PI
	cam.set_behind(p.yaw)
	cam.pitch = -0.2
	cam.snap()
	if snap:
		await _ticks(36)


func _run_stop() -> void:
	await _place(Vector3(38, 3, 37))
	inp.sim_down("sprint")
	inp.sim_move(0, 1)
	await _ticks(83)
	inp.sim_move(0, 0)
	inp.sim_up("sprint")
	await _ticks(38)
	print("[cues] sprint samples ", samples, " narrowest knee spacing ", worst_gap, " brake ", brake)
	t.ok(samples > 20 and worst_gap > 0.109 and worst_gap < 0.24, "separate running tracks")
	t.ok(brake > 0.88 and motion.brake < 0.01 and p.speed < 0.01, "transfer weight once on braking")
	await _place(Vector3(0, 18, -38))
	inp.sim_move(0, -0.41)
	await _ticks(33)
	inp.sim_move(0, 0.41)
	await _ticks(51)
	t.ok(pivot and p.grounded and p.actor.pose.support > 0.78, "reverse downhill on a planted foot")
	t.ok(not bad and p.ground_normal.z > 0.17, "hill keeps both articulated legs finite")


func _stairs(x: float, width: float, pace: float) -> void:
	step_width = width
	step_origin = o + Vector3(x, 2, -1)
	for n in 9:
		p._arena._box(Vector3(x, 2, -1.0 - (n + 0.5) * width),
			Vector3(3, (n + 1) * step_height, width), Color.WHITE)
	p._arena._box(Vector3(x, 2, -2.5 - 9 * width), Vector3(3, 9 * step_height, 3), Color.WHITE)
	await _place(Vector3(x, 2.1, 0))
	stair = true
	lowest = INF
	step_count = 0
	loaded = 0
	var slides := 0
	var airborne := 0
	for direction in [1.0, -1.0]:
		inp.sim_move(0, pace * direction)
		for k in 300:
			await t.physics_frame
			if p.on_slide:
				slides += 1
			if not p.grounded:
				airborne += 1
			if (p.pos.z < step_origin.z - 9 * width - 0.85 if direction > 0 else p.pos.z > o.z + 0.5):
				break
		inp.sim_move(0, 0)
		await _ticks(30)
		var dy := 9 * step_height if direction > 0 else 0.0
		t.ok(absf(p.pos.y - step_origin.y - dy) < 0.025, "complete nine steps, direction " + str(direction))
	stair = false
	print("[cues] tread ", width, " samples ", step_count, " contacts ", loaded, " deepest ", lowest, " slides ", slides, " air ", airborne)
	t.ok(slides == 0 and airborne == 0, "no false slide or air state on a nosing")
	t.ok(step_count > 80 and lowest > -0.012, "both ends of each boot clear the riser")
	t.ok(loaded > 15, "low clearance comes from real contacts on the flight of steps")


func _touchdown(x: float, z: float, label: String) -> void:
	var y: float = p.ground_y_at(o.x + x, o.z + z, o.y + 19.0)
	await _place(Vector3(x, y - o.y + 1.75, z), false)
	p.mount_broom()
	p.broom.speed = 0.0
	inp.sim_down("descend")
	for k in 100:
		await t.physics_frame
		if not p.on_broom:
			break
	inp.sim_up("descend")
	var touchdown: bool = p.grounded and not p.on_broom and absf(p.pos.y - y) < 0.205
	await _ticks(28)
	print("[cues] ", label, " at ", p.pos - o, " floor ", y-o.y, " ground ", p.state, " settle ", p.broom.settle)
	t.ok(touchdown and not p._broom_holder.visible, "swept touchdown on " + label)
	t.ok(p.grounded and not p.on_slide and p.actor.pose.support > 0.8, "weight stays on " + label)


func _ride() -> void:
	await _place(Vector3(26, 3, 40))
	inp.sim_tap("broom")
	await _ticks(6)
	t.ok(p.on_broom and p.pos.y - o.y < 2.045 and motion.ride.loading > 0.85, "load before lift")
	await _ticks(51)
	t.ok(p.pos.y > o.y + 2.55 and p.on_broom, "leave the ground from the seated transfer")
	# Talk disables the travel loop. The seated arms must still follow
	# the broom when a standing upper clip replaces the riding twist.
	seat_checks = true
	g.mode = "talk"
	for action in ["wave","listen","talk_b"]:
		p.actor.play(action,{"layer":"upper","restart":true})
		await _ticks(51)
	p.actor.stop("upper")
	await _ticks(18)
	seat_checks = false
	g.mode = "play"
	print("[cues] greeting frames %d, raised %d, brace %.4f, yaw %.2f" % [grip_frames,raised,worst_hold,rad_to_deg(worst_turn)])
	t.ok(grip_frames > 60 and raised >= 9,"a side-saddle greeting leaves the forehand free")
	t.ok(worst_hold < 0.018,"the rear hand stays on the shaft during a reading pause")
	t.ok(worst_turn < 0.62,"the seated speaker faces ahead through the handover")
	p.teleport(o + Vector3(-45, 0.68, 11), false)
	p.broom.speed = 18.0
	p.broom.heading = PI
	p.broom.course = PI
	inp.sim_move(0, 1)
	cam.yaw = 0.72
	await _ticks(6)
	print("[cues] skim intent / head / torso / bank ", p.broom.look, " ", motion.ride.lead, " ", motion.ride.shoulder, " ", p.bank)
	t.ok(p.on_broom and absf(motion.ride.lead) > 0.1 and absf(motion.ride.lead) > absf(motion.ride.shoulder) + 0.04, "head leads the shoulders over water")
	await _ticks(13)
	t.ok(absf(p.bank) > 0.12 and p.broom.skim > 0.2, "bank follows on a low pass")
	await _place(Vector3(38, 7, 45), false)
	p.mount_broom()
	p.broom.speed = 26.0
	p.broom.vy = -9.0
	inp.sim_move(0, 1)
	inp.sim_down("descend")
	var reached := false
	var early := false
	var min_speed := INF
	for k in 155:
		await t.physics_frame
		if p.broom.settle > 0.0:
			reached = true
			min_speed = minf(min_speed, p.broom.speed)
			early = early or p._broom_holder.scale.x < 0.97 or p.broom.vanishing
		if not p.on_broom:
			break
	inp.sim_up("descend")
	print("[cues] touchdown speed ", p.speed, " y ", p.pos.y, " state ", p.state)
	t.ok(reached and not early and min_speed < 5.0, "decelerate with a solid broom until contact")
	t.ok(p.grounded and absf(p.pos.y - o.y - 2.0) < 0.02 and p.speed > 1.0, "handoff keeps forward momentum")
	var here: Vector3 = p.pos
	await _ticks(4)
	t.ok(p.actor.current == "move" and here.distance_to(p.pos) > 0.14, "run immediately through landing")
	inp.sim_move(0, 0)
	await _ticks(30)
	t.ok(not p._broom_holder.visible, "broom vanishes after contact")
	p.mount_broom()
	await _ticks(52)
	inp.sim_down("descend")
	for k in 54:
		await t.physics_frame
		if p.broom.settle > 0.1:
			break
	t.ok(p.broom.settle > 0.0, "second approach begins")
	inp.sim_up("descend")
	inp.sim_down("jump")
	await _ticks(21)
	t.ok(p.on_broom and not p.broom.braking and p.broom.settle == 0.0 and p.pos.y > o.y + 3.0, "climb input interrupts the approach")


func _low_flight() -> void:
	await _place(Vector3(38, 6, 48), false)
	p.mana = 100.0
	p.mount_broom()
	p.broom.speed = 26.0
	p.broom.vy = -9.0
	inp.sim_move(0, 1)
	inp.sim_down("descend")
	inp.sim_down("sprint")
	await _ticks(71)
	t.ok(p.on_broom and p.broom.boosting and p.broom.speed > 20.0, "boost and descend keep the broom out in a low pass")
	t.ok(p.pos.y - o.y > 2.0 and p.pos.y - o.y < 3.2 and p.broom.settle == 0.0, "the pass follows dry land without a touchdown")
	inp.sim_tap("broom")
	await _ticks(5)
	t.ok(p.broom.braking and p.on_broom, "explicit landing still brakes through held boost")
	await _ticks(78)
	t.ok(not p.on_broom and p.grounded, "explicit dismount takes priority")

	# Two openings: a shallow house lip with space behind, then the
	# middle of a solid platform where there is no way round.
	await _place(Vector3(0, 3.8, 16.4), false)
	p.yaw = 0.0
	cam.set_behind(p.yaw)
	cam.pitch = -0.83
	cam.snap()
	p.mount_broom()
	inp.sim_down("jump")
	var close := INF
	var crossed := false
	for k in 85:
		await t.physics_frame
		if k > 6:
			close = minf(close, cam.cam.global_position.distance_to(p.pos + Vector3.UP * 1.16))
		var at: Vector3 = p.pos - o
		crossed = crossed or (at.z >= 15.71 and at.y > 4.45 and at.y < 6.24)
	print("[cues] eave ", p.pos - o, " closest eye ", close)
	t.ok(not crossed and p.pos.y - o.y > 6.4 and p.pos.z - o.z < 15.7, "rise around the outer lip without passing through it")
	t.ok(close > 1.45, "rider stays visible under rafters")
	await _place(Vector3(0, 11.6, 40), false)
	p.mount_broom()
	inp.sim_down("jump")
	await _ticks(46)
	var under: Vector3 = p.pos - o
	t.ok(under.y < 12.5 and absf(under.z - 40.0) < 0.05 and absf(under.x) < 0.05, "do not push under a continuous ceiling")


func _above() -> void:
	await _place(Vector3(38, 0, 48))
	for elevation in [0.24, 0.43, 0.66, 0.78, 0.92, 1.05]:
		cam.pitch = elevation
		cam.snap()
		await _ticks(5)
		var eye: Vector3 = cam.cam.global_position
		var forward: Vector3 = -cam.cam.global_basis.z
		var y := eye.y - float(p.visual_pos.y)
		t.ok(y >= 0.70 and y < 1.4, "free lens stays above the knees on a steep look %.2f (%.2f)" % [elevation, y])
		t.ok(absf(asin(forward.y) - elevation) < 0.033, "raising the lens preserves aim at %.2f" % elevation)
		if elevation > 0.75:
			var chest: Vector3 = cam.cam.to_local(p.visual_pos + Vector3.UP * 1.41)
			t.ok(chest.z < -0.5 and absf(chest.x) > 0.53, "a clear shoulder beside the reticle")
	cam.pitch = -0.18
	await _ticks(115)
	t.ok(absf(cam.dist - 5.2) < 0.125 and p.grounded, "the usual orbit returns on the way down")


func _handoff() -> void:
	await _place(Vector3(38, 4, 33), false)
	p.mount_broom()
	p.broom.speed = 0.0
	await _ticks(30)
	inp.sim_tap("broom")
	await _ticks(2)
	t.ok(p.on_broom and p.broom.braking, "low toggle requests a controlled landing")
	for k in 85:
		if p.broom.settle > 0.95 or not p.on_broom:
			break
		await t.physics_frame
	t.ok(p.on_broom and p.broom.settle > 0.95, "manual approach reaches final step")
	inp.sim_tap("dodge")
	await _ticks(2)
	t.ok(p.grounded and p.dodge_t > 0.27 and p.actor.current == "dodge", "a dodge on touchdown owns the next frame")
	await _ticks(46)


func _spell() -> void:
	await _place(Vector3(41, 3, 22))
	var s = g.sys("spells")
	var data: Dictionary = s.state()
	var old: Dictionary = data.spells.duplicate()
	var old_a: Dictionary = data.abilities.duplicate()
	var sel = s.selected
	s.learn_all()
	s.select("ice")
	inp.sim_down("cast")
	await _ticks(51)
	t.ok(s.charging and motion.charge > 0.65 and motion.grip > 0.95, "weight tracks a real held charge")
	var mana: float = p.mana
	inp.sim_up("cast")
	await _ticks(2)
	t.ok(not s._pending.is_empty(), "release reserved during windup")
	inp.sim_tap("dodge")
	await _ticks(3)
	t.ok(s._pending.is_empty() and not s.charging and p.dodge_t > 0.0, "dodge interrupts before the release frame")
	t.ok(p.mana >= mana - 0.005 and p.actor.upper_state == "", "cancel refunds only the reservation")
	await _ticks(31)
	s.select("fire")
	inp.sim_down("cast")
	await _ticks(65)
	inp.sim_up("cast")
	var kick := 0.0
	for k in 27:
		await t.physics_frame
		kick = maxf(kick, motion.recoil)
	t.ok(kick > 0.75 and motion.recoil < 0.1, "heavy spell kicks then settles")
	s.select("wind")
	inp.sim_down("cast")
	await _ticks(21)
	p.take_damage(2.0)
	await _ticks(4)
	t.ok(not s.charging and p.actor.upper_state in ["hit", "hit_head"], "a hit recovers without the charge loop")
	inp.sim_up("cast")
	await _ticks(58)
	inp.sim_down("attack")
	await _ticks(9)
	t.ok(p.actor.upper_state.begins_with("charm_") and p.actor._uone.dur < 0.25 and motion.recoil == 0.0, "short one-hand attack")
	await _ticks(42)
	inp.sim_up("attack")
	t.ok(motion.focus.amount > 0.98, "chained attacks keep the same focus")
	await _ticks(76)
	t.ok(motion.focus.amount == 0.0, "return to empty hands after recovery")
	inp.sim_down("guard")
	await _ticks(7)
	t.ok(p.guarding, "raise a live guard")
	inp.sim_tap("dodge")
	await _ticks(2)
	inp.sim_up("guard")
	t.ok(not p.guarding and s._guard_h == null, "dodge leaves no invisible guard")
	inp.sim_tap("attack")
	await _ticks(16)
	t.ok(p.actor.upper_state.begins_with("charm_") or s.cooldown("charm") > 0.0, "a tap during dodge reaches the next attack")
	# Let the buffered attack finish in its own arena. An outfit
	# change deliberately carries the wand timing to the next rig.
	await _ticks(76)
	t.ok(motion.focus.amount == 0.0 and p.actor.upper_state == "", "buffered attack returns to empty hands too")
	data.spells = old
	data.abilities = old_a
	data.selectedSpell = sel


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	p = g.sys("player")
	inp = g.sys("input")
	cam = g.sys("camera")
	var mode: String = g.mode
	var outfit: String = p.outfit
	var hp: float = p.hp
	var mana: float = p.mana
	var broom = g.params.get("broom")
	g.params.broom = true
	g.mode = "play"
	o = p.use_arena()
	await p.set_outfit("elaina", true)
	motion = p.actor.pose.motion
	p.actor.pose.modification_processed.connect(_sample)
	await _run_stop()
	await _stairs(38.0, 0.5, 0.42)
	await _stairs(44.0, 0.44, 0.73)
	await _touchdown(38.0, -3.475, "stair lip")
	await _touchdown(0.0, -38.0, "south slope")
	await _ride()
	await _above()
	await _low_flight()
	await _handoff()
	await _spell()
	p.actor.pose.modification_processed.disconnect(_sample)
	inp.sim_release_all()
	p.use_world()
	p.hp = hp
	p.mana = mana
	if broom == null:
		g.params.erase("broom")
	else:
		g.params.broom = broom
	await p.set_outfit(outfit, true)
	g.mode = mode
	await t.settle_crowds()
