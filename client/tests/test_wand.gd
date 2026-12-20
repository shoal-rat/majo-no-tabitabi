extends RefCounted
## Exercise the real input → spell/flight → actor path, including actions
## that never reach a release. No direct changes to the presentation clock.
var _pose: ActorPose
var _clear := INF
var _samples := 0
var _lit := 0
var _braced := 0
var _gap := 0.0
var _bad := false


func _sample() -> void:
	var f = _pose.motion.focus
	if not _pose._holding(0):
		_bad = _bad or f.grip != 0.0 or f._light.visible
		return
	_samples += 1
	var length := _pose._held_a[0].distance_to(_pose._held_b[0])
	_bad = _bad or absf(length - 0.29 * _pose._held[0].scale.y) > 0.0001
	if f.amount < 1.0:
		_lit += 1
		_bad = _bad or not f._light.is_visible_in_tree()
	else:
		_bad = _bad or f._light.visible
	if is_instance_valid(f.capsule):
		_bad = _bad or absf(length - f.capsule.mid_height) > 0.0001
	var sk := _pose.get_skeleton()
	var ride = _pose.motion.ride
	if ride.brace > 0.99 and ride.weight < 0.01 and f.summon == 0.0:
		_braced += 1
		var left := sk.get_bone_global_pose(_pose._b.handL).origin
		_gap = maxf(_gap, left.distance_to(ride.targets[1]))
	var hand := sk.get_bone_global_pose(_pose._b.handR)
	var a := hand * _pose._held_a[0]
	var b := hand * _pose._held_b[0]
	for idx in _pose._hbL:
		if idx >= 0:
			var p := sk.get_bone_global_pose(idx).origin
			_clear = minf(_clear, p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)))


func _ticks(t, n: int) -> void:
	for i in n:
		await t.physics_frame


