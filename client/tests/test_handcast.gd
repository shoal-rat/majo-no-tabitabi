extends RefCounted
## Scripted poses at known camera times drive the real input, player and spell systems.
## No actual device, platform consent request, desktop window or save is required.
const Source = preload("res://systems/input/hand_source.gd")
const Pose = Source.Pose

class Frames:
	var starts := 0
	var stops := 0
	var value := -1
	var roll := 0.0
	var late_close := false
	var tip := Vector2(0.5, 0.38)
	var eyes := Vector3.ZERO
	var palm_radius := 0.0
	var mirror := false
	var texture: ImageTexture
	var beauty := 1
	var hint := "raise"

	func available() -> bool:
		return true

	func start() -> bool:
		starts += 1
		return true

	func stop() -> void:
		stops += 1

	func read() -> int:
		var frame := value
		value = -1
		return frame

var device := Frames.new()
var clock := 0
var t
var g
var inp
var hand
var spells
var player
var shots := []


func _spell(event) -> void:
	if event.caster is String and event.caster == "player":
		shots.append(event.spell + ":" + event.form)


func _show(pose: int, n := 4) -> void:
	for i in n:
		clock += 60
		device.value = pose
		hand.tick(inp, clock, hand.training)
		await t.frames(2)


func _draw() -> void:
	await _show(Pose.PALM)
	await _show(Pose.FIST)


func _reset() -> void:
	await _show(Pose.ABSENT, 1)
	spells.clear()
	spells._cd.clear()
	player.mana = player.max_mana
	shots.clear()


func run(runner) -> void:
	t = runner
	_preview_packets()
	_eye_assist()
	_pick_geometry()
	await t.boot()
	g = t.root.get_node("G")
	var mode = g.mode
	g.mode = "play"
	inp = g.sys("input")
	hand = inp.hand
	spells = g.sys("spells")
	player = g.sys("player")
	var state = spells.state()
	var saved: Dictionary = state.spells.duplicate()
	var selected = spells.selected
	var camps = g.sys("combat").camps_enabled
	var mana = player.mana
	var device_before = hand.source
	var focus_before = hand.focused
	var cd = spells._cd.duplicate()
	hand.focused = true
	await _exercise()
	hand.set_enabled(inp, false)
	hand.source = device_before
	hand.focused = focus_before
	g.sys("combat").camps_enabled = camps
	state.spells = saved
	state.selectedSpell = selected
	spells._cd = cd
	spells._refresh_rows()
	player.mana = mana
	g.mode = mode
	await t.settle_crowds()


func _preview_packets() -> void:
	var src := Source.new()
	var frame := Image.create(24, 18, false, Image.FORMAT_RGB8)
	frame.fill(Color("#4b7882"))
	var jpeg := frame.save_jpg_to_buffer()
	var packet := PackedByteArray([Pose.PALM, 111, 130, 110, 53, 89, 0, 0])
	packet.encode_u16(6, jpeg.size())
	packet.append_array(jpeg)
	var next := PackedByteArray([Pose.FIST, 85, 0, 255, 0, 0, 0, 0])
	t.eq(src.ingest(packet.slice(0, 4)), Source.NONE, "partial mirror header waits")
	t.eq(src.ingest(packet.slice(4, 24)), Source.NONE, "partial JPEG waits")
	t.ok(src.texture == null and src.roll == 0.0, "partial frames cannot steer")
	t.eq(src.ingest(packet.slice(24) + next), Pose.FIST, "read the latest pose after a hitch")
	t.ok(src.texture != null and src.face.z > 0.2 and src.roll == -5.0, "preview can arrive slower than pose")
	src.ingest(packet.slice(0, 7))
	src.stop()
	t.ok(src.texture == null and src.face == Vector4.ZERO and src.roll == 0.0, "close releases the mirror")
	var finger := PackedByteArray([Pose.UPRIGHT, 90, 127, 110, 53, 89, 0, 0, 191, 64])
	finger.encode_u16(6, jpeg.size())
	t.eq(src.ingest(finger.slice(0, 9)), Source.NONE, "partial fingertip waits for both coordinates")
	t.eq(src.ingest(finger.slice(9) + jpeg), Pose.UPRIGHT, "native index packet includes a valid mirror")
	t.ok(src.texture != null and src.tip.distance_to(Vector2(0.75,0.25)) < 0.002, "native tip precedes the image")
	var aim := PackedByteArray([Pose.POINTING | 0x80,90,127,110,53,89,0,0,128,128,165,101,75])
	aim.encode_u16(6, jpeg.size())
	t.eq(src.ingest(aim.slice(0, 12)), Source.NONE, "an eye packet waits for its last coordinate")
	t.eq(src.ingest(aim.slice(12) + jpeg), Pose.POINTING, "an optional pair precedes the mirror")
	t.ok(src.eyes.is_equal_approx(Vector3(165,101,75)/255.0) and src.texture != null,
			"decode the eye midpoint and scale from the same observation")
	var old_point := PackedByteArray([Pose.POINTING,90,0,0,0,0,0,0,88,102])
	t.eq(src.ingest(old_point), Pose.POINTING, "existing helpers keep their ten-byte point")
	t.ok(src.eyes == Vector3.ZERO and src.tip.is_equal_approx(Vector2(88,102)/255.0),
			"a fingertip-only frame never borrows a previous pair")
	src.mirror = false
	aim.encode_u16(6, 0)
	t.eq(src.ingest(aim), Pose.POINTING, "the native eye cue does not require the mirror")
	t.ok(src.eyes.z > 0.0, "a point with no JPEG still supplies the pair")
	src.stop()
	t.ok(src.tip == Vector2.ZERO and src.eyes == Vector3.ZERO, "the native point is cleared on close")
	t.eq(src.ingest(packet), Pose.PALM, "reopen starts on a fresh header")
	t.ok(src.texture == null and src.face == Vector4.ZERO and src.roll == 21.0, "hidden preview keeps steering without decoding")


