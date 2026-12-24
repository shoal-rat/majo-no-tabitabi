extends RefCounted
## Player round 1: the numbers equal the web's (data/gen when the data session's export is present), and in the test
## arena she walks, sprints, jumps, dodges, climbs, swims, glides and flies at the web's measured speeds and heights.
## Then, in the baked world, the loading guard: dropped where the ground has not streamed in, she does not fall through;
## and the world's edge: flying out to sea she slows to a stop, never tripping the out-of-world recovery.
## Runs in real time (~30 s): the physics is the game's own 60 Hz tick.

var t
var g
var P
var I
var cam
var O := Vector3.ZERO   # the test arena's origin (parked off the island when the world is in)


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	I = g.sys("input")
	cam = g.sys("camera")
	t.ok(P != null and P.body != null, "player system with a body")
	t.ok(cam != null and g.camera != null, "camera system with a Camera3D")
	if P == null or I == null or cam == null:
		return
	t.ok(P.actor != null, "heroine actor loaded")
	t.eq(P.outfit, "apprentice", "no flags: the story dresses her in the apprentice clothes")
	O = P.use_arena()
	g.mode = "play"   # (the title flow is not in this run)
	_numbers()
	_rules()
	await _ticks(30)
	await _walk_sprint()
	await _jumps()
	await _dodge()
	await _climb()
	await _wedged()
	await _behind_a_face()
	await _swim()
	await _glide()
	await _flight()
	await _auto_forward()
	I.sim_release_all()
	P.use_world()
	await _loading_guard()
	await _world_edge()


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _place(x: float, z: float, yaw: float) -> void:
	I.sim_release_all()
	await _ticks(2)
	P.teleport(Vector3(O.x + x, P.ground_y_at(O.x + x, O.z + z, 1000.0), O.z + z))
	P.vel = Vector3.ZERO
	P.yaw = yaw
	cam.set_behind(yaw)
	cam.snap()
	await _ticks(20)


func _hspeed() -> float:
	return Vector2(P.vel.x, P.vel.z).length()


# ---- numbers ------------------------------------------------------------------------------------------------------

func _same(src: Dictionary, consts: Dictionary, what: String, skip: Array = []) -> void:
	var bad := []
	for k in src:
		if k in skip or not consts.has(k):
			continue
		if not is_equal_approx(float(src[k]), float(consts[k])):
			bad.append("%s %s≠%s" % [k, consts[k], src[k]])
	t.ok(bad.is_empty(), "%s numbers equal the web's %s" % [what, str(bad)])


func _numbers() -> void:
	var mv = g.data("player.player")
	if mv is Dictionary and mv.has("MOVE"):
		_same(mv.MOVE, P.get_script().get_script_constant_map(), "MOVE")
	var st = g.data("player.stamina")
	if st is Dictionary and st.has("STAMINA"):
		_same(st.STAMINA, Stamina.new().get_script().get_script_constant_map(), "STAMINA")
	var cl = g.data("player.climb")
	if cl is Dictionary and cl.has("CLIMB"):
		var m := {}
		for k in Climb.new().get_script().get_script_constant_map():
			m[k] = Climb.new().get_script().get_script_constant_map()[k]
		_same(cl.CLIMB, m, "CLIMB")
	var br = g.data("player.broom")
	if br is Dictionary and br.has("BROOM"):
		# The old JS fixture predates the 1 km summit. Verify both ceilings
		# separately. The shared Godot web and native exports use the new one.
		t.ok(Broom.MAX_Y >= float(br.BROOM.MAX_Y), "at least the original flight envelope")
		_same(br.BROOM, Broom.new(P).get_script().get_script_constant_map(), "BROOM", ["SEAT", "MAX_Y"])
	t.eq([Broom.CRUISE, Broom.BOOST, Broom.CLIMB, Broom.BOOST_MANA, Broom.MAX_Y], [15.0, 26.0, 9.0, 12.0, 1250.0], "broom numbers")
	t.ok(absf(Broom.wake_drive(15.0) - 0.38) < 1e-3 and absf(Broom.wake_drive(26.0) - 1.0) < 1e-3, "wake drive 0.38 at cruise, 1 at boost")


