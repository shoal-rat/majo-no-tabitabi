extends RefCounted
## interact: the "press E" registry (web core/interact.js). Hotspots placed around her: the one in reach with the higher
## priority is offered, out of reach / too high / disabled / broom-only rules hold, the HUD prompt reads "<key>  <verb>",
## the interact action fires it once, a removed hotspot is never offered again, nothing is offered outside play.

var t
var g
var I
var P
var inp


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	I = g.sys("interact")
	P = g.sys("player")
	inp = g.sys("input")
	t.ok(I != null, "interact registered")
	if I == null or P == null:
		return
	var old_mode: String = g.mode
	g.mode = "play"
	await _ticks(2)
	var base: Vector3 = P.pos
	var fired := {"near": 0, "high": 0, "far": 0, "off": 0, "up": 0}
	# priorities far above the story's (8) so nothing else in reach can win
	var near = I.add({"pos": base + Vector3(1.0, 0, 0), "priority": 50, "prompt": "near",
		"on_interact": func(): fired.near += 1})
	var high = I.add({"get_pos": func(_o): return base + Vector3(2.0, 0, 0), "priority": 51, "prompt": func(): return "high",
		"on_interact": func(): fired.high += 1})
	var far = I.add({"pos": base + Vector3(5.0, 0, 0), "priority": 90, "on_interact": func(): fired.far += 1})
	var off = I.add({"pos": base + Vector3(0.5, 0, 0), "priority": 90, "enabled": func(): return false,
		"on_interact": func(): fired.off += 1})
	var up = I.add({"pos": base + Vector3(0.5, 4.0, 0), "priority": 90, "on_interact": func(): fired.up += 1})
	await _ticks(2)
	t.ok(I.current != null and is_same(I.current, high.o), "the higher priority in reach is offered (not too far, disabled, too high)")
	t.ok(str(I._shown).ends_with("high") and str(I._shown).length() > 5, "the prompt reads key + verb (%s)" % I._shown)
	inp.sim_tap("interact")
	await _ticks(3)
	t.eq(fired.high, 1, "the interact action fires the offered hotspot once")
	t.eq(fired.near + fired.far + fired.off + fired.up, 0, "and nothing else")
	high.remove()
	await _ticks(2)
	t.ok(I.current != null and is_same(I.current, near.o), "removed: the next one in reach is offered")
	t.ok(I.trigger() and fired.near == 1, "trigger() fires it as the key would")
	g.mode = "talk"
	await _ticks(2)
	t.ok(I.current == null, "nothing offered outside play")
	# End a line in the idle frame, with its confirm still held when play
	# resumes. Do not feed that same edge to the next physics tick.
	await t.process_frame
	_button("KeyE", true)
	g.mode = "play"
	await _ticks(3)
	t.eq(fired.near, 1, "confirming the last line does not start the same conversation again")
	t.ok(not inp.held("interact"), "the confirm key is down but owned by the conversation")
	_button("KeyE", false)
	await t.process_frame
	_button("KeyE", true)
	await _ticks(2)
	t.eq(fired.near, 2, "a fresh press can reread immediately")
	_button("KeyE", false)
	for key in ["Mouse0", "Space", "Digit1"]:
		var action: String = {"Mouse0": "attack", "Space": "jump", "Digit1": "el1"}[key]
		g.mode = "talk"
		_button(key, true)
		g.mode = "play"
		t.ok(not inp.held(action) and not inp.pressed(action), "dialogue button stays in dialogue: " + key)
		_button(key, false)
		t.ok(not inp.released(action), "dialogue release stays in dialogue: " + key)
		await _ticks(2)
	for h in [near, far, off, up]:
		h.remove()
	await _ticks(2)
	t.ok(I.current == null or not (I.current in [near.o, far.o, off.o, up.o]), "all removed")
	g.mode = old_mode


func _button(code: String, down: bool) -> void:
	var ev: InputEvent = inp.code_event(code)
	if ev is InputEventKey:
		ev.keycode = ev.physical_keycode
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


## physics ticks: the registry picks in _physics_process (headless, process frames outrun the 60 Hz tick)
func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame
