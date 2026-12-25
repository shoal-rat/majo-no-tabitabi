extends Node
## Input: the web edition's named actions (src/core/input.js BINDINGS) as a Godot InputMap, plus a virtual source by
## action name (tests, captures, the Android touch layer) and the gamepad.
##
##   var inp = G.sys("input")
##   inp.held("sprint")  inp.pressed("jump")  inp.released("attack")      # gameplay actions are silent unless G.mode == "play"
##   inp.move_x / inp.move_y   (-1..1, right / forward; keys win over the stick, the stick is analog)
##   inp.take_look() -> Vector2  (mouse pixels + stick look since the last call; the camera takes it each frame)
##
## Key rebinding follows the web settings page (src/ui/panels.js). This system owns the bindings; the ui settings page
## calls it (systems/ui/mv_input.gd delegates rebind / apply_bindings / key_label / reset_keys here).
##   The one format: setting "keys" = {action: web code} with only the player's changes (an action missing from it, or
##   with an empty / unbindable code, uses its default), setting "sprintMode" = "hold" | "toggle". Codes are the web's
##   KeyboardEvent.code names ("KeyW", "ShiftLeft", "Mouse0" …), so saves and the key labels ("core.key.<code>") carry
##   over unchanged. Settings live in G.sys("save") when there is one, else in the ui's settings store, else here.
##   rebind(action, code) -> the action that had the key (it gets ours: the swap), "" for a plain change, "same" when
##   nothing changed (same key, an unbindable key or action). A "settings:changed" event with other keys re-applies.
##
## "pressed" lasts exactly one physics tick: this node runs its physics step first (process_physics_priority -100) and
## the player reads it in its own physics step.

const Trackpad = preload("res://systems/input/trackpad.gd")
const Split = preload("res://systems/input/split.gd")
const DEFAULT_BINDINGS := {
	# gameplay
	"forward": ["KeyW", "ArrowUp"], "back": ["KeyS", "ArrowDown"], "left": ["KeyA", "ArrowLeft"], "right": ["KeyD", "ArrowRight"],
	"jump": ["Space"], "descend": ["KeyC", "ControlLeft"], "sprint": ["ShiftLeft", "ShiftRight"], "autoForward": [],
	"broom": ["KeyF"], "interact": ["KeyE"], "dodge": ["KeyQ"], "attack": ["Mouse0"], "cast": ["Mouse2"], "guard": ["KeyR"],
	"heal": ["KeyX"], "summon": ["KeyZ"], "ultimate": ["KeyG"], "lock": ["Mouse1", "KeyT"], "wheel": ["Tab"],
	"thread": ["KeyZ"], "rewind": ["KeyG"],   # always the summon and ultimate keys (split.gd): one row each in the settings
	"craftTurn": [], "craftTilt": [], "craftNear": [], "craftFar": [],
	"el1": ["Digit1"], "el2": ["Digit2"], "el3": ["Digit3"], "el4": ["Digit4"], "el5": ["Digit5"], "el6": ["Digit6"],
	"el7": ["Digit7"], "el8": ["Digit8"],
	# always available
	"map": ["KeyM"], "journal": ["KeyJ"], "spellbook": ["KeyB"], "pause": ["Escape", "KeyP"],
	"confirm": ["KeyE", "Space", "Enter", "Mouse0"], "cancel": ["Escape", "Backspace"],
	"uiUp": ["KeyW", "ArrowUp"], "uiDown": ["KeyS", "ArrowDown"], "uiLeft": ["KeyA", "ArrowLeft"], "uiRight": ["KeyD", "ArrowRight"],
}
const ALWAYS := ["map", "journal", "spellbook", "pause", "confirm", "cancel", "uiUp", "uiDown", "uiLeft", "uiRight"]
## Rebindable actions, in the settings page's order (web panels.js REBIND; auto-forward starts unbound).
const REBIND := ["forward", "back", "left", "right", "jump", "descend", "sprint", "dodge", "broom", "interact", "attack",
	"cast", "guard", "heal", "lock", "summon", "ultimate", "wheel", "map", "journal", "spellbook", "autoForward"]
