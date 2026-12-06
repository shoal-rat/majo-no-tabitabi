extends Node
## Capture driver, off-screen in one run: `tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 --
## --offscreen --size=960x540 --strip=all|idle,walk,run,jump,climb,swim,flight [--strip-view=left|front]`.
## Puts her in the test arena, drives the virtual input, saves six frames .tmp/shots/strip_<kind>_<i>.png from a side
## camera that follows her (the same framing as the web tools/play.mjs T.orbitCam('left', 4, 1.1, 0.95)), then quits (all kinds one after another).
## Flight frames come from the game's own chase camera.

const PLANS := {
	# kind: spawn x, z, yaw, then [wait before frame 1, gap between frames]
	"idle": [0.0, -20.0, -PI / 2, 1.5, 1.2],
	"walk": [0.0, -20.0, -PI / 2, 1.6, 0.18],
	"run": [0.0, -20.0, -PI / 2, 1.4, 0.12],
	"jump": [0.0, -20.0, -PI / 2, 0.0, 0.13],
	"climb": [23.2, 0.0, PI / 2, 2.2, 0.35],
	"swim": [-45.0, 0.0, -PI / 2, 1.6, 0.2],
	"flight": [0.0, -20.0, -PI / 2, 3.0, 0.3],
}

var kind := ""
var kinds: Array = []


func _ready() -> void:
	var want := str(G.params.get("strip", "run"))
	kinds = PLANS.keys() if want == "all" or want == "1" else Array(want.split(","))
	_run_all.call_deferred()


func _side(P, cam) -> void:
	if kind == "flight":
		cam.track = null
		return
	var y: float = P.yaw
	# her left (facing (sin y, cos y)): (cos y, -sin y); "front": 3/4 from the front-left
	var view := str(G.params.get("strip-view", "front" if kind == "idle" else "left"))
	var left := Vector3(cos(y), 0, -sin(y))
	var ahead := Vector3(sin(y), 0, cos(y))
	var d := (ahead * 0.85 + left * 0.5).normalized() if view == "front" else left
	cam.track = d * (3.2 if view == "front" else 4.0) + Vector3(0, 1.1, 0)


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _frame(i: int) -> void:
	await get_tree().process_frame      # debug.capture() draws this frame before reading it (also off-screen)
	var tag := str(G.params.get("strip-tag", ""))
	G.sys("debug").capture("strip_%s%s_%d" % [tag + "_" if tag != "" else "", kind, i])


func _run_all() -> void:
	for k in kinds:
		if PLANS.has(k):
			kind = k
			await _run()
	get_tree().quit()


func _run() -> void:
	var P = G.sys("player")
	var I = G.sys("input")
	var cam = G.sys("camera")
	var plan: Array = PLANS[kind]
	print("[strip] start ", kind)
	I.sim_release_all()
	if P.on_broom:
		P.dismount_broom("strip")
	await _wait(0.2)
	var x: float = plan[0]
	var z: float = plan[1]
	var y: float = P.ground_y_at(x, z, 1000.0) if kind != "swim" else P.sea_level()
	P.teleport(Vector3(x, y, z))
	P.yaw = plan[2]
	cam.set_behind(P.yaw)
	cam.snap()
	_side(P, cam)
	await _wait(0.8)
	var t0 := Time.get_ticks_msec()
	match kind:
		"walk": I.sim_move(0, 0.15)
		"run": I.sim_move(0, 1)
		"climb": I.sim_move(0, 1)
		"swim": I.sim_move(0, 1)
		"jump":
			I.sim_down("jump")
			get_tree().create_timer(0.3, true, true, true).timeout.connect(func(): I.sim_up("jump"))
		"flight":
			I.sim_tap("broom")
			await _wait(0.6)
			I.sim_move(0, 1)
			I.sim_down("jump")      # climb a little first
			get_tree().create_timer(1.2, true, true, true).timeout.connect(func(): I.sim_up("jump"))
	var follow := func(): _side(P, cam)
	get_tree().process_frame.connect(follow)
	await _wait(plan[3])
	for i in 6:
		await _frame(i)
		print("[strip] %s %d  t=%.2f state=%s speed=%.2f y=%.2f yaw=%.2f cam=%s her=%s" % [kind, i, (Time.get_ticks_msec() - t0) * 0.001, P.state, P.speed, P.pos.y, P.yaw, str(G.camera.global_position.snapped(Vector3.ONE * 0.1)), str(P.visual_pos.snapped(Vector3.ONE * 0.1))])
		await _wait(plan[4])
	get_tree().process_frame.disconnect(follow)
	cam.track = null
	I.sim_release_all()