func _rules() -> void:
	# Compare the same neutral input with and without the short street-turn window.
	var coast := Broom.new(P)
	var turn := Broom.new(P)
	var neutral := {"mx": 0.0, "my": 0.0}
	coast.speed = Broom.CRUISE
	turn.speed = Broom.CRUISE
	turn.offer_tight_turn()
	var travel := 0.0
	for tick in 60:
		turn.flight_t += 1.0 / 60.0
		for br in [turn, coast]:
			br._advance(neutral, 0.0, Broom.CRUISE, Broom.BOOST, 1.0 / 60.0)
		travel += turn.speed / 60.0
	t.ok(travel > 5.0 and travel < 6.0 and is_zero_approx(turn.speed), "releasing at a lesson turn stops within the ring allowance")
	t.ok(is_equal_approx(coast.speed, 9.5), "normal coasting is unchanged")
	turn.speed = Broom.CRUISE
	turn._advance({"mx": 0.0, "my": 1.0}, 0.0, Broom.CRUISE, Broom.BOOST, 0.1)
	t.eq(turn.speed, Broom.CRUISE, "holding forward overrides the turn brake")
	turn.flight_t += 0.5
	turn._advance(neutral, 0.0, Broom.CRUISE, Broom.BOOST, 0.1)
	t.ok(is_equal_approx(turn.speed, 14.45), "street turn brake expires on flight time")
	# wardrobe (web src/data/outfits.js)
	t.eq(Wardrobe.story_outfit({}), "apprentice", "episode one: apprentice clothes")
	t.eq(Wardrobe.story_outfit({"majo_named": true}), "elaina", "after the naming: the witch's clothes")
	t.eq(Wardrobe.story_outfit({"majo_named": true, "majo_finished": true}), "", "after the credits: her choice")
	t.ok(not Wardrobe.unlocked("swim_a", {"majo_named": true}), "swimsuits locked before the finished flag")
	t.ok(Wardrobe.unlocked("swim_b", {"majo_finished": true}), "swimsuits unlocked by majo_finished")
	t.eq(Wardrobe.journey_outfit({"majo_named": true, "majo_finished": true}, "swim_a"), "swim_a", "saved swimsuit kept once unlocked")
	t.eq(Wardrobe.journey_outfit({"majo_named": true, "majo_finished": true}, "nope"), "elaina", "unknown save: the witch's clothes")
	t.ok(not Wardrobe.unlocked("voile", {"majo_named": true}), "the dress respects story progress")
	t.eq(Wardrobe.journey_outfit({}, "voile"), "apprentice", "early saves cannot override the opening outfit")
	t.eq(Wardrobe.journey_outfit({"majo_finished": true}, "voile"), "voile", "the dress can be saved after credits")
	var cards: Array = G.data("outfits", {}).get("OUTFITS", [])
	t.eq(cards.size(), Wardrobe.OUTFITS.size(), "every player rig has a wardrobe card")
	for card in cards:
		t.eq(Wardrobe.by_id(card.id).get("asset", ""), card.asset, "same outfit asset in menu and field")
	# rebinding swaps on conflict (web panels.js)
	t.eq(I.rebind("jump", "KeyE"), "interact", "rebinding jump to E takes it from interact")
	t.eq([I.keys.get("jump"), I.keys.get("interact")], ["KeyE", "Space"], "…and interact gets Space")
	var e_ok := false
	for ev in InputMap.action_get_events("jump"):
		if ev is InputEventKey and ev.physical_keycode == KEY_E:
			e_ok = true
	t.ok(e_ok, "the InputMap follows the rebinding")
	t.eq(I.rebind("jump", "Escape"), "same", "Escape cannot be bound (nothing changes)")
	I.reset_keys()
	t.eq(I.keys, {}, "reset restores the defaults")
	# stamina
	var s := Stamina.new()
	t.eq(s.max, 100.0, "stamina base 100")
	s.recalc(2)
	t.eq(s.max, 140.0, "stamina +20 per level")


# ---- movement -----------------------------------------------------------------------------------------------------

