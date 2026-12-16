extends RefCounted
## Recreate the two separate ways a tree interrupted a lock in the moor.
## Uses real camera and hand rays, a moving wall and normal input.
var t
var game
var C
var S
var P
var I
var cam: Camera3D
var blocked := 0


func _mark(ev) -> void:
	if ev.kind == "cover":
		blocked += 1


func _tap() -> void:
	I.sim_down("lock")
	I.sim_up("lock")
	await t.frames(3)


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = PlayerSystem.WORLD_MASK
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	wall.add_child(collider)
	C.world.add_child(wall)
	wall.global_position = at
	return wall


func _foe(offset: Vector3) -> Foe:
	var enemy: Foe = C.spawn("wolf", P.pos + offset, {"no_appear": true, "yaw": 0.0})
	enemy.stun_t = 15.0
	return enemy


func run(runner) -> void:
	t = runner
	await t.boot()
	game = t.root.get_node("G")
	C = game.sys("combat")
	S = game.sys("spells")
	P = game.sys("player")
	I = game.sys("input")
	cam = game.camera
	var rig = game.sys("camera")
	var track = rig.track
	var mode: String = game.mode
	var enabled: bool = C.camps_enabled
	game.mode = "play"
	C.camps_enabled = false
	P.teleport(P.use_arena() + Vector3.UP)
	P.yaw = PI
	rig.track = Vector3(0, 1.15, 4)
	await t.frames(45)
	game.on("combat:cue", _mark)

	var a := _foe(Vector3(0, 0, -9))
	var b := _foe(Vector3(3.2, 0, -9))
	var c := _foe(Vector3(-3.7, 0, -9))
	await t.frames(6)
	await _tap()
	t.ok(C.lock_target == a, "tap selects the closest bearing")
	rig.track = Vector3(-1.35, 1.15, 4)
	await _tap()
	var second = C.lock_target
	t.ok(second != null and second != a, "tap selects a neighbour")
	rig.track = Vector3(1.35, 1.15, 4)
	await _tap()
	t.ok(C.lock_target != null and C.lock_target != second and C.lock_target != a,
		"an orbit cannot skip the third enemy or return early to the first")
	await _tap()
	t.ok(C.lock_target == null, "one full cycle ends in free aim")
	rig.track = Vector3(0, 1.15, 4)
	await t.frames(3)
	var centre := a.center()
	var slab := _wall(centre.lerp(cam.global_position, 0.38), Vector3(1.1, 3.2, 0.2))
	await t.frames(4)
	await _tap()
	t.ok(C.lock_target != null and C.lock_target != a, "nearby visible foe wins over a hidden central foe")
	C.lock_target = null
	C.despawn(b)
	C.despawn(c)
	await t.frames(3)
	await _tap()
	t.ok(C.lock_target == null and blocked == 1, "solid cover returns a cue, never a false lock")
	t.ok(S.aim.target == null, "free aim cannot confirm a hidden foe")
	var hand: Vector3 = S.hand_pos()
	t.ok(S.auto_target(hand, hand.direction_to(centre), "player") == null, "homing ignores a foe behind a wall")

	slab.position += Vector3.RIGHT * 6.0
	await t.frames(4)
	await _tap()
	t.ok(C.lock_target == a and S.aim.target == a, "clear shot after moving around the obstruction")
	slab.position -= Vector3.RIGHT * 6.0
	await t.frames(7)
	t.ok(C.lock_target == a and C.lock_obscured and S.aim.target == null,
		"short interruption preserves tracking but withdraws shot assistance")
	t.ok(game.sys("ui").scr("hud").aim.lock_blocked, "the covered lock has a distinct glyph")
	slab.position += Vector3.RIGHT * 6.0
	await t.frames(6)
	t.ok(C.lock_target == a and not C.lock_obscured and S.aim.target == a, "tracking recovers without a tap")
	slab.position -= Vector3.RIGHT * 6.0
	await t.frames(54)
	t.ok(C.lock_target == null and not C.lock_obscured, "persistent cover releases the camera")
	slab.queue_free()

	# The camera can see around this obstacle. The hand cannot.
	rig.track = Vector3(3.8, 2.0, 4)
	await t.frames(6)
	hand = S.hand_pos()
	var lip := _wall(hand.lerp(centre, 0.2), Vector3(1.1, 3.2, 0.18))
	await t.frames(4)
	t.ok(C.clear_segment(cam.global_position, centre) and not C.clear_segment(S.hand_pos(), centre),
		"the two sight rays really do diverge at the edge")
	await _tap()
	t.ok(C.lock_target == null, "no shoulder-camera lock from inside cover")
	var uv := cam.unproject_position(centre) / cam.get_viewport().get_visible_rect().size
	t.ok(C.finger_target(uv) == null, "the same rule applies to pointing")
	lip.queue_free()
	await t.frames(4)
	t.ok(C.finger_target(uv) == a, "finger aim works again once the hand clears the edge")
	t.ok(C.finger_lock(a), "point selects a visible enemy")
	C.despawn(a)
	t.ok(C.lock_target == null and C._lock_history.is_empty(), "despawn releases the full cycle")
	game.off("combat:cue", _mark)
	I.sim_release_all()
	rig.track = track
	C.camps_enabled = enabled
	P.use_world()
	game.mode = mode
	await t.frames(4)
