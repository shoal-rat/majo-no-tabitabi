extends RefCounted
## The story route: helpers every story test and the route baseline share (tests/test_story*.gd, tools/story/route.gd).
## Not a test file itself (the runner only loads tests/test_*.gd).
##
## Two modes:
##   test mode (default): travel is a teleport next to the goal (CI time), every beat goes through the real interact,
##     dialogue, broom and input paths; t.ok / t.eq record checks.
##   route mode (fly = true): travel is flown on the broom at normal cruise speed by a simple autopilot (no boost, no
##     teleport) where the route allows; the route baseline times each chapter in game seconds.
##
##   var R = Route.new(t)            # after t.boot()
##   await R.go(p, {air = true, r = 4.0})   · await R.talk(step_id) · await R.read(until_fn) · await R.checkpoint(name)
##   await R.until(fn, sec) · await R.f(n) · R.step() · R.ok(cond, what) · R.eq(a, b, what)

var t
var g
var S
var Q
var P
var sv
var ui
var inp
var cam
var fly := false          # route mode: fly / walk instead of teleporting
var checkpoints: Array = []   # [{name, step, quest}] saved and reloaded
var teleports := 0            # route mode: places the route had to make (a step's own scene may move her; that is not counted)
var log_lines: PackedStringArray = []
var patience := INF           # s without a word or anything to press after which a scene's hands try it anew (tests/careless/acts.gd)


## The last frame's game time (process delta, time scale included), read by the autopilot and wait().
class Ticker extends Node:
	var dt := 0.0
	var total := 0.0

	func _process(d: float) -> void:
		dt = d
		total += d


var ticker: Ticker


func _init(tt) -> void:
	t = tt
	ticker = t.root.get_node_or_null("RouteTicker")
	if ticker == null:
		ticker = Ticker.new()
		ticker.name = "RouteTicker"
		ticker.process_mode = Node.PROCESS_MODE_ALWAYS
		t.root.add_child(ticker)
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	sv = g.sys("save")
	ui = g.sys("ui")
	inp = g.sys("input")
	cam = g.sys("camera")


func ok(cond: bool, what: String) -> void:
	t.ok(cond, what)


func eq(a, b, what: String) -> void:
	t.eq(a, b, what)


func f(n := 1) -> void:
	await t.frames(n)


## Game seconds since the route began (frame time, time scale included): budgets for long beats (a spar, the eclipse)
## are counted in game time, so a slow or busy machine takes longer instead of failing.
func game_time() -> float:
	return ticker.total


## wait (game frames) until cond() or `game_sec` game seconds pass (`wall_sec` real seconds: a hang guard only)
func game_until(cond: Callable, game_sec: float, wall_sec := 900.0) -> bool:
	var g0 := ticker.total
	var end := Time.get_ticks_msec() + int(wall_sec * 1000.0)
	while not cond.call():
		if ticker.total - g0 > game_sec or Time.get_ticks_msec() > end:
			return false
		await t.process_frame
	return true


## wait (game frames) until cond() or `sec` game seconds pass (a wall-clock hang guard of 10x, at least 2 min)
func until(cond: Callable, sec: float) -> bool:
	return await game_until(cond, sec, maxf(120.0, sec * 10.0))


func step() -> String:
	return S.current_id()


func quest() -> String:
	var id = Q.tracked_id()
	return str(id) if id != null else ""


func place(p: Vector3, snap := true) -> void:
	if fly:
		teleports += 1
		log_lines.append("placed at %s during %s/%s" % [p, quest(), step()])
	P.teleport(p, snap)
	if cam:
		cam.snap()
	await f(3)


func mount() -> void:
	if not P.on_broom:
		P.mount_broom()
		await f(4)


func dismount() -> void:
	if P.on_broom:
		P.dismount_broom("ground")
		await f(4)


## On the broom at p (test mode: placed there; route mode: flown there).
func fly_to(p: Vector3) -> void:
	await go(p, {"air": true})


