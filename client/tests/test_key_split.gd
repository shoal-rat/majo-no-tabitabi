extends RefCounted
## One key, two arts (systems/input/split.gd): the summon key throws the star thread on a tap and calls the paper birds
## when it is held, the ultimate key lights the past on a tap and raises the pillar of light on a hold. Real key and pad
## events, played on the test ground.

const HOLD_TICKS := 24        # a little over split.TIME at 60 ticks a second

var t
var g
var I
var S
var C
var P


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	I = g.sys("input")
	S = g.sys("spells")
	C = g.sys("craft")
	P = g.sys("player")
	var sv = g.sys("save")
	var keys: Dictionary = I.keys.duplicate()
	var st0: Dictionary = sv.state.duplicate(true)
	g.mode = "play"
	g.params["god"] = true
	P.use_arena()
	sv.state.abilities["broom"] = true
	await _ticks(20)
	await _one_art()
	await _two_arts()
	await _busy_hands()
	await _light()
	await _rebound()
	await _pad()
	await _virtual()
	I.keys = keys
	I.apply_bindings()
	P.use_world()
	g.params.erase("god")
	sv.state = st0
	S._refresh_rows()


## n physics ticks and a whole frame after them: the craft arts read their keys once a frame.
func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame
	await t.frames(2)


## The gesture before the birds leave her hand.
func _birds() -> bool:
	for i in 90:
		if S.arts.cranes != null:
			return true
		await t.physics_frame
	return false