func _eye_assist() -> void:
	var pointer := preload("res://systems/input/hand_pointer.gd").new()
	var eyes := Vector3(0.42, 0.55, 0.26)
	var tip := Vector2(0.47, 0.43)
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		pointer.clear()
		var drift: Vector2 = direction * 0.044
		var pair := eyes + Vector3(drift.x, drift.y, 0.0)
		t.eq(pointer._parallax(eyes, tip, 0, 0), Vector2.ZERO, "the reference cannot steer")
		t.eq(pointer._parallax(pair, tip + drift, 60, 60), Vector2.ZERO, "one change is not enough")
		var correction := pointer._parallax(pair, tip + drift, 160, 100)
		t.ok(correction.dot(direction) < -0.02 and absf(correction.cross(direction)) < 0.001,
				"shared motion favours the original neighbour on either axis")
		t.eq(pointer._parallax(Vector3.ZERO, tip, 220, 60), Vector2.ZERO, "missing eyes give no hint")
		t.eq(pointer._parallax(eyes, tip, 300, 80), Vector2.ZERO, "reacquisition starts fresh")
		t.eq(pointer._parallax(pair, tip, 500, 200), Vector2.ZERO, "moving the head alone cannot steer")
		t.eq(pointer._parallax(pair, tip - drift, 600, 100), Vector2.ZERO, "deliberate opposite motion wins")
		t.eq(pointer._parallax(eyes, tip, 900, 300), Vector2.ZERO, "a camera stall discards the reference")
	t.eq(pointer._parallax(Vector3(0.15,0.2,0.26), tip, 1100, 200), Vector2.ZERO, "reject a switched pair")
	t.eq(pointer._parallax(Vector3(NAN,0.2,0.26), tip, 1300, 200), Vector2.ZERO, "ignore invalid coordinates")
	pointer.clear()
	t.ok(pointer._eye_origin == Vector3.ZERO and pointer._eye_tip == Vector2.ZERO, "no reference after stop")


func _pick_geometry() -> void:
	var pick := preload("res://systems/input/finger_pick.gd").new()
	for size in [Vector2(1280,720), Vector2(1920,1080), Vector2(1024,768)]:
		var mid: Vector2 = size * 0.5
		var span: Vector2 = Vector2.RIGHT * (size.y * 0.075)
		var r: float = size.y * 0.024
		pick.begin(size, Vector2(0.5,0.5), Vector2.ZERO)
		t.ok(pick.near(span.length(), r, false), "a small target attracts a near miss")
		t.ok(not pick.near(size.y*0.13, r, false), "assistance has an outer limit")
		t.ok(not pick.near(size.y*0.115, r, false) and pick.near(size.y*0.115, r, true),
				"an existing candidate tolerates extra tremor")
		pick.offer(mid-span, span.length(), r, false)
		pick.offer(mid+span, span.length(), r, false)
		t.ok(pick.ambiguous(), "between equal choices we wait for a nudge")
		for sign_x in [-1,1]:
			var velocity := Vector2(sign_x*0.5*size.y/size.x,0)
			pick.begin(size, Vector2(0.5,0.5), velocity)
			pick.offer(mid-span, span.length(), r, false)
			pick.offer(mid+span, span.length(), r, false)
			t.ok(not pick.ambiguous() and signf(pick.mark.x-0.5) == sign_x,
					"the approaching side wins the prediction in either direction")
		pick.begin(size, Vector2(0.5,0.5), Vector2.ZERO)
		pick.offer(mid-span, span.length(), r, false)
		pick.offer(mid+span, span.length(), r, true)
		t.ok(not pick.ambiguous() and pick.mark.x > 0.5, "a held target wins a small midpoint wobble")
		pick.begin(size, Vector2(0.5,0.5), Vector2.ZERO)
		pick.offer(mid, 0.0, r, false, 21.0)
		t.ok(pick.offer(mid, 0.0, r, false, 7.0) and not pick.ambiguous(),
				"the nearer of two exactly aligned silhouettes wins")