## Keys the player may not take (web NO_BIND): menus, the OS and screenshots keep them.
const NO_BIND := ["Escape", "Enter", "NumpadEnter", "Backspace", "MetaLeft", "MetaRight", "Tab", "F5", "F11", "F12"]

## Gamepad (client addition; not rebindable this round). Buttons by JoyButton, triggers as axes. The left stick's click
## is the summon key. The right arm of the cross keeps her going straight ahead; once she knows an art of the ultimate
## key it is that key while she is on foot (_pad_has).
const PAD_BUTTONS := {
	"jump": [JOY_BUTTON_A], "dodge": [JOY_BUTTON_B], "interact": [JOY_BUTTON_X], "broom": [JOY_BUTTON_Y],
	"sprint": [JOY_BUTTON_LEFT_SHOULDER], "thread": [JOY_BUTTON_LEFT_STICK], "summon": [JOY_BUTTON_LEFT_STICK],
	"rewind": [JOY_BUTTON_DPAD_RIGHT], "ultimate": [JOY_BUTTON_DPAD_RIGHT], "descend": [JOY_BUTTON_RIGHT_SHOULDER],
	"lock": [JOY_BUTTON_RIGHT_STICK], "guard": [JOY_BUTTON_DPAD_DOWN], "heal": [JOY_BUTTON_DPAD_UP],
	"wheel": [JOY_BUTTON_DPAD_LEFT], "autoForward": [JOY_BUTTON_DPAD_RIGHT], "map": [JOY_BUTTON_BACK],
	"pause": [JOY_BUTTON_START], "confirm": [JOY_BUTTON_A], "cancel": [JOY_BUTTON_B],
	"uiUp": [JOY_BUTTON_DPAD_UP], "uiDown": [JOY_BUTTON_DPAD_DOWN], "uiLeft": [JOY_BUTTON_DPAD_LEFT], "uiRight": [JOY_BUTTON_DPAD_RIGHT],
}
const PAD_TRIGGERS := {"attack": JOY_AXIS_TRIGGER_RIGHT, "cast": JOY_AXIS_TRIGGER_LEFT}
const STICK_DEAD := 0.18
## Right-stick look speed in "mouse pixels" per second at full tilt (the camera scales pixels by its sensitivity).
const STICK_LOOK_PX := 1250.0

## Live bindings: action -> Array of codes (first = its own key, shown in hints). Mirrors the web BINDINGS object.
var bindings: Dictionary = {}
## Player settings this system owns: keys {action: code} (only the changes) and sprint_mode "hold" | "toggle".
var keys: Dictionary = {}
var sprint_mode := "hold"
var move_x := 0.0
var move_y := 0.0
var any_pressed := false
## true while the mouse is captured (pointer lock).
var locked := false
var touch := preload("res://systems/save/handheld.gd").enabled()

