extends SceneTree
## Headless test runner: `tools/test.sh [--only=name,name…] [--shard=i/n] [--file-timeout=seconds]`. Runs every
## res://tests/test_*.gd, or only the files whose names hold one of the given. A test file extends RefCounted and has
## `func run(t) -> void` (sync or async); `t` is this runner (t.ok / t.eq / t.fail / t.frames). Tests that need the game
## call `await t.boot()` first, which loads the main scene and waits for G.booted.
## Every file finds the game as it is after a boot, whatever ran before it: nobody's journey begun, nothing saved, no key held.
## A file that does not load (parse error) counts as a failure, and so does a script error anywhere in the game while a file
## runs: Godot leaves the function it happens in and goes on, so the checks behind it would be missing without a word.
## A file still running after --file-timeout (default 900 s of real time; a file's `const FILE_TIMEOUT` may raise it) fails
## the run and quits, so CI never hangs on a stuck test.

var failures := 0
var checks := 0
var faults := Faults.new()
var _current := ""
var _used_by := ""      # the file that got the booted game last
var _params := {}       # of the command line; files add their own
var _born := 0          # hash of the journey, the settings and the tier of a game nobody has played yet


## Collects the script errors, from whatever thread they come.
class Faults extends Logger:
	var _lock := Mutex.new()
	var _rows: PackedStringArray = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int,
			_traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_SCRIPT:
			return
		_lock.lock()
		_rows.append("%s:%d %s" % [file, line, rationale if rationale != "" else code])
		_lock.unlock()

	func take() -> PackedStringArray:
		_lock.lock()
		var rows := _rows.duplicate()
		_rows.clear()
		_lock.unlock()
		return rows


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := PackedStringArray()
	var limit := 900.0
	var shard := 0
	var shards := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",", false)
		elif a.begins_with("--shard="):   # i/n: this process takes every n-th file (tools/test_shards.sh runs n at once)
			var part := a.substr(8).split("/")
			shard = int(part[0])
			shards = maxi(1, int(part[1])) if part.size() > 1 else 1
		elif a.begins_with("--file-timeout="):
			limit = float(a.substr(15))
	var files: Array[String] = []
	var d := DirAccess.open("res://tests")
	for f in d.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and (only.is_empty() or Array(only).any(func(n): return n in f)):
			files.append(f)
	files.sort()
	if shards > 1:
		var mine: Array[String] = []
		for i in files.size():
			if i % shards == shard:
				mine.append(files[i])
		files = mine
	OS.add_logger(faults)
	for f in files:
		_current = f
		var before := failures
		var t0 := Time.get_ticks_msec()
		var script = load("res://tests/" + f)
		if not (script is GDScript) or not script.can_instantiate():
			fail("the test file does not load (parse error?)")
			print("FAIL " + f)
			continue
		# a file that plays whole chapters may ask for more time: `const FILE_TIMEOUT := <seconds>` (never less than limit)
		var lim := maxf(limit, float(script.get_script_constant_map().get("FILE_TIMEOUT", 0.0)))
		var watchdog := create_timer(lim, true, false, true)
		watchdog.timeout.connect(_timed_out.bind(f, lim, files.size()))
		var inst = script.new()
		await inst.run(self)
		watchdog.timeout.disconnect(_timed_out)
		for row in faults.take():
			fail("script error: " + row)
		print("%s%s (%.1f s)" % ["PASS " if failures == before else "FAIL ", f, (Time.get_ticks_msec() - t0) / 1000.0])
	print("tests: %d files, %d checks, %d failures" % [files.size(), checks, failures])
	quit(1 if failures > 0 else 0)


func _timed_out(f: String, limit: float, n: int) -> void:
	fail("still running after %d s (--file-timeout)" % int(limit))
	print("FAIL " + f)
	print("tests: %d files, %d checks, %d failures (stopped at %s)" % [n, checks, failures, f])
	quit(1)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("  [%s] FAILED: %s" % [_current, what])


func eq(a, b, what: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [what, str(a), str(b)])


func fail(what: String) -> void:
	ok(false, what)


func frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func boot() -> void:
	var g = root.get_node_or_null("G")
	if g and g.booted_ok:
		if _used_by != _current:
			_used_by = _current
			await renew()
		return
	_used_by = _current
	_params = g.params.duplicate() if g else {}
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	_born = _life(g)


## The game as it is after a boot. Where a journey was begun, or the settings changed, it is built anew (about 8 s): foes, props,
## the bag and the story of it go with its systems. Else only the switches a file may leave on go back.
func renew() -> void:
	var g = root.get_node("G")
	var sv = g.sys("save")
	sv.disabled = true
	g.params = _params.duplicate()
	if sv.started or _life(g) != _born:
		print("  (a new game for %s)" % _current)
		sv.started = false   # restart() writes a running journey down
		g.restart()
		while not g.booted_ok:
			await process_frame
		_born = _life(g)
		return
	g.mode = "boot"
	Engine.time_scale = 1.0
	g.sys("input").sim_release_all()
	g.sys("ui").input.using_pad = false
	g.sys("combat").clear()
	g.sys("combat").camps_enabled = true
	g.sys("player").use_world()


func _life(g) -> int:
	var sv = g.sys("save")
	return [sv.state, sv.settings, g.quality].hash()


## Returning to the world from a physics fixture starts town rigs
## asynchronously. Finish these before releasing the headless scene.
func settle_crowds() -> void:
	var g = root.get_node("G")
	await frames(2)
	for id in ["city", "folk"]:
		var crowd = g.sys("life").modules.get(id)
		if crowd and crowd.phase == "loading":
			await crowd.load_now()
	await frames(2)