func _key(code: String, down: bool) -> void:
	var e: InputEventKey = I.code_event(code)
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _button(b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = b as JoyButton
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tap(code: String, n := 6) -> void:
	_key(code, true)
	await _ticks(n)
	_key(code, false)
	await _ticks(3)


func _hold(code: String) -> void:
	_key(code, true)
	await _ticks(HOLD_TICKS)
	_key(code, false)
	await _ticks(3)


## Birds home, hands empty, spirit full, on her feet.
func _rest() -> void:
	S.arts.dismiss()
	S._pending.clear()
	S._cd.clear()
	C.drop()
	if P.on_broom:
		P.dismount_broom()
	P.mana = P.max_mana
	P.lock_t = 0.0
	await _ticks(30)


func _thread() -> bool:
	return C.mode != "off"


func _past() -> bool:
	return C.rewind.mode != "off"


func _know(ids: Array) -> void:
	var a: Dictionary = g.sys("save").state.abilities
	for id in ["thread", "rewind", "shikigami", "kinkan"]:
		a[id] = ids.has(id)
	C._abilities.clear()          # what an earlier suite taught her here


func _one_art() -> void:
	_know(["thread"])
	await _rest()
	_key("KeyZ", true)
	await _ticks(2)
	t.ok(_thread(), "with the thread alone, the key throws it on the press")
	_key("KeyZ", false)
	await _rest()
	_know(["shikigami"])
	await _rest()
	_key("KeyZ", true)
	await _ticks(2)
	t.ok(S.arts.cranes != null or not S._pending.is_empty(), "with the birds alone, the key calls them on the press")
	_key("KeyZ", false)
	await _rest()


func _two_arts() -> void:
	_know(["thread", "shikigami", "rewind", "kinkan"])
	await _rest()
	_key("KeyZ", true)
	await _ticks(3)
	t.ok(not C.busy and S.arts.cranes == null and S._pending.is_empty(), "with both, a press waits for the finger")
	t.ok(I.split.progress("summon") > 0.0 and I.split.progress("summon") < 1.0, "the wheel can show how far the hold is")
	_key("KeyZ", false)
	await _ticks(3)
	t.ok(_thread(), "a tap throws the thread")
	t.ok(S.arts.cranes == null and S._pending.is_empty(), "… and leaves the birds alone")
	await _rest()
	await _hold("KeyZ")
	t.ok(await _birds(), "held for a third of a second, it calls the birds")
	t.ok(not C.busy, "… and throws no thread")
	# they are out: nothing to call, so the thread answers at once
	_key("KeyZ", true)
	await _ticks(2)
	t.ok(_thread(), "with the birds already out the press itself throws the thread")
	_key("KeyZ", false)
	await _rest()


## A finger that lets go late, a thread already in the hand, the saddle.
func _busy_hands() -> void:
	_key("KeyZ", true)
	await _ticks(17)
	_key("KeyZ", false)
	await _ticks(3)
	t.ok(_thread(), "a slow tap is still a tap: no gap between the two")
	_key("KeyZ", true)
	await _ticks(2)
	t.ok(not C.busy, "while she has the thread out the key puts it away on the press")
	_key("KeyZ", false)
	await _rest()
	_key("KeyZ", true)
	await _ticks(4)
	g.mode = "menu"
	await _ticks(4)
	_key("KeyZ", false)
	g.mode = "play"
	await _ticks(6)
	t.ok(not C.busy and S.arts.cranes == null, "a page that opens meanwhile swallows the press")
	P.pos.y += 3.0
	P.mount_broom()
	await _ticks(30)
	t.ok(P.on_broom, "she is on the broom")
	_key("KeyZ", true)
	await _ticks(2)
	t.ok(S.arts.cranes != null or not S._pending.is_empty(), "in the saddle there is only one meaning left: the birds, at once")
	_key("KeyZ", false)
	await _rest()


func _light() -> void:
	S.gauge = 0.4
	_key("KeyG", true)
	await _ticks(2)
	t.ok(_past(), "with little light gathered the key looks back on the press")
	_key("KeyG", false)
	await _rest()
	S.gauge = 1.0
	await _tap("KeyG")
	t.ok(_past(), "with the light gathered a tap still looks back")
	t.eq(S.gauge, 1.0, "… and spends nothing")
	await _rest()
	S.gauge = 1.0
	await _hold("KeyG")
	t.eq(S.gauge, 0.0, "a hold spends the gathered light")
	t.ok(not C.busy, "… without looking back")
	for i in 150:             # the pillar holds her for two seconds
		await t.physics_frame
	t.ok(P.control, "… and she has her hands back after it")
	await _rest()


func _rebound() -> void:
	I.rebind("summon", "KeyY")
	t.eq(I.bindings.thread, I.bindings.summon, "the thread moves with the birds' key")
	await _tap("KeyY")
	t.ok(_thread(), "the new key has both arts")
	await _rest()
	await _hold("KeyY")
	t.ok(await _birds(), "… held as well")
	await _rest()
	I.keys = {}
	I.apply_bindings()


func _pad() -> void:
	I._pad = 0
	_button(JOY_BUTTON_LEFT_STICK, true)
	await _ticks(4)
	_button(JOY_BUTTON_LEFT_STICK, false)
	await _ticks(3)
	t.ok(_thread(), "the stick's click taps the thread")
	t.ok(not I.held("sprint"), "… and no longer makes her run")
	await _rest()
	_button(JOY_BUTTON_LEFT_STICK, true)
	await _ticks(HOLD_TICKS)
	_button(JOY_BUTTON_LEFT_STICK, false)
	t.ok(await _birds(), "held in, it calls the birds")
	await _rest()
	I._pad = 0
	_button(JOY_BUTTON_DPAD_RIGHT, true)
	await _ticks(2)
	_button(JOY_BUTTON_DPAD_RIGHT, false)
	await _ticks(3)
	t.ok(_past(), "on foot the cross' right arm looks back")
	t.ok(not P.auto_fwd, "… and does not set her walking")
	await _rest()
	P.pos.y += 3.0
	P.mount_broom()
	await _ticks(30)
	I._pad = 0
	_button(JOY_BUTTON_DPAD_RIGHT, true)
	await _ticks(2)
	_button(JOY_BUTTON_DPAD_RIGHT, false)
	await _ticks(3)
	t.ok(P.auto_fwd and not C.busy, "in the saddle it keeps her flying straight ahead")
	P.auto_fwd = false
	await _rest()
	I._pad = -1
	g.sys("ui").input.using_pad = false      # the labels go back to the keyboard


## A touch button names the art it means.
func _virtual() -> void:
	I.sim_tap("summon")
	await _ticks(3)
	t.ok(S.arts.cranes != null or not S._pending.is_empty(), "a named press calls the birds without a wait")
	await _rest()
	I.sim_tap("thread")
	await _ticks(3)
	t.ok(_thread(), "… and throws the thread without one")
	await _rest()
