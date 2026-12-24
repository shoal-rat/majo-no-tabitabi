extends "res://tests/runner.gd"
## The bench of the playing sweeps (tools/audit/play/*.gd): a booted game with a journey that has everything (all three
## episodes behind her, broom, wings, every spell and art), driven by real key, mouse and pad events. A sweep extends this
## file, overrides sweep() and says what it finds with found(); nothing is written to disk.
##   tools/godot.sh --headless --fixed-fps 60 --path . -s res://tools/audit/play/<name>.gd -- --nosave [--seed=n] [--only=a,b]
## Ends with one line: `sweep <name>: n findings, m script errors`.

const MvInput = preload("res://systems/ui/mv_input.gd")
const MEADOW := Vector3(2220.0, 0.0, 60.0)       # open grass by home: nothing happens here by itself

var g
var P
var I
var C
var W
var Q
var S
var ui
var sv
var cam
var opts := {}
var findings: Array[String] = []
var rng := RandomNumberGenerator.new()
var _down := {}


func sweep() -> void:
	pass


func _run() -> void:
	OS.add_logger(faults)
	_current = str(get_script().resource_path).get_file().get_basename()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			opts[a.substr(2).get_slice("=", 0)] = a.substr(a.find("=") + 1)
	rng.seed = int(opts.get("seed", "7"))
	await boot()
	_bind()
	var t0 := Time.get_ticks_msec()
	await sweep()
	var errs := faults.take()
	for e in errs:
		print("  ERROR ", e)
	print("sweep %s: %d findings, %d script errors (%.0f s)" % [_current, findings.size(), errs.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	for f in findings:
		print("  - ", f)
	quit(1 if findings.size() + errs.size() > 0 else 0)


func _bind() -> void:
	g = root.get_node("G")
	P = g.sys("player")
	I = g.sys("input")
	C = g.sys("combat")
	W = g.sys("world")
	Q = g.sys("quests")
	S = g.sys("story")
	ui = g.sys("ui")
	sv = g.sys("save")
	cam = g.sys("camera")
	sv.disabled = true


func found(what: String) -> void:
	findings.append(what)
	print("  FOUND ", what)


func picked(name: String) -> bool:
	return not opts.has("only") or Array(str(opts.only).split(",")).any(func(n): return n in name)


## A journey with everything behind her: all chapters done, free travel, every ability, spell and art, a full purse and bag.
func rich() -> void:
	await sv.flow.start_journey("new")
	var last: String = S.layer.chapter_list().back()
	Q.debug_skip_to(last, Q.defs[last].steps.size() - 1)
	Q.complete(last, {}, true)
	await frames(4)
	for a in ["broom", "guard", "wings", "lamp", "summon"]:
		sv.state.abilities[a] = true
	for id in ["fire", "water", "ice", "wind", "thunder", "earth", "sun", "moon", "shikigami", "kinkan"]:
		sv.state.spells[id] = maxi(2, int(sv.state.spells.get(id, 0)))
	for f in ["majo_named", "majo_repaired", "majo_finished", "story_free"]:
		sv.set_flag(f, true)
	sv.state.inventory["stardust"] = 3000.0
	sv.state.inventory["dango"] = 9.0
	g.emit("story:free", {"chapter": 3})
	await until(func(): return g.mode == "play" and not S.busy, 12.0)
	await frames(30)


# ---- time and place ----------------------------------------------------------------------------------------------------

func ticks(n: int) -> void:
	for i in n:
		await physics_frame


## Game seconds on the interface's clock, so a pause and a slow beat both end.
func until(cond: Callable, sec: float) -> bool:
	var end: float = ui.real_time + sec
	while not cond.call():
		if ui.real_time > end:
			return false
		await process_frame
	return true


func wait(sec: float) -> void:
	var end: float = ui.real_time + sec
	while ui.real_time < end:
		await process_frame


## On her feet at `at` (its height is looked up when it is 0), whole, awake and in play.
func stand(at: Vector3 = MEADOW, yaw := 0.0) -> void:
	keys_up()
	C.clear()
	if P._arena and P._world == P._arena:
		P.use_world()
	if P.dead:
		P.revive()
	if P.on_broom:
		P.dismount_broom("test")
	W.settle(at)
	P.put(Vector3(at.x, at.y if at.y != 0.0 else W.height_at(at.x, at.z) + 0.05, at.z))
	P.hp = P.max_hp
	P.mana = P.max_mana
	P.stam.fill()
	P.yaw = yaw
	cam.set_behind(yaw)
	cam.snap()
	await ticks(8)


# ---- keys, as the system sends them ------------------------------------------------------------------------------------

func key(code: String, down: bool) -> void:
	if down:
		_down[code] = true
	else:
		_down.erase(code)
	var e := MvInput.code_to_event(code)
	if e is InputEventKey:
		e.keycode = e.physical_keycode
	e.pressed = down
	Input.parse_input_event(e)


func tap(code: String, hold := 2, after := 2) -> void:
	key(code, true)
	await frames(hold)
	key(code, false)
	await frames(after)


func pad(button: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.device = 0
	e.pressed = down
	Input.parse_input_event(e)


func pad_tap(button: int, after := 2) -> void:
	pad(button, true)
	await frames(2)
	pad(button, false)
	await frames(after)


func keys_up() -> void:
	for c in _down.keys():
		key(c, false)
	I.sim_release_all()


# ---- to the title and back ---------------------------------------------------------------------------------------------

## Back to the title and in again by its first row, the way a player does it. The journey and the settings are read from
## `folder`.
func by_title(folder: String) -> void:
	g.params["save-dir"] = folder
	g.params["title"] = "1"
	g.restart()
	await frames(2)
	var end := Time.get_ticks_msec() + 120000
	while not (g.booted_ok and g.mode == "title") and Time.get_ticks_msec() < end:
		await process_frame
	_bind()
	await frames(20)
	for i in 200:
		if g.mode != "title":
			break
		ui.input.press("Enter")
		await frames(3)
	while not (sv.started and g.mode == "play") and Time.get_ticks_msec() < end:
		await process_frame
	await frames(60)
	for e in faults.take():
		found("title and back: %s" % e)


# ---- what must be the same afterwards ----------------------------------------------------------------------------------

func snapshot() -> Dictionary:
	var st = ui.screens.stage
	return {"mode": g.mode, "control": P.control, "paused": paused, "scale": Engine.time_scale, "modals": ui.modals.size(),
		"depth": ui._menu_depth, "letterbox": st.lb_on, "cine": cam.cinematic_active, "talk": ui.screens.dialogue.active,
		"wheel": ui.wheel_open, "muffled": float(g.sys("audio").duck.lp) < 12000.0}


func differ(a: Dictionary, b: Dictionary, skip: Array = []) -> String:
	var out: PackedStringArray = []
	for k in a:
		if not skip.has(k) and a[k] != b[k]:
			out.append("%s %s → %s" % [k, a[k], b[k]])
	return ", ".join(out)