## Travel to p. opts: air (on the broom, keep p's height), r (arrival radius, m, route mode), walk (on foot);
## route mode only: timeout (game s), done (Callable: stop once it is true while blocked), place (false: no teleport
## when stuck).
## Test mode places her there; route mode flies (or walks) at normal speed with the autopilot.
func go(p: Vector3, opts := {}) -> void:
	var air: bool = opts.get("air", not opts.get("walk", false))
	if not fly:
		if air:
			await mount()
			P.teleport(p, false)
		else:
			await dismount()
			P.teleport(p, true)
		if cam:
			cam.snap()
		await f(3)
		return
	await _autopilot(p, air, float(opts.get("r", 3.0)), float(opts.get("timeout", 600.0)), opts.get("done", Callable()),
		bool(opts.get("place", true)))


## The route mode's pilot: aim the camera at the goal (the broom and her feet go where the camera looks, as a player
## steers) and hold forward at cruise (never boost); hold a height over the ground ahead and climb when she stops
## gaining ground, then step round it; release forward in time to stop at the goal; walk the last metres when `air` is
## false. Hands over as soon as a beat takes her (most start when she comes near). Gives up after 40 game s without
## gaining ground (or `timeout`) and places her there (counted in `teleports`: a route that needs one is not a route).
func _autopilot(p: Vector3, air: bool, r: float, timeout: float, done := Callable(), place_if_stuck := true) -> void:
	if _taken():
		return   # a beat has her (a crash, a cutscene, lines): the caller reads it through
	var W = g.sys("world")
	var tt := 0.0
	var dist := Vector2(p.x - P.pos.x, p.z - P.pos.z).length()
	if dist > 18.0 or air:
		await mount()
	# Start a long leg via the real opening. Aiming straight at a distant
	# pin from inside a room just presses the rider against the back wall.
	var door: Vector3 = W.room_exit(P.pos) if dist > 18.0 and W and W.has_method("room_exit") else Vector3.INF
	var best := dist
	var since_best := 0.0
	var stalled := 0.0       # game s without gaining 0.5 m on the goal
	var climb_t := 0.0
	var detour := 0.0        # yaw offset while stepping round what blocks her (alternating sides)
	var detour_t := 0.0
	var side := 1.0
	var frames := 0
	var gave_up := false
	while tt < timeout and frames < int(timeout * 240.0):
		frames += 1
		if _taken():
			break   # a beat started on the way (most start when she comes near): hand over to the caller
		if done.is_valid() and stalled > 3.0 and done.call():
			break   # blocked short of the goal, but what she came for is in reach (its prompt is up)
		if air and not P.on_broom and frames % 30 == 0:
			await mount()   # off the broom on the way (water, a knock): back on, as a player would
		var d := Vector2(p.x - P.pos.x, p.z - P.pos.z)
		var flat := d.length()
		if flat < r and (not air or absf(P.pos.y - p.y) < 3.0):
			break
		# under the terrain (a collider not streamed in yet): back on top, counted
		if W and W.has_method("height_at") and P.pos.y < float(W.height_at(P.pos.x, P.pos.z)) - 3.0:
			log_lines.append("fell through the ground at %s" % P.pos)
			await place(Vector3(P.pos.x, float(W.height_at(P.pos.x, P.pos.z)) + 1.0, P.pos.z))
			continue
		if not air and flat < 14.0 and P.on_broom:
			inp.sim_move(0.0, 0.0)
			inp.sim_up("jump")
			inp.sim_up("descend")
			P.dismount_broom("ground")
			await f(4)
		if flat < best - 0.5:
			best = flat
			since_best = 0.0
			stalled = 0.0
		else:
			since_best += ticker.dt
			stalled += ticker.dt
		if stalled > 40.0:
			gave_up = true
			break
		if since_best > 2.0:
			since_best = 0.0
			climb_t = 1.5
			if stalled > 4.0:
				# climbing did not free her: go round it, one side then the other
				detour = side * 1.1
				detour_t = 2.5
				side = -side
		if door.is_finite():
			if P.pos.z > door.z + 8.5:
				door = Vector3.INF
				since_best = 0.0
				stalled = 0.0
			else:
				var clear := -1.65 if absf(P.pos.x - door.x) > 0.95 else 9.0
				d = Vector2(door.x - P.pos.x,door.z + clear - P.pos.z)
				since_best = 0.0
		var yaw := atan2(d.x, d.y)
		if detour_t > 0.0:
			detour_t -= ticker.dt
			yaw += detour
		if cam:
			cam.yaw = yaw + PI
			if P.on_broom:
				cam.pitch = -0.2
		var fwd := 1.0
		if P.on_broom and P.broom:
			P.broom.heading = yaw
			P.broom.course = yaw
			var sp: float = absf(float(P.broom.speed))
			if detour_t <= 0.0 and flat < r + sp * sp / 11.0 + 1.0:
				fwd = 0.0 if sp > 2.5 else 1.0
			# the height: the goal's near it, else over the highest ground (roofs too) of the next 60 m
			var top: float = S.ground(P.pos.x, P.pos.z, P.pos.y + 60.0)
			var reach := minf(60.0, flat)
			var k := 10.0
			while k <= reach + 0.1:
				top = maxf(top, S.ground(P.pos.x + sin(yaw) * k, P.pos.z + cos(yaw) * k, P.pos.y + 60.0))
				k += 10.0
			var ty: float = p.y if flat < 45.0 and air else top + 16.0
			if not air and flat < 45.0:
				ty = maxf(p.y + 4.0, top + 4.0)
			# no lower while the ground under her is not in (colliders stream in behind a fast broom)
			if W and W.has_method("is_loaded") and not W.is_loaded("colliders", W.chunk_key(P.pos.x, P.pos.z)):
				ty = maxf(ty, P.pos.y)
			inp.sim_up("jump")
			inp.sim_up("descend")
			if climb_t > 0.0:
				climb_t -= ticker.dt
				inp.sim_down("jump")
			elif P.pos.y < ty - 1.5:
				inp.sim_down("jump")
			elif P.pos.y > ty + 1.5:
				inp.sim_down("descend")
		elif climb_t > 0.0:
			climb_t -= ticker.dt
			inp.sim_tap("jump")
		inp.sim_move(0.0, fwd if flat > 0.6 else 0.0)
		await t.process_frame
		tt += ticker.dt
	inp.sim_move(0.0, 0.0)
	inp.sim_up("jump")
	inp.sim_up("descend")
	if (gave_up or tt >= timeout or frames >= int(timeout * 240.0)) and place_if_stuck:
		log_lines.append("autopilot stuck at %s (%s), %.0f m short after %.0f s → placed at %s" % [P.pos, P.state,
			Vector2(p.x - P.pos.x, p.z - P.pos.z).length(), tt, p])
		await place(p, not air)


