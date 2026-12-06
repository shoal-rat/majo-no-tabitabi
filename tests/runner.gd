extends SceneTree
## Headless test runner: `tools/test.sh [--only=name]`. Runs every res://tests/test_*.gd. A test file extends
## RefCounted and has `func run(t) -> void` (sync or async); `t` is this runner (t.ok / t.eq / t.fail / t.frames).
## Tests that need the game call `await t.boot()` first, which loads the main scene and waits for G.booted.

var failures := 0
var checks := 0
var _current := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var files: Array[String] = []
	var d := DirAccess.open("res://tests")
	for f in d.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and (only == "" or f.find(only) >= 0):
			files.append(f)
	files.sort()
	for f in files:
		_current = f
		var before := failures
		var inst = load("res://tests/" + f).new()
		await inst.run(self)
		print(("PASS " if failures == before else "FAIL ") + f)
	print("tests: %d files, %d checks, %d failures" % [files.size(), checks, failures])
	quit(1 if failures > 0 else 0)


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