func _walk_sprint() -> void:
	await _place(0, -20, -PI / 2)
	I.sim_move(0, 1)
	await _ticks(60)
	t.ok(absf(_hspeed() - 5.5) < 0.08, "runs at WALK 5.5 m/s (got %.2f)" % _hspeed())
	t.eq(P.state, "ground", "on the ground while running")
	I.sim_down("sprint")
	await _ticks(60)
	t.ok(absf(_hspeed() - 8.5) < 0.1, "sprints at 8.5 m/s (got %.2f)" % _hspeed())
	t.ok(P.stam.value < P.stam.max, "sprinting costs stamina")
	I.sim_up("sprint")
	I.sim_move(0, 0.15)
	await _ticks(60)
	t.ok(absf(_hspeed() - 0.825) < 0.05, "the analog stick walks slowly (got %.2f)" % _hspeed())
	I.sim_move(0, 0)


func _jump_peak(hold_ticks: int, air_jump_at_apex := false) -> Array:
	await _place(0, -30, 0)
	var y0: float = P.pos.y
	var top := y0
	var n := 0
	var air := 0
	I.sim_down("jump")
	var released := false
	var aj := false
	while n < 240:
		await t.physics_frame
		n += 1
		top = maxf(top, P.pos.y)
		if n >= hold_ticks and not released:
			I.sim_up("jump")
			released = true
		if air_jump_at_apex and not aj and n > 4 and P.vel.y <= 0.0:
			aj = true
			I.sim_up("jump")
			await _ticks(2)
			I.sim_down("jump")
			released = false
			hold_ticks = n + 32
			continue
		if P.state != "ground":
			air += 1
		elif n > 5:
			break
	return [top - y0, air / 60.0]


func _jumps() -> void:
	var full: Array = await _jump_peak(40)
	t.ok(absf(full[0] - 1.22) < 0.06, "full jump 1.22 m like the web (got %.2f, %.2f s)" % [full[0], full[1]])
	var hop: Array = await _jump_peak(2)
	t.ok(hop[0] > 0.6 and hop[0] < 0.85, "a tap is a low hop, web 0.73-0.78 m (got %.2f)" % hop[0])
	var dbl: Array = await _jump_peak(30, true)
	print("  [player] full jump %.2f m (%.2f s air), tap hop %.2f m, jump + air jump %.2f m" % [full[0], full[1], hop[0], dbl[0]])
	t.ok(absf(dbl[0] - 2.24) < 0.12, "jump + air jump 2.24 m like the web (got %.2f)" % dbl[0])


func _dodge() -> void:
	await _place(0, -20, -PI / 2)
	var p0: Vector3 = P.pos
	I.sim_tap("dodge")
	await _ticks(22)   # DODGE_TIME 0.36 s
	var d := Vector2(P.pos.x - p0.x, P.pos.z - p0.z).length()
	print("  [player] dodge %.2f m" % d)
	t.ok(absf(d - 6.0) < 0.35, "a dodge covers 6 m in 0.36 s (got %.2f)" % d)


func _climb() -> void:
	# Facing a wall on a small, hands-off drop should not steal the
	# landing. Steering into it during the same drop must still catch.
	await _place(24.28, 0, PI / 2)
	var mark: Vector3 = P.pos
	P.teleport(mark + Vector3.UP * 0.91, false)
	await _ticks(33)
	t.ok(P.grounded and P.pos.distance_to(mark) < 0.1, "neutral descent lands beside a wall")
	P.teleport(mark + Vector3.UP * 0.91, false)
	I.sim_move(0, 1)
	await _ticks(5)
	t.ok(P.state == "climb", "push towards the wall still catches it")
	I.sim_move(0, 0)
	for direction in [-1, 1]:
		for i in 12:
			I.sim_look(direction * 124.0, 0.0)
			await _ticks(1)
		await _ticks(4)
		var chest: Vector3 = P.pos + Vector3.UP * 1.16
		var view: Vector3 = g.camera.to_local(chest)
		t.ok(P.state == "climb" and view.z < -2.0 and absf(view.x) < 0.75, "both shoulder orbits keep the climber in frame")
		var before: float = cam.yaw
		I.sim_look(-direction * 36.0, 0.0)
		await _ticks(3)
		t.ok(angle_difference(before, cam.yaw) * direction > 0.01, "orbit responds immediately on reversal")
	await _place(23.2, 0, PI / 2)
	I.sim_move(0, 1)
	var grabbed := false
	var topped := false
	for i in 600:
		await t.physics_frame
		if P.state == "climb":
			grabbed = true
		if grabbed and P.state == "ground" and P.pos.y - O.y > 7.5:
			topped = true
			break
	t.ok(grabbed, "walking into the 6 m wall starts a climb")
	t.ok(topped, "she climbs to the top and mantles onto it (state %s, y %.2f)" % [P.state, P.pos.y])
	I.sim_move(0, 0)