var _default_lists: Dictionary = {}
var _default_keys: Dictionary = {}
var _always: Dictionary = {}
var _vheld: Dictionary = {}
var _vpend_down: Dictionary = {}
var _vpend_up: Dictionary = {}
var _vpressed: Dictionary = {}
var _vreleased: Dictionary = {}
# a virtual press is seen by exactly one physics tick (_vpressed) and exactly one frame (_vframe_*): readers in _process
# must not lose it when a slow frame runs two physics ticks, nor see it twice when frames outrun the ticks
var _vframe_pend: Dictionary = {}
var _vframe_down: Dictionary = {}
var _vframe_upend: Dictionary = {}
var _vframe_up: Dictionary = {}
var _consumed: Dictionary = {}
var _talk_down: Dictionary = {}
var _vmx := 0.0
var _vmy := 0.0
var _look := Vector2.ZERO
var _headless := false
var _pad := -1
var _pad_hints := {}
var trackpad := Trackpad.new()
var split := Split.new()
var hand := preload("res://systems/input/hand_cast.gd").new()
var pointer_denied := false
var _trackpad_auto := false
var _trackpad_mobile := false
var _grab_button := MOUSE_BUTTON_NONE
var _motor_until := 0
var _motor_rank := 0


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # a key let go under a menu is let go; actions stay silent outside play
	process_physics_priority = -100
	process_priority = -100
	_headless = DisplayServer.get_name() == "headless"
	_defaults()
	var k = setting("keys", {})
	keys = (k as Dictionary).duplicate() if k is Dictionary else {}
	sprint_mode = "toggle" if str(setting("sprintMode", "hold")) == "toggle" else "hold"
	_trackpad_auto = OS.has_feature("macos") or G.params.has("web-mac")
	_trackpad_mobile = touch or G.quality.get("web_touch", false) == true
	if not _trackpad_mobile and not _headless:
		hand.source.setup()
	var prefs := {}
	for name in Trackpad.DEFAULTS:
		prefs[name] = setting(name, Trackpad.DEFAULTS[name])
	trackpad.configure(prefs, _trackpad_auto, _trackpad_mobile)
	G.on("settings:changed", _on_settings)
	G.mode_changed.connect(_input_mode)
	Input.joy_connection_changed.connect(_pad_connection)
	apply_bindings()


var _inited := false
var _mem := {}


## The default tables (web BINDINGS); also run when another system calls in before this one's setup.
func _defaults() -> void:
	if _inited:
		return
	_inited = true
	var src: Dictionary = G.data("core.input", {}).get("BINDINGS", {})
	for a in DEFAULT_BINDINGS:
		var list: Array = src.get(a, DEFAULT_BINDINGS[a])
		bindings[a] = list.duplicate()
	for a in src:   # an action the web added since: keep it
		if not bindings.has(a):
			bindings[a] = (src[a] as Array).duplicate()
	for a in ALWAYS:
		_always[a] = true
	for k in REBIND:
		_default_lists[k] = (bindings.get(k, []) as Array).duplicate()
		_default_keys[k] = _default_lists[k][0] if _default_lists[k].size() > 0 else ""


## A control setting (keys, sprintMode, sens, invertY …): the save's, else the ui settings store's, else this system's.
func setting(k: String, fallback = null):
	var save = G.sys("save")
	if save and save.has_method("setting"):
		return save.setting(k, fallback)
	var ui = G.sys("ui")
	var st = ui.get("settings") if ui else null
	if st and st.has_method("get_value"):
		return st.get_value(k, fallback)
	return _mem.get(k, fallback)


func set_setting(k: String, v) -> void:
	var save = G.sys("save")
	if save and save.has_method("set_setting"):
		save.set_setting(k, v)
		return
	var ui = G.sys("ui")
	var st = ui.get("settings") if ui else null
	if st and st.has_method("set_value"):
		st.set_value(k, v)
		return
	_mem[k] = v


func _on_settings(all) -> void:
	if not (all is Dictionary):
		return
	if not all.get("vibration", true):
		_stop_motor()
	var sm := "toggle" if str(all.get("sprintMode", sprint_mode)) == "toggle" else "hold"
	sprint_mode = sm
	var was := trackpad.enabled
	if all.has("trackpadMode"):
		trackpad.configure(all, _trackpad_auto, _trackpad_mobile)
	var k = all.get("keys")
	var rebound: bool = k is Dictionary and k != keys
	if rebound:
		keys = (k as Dictionary).duplicate()
	if rebound or was != trackpad.enabled:
		apply_bindings()
	if was != trackpad.enabled:
		var ui = G.sys("ui")
		if ui and ui.scr("hud"):
			ui.scr("hud").input_changed()


# ---- queries --------------------------------------------------------------------------------------------------------

