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
	var mirror := false
	var texture: ImageTexture
	var beauty := 1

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
		hand.tick(inp, clock)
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
	src.mirror = false
	t.eq(src.ingest(packet), Pose.PALM, "reopen starts on a fresh header")
	t.ok(src.texture == null and src.face == Vector4.ZERO and src.roll == 21.0, "hidden preview keeps steering without decoding")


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
	room.angle = room.STEP * 1.5
	room.fire()
	await t.frames(36)
	t.ok(room.total == 2 and room.chain == 0 and room.hits == 1, "shot between targets misses")
	room.restart()
	t.ok(room.total == 0 and room.points == 0, "restart clears the score")
	ui.input.held["Space"] = true
	await t.frames(6)
	inp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await t.frames(3)
	ui.input.held.erase("Space")
	inp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await t.frames(5)
	t.ok(room._full == 0 and room._shots.is_empty(), "losing focus cancels a held practice shot")
	room.close()
	await t.frames(3)
	t.ok(not hand.training and not hand.live and g.mode == "menu", "close returns to the same menu")
	t.ok(pos.is_equal_approx(player.pos) and player.mana == mana, "practice does not touch the live player")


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
	await _steering()
	await _show(Pose.FIST)
	t.ok(not spells.charging and not inp.held("cast"), "requires a deliberate open palm before any action")
	await _show(Pose.PALM, 1)
	await _show(Pose.FIST)
	t.ok(not spells.charging, "single noisy frame does not arm")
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
