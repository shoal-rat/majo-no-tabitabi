extends RefCounted
## Keys for the UI: the web edition's action table (`src/core/input.js` BINDINGS) on Godot's InputMap, the web key-code
## names ("KeyW", "ShiftLeft", "Mouse0") that the settings store, key labels (`core.key.<code>`), and the rebinding of
## `src/ui/panels.js` (one chosen key per action, a key another action wears is swapped over to it).
## Godot InputMap actions use the web action names; missing ones are added here, existing ones are only re-bound for
## the rebindable actions. If an input system exists (`G.sys("input")` with rebind/apply_bindings/key_label), it wins.

const DEFAULTS := {
	"forward": ["KeyW", "ArrowUp"], "back": ["KeyS", "ArrowDown"], "left": ["KeyA", "ArrowLeft"], "right": ["KeyD", "ArrowRight"],
	"jump": ["Space"], "descend": ["KeyC", "ControlLeft"], "sprint": ["ShiftLeft", "ShiftRight"], "autoForward": [],
	"broom": ["KeyF"], "interact": ["KeyE"], "dodge": ["KeyQ"], "attack": ["Mouse0"], "cast": ["Mouse2"], "guard": ["KeyR"],
	"heal": ["KeyX"], "summon": ["KeyZ"], "ultimate": ["KeyG"], "lock": ["Mouse1", "KeyT"], "wheel": ["Tab"],
	"thread": ["KeyZ"], "rewind": ["KeyG"],
	"el1": ["Digit1"], "el2": ["Digit2"], "el3": ["Digit3"], "el4": ["Digit4"], "el5": ["Digit5"], "el6": ["Digit6"],
	"el7": ["Digit7"], "el8": ["Digit8"],
	"map": ["KeyM"], "journal": ["KeyJ"], "spellbook": ["KeyB"], "pause": ["Escape", "KeyP"],
	"confirm": ["KeyE", "Space", "Enter", "Mouse0"], "cancel": ["Escape", "Backspace"],
	"uiUp": ["KeyW", "ArrowUp"], "uiDown": ["KeyS", "ArrowDown"], "uiLeft": ["KeyA", "ArrowLeft"], "uiRight": ["KeyD", "ArrowRight"],
}
## the actions a player may rebind, in the settings' order (web REBIND)
const REBIND: Array[String] = ["forward", "back", "left", "right", "jump", "descend", "sprint", "dodge", "broom", "interact",
	"attack", "cast", "guard", "heal", "lock", "summon", "ultimate", "wheel", "map", "journal", "spellbook", "autoForward"]
## keys the capture accepts (web CAPTURE_CODES) and the ones it never binds
const NO_BIND := ["Escape", "Enter", "NumpadEnter", "Backspace", "MetaLeft", "MetaRight", "Tab", "F5", "F11", "F12"]

const SIDED := ["ShiftLeft", "ShiftRight", "ControlLeft", "ControlRight", "AltLeft", "AltRight", "MetaLeft", "MetaRight"]
const _NAMED := {
	"Space": KEY_SPACE, "Enter": KEY_ENTER, "NumpadEnter": KEY_KP_ENTER, "Escape": KEY_ESCAPE, "Backspace": KEY_BACKSPACE,
	"Tab": KEY_TAB, "CapsLock": KEY_CAPSLOCK, "ArrowUp": KEY_UP, "ArrowDown": KEY_DOWN, "ArrowLeft": KEY_LEFT, "ArrowRight": KEY_RIGHT,
	"Backquote": KEY_QUOTELEFT, "Minus": KEY_MINUS, "Equal": KEY_EQUAL, "BracketLeft": KEY_BRACKETLEFT,
	"BracketRight": KEY_BRACKETRIGHT, "Backslash": KEY_BACKSLASH, "Semicolon": KEY_SEMICOLON, "Quote": KEY_APOSTROPHE,
	"Comma": KEY_COMMA, "Period": KEY_PERIOD, "Slash": KEY_SLASH, "PageUp": KEY_PAGEUP, "PageDown": KEY_PAGEDOWN, "NumpadAdd": KEY_KP_ADD, "NumpadSubtract": KEY_KP_SUBTRACT,
	"NumpadMultiply": KEY_KP_MULTIPLY, "NumpadDivide": KEY_KP_DIVIDE, "NumpadDecimal": KEY_KP_PERIOD,
	"ShiftLeft": KEY_SHIFT, "ShiftRight": KEY_SHIFT, "ControlLeft": KEY_CTRL, "ControlRight": KEY_CTRL,
	"AltLeft": KEY_ALT, "AltRight": KEY_ALT, "MetaLeft": KEY_META, "MetaRight": KEY_META,
}

