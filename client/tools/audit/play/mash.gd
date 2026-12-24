extends "res://tools/audit/play/lab.gd"
## A small child has the keys: in one place after another everything is pressed at random for a while (--by=keys | pad | touch;
## touch needs --android-preview), with the window losing the focus now and then. After it, hands off: a talk is read to its
## end, and within SETTLE seconds she must be in play, whole pages gone, time running, and walk.

const SETTLE := 45.0
const KEYS := ["KeyW", "KeyA", "KeyS", "KeyD", "Space", "KeyC", "ShiftLeft", "KeyF", "KeyE", "KeyQ", "Mouse0", "Mouse2", "KeyR",
	"KeyX", "KeyZ", "KeyG", "KeyT", "Tab", "Digit1", "Digit2", "Digit3", "Digit4", "Digit5", "Digit6", "Digit7", "Digit8", "KeyM", "KeyJ", "KeyB",
	"Escape", "Enter", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Backspace", "F1", "KeyP"]
const HELD := ["KeyW", "KeyA", "KeyS", "KeyD", "Space", "ShiftLeft", "Mouse0", "Mouse2", "KeyR", "Tab", "KeyZ", "KeyG", "KeyE", "KeyC"]
const BUTTONS := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER,
	JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT,
	JOY_BUTTON_START, JOY_BUTTON_BACK]

var by := "keys"
var _pads := {}
var _touch := {}


func sweep() -> void:
	by = str(opts.get("by", "keys"))
	await rich()
	var secs := float(opts.get("sec", "14"))
	for row in _places():
		if not picked(row[0]):
			continue
		await stand(row[1])
		if row.size() > 2:
			await row[2].call()
		await _mash(secs)
		await _hands_off(row[0])


func _places() -> Array:
	var out := [["home", MEADOW], ["camp", MEADOW, _foes], ["water", Vector3(2446.0, 0.6, -277.0)], ["air", MEADOW, _high]]
	var A: Callable = func(id): return S.anchor(id)
	for id in ["shop", "gate", "plaza", "practice", "farewell"]:
		var p = A.call(id)
		if p is Vector3:
			out.append([id, p])
	var B = g.sys("byways")
	if B:
		for id in B.order.slice(0, 40):
			var home: Vector3 = B.people.home_of(str(B.quests[id].giver))
			if home.is_finite() and home != Vector3.ZERO:
				out.append(["by_" + id, home + Vector3(1.6, 0, 1.2), func(): await _enter(id)])
	var T = g.sys("trials")
	if T and T.rings:
		for c in T.rings.courses:
			out.append(["race_" + str(c.def.id), c.rings[0].pos, func(): T.rings.begin(c)])
	return out


func _enter(id: String) -> void:
	await ticks(50)
	var B = g.sys("byways")
	if not B.runs.has(id):
		B.accept(id)


func _foes() -> void:
	C.camps_enabled = true
	for k in ["wolf", "page", "moth", "raider"].filter(func(n): return C.TYPES.has(n)):
		var e = C.spawn(k, P.pos + Vector3(6, 0, 0).rotated(Vector3.UP, rng.randf() * TAU), {"no_appear": true})
		if e:
			e.aggro = true


func _high() -> void:
	P.teleport(P.pos + Vector3.UP * 60.0, false)
	P.mount_broom()
	await ticks(20)


func _mash(sec: float) -> void:
	var end: float = ui.real_time + sec
	var focus := 0
	while ui.real_time < end:
		if P.hp < 30.0:
			P.hp = P.max_hp
		match by:
			"pad": await _pad_step()
			"touch": await _touch_step()
			_: await _key_step()
		if rng.randf() < 0.012:
			focus += 1
			root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			await frames(3)
			root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
		if ui.screens.menu.quitting:
			found("the menu quits by itself")
			return


func _key_step() -> void:
	# the title is not wanted here: Tab goes to the foot of the menu, Enter there would leave the journey
	var pool: Array = KEYS if not ui.menu_open else KEYS.filter(func(k): return k != "Tab")
	var k: String = pool[rng.randi() % pool.size()]
	if _down.has(k):
		key(k, false)
	elif k in HELD and rng.randf() < 0.5 and not (k == "Tab" and ui.is_open):
		key(k, true)
	else:
		await tap(k, 1 + rng.randi() % 3, 0)
	if rng.randf() < 0.3:
		var m := InputEventMouseMotion.new()
		m.relative = Vector2(rng.randf_range(-160, 160), rng.randf_range(-60, 60))
		Input.parse_input_event(m)
	await frames(1 + rng.randi() % 6)