func _practice(view) -> void:
	var pos: Vector3 = player.pos
	var mana: float = player.mana
	var ui = g.sys("ui")
	var idx: int = view.index_of("_range")
	t.ok(idx >= 0, "training reachable from settings")
	view._action(view.defs[idx])
	await t.frames(5)
	var room = ui.top_modal().node
	t.ok(hand.training and not hand.live and device.starts == 0, "offline practice cannot open the camera")
	t.eq(room.stage.targets.size(), 9, "nine separate practice lights")
	t.ok(room.stage.actor != null and room.stage.actor != player.actor, "practice uses an isolated rig")
	ui.input.held["ArrowRight"] = true
	await t.frames(6)
	ui.input.held.erase("ArrowRight")
	t.ok(room.angle > 0.01, "keyboard can also turn on the spot")
	room.restart()
	await t.frames(2)
	ui.input.held["Space"] = true
	await t.frames(8)
	t.ok(room._full > 0 and not spells.charging, "practice charge stays local")
	ui.input.held.erase("Space")
	await t.frames(34)
	t.ok(room.hits == 1 and room.points >= 100, "centre release scores a bullseye")
	var stage = room.stage
	t.ok(not stage.active(4) and not stage.targets[4].visible and stage.blasts[4].visible, "the scored disk breaks into a separate burst")
	t.ok(not room.finger_lock(stage.targets[4]), "a broken disk cannot take a lock")
	room.fire(true)
	t.ok(room._shots.is_empty(), "automatic fire waits for a new target")
	room.angle = room.STEP * 1.5
	room.fire()
	await t.frames(36)
	t.ok(room.total == 2 and room.chain == 0 and room.hits == 1, "shot between targets misses")
	await t.frames(49)
	t.ok(stage.active(3) and not stage.active(4) and not stage.blasts[4].visible, "a new bearing rises after the flash clears")
	t.eq(stage.targets.filter(func(item): return item.visible).size(), 5, "a replacement restores five visible targets")
	room.restart()
	t.ok(stage.active(4) and not stage.active(3) and not stage.targets[3].visible, "reset restores the opening formation")
	t.ok(room.total == 0 and room.points == 0, "restart clears the score")
	ui.input.held["Space"] = true
	await t.frames(6)
	inp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await t.frames(3)
	ui.input.held.erase("Space")
	inp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await t.frames(5)
	t.ok(room._full == 0 and room._shots.is_empty(), "losing focus cancels a held practice shot")
	var original = spells.selected
	clock = Time.get_ticks_msec() + 300000
	hand.set_enabled(inp, true)
	device.tip = Vector2(0.5,0.38)
	await _show(Pose.UPRIGHT, 7)
	t.ok(room.wheel.open and not ui.wheel_open, "practice opens a private wheel")
	device.tip.x = 0.67
	await _show(Pose.UPRIGHT, 10)
	t.ok(room.wheel.practice_id == "ice" and spells.selected == original, "range elements stay in practice")
	await _show(Pose.ABSENT, 1)
	var goal = room.stage.targets[6]
	var uv := (room.stage.camera.unproject_position(goal.position) as Vector2) / Vector2(room.view.size)
	# Headless can boot with a square viewport. The same disk has a
	# smaller projected radius there than in the landscape web export.
	var original_size: Vector2 = room.size
	for viewport in [Vector2(1280,1280), Vector2(1280,720)]:
		room.size = viewport
		room._layout()
		var centre := (room.stage.camera.unproject_position(goal.position) as Vector2) / Vector2(room.view.size)
		var gap := 0.132 if viewport.x > viewport.y else 0.12
		t.ok(room.finger_target(centre + Vector2.DOWN*gap) == goal and room.finger_pick.miss > room.finger_pick.DIRECT,
				"a point near the outer sigil is assisted only at " + str(viewport))
		t.ok(room.finger_target(centre + Vector2.DOWN*0.18) == null, "far below the disk remains outside assistance")
	room.size = original_size
	room._layout()
	_tip_at(uv + Vector2.DOWN*0.094)
	await _show(Pose.POINTING, 17)
	t.ok(room.lock_target == goal and g.sys("combat").lock_target == null, "range locks only its own disk")
	t.ok(is_equal_approx(room.angle,room.STEP*2), "range faces the selected disk even with an offset")
	await _show(Pose.ABSENT, 1)
	_tip_at(uv)
	await _show(Pose.POINTING, 13)
	t.ok(room.lock_target == null, "repoint to unlock")
	await _show(Pose.ABSENT, 1)
	room.finger_lock(goal)
	room.fire()
	var old_shot: Dictionary = room._shots[0]
	await t.frames(35)
	t.ok(room.hits == 1 and room.lock_target == null and not stage.active(6), "a locked hit releases its bearing")
	stage.reset_targets()
	await t.frames(48)
	t.ok(stage.active(6), "the previous bearing can be used again")
	room._impact(old_shot)
	t.ok(room.hits == 1 and stage.active(6), "a stale shot cannot destroy a new generation")
	await _show(Pose.UPRIGHT, 7)
	room.close()
	await t.frames(3)
	t.ok(not hand.training and not hand.live and g.mode == "menu", "close returns to the same menu")
	t.ok(hand.pointer.room == null and hand.pointer.mode == "", "no lingering practice cursor or wheel")
	hand.set_enabled(inp, false)
	t.ok(pos.is_equal_approx(player.pos) and player.mana == mana, "practice does not touch the live player")


func _tip_at(uv: Vector2) -> void:
	device.tip = hand.pointer.CENTRE + (uv-Vector2.ONE*0.5)*hand.pointer.SPAN


func _finger_wheel() -> void:
	var ui = g.sys("ui")
	var wheel = ui.scr("wheel")
	var tm = g.sys("time")
	var speed: float = tm.scale if tm else Engine.time_scale
	spells.state().spells.erase("moon")
	spells._refresh_rows()
	device.tip = Vector2(0.5,0.38)
	await _show(Pose.UPRIGHT, 2)
	t.ok(hand.finger_visible() and hand.raise_hint() == "wheelHold", "the preview gives feedback before first confirmation")
	t.ok(not wheel.open, "a passing index does not invoke the wheel")
	clock += 80
	await _show(Pose.UPRIGHT, 1)
	t.ok(not wheel.open, "a finger passing through vertical for 200 ms leaves the wheel closed")
	clock += 275
	await _show(Pose.UPRIGHT, 1)
	t.ok(not wheel.open, "a hitch cannot turn a passing index into a hold")
	await _show(Pose.UPRIGHT, 5)
	t.ok(wheel.open and wheel.finger and wheel.hover == -1, "an upright index alone opens a centred selector")
	t.eq(wheel.move_finger(Vector2.UP*0.052), -1, "tiny drift cannot highlight a spell")
	t.eq(wheel.move_finger(Vector2.UP*0.070), 0, "a seven percent movement now reaches a spell")
	t.eq(wheel.move_finger(Vector2.UP*0.085), 0, "a shorter deliberate motion reaches a sector")
	t.eq(wheel.move_finger(Vector2.UP.rotated(0.49)*0.065), 0, "a wobble across the sector edge keeps the choice")
	t.eq(wheel.move_finger(Vector2.UP.rotated(0.56)*0.12), 1, "a deliberate turn still selects the next sector")
	t.eq(wheel.move_finger(Vector2.ZERO), -1, "moving back to centre releases the sector")
	for i in 8:
		device.tip = Vector2(0.5,0.38) + Vector2.UP.rotated(i*PI/4)*0.16
		await _show(Pose.UPRIGHT, 3)
		t.eq(wheel.hover, i, "radial sector " + str(i))
	device.tip = Vector2(0.5,0.38)
	await _show(Pose.UPRIGHT, 3)
	t.ok(wheel.hover == -1 and spells.selected == "wind", "neutral centre cancels a hover")
	device.tip = Vector2(0.38,0.26)
	await _show(Pose.POINTING, 11)
	t.ok(wheel.open and wheel.hover == 7 and spells.selected == "wind", "unlearned magic stays locked")
	device.tip = Vector2(0.67,0.38)
	await _show(Pose.UPRIGHT, 4)
	t.ok(hand.pointer.progress > 0 and wheel.hover == 2, "hover previews without selecting")
	await _show(Pose.UNCERTAIN, 1)
	t.eq(hand.pointer.progress, 0.0, "ambiguous frame interrupts dwell")
	await _show(Pose.UPRIGHT, 5)
	t.ok(wheel.open and spells.selected == "wind", "interrupted dwell cannot finish early")
	clock += 280
	await _show(Pose.UPRIGHT, 1)
	t.ok(wheel.open and hand.pointer.progress == 0.0, "time without a frame does not confirm the element")
	await _show(Pose.UPRIGHT, 8)
	t.ok(not wheel.open and spells.selected == "ice", "stable right pointer selects ice")
	t.ok(is_equal_approx(tm.scale if tm else Engine.time_scale, speed), "selection restores world time")
	await _show(Pose.UPRIGHT, 10)
	t.ok(not wheel.open and hand.stage == "selected", "a raised finger confirms only once")
	await _show(Pose.POINTING, 6)
	t.ok(hand.stage == "selected", "resting on the same sector cannot start a lock")
	device.tip = Vector2(0.43, 0.56)
	await _show(Pose.POINTING, 4)
	t.ok(hand.stage == "selected", "a passing point after the wheel does not lock")
	await _show(Pose.UNCERTAIN, 1)
	await _show(Pose.POINTING, 4)
	t.ok(hand.stage == "selected", "an ambiguous pose resets the handover")
	await _show(Pose.POINTING, 1)
	t.ok(hand.stage == "point" and hand.pointer.progress == 0.0 and spells.selected == "ice",
			"moving away from the sector and pointing starts an independent target dwell")
	await _show(Pose.FIST)
	t.ok(not spells.charging and shots.is_empty(), "retracting a pointer never casts")
	await _show(Pose.ABSENT)
	await _show(Pose.UPRIGHT, 7)
	inp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.ok(not wheel.open and hand.pointer.mode == "" and not hand.live, "focus loss closes the gesture wheel")
	inp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _show(Pose.UPRIGHT, 7)
	await _show(Pose.ABSENT, 1)
	t.ok(not wheel.open and spells.selected == "ice", "lowering the finger leaves the selection unchanged")
	wheel.open_wheel(true)
	await _show(Pose.UPRIGHT, 8)
	t.ok(wheel.open and not wheel.finger, "a manual wheel is never stolen")
	wheel.close_wheel(false)
	await _show(Pose.ABSENT, 2)
	spells.select("wind")
	await _draw()
	await _show(Pose.POINTING, 2)
	t.ok(not spells.charging and shots.is_empty(), "pointing cancels a charge without release")
	await _show(Pose.ABSENT, 2)