func _ok(action: String) -> bool:
	if _grab_button != MOUSE_BUTTON_NONE and not _always.has(action) and bindings.has(action) and bindings[action].has("Mouse0"):
		return false
	return _always.has(action) or G.mode == "play"


## Confirm and choice keys also interact, jump, attack or change spells. Godot
## keeps a physical edge for both the idle and physics clocks. A line can end
## between them, so quarantine that button until up, not a time window.
func _physical(action: String) -> bool:
	return not _talk_down.has(action) and InputMap.has_action(action)


func _pad_has(action: String) -> bool:
	if _pad < 0 or action not in ["autoForward", "rewind", "ultimate"]:
		return true
	var p = G.sys("player")
	var arts: bool = p != null and not p.on_broom and split.known("rewind")
	return arts != (action == "autoForward")


func held(action: String) -> bool:
	if not _ok(action):
		return false
	if _vheld.has(action):
		return true
	return _physical(action) and Input.is_action_pressed(action)


func pressed(action: String) -> bool:
	# B cancels the spell wheel. Its gameplay edge must not also start a dodge.
	if not _ok(action) or _consumed.has(action):
		return false
	var edge: bool = (_vpressed if Engine.is_in_physics_frame() else _vframe_down).has(action) or (
			_physical(action) and Input.is_action_just_pressed(action) and split.passes(action) and _pad_has(action))
	if edge and (action == "dodge" or action.begins_with("el")):
		var ui = G.sys("ui")
		if ui and ui.get("wheel_open") == true:
			return false
	return edge


func released(action: String) -> bool:
	if not _ok(action):
		return false
	if (_vreleased if Engine.is_in_physics_frame() else _vframe_up).has(action):
		return true
	return _physical(action) and Input.is_action_just_released(action)


## Forget a press so no later system reacts to it this tick.
func consume(action: String) -> void:
	_consumed[action] = true
	_vframe_pend.erase(action)   # taken in a tick: the frame after it does not see it either


## Mouse pixels (and right-stick look) since the last call. The camera takes it once per frame.
func take_look() -> Vector2:
	var v := _look
	_look = Vector2.ZERO
	return v


func element_hint(slot: int) -> String:
	if touch or not _pad_hints.is_empty():
		return key_label("wheel")
	var direct := key_label("el%d" % slot)
	return key_label("wheel") if direct.is_empty() else direct


# The interaction and quest systems ask gameplay for their labels, even when the UI owns the active hints.
func set_pad_hints(labels: Dictionary) -> void:
	_pad_hints = labels


## Human-readable label of an action's first key ("E", "Shift" …): the locale key core.key.<code> when there is one.
func key_label(action: String) -> String:
	if _pad_hints.has(action):
		return _pad_hints[action]
	if touch and G.has_text("ui.touch.key." + action):
		return G.t("ui.touch.key." + action)
	var list: Array = bindings.get(action, [])
	var c: String = list[0] if list.size() > 0 else ""
	if trackpad.enabled:
		if action == "cast" and list.has("KeyV"):
			c = "KeyV"
		elif action == "lock" and list.has("KeyT") and c == "Mouse1":
			c = "KeyT"
	return code_label(c)


func code_label(c: String) -> String:
	if c == "":
		return ""
	if G.has_text("core.key." + c):
		return G.t("core.key." + c)
	if c.begins_with("Key"):
		return c.substr(3)
	if c.begins_with("Digit"):
		return c.substr(5)
	return c