## A rock's top inside a hill is no ledge: the face of the hill goes on up in front of it. She got into the land that way.
## The hill is a sheet with nothing behind it, as the land is; the same rock with the face cut off above it is climbed.
func _behind_a_face() -> void:
	for tall: float in [12.0, 1.5]:
		var hill := StaticBody3D.new()
		t.root.add_child(hill)
		hill.global_position = O + Vector3(-30, 0, 30)
		var face := ConcavePolygonShape3D.new()
		var a := Vector3(0, -1, -6)
		var b := Vector3(0, -1, 6)
		var up := Vector3(0, tall + 1.0, 0)
		face.set_faces(PackedVector3Array([a, a + up, b, b, a + up, b + up]))
		face.backface_collision = true
		var sheet := CollisionShape3D.new()
		sheet.shape = face
		hill.add_child(sheet)
		var rock := CollisionShape3D.new()
		rock.shape = BoxShape3D.new()
		rock.shape.size = Vector3(3, 1.45, 6)
		rock.position = Vector3(1.55, 0.725, 0)
		hill.add_child(rock)
		P.teleport(hill.global_position + Vector3(-1.4, 0.1, 0), false)
		cam.set_behind(PI / 2)
		await _ticks(12)
		I.sim_move(0, 1)
		var farthest := -9.0
		for i in 150:
			await t.physics_frame
			if i % 40 == 24:
				I.sim_tap("jump")
			farthest = maxf(farthest, P.pos.x - hill.global_position.x)
		I.sim_release_all()
		if tall > 3.0:
			t.ok(farthest < 0.0, "a rock behind the face of a hill does not draw her in (%.2f m past it)" % farthest)
		else:
			t.ok(farthest > 0.5, "the same rock in the open is climbed (%.2f m on it)" % farthest)
		hill.free()
		await _ticks(2)
	P.stam.fill()


## Dropped between two rock faces too steep to stand on: she comes to stand where they hold her, and jumps out of it.
func _wedged() -> void:
	var rocks := StaticBody3D.new()
	t.root.add_child(rocks)
	rocks.global_position = O + Vector3(0, 40, 0)
	rocks.set_meta("climb", false)   # nothing to take hold of, as on a boulder or in a tree
	var steep := deg_to_rad(70.0)
	for s: float in [-1.0, 1.0]:
		var up := Vector3(s * cos(steep), sin(steep), 0)
		var away := Vector3(s * sin(steep), -cos(steep), 0)
		var box := BoxShape3D.new()
		box.size = Vector3(1, 5, 5)
		var cs := CollisionShape3D.new()
		cs.shape = box
		rocks.add_child(cs)
		cs.transform = Transform3D(Basis(away, up, away.cross(up)), Vector3(s * 0.1, 0, 0) + up * 2.5 + away * 0.5)
	P.teleport(rocks.global_position + Vector3(0.05, 3.6, 0), false)
	await _ticks(90)
	var held: Vector3 = P.pos
	t.ok(P.state == "ground" and held.y > rocks.global_position.y - 0.5, "wedged between two steep faces she stands (%s, %.2f m up)" % [P.state, held.y - rocks.global_position.y])
	await _ticks(60)
	t.ok(P.state == "ground" and P.pos.distance_to(held) < 0.05, "and goes on standing")
	I.sim_tap("jump")
	await _ticks(14)
	t.ok(P.pos.y > held.y + 0.4, "she can jump off them (%.2f m)" % (P.pos.y - held.y))
	rocks.free()


func _swim() -> void:
	I.sim_release_all()
	P.teleport(Vector3(O.x - 45, P.sea_level(), O.z))
	P.yaw = -PI / 2
	cam.set_behind(P.yaw)
	await _ticks(10)
	t.eq(P.state, "swim", "in the deep lake she swims")
	I.sim_move(0, 1)
	await _ticks(90)
	t.ok(absf(_hspeed() - 3.3) < 0.15, "swims at 3.3 m/s (got %.2f)" % _hspeed())
	I.sim_down("sprint")
	await _ticks(60)
	t.ok(absf(_hspeed() - 5.0) < 0.3, "fast swim 5.0 m/s (got %.2f)" % _hspeed())
	I.sim_release_all()


