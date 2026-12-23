extends RefCounted
## systems/physics: debris pieces are Jolt bodies that fall, bounce, roll, settle, sleep, linger and sink away; they
## never pass through the ground; stone sinks and wood floats in water; the pool keeps to its quality cap and takes
## the longest-resting piece when full; fx chunk steps and earth throws use it near the camera; a blast impulse on a
## crate turns it (it topples) where a push through its centre does not; knockback divides one impulse by foe mass.
## Real time on the game's 60 Hz physics (~20 s).

const Debris := preload("res://systems/physics/debris.gd")

var t
var g
var PH
var W
var P
var spot := Vector3.INF


## Counts what the engine complains of.
class Complaints extends Logger:
	var n := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _notify: bool, _type: int,
			_traces: Array[ScriptBacktrace]) -> void:
		n += 1


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	PH = g.sys("physics")
	W = g.sys("world")
	P = g.sys("player")
	g.mode = "play"
	t.ok(PH != null, "physics system registered")
	if PH == null:
		return
	var qd: Dictionary = g.quality
	t.eq(PH.cap, int(qd.get("debris_bodies", 48)), "pool cap from data/quality.json debris_bodies")
	_numbers()
	await _find_spot()
	t.ok(spot != Vector3.INF, "solid ground to drop things on")
	if spot == Vector3.INF:
		return
	await _fall_and_settle()
	await _bounce()
	await _water()
	await _cap()
	await _fx_routes()
	await _topple()
	await _knock_wall()
	PH.clear()


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _numbers() -> void:
	# the quality tiers carry the cap (low 12 … ultra 64)
	var tiers: Dictionary = g.data("quality", {})
	t.eq(int(tiers.get("low", {}).get("debris_bodies", -1)), 12, "low tier: 12 debris bodies")
	t.eq(int(tiers.get("high", {}).get("debris_bodies", -1)), 48, "high tier: 48 debris bodies")
	# hulls: ≤ 24 points (12 for rocks and clods, 8 for splinters)
	var d = Debris.new()
	for k in Debris.KINDS:
		var n: int = d._hull(k).size()
		t.ok(n <= 24 and n >= 8, "hull %d has %d points (≤ 24)" % [k, n])
	# knockback: one impulse over mass (tuned on a wolf: radius .55 height 1)
	t.ok(absf(PH.knock_dv(6.0, 0.55, 1.0) - 6.0) < 1e-3, "the reference foe keeps its knockback")
	t.ok(PH.knock_dv(6.0, 0.4, 0.9) > 6.0, "a small foe flies farther (%.1f m/s)" % PH.knock_dv(6.0, 0.4, 0.9))
	t.ok(PH.knock_dv(6.0, 1.1, 2.6) < 6.0 and PH.knock_dv(6.0, 1.1, 2.6) >= 6.0 * 0.6 - 1e-3,
		"a big foe budges less (%.1f m/s)" % PH.knock_dv(6.0, 1.1, 2.6))


func _ground_hit(at: Vector3) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = g.world_root.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 30, 0), at - Vector3(0, 30, 0), 1)
	return space.intersect_ray(q)


func _find_spot() -> void:
	var p0: Vector3 = P.pos if P else Vector3.ZERO
	var at := p0 + Vector3(6, 0, 0)
	for i in 400:
		var h := _ground_hit(at)
		if not h.is_empty():
			# A level chimney cap or a dormer is too small for the 3 m
			# knockback lane. Require continuous support out to the test wall.
			if (h.normal as Vector3).y > 0.96 and _clear_lane(h.position):
				spot = h.position
				return
		at += Vector3(1.5, 0, 0.7)
		await t.physics_frame


