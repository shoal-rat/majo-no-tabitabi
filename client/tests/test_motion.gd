extends RefCounted
## Sample the modifier result before the skeleton restores the source clip.
const Book := preload("res://systems/spells/book.gd")
const TOE := Vector3(0, -0.084, 0.133)
var _a: Actor
var _feet := PackedVector3Array()
var _drift := 0.0
var _lean := Vector2(INF, -INF)
var _still := false
var _fit := false
var _fingers := Vector2(INF, 0.0)
var _thumb := false
var _up := 0.0
var _down := 0.0
var _clear := INF
var _outside := INF
var _separation := 0.0
var _tip := Vector3.INF
var _channel_samples := 0
var _channel_clear := INF
var _jump := 0.0
var _walking := false
var _step_peak := 0.0
var _stride_seen := false
var _strike := 0.0
var _aim := 0.0
var _peak := 0.0
var _bad := false
var _riding := 0
var _seat_error := 0.0


func _sample() -> void:
	var sk := _a.skeleton
	var m := _a.pose
	var b := m._b
	var hand := sk.get_bone_global_pose(b.handR)
	var hip := sk.get_bone_global_pose(b.hips)
	var axis := (hand.basis * (m._held_b[0] - m._held_a[0])).normalized()
	_bad = _bad or not hand.is_finite() or not hip.is_finite()
	var ride = m.motion.ride
	if ride.weight > 0.999 and _a.current in ["sit_broom", "broom_boost"]:
		_riding |= 1 if _a.current == "sit_broom" else 2
		_seat_error = maxf(_seat_error, hand.origin.distance_to(ride.targets[0]))
		_seat_error = maxf(_seat_error, sk.get_bone_global_pose(b.handL).origin.distance_to(ride.targets[1]))
	if _a.upper_state == "cast_channel" and m.motion.channel > 0.89 and m._holding(0):
		_channel_samples += 1
		var point := sk.get_bone_global_pose(b.handL).origin
		var contact := Geometry3D.get_closest_point_to_segment(point, hand * m._held_a[0], hand * m._held_b[0])
		_channel_clear = minf(_channel_clear, point.distance_to(contact))
	if _walking:
		var end := hand * m._held_b[0]
		if _tip.is_finite():
			_step_peak = maxf(_step_peak, end.distance_to(_tip))
		_tip = end
		_stride_seen = _stride_seen or m.motion.stride > 0.92
	if _fit or _still:
		# Measure the solved pose, including any sleeve or body corrections.
		var left := sk.get_bone_global_pose(b.handL).origin
		_outside = minf(_outside, minf(hip.origin.x - hand.origin.x, left.x - hip.origin.x))
		_separation = maxf(_separation, hand.origin.y - left.y)
		for index in m._hbL:
			if index < 0:
				continue
			var pt := sk.get_bone_global_pose(index).origin
			var near := Geometry3D.get_closest_point_to_segment(pt, hand * m._held_a[0], hand * m._held_b[0])
			_clear = minf(_clear, near.distance_to(pt))
	if _fit:
		_fit = false
		_fingers = Vector2(INF, 0)
		var inv := hand.affine_inverse()
		var thumb := inv * sk.get_bone_global_pose(m._hbR[6]).origin
		_thumb = thumb.x > m._held_a[0].x and thumb.y < m._held_a[0].y
		for i in 4:
			var first := 7 + i * 3
			var prev := inv * sk.get_bone_global_pose(m._hbR[first]).origin
			var closest := INF
			for j in [1, 2]:
				var next := inv * sk.get_bone_global_pose(m._hbR[first + j]).origin
				var pts := Geometry3D.get_closest_points_between_segments(prev, next, m._held_a[0], m._held_b[0])
				closest = minf(closest, pts[0].distance_to(pts[1]))
				prev = next
			_fingers.x = minf(_fingers.x, closest)
			_fingers.y = maxf(_fingers.y, closest)
	if _still:
		var end := hand * m._held_b[0]
		if _tip.is_finite():
			_jump = maxf(_jump, end.distance_to(_tip))
		_tip = end
		_lean.x = minf(_lean.x, hip.origin.x)
		_lean.y = maxf(_lean.y, hip.origin.x)
		_up = maxf(_up, axis.y)
		_down = minf(_down, axis.y)
		for i in 2:
			var point := sk.global_transform * (sk.get_bone_global_pose(b.footL if i == 0 else b.footR) * TOE)
			if _feet.size() <= i:
				_feet.append(point)
			_drift = maxf(_drift, point.distance_to(_feet[i]))
	if m.motion.strike > _strike:
		_strike = m.motion.strike
		_aim = axis.z
	_peak = maxf(_peak, m.motion.concentration)


