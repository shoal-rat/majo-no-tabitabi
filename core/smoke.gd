extends Node
## Launch smoke for exported builds (docs/systems/ci.md). Two runs of the same binary, one save folder:
##
##   <game> --headless -- --smoke=new  --save-dir=<dir>    boot → title → "new" (a real Enter key event) → chapter 1
##                                                          starts → she turns to a marked heading and plays a few
##                                                          seconds → the save is written → <dir>/smoke-new.json → quit
##   <game> --headless -- --smoke=load --save-dir=<dir>    boot → title lists the save → "continue" → the journey
##                                                          loads → compared with smoke-new.json → <dir>/smoke-load.json
##   A drawn run (no --headless; on this Mac only off-screen, `-- --offscreen`) may add --smoke-shot=<png>.
##
## Exit code 0 = every check passed, 1 = a check failed or the run timed out (--smoke-timeout=<s>, default 900). The
## report names the renderer that ran (a headless run uses the dummy renderer). G._ready adds this node when --smoke is
## given; --smoke implies --title and --save, and the save goes only to --save-dir (default user://smoke/), never to the
## player's own file.

const MARK_YAW := 1.234
const PLAY_SECONDS := 3.0

var phase := ""
var dir := ""
var report := {}
var _done := false


func _ready() -> void:
	name = "smoke"
	process_mode = Node.PROCESS_MODE_ALWAYS
	phase = str(G.params.get("smoke", ""))
	dir = ProjectSettings.globalize_path(str(G.params.get("save-dir", "user://smoke")).trim_suffix("/") + "/")
	report = {"phase": phase, "ok": false, "checks": [], "env": env()}
	var limit := float(G.params.get("smoke-timeout", "900"))
	get_tree().create_timer(limit, true, false, true).timeout.connect(func(): _finish("timeout after %d s" % int(limit)))
	_log("start: %s" % JSON.stringify(report.env))
	_run.call_deferred()


## Where and how this run happened: OS, engine, renderer, build kind.
static func env() -> Dictionary:
	var v := Engine.get_version_info()
	var headless := DisplayServer.get_name() == "headless"
	return {
		# what actually drew: a headless run uses the dummy renderer (nothing is drawn), whatever the project names
		"renderer": "dummy (headless, nothing drawn)" if headless else "%s / %s" % [
			RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name()],
		"game_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"engine": str(v.get("string", "")),
		"os": OS.get_name(),
		"arch": Engine.get_architecture_name(),
		"exported": OS.has_feature("template"),
		"release": OS.has_feature("template_release"),
		"display": DisplayServer.get_name(),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"executable": OS.get_executable_path().get_file(),
	}


func _run() -> void:
	match phase:
		"new":
			await _phase_new()
		"load":
			await _phase_load()
		_:
			_check(false, "known phase (new | load), got '%s'" % phase)
	_finish()


func _phase_new() -> void:
	var sv = G.sys("save")
	if not _check(sv != null, "the save system is present"):
		return
	_check(not sv.disabled and ProjectSettings.globalize_path(sv.dir) == dir, "saves go to the smoke folder only (%s)" % sv.dir)
	_check(not sv.exists(), "the smoke folder holds no save yet (a clean start)")
	if not await _title_pick("new"):
		return
	if not await _until(func(): return G.mode == "play" and sv.started, 600.0, "the new journey starts"):
		return
	_check(not sv.loaded, "a new journey, not a loaded one")
	_chapter_one()
	var P = G.sys("player")
	if P:
		P.yaw = MARK_YAW
	var t0: float = float(sv.state.get("playTime", 0.0))
	await _until(func(): return float(sv.state.get("playTime", 0.0)) >= t0 + PLAY_SECONDS, 120.0, "the play clock runs")
	if P:
		P.yaw = MARK_YAW
	await _shot()
	_check(sv.write(true), "the save is written")
	var stored = sv.peek()
	if not _check(stored is Dictionary, "the save file reads back (%s)" % sv.save_path()):
		return
	report["saved"] = snapshot(stored)
	_check(abs(float(stored.player.yaw) - MARK_YAW) < 0.01, "the save carries the marked heading")
	_check(float(stored.get("playTime", 0.0)) >= PLAY_SECONDS, "the save carries the play time")


func _phase_load() -> void:
	var sv = G.sys("save")
	if not _check(sv != null, "the save system is present"):
		return
	var want = _read(dir + "smoke-new.json")
	if not _check(want is Dictionary and want.get("ok") == true and want.get("saved") is Dictionary,
			"the first run's report is there and passed"):
		return
	_check(sv.exists(), "the save from the first run is on disk")
	if not await _title_pick("continue"):
		return
	if not await _until(func(): return G.mode == "play" and sv.started, 600.0, "the saved journey starts"):
		return
	_check(sv.loaded, "the journey came from the save")
	var got := snapshot(sv.state)
	var P = G.sys("player")
	if P:
		got["live_pos"] = [snappedf(P.pos.x, 0.01), snappedf(P.pos.z, 0.01)]
		got["live_yaw"] = snappedf(float(P.yaw), 0.001)
	report["loaded"] = got
	var problems := compare(want.saved, got)
	for problem in problems:
		_check(false, problem)
	if problems.is_empty():
		_check(true, "the loaded journey matches the save (quests, flags, place, heading, play time)")
	_chapter_one()