func _finger_targets() -> void:
	# Raw camera values, deliberately independent of the mapping constants.
	device.tip = Vector2(0.5, 0.38)
	await _show(Pose.POINTING, 1)
	t.ok(hand.finger_visible() and hand.raise_hint() == "pointHold", "a point is visible before a lock")
	await _show(Pose.POINTING, 2)
	t.ok(hand.pointer.mode == "point" and hand.pointer.screen.distance_to(Vector2(0.5,0.5)) < 0.001,
			"a deliberate point starts in three fresh frames at 60 ms")
	device.tip = Vector2(0.502,0.378)
	await _show(Pose.POINTING, 1)
	t.ok(hand.pointer.screen.distance_to(Vector2(0.5,0.5)) < 0.004, "slow fingertip noise is damped")
	device.tip = Vector2(0.69,0.21)
	await _show(Pose.POINTING, 1)
	t.ok(hand.pointer.screen.x > 0.91 and hand.pointer.screen.y < 0.09, "fast intentional motion crosses most of a quadrant in one frame")
	await _show(Pose.POINTING, 3)
	t.ok(hand.pointer.screen.distance_to(Vector2.RIGHT) < 0.003, "reach the corner inside the guide")
	await _show(Pose.ABSENT,1)
	t.ok(not hand.finger_visible(), "no marker after hand loss")
	device.tip = Vector2(0.82, 0.79)
	await _show(Pose.POINTING, 5)
	t.ok(hand.pointer.screen.is_equal_approx(Vector2.ONE), "a low point starts at the right bottom corner")
	device.tip = Vector2(0.75, 0.72)
	await _show(Pose.POINTING, 2)
	t.ok(hand.pointer.screen.x < 0.85 and hand.pointer.screen.y < 0.85,
			"moving back a little escapes the corner after a large overshoot")
	device.tip = Vector2(0.69, 0.63)
	await _show(Pose.POINTING, 6)
	var rim: Vector2 = hand.pointer.screen
	device.tip -= Vector2(0.04, 0.04)
	await _show(Pose.POINTING, 6)
	t.ok(hand.pointer.screen.x < rim.x - 0.01 and hand.pointer.screen.y < rim.y - 0.01,
			"slow inward movement keeps moving while the guide recentres")
	await _show(Pose.ABSENT, 1)
	device.tip = Vector2(0.5, 0.38)
	await _show(Pose.POINTING, 4)
	t.ok(hand.pointer.screen.is_equal_approx(Vector2.ONE * 0.5), "a new point uses the neutral area")
	await _show(Pose.ABSENT, 1)
	device.tip = Vector2(0.5, 0.46)
	device.palm_radius = 0.22
	await _show(Pose.POINTING, 4)
	t.ok(hand.pointer.screen.distance_to(Vector2.ONE * 0.5) < 0.001, "a near hand can rest a little lower")
	device.palm_radius = 0.0
	await _show(Pose.POINTING, 3)
	t.ok(hand.pointer.screen.distance_to(Vector2.ONE * 0.5) < 0.001, "scale jitter cannot move a dwell")
	await _show(Pose.ABSENT, 1)
	device.palm_radius = 0.18
	device.tip = Vector2(0.5, 0.55)
	device.eyes = Vector3(0.3, 0.60, 0.25)
	await _show(Pose.POINTING, 4)
	device.tip.y = 0.60
	await _show(Pose.POINTING, 2)
	t.ok(absf(hand.pointer.screen.y - 0.5) < 0.01, "a close hand can finish settling at eye level")
	device.tip.y += 0.06
	await _show(Pose.POINTING, 3)
	t.ok(hand.pointer.screen.y > 0.58, "deliberately aiming lower still moves the point")
	device.eyes = Vector3.ZERO
	await _show(Pose.ABSENT, 1)
	device.tip = Vector2(0.34, 0.61)
	await _show(Pose.POINTING, 4)
	var low: Vector2 = hand.pointer.screen
	t.ok(low.x > 0.16 and low.x < 0.27 and absf(low.y - 0.5) < 0.02,
			"a low entry on a close camera leaves the cursor on the left horizon")
	device.tip.y = 0.47
	await _show(Pose.POINTING, 5)
	t.ok(hand.pointer.screen.y < low.y - 0.10, "raising the finger still aims above the horizon")
	device.tip = Vector2(0.87, 0.99)
	await _show(Pose.POINTING, 5)
	t.ok(hand.pointer.screen.is_equal_approx(Vector2.ONE), "web pointing still reaches the bottom corner")
	device.palm_radius = 0.0
	await _show(Pose.ABSENT, 1)
	var combat = g.sys("combat")
	var rig = g.sys("camera")
	var cam: Camera3D = g.camera
	var saved_track = rig.track
	rig.track = Vector3(0, 2.0, 4.0)
	var pos: Vector3 = player.pos
	var left = combat.spawn("wolf", pos+Vector3(-1.08,0,-8), {"no_appear":true})
	var right = combat.spawn("wolf", pos+Vector3(1.08,0,-8), {"no_appear":true})
	left.stun_t = 25.0
	right.stun_t = 25.0
	await t.frames(6)
	var size := cam.get_viewport().get_visible_rect().size
	var a := cam.unproject_position(left.center()) / size
	var b := cam.unproject_position(right.center()) / size
	t.ok(combat.finger_target(a) == left and combat.finger_target(b) == right, "projected neighbours can be picked separately")
	var mid := (a+b)*0.5
	var r := cam.unproject_position(left.center() + cam.global_basis.x*left.radius).distance_to(a*size)
	var offset := a - Vector2.RIGHT*((r+size.y*0.062)/size.x)
	_tip_at(mid)
	await _show(Pose.POINTING, 16)
	t.ok(hand.pointer.undecided and hand.pointer.progress == 0.0 and combat.lock_target == null,
			"a tie stays a preview no matter how long it is held")
	_tip_at(offset)
	await _show(Pose.POINTING, 1)
	t.ok(hand.pointer.progress == 0.0, "a fast sweep cannot inherit progress")
	await _show(Pose.POINTING, 6)
	t.ok(hand.pointer.point_hint == "assist" and hand.pointer.candidate == left and combat.lock_target == null,
			"a near miss previews the intended foe beyond the old radius")
	for i in 7:
		_tip_at(offset + Vector2(0,0.007 if i%2 else -0.007))
		await _show(Pose.POINTING,1)
	t.ok(combat.lock_target == left, "steady pointing beside a small foe survives tremor")
	await _show(Pose.ABSENT,1)
	_tip_at(offset)
	await _show(Pose.POINTING,16)
	t.ok(combat.lock_target == left and hand.pointer.point_hint == "adjust", "a near miss cannot unlock")
	await _show(Pose.ABSENT,1)
	_tip_at(mid)
	await _show(Pose.POINTING,16)
	t.ok(combat.lock_target == left and hand.pointer.undecided, "a tie also preserves an existing lock")
	_tip_at(a)
	await _show(Pose.POINTING,15)
	t.ok(combat.lock_target == null, "nudging onto the current target permits a deliberate release")
	await _show(Pose.ABSENT,1)
	_tip_at(a)
	await _show(Pose.POINTING, 7)
	t.ok(combat.lock_target == null and hand.pointer.candidate == left, "preview before lock")
	_tip_at(b)
	await _show(Pose.POINTING, 5)
	t.ok(combat.lock_target == null and hand.pointer.candidate == right, "changing candidates restarts the timer")
	clock += 300
	await _show(Pose.POINTING, 1)
	t.ok(combat.lock_target == null and hand.pointer.progress == 0.0, "the camera must see the whole lock dwell")
	await _show(Pose.POINTING, 16)
	t.ok(combat.lock_target == right and hand.stage == "locked", "sustained point locks exactly one real enemy")
	await _show(Pose.ABSENT, 1)
	_tip_at(Vector2(0.02,0.05))
	await _show(Pose.POINTING, 15)
	t.ok(combat.lock_target == right, "empty sky keeps the current target")
	await _show(Pose.UNCERTAIN, 2)
	await _show(Pose.PALM, 2)
	await _show(Pose.FIST, 3)
	t.ok(hand.stage == "draw" and combat.lock_target == right and shots.is_empty(),
			"a retained lock still permits a quick palm after moving the cursor away")
	await _show(Pose.ABSENT, 1)
	_tip_at(a)
	await _show(Pose.POINTING, 14)
	t.ok(combat.lock_target == left, "pointing at the second foe switches without cycling")
	await _show(Pose.ABSENT, 1)
	await _show(Pose.POINTING, 14)
	t.ok(combat.lock_target == null, "point again to release the selected foe")
	await _show(Pose.ABSENT, 1)
	# Start left, then let both the finger and the eyes drift right by
	# the same amount. The raw point ends slightly right of the midpoint.
	device.eyes = Vector3(0.42, 0.53, 0.26)
	_tip_at(mid - Vector2.RIGHT * 0.065)
	await _show(Pose.POINTING, 4)
	for i in range(1,5):
		device.eyes.x = 0.42 + i * 0.009
		device.tip.x += 0.009
		await _show(Pose.POINTING, 1)
	t.ok(combat.lock_target == null, "an eye hint cannot skip the confirmation interval")
	await _show(Pose.POINTING, 10)
	t.ok(hand.pointer.screen.x > mid.x and combat.lock_target == left, "common motion keeps the intended neighbour")
	await _show(Pose.ABSENT, 1)
	var probe := preload("res://systems/input/hand_pointer.gd").new()
	probe.screen = mid
	for i in 12:
		probe._point(combat, Vector2.ZERO, i * 60, a - mid)
	t.ok(probe.undecided and combat.lock_target == left, "assistance alone cannot release a lock")
	device.eyes = Vector3.ZERO
	_tip_at(a)
	await _show(Pose.POINTING, 14)
	t.ok(combat.lock_target == null, "a direct point releases an assisted lock")
	await _show(Pose.ABSENT, 1)
	probe.clear()
	probe.screen = a
	for i in 6:
		probe._point(combat, Vector2.ZERO, i * 50, Vector2.ZERO, 50)
	var progress := probe.progress
	var jump := Vector2(0, 1.3)
	probe._point(combat, jump, 300, Vector2.ZERO, 50)
	t.ok(progress > 0.5 and probe.progress == progress and combat.lock_target == null,
			"one fast sample on the same body pauses confirmation")
	probe._point(combat, Vector2.ZERO, 350, Vector2.ZERO, 50)
	t.ok(probe.progress > progress and combat.lock_target == null, "the jump adds no time to the dwell")
	probe._point(combat, jump, 400, Vector2.ZERO, 50)
	probe._point(combat, jump, 450, Vector2.ZERO, 50)
	t.ok(probe.progress == 0.0 and combat.lock_target == null, "a continuing sweep cancels the dwell")
	device.eyes = Vector3(0.42, 0.53, 0.26)
	_tip_at(mid)
	await _show(Pose.POINTING, 4)
	device.eyes.x += 0.045
	await _show(Pose.POINTING, 13)
	t.ok(hand.pointer.undecided and combat.lock_target == null, "a head turn alone cannot resolve a tie")
	device.eyes = Vector3.ZERO
	await _show(Pose.ABSENT, 1)
	left.dormant = true
	t.ok(combat.finger_target(a) == null, "dormant foes are excluded")
	left.dormant = false
	left.lock_range = 1.0
	t.ok(combat.finger_target(a) == null, "range limits apply")
	left.lock_range = 0.0
	var barrier := StaticBody3D.new()
	barrier.collision_layer = PlayerSystem.WORLD_MASK
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.1, 4.0, 0.3)
	collider.shape = shape
	barrier.add_child(collider)
	combat.world.add_child(barrier)
	barrier.global_position = cam.global_position.lerp(left.center(),0.55)
	await t.frames(3)
	t.ok(combat.finger_target(a) == null and combat.finger_target(b) == right, "a wall blocks only the occluded candidate")
	t.ok(combat.finger_target(mid) == right and not combat.finger_pick.ambiguous(),
			"an occluded target cannot attract a guess or create a tie")
	barrier.queue_free()
	combat.despawn(left)
	combat.despawn(right)
	rig.track = saved_track
	await t.frames(5)
	t.ok(shots.is_empty(), "target gestures never create a spell")


