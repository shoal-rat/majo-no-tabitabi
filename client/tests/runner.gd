extends SceneTree
## Headless test runner: `tools/test.sh [--only=name] [--shard=i/n] [--file-timeout=seconds]`. Runs every res://tests/test_*.gd. A test
## file extends RefCounted and has `func run(t) -> void` (sync or async); `t` is this runner (t.ok / t.eq / t.fail /
## t.frames). Tests that need the game call `await t.boot()` first, which loads the main scene and waits for G.booted.
## A file that does not load (parse error) counts as a failure; a file still running after --file-timeout (default
## 900 s of real time; a file's `const FILE_TIMEOUT` may raise it) fails the run and quits, so CI never hangs on a stuck test.

var failures := 0
var checks := 0
var _current := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	var limit := 900.0
	var shard := 0
	var shards := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
		elif a.begins_with("--shard="):   # i/n: this process takes every n-th file (tools/test_shards.sh runs n at once)
			var part := a.substr(8).split("/")
			shard = int(part[0])
			shards = maxi(1, int(part[1])) if part.size() > 1 else 1
		elif a.begins_with("--file-timeout="):
			limit = float(a.substr(15))
	var files: Array[String] = []
	var d := DirAccess.open("res://tests")
	for f in d.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and (only == "" or f.find(only) >= 0):
			files.append(f)
	files.sort()
	if shards > 1:
		var mine: Array[String] = []
		for i in files.size():
			if i % shards == shard:
				mine.append(files[i])
		files = mine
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
		return
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted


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