func _glide() -> void:
	g.params["wings"] = true
	await _place(0, -30, 0)
	P.teleport(P.pos + Vector3(0, 25, 0), false)
	await _ticks(10)
	for k in 2:   # the first press is the air jump, the second opens the wings
		I.sim_tap("jump")
		await _ticks(20)
	I.sim_down("jump")
	await _ticks(40)
	t.ok(P.gliding, "a jump in the air with wings glides (state %s)" % P.state)
	if P.gliding:
		t.ok(absf(P.vel.y + 2.3) < 0.4, "glide sink about 2.3 m/s (got %.2f)" % -P.vel.y)
	I.sim_release_all()
	g.params.erase("wings")
	await _ticks(200)


func _flight() -> void:
	g.params["broom"] = true
	await _place(0, -20, -PI / 2)
	I.sim_tap("broom")
	await _ticks(40)
	t.ok(P.on_broom, "the broom key mounts the broom")
	I.sim_move(0, 1)
	I.sim_down("jump")
	await _ticks(60)
	I.sim_up("jump")
	await _ticks(180)
	t.ok(absf(P.speed - 15.0) < 0.6, "cruise 15 m/s (got %.2f)" % P.speed)
	print("  [player] broom cruise %.2f m/s" % P.speed)
	P.mana = P.max_mana
	I.sim_down("sprint")
	await _ticks(180)
	t.ok(absf(P.speed - 26.0) < 1.0, "boost 26 m/s (got %.2f)" % P.speed)
	print("  [player] broom boost %.2f m/s" % P.speed)
	t.ok(P.mana < P.max_mana, "boost spends mana")
	I.sim_up("sprint")
	P.set_pos(Vector3(P.pos.x, Broom.MAX_Y - 1.0, P.pos.z))
	I.sim_down("jump")
	await _ticks(60)
	t.ok(P.pos.y <= Broom.MAX_Y + 0.05 and P.pos.y > Broom.MAX_Y - 1.0, "approach but never exceed MAX_Y (got %.2f)" % P.pos.y)
	I.sim_release_all()
	I.sim_tap("broom")
	await _ticks(20)
	t.ok(not P.on_broom, "the broom key dismounts")
	g.params.erase("broom")
	P.teleport(Vector3(O.x, P.ground_y_at(O.x, O.z - 20, 1000.0), O.z - 20))
	await _ticks(20)


func _auto_forward() -> void:
	await _place(0, -20, -PI / 2)
	I.sim_tap("autoForward")
	await _ticks(40)
	t.ok(P.auto_fwd and _hspeed() > 5.0, "auto-forward walks on its own (%.2f)" % _hspeed())
	P.lock_t = 0.2
	await _ticks(3)
	t.ok(P.auto_fwd, "a short action lock only pauses auto-forward")
	await _ticks(20)
	P.set_control(false)
	await _ticks(3)
	t.ok(not P.auto_fwd, "losing control clears auto-forward")
	P.set_control(true)
	await _ticks(5)


