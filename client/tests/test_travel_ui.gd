extends RefCounted
## Run with the same 60 Hz tick as test_touch. Only the UI receives synthetic gamepad events.
const MV = preload("res://systems/ui/mv_input.gd")
var t
var ui
var g
var menu


func _button(button: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = down
	e.device = 3
	ui._input(e)


func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	e.device = 3
	ui._input(e)


func _tap(button: JoyButton) -> void:
	_button(button, true)
	_button(button, false)
	await t.frames(2)


func _key(code: String) -> void:
	var event = MV.code_to_event(code)
	event.pressed = true
	ui._input(event)
	event.pressed = false
	ui._input(event)
	await t.frames(2)


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	ui = g.sys("ui")
	menu = ui.scr("menu")
	g.mode = "play"
	var p = g.sys("player")
	p.teleport(p.use_arena() + Vector3.UP)
	var spells = g.sys("spells")
	spells.learn("wind", 2, true)
	spells.learn("water", 1, true)
	spells.select("wind")
	await t.frames(5)
	if ui.touch != null:
		await _touch()
		p.use_world()
		# Let the same asynchronous scene loads finish as on the longer desktop path.
		await t.settle_crowds()
		return

	_axis(JOY_AXIS_LEFT_X, -0.94)
	await t.frames(3)
	t.ok(not ui.wheel_open, "walking left must never open the wheel")
	t.eq(g.sys("input").key_label("interact"), "X", "in-world prompt follows gamepad")
	_axis(JOY_AXIS_LEFT_X, 0)
	await _key("KeyJ")
	t.eq(g.sys("input").key_label("interact"), "E", "in-world prompt returns to keyboard")
	t.eq(menu.cur, "journal", "journal shortcut")
	await _key("Digit6")
	t.eq(menu.cur, "settings", "a fresh press during the opening animation must not be discarded")
	var view = menu._settings_view
	# Another test may have closed the menu on the key bindings page.
	view.set_sel(0, true)
	await _key("F1")
	t.eq(ui.modals.size(), 2, "controls open on top of current page")
	await _tap(JOY_BUTTON_LEFT_STICK)
	t.ok(menu.cur == "settings" and ui.modals.size() == 1, "pad closes the guide without leaving settings")
	for page in ["PageUp", "PageDown"]:
		var ev: InputEventKey = g.sys("input").code_event(page)
		t.ok(ev != null and ev.physical_keycode == MV.code_keycode(page), "page keys match gameplay bindings")
	await _key("PageDown")
	t.eq(view.section, 1, "next settings section")
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	t.ok(menu.cur == "map" and ui.input.using_pad, "right shoulder wraps to map")
	t.ok(menu.panes.map._reticle.visible, "pad can see the exact destination")
	var old_zoom: float = menu.panes.map.view.zoom
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	await t.frames(2)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	t.ok(menu.panes.map.view.zoom > old_zoom, "trigger zoom")
	await _tap(JOY_BUTTON_LEFT_SHOULDER)
	t.ok(menu.cur == "settings" and view == menu._settings_view and view.section == 1, "section survives tab changes")
	var before: int = view.sel
	_axis(JOY_AXIS_LEFT_Y, 0.33)
	await t.frames(3)
	t.eq(view.sel, before, "stick drift does not navigate")
	_axis(JOY_AXIS_LEFT_Y, 0.87)
	await t.frames(2)
	t.eq(view.sel, before + 1, "stick goes down once")
	_axis(JOY_AXIS_LEFT_Y, 0.46)
	await t.frames(2)
	t.eq(view.sel, before + 1, "hysteresis suppresses a second edge")
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await t.frames(2)
	view.set_sel(view.index_of("dodge"), true)
	var binding: Array = ui.input.bindings("dodge")
	await _tap(JOY_BUTTON_A)
	t.ok(view.capturing != null, "select a keyboard binding with the pad")
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	t.ok(view.capturing != null and menu.cur == "settings", "no page shortcuts in capture mode")
	await _tap(JOY_BUTTON_B)
	t.ok(view.capturing == null and menu.is_open, "B cancels capture, keeps menu open")
	t.eq(ui.input.bindings("dodge"), binding, "pad input cannot replace a keyboard binding")
	await _key("Digit3")
	t.eq(ui.input.using_pad, false, "keyboard brings back keyboard hints")
	var book = menu.panes.spells
	var wind: int = book.sel
	var water := -1
	for i in book.data.size():
		if book.data[i].id == "water":
			water = i
	t.ok(water >= 0 and book.data[wind].id == "wind", "book opens on the equipped spell")
	book._set_sel(water)
	await _tap(JOY_BUTTON_A)
	t.eq(spells.selected, "water", "equip a learned element from the book")
	await _tap(JOY_BUTTON_Y)
	t.ok(menu.focus_foot, "controller footer focus")
	await _tap(JOY_BUTTON_B)
	t.ok(not ui.menu_open and g.mode == "play", "B resumes")
	await _tap(JOY_BUTTON_START)
	t.ok(ui.menu_open, "Start opens menu")
	await _tap(JOY_BUTTON_START)
	t.ok(not ui.menu_open, "second Start immediately resumes")
	await _wheel(spells)
	await _conversation()
	await _markers()
	await _key("ShiftLeft")
	t.ok(not ui.input.using_pad, "keyboard prompts return after a gamepad conversation")
	p.use_world()
	await t.settle_crowds()


func _wheel(spells) -> void:
	var slot := -1
	var wheel = ui.scr("wheel")
	_button(JOY_BUTTON_DPAD_LEFT, true)
	await t.frames(2)
	t.ok(ui.wheel_open, "pad opens spell wheel")
	for i in wheel.slots.size():
		if wheel.slots[i].id == "wind":
			slot = i
	var aim := Vector2.UP.rotated(slot * PI / 4.0)
	_axis(JOY_AXIS_RIGHT_X, aim.x)
	_axis(JOY_AXIS_RIGHT_Y, aim.y)
	await t.frames(2)
	t.eq(wheel.hover, slot, "right stick points to the exact slot")
	await _tap(JOY_BUTTON_B)
	t.ok(not ui.wheel_open and spells.selected == "water", "cancel cannot reopen until release")
	_button(JOY_BUTTON_DPAD_LEFT, false)
	await t.frames(2)
	_button(JOY_BUTTON_DPAD_LEFT, true)
	await t.frames(2)
	_button(JOY_BUTTON_DPAD_LEFT, false)
	await t.frames(2)
	t.eq(spells.selected, "wind", "releasing the wheel equips the pointed spell")
	_button(JOY_BUTTON_DPAD_LEFT, true)
	await t.frames(2)
	ui._joy_changed(3, false)
	t.ok(not ui.wheel_open and not ui.input.action_held("wheel"), "disconnect leaves no held wheel")
	_axis(JOY_AXIS_LEFT_Y, 0.8)
	ui._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.ok(ui.input.left_stick == Vector2.ZERO and ui.input.held.is_empty(), "focus loss releases input")


func _conversation() -> void:
	var outcome := {"picked": -2}
	var start := func(): outcome.picked = await ui.line({"name":"A", "text":"A long conversation line that is still typing", "choices":["1","2"]})
	start.call()
	await t.frames(13)
	var dlg = ui.scr("dialogue")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	ui.input.feed(click)
	dlg._on_box_input(click)
	click.pressed = false
	ui.input.feed(click)
	await t.frames(2)
	t.ok(dlg.choosing and outcome.picked == -2, "one click reveals choices without selecting")
	click.pressed = true
	dlg._on_box_input(click)
	t.eq(outcome.picked, -2, "clicking the text box cannot choose an answer")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	t.eq(outcome.picked, 1, "pad confirms the second answer")
	await t.frames(4)


func _markers() -> void:
	# Use the live compass, with a fresh projection pool. Other chapters
	# can have a coin on the same clamped end of the compass.
	var pins := preload("res://ui/screens/hud/pins.gd").new()
	ui.add_child(pins)
	pins.setup(ui, ui.scr("hud").pins.compass)
	var arch := preload("res://ui/screens/menu/map.gd").Marker.new({"kind":"windbell", "label":"Arch", "icon":"journal"})
	t.ok(arch.tx != null and arch.priority == 1, "an unstaged wind landmark keeps its name and map priority")
	arch.free()
	var cam := Camera3D.new()
	ui.add_child(cam)
	pins.set_markers([{"id":"earlier", "kind":"quest", "pos":Vector3(100,0,-10), "lift":0}], "other_story")
	var marks := [{"id":"a", "kind":"quest", "pos":Vector3(-100,0,-10)}, {"id":"b","kind":"boss","pos":Vector3(-100,0,-10)}]
	pins.set_markers(marks, "probe")
	pins.update(cam, Vector2(1280,720), Vector3.ZERO, true, 0, Rect2(), false, 1.0)
	var a: Control = pins.pool.a.pin
	var b: Control = pins.pool.b.pin
	t.ok(a.visible and b.visible and a.position.distance_to(b.position) >= 67, "coincident edge distances stay legible")
	t.ok(pins.pool.a.cm.visible != pins.pool.b.cm.visible, "only one compass coin at the same bearing")
	var size := cam.get_viewport().get_visible_rect().size
	for side in [0.055, 0.945, 0.50]:
		var aim := cam.project_position(size * Vector2(side, 0.5), 52.0)
		pins.set_markers([{"id":"a", "kind":"quest", "pos":aim, "lift":0, "label":"A journey from the station to the old house"}], "probe")
		for width in [320, 640, 1280]:
			pins.update(cam, Vector2(width,720), Vector3.ZERO, true, 0, Rect2(), false, 1.0)
			var p: Dictionary = pins.pool.a
			t.ok(p.pin.visible and p.lb.visible and absf(p.pin.position.x - width * side) < 1.1, "the coin stays on the objective")
			if side > 0.9:
				var arrow: Control = pins.pool.earlier.pin
				t.ok(arrow.visible and absf(arrow.position.y - p.pin.position.y) >= 67, "an older arrow moves around the visible quest even on a narrow phone")
			var left: float = p.pin.position.x + p.lb.position.x
			t.ok(left >= 11.9 and left + p.lb.size.x <= width - 11.9, "marker name fits either edge")
			if width == 1280:
				t.ok(p.lb.size.x == p.name_w, "the full title returns when space allows")
	for z: float in [1.65, 5.95, 14.0]:
		var aim := cam.project_position(size*Vector2(0.5,0.417),z)
		pins.set_markers([{"id":"a","kind":"quest","pos":aim,"lift":0,"aim_pin":true}],"probe")
		pins.update(cam, Vector2(1280,720), Vector3.ZERO, true, 0, Rect2(), false, 1.0)
		var close: Dictionary = pins.pool.a
		t.ok(close.pin.visible and close.sight.visible and not close.ds.visible and not close.box.visible,
			"small spells keep a hollow sight even inside the usual 2.5 m pin radius")
		t.ok(close.pin.position.distance_to(Vector2(640,720*0.417)) < 1.0,"the sight stays on the real mark")
	var high := {"id":"a","kind":"quest","pos":Vector3(0,34,-1.0),"air_gate":true,"guide":true,"lift":0.65}
	pins.set_markers([high],"probe")
	pins.update(cam,Vector2(640,360),Vector3.ZERO,true,0,Rect2(),false,1.0)
	var gate: Dictionary = pins.pool.a
	t.ok(gate.pin.visible and gate.ds.visible and gate.altitude == 34 and gate.pin.position.y <= 100,
		"an almost vertical climb remains readable above the rider")
	high.pos = Vector3(0,-12,32)
	pins.set_markers([high],"probe")
	pins.update(cam,Vector2(640,360),Vector3.ZERO,true,0,Rect2(),false,1.0)
	t.ok(gate.pin.visible and gate.altitude == -12 and absi(gate.steer) == 1,
		"give the turn and descent from behind")
	var talk := {"id":"a","kind":"quest","pos":Vector3(0,-1.75,-19),"above_speaker":true}
	pins.set_markers([talk],"probe")
	pins.update(cam,Vector2(1280,720),Vector3.ZERO,true,0,Rect2(),false,1.0)
	t.ok(gate.pin.visible and gate.pin.position.y + gate.ds.position.y + gate.ds.size.y <
			cam.unproject_position(talk.pos + Vector3.UP*2.08).y / size.y * 720,
		"the distance clears the top of the speaker's hat")
	pins.set_markers([{"id":"a","kind":"quest","pos":Vector3(0,0,-12)}],"probe")
	pins.update(cam, Vector2(1280,720), Vector3.ZERO, true, 0, Rect2(), false, 1.0)
	t.ok(pins.pool.a.ds.visible and pins.pool.a.box.visible and not pins.pool.a.sight.visible,
		"return the pooled pin and distance to their normal style")
	pins.set_markers([], "probe")
	pins.set_markers([], "other_story")
	pins.queue_free()
	cam.queue_free()


func _finger(index: int, point: Vector2, down: bool, drag := false) -> void:
	var e: InputEvent = InputEventScreenDrag.new() if drag else InputEventScreenTouch.new()
	e.index = index
	e.position = ui.touch.get_global_transform_with_canvas() * point
	if not drag:
		e.pressed = down
	t.root.push_input(e, true)


func _touch() -> void:
	var hud = ui.scr("hud")
	ui.set_tracker({"title":"T", "objective":"O"})
	hud._update_tracker(0.5, false, false)
	var at: Vector2 = hud.tr_rect.get_center()
	_finger(3, at, true)
	_finger(3, at + Vector2(48, 0), true, true)
	_finger(3, at + Vector2(48, 0), false)
	t.ok(not ui.menu_open and ui.touch.owners.is_empty(), "drag across objective still looks around")
	_finger(4, at, true)
	_finger(4, at, false)
	t.ok(ui.menu_open and menu.cur == "journal", "tap on objective opens journal")
	ui.touch.back()
	await t.frames(2)
	t.ok(not ui.menu_open, "immediate Android Back resumes the game")
