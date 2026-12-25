extends SceneTree
## A wanderer who plays badly. With the real keys of the real game she heads for place after place on foot, runs and jumps
## blindly about each, flies through it a hand over the ground, drops off the broom and glides, walks into walls and into
## the water; whatever a player would call broken is written down. Headless, nothing is saved.
##
##   tools/godot.sh --headless --fixed-fps 30 --path . -s res://tools/audit/wander.gd -- --nosave --god --seed=1 --of=6
##       [--only=<regex on the places' names>]  [--island=<game minutes>: no list, goals all over the island]
##       [--out=<file.jsonl>] [--story=flowers.woods] [--list: print the places and stop]
##
## Run n of m takes every m-th place of stands.gd. Rows (one a kind and 3 m cell, with how often):
##   held     the stick is pushed for 3 s and she makes no ground; `out`: what freed her: walk | jump | broom | nothing
##   inside   her body stands in a solid for half a second            under   she is below the land
##   moved    the game set her down somewhere else                    lens    the lens in a solid, under the land or the water
##   hidden   a solid between the lens and her head for over a second  control the game took the stick away and kept it
## `by` names what holds her (body, shape, the script's part), so that the place can be found.

const Stands := preload("res://tools/audit/stands.gd")
const DT := 1.0 / 60.0

var g
var P
var W
var cam
var inp
var rng := RandomNumberGenerator.new()
var rows := {}
var out := ""
var label := ""
var clock := 0.0
var _last := Vector3.INF
var _mine := true
var _in_n := 0
var _under_n := 0
var _hid := 0.0
var _off_t := 0.0
var _n := 0
var _q := PhysicsShapeQueryParameters3D.new()
var _ball := SphereShape3D.new()
var opts := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	P = g.sys("player")
	W = g.sys("world")
	cam = g.sys("camera")
	inp = g.sys("input")
	var sv = g.sys("save")
	sv.disabled = true
	await sv.flow.start_journey("new")
	var at := str(opts.get("story", "flowers.woods")).split(".")
	g.sys("quests").debug_skip_to(at[0], at[1])
	for i in 40:
		await process_frame
	var seed_ := int(opts.get("seed", "1"))
	var of := int(opts.get("of", "1"))
	rng.seed = 7919 * seed_
	seed(104729 * seed_)
	out = str(opts.get("out", ""))
	if out != "":
		FileAccess.open(out, FileAccess.WRITE).close()
	var t0 := Time.get_ticks_msec()
	if opts.has("island"):
		await _island(float(opts.island) * 60.0)
	else:
		var list: Array = Stands.places(g, W)
		var re := RegEx.create_from_string(str(opts.only)) if opts.has("only") else null
		if re:
			list = list.filter(func(r): return re.search(r[0]) != null)
		if opts.has("list"):
			for r in list:
				print("%s  %.0f %.0f  r %.0f" % [r[0], r[1].x, r[1].y, r[2]])
			print("%d places" % list.size())
			quit()
			return
		for i in list.size():
			if i % of == (seed_ - 1) % of:
				await _visit(list[i])
				_write()
	_write()
	print("[wander] seed %d: %.1f min of the game in %.1f min, %d kinds of trouble" % [seed_, clock / 60.0, (Time.get_ticks_msec() - t0) / 60000.0, rows.size()])
	var many := {}
	for k in rows:
		var r: Dictionary = rows[k]
		var what: String = r.kind + (" " + r.out if r.has("out") else "")
		many[what] = int(many.get(what, 0)) + 1
	print("[wander] ", many)
	quit()


# ---- one place -------------------------------------------------------------------------------------------------------
func _visit(row: Array) -> void:
	label = row[0]
	var mid: Vector2 = row[1]
	var r: float = row[2]
	var from := _open(mid, r + 8.0, r + 30.0)
	if not from.is_finite():
		from = Vector3(mid.x, W.height_at(mid.x, mid.y), mid.y)
	await _set_down(from)
	var goal := Vector3(mid.x, 0, mid.y)
	await walk(goal, from.distance_to(Vector3(mid.x, from.y, mid.y)) / 3.0 + 5.0)
	await walk(_near(mid, r), 7.0)
	await walk(_near(mid, r), 6.0, true)
	await _mash(4.5)
	await walk(_near(mid, r), 5.0, true)
	var way := (Vector2(P.pos.x, P.pos.z) - mid).normalized()
	if way.length_squared() < 0.5:
		way = Vector2.RIGHT.rotated(rng.randf() * TAU)
	await fly(goal - Vector3(way.x, 0, way.y) * 26.0, 1.5, 7.0, false)
	await fly(goal + Vector3(way.x, 0, way.y).rotated(Vector3.UP, 1.1) * 24.0, 2.6, 6.0, true)
	await _drop(_near(mid, r), 26.0)
	keys_up()