func _steering() -> void:
	var camera = g.sys("camera")
	var yaw: float = camera.yaw
	device.roll = 1.0
	await _show(Pose.PALM, 5)
	t.ok(absf(hand.bearing) < 0.001, "neutral tilt has a dead zone")
	device.roll = 24.0
	await _show(Pose.PALM, 7)
	var turned: float = camera.yaw
	t.ok(hand.bearing > 0.5 and angle_difference(yaw,turned) < -0.5, "lean right turns the world aim right")
	var facing: float = player.yaw
	device.roll = -22.0
	await _show(Pose.PALM, 9)
	t.ok(angle_difference(yaw,camera.yaw)>0.42 and absf(angle_difference(player.yaw,facing)) > 0.25, "actor turns with left aim")
	var hold: float = hand.bearing
	device.roll = 25.0
	await _show(Pose.FIST)
	t.ok(is_equal_approx(hold,hand.bearing), "gripping freezes the chosen heading")
	await _show(Pose.ABSENT,1)
	t.ok(not spells.charging and hand.bearing==0, "lower the hand to clutch the view without an extra cast")
	device.roll = 0.0


func _exercise() -> void:
	player.teleport(player.use_arena() + Vector3.UP)
	g.sys("combat").camps_enabled = false
	spells.state().spells.erase("ice")
	spells._cd.clear()
	spells.learn("wind", 2, true)
	spells.learn("ice", 1, true)
	spells.select("wind")
	await t.frames(24)
	t.ok(not hand.enabled and not hand.live and not hand.source.available(), "headless never connects to hardware")
	var menu = g.sys("ui").scr("menu")
	hand.source = device
	g.sys("ui").open_menu("settings")
	await t.frames(8)
	var view = menu._settings_view
	if inp.touch:
		t.eq(view.index_of("_hand"), -1, "mobile settings never request desktop camera access")
		menu.close()
		await t.settle_crowds()
		return
	var idx: int = view.index_of("_hand")
	t.ok(idx >= 0, "available on a supported desktop")
	if idx < 0:
		menu.close()
		return
	view.set_sel(idx, true)
	view.write("_hand", true)
	t.ok(hand.enabled and not hand.live and device.starts == 0, "menu can opt in but does not open the camera")
	t.ok(view.hand_guide.visible and view.detail.text == g.t("client.hand.about"), "session and controls explained")
	view.write("_mirror", -1)
	t.ok(not device.mirror, "hiding the mirror disables preview production")
	view.write("_mirror", 2)
	t.ok(device.mirror and device.beauty == 2, "soft mirror is session local")
	view.write("_hand", false)
	await _practice(view)
	menu.close()
	await t.frames(10)
	g.on("spell:cast", _spell)
	# Keep synthetic frame deadlines ahead of the runner's fast fixed-frequency clock.
	clock = Time.get_ticks_msec() + 600000
	hand.set_enabled(inp, true)
	await _show(Pose.PREPARING)
	t.eq(hand.stage, "prepare", "calibration cannot cast")
	device.hint = "frame"
	await _show(Pose.UNCERTAIN, 1)
	t.ok(hand.stage == "raise" and hand.raise_hint() == "frame", "the guide explains a clipped frame")
	device.hint = "raise"
	await _finger_wheel()
	await _finger_targets()
	await _steering()
	await _show(Pose.FIST)
	t.ok(not spells.charging and not inp.held("cast"), "requires a deliberate open palm before any action")
	await _show(Pose.PALM, 1)
	await _show(Pose.FIST)
	t.ok(not spells.charging, "single noisy frame does not arm")
	await _reset()
	await _show(Pose.PALM, 2)
	await _show(Pose.FIST)
	t.ok(not spells.charging, "two fast palm samples cannot arm a spell")
	await _reset()
	await _show(Pose.PALM, 3)
	await _show(Pose.FIST, 3)
	t.ok(spells.charging and shots.is_empty(), "a third palm before the 180 ms transition still counts")
	await _reset()
	device.tip = Vector2(0.5, 0.38)
	await _show(Pose.UPRIGHT, 7)
	device.tip = Vector2(0.67, 0.38)
	await _show(Pose.UPRIGHT, 12)
	t.ok(hand.stage == "selected", "a confirmed wheel selection precedes a quick palm")
	await _show(Pose.PALM, 2)
	await _show(Pose.FIST, 2)
	t.ok(not spells.charging and shots.is_empty(), "two fist frames after a selection cannot charge")
	await _show(Pose.FIST, 1)
	t.ok(hand.stage == "draw" and shots.is_empty(), "a quick palm after selecting flows into a separate draw")
	await _show(Pose.ABSENT, 1)
	t.ok(not spells.charging and shots.is_empty(), "losing the hand still cancels after a quick palm")
	await _reset()
	spells.select("wind")
	clock += 40
	await _show(Pose.PALM, 1)
	clock += 40
	await _show(Pose.PALM, 1)
	clock += 100
	await _show(Pose.FIST)
	t.ok(not spells.charging, "a late fist cannot complete a missed palm")
	await _reset()
	for _i in 2:
		clock += 40
		await _show(Pose.PALM, 1)
	clock += 40
	await _show(Pose.FIST, 1)
	t.ok(not spells.charging and shots.is_empty(), "a transition sample alone cannot charge or fire")
	await _show(Pose.FIST, 3)
	t.ok(spells.charging and shots.is_empty(), "low cadence palm into a distinct fist starts a hold")
	await _show(Pose.PALM, 1)
	t.ok(shots.is_empty(), "a low cadence hold still requires a complete release")
	await _show(Pose.PALM, 4)
	await t.frames(35)
	t.eq(shots, ["wind:small"], "a quick low cadence sequence gives exactly one shot")
	await _reset()
	await _show(Pose.PALM)
	clock += 220
	await _show(Pose.FIST)
	t.ok(not spells.charging, "a different pose after a gap needs camera evidence")
	await _reset()
	await _show(Pose.PALM)
	clock += 210
	await _show(Source.NONE, 1)
	device.late_close = true
	await _show(Pose.FIST, 1)
	device.late_close = false
	await _show(Pose.FIST, 1)
	t.ok(not spells.charging and shots.is_empty(), "time waiting on a close cannot be used to charge")
	await _show(Pose.FIST, 1)
	t.ok(spells.charging and shots.is_empty(), "a verified late close can start a fresh fist dwell")
	await _reset()
	await _show(Pose.PALM)
	clock += 300
	device.late_close = true
	await _show(Pose.FIST, 1)
	device.late_close = false
	await _show(Pose.FIST, 3)
	t.ok(not spells.charging and shots.is_empty(), "a close over the callback limit cannot bridge a gap")
	await _reset()
	inp.sim_down("forward")
	await _draw()
	t.ok(inp.move_y > 0.9 and spells.charging and inp.held("cast"), "walking while a real spell charges")
	inp.sim_up("forward")
	clock += 268
	await _show(Pose.FIST, 1)
	t.ok(spells.charging and hand.stage == "draw", "fresh matching fist survives a 328 ms render hitch")
	await _show(Pose.ABSENT, 1)
	await t.frames(28)
	t.ok(not spells.charging and shots.is_empty() and player.mana == player.max_mana, "lowering cancels without spending")
	await _draw()
	await _show(Pose.UPRIGHT, 1)
	t.ok(spells.charging and hand.stage == "draw", "one index frame while unfolding preserves the held spell")
	await _show(Pose.PALM)
	await t.frames(35)
	t.eq(shots, ["wind:small"], "one small spell, no repeat for a steady open hand")
	await _reset()
	await _draw()
	await _show(Pose.FIST, 29)
	t.ok(spells.charging and spells.charge >= 1.0, "uses the normal full charge threshold")
	await _show(Pose.PALM)
	await t.frames(45)
	t.eq(shots, ["wind:big"], "one charged release")
	await _reset()
	await _draw()
	clock += 216
	await _show(Source.NONE, 1)
	await _show(Pose.FIST, 1)
	t.ok(spells.charging and hand.stage == "draw", "first video callback after a stalled renderer confirms the fist")
	await _show(Pose.ABSENT, 1)
	await _draw()
	clock += 216
	await _show(Source.NONE, 1)
	await _show(Pose.PALM, 1)
	t.ok(not spells.charging and shots.is_empty(), "opening during the callback delay never fires")
	await _draw()
	clock += 268
	await _show(Pose.PALM, 1)
	t.ok(not spells.charging and shots.is_empty(), "a different pose after a gap is never a release")
	await _draw()
	clock += 610
	await _show(Pose.FIST, 1)
	t.ok(spells.charging and shots.is_empty(), "same fist survives a 670 ms render stall just after starting a charge")
	clock += 610
	await _show(Pose.PALM, 1)
	t.ok(not spells.charging and shots.is_empty(), "an opening across a long render stall cannot release")
	await _draw()
	clock += 810
	await _show(Pose.FIST, 1)
	t.ok(not spells.charging and shots.is_empty(), "a matching fist after 870 ms is too late")
	await _draw()
	await _show(Source.NONE, 1)
	clock += 430
	await _show(Source.NONE, 1)
	await _show(Source.NONE, 1)
	await _show(Pose.FIST, 1)
	t.ok(spells.charging and shots.is_empty(), "a fresh fist 120 ms after the late physics poll continues the charge")
	await _reset()
	await _draw()
	clock += 450
	await _show(Source.NONE, 4)
	t.ok(not spells.charging and shots.is_empty(), "an overdue video callback cannot sustain the charge")
	await _draw()
	await _show(Source.NONE, 2)
	clock += 500
	await _show(Pose.FIST, 1)
	t.ok(not spells.charging and shots.is_empty(), "missing samples are distinct from a render stall")
	await _draw()
	await _show(Source.NONE, 4)
	clock += 23
	await _show(Source.NONE, 1)
	await _show(Pose.FIST, 1)
	t.ok(spells.charging and shots.is_empty(), "a 323 ms decoder gap during regular physics polling can only continue a fist")
	await _show(Source.NONE, 5)
	await _show(Pose.PALM, 1)
	t.ok(not spells.charging and shots.is_empty(), "opening after missed camera callbacks still cancels")
	await _draw()
	await _show(Source.NONE, 6)
	t.ok(not spells.charging and not inp.held("cast") and shots.is_empty(), "stalled video never releases")
	await _draw()
	await _show(Pose.UNCERTAIN, 6)
	t.ok(not spells.charging and shots.is_empty(), "extended ambiguity cancels")
	await _draw()
	player.stun_t = 0.12
	await _show(Pose.PALM, 1)
	t.ok(not spells.charging and not inp.held("cast") and shots.is_empty(), "stagger cancels a held spell")
	await t.frames(12)
	await _draw()
	spells.select("ice")
	await _show(Pose.PALM)
	t.ok(not spells.charging and shots.is_empty(), "changing selection cancels")
	await _show(Pose.FIST)
	t.ok(shots.is_empty() and not inp.held("cast"), "level one waits for open gesture")
	await _show(Pose.ABSENT)
	await t.frames(24)
	t.ok(shots.is_empty(), "level one may be cancelled too")
	await _draw()
	await _show(Pose.PALM)
	await t.frames(35)
	t.eq(shots, ["ice:small"], "level one uses normal small release")
	await _reset()
	await _show(Pose.PALM)
	await _show(Pose.SPLIT, 2)
	t.ok(not inp.held("attack"), "a transient two fingers is ignored")
	await _show(Pose.SPLIT, 6)
	await t.frames(38)
	t.ok(inp.held("attack") and shots.count("charm:small") >= 2, "steady V repeats ordinary attacks")
	await _show(Pose.ABSENT)
	t.ok(not inp.held("attack"), "relax to stop")
	await _reset()
	await _show(Pose.SPLIT, 8)
	t.ok(not inp.held("attack") and shots.is_empty(), "a V without a palm cannot arm")
	spells.select("wind")
	await _draw()
	await _show(Pose.SPLIT, 2)
	t.ok(spells.charging and not inp.held("attack"), "a transient V leaves the charge alone")
	await _show(Pose.SPLIT, 6)
	t.ok(not spells.charging and not inp.held("cast") and inp.held("attack"),
			"a deliberate V after closing cancels the charge and starts normal attacks")
	t.ok(not shots.has("wind:small") and not shots.has("wind:big"), "the cancelled spell never fires")
	await _show(Pose.UNCERTAIN, 1)
	t.ok(not inp.held("attack"), "an ambiguous V pauses attacks immediately")
	await _show(Pose.SPLIT, 2)
	t.ok(not inp.held("attack"), "a resumed V needs a fresh dwell")
	await _show(Pose.SPLIT, 5)
	t.ok(inp.held("attack"), "a brief interruption does not discard the earlier palm")
	await _show(Pose.JOINED, 1)
	t.ok(not inp.held("attack") and hand.raise_hint() == "split", "touching fingers stop an active V immediately")
	await _show(Pose.JOINED, 10)
	await _show(Pose.SPLIT, 4)
	t.ok(not inp.held("attack"), "joined time gives no credit toward a new V")
	await _show(Pose.SPLIT, 3)
	t.ok(inp.held("attack"), "reopening the observed pair requalifies after a full dwell")
	await _show(Pose.JOINED, 5)
	await _show(Pose.FIST, 7)
	t.ok(not inp.held("attack") and not spells.charging, "the pair cannot arm a spell")
	await _reset()
	await _show(Pose.JOINED, 2)
	await _show(Pose.SPLIT, 7)
	t.ok(not inp.held("attack"), "joined fingers cannot initiate repeat")
	await _show(Pose.PALM)
	await _show(Pose.SPLIT, 7)
	await _show(Pose.JOINED, 16)
	await _show(Pose.SPLIT, 7)
	t.ok(not inp.held("attack"), "a long pause needs a new palm")
	await _show(Pose.PALM)
	await _show(Pose.SPLIT, 7)
	await _show(Pose.JOINED, 3)
	await _show(Pose.ABSENT, 1)
	await _show(Pose.SPLIT, 7)
	t.ok(not inp.held("attack"), "loss during a joined pause discards permission to resume")
	await _show(Pose.PALM)
	await _show(Pose.SPLIT, 7)
	t.ok(inp.held("attack"), "a new palm after a pause restores normal input")
	await _show(Pose.ABSENT, 1)
	await _show(Pose.SPLIT, 9)
	t.ok(not inp.held("attack"), "losing the hand still disarms")
	await _reset()
	spells.select("wind")
	await _draw()
	inp.sim_down("wheel")
	await _show(Pose.PALM, 1)
	t.ok(not inp.held("cast") and not spells.charging and shots.is_empty(), "spell wheel interrupts before release")
	inp.sim_up("wheel")
	await t.frames(5)
	var wheel = g.sys("ui").scr("wheel")
	if wheel.open:
		wheel.close_wheel(false)
	await _reset()
	spells.learn("sun", 2, true)
	spells.select("sun")
	await _draw()
	await _show(Pose.FIST, 30)
	t.ok(spells.beaming, "sun keeps its beam at full charge")
	await _show(Pose.ABSENT, 1)
	t.ok(not spells.beaming and not inp.held("cast"), "lost tracking stops the beam")
	await _reset()
	spells.select("wind")
	await _draw()
	inp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.ok(not hand.live and not inp.held("cast") and not spells.charging, "blur closes camera and cancels")
	var starts := device.starts
	await _show(Pose.PALM)
	t.eq(device.starts, starts, "cannot request a camera in the background")
	inp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _show(Pose.FIST)
	t.ok(not spells.charging, "resume requires a fresh palm")
	await _draw()
	g.mode = "menu"
	t.ok(not hand.live and not spells.charging and device.stops == device.starts, "menu releases camera")
	g.mode = "play"
	await _show(Pose.DENIED, 1)
	t.ok(not hand.enabled and not hand.live and device.stops == device.starts, "denial turns off and never loops")
	await t.frames(5)
	t.ok(shots.is_empty(), "no stray spell after suspension")
	g.off("spell:cast", _spell)
	hand.set_enabled(inp, true)
	inp.sim_down("cast")
	await _show(Pose.PALM)
	hand.set_enabled(inp, false)
	t.ok(inp.held("cast") and spells.charging, "manual cast keeps ownership when gestures turn off")
	inp.cancel_touch("cast")
	spells.cancel_charge()
	g.sys("fx").clear()