## the settings store (mv_settings.gd instance); set by the ui system
var settings
## web codes pressed this frame / held now (fed by the ui system's _input)
var pressed: Dictionary = {}
var held: Dictionary = {}
var any_pressed := false
var _rep := {"u": 0.0, "d": 0.0, "l": 0.0, "r": 0.0}
var U := false
var D := false
var L := false
var R := false
var label_fn: Callable   # (key, args) -> String
var on_rebound: Callable

# Pad edges never enter the raw keyboard dictionaries used by rebinding.
const PAD_ACTION := {
	"pause": "Start", "map": "Back", "confirm": "A", "cancel": "B", "wheel": "Left",
	"uiLeft": "Left", "uiRight": "Right", "uiUp": "Up", "uiDown": "Down",
}
const PAD_LABEL := {
	"pause": "Start", "map": "Back", "confirm": "A", "cancel": "B", "wheel": "←",
	"attack": "RT", "cast": "LT", "dodge": "B", "broom": "Y", "guard": "↓", "heal": "↑",
	"jump": "A", "descend": "RB", "sprint": "LB", "interact": "X", "lock": "RS", "autoForward": "→",
	"thread": "LS", "summon": "LS", "rewind": "→", "ultimate": "→",
}
const PAD_BUTTON := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start", JOY_BUTTON_RIGHT_STICK: "RS", JOY_BUTTON_LEFT_STICK: "LS",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_LEFT: "Left", JOY_BUTTON_DPAD_RIGHT: "Right",
	JOY_BUTTON_DPAD_UP: "Up", JOY_BUTTON_DPAD_DOWN: "Down",
}
const PAD_NAV := {
	"ArrowLeft": "Left", "ArrowRight": "Right", "ArrowUp": "Up", "ArrowDown": "Down",
	"KeyQ": "LB", "KeyE": "RB", "Tab": "Y", "KeyF": "X", "KeyX": "RS",
	"Equal": "RT", "Minus": "LT", "PageUp": "LT", "PageDown": "RT",
	"Escape": "B", "Enter": "A", "F1": "LS",
}
var using_pad := false
var _device := -1
var _pad_down := {}
var _pad_taps := {}
var _stick_dir := ""
var _stick_tap := ""
var left_stick := Vector2.ZERO
var right_stick := Vector2.ZERO


# ---- code <-> InputEvent ----

static func code_to_event(code: String) -> InputEvent:
	if code.begins_with("Mouse"):
		var m := InputEventMouseButton.new()
		var n := int(code.substr(5))
		m.button_index = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2][clampi(n, 0, 4)]
		return m
	var k := InputEventKey.new()
	var kc := code_keycode(code)
	if kc == KEY_NONE:
		return null
	k.physical_keycode = kc
	if SIDED.has(code):
		k.location = KEY_LOCATION_LEFT if code.ends_with("Left") else KEY_LOCATION_RIGHT
	return k


static func code_keycode(code: String) -> Key:
	if code.begins_with("Key") and code.length() == 4:
		return OS.find_keycode_from_string(code.substr(3))
	if code.begins_with("Digit") and code.length() == 6:
		return (KEY_0 + int(code.substr(5))) as Key
	if code.begins_with("Numpad") and code.length() == 7 and code.substr(6).is_valid_int():
		return (KEY_KP_0 + int(code.substr(6))) as Key
	if code.begins_with("F") and code.substr(1).is_valid_int():
		return (KEY_F1 + int(code.substr(1)) - 1) as Key
	return _NAMED.get(code, KEY_NONE)