func _ticks(t, n: int) -> void:
	for i in n:
		await t.physics_frame


## Use the same joint segments as the skinned mesh regression, and
## measure every tick of the blend where the two loose hands meet.
func _check_gestures(t) -> void:
	var probe = load("res://tests/test_clip.gd").new()
	probe._hsk = _a.skeleton
	_a.skeleton.skeleton_updated.connect(probe._hsnap)
	var g = t.root.get_node("G")
	var prior: String = g.mode
	# Exercise the play layer and the dialogue path (travel motion is
	# inactive there). The latter is the pose in c_e1_door.
	for mode in ["play", "talk"]:
		g.mode = mode
		for state in ["listen", "shy", "talk", "talk_b"]:
			_a.stop("upper", 0.1)
			await _ticks(t, 26)
			_a.play(state, {"restart": true, "layer": "upper"})
			var closest := INF
			var samples := 0
			var span := 0.0
			var soft := Vector2.ZERO
			var thumb := true
			var relaxed := true
			var out := Vector3(INF, 0.0, -INF)      # the resting hands from the hips (m): least aside, most up or down, most ahead
			var balance := Vector2(INF, -INF)
			var speakers := true
			var bend := 0.0
			for i in 70:
				await t.physics_frame
				closest = minf(closest, probe._hand_gap())
				if i < 25 or _a.upper_state != state or _a.pose._holding(0):
					continue
				samples += 1
				# Read the final post-IK pose, after the wide sleeve and skirt pass.
				var gp: Array = probe._hgp
				var m := _a.pose
				var hip: Vector3 = gp[m._b.hips].origin
				if state == "listen":
					var shift: float = gp[m._b.neck].origin.z - hip.z
					balance.x = minf(balance.x, shift)
					balance.y = maxf(balance.y, shift)
					span += absf(gp[m._b.handL].origin.x - gp[m._b.handR].origin.x)
				for right in [true, false]:
					var hb := m._hbR if right else m._hbL
					var h: Vector3 = gp[hb[0]].origin
					var e: Vector3 = gp[m._b.foreR if right else m._b.foreL].origin
					var f: Vector3 = gp[hb[10]].origin
					if state == "listen":
						var shoulder: Vector3 = gp[m._b.armR if right else m._b.armL].origin
						soft[0 if right else 1] += rad_to_deg((e - shoulder).angle_to(h - e))
						var web := Geometry3D.get_closest_points_between_segments(gp[hb[5]].origin,
							gp[hb[6]].origin.lerp(gp[hb[5]].origin, -0.8), gp[hb[7]].origin, gp[hb[8]].origin)
						thumb = thumb and web[0].distance_to(web[1]) > 0.017 and web[0].distance_to(web[1]) < 0.034
					bend = maxf(bend, rad_to_deg((h - e).angle_to(f - h)))
					if state == "shy":
						continue
					var active: bool = state == ("talk" if right else "talk_b")
					var d := h - hip
					if active:
						speakers = speakers and d.y > 0.055 and d.z > 0.14
					else:
						out = Vector3(minf(out.x, d.x * (-1.0 if right else 1.0)), maxf(out.y, absf(d.y)), maxf(out.z, d.z))
						# The satchel takes the place beside her right hip: over the travelling coat that hand rests just before it.
						var ahead := 0.215 if right and _a.asset_id == "char_elaina" else 0.19
						relaxed = relaxed and absf(d.y) < 0.11 and d.z < ahead and d.x * (-1.0 if right else 1.0) > 0.14
						relaxed = relaxed and f.y < h.y - 0.02 and (gp[hb[12]].origin - h).length() > 0.085
			var tag: String = "%s %s %s" % [_a.asset_id, mode, state]
			print("[motion] ", tag, " resting hands from the hips (m) ", out, " gap (m) ", closest, " max wrist bend (deg) ", bend, " frames ", samples)
			if state == "listen" and samples > 0:
				soft /= samples
				span /= samples
				print("[motion] ", tag, " wrist span (m) ", span, ", elbow flexion (deg) ", soft)
				t.ok(span < 0.521 and soft.x > 18 and soft.y > 18 and soft.x < 60 and soft.y < 60,
					tag + " hands hang close with two soft elbows")
				t.ok(balance.x > -0.01 and balance.y < 0.045, tag + " listener balances above the hips")
				t.ok(thumb, tag + " thumb rests beside the index without gripping")
			t.ok(closest >= 0.012, tag + " keeps fingers apart throughout the gesture")
			t.ok(samples > 8 and bend < 40.0, tag + " keeps the palm in line with the forearm")
			if state == "shy":
				t.ok(closest < 0.25, tag + " still folds both hands together")
			else:
				t.ok(relaxed and speakers, tag + " lowers open hands beside the hips except the speaking hand")
	g.mode = prior
	_a.skeleton.skeleton_updated.disconnect(probe._hsnap)
	_a.stop("upper", 0.1)