## The story's own prompt is up (its step hotspot or a beat's, not a replay, a shop or a passer-by).
func _story_offered() -> bool:
	var c = g.sys("interact").current
	return c is Dictionary and int(c.get("priority", 0)) >= 8


## A beat holds her: the story is busy, a line is up, or the game is out of play (cutscene, ending, menu).
func _taken() -> bool:
	return S.busy or g.mode != "play" or (S.dialogue != null and S.dialogue.active)


## Press interact where a talk / object step offers it, and read the beat through.
func talk(id: String) -> void:
	var st = S.current()
	await dismount()
	var p: Vector3 = S.target(st)
	if id != "repair":
		var W = g.sys("world")
		var terrain: float = W.height_at(p.x, p.z) if W and W.has_method("height_at") else p.y
		if fly and p.y - terrain > 3.0:
			# a roof or a raised spot: fly in over it and step off the broom there (nobody walks up a wall)
			await go(p + Vector3(0.0, 1.2, 1.6), {"air": true, "r": 1.5, "done": _story_offered})
			await dismount()
			await f(20)
		else:
			await go(p + Vector3(0.0, 0.0, 1.6), {"walk": true, "r": 1.2, "done": _story_offered})
	var offered := await until(_story_offered, 4.0)
	if not offered and fly:
		await go(p + Vector3(0.6, 0.0, 0.6), {"walk": true, "r": 0.8, "timeout": 30.0})
		offered = await until(_story_offered, 2.0)
	if not offered:
		await place(p + Vector3(0.6, 0.0, 0.6))
		offered = await until(_story_offered, 2.0)
	ok(offered, "%s: interact offered at %s (she is at %s)" % [id, p, P.pos])
	inp.sim_tap("interact")
	await f(3)
	await read(func(): return step() != id)
	ok(step() != id, "%s: the beat played and the step moved on (now %s)" % [id, step()])


