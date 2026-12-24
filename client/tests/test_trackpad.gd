extends RefCounted
## Synthetic macOS pan/magnify and keyboard input against the real camera,
## gameplay and menu. Run with --fixed-fps 60 --nosave.
const Pad = preload("res://systems/input/trackpad.gd")
var t
var g
var inp
var ui
var spells
var menu


func _pan(at: Vector2, delta: Vector2) -> InputEventPanGesture:
	var e := InputEventPanGesture.new()
	e.position = at
	e.delta = delta / Pad.POINTS
	return e


func _pinch(at: Vector2, factor: float) -> InputEventMagnifyGesture:
	var e := InputEventMagnifyGesture.new()
	e.position = at
	e.factor = factor
	return e


func _stroke() -> void:
	var pad := Pad.new()
	pad.configure({}, false, false)
	t.ok(not pad.enabled, "auto keeps a non-Mac desktop untouched")
	pad.configure({}, true, false)
	t.ok(pad.enabled, "Mac enables gestures automatically")
	t.eq(pad.swipe(Vector2(0, 15), "spell", 100), 0, "noise below threshold")
	t.eq(pad.swipe(Vector2(1, 36), "spell", 110), 1, "pan accumulates")
	var count := 0
	for k in 50:
		count += absi(pad.swipe(Vector2(0, 70 - k), "spell", 120 + 13 * k))
	t.eq(count, 0, "a long inertial tail cannot advance more than once")
	t.eq(pad.swipe(Vector2(-70, 5), "spell", 1020), 0, "horizontal drift never changes magic")
	t.eq(pad.swipe(Vector2(0, 200), "spell", 1030), 0, "a sideways swipe cannot become vertical")
	t.eq(pad.swipe(Vector2(-70, 5), "tabs", 1390), -1, "horizontal header swipe turns a page")
	t.eq(pad.swipe(Vector2(1, 120), "spell", 1400), 0, "no cross-panel momentum")
	pad.configure({"trackpadMode":"on", "trackpadReverse":true}, false, false)
	t.eq(pad.swipe(Vector2(0, 100), "spell", 1700), -1, "invert only magic")
	t.eq(pad.swipe(Vector2(0, 100), "craft", 2100), 1, "craft direction independent")
	pad.configure({"trackpadMode":"on", "trackpadSwipe":false}, true, false)
	t.eq(pad.swipe(Vector2(0, 80), "spell", 2400), 0, "switching can be disabled")
	t.eq(pad.swipe(Vector2(85, 0), "tabs", 2700), 1, "header navigation still works")
	pad.magnify(1.25, 3000)
	t.ok(is_equal_approx(pad.zoom, 0.8), "positive pinch approaches")
	pad.magnify(0, 3000)
	pad.magnify(NAN, 3000)
	t.ok(is_equal_approx(pad.zoom, 0.8), "bad pinch values ignored")
	pad.magnify(100, 3010)
	t.eq(pad.zoom, 0.72, "near limit")
	for i in 5:
		pad.magnify(0.5, 3050 + i)
	t.eq(pad.zoom, 1.4, "far limit")
	pad.configure({"trackpadMode":"on"}, true, true)
	t.ok(not pad.enabled and pad.zoom == 1.0, "touchscreens keep their own gesture recognizer")


func run(runner) -> void:
	t = runner
	_stroke()
	await t.boot()
	g = t.root.get_node("G")
	inp = g.sys("input")
	ui = g.sys("ui")
	spells = g.sys("spells")
	menu = ui.scr("menu")
	g.mode = "play"
	var p = g.sys("player")
	p.teleport(p.use_arena() + Vector3.UP)
	spells.learn("wind", 2, true)
	spells.learn("water", 2, true)
	spells.select("wind")
	await t.frames(12)
	var original = ui.settings.get_value("trackpadMode")
	ui.settings.set_value("trackpadMode", "on")
	if ui.touch != null:
		t.ok(not inp.trackpad.enabled, "Android cannot acquire desktop gestures from imported settings")
		t.ok(not inp.bindings.cast.has("KeyV"), "no extra desktop keys on mobile")
		ui.settings.set_value("trackpadMode", original)
		return
	_bindings()
	await _gameplay()
	await _menu()
	ui.settings.set_value("trackpadMode", original)
	inp.locked = false