## The loading guard (player _hold_ground, world ground_ready): with the world's streaming stopped, she is dropped over
## open land whose heightfield is not in: she lands on the land's height and stands there, never below it; when the
## streaming goes on she stands on the real ground. The fall damage is the same as on loaded ground, and over deep water
## that has not streamed in she still falls in and swims (never held above it).
func _loading_guard() -> void:
	var W = g.sys("world")
	if W == null or not W.get("ready_ok") or not W.has_method("ground_ready"):
		return
	I.sim_release_all()
	P.damage_floor = null
	var at := Vector3(0.0, 0.0, 0.0)   # open land mid-island, 2.2 km from the spawn at home
	var land: float = W.height_at(at.x, at.z)
	W.set_process(false)   # nothing streams in while she is dropped
	t.ok(not W.ground_ready(at.x, at.z), "guard: the ground at the island's middle is not in yet")
	P.teleport(Vector3(at.x, land + 6.0, at.z), false)
	var lowest := INF
	var held := false
	for i in 90:
		await t.physics_frame
		lowest = minf(lowest, P.pos.y)
		held = held or P.holding
	t.ok(held and lowest > land - 0.05 and absf(P.pos.y - land) < 0.05 and P.state == "ground" and P.holding,
		"guard: dropped 6 m over ground still loading she lands on the land and waits (y %.2f, land %.2f, lowest %.2f, %s)" % [P.pos.y, land, lowest, P.state])
	# a high drop: the same damage as on loaded ground (fell at MAX_FALL either way)
	P.hp = P.max_hp
	P.invuln = 0.0
	P.teleport(Vector3(at.x, land + 45.0, at.z), false)
	for i in 150:
		await t.physics_frame
	var lost_held: float = P.max_hp - P.hp
	t.ok(P.state == "ground" and absf(P.pos.y - land) < 0.05, "guard: a 45 m drop lands on the land too (y %.2f)" % P.pos.y)
	# deep water that has not streamed in: she falls in and swims, never held over it
	var sea := Vector3(500.0, 0.0, 1500.0)
	t.ok(not W.ground_ready(sea.x, sea.z) and W.height_at(sea.x, sea.z) < -5.0, "guard: deep sea, not loaded")
	P.teleport(Vector3(sea.x, 5.0, sea.z), false)
	held = false
	for i in 90:
		await t.physics_frame
		held = held or P.holding
	t.ok(P.state == "swim" and not held and absf(P.pos.y - P.sea_level()) < 1.2, "guard: over deep water she falls in and swims (%s, y %.2f, held %s)" % [P.state, P.pos.y, held])
	# the streaming goes on: the real ground under her, the guard lets go
	P.teleport(Vector3(at.x, land + 0.02, at.z), false)
	W.set_process(true)
	cam.snap()
	var waited := 0
	while not W.ground_ready(at.x, at.z) and waited < 600:
		await t.frames(1)
		waited += 1
	for i in 20:
		await t.physics_frame
	t.ok(W.ground_ready(at.x, at.z) and P.body.is_on_floor() and not P.holding and absf(P.pos.y - land) < 0.3,
		"guard: once the ground is in she stands on it (%d frames, on floor %s, y %.2f)" % [waited, P.body.is_on_floor(), P.pos.y])
	# the same 45 m drop on the loaded ground
	P.hp = P.max_hp
	P.invuln = 0.0
	P.teleport(Vector3(at.x, land + 45.0, at.z), false)
	for i in 150:
		await t.physics_frame
	var lost: float = P.max_hp - P.hp
	t.ok(lost > 0.0 and absf(lost_held - lost) < 0.01, "guard: the fall damage is the ground's (%.1f held, %.1f loaded)" % [lost_held, lost])
	P.hp = P.max_hp
	var home: Vector3 = P._spawn()
	W.settle(home)
	P.teleport(home)
	cam.snap()
	await _ticks(5)