# ---- per tick ---------------------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if hand.enabled:
		hand.tick(self, Time.get_ticks_msec())
	# virtual presses become visible for exactly this tick
	_vpressed = _vpend_down
	_vreleased = _vpend_up
	_vpend_down = {}
	_vpend_up = {}
	_consumed.clear()
	split.tick(dt, G.mode == "play", _talk_down, _vpressed)
	if not _talk_down.is_empty():
		for a in _talk_down.keys():
			if not Input.is_action_pressed(a) and not Input.is_action_just_released(a) and not Input.is_action_just_pressed(a):
				_talk_down.erase(a)
	_vframe_pend.merge(_vpressed)
	_vframe_upend.merge(_vreleased)
	var play := G.mode == "play"
	var kx := (1.0 if held("right") else 0.0) - (1.0 if held("left") else 0.0)
	var ky := (1.0 if held("forward") else 0.0) - (1.0 if held("back") else 0.0)
	var sx := 0.0
	var sy := 0.0
	if play:
		var st := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
		sx = st.x if absf(_vmx) < 1e-4 else _vmx
		sy = -st.y if absf(_vmy) < 1e-4 else _vmy
	# keys win over the stick (web input.js moveX / moveY)
	move_x = kx if kx != 0.0 else sx
	move_y = ky if ky != 0.0 else sy
	any_pressed = _vpressed.size() > 0


func _process(dt: float) -> void:
	# input runs first each frame (process_priority -100): this frame's readers see the ticks' presses since the last one
	_vframe_down = _vframe_pend
	_vframe_up = _vframe_upend
	_vframe_pend = {}
	_vframe_upend = {}
	if G.mode != "play" or _headless:
		return
	var ui = G.sys("ui")
	if (ui and ui.get("wheel_open") == true) or held("wheel"):
		return
	var st := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	if st != Vector2.ZERO:
		_look += st * STICK_LOOK_PX * dt


func _stick(ax: int, ay: int) -> Vector2:
	var best := Vector2.ZERO
	for dev in Input.get_connected_joypads():
		var v := Vector2(Input.get_joy_axis(dev, ax), Input.get_joy_axis(dev, ay))
		if v.length() > best.length():
			best = v
	var l := best.length()
	if l < STICK_DEAD:
		return Vector2.ZERO
	# rescale past the dead zone so a small push walks slowly (analog walk, like the web touch stick)
	return best / l * minf(1.0, (l - STICK_DEAD) / (1.0 - STICK_DEAD))


## Only the controller actually in use may answer a blow. No motor is left
## running on the previous device when switching to keyboard or pausing.
func _input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.is_pressed() and not event.is_echo():
		if G.mode == "talk":
			for a in bindings:
				if not _always.has(a) and a not in ["forward", "back", "left", "right", "sprint"] and event.is_action_pressed(a):
					_talk_down[a] = true
		elif not _talk_down.is_empty():
			# A fresh press after returning control always wins, even inside one tick.
			for a in _talk_down.keys():
				if event.is_action_pressed(a):
					_talk_down.erase(a)
	if event is InputEventMouseButton and not event.pressed and event.button_index == _grab_button:
		_grab_button = MOUSE_BUTTON_NONE
	if _headless or G.mode != "play":
		return
	var next := _pad
	if event is InputEventJoypadButton and event.pressed:
		next = event.device
	elif event is InputEventJoypadMotion and event.axis_value > 0.5 and (
			event.axis == JOY_AXIS_TRIGGER_LEFT or event.axis == JOY_AXIS_TRIGGER_RIGHT):
		next = event.device
	elif (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		next = -1
	if _pad != next:
		_stop_motor()
		_pad = next


func capture_pointer() -> void:
	if _headless or touch or OS.has_feature("web") or G.params.has("nolock") or G.params.has("offscreen"):
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	locked = true


func _input_mode(m: String) -> void:
	if hand.enabled and m != "play":
		if m == "title":
			hand.set_enabled(self, false)
		else:
			hand.suspend(self)
	_look = Vector2.ZERO
	if m != "play":
		_stop_motor()
		if trackpad.enabled:
			release_pointer()
	elif trackpad.enabled:
		capture_pointer()


func _pad_connection(device: int, connected: bool) -> void:
	if not connected and device == _pad:
		_pad = -1
		_motor_until = 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		hand.focused = true
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_EXIT_TREE:
		hand.focused = false
		if hand.enabled:
			hand.suspend(self)
		_stop_motor()
		_pad = -1
		_look = Vector2.ZERO
		_grab_button = MOUSE_BUTTON_NONE
		trackpad.block(Time.get_ticks_msec())


func _stop_motor() -> void:
	if _pad >= 0 and Time.get_ticks_msec() < _motor_until:
		Input.stop_joy_vibration(_pad)
	_motor_until = 0


func pulse(weak: float, strong: float, duration: float, rank: int) -> void:
	if (_pad < 0 and not touch) or _headless or G.mode != "play" or G.params.has("offscreen") or not setting("vibration", true):
		return
	var now := Time.get_ticks_msec()
	if now < _motor_until and rank <= _motor_rank:
		return
	var sec := clampf(duration, 0.015, 0.12)
	_motor_until = now + roundi(sec * 1000.0)
	_motor_rank = rank
	if _pad >= 0:
		Input.start_joy_vibration(_pad, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), sec)
	elif touch and OS.has_feature("android"):
		Input.vibrate_handheld(roundi(sec * 700.0), clampf(maxf(weak, strong), 0.15, 1.0))