func _clear_lane(base: Vector3) -> bool:
	for i in range(1, 7):
		var h := _ground_hit(base + Vector3.RIGHT * i * 0.5)
		if h.is_empty() or absf(h.position.y - base.y) > 0.10 or (h.normal as Vector3).y < 0.96:
			return false
	# the whole width of the wolf that is knocked along it, not a thin line through its middle
	var wolf := PhysicsShapeQueryParameters3D.new()
	wolf.shape = SphereShape3D.new()
	wolf.shape.radius = 0.6
	wolf.transform.origin = base + Vector3.UP * 0.8
	wolf.motion = Vector3.RIGHT * 3.2
	wolf.collision_mask = 1
	var space: PhysicsDirectSpaceState3D = g.world_root.get_world_3d().direct_space_state
	return space.cast_motion(wolf)[0] >= 1.0 and space.intersect_shape(wolf, 1).is_empty()


func _live() -> int:
	return int(PH.stats().live)


## Pieces dropped and thrown from 2 m: none ends below the ground, they come to rest and sleep.
func _fall_and_settle() -> void:
	PH.clear()
	var D = PH.debris
	var n := 0
	for i in 10:
		var a := float(i) / 10.0 * TAU
		var v := Vector3(cos(a) * 5.0, 6.0, sin(a) * 5.0)
		if D.spawn(spot + Vector3(cos(a) * 0.6, 2.0, sin(a) * 0.6), v, Vector3(3, 1, 2), 0.15, "stone" if i % 2 == 0 else "earth", Color.GRAY):
			n += 1
	t.eq(n, 10, "ten pieces spawned")
	var lowest := INF
	var t0 := Time.get_ticks_msec()
	for f in 240:
		await t.physics_frame
		for p in D.pieces:
			if p.live:
				var gy: float = W.height_at(p.cur.origin.x, p.cur.origin.z) if W else spot.y
				lowest = minf(lowest, p.cur.origin.y - gy)
	t.ok(lowest > -0.12, "no piece passes through the ground (lowest centre %.2f m above it)" % lowest)
	var st: Dictionary = PH.stats()
	t.ok(int(st.resting) >= 8, "they come to rest within 4 s (%d of %d resting)" % [st.resting, st.live])
	t.ok(int(st.slept) >= 1 or int(st.sleeping) >= 1, "Jolt puts settled pieces to sleep (%d asleep)" % st.sleeping)
	t.ok(int(st.impacts) >= 5, "they hit the ground hard enough to be heard (%d impacts)" % st.impacts)
	var moved := 0.0
	for p in D.pieces:
		if p.live:
			moved = maxf(moved, Vector2(p.cur.origin.x - spot.x, p.cur.origin.z - spot.z).length())
	t.ok(moved > 1.0, "thrown outward, they land and roll away from the spot (%.1f m)" % moved)
	print("  physics: 10 pieces, step %.3f ms (script), physics %.2f ms, %d ms real for 4 s" % [st.step_ms, st.physics_ms, Time.get_ticks_msec() - t0])
	# then they lie a while and sink away: gone after LINGER + SINK
	await _ticks(int((Debris.LINGER[1] + Debris.SINK + 0.6) * 60.0))
	t.eq(_live(), 0, "every piece sank away after it lay a while")