func _stage(t, origin: Vector3) -> void:
	var a := Actor.create("char_fran", "res://assets/web/models/journey/fran.glb")
	t.root.add_child(a)
	a.position = origin + Vector3.RIGHT * 3.0
	var prop := a.stage_prop()
	var motion = a.pose.stage_wand
	await _ticks(t, 3)
	t.ok(not prop.visible and motion.grip == 0.0, "an idle teacher keeps her hands open")
	a.play("cast_wind", {"layer": "upper", "restart": true})
	await _ticks(t, 12)
	t.ok(prop.visible and motion.grip > 0.98 and a.pose._holding(0), "the spell clip draws the teacher's wand in her right palm")
	t.ok(not a.pose._fingers.is_empty() and not a.pose._holding(1), "only her casting hand closes")
	a.stop("upper", 0.05)
	await _ticks(t, 26)
	t.ok(not prop.visible and motion.grip == 0.0, "the teacher can speak with free hands again")
	motion.duelling = true
	await _ticks(t, 12)
	t.ok(prop.visible and motion.grip > 0.98, "the trainer keeps her grip while waiting for the counter")
	a.play("sit")
	await _ticks(t, 2)
	t.ok(not prop.visible and motion.grip == 0.0, "sitting always releases the prop")
	a.queue_free()
	await _ticks(t, 2)


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var p = g.sys("player")
	var s = g.sys("spells")
	var input = g.sys("input")
	var start: String = g.mode
	g.mode = "play"
	var origin: Vector3 = p.use_arena()
	p.teleport(origin + Vector3.UP)
	var actor: Actor = p.actor
	_pose = actor.pose
	var f = _pose.motion.focus
	_pose.modification_processed.connect(_sample)
	await _ticks(t, 30)
	input.sim_move(0, 0.36)
	await _ticks(t, 24)
	input.sim_down("sprint")
	input.sim_move(0, 1)
	await _ticks(t, 28)
	input.sim_tap("jump")
	await _ticks(t, 45)
	input.sim_release_all()
	await _ticks(t, 48)
	p.teleport(origin + Vector3.UP)
	await _ticks(t, 25)
	t.eq(_samples, 0, "travel, running, jumping and landing never conjure a wand")
	t.ok(f.grip == 0.0 and (f.capsule == null or f.capsule.position_offset.y < -900.0), "hidden prop frees fingers and cloth")
	var state: Dictionary = s.state()
	var old_spells: Dictionary = state.spells.duplicate()
	var old_abilities: Dictionary = state.abilities.duplicate()
	var old_selected = s.selected
	s.learn_all()
	s.select("ice")
	await _ticks(t, 8)
	t.ok(not _pose._holding(0), "selecting a spell leaves the hands free")
	input.sim_down("cast")
	await _ticks(t, 7)
	t.ok(s.charging and f.amount > 0.0 and f.amount < 1.0, "charging starts the draw from an empty hand")
	await _ticks(t, 18)
	t.ok(f.amount == 1.0 and _pose._holding(0), "charge reaches full length")
	s.select("wind")
	input.sim_up("cast")
	await _ticks(t, 22)
	t.ok(not s.charging and actor.upper_state == "" and f.amount > 0.0 and f.amount < 1.0, "switching elements exits the loop and starts recall")
	var partial: float = f.amount
	input.sim_down("cast")
	await _ticks(t, 4)
	t.ok(f.amount >= partial and _pose._holding(0), "a new cast reverses the same recall")
	input.sim_up("cast")
	await _ticks(t, 7)
	t.ok(f.amount == 1.0 and _pose.motion.grip == 1.0, "quick cast keeps the tip through release")
	await _ticks(t, 106)
	t.ok(not _pose._holding(0), "an isolated cast settles empty-handed")
	input.sim_down("attack")
	await _ticks(t, 10)
	var chained := true
	for i in 67:
		await t.physics_frame
		chained = chained and _pose._holding(0) and f.amount == 1.0
	t.ok(chained, "a repeated attack keeps the same solid wand")
	input.sim_up("attack")
	await _ticks(t, 110)
	t.ok(not _pose._holding(0), "attack recovery ends")
	input.sim_down("guard")
	await _ticks(t, 21)
	t.ok(p.guarding and f.amount == 1.0, "guard readies the wand")
	input.sim_up("guard")
	await _ticks(t, 46)
	t.ok(not p.guarding and not _pose._holding(0), "lowering guard releases the wand")
	s.select("ice")
	input.sim_down("cast")
	await _ticks(t, 18)
	s._cd["ice:small"] = s.time + 2.0
	input.sim_up("cast")
	await _ticks(t, 46)
	t.ok(not s.charging and actor.upper_state == "" and not _pose._holding(0), "a release refused on cooldown leaves no stuck channel")
	s._cd.erase("ice:small")
	input.sim_down("cast")
	await _ticks(t, 15)
	p.play_action("wave")
	s.select("wind")
	input.sim_up("cast")
	await _ticks(t, 6)
	t.ok(actor.upper_state == "wave" and not _pose._holding(0), "charge cancellation never interrupts a newer gesture")
	actor.stop("upper")
	await _ticks(t, 30)
	g.mode = "talk"
	await _ticks(t, 7)
	g.mode = "play"
	await _ticks(t, 21)
	t.ok(not _pose._holding(0), "leaving a conversation does not bring it back")
	p.teleport(origin + Vector3.UP * 6.0, false)
	input.sim_tap("broom")
	await _ticks(t, 12)
	t.ok(p.on_broom and actor.current == "sit_broom" and f.summon > 0.6 and _pose._holding(0), "air call uses the same right-hand flick")
	await _ticks(t, 28)
	t.ok(p.on_broom and not _pose._holding(0) and _pose.motion.ride.weight > 0.99, "cruise uses the broom alone")
	input.sim_down("cast")
	await _ticks(t, 23)
	t.ok(s.charging and _pose._holding(0) and _pose.motion.ride.weight < 0.01, "flight magic frees the casting arm")
	input.sim_up("cast")
	await _ticks(t, 98)
	t.ok(not _pose._holding(0) and _pose.motion.ride.weight > 0.99, "finish flight magic on the handle")
	print("[wand] rear hand on the broom during magic ", _braced, " samples, largest error (m) ", _gap)
	t.ok(_braced > 10 and _gap < 0.012, "left hand keeps its independent contact in flight")
	input.sim_tap("broom")
	await _ticks(t, 88)
	t.ok(not p.on_broom and not _pose._holding(0), "landing never produces a spare wand")
	print("[wand] samples ", _samples, " forming or returning ", _lit, " minimum free-hand clearance (m) ", _clear)
	t.ok(_samples > 100 and _lit > 32 and not _bad, "the light, grip, held line and cloth capsule follow the changing length")
	t.ok(_clear > 0.07 and _clear < INF, "left finger joints stay away from the wand throughout the sequence")
	_pose.modification_processed.disconnect(_sample)
	await _stage(t, origin)
	input.sim_release_all()
	s.clear()
	state.spells = old_spells
	state.abilities = old_abilities
	state.selectedSpell = old_selected
	s._refresh_rows()
	p.use_world()
	g.mode = start
	await t.settle_crowds()