## The web code of an input event ("" when it has none).
static func event_code(e: InputEvent) -> String:
	if e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_LEFT: return "Mouse0"
			MOUSE_BUTTON_MIDDLE: return "Mouse1"
			MOUSE_BUTTON_RIGHT: return "Mouse2"
			MOUSE_BUTTON_XBUTTON1: return "Mouse3"
			MOUSE_BUTTON_XBUTTON2: return "Mouse4"
		return ""
	if not (e is InputEventKey):
		return ""
	var kc: Key = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
	if kc >= KEY_A and kc <= KEY_Z:
		return "Key" + OS.get_keycode_string(kc)
	if kc >= KEY_0 and kc <= KEY_9:
		return "Digit%d" % (kc - KEY_0)
	if kc >= KEY_KP_0 and kc <= KEY_KP_9:
		return "Numpad%d" % (kc - KEY_KP_0)
	if kc >= KEY_F1 and kc <= KEY_F12:
		return "F%d" % (kc - KEY_F1 + 1)
	var side := "Right" if e.location == KEY_LOCATION_RIGHT else "Left"
	match kc:
		KEY_SHIFT: return "Shift" + side
		KEY_CTRL: return "Control" + side
		KEY_ALT: return "Alt" + side
		KEY_META: return "Meta" + side
	for n in _NAMED:
		if _NAMED[n] == kc and not SIDED.has(n):
			return n
	return ""


# ---- labels ----

func _t(key: String, args := {}) -> String:
	return label_fn.call(key, args) if label_fn.is_valid() else key


func has_text(key: String) -> bool:
	var g = Engine.get_main_loop().root.get_node_or_null("G") if Engine.get_main_loop() else null
	if g and g.has_method("has_text"):
		return g.has_text(key)
	return _t(key) != key


## Label of one code ('KeyW' -> 'W', 'Mouse0' -> the locale's word for it; '' -> unbound).
func code_label(c: String) -> String:
	if using_pad and c in ["Escape", "Enter", "Tab"]:
		return PAD_NAV[c]
	if c in ["Enter", "Space", "Escape"]:
		var inp = _input_sys()
		if inp and inp.get("touch") == true:
			if c == "Space":
				return _t("android.screen")
			return _t("android.back" if c == "Escape" else "ui.touch.key.confirm")
	if c == "":
		return _t("ui.settings.keyUnbound")
	if has_text("core.key." + c):
		return _t("core.key." + c)
	if c.begins_with("Key"):
		return c.substr(3)
	if c.begins_with("Digit"):
		return c.substr(5)
	return c


## Key label of an action's first binding, e.g. key_label('interact') -> 'E'.
func key_label(action: String) -> String:
	if using_pad and PAD_LABEL.has(action):
		return PAD_LABEL[action]
	var inp = _input_sys()
	if inp and inp.has_method("key_label"):
		return inp.key_label(action)
	var b := bindings(action)
	return code_label(b[0] if b.size() else "")


func key_labels(action: String) -> Array:
	var out := []
	for c in bindings(action):
		var l := code_label(c)
		if not out.has(l):
			out.append(l)
	return out


## The web codes bound to an action now (InputMap order).
func bindings(action: String) -> Array:
	var out := []
	if not InputMap.has_action(action):
		return out
	for e in InputMap.action_get_events(action):
		var c := event_code(e)
		if c != "" and not out.has(c):
			out.append(c)
	return out


# ---- InputMap ----

## Add every web action that InputMap lacks, with the web defaults (never removes or changes an existing action).
func ensure_actions() -> void:
	for a in DEFAULTS:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a, 0.2)
		for c in DEFAULTS[a]:
			var e := code_to_event(c)
			if e:
				InputMap.action_add_event(a, e)


func _keys() -> Dictionary:
	if settings == null:
		return {}
	var k = settings.get_value("keys", {})
	return k if k is Dictionary else {}


func _default_key(a: String) -> String:
	var l: Array = DEFAULTS.get(a, [])
	return l[0] if l.size() else ""