## A drawn run (not headless) with --smoke-shot=<png>: save what the game shows, as evidence that it rendered.
func _shot() -> void:
	var path := str(G.params.get("smoke-shot", ""))
	if path == "" or DisplayServer.get_name() == "headless":
		return
	for i in 60:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	if _check(img != null and not img.is_empty(), "a frame was drawn (%s)" % [img.get_size() if img else "none"]):
		_check(img.save_png(path) == OK, "the frame is saved (%s)" % path)
		report["shot"] = path


## Chapter 1 (the first episode) is running: the apprentice quest is tracked and active, the story has a current step.
func _chapter_one() -> void:
	var Q = G.sys("quests")
	var S = G.sys("story")
	if not _check(Q != null and S != null, "quests and story are present"):
		return
	var tracked = Q.tracked_id()
	_check(tracked == "apprentice" and Q.is_active("apprentice"), "chapter 1: the apprentice quest is active (tracked %s)" % [tracked])
	_check(S.current_id() != "", "chapter 1: the story has a current step (%s)" % S.current_id())
	report["chapter"] = {"quest": tracked, "step": S.current_id(), "step_index": Q.step_index("apprentice")}


## The fields compared between the save and the loaded journey.
static func snapshot(st: Dictionary) -> Dictionary:
	var pl: Dictionary = st.get("player", {}) if st.get("player") is Dictionary else {}
	return {
		"quests": st.get("quests", {}),
		"flags": st.get("flags", {}),
		"playTime": float(st.get("playTime", 0.0)),
		"pos": [float(pl.get("x", 0.0)), float(pl.get("z", 0.0))],
		"yaw": float(pl.get("yaw", 0.0)),
	}


## Differences between the saved snapshot and the loaded one ([] = they match).
static func compare(want: Dictionary, got: Dictionary) -> Array:
	var out := []
	for k in ["quests", "flags"]:
		if _norm(want.get(k)) != _norm(got.get(k)):
			out.append("%s differ: saved %s, loaded %s" % [k, want.get(k), got.get(k)])
	if float(got.get("playTime", 0.0)) + 0.001 < float(want.get("playTime", 0.0)):
		out.append("play time went back: saved %.2f, loaded %.2f" % [want.get("playTime"), got.get("playTime")])
	for k in ["pos", "live_pos"]:
		if got.has(k):
			var a: Array = want.get("pos", [0, 0])
			var b: Array = got[k]
			if Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1])) > 0.5:
				out.append("%s differs: saved %s, loaded %s" % [k, a, b])
	for k in ["yaw", "live_yaw"]:
		if got.has(k) and abs(angle_difference(float(want.get("yaw", 0.0)), float(got[k]))) > 0.01:
			out.append("%s differs: saved %.3f, loaded %.3f" % [k, want.get("yaw"), got[k]])
	return out


## JSON text with sorted keys, after a JSON round trip (numbers read from a save are floats, live ones may be ints).
static func _norm(v) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v)), "", true)


## Wait for the title, select `id` with arrow keys and confirm with Enter (real key events through the input path).
func _title_pick(id: String) -> bool:
	var ui = G.sys("ui")
	if not await _until(func(): return G.mode == "title" and ui != null and ui.screens.has("title") and ui.screens.title.open,
			600.0, "the title comes up"):
		return false
	var title = ui.screens.title
	if not await _until(func(): return title.world_ready, 600.0, "the title is ready (world loaded)"):
		return false
	var ids: Array = title.items.map(func(it): return str(it.id))
	report["title_items"] = ids
	var idx := ids.find(id)
	if not _check(idx >= 0, "the title offers '%s' (%s)" % [id, ids]):
		return false
	for i in 8:
		if title.sel == idx:
			break
		await _key(KEY_DOWN if title.sel < idx else KEY_UP)
	if not _check(title.sel == idx, "'%s' is selected" % id):
		return false
	await _key(KEY_ENTER)
	_check(true, "'%s' picked on the title" % id)
	return true


func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		for i in 3:
			await get_tree().process_frame


func _until(cond: Callable, seconds: float, what: String) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end or _done:
			return _check(false, what + " (waited %d s)" % int(seconds))
		await get_tree().process_frame
	return _check(true, what)


func _check(cond: bool, what: String) -> bool:
	report.checks.append({"ok": cond, "what": what, "t": snappedf(Time.get_ticks_msec() / 1000.0, 0.01)})
	_log(("ok   " if cond else "FAIL ") + what)
	return cond


func _finish(why := "") -> void:
	if _done:
		return
	_done = true
	if why != "":
		_check(false, why)
	var fails: Array = report.checks.filter(func(c): return not c.ok)
	report["ok"] = fails.is_empty() and report.checks.size() > 0
	report["env"] = env()
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir + "smoke-%s.json" % phase, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	_log("%s %s (%d checks, %d failed) renderer=%s display=%s" % ["PASS" if report.ok else "FAIL", phase,
		report.checks.size(), fails.size(), report.env.renderer, report.env.display])
	get_tree().quit(0 if report.ok else 1)


static func _read(path: String):
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _log(s: String) -> void:
	print("[smoke] " + s)