## Route continuous pans once per stroke. Gameplay still commits the selected
## action on its normal tick, with the usual spell and crafting checks.
func trackpad_play(e: InputEventGesture, now: int) -> void:
	var ui = G.sys("ui")
	var cr = G.sys("craft")
	var spells = G.sys("spells")
	var player = G.sys("player")
	var handling: bool = cr != null and cr.get("busy") == true
	if G.mode != "play" or (ui and (ui.wheel_open or ui.is_open)) or held("wheel") or not player or not player.control or player.dead:
		trackpad.block(now)
		return
	if e is InputEventMagnifyGesture:
		trackpad.magnify(e.factor, now)
	elif e is InputEventPanGesture:
		if handling and cr.mode == "hold":
			var step := trackpad.swipe(e.delta * Trackpad.POINTS, "craft", now)
			if step:
				cr.scroll_held(step)
		elif handling or not spells or spells.charging or held("cast") or held("attack"):
			trackpad.block(now)
		else:
			var step := trackpad.swipe(e.delta * Trackpad.POINTS, "spell", now)
			if step:
				spells.scroll_element(step)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if G.mode != "play":
			return
		var captured := locked or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		var aiming := trackpad.enabled and (held("cast") or held("attack"))
		if captured or (trackpad.enabled and pointer_denied) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or aiming:
			_look += e.relative * (trackpad.aim if aiming else 1.0)
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_0:
		if trackpad.enabled and G.mode == "play" and not e.is_command_or_control_pressed() and not keys.values().has("Digit0"):
			trackpad.zoom = 1.0
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and G.mode == "play" and not locked:
		capture_pointer()
		if locked:
			# The click that grabs the pointer is not an attack.
			_grab_button = e.button_index
			get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and (e as InputEventKey).keycode == KEY_ESCAPE and locked:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		locked = false
		G.emit("input:lockLost")


func release_pointer() -> void:
	if locked:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		locked = false


# ---- virtual source (tests, captures, touch) ----------------------------------------------------------------------

## A cancelled finger must not leave a queued press to fire after a menu closes.
func cancel_touch(action: String) -> void:
	_vheld.erase(action)
	_vpend_down.erase(action)
	_vpend_up.erase(action)
	_vpressed.erase(action)
	_vreleased.erase(action)
	_vframe_pend.erase(action)
	_vframe_upend.erase(action)
	_vframe_down.erase(action)
	_vframe_up.erase(action)


func sim_down(action: String) -> void:
	if not _vheld.has(action):
		_vheld[action] = true
		_vpend_down[action] = true


func sim_up(action: String) -> void:
	if _vheld.has(action):
		_vheld.erase(action)
		_vpend_up[action] = true