## An open dry place between r0 and r1 m from the middle.
func _open(mid: Vector2, r0: float, r1: float) -> Vector3:
	for k in 40:
		var q := mid + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(r0, r1)
		var h: float = W.height_at(q.x, q.y)
		if h > 0.35 and W.ground_normal(q.x, q.y).y > 0.8 and maxf(absf(q.x), absf(q.y)) < 2540.0:
			return Vector3(q.x, h, q.y)
	return Vector3.INF


func _near(mid: Vector2, r: float) -> Vector3:
	var q := mid + Vector2.RIGHT.rotated(rng.randf() * TAU) * r * sqrt(rng.randf_range(0.05, 1.0))
	return Vector3(q.x, W.height_at(q.x, q.y), q.y)


func _set_down(at: Vector3) -> void:
	keys_up()
	if P.on_broom:
		P.dismount_broom("ground")
	_mine = true
	P.put(at, true)
	_mine = true
	for i in 20:
		await process_frame
	_mine = true
	_in_n = 0
	_under_n = 0
	_hid = 0.0


func _island(seconds: float) -> void:
	label = "island"
	var here := _open(Vector2(rng.randf_range(-2100, 2100), rng.randf_range(-1100, 800)), 0.0, 60.0)
	while not here.is_finite():
		here = _open(Vector2(rng.randf_range(-2100, 2100), rng.randf_range(-1100, 800)), 0.0, 60.0)
	await _set_down(here)
	var written := 0.0
	while clock < seconds:
		var way := rng.randf()
		var far := rng.randf_range(60.0, 160.0) if way < 0.45 else rng.randf_range(150.0, 480.0)
		var to := Vector3.INF
		for k in 30:
			var q := Vector2(P.pos.x, P.pos.z) + Vector2.RIGHT.rotated(rng.randf() * TAU) * far
			if maxf(absf(q.x) / 2420.0, absf(q.y) / 1500.0) < 1.0 and (W.height_at(q.x, q.y) > 0.3 or rng.randf() < 0.08):
				to = Vector3(q.x, W.height_at(q.x, q.y), q.y)
				break
		if not to.is_finite():
			await _set_down(here)
			continue
		label = "island (%.0f, %.0f)" % [to.x, to.z]
		if way < 0.45:
			await walk(to, far / 3.4 + 6.0, way < 0.2)
			await _mash(2.0)
		elif way < 0.8:
			await fly(to, rng.randf_range(1.2, 5.0), far / 11.0 + 4.0, rng.randf() < 0.4)
			await _drop(to, rng.randf_range(4.0, 30.0))
		else:
			await _drop(to, rng.randf_range(20.0, 60.0))
		if clock - written > 120.0:
			written = clock
			_write()


# ---- how she goes ----------------------------------------------------------------------------------------------------
func walk(goal: Vector3, limit: float, hurry := false) -> bool:
	if P.on_broom:
		inp.sim_tap("broom")
		await ticks(50)
	if hurry:
		inp.sim_down("sprint")
	var t := 0.0
	var mark: Vector3 = P.pos
	var still := 0.0
	var tries := 0
	var side := 0.0
	var side_t := 0.0
	var got := false
	while t < limit:
		var d: Vector3 = goal - P.pos
		d.y = 0.0
		if d.length() < 1.6:
			got = true
			break
		cam.yaw = atan2(-d.x, -d.z) + (side if side_t > 0.0 else 0.0)
		side_t -= DT
		inp.sim_move(0.0, 1.0)
		await tick()
		t += DT
		if P.pos.distance_to(mark) > 0.8:
			mark = P.pos
			still = 0.0
			if side_t <= 0.0:
				tries = 0
		else:
			still += DT
		if still > 1.2 and P.state == "climb":      # the eaves end every wall: she lets go and goes another way
			inp.sim_tap("descend")
			await ticks(20)
		if still > 0.55 and side_t <= 0.0:
			tries += 1
			if tries % 2:
				inp.sim_tap("jump")
			side = (0.6 + 0.3 * tries) * (1.0 if tries % 4 < 2 else -1.0)
			side_t = 0.5 + 0.1 * tries
		if still > 3.0:
			var by := holds()
			var was := "%s, jam %.1f, floor %.2f" % [P.state, P._jam_t, P.ground_normal.y]
			var how := await _free(mark)
			note("held", mark, {"out": how, "by": by, "was": was})
			if how == "nothing":
				break
			mark = P.pos
			still = 0.0
			tries = 0
	inp.sim_move(0.0, 0.0)
	inp.sim_up("sprint")
	return got


