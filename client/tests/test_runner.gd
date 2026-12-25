extends RefCounted
## The test gate itself (runner.gd, tools/test.sh): game time does not depend on the machine, a file does not meet what the one
## before it left behind, a script error fails its file, and a run without a result is no pass.

var t


func run(tt) -> void:
	t = tt
	var steady := true
	for i in 20:
		await t.process_frame
		steady = steady and is_equal_approx(t.root.get_process_delta_time(), 1.0 / 60.0 * Engine.time_scale)
	t.ok(steady, "every frame is 1/60 s of game time (Godot started with --fixed-fps 60)")
	_errors()
	_no_result()
	await t.boot()
	await _left_on()
	await _journey()


func _errors() -> void:
	var nowhere: Array[ScriptBacktrace] = []
	t.faults._log_error("f", "res://a.gd", 7, "code", "a word", false, Logger.ERROR_TYPE_SCRIPT, nowhere)
	t.faults._log_error("f", "res://a.gd", 8, "code", "", false, Logger.ERROR_TYPE_WARNING, nowhere)
	t.eq(Array(t.faults.take()), ["res://a.gd:7 a word"], "a script error is kept for the file it happens in, a warning is not")
	t.eq(t.faults.take().size(), 0, "and counted once")


## Godot ends with 0 when a script does not load: the shell script looks for the runner's last line.
func _no_result() -> void:
	if not OS.get_name() in ["macOS", "Linux"]:
		return
	var godot := OS.get_environment("GODOT")
	var sh := ProjectSettings.globalize_path("res://tools/test.sh")
	OS.set_environment("GODOT", "/usr/bin/true")
	t.eq(OS.execute("bash", [sh]), 1, "a run that says nothing has failed")
	OS.set_environment("GODOT", "/bin/echo")
	t.eq(OS.execute("bash", [sh, "\ntests: 1 files"]), 0, "one with a result has the engine's exit code")
	OS.set_environment("GODOT", godot)


func _left_on() -> void:
	var g = t.root.get_node("G")
	var ui = g.sys("ui")
	var P = g.sys("player")
	var home: Vector3 = P._spawn()
	P.use_arena()
	g.sys("input").sim_down("forward")
	ui.input.using_pad = true
	g.params["left"] = "1"
	g.mode = "menu"
	Engine.time_scale = 0.2
	await t.renew()
	await t.frames(3)
	t.ok(g.sys("ui") == ui, "switches left on go back without building the game again")
	t.ok(not t.paused and Engine.time_scale == 1.0 and g.mode == "boot" and not ui.input.using_pad and not g.params.has("left"),
		"the clock, the page, the pad and the options are as after a boot")
	g.mode = "play"
	t.ok(not g.sys("input").held("forward") and P.pos.distance_to(home) < 3.0, "no key is held and she stands at her door (%s)" % P.pos)


func _journey() -> void:
	var g = t.root.get_node("G")
	var ui = g.sys("ui")
	var sv = g.sys("save")
	await sv.flow.start_journey("new")
	sv.set_flag("left_behind")
	sv.set_setting("sens", 0.123)
	await t.frames(3)
	await t.renew()
	sv = g.sys("save")
	t.ok(not is_instance_valid(ui) or ui.is_queued_for_deletion() or g.sys("ui") != ui, "a journey is followed by a new game")
	t.ok(g.booted_ok and not sv.started and not sv.flag("left_behind") and g.mode == "boot" and sv.disabled,
		"with nobody's journey begun and nothing being saved")
	t.ok(absf(float(sv.setting("sens")) - 0.123) > 0.01, "and the settings of a first start (%s)" % sv.setting("sens"))