## One-tick press and release on the following tick.
func sim_tap(action: String) -> void:
	sim_down(action)
	get_tree().create_timer(0.034, true, true).timeout.connect(func(): sim_up(action))


## Analog stick, -1..1 each (x right, y forward).
func sim_move(x: float, y: float) -> void:
	_vmx = clampf(x, -1.0, 1.0)
	_vmy = clampf(y, -1.0, 1.0)


func sim_look(dx: float, dy: float) -> void:
	_look += Vector2(dx, dy)


func sim_release_all() -> void:
	for a in _vheld.keys():
		sim_up(a)
	_vmx = 0.0
	_vmy = 0.0


# ---- rebinding (web src/ui/panels.js) -----------------------------------------------------------------------------

func _cur(k: String) -> String:
	_defaults()
	var c = keys.get(k)
	return str(c) if c is String and c != "" and not NO_BIND.has(c) else str(_default_keys.get(k, ""))


## Apply `keys` to the live bindings and the InputMap. The default alternates (arrow keys, Mouse1, ShiftRight) stay bound
## after the chosen key unless another action now uses them.
func apply_bindings() -> void:
	_defaults()
	var want := {}
	for k in REBIND:
		want[k] = _cur(k)
	for k in REBIND:
		if not bindings.has(k):
			continue
		var list: Array = [want[k]]
		for c in _default_lists.get(k, []):
			if c == want[k]:
				continue
			var used := false
			for o in REBIND:
				if o != k and want[o] == c:
					used = true
					break
			if not used:
				list.append(c)
		if list.size() == 0 or not (list[0] is String) or list[0] == "":
			list = []
		bindings[k] = list
	# Extra keys belong only to default mouse actions. Never take a custom key
	# or write a platform-specific shortcut into a player's shared bindings.
	if trackpad.enabled:
		for action in Trackpad.SHORTCUTS:
			var code: String = Trackpad.SHORTCUTS[action]
			if want[action] == _default_keys[action] and not want.values().has(code):
				bindings[action].append(code)
	for tap in Split.PAIRS:
		bindings[tap] = (bindings[Split.PAIRS[tap]] as Array).duplicate()
	_build_input_map()
	G.emit("input:rebound")


## Give `action` the key `code`. Another rebindable action that had it gets this action's old key (the swap). Returns
## that action's name, true for a plain change, false when nothing changed.
func rebind(action: String, code: String) -> String:
	if not REBIND.has(action) or NO_BIND.has(code) or code == "":
		return "same"
	var mine := _cur(action)
	if mine == code:
		return "same"
	var other = null
	for k in REBIND:
		if k != action and _cur(k) == code:
			other = k
			break
	if other != null:
		keys[other] = mine
	keys[action] = code
	for k in REBIND:
		if keys.has(k) and keys[k] == _default_keys[k]:
			keys.erase(k)
	apply_bindings()
	_store()
	return other if other != null else ""


## The other rebindable action whose chosen key is `code`, or "" (the settings page asks before swapping).
func key_owner(action: String, code: String) -> String:
	for k in REBIND:
		if k != action and _cur(k) == code:
			return k
	return ""


func reset_keys() -> void:
	keys = {}
	apply_bindings()
	_store()


func set_sprint_mode(m: String) -> void:
	sprint_mode = "toggle" if m == "toggle" else "hold"
	_store()


func _store() -> void:
	set_setting("keys", keys.duplicate())
	set_setting("sprintMode", sprint_mode)


func _build_input_map() -> void:
	for a in bindings:
		if InputMap.has_action(a):
			InputMap.action_erase_events(a)
		else:
			InputMap.add_action(a, 0.5)
		for c in bindings[a]:
			var ev := code_event(str(c))
			if ev:
				InputMap.action_add_event(a, ev)
		# Use the same action for down, held and up. Polling a separate axis
		# for held alone loses the rising edge that starts a charged spell.
		if PAD_TRIGGERS.has(a):
			var trigger := InputEventJoypadMotion.new()
			trigger.device = -1
			trigger.axis = PAD_TRIGGERS[a]
			trigger.axis_value = 1.0
			InputMap.action_add_event(a, trigger)
		for b in PAD_BUTTONS.get(a, []):
			var jb := InputEventJoypadButton.new()
			jb.button_index = b
			jb.device = -1
			InputMap.action_add_event(a, jb)