func _bindings() -> void:
	t.eq(ui.input.bindings("cast"), ["Mouse2","KeyV"], "right click remains available")
	t.eq(inp.key_label("cast"), "V", "HUD surfaces the keyboard casting shortcut")
	t.eq(inp.key_label("lock"), "T", "lock-on without the middle mouse button")
	t.eq(inp.element_hint(4), "4", "a desktop selection hint uses the actual wind slot")
	var labels: Dictionary = inp._pad_hints
	inp.set_pad_hints({"wheel": "←", "cast": "LT"})
	t.eq(inp.element_hint(4), "←", "a controller opens the wheel, never a keyboard digit")
	inp.set_pad_hints(labels)
	t.ok(InputMap.action_has_event("attack", inp.code_event("KeyK")), "hold K to repeat")
	ui.input.rebind("jump", "KeyV")
	t.ok(not inp.bindings.cast.has("KeyV") and inp.bindings.jump[0] == "KeyV", "a custom primary key takes priority")
	ui.input.reset_keys()
	ui.input.rebind("cast", "KeyH")
	t.eq(inp.key_label("cast"), "H", "custom cast shown, default shortcut withdrawn")
	t.ok(not inp.bindings.cast.has("KeyV"), "no unexpected second cast key")
	ui.input.reset_keys()
	ui.settings.set_value("trackpadMode", "off")
	t.ok(not inp.trackpad.enabled and not inp.bindings.attack.has("KeyK"), "off removes extras immediately")
	t.eq(inp.bindings.cast, ["Mouse2"], "disabling restores mouse bindings")
	ui.settings.set_value("trackpadMode", "on")
	t.eq(inp.keys, {}, "keyboard assistance is never saved as a rebind")


func _key(code: String, down: bool) -> void:
	var event: InputEventKey = inp.code_event(code)
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _gameplay() -> void:
	var cam = g.sys("camera")
	var pan := _pan(Vector2(410,320), Vector2(1,77))
	var first: String = spells.selected
	t.root.push_input(pan, true)
	await t.frames(3)
	t.ok(spells.selected != first, "native pan reaches the spell tick")
	var second: String = spells.selected
	inp.trackpad._last = Time.get_ticks_msec()   # momentum follows without a rest, however busy this machine is
	t.root.push_input(pan, true)
	await t.frames(3)
	t.eq(spells.selected, second, "momentum cannot skip another element")
	inp.locked = true
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(32,-12)
	inp.take_look()
	inp._unhandled_input(motion)
	t.eq(inp.take_look(), motion.relative, "one finger orbit needs no click")
	_key("KeyV", true)
	t.ok(inp.held("cast"), "physical V holds the bound action")
	inp._unhandled_input(motion)
	t.eq(inp.take_look(), Vector2(24,-9), "aim uses lower gain without adding lag")
	await t.frames(3)
	t.ok(spells.charging, "hold enters real spell charge")
	inp.trackpad_play(pan, 16000)
	t.eq(spells._wheel, 0, "charge protects current spell")
	_key("KeyV", false)
	await t.frames(5)
	t.ok(not spells.charging and not inp.held("cast"), "release finishes charging")
	_key("KeyK", true)
	await t.frames(3)
	t.ok(inp.held("attack"), "physical K drives the ordinary repeat action")
	_key("KeyK", false)
	t.ok(not inp.held("attack"), "K release stops repeating")
	var cr = g.sys("craft")
	var prev = cr.mode
	cr.mode = "hold"
	inp.trackpad_play(pan, 17000)
	t.eq(cr._wheel, -1.0, "the star thread receives the stroke instead")
	t.eq(spells._wheel, 0, "craft and spell cannot consume the same pan")
	cr._wheel = 0.0
	cr.mode = prev
	var wheel = ui.scr("wheel")
	wheel.open_wheel(true)
	inp.trackpad_play(pan, 18000)
	t.eq(spells._wheel, 0, "wheel owns its selection")
	wheel.close_wheel(false)
	t.root.push_input(_pinch(Vector2(300,300), 1.3), true)
	await t.frames(20)
	t.ok(inp.trackpad.zoom < 0.8 and cam._gesture_distance < 0.9, "free camera eases in on pinch")
	var zero = inp.code_event("Digit0")
	zero.pressed = true
	inp._unhandled_input(zero)
	t.eq(inp.trackpad.zoom, 1.0, "zero restores normal distance")
	inp.rebind("jump", "Digit0")
	inp.trackpad.zoom = 1.25
	inp._unhandled_input(zero)
	t.eq(inp.trackpad.zoom, 1.25, "a rebound zero keeps its chosen action")
	inp.reset_keys()
	inp.trackpad.zoom = 1.0
	inp.pointer_denied = true
	inp.locked = false
	inp.take_look()
	inp._unhandled_input(motion)
	t.eq(inp.take_look(), motion.relative, "browser fallback does not require click-and-drag")
	inp.pointer_denied = false
	inp._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.eq(inp.take_look(), Vector2.ZERO, "no leftover camera delta after losing focus")