## A stone dropped from 3 m bounces up (restitution), an earth clod hardly does. A random hull landing on an edge can
## kick up off its spin, so each material is the mean of three drops.
func _bounce() -> void:
	var D = PH.debris
	var ups := {}
	for mat in ["stone", "earth"]:
		var sum := 0.0
		for drop in 3:
			PH.clear()
			D.spawn(spot + Vector3(0, 3.0, 0), Vector3.ZERO, Vector3.ZERO, 0.17, mat, Color.GRAY, Debris.KIND_CLOD)
			var best := 0.0
			var p = null
			for q in D.pieces:
				if q.live:
					p = q
			for f in 90:
				await t.physics_frame
				if p and p.live:
					var v: Vector3 = PhysicsServer3D.body_get_state(p.rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
					best = maxf(best, v.y)
			sum += best
		ups[mat] = sum / 3.0
	t.ok(float(ups.stone) > 0.8, "a stone bounces (%.2f m/s back up)" % ups.stone)
	t.ok(float(ups.earth) < float(ups.stone) * 0.6, "a clod thuds (%.2f m/s up vs stone %.2f)" % [ups.earth, ups.stone])
	PH.clear()


## With water over the spot (a stand-in level 3 m up): wood floats at the surface, stone sinks to the bottom.
func _water() -> void:
	var D = PH.debris
	PH.clear()
	var level := spot.y + 3.0
	var cx := spot.x
	var cz := spot.z
	PH._water = func(x: float, z: float) -> float:
		return level if Vector2(x - cx, z - cz).length() < 30.0 else -INF
	D.spawn(spot + Vector3(-0.8, 5.0, 0), Vector3.ZERO, Vector3.ZERO, 0.17, "wood", Color.BURLYWOOD)
	D.spawn(spot + Vector3(0.8, 5.0, 0), Vector3.ZERO, Vector3.ZERO, 0.17, "stone", Color.GRAY)
	var sp0: int = int(D.stats.splashes)
	await _ticks(150)
	var wood = null
	var stone = null
	for p in D.pieces:
		if p.live and p.mat == "wood":
			wood = p
		elif p.live and p.mat == "stone":
			stone = p
	t.ok(wood != null and absf(wood.cur.origin.y - level) < 0.25, "wood floats at the surface (%.2f m from it)" % (wood.cur.origin.y - level if wood else 99.0))
	t.ok(stone != null and stone.cur.origin.y < level - 2.0, "stone sinks (%.2f m under)" % (level - stone.cur.origin.y if stone else -99.0))
	t.ok(int(D.stats.splashes) > sp0, "they splash going in")
	# at rest they sink away, out of the simulation: the water must not push a body that is in no space any more
	var heard := Complaints.new()
	OS.add_logger(heard)
	for p in [wood, stone]:
		p.rest = 99.0
	await _ticks(20)
	t.ok(wood.sink > 0.0 and stone.sink > 0.0, "having rested they begin to sink away")
	await _ticks(50)
	t.ok(not wood.live and not stone.live, "and are gone")
	OS.remove_logger(heard)
	t.eq(heard.n, 0, "engine errors while they sank away in the water")
	PH._water = PH._water_at
	PH.clear()


## The pool holds `cap` bodies; more pieces take the oldest / longest-resting ones.
func _cap() -> void:
	var D = PH.debris
	PH.clear()
	var s0: int = int(D.stats.stolen)
	for i in PH.cap + 10:
		D.spawn(spot + Vector3((i % 8) * 0.5 - 2.0, 2.0 + float(i / 8) * 0.5, 0), Vector3.ZERO, Vector3.ZERO, 0.11, "stone", Color.GRAY)
	var st: Dictionary = PH.stats()
	t.eq(int(st.bodies), PH.cap, "bodies never exceed the cap (%d)" % PH.cap)
	t.eq(int(st.live), PH.cap, "a full pool stays full")
	t.eq(int(D.stats.stolen) - s0, 10, "ten pieces taken from the oldest")
	await _ticks(30)
	print("  physics: %d live bodies, step %.3f ms (script), physics %.2f ms" % [PH.stats().live, PH.step_ms, PH.stats().physics_ms])
	PH.clear()
	t.eq(_live(), 0, "clear() empties the pool")


## fx: a shatter_rock burst near the camera throws chunk bodies; destruction's earth throws do too.
func _fx_routes() -> void:
	var fx = g.sys("fx")
	if fx == null:
		return
	PH.clear()
	await _ticks(2)
	var c0: int = int(fx.stats().get("chunk_bodies", 0))
	# in front of the camera, as test_fx (bursts off screen skip their particles)
	var cam: Camera3D = g.camera
	var at := spot + Vector3(0, 0.4, 0)
	if cam:
		at = cam.global_position - cam.global_transform.basis.z * 8.0
		at.y = W.height_at(at.x, at.z) + 0.4 if W else at.y
		PH._cam_pos = cam.global_position
	fx.burst("shatter_rock", at, {})
	t.ok(int(fx.stats().get("chunk_bodies", 0)) > c0, "fx chunks near the camera are bodies (%d)" % (int(fx.stats().get("chunk_bodies", 0)) - c0))
	t.ok(_live() > 0, "the pool holds them (%d)" % _live())
	PH.clear()
	var E = g.sys("elements")
	var dz = E.get("destruction") if E else null
	if dz and dz.has_method("throw_earth"):
		dz._budget = 100.0
		var m: int = dz.throw_earth(at.x, at.y - 0.4, at.z, 12, {"speed": 7.0, "up": 8.0, "stones": 0.3, "sods": 0.3})
		var mats := {}
		for p in PH.debris.pieces:
			if p.live:
				mats[p.mat] = true
		t.ok(m > 0 and _live() >= m, "thrown earth lands as bodies (%d)" % _live())
		t.ok(mats.has("earth") or mats.has("sod"), "soil clods and sods among them (%s)" % str(mats.keys()))
	PH.clear()


## A crate on flat ground: a blast impulse (on the near face, above the centre of mass) turns it over; the same
## impulse through its centre only slides it.
func _topple() -> void:
	var C = g.sys("craft")
	if C == null or not C.has_method("spawn"):
		return
	var spins := []
	for k in 2:
		var c = C.spawn("crate", spot + Vector3(0, 0.6, 0), {"yaw": 0.0})
		await _ticks(40)
		var from: Vector3 = c.global_position + Vector3(-3.0, 0.0, 0.0)
		var J: Vector3 = Vector3(1, 0.2, 0).normalized() * 7.0 * float(c.mass)
		if k == 0:
			PH.impulse(c, J, from)
		else:
			c.apply_central_impulse(J)
		var wmax := 0.0
		var tilt := 0.0
		for f in 70:
			await t.physics_frame
			wmax = maxf(wmax, c.angular_velocity.length())
			tilt = maxf(tilt, rad_to_deg(c.global_basis.y.angle_to(Vector3.UP)))
		spins.append([wmax, tilt])
		C.remove_part(c)
		await _ticks(2)
	t.ok(float(spins[0][0]) > 2.0 and float(spins[0][1]) > 30.0, "a blast impulse turns the crate over (spin %.1f rad/s, tilt %.0f°)" % spins[0])
	t.ok(float(spins[0][0]) > float(spins[1][0]), "more than a push through its centre (%.1f vs %.1f rad/s)" % [spins[0][0], spins[1][0]])


## A foe knocked toward a wall stops against it (combat wall_hit) instead of sliding through.
func _knock_wall() -> void:
	var CB = g.sys("combat")
	if CB == null or not CB.has_method("spawn"):
		return
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.4, 4.0, 6.0)
	cs.shape = bx
	wall.add_child(cs)
	g.world_root.add_child(wall)
	wall.global_position = spot + Vector3(3.0, 1.5, 0)
	await _ticks(2)
	var e = CB.spawn("wolf", spot + Vector3(0, 0.1, 0), {})
	t.ok(e != null, "a wolf to knock")
	if e == null:
		wall.queue_free()
		return
	e.set("held", false)
	# Keep chase steering out of the measured impulse. A sloping roof now
	# moves this fixture outdoors, where a wolf can see the player.
	e.stun(2.5)
	e.move = Vector3.ZERO
	await _ticks(2)
	e.vel = Vector3(12.0, 0.0, 0.0)
	var far := -INF
	for f in 60:
		await t.physics_frame
		far = maxf(far, e.pos.x - spot.x)
	t.ok(far < 3.0 - 0.15, "knocked at a wall it stops against it (%.2f m, wall face at 2.8 m)" % far)
	t.ok(far > 1.5, "it slid up to the wall (%.2f m)" % far)
	# A second impulse would take it through the wall without collision.
	e.vel = Vector3(12.0, 0.0, 0.0)
	for f in 60:
		await t.physics_frame
		far = maxf(far, e.pos.x - spot.x)
	t.ok(far > 2.0 and far < 2.85, "full wall approach keeps the body outside (%.2f m)" % far)
	CB.despawn(e)
	wall.queue_free()
	await _ticks(2)
