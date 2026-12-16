extends RefCounted
## Footfalls, actual boot contacts and the unloaded leg on a level Jolt floor.
const Cycle := preload("res://actors/ground_stride.gd")
var p
var t
var inp
var sk: Skeleton3D
var ground: Vector3
var shoes := Vector2.ZERO
var thighs := Vector2.ZERO
var alive := false
var events: Array[bool] = []


func _timing() -> void:
	for hz in [20, 30, 60, 120]:
		var f := Cycle.new()
		var dt := 1.0 / float(hz)
		var prev := -1
		var beats := 0
		var alternating := true
		var stable := true
		for i in 10 * hz:
			var side := f.advance(3.9 * dt, dt, true)
			f.sample(1.0, "char_elaina")
			if side != -1:
				beats += 1
				alternating = alternating and prev != side
				prev = side
				var step := f.left if side == 1 else f.right
				var clearance := step.y - f.boot * cos(step.z) - (f.front if step.z >= 0.0 else -0.046) * sin(step.z)
				stable = stable and absf(clearance) < 0.002
			var right := f.right
			f.sample(0.3, "char_elaina")
			f.sample(1.0, "char_elaina")
			stable = stable and f.right == right
		t.ok(alternating and beats == 30, "alternate once per strike at %d Hz" % hz)
		t.ok(stable, "a step is on the sole and survives another camera at %d Hz" % hz)
		var no_steps := true
		for i in hz:
			no_steps = no_steps and f.advance(0.0, dt, true) < 0
		f.sample(1.0, "char_elaina")
		t.ok(no_steps and f.weight == 0.0, "stationary at a wall")
		t.eq(f.advance(100.0, dt, true), -1, "teleport makes no footfall")
		t.eq(f.advance(5.5 * dt, dt, false), -1, "no footsteps in the air")
		var continuous := true
		for i in 2 * hz:
			var prev_phase := f.phase
			var back: bool = i >= hz
			f.advance(3.9 * dt, dt, true, back)
			f.sample(1.0, "char_elaina")
			var turn := wrapf(f.phase - prev_phase, -0.5, 0.5)
			continuous = continuous and absf(turn) < 1.55 * dt and (turn < 0.0) == back
		t.ok(continuous, "walk under an aimed torso without interchanging legs")


func _step(e: Dictionary) -> void:
	events.append(e.left)


func _observe() -> void:
	var b: Dictionary = p.actor.pose._b
	for i in 2:
		var hip := sk.get_bone_global_pose(b.thighL if i == 0 else b.thighR).origin
		var knee := sk.get_bone_global_pose(b.kneeL if i == 0 else b.kneeR).origin
		var xf := sk.global_transform * sk.get_bone_global_pose(b.footL if i == 0 else b.footR)
		var heel := xf * Vector3(0, -0.105, -0.046)
		var tip := xf * Vector3(0, -0.105, 0.153)
		shoes[i] = minf(heel.y, tip.y) - ground.y
		thighs[i] = rad_to_deg(atan2(knee.z - hip.z, hip.y - knee.y))
	alive = true


func _pace(v: float, limit: float, air_min: float, air_max: float) -> void:
	inp.sim_release_all()
	p.teleport(ground, true)
	p.yaw = 0.0
	var c = t.root.get_node("G").sys("camera")
	c.set_behind(p.yaw)
	c.snap()
	for tick in 55:
		await t.physics_frame
	t.ok(alive and maxf(absf(shoes.x), absf(shoes.y)) < 0.017, "standing on both soles")
	inp.sim_move(0, minf(v / 5.5, 1.0))
	if v > 6.0:
		inp.sim_down("sprint")
	for tick in 61:
		await t.physics_frame
	events.clear()
	var highest := 0.0
	var depth := INF
	var air := 0.0
	var n := 0.0
	var end := Engine.get_physics_frames() + 180
	while Engine.get_physics_frames() < end:
		alive = false
		await t.process_frame
		if not alive:
			continue
		var gap := minf(shoes.x, shoes.y)
		highest = maxf(highest, maxf(thighs.x, thighs.y))
		depth = minf(depth, gap)
		air += float(gap > 0.020)
		n += 1.0
	var alt := true
	for i in range(1, events.size()):
		alt = alt and (events[i] != events[i - 1])
	air /= maxf(n, 1.0)
	print("[stride] ", v, " m/s ", n, " samples, ", events.size(), " contacts, airborne ", air, " peak thigh ", highest, " low ", depth)
	t.ok(absf(p.speed - v) < 0.1 and n >= 24, "sustained motion on the test runway")
	t.ok(alt and absf(events.size() - 3.0 * Cycle.cadence(v)) <= 1.0, "same alternating feet heard as seen")
	t.ok(air >= air_min and air <= air_max and depth > -0.005, "plant and flight at this speed")
	t.ok(highest > 16.0 and highest < limit, "flexion for this pace")


func run(runner) -> void:
	t = runner
	_timing()
	await t.boot()
	var g = t.root.get_node("G")
	p = g.sys("player")
	inp = g.sys("input")
	var mode: String = g.mode
	var cloth: String = p.outfit
	var mana: float = p.mana
	var hp: float = p.hp
	g.mode = "play"
	ground = p.use_arena() + Vector3(-92, 2, -94)
	await p.set_outfit("apprentice", true)
	sk = p.actor.skeleton
	p.actor.pose.modification_processed.connect(_observe)
	g.on("player:step", _step)
	await _pace(1.4, 43.0, 0.0, 0.04)
	await _pace(3.91, 63.0, 0.21, 0.45)
	await _pace(8.5, 78.0, 0.4, 0.67)
	g.off("player:step", _step)
	p.actor.pose.modification_processed.disconnect(_observe)
	inp.sim_release_all()
	p.use_world()
	p.hp = hp
	p.mana = mana
	await p.set_outfit(cloth, true)
	g.mode = mode
	await t.settle_crowds()