func _menu() -> void:
	ui.open_menu("map")
	await t.frames(25)
	var map = menu.panes.map
	map.view.cx = 0.0
	map.view.cz = 0.0
	map.view.zoom = 2.0
	var local: Vector2 = map.vw.size * Vector2(0.58,0.35)
	var point: Vector2 = map.vw.get_global_transform_with_canvas() * local
	var zoom: float = map.view.zoom
	var origin: Vector2 = (local - map.vw.size * 0.5) / (map._base_scale() * zoom)
	map._drag = {"moved":false}
	t.root.push_input(_pinch(point, 1.25), true)
	var at: Vector2 = Vector2(map.view.cx,map.view.cz) + (local - map.vw.size * 0.5) / (map._base_scale() * map.view.zoom)
	t.ok(map.view.zoom > zoom and at.distance_to(origin) < 0.1, "map keeps the point under the fingers")
	t.ok(map._drag == null, "pinch cancels a tap-to-pin")
	var cx: float = map.view.cx
	var cz: float = map.view.cz
	map._fly = {"t":0.0}
	t.root.push_input(_pan(point, Vector2(16,-12)), true)
	t.ok(map.view.cx > cx and map.view.cz < cz and map._fly == null, "pan cancels a flight and moves both axes")
	map._fly = null
	t.eq(inp.trackpad.zoom, 1.0, "menu zoom cannot move the game camera")
	var header: Vector2 = menu.tabs_box.get_global_transform_with_canvas() * (menu.tabs_box.size * 0.5)
	var pan := _pan(header, Vector2(105,0))
	menu.trackpad_input(pan, inp.trackpad, 22000)
	menu.trackpad_input(pan, inp.trackpad, 22010)
	t.eq(menu.cur, "journal", "one page for a whole tab swipe")
	menu.select("settings")
	var view = menu._settings_view
	var idx: int = view.index_of("trackpadMode")
	t.ok(idx >= 0, "settings expose trackpad preferences")
	if idx >= 0:
		view.set_sel(idx, true)
		t.ok(view.detail.text.contains("V") and view.detail.text.contains("K") and not view.detail.text.contains("{"), "guide shows actual bindings")
		view.set_sel(view.index_of("forward"), true)
		await t.frames(22)
		var scroll: ScrollContainer = view.scroll
		var pointer: Vector2 = scroll.get_global_transform_with_canvas() * (scroll.size * 0.5)
		var motion := InputEventMouseMotion.new()
		motion.position = pointer
		motion.global_position = pointer
		t.root.push_input(motion, true)
		t.root.push_input(_pan(pointer,Vector2(0,68)), true)
		t.ok(scroll.scroll_vertical >= 62 and scroll.scroll_vertical <= 74, "one list scroll even over a keycap row")
		t.eq(menu.cur, "settings", "vertical scrolling below the header keeps the page")
	menu.close()
	await t.frames(4)
