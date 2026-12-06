extends RefCounted
## The route mode of the story routes (tests/story/route.gd, fly = true): travel is flown and walked by the autopilot at
## normal speed (cruise, no boost, no teleport). In CI this file checks one flown leg: she gets there, without a
## teleport, no faster than the broom's cruise allows.
##
## The route baseline (docs/story/BASELINE-route.md) runs all three chapters in route mode, one game clock per chapter:
##   tools/godot.sh --headless --fixed-fps 60 --path . -s res://tests/runner.gd -- --only=story_route --story_route
## (--fixed-fps 60: every frame is 1/60 s of game time, so the seconds are game seconds at normal speed.) It prints one
## `[route]` line per chapter and writes .tmp/gd-story/route-baseline.json. This is route acceptance: an AI that reads
## every line at once and never looks around. It says nothing about how long a person plays.

const Route = preload("res://tests/story/route.gd")
const ROUTES := ["res://tests/story/route_ep1.gd", "res://tests/story/route_ep2.gd", "res://tests/story/route_ep3.gd"]
const CHAPTERS := ["apprentice", "mages", "flowers"]
const TEST_DIR := "user://test_story_route/"
const OUT := "res://.tmp/gd-story/route-baseline.json"


## Game time per chapter (the frame delta, time scale included), and per step.
class Stopwatch extends Node:
	var R
	var by_chapter := {}
	var by_step := {}
	var total := 0.0

	func _process(dt: float) -> void:
		if R == null:
			return
		total += dt
		var q: String = R.quest()
		by_chapter[q] = float(by_chapter.get(q, 0.0)) + dt
		var k := "%s.%s" % [q, R.step()]
		by_step[k] = float(by_step.get(k, 0.0)) + dt


var t
var g
var S
var Q
var P
var sv
var R
var _old_dir := ""


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	sv = g.sys("save")
	if S == null or Q == null or sv == null or P == null:
		t.fail("story systems missing")
		return
	var home: Vector3 = P.pos
	_old_dir = sv.dir
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	await sv.flow.start_journey("new")
	await t.frames(10)
	R = Route.new(t)
	R.fly = true
	if g.params.has("story_route"):
		await _baseline()
	else:
		await _leg()
	g.sys("input").sim_release_all()
	var cam = g.sys("camera")
	if cam:
		cam.release()
	Engine.time_scale = 1.0
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"
	P.teleport(home, true)
	await t.frames(3)


## One flown leg out of the home town (CI): 150 m on the broom, landing on foot.
func _leg() -> void:
	Q.debug_skip_to("apprentice", "invest")   # she has the broom by now
	await t.frames(5)
	var from: Vector3 = P.pos
	var a := Vector3(from.x + 110.0, 0.0, from.z - 100.0)
	a.y = S.ground(a.x, a.z)
	var sw := Stopwatch.new()
	sw.R = R
	t.root.add_child(sw)
	await R.go(a, {"walk": true, "r": 3.0, "timeout": 120.0})
	sw.queue_free()
	var flat := Vector2(P.pos.x - a.x, P.pos.z - a.z).length()
	t.ok(flat < 3.5, "the autopilot gets there (%.1f m off)" % flat)
	t.eq(R.teleports, 0, "without a teleport %s" % [R.log_lines])
	var dist := Vector2(a.x - from.x, a.z - from.z).length()
	t.ok(sw.total >= dist / 15.0 * 0.95, "no faster than cruise: %.0f m in %.1f s (cruise 15 m/s)" % [dist, sw.total])


## All three chapters in route mode (run by hand; see the header).
func _baseline() -> void:
	var sw := Stopwatch.new()
	sw.R = R
	t.root.add_child(sw)
	var rows: Array = []
	for i in CHAPTERS.size():
		var q: String = CHAPTERS[i]
		if not ResourceLoader.exists(ROUTES[i]):
			t.fail("route missing: " + ROUTES[i])
			break
		var tp0: int = R.teleports
		var route = load(ROUTES[i]).new()
		await route.play(R)
		t.ok(Q.is_done(q), "chapter %d (%s) ends in route mode" % [i + 1, q])
		var row := {"chapter": i + 1, "quest": q, "game_s": snappedf(float(sw.by_chapter.get(q, 0.0)), 0.1),
			"clock_s": snappedf(S.clock.seconds(q), 0.1), "teleports": R.teleports - tp0,
			"steps": Q.defs[q].steps.size()}
		rows.append(row)
		print("[route] chapter %d %s: %.1f game s (clock %.1f s active), %d steps, %d teleports" % [
			i + 1, q, row.game_s, row.clock_s, row.steps, row.teleports])
		if not Q.is_done(q):
			break
	sw.queue_free()
	var steps := {}
	for k in sw.by_step:
		steps[k] = snappedf(float(sw.by_step[k]), 0.1)
	var out := {"chapters": rows, "steps": steps, "log": R.log_lines,
		"total_game_s": snappedf(sw.total, 0.1)}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/gd-story"))
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, " "))
		f.close()
	for line in R.log_lines:
		print("[route] " + line)