## She is stuck: what gets her out?
func _free(at: Vector3) -> String:
	for how in ["walk", "jump", "broom"]:
		if how == "broom":
			if not P.on_broom:
				inp.sim_tap("broom")
				await ticks(40)
			inp.sim_down("jump")
			await ticks(70)
			inp.sim_up("jump")
		for k in 8:
			cam.yaw = TAU * k / 8.0
			inp.sim_move(0.0, 1.0)
			if how == "jump":
				inp.sim_tap("jump")
				await ticks(22)
				inp.sim_tap("jump")
			await ticks(45)
			if P.pos.distance_to(at) > 2.4:
				inp.sim_move(0.0, 0.0)
				if P.on_broom:
					inp.sim_tap("broom")
					await ticks(60)
				return how
	return "nothing"


func fly(goal: Vector3, up: float, limit: float, hurry: bool) -> void:
	if not P.on_broom:
		inp.sim_tap("broom")
		await ticks(30)
		if not P.on_broom:
			return
	if hurry:
		inp.sim_down("sprint")
	var t := 0.0
	var mark: Vector3 = P.pos
	var still := 0.0
	while t < limit and P.on_broom:
		var d: Vector3 = goal - P.pos
		d.y = 0.0
		if d.length() < 4.0:
			break
		cam.yaw = atan2(-d.x, -d.z)
		inp.sim_move(0.0, 1.0)
		var ahead: Vector3 = P.pos + d.normalized() * 7.0
		var want: float = maxf(maxf(W.height_at(P.pos.x, P.pos.z), W.height_at(ahead.x, ahead.z)), 0.0) + up
		_hold("jump", P.pos.y < want - 0.4 or still > 0.8)
		_hold("descend", P.pos.y > want + 1.5 and still < 0.3)
		await tick()
		t += DT
		if P.pos.distance_to(mark) > 1.0:
			mark = P.pos
			still = 0.0
		else:
			still += DT
		if still > 3.0:
			var by := holds()
			inp.sim_up("sprint")
			var how := "nothing"
			for k in 8:
				cam.yaw = TAU * k / 8.0
				await ticks(45)
				if P.pos.distance_to(mark) > 3.0:
					how = "turn"
					break
			note("held", mark, {"out": "broom " + how, "by": by})
			if how == "nothing":
				break
			mark = P.pos
			still = 0.0
	keys_up()


## Up on the broom, off it, and down on the wings.
func _drop(goal: Vector3, up: float) -> void:
	if not P.on_broom:
		inp.sim_tap("broom")
		await ticks(30)
	var t := 0.0
	var top: float = maxf(W.height_at(P.pos.x, P.pos.z), 0.0) + up
	inp.sim_down("jump")
	while P.on_broom and P.pos.y < top and t < up / 5.0 + 2.0:
		await tick()
		t += DT
	inp.sim_up("jump")
	if P.on_broom:
		inp.sim_tap("broom")
	await ticks(34)
	inp.sim_down("jump")
	t = 0.0
	var wings := rng.randf() < 0.75
	while t < 22.0 and P.state in ["air", "glide"]:
		var d: Vector3 = goal - P.pos
		cam.yaw = atan2(-d.x, -d.z)
		inp.sim_move(0.0, 1.0 if Vector2(d.x, d.z).length() > 3.0 else 0.0)
		if not wings and t > 1.0:
			inp.sim_up("jump")
		await tick()
		t += DT
	keys_up()
	await ticks(20)