## The world's edge (player move_body EDGE, OUT_OF_WORLD, teleport's safe spot). The bug: flying the broom out to sea
## past x 2600 tripped the out-of-world recovery, which put her back on the last teleport's spot (over the sea, so on
## the sea bed: (2579.7, -17, -141.4)) with 8 damage, every time. Now: a snapped teleport on the broom over the sea
## stays on the surface and keeps the dry safe spot; she flies on past 2600 untouched; she slows to a stop before EDGE
## on a side and at a corner; a real fall out of the world brings her back to dry ground.
func _world_edge() -> void:
	var W = g.sys("world")
	if W == null or not W.get("ready_ok"):
		return
	I.sim_release_all()
	P.damage_floor = null
	g.params["broom"] = true
	var sea: float = P.sea_level()
	var dry: Vector3 = P.safe
	t.ok(not P.world_is_water(dry.x, dry.z), "edge: the safe spot starts on dry ground %s" % dry)
	var spot := Vector3(2579.7, sea + 10.0, -141.4)
	W.settle(spot)
	P.teleport(spot, false)
	P.mount_broom()
	await _ticks(2)
	P.teleport(spot)
	t.ok(P.on_broom and P.pos.y >= sea - 0.01 and P.safe == dry,
		"edge: snapped on the broom over the sea she stays on the surface (y %.2f, sea bed %.2f) and keeps the dry safe spot" % [P.pos.y, W.height_at(spot.x, spot.z)])
	await _fly(Vector3(2540.0, sea + 0.65, -150.0), PI / 2, 45)
	t.ok(cam._water_frame > 0.85 and absf(cam.pitch + 0.18) < 0.001, "skim framing preserves the flight input")
	var hat: Vector3 = P.visual_pos + Vector3.UP * 1.8
	hat.y = 2.0 * sea - hat.y
	var projected: Vector3 = g.camera.global_transform.affine_inverse() * hat
	t.ok(projected.z < 0.0 and absf(projected.y) < -projected.z * tan(deg_to_rad(g.camera.fov * 0.5)),
		"the chase includes the hat in the water")
	var r := await _fly(Vector3(2580.0, sea + 10.0, -150.0), PI / 2, 90)
	t.ok(r[0] < 3.0 and r[2] > 2600.0 and r[1] > sea and P.hp == P.max_hp and P.on_broom,
		"edge: flying east across x 2600 no recovery (largest step %.2f m, x to %.1f, lowest y %.2f, hp %.1f)" % [r[0], r[2], r[1], P.hp])
	t.ok(cam._water_frame < 0.01, "high flight releases the low-water framing")
	var past: float = r[2]
	r = await _fly(Vector3(P.EDGE - 40.0, sea + 10.0, -150.0), PI / 2, 240)
	t.ok(r[0] < 3.0 and r[2] < P.EDGE and r[2] > P.EDGE - 30.0 and P.hp == P.max_hp,
		"edge: boosting east she slows to a stop before EDGE %.0f (x to %.1f, largest step %.2f m)" % [P.EDGE, r[2], r[0]])
	print("  [player] edge: east past 2600 to x %.1f, boosting from %.0f stops at x %.1f (EDGE %.0f)" % [past, P.EDGE - 40.0, r[2], P.EDGE])
	r = await _fly(Vector3(-(P.EDGE - 40.0), sea + 10.0, P.EDGE - 40.0), -PI / 4, 240)
	t.ok(r[0] < 3.0 and r[2] < P.EDGE and r[3] < P.EDGE and P.hp == P.max_hp,
		"edge: at a corner (-x, +z) too (|x| to %.1f, |z| to %.1f)" % [r[2], r[3]])
	# a real fall out of the world (past OUT_OF_WORLD): back to the dry safe spot, never the sea bed
	P.set_pos(Vector3(P.OUT_OF_WORLD + 50.0, sea + 10.0, -150.0))
	await _ticks(3)
	t.ok(Vector2(P.pos.x - dry.x, P.pos.z - dry.z).length() < 2.0 and P.pos.y > P.height_at(P.pos.x, P.pos.z) - 0.1,
		"edge: out of the world she comes back to the dry safe spot (%s, safe %s)" % [P.pos, dry])
	I.sim_release_all()
	P.dismount_broom()
	g.params.erase("broom")
	P.hp = P.max_hp
	P.teleport(dry)
	cam.snap()
	await _ticks(5)


## On the broom from `at` heading `yaw` at boost for n ticks: [largest step (m), lowest y, largest |x|, largest |z|].
func _fly(at: Vector3, yaw: float, n: int) -> Array:
	I.sim_release_all()
	g.sys("world").settle(at)
	P.teleport(at, false)
	if not P.on_broom:
		P.mount_broom()
	P.hp = P.max_hp
	P.mana = P.max_mana
	P.yaw = yaw
	P.broom.heading = yaw
	P.broom.course = yaw
	P.broom.speed = 26.0
	cam.set_behind(yaw)
	cam.snap()
	I.sim_move(0, 1)
	I.sim_down("sprint")
	var last: Vector3 = P.pos
	var out := [0.0, INF, absf(last.x), absf(last.z)]
	for i in n:
		await t.physics_frame
		var p: Vector3 = P.pos
		out[0] = maxf(out[0], p.distance_to(last))
		out[1] = minf(out[1], p.y)
		out[2] = maxf(out[2], absf(p.x))
		out[3] = maxf(out[3], absf(p.z))
		last = p
	I.sim_release_all()
	return out