## A combat flag alone no longer draws the wand. Raise it through the
## real one-hand channel and return to the ready stance before measuring.
func _ready_hand(t, p) -> void:
	p.play_action("cast_channel", {"face_aim": false})
	await _ticks(t, 16)
	_a.stop("upper", 0.1)


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var p = g.sys("player")
	var spells = g.sys("spells")
	var combat = g.sys("combat")
	# Hold the live combat flag steady without spawning a moving foe in the fitting room.
	var live: bool = combat.is_physics_processing()
	var prior: bool = combat.in_combat
	combat.set_physics_process(false)
	combat.in_combat = false
	var mode: String = g.mode
	var outfit: String = p.outfit
	g.mode = "play"
	g.params["broom"] = true
	var origin: Vector3 = p.use_arena()
	p.teleport(origin + Vector3(0, 1, 0))
	for id in ["apprentice", "swim_a", "swim_b", "voile", "elaina"]:
		combat.in_combat = false
		var change: bool = id == "elaina"
		var standing := 0.0
		var planted := {}
		if change:
			await _ticks(t, 26)
			standing = _a.pose.stand
			planted = _a.pose.w.duplicate()
		await p.set_outfit(id, true)
		_a = p.actor
		if change:
			t.ok(standing > 0.9 and is_equal_approx(_a.pose.stand, standing) and _a.pose.w == planted,
				"changing clothes keeps the first frame clear and the same weight over the feet")
		_a.fidgets = false
		_a.pose.modification_processed.connect(_sample)
		await _ticks(t, 38)
		t.ok(not _a.pose._holding(0) and _a.pose.motion.grip == 0.0 and _a.pose.motion.relaxed > 0.9,
			id + " stands with empty, relaxed hands outside combat")
		combat.in_combat = true
		await _ticks(t, 18)
		t.ok(not _a.pose._holding(0), id + " proximity alone keeps both hands free")
		await _ready_hand(t, p)
		await _ticks(t, 24)
		_clear = INF
		_outside = INF
		_separation = 0.0
		_fit = true
		await _ticks(t, 4)
		var m := _a.pose
		t.ok(m.motion.carry > 0.93 and m._holding(0), id + " carries her wand in combat")
		t.ok(absf(m._held_a[0].distance_to(m._held_b[0]) - 0.29) < 0.0001, id + " grip follows the full turned mesh")
		print("[motion] ", id, " finger centre distances (m) ", _fingers)
		t.ok(not _fit and _thumb and _fingers.x > m._held_r[0] and _fingers.y < 0.024, id + " thumb opposes four curved fingers clear of the shaft")
		t.ok(_outside > 0.16 and _clear > 0.34 and _clear < INF, id + " carries one-handed outside the silhouette")
		if id != "elaina":
			m.modification_processed.disconnect(_sample)
			await _check_gestures(t)
			await _ticks(t, 14)
	# Centre a complete, naturally timed weight transfer in the five
	# second sample regardless of how long the preceding cast test ran.
	_a.pose._stance_t = 1.5
	_still = true
	_down = 1.0
	await _ticks(t, 300)
	_still = false
	print("[motion] planted toe drift (m) ", _drift, ", hip travel ", _lean, ", wand elevation ", _down, " to ", _up)
	t.ok(_lean.y - _lean.x > 0.022 and _feet.size() == 2 and _drift < 0.004, "weight moves across two planted feet")
	t.ok(_up - _down > 0.19, "the hand lifts on entering combat and returns")
	print("[motion] minimum clearance ", _clear, " outside ", _outside, " peak lift ", _separation, " tip step ", _jump)
	t.ok(_jump < 0.026 and _jump > 0.0, "the tip crosses the satchel without a one-frame pop")
	t.ok(_down < -0.18 and _up > 0.53, "a low trailing tip turns up at the end of the forearm lift")
	t.ok(_outside > 0.16 and _clear > 0.34 and _separation > 0.12, "one hand lifts, the other stays on its own side")
	var pose := _a.pose
	var actor_motion = pose.motion
	var wand := pose._held[0]
	t.ok(spells._focus_pos().distance_to(wand.to_global(Vector3(0, 0.265, 0))) < 0.001, "charge effects follow the real tip")
	combat.in_combat = false
	t.ok(p.play_action("cast_channel", {"face_aim": false}), "channel starts")
	await _ticks(t, 38)
	t.ok(_channel_samples > 5 and _channel_clear > 0.3, "the balancing hand clears the focus during sustained magic")
	_a.stop("upper", 0.2)
	await _ticks(t, 36)
	for id in Book.ELEMENT_ORDER:
		var spec: Dictionary = Book.BOOK[id]
		for form in ["small", "big"]:
			var plan: Dictionary = spells._plan(id, form, spec, spec[form])
			var options := {"face_aim": false, "restart": true}
			if plan.has("from"):
				options["from"] = plan.from
			var clip := _a.def_of(plan.anim).duplicate()
			t.ok(p.play_action(plan.anim, options), "%s %s plays" % [id, form])
			if plan.delay > 0.0:
				var slot: AnimationNodeAnimation = _a.tree.tree_root.get_node(_a._uslot)
				var start: float = slot.start_offset if slot.use_custom_timeline else 0.0
				t.ok(absf(actor_motion.release_time - plan.delay) < 0.0001 and absf(start - actor_motion.clip_start) < 0.0001,
					"%s %s starts at the planned crop and reaches release on cue" % [id, form])
			t.eq(_a.def_of(plan.anim), clip, "shared clip remains unchanged")
	for id in ["wind", "ice", "moon"]:
		var spec: Dictionary = Book.BOOK[id]
		var form := "small" if id == "ice" else "big"
		var plan: Dictionary = spells._plan(id, form, spec, spec[form])
		var options := {"face_aim": false, "restart": true}
		if plan.has("from"):
			options["from"] = plan.from
		_strike = 0.0
		_aim = 0.0
		p.play_action(plan.anim, options)
		await _ticks(t, 54)
		print("[motion] ", id, " release ", _strike, ", forward ", _aim)
		t.ok(_strike > 0.62 and _aim > 0.79, id + " wand points forward on release")
		_a.stop("upper", 0.1)
		await _ticks(t, 24)
	t.ok(_peak > 0.34 and actor_motion.concentration < 0.03 and not _bad, "effort peaks, then recovers")
	await _check_gestures(t)
	combat.in_combat = true
	await _ready_hand(t, p)
	await _ticks(t, 24)
	p.play_action("wave")
	await _ticks(t, 14)
	t.ok(not wand.visible and actor_motion.grip == 0.0, "a greeting frees the hand")
	_a.stop("upper", 0.1)
	await _ticks(t, 18)
	t.ok(not wand.visible, "a greeting does not rearm on its own")
	await _ready_hand(t, p)
	await _ticks(t, 18)
	t.ok(wand.visible and actor_motion.grip > 0.96, "the hand closes around the returning wand")
	wand.hide()
	await _ticks(t, 5)
	t.ok(spells._focus_pos().distance_to(spells.hand_pos()) < 0.001, "hidden prop has no displaced charge light")
	t.ok(not wand.visible, "an independently hidden prop stays hidden")
	wand.show()
	g.mode = "talk"
	await _ticks(t, 14)
	t.ok(not wand.visible and actor_motion.carry == 0.0, "conversation has both hands free")
	g.mode = "play"
	await _ticks(t, 14)
	t.ok(not wand.visible, "a conversation never silently rearms the player")
	await _ready_hand(t, p)
	t.ok(wand.visible, "the next deliberate spell restores the prop")
	await _ticks(t, 26)
	_tip = Vector3.INF
	_walking = true
	g.sys("input").sim_move(0, 0.27)
	await _ticks(t, 62)
	g.sys("input").sim_move(0, 1)
	await _ticks(t, 42)
	g.sys("input").sim_move(0, 0)
	await _ticks(t, 48)
	_walking = false
	print("[motion] largest moving tip step (m) ", _step_peak)
	t.ok(_stride_seen and _step_peak > 0.0 and _step_peak < 0.108, "first step and speed changes keep a continuous wand arc")
	combat.in_combat = false
	await _ticks(t, 42)
	t.ok(not wand.visible and actor_motion.grip == 0.0, "combat recovery returns to empty hands")
	g.sys("input").sim_tap("broom")
	await _ticks(t, 12)
	t.ok(wand.visible and actor_motion.grip > 0.9 and actor_motion.focus.summon > 0.7, "ground call shows the wand before grasping the broom")
	await _ticks(t, 30)
	t.ok(p.on_broom and not wand.visible, "riding frees both hands")
	var input = g.sys("input")
	input.sim_move(0, 1)
	await _ticks(t, 38)
	input.sim_down("sprint")
	await _ticks(t, 41)
	input.sim_up("sprint")
	input.sim_move(0, 0)
	print("[motion] largest fitted wrist error on the broom (m) ", _seat_error)
	t.ok(_riding == 3 and _seat_error < 0.008, "both hands follow the curved handle in cruise and boost")
	g.sys("input").sim_tap("broom")
	# Braking from a boost can outlast the first 28 frames. Keep the
	# original grip check and verify actual touchdown before changing
	# clothes or returning this player to a test that needs both feet.
	await _ticks(t, 28)
	t.ok(not wand.visible and actor_motion.grip == 0.0, "dismount stays empty-handed")
	for i in 66:
		if not p.on_broom:
			break
		await _ticks(t, 1)
	t.ok(not p.on_broom and not wand.visible and actor_motion.grip == 0.0, "land empty-handed after braking")
	pose.modification_processed.disconnect(_sample)
	combat.in_combat = prior
	combat.set_physics_process(live)
	_a.fidgets = true
	var moon: Dictionary = Book.BOOK.moon
	var held: Dictionary = spells._plan("moon", "big", moon, moon.big)
	p.play_action(held.anim, {"from": held.from, "face_aim": false})
	await _ticks(t, 7)
	var elapsed: float = _a._uone.t
	var reveal: float = actor_motion.focus.amount
	var clearance: float = _a.pose.stand
	var gait: Dictionary = _a.pose.w.duplicate()
	await p.set_outfit("apprentice", true)
	_a = p.actor
	t.ok(is_equal_approx(_a.pose.stand, clearance) and _a.pose.w == gait,
		"a spell on dismount carries the current landing blend across a wardrobe change")
	t.ok(reveal > 0.0 and reveal < 1.0 and _a.pose._holding(0) and is_equal_approx(_a.pose.motion.focus.amount, reveal),
		"outfit change continues a partially materialised wand without restarting it")
	var resumed: AnimationNodeAnimation = _a.tree.tree_root.get_node(_a._uslot)
	t.ok(elapsed > 0 and absf(_a._uone.t - elapsed) < 0.0001 and absf(_a.pose.motion.release_time - held.delay) < 0.0001,
		"changing clothes keeps the same spell and release clock")
	t.ok(absf(resumed.start_offset - (held.from + elapsed * 1.2)) < 0.0001, "the new model resumes the cropped moon clip")
	_a.stop("upper")
	g.sys("input").sim_release_all()
	p.use_world()
	await p.set_outfit(outfit, true)
	g.mode = mode
	await t.settle_crowds()