## Apply settings.keys to the live bindings (boot and after every change). The default alternates (arrow keys,
## ShiftRight, Mouse1) stay bound after the chosen key unless another action now uses them (web applyKeyBindings).
func apply_bindings() -> void:
	var inp = _input_sys()
	if inp and inp.has_method("apply_bindings"):
		inp.apply_bindings()
		_rebound()
		return
	var saved := _keys()
	var want := {}
	for k in REBIND:
		var s = saved.get(k, "")
		want[k] = s if s is String and s != "" and not NO_BIND.has(s) else _default_key(k)
	for k in REBIND:
		if not InputMap.has_action(k):
			continue
		var list := []
		if want[k] != "":
			list.append(want[k])
		for c in DEFAULTS.get(k, []):
			if c == want[k]:
				continue
			var used := false
			for o in REBIND:
				if o != k and want[o] == c:
					used = true
					break
			if not used:
				list.append(c)
		InputMap.action_erase_events(k)
		for c in list:
			var e := code_to_event(c)
			if e:
				InputMap.action_add_event(k, e)
	_rebound()


func _rebound() -> void:
	if on_rebound.is_valid():
		on_rebound.call()


## The other rebindable action whose chosen key is `code`, or "".
func key_owner(action: String, code: String) -> String:
	var keys := _keys()
	for k in REBIND:
		if k != action and str(keys.get(k, _default_key(k))) == code:
			return k
	return ""


## Give `action` the key `code`; the action that wore it gets ours (swap). Returns the swapped action, "" when none,
## or "same" when nothing changed.
func rebind(action: String, code: String) -> String:
	var inp = _input_sys()
	if inp and inp.has_method("rebind"):
		var r = inp.rebind(action, code)
		_rebound()
		return str(r) if r is String else ""
	var keys := _keys().duplicate()
	var mine := str(keys.get(action, _default_key(action)))
	if mine == code:
		return "same"
	var other := key_owner(action, code)
	if other != "":
		keys[other] = mine
	keys[action] = code
	for k in REBIND:
		if keys.has(k) and keys[k] == _default_key(k):
			keys.erase(k)
	if settings:
		settings.set_value("keys", keys)
	apply_bindings()
	return other


func reset_keys() -> void:
	if settings:
		settings.set_value("keys", {})
	apply_bindings()


func _input_sys():
	var g = Engine.get_main_loop().root.get_node_or_null("G") if Engine.get_main_loop() else null
	return g.sys("input") if g else null


# ---- per-frame state (web dom.js K) ----

func release_all() -> void:
	end_frame()
	held.clear()
	_pad_down.clear()
	left_stick = Vector2.ZERO
	right_stick = Vector2.ZERO
	_stick_dir = ""
	for k in _rep:
		_rep[k] = 0.0


func connection_changed(device: int, connected: bool) -> void:
	if not connected and device == _device:
		release_all()
		using_pad = false
		_device = -1


func _pad_edge(key: String, down: bool) -> void:
	if not down:
		_pad_down.erase(key)
	elif not _pad_down.has(key):
		_pad_down[key] = true
		_pad_taps[key] = true
		any_pressed = true


func _pad_input(e: InputEvent) -> void:
	var active: bool = e.pressed if e is InputEventJoypadButton else absf(e.axis_value) > 0.55
	if _device != e.device:
		if not active:
			return
		release_all()
		_device = e.device
	if active:
		using_pad = true
	if e is InputEventJoypadButton:
		if PAD_BUTTON.has(e.button_index):
			_pad_edge(PAD_BUTTON[e.button_index], e.pressed)
		return
	match e.axis:
		JOY_AXIS_LEFT_X: left_stick.x = e.axis_value
		JOY_AXIS_LEFT_Y: left_stick.y = e.axis_value
		JOY_AXIS_RIGHT_X: right_stick.x = e.axis_value
		JOY_AXIS_RIGHT_Y: right_stick.y = e.axis_value
		JOY_AXIS_TRIGGER_LEFT: _pad_edge("LT", e.axis_value > (0.32 if _pad_down.has("LT") else 0.62))
		JOY_AXIS_TRIGGER_RIGHT: _pad_edge("RT", e.axis_value > (0.32 if _pad_down.has("RT") else 0.62))