func _mash(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		cam.yaw = rng.randf() * TAU
		inp.sim_move(rng.randf_range(-1, 1), 1.0)
		_hold("sprint", rng.randf() < 0.5)
		_hold("descend", rng.randf() < 0.12)
		if rng.randf() < 0.4:
			inp.sim_tap("jump")
		if rng.randf() < 0.2:
			inp.sim_tap("dodge")
		var n := rng.randi_range(12, 40)
		await ticks(n)
		t += n * DT
	keys_up()


func _hold(action: String, on: bool) -> void:
	if on:
		inp.sim_down(action)
	else:
		inp.sim_up(action)


func keys_up() -> void:
	inp.sim_release_all()


# ---- what is watched, every tick --------------------------------------------------------------------------------------
func ticks(n: int) -> void:
	for i in n:
		await tick()


func tick() -> void:
	await physics_frame
	clock += DT
	_n += 1
	var p: Vector3 = P.pos
	if _last.is_finite() and not _mine and p.distance_to(_last) > 3.0:
		note("moved", _last, {"to": [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)]})
		_in_n = 0
	_mine = false
	_last = p
	if g.mode != "play" or not P.control:
		_off_t += DT
		if _n % 20 == 0:
			inp.sim_tap("interact")
		if _off_t > 25.0:
			note("control", p, {"mode": g.mode, "step": str(g.sys("story").current_id())})
			_off_t = -60.0
			g.mode = "play"
			P.control = true
			cam.release()
		return
	_off_t = 0.0
	if _n % 10 == 0:
		if not W.fit(p) and P.state != "climb":
			_in_n += 1
			if _in_n == 3:
				note("inside", p, {"by": holds(0.3)})
		else:
			_in_n = 0
		if P.state != "swim" and p.y < W.height_at(p.x, p.z) - 0.8:
			_under_n += 1
			if _under_n == 3:
				note("under", p, {"land": snappedf(W.height_at(p.x, p.z), 0.1)})
		else:
			_under_n = 0
		var eye: Vector3 = cam.cam.global_position
		if eye.distance_to(p) < 14.0:
			_ball.radius = 0.09
			_q.shape = _ball
			_q.collision_mask = 1
			_q.transform = Transform3D(Basis(), eye)
			var hit: Array = P.body.get_world_3d().direct_space_state.intersect_shape(_q, 1)
			if not hit.is_empty():
				note("lens", eye, {"what": "in a solid", "by": _name_of(hit[0])})
			elif eye.y < W.height_at(eye.x, eye.z) - 0.05 and p.y > W.height_at(p.x, p.z) - 0.5:
				note("lens", eye, {"what": "under the land"})
			elif P.world_is_water(eye.x, eye.z) and eye.y < P.water_surface_at(eye.x, eye.z):
				note("lens", eye, {"what": "under water"})
			var see: Dictionary = P.ray(eye, p + Vector3.UP * (1.35 if P.state != "swim" else 0.3))
			if see.is_empty():
				_hid = 0.0
			else:
				_hid += DT * 10.0
				if _hid > 1.0 and _hid < 1.18:
					note("hidden", p, {"by": _name_of(see)})


## What touches her: names of the solids within a hand.
func holds(more := 0.12) -> Array:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4 + more
	cap.height = 1.6 + more
	_q.shape = cap
	_q.collision_mask = 1
	_q.exclude = [P.body.get_rid()]
	_q.transform = Transform3D(Basis(), P.pos + Vector3.UP * 0.85)
	var names := []
	for h in P.body.get_world_3d().direct_space_state.intersect_shape(_q, 6):
		var s := _name_of(h)
		if not s in names:
			names.append(s)
	return names


func _name_of(h: Dictionary) -> String:
	return Stands.name_of(g, h)


func note(kind: String, at: Vector3, more := {}) -> void:
	var key := "%s %d %d %d %s" % [kind, roundi(at.x / 3.0), roundi(at.y / 4.0), roundi(at.z / 3.0), more.get("out", more.get("what", ""))]
	if rows.has(key):
		rows[key].n += 1
		return
	var r := {"kind": kind, "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)], "over": snappedf(at.y - W.height_at(at.x, at.z), 0.01),
		"place": label, "state": P.state, "t": snappedf(clock, 0.1), "n": 1}
	r.merge(more)
	rows[key] = r


func _write() -> void:
	if out == "":
		return
	var f := FileAccess.open(out, FileAccess.WRITE)
	for k in rows:
		f.store_line(JSON.stringify(rows[k]))
	f.store_line(JSON.stringify({"kind": "run", "clock": clock, "label": label}))
	f.close()