func _pad_step() -> void:
	if rng.randf() < 0.35:
		var e := InputEventJoypadMotion.new()
		e.device = 0
		e.axis = [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT][rng.randi() % 6] as JoyAxis
		e.axis_value = [0.0, 0.0, 1.0, -1.0, 0.7][rng.randi() % 5]
		Input.parse_input_event(e)
	else:
		var b: int = BUTTONS[rng.randi() % BUTTONS.size()]
		if ui.menu_open and b == JOY_BUTTON_Y:
			return
		if _pads.has(b):
			_pads.erase(b)
			pad(b, false)
		elif rng.randf() < 0.3:
			_pads[b] = true
			pad(b, true)
		else:
			await pad_tap(b, 0)
	await frames(1 + rng.randi() % 6)


func _touch_step() -> void:
	var i := rng.randi() % 3
	var at := Vector2(rng.randf() * 1280.0, rng.randf() * 720.0)
	if ui.touch.buttons.size() and rng.randf() < 0.7:
		at = ui.touch.buttons.values()[rng.randi() % ui.touch.buttons.size()]
	if _touch.has(i):
		if rng.randf() < 0.5:
			var d := InputEventScreenDrag.new()
			d.index = i
			d.position = _touch[i] + Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90))
			_touch[i] = d.position
			root.push_input(d, true)
		else:
			_finger(i, _touch[i], false, rng.randf() < 0.1)
			_touch.erase(i)
	else:
		_touch[i] = at
		_finger(i, at, true)
	await frames(1 + rng.randi() % 8)


func _finger(i: int, at: Vector2, down: bool, cancel := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = down
	e.canceled = cancel
	root.push_input(e, true)


func _hands_off(name: String) -> void:
	keys_up()
	for b in _pads.keys():
		pad(b, false)
	_pads.clear()
	for a in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var e := InputEventJoypadMotion.new()
		e.device = 0
		e.axis = a
		Input.parse_input_event(e)
	for i in _touch.keys():
		_finger(i, _touch[i], false)
	_touch.clear()
	await frames(4)
	if ui.wheel_open and by == "touch":      # it stays for a second finger: one beside it sends it away
		_finger(0, Vector2(20, 20), true)
		await frames(2)
		_finger(0, Vector2(20, 20), false)
		await frames(2)
		if ui.wheel_open:
			found("%s: a tap beside the wheel does not close it" % name)
	var closed := 0
	for i in 12:
		if not ui.is_open:
			break
		closed += 1
		await tap("Escape", 2, 16)
	var where := func(): return "mode %s, control %s, pages %d, depth %d, scale %.2f, paused %s, talking %s, busy %s, cine %s, state %s, dead %s" % [
		g.mode, P.control, ui.modals.size(), ui._menu_depth, Engine.time_scale, paused, ui.talking, S.busy, cam.cinematic_active, P.state, P.dead]
	if ui.is_open or ui._menu_depth != 0:
		found("%s: pages stay (%s)" % [name, where.call()])
	C.clear()
	C.camps_enabled = false
	var ok: bool = await until(func():
		if ui.frame % 14 == 0 and (ui.talking or ui.ceremony_active or ui.is_open):
			ui.input.press("Enter" if ui.talking or ui.ceremony_active else "Escape")      # (a talk may end in a shop)
		return g.mode == "play" and P.control and not paused and Engine.time_scale == 1.0 and not ui.is_open and not ui.talking and not P.dead and not cam.cinematic_active, SETTLE)
	if not ok:
		found("%s: hands off, and after %.0f s: %s" % [name, SETTLE, where.call()])
		if ui.is_open:
			ui._discard_modals()
			ui._menu_depth = 0
		ui.cancel_dialogue()
		P.set_control(true)
		cam.release()
		Engine.time_scale = 1.0
		g.mode = "play"
	# what she is doing goes on; then she is put on open grass and must walk
	var st = ui.screens.stage
	if st.lb_on or st.fade_alpha > 0.0:
		await wait(3.0)
		if st.lb_on or st.fade_alpha > 0.0:
			found("%s: bars %s, dark %.2f stay" % [name, st.lb_on, st.fade_alpha])
	var B = g.sys("byways")
	if B:
		for id in B.runs.keys():
			B.leave(id)
	var T = g.sys("trials")
	if T and T.rings and T.rings.running() != "":
		T.rings.finish(false)
	await stand()
	await wait(1.0)
	var a: Vector3 = P.pos
	key("KeyW", true)
	await ticks(60)
	key("KeyW", false)
	await ticks(4)
	if P.pos.distance_to(a) < 3.0:
		found("%s: she does not walk afterwards (%.1f m; %s)" % [name, P.pos.distance_to(a), where.call()])
	for e in faults.take():
		found("%s: %s" % [name, e])
	print("[mash] %s %s (closed %d)" % [by, name, closed])