## Read dialogue (Space) until cond() or 400 lines.
func read(cond: Callable, max_n := 400) -> void:
	for k in max_n:
		if cond.call():
			break
		ui.input.press("Space")
		await f(3)


## Save here, continue the journey from the title (a fresh start of every system) and check it resumes at the same
## step with the same counters (the save points every chapter test keeps, >= 3 per chapter).
func checkpoint(name: String) -> void:
	var q := quest()
	var sid := step()
	var vars_before = S.vars().duplicate(true) if S.vars() is Dictionary else {}
	await f(2)
	S.save()
	ok(sv.exists(), "%s: the journey is written" % name)
	await g.sys("save").flow.start_journey("continue")
	await f(10)
	ok(sv.loaded, "%s: continue loads the save" % name)
	eq("%s/%s" % [quest(), step()], "%s/%s" % [q, sid], "%s: continue resumes at the same step" % name)
	var vars_after = S.vars().duplicate(true) if S.vars() is Dictionary else {}
	eq(JSON.stringify(_norm(vars_after)), JSON.stringify(_norm(vars_before)), "%s: with the same counters" % name)
	checkpoints.append({"name": name, "quest": q, "step": sid})


## numbers as floats (a save written and read back turns 2 into 2.0)
static func _norm(v):
	if v is int:
		return float(v)
	if v is Dictionary:
		var o := {}
		for k in v:
			o[k] = _norm(v[k])
		return o
	if v is Array:
		return v.map(func(x): return _norm(x))
	return v


## The outfit the story wants now (she wears it within 8 s).
func outfit(id: String) -> void:
	var want: String = S.story_outfit()
	if want == "":
		return
	await until(func(): return P.outfit == want, 8.0)
	eq(P.outfit, want, "%s: she wears the story's outfit" % id)


func aim_at(target: Vector3) -> void:
	# the camera looks from her chest at the target, so {cast} flies there
	var from: Vector3 = P.pos + Vector3(0, 1.43, 0)
	var dir := (target - from).normalized()
	P.yaw = atan2(dir.x, dir.z)
	if cam:
		cam.cinematic(from - dir * 0.8 + Vector3(0, 0.1, 0), target, 0.0, "inOut", true)
	await f(2)


## Hold `seconds` of game time with frames (story clocks, walkers).
func wait(seconds: float) -> void:
	var tt := 0.0
	while tt < seconds:
		await t.process_frame
		tt += ticker.dt


## Hook B: a chapter's own route driver plays its client layer steps (c_*): `tests/test_story_x_<dir>.gd` with
## `static func route_step(R, id)` (async; its own default talks). The chapter routes ask has_client_route first.
func has_client_route(dir: String) -> bool:
	var path := "res://tests/test_story_x_%s.gd" % dir
	if not ResourceLoader.exists(path):
		return false
	var X: Script = load(path)
	return X.get_script_method_list().any(func(m): return m.name == "route_step")


func client_step(dir: String, id: String) -> void:
	var X: Script = load("res://tests/test_story_x_%s.gd" % dir)
	await X.route_step(self, id)


func stuck(id: String) -> bool:
	if step() == id:
		t.fail("step stuck %s %s mode %s" % [id, S.debug(), g.mode])
		return true
	return false