## A web KeyboardEvent.code ("KeyW", "ShiftLeft", "Mouse0" …) as a Godot input event (physical key), or null.
static func code_event(c: String) -> InputEvent:
	if c.begins_with("Mouse"):
		var mb := InputEventMouseButton.new()
		var n := int(c.substr(5))
		mb.button_index = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2][clampi(n, 0, 4)]
		return mb
	var k := InputEventKey.new()
	var code := KEY_NONE
	var loc := KEY_LOCATION_UNSPECIFIED
	if c.length() == 4 and c.begins_with("Key"):
		code = OS.find_keycode_from_string(c.substr(3))
	elif c.length() == 6 and c.begins_with("Digit"):
		code = KEY_0 + int(c.substr(5))
	elif c.begins_with("Numpad") and c.length() == 7:
		code = KEY_KP_0 + int(c.substr(6))
	elif c.length() >= 2 and c.length() <= 3 and c.begins_with("F") and c.substr(1).is_valid_int():
		code = KEY_F1 + int(c.substr(1)) - 1
	else:
		match c:
			"Space": code = KEY_SPACE
			"ShiftLeft": code = KEY_SHIFT; loc = KEY_LOCATION_LEFT
			"ShiftRight": code = KEY_SHIFT; loc = KEY_LOCATION_RIGHT
			"ControlLeft": code = KEY_CTRL; loc = KEY_LOCATION_LEFT
			"ControlRight": code = KEY_CTRL; loc = KEY_LOCATION_RIGHT
			"AltLeft": code = KEY_ALT; loc = KEY_LOCATION_LEFT
			"AltRight": code = KEY_ALT; loc = KEY_LOCATION_RIGHT
			"MetaLeft": code = KEY_META; loc = KEY_LOCATION_LEFT
			"MetaRight": code = KEY_META; loc = KEY_LOCATION_RIGHT
			"CapsLock": code = KEY_CAPSLOCK
			"ArrowUp": code = KEY_UP
			"ArrowDown": code = KEY_DOWN
			"ArrowLeft": code = KEY_LEFT
			"ArrowRight": code = KEY_RIGHT
			"Escape": code = KEY_ESCAPE
			"Enter": code = KEY_ENTER
			"NumpadEnter": code = KEY_KP_ENTER
			"Backspace": code = KEY_BACKSPACE
			"Tab": code = KEY_TAB
			"PageUp": code = KEY_PAGEUP
			"PageDown": code = KEY_PAGEDOWN
			"Backquote": code = KEY_QUOTELEFT
			"Minus": code = KEY_MINUS
			"Equal": code = KEY_EQUAL
			"BracketLeft": code = KEY_BRACKETLEFT
			"BracketRight": code = KEY_BRACKETRIGHT
			"Backslash": code = KEY_BACKSLASH
			"Semicolon": code = KEY_SEMICOLON
			"Quote": code = KEY_APOSTROPHE
			"Comma": code = KEY_COMMA
			"Period": code = KEY_PERIOD
			"Slash": code = KEY_SLASH
			"NumpadAdd": code = KEY_KP_ADD
			"NumpadSubtract": code = KEY_KP_SUBTRACT
			"NumpadMultiply": code = KEY_KP_MULTIPLY
			"NumpadDivide": code = KEY_KP_DIVIDE
			"NumpadDecimal": code = KEY_KP_PERIOD
	if code == KEY_NONE:
		return null
	k.physical_keycode = code
	k.location = loc
	return k