# Resolve both axes once per frame. A diagonal must not change a slider on the way down.
func _stick_step() -> void:
	var next := ""
	var x := absf(left_stick.x)
	var y := absf(left_stick.y)
	if maxf(x, y) > (0.36 if _stick_dir != "" else 0.58):
		if absf(x - y) < 0.1 and _stick_dir != "":
			return
		if x > y:
			next = "Right" if left_stick.x > 0.0 else "Left"
		else:
			next = "Down" if left_stick.y > 0.0 else "Up"
	if next != _stick_dir:
		_stick_dir = next
		if next != "":
			_stick_tap = next


func feed(e: InputEvent) -> void:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		_pad_input(e)
		return
	if e is InputEventMouseMotion and e.relative.length_squared() >= 16.0:
		using_pad = false
	var c := event_code(e)
	if c == "":
		return
	var down: bool = e.pressed if (e is InputEventKey or e is InputEventMouseButton) else false
	if e is InputEventKey and e.echo:
		return
	if down:
		using_pad = false
		if not held.has(c):
			pressed[c] = true
			any_pressed = true
		held[c] = true
	else:
		held.erase(c)


## Pretend a code was pressed this frame (tests, the gallery).
func press(code: String) -> void:
	pressed[code] = true
	any_pressed = true


func code_pressed(c: String) -> bool:
	return pressed.has(c) or (PAD_NAV.has(c) and (_pad_taps.has(PAD_NAV[c]) or _stick_tap == PAD_NAV[c]))


func code_held(c: String) -> bool:
	return held.has(c) or (PAD_NAV.has(c) and _pad_held(PAD_NAV[c]))


func _pad_held(key: String) -> bool:
	return _pad_down.has(key) or _stick_dir == key


func action_pressed(a: String) -> bool:
	if PAD_ACTION.has(a) and (_pad_taps.has(PAD_ACTION[a]) or (a != "wheel" and _stick_tap == PAD_ACTION[a])):
		return true
	for c in bindings(a) if InputMap.has_action(a) else DEFAULTS.get(a, []):
		if pressed.has(c):
			return true
	return false


func action_held(a: String) -> bool:
	# The stick's left direction only navigates. The wheel needs a physical D-pad press.
	if PAD_ACTION.has(a) and (_pad_down.has(PAD_ACTION[a]) or (a != "wheel" and _stick_dir == PAD_ACTION[a])):
		return true
	for c in bindings(a) if InputMap.has_action(a) else DEFAULTS.get(a, []):
		if held.has(c):
			return true
	return false


func _step(k: String, action: String, rdt: float) -> bool:
	if action_pressed(action):
		_rep[k] = 0.36
		return true
	if action_held(action):
		_rep[k] -= rdt
		if _rep[k] <= 0.0:
			_rep[k] = 0.085
			return true
	return false


## once per frame, before any modal reads it
func tick(rdt: float) -> void:
	_stick_step()
	U = _step("u", "uiUp", rdt)
	D = _step("d", "uiDown", rdt)
	L = _step("l", "uiLeft", rdt)
	R = _step("r", "uiRight", rdt)


## Enter / Space / (E). Mouse clicks are handled by the controls themselves.
func confirm(allow_e := true) -> bool:
	return _pad_taps.has("A") or pressed.has("Enter") or pressed.has("NumpadEnter") or pressed.has("Space") or (allow_e and pressed.has("KeyE"))


func confirm_held() -> bool:
	return _pad_down.has("A") or held.has("Enter") or held.has("Space") or held.has("KeyE")


func cancel() -> bool:
	return _pad_taps.has("B") or pressed.has("Escape") or pressed.has("Backspace")


## forget this frame's presses (the UI used them)
func eat() -> void:
	pressed.clear()
	_pad_taps.clear()
	_stick_tap = ""


func end_frame() -> void:
	eat()
	any_pressed = false
