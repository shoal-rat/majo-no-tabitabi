extends RefCounted
## Keep progress at a transition where there is still an active dialogue.
## Exercise the same small wind and ice casts as the chapter route.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const STEP := "c_e1_summer"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var sv = r.sv
	var old_dir: String = sv.dir
	var old_disabled: bool = sv.disabled
	var here: Vector3 = r.P.pos
	sv.dir = "user://test_shower_%d/" % OS.get_process_id()
	sv.disabled = false
	await sv.flow.start_journey("new")
	await r.f(10)
	r.Q.debug_skip_to("apprentice", STEP)
	await r.f(12)
	await _lesson(r)
	r.inp.sim_release_all()
	await sv.flow.start_journey("new")
	await r.f(9)
	var y = Stage.of(r.S).year
	r.ok(y.rain and not y.rain.visible and not y._rain.on and y.rain.beads.visible_instance_count == 0,
		"no stray precipitation when changing journeys")
	r.ok(y.PR.linen.wet == 0.0, "return with dry linen")
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(sv.dir))
	sv.dir = old_dir
	sv.disabled = old_disabled
	sv.started = false
	r.P.teleport(here, true)


func _lesson(r) -> void:
	var b = Stage.of(r.S)
	var y = b.year
	var live := func(): return not r.S.dialogue.active and bool(y._rain.on)
	if not await Lesson._start(r, STEP, live):
		return
	var sky = y.rain
	var c := {"step": {"id": STEP}}
	var line: Vector3 = y._line_center()
	var at: Vector3 = y._rain.pos
	await r.f(32)
	r.ok(b.targets(c)[0] == y._rain.pos and at.distance_to(y._rain.pos) > 0.1, "the compass follows the moving cloud")
	r.ok(sky.beads.visible_instance_count > 0 and sky.shards.visible_instance_count == 0, "rain, not hail, on approach")
	var verts: Array = sky.skin.mesh.surface_get_arrays(0)
	var outside := true
	for i in verts[Mesh.ARRAY_VERTEX].size():
		var p: Vector3 = verts[Mesh.ARRAY_VERTEX][i]
		var n: Vector3 = verts[Mesh.ARRAY_NORMAL][i]
		outside = outside and n.is_finite() and p.dot(n) > 0.0
	r.ok(outside, "all cloud normals point outwards including both poles")
	await Lesson._element(r, "ice")
	await r.place(Lesson._flat_from(line, at, 4.0))
	await r.aim_at(y._rain.pos)
	r.inp.sim_tap("cast")
	r.ok(await r.until(func(): return y._rain.hail > 0.0, 1.5), "cast into the first rain cell")
	if y._rain.hail <= 0.0:
		return
	await r.f(99)
	r.ok(sky.shards.visible_instance_count > 0 and sky.beads.visible_instance_count == 0,
		"already airborne drops finish before the ice shower")
	r.eq(b.live_objective(STEP), r.g.t("story.ep1.rainIce"), "recognise a frozen cloud immediately")
	var best := INF
	var samples := 0
	var moving := 0
	var floor_error := 0.0
	for i in sky.age.size():
		var strike: Vector3 = sky.to_global(sky.contact[i])
		var floor_hit: Dictionary = r.P.ray(strike+Vector3.UP*0.49, strike-Vector3.UP*0.49)
		if not floor_hit.is_empty():
			floor_error = maxf(floor_error, absf(strike.y - floor_hit.position.y - 0.045))
			samples += 1
		if sky.age[i] > 0.055 and sky.age[i] < sky.duration[i]:
			moving += 1
			best = minf(best, (sky.start[i] as Vector3).distance_to(sky.contact[i]))
	r.ok(moving > 1 and best > 1.0, "the fall does not shrink with the cloud (%d drops, minimum %.2f m)" % [moving,best])
	r.ok(samples > 4 and floor_error < 0.09, "ground contact under a moving emitter (%d hits, max %.3f m error)" % [samples, floor_error])
	r.ok(await r.until(func(): return r.S.dialogue.active, 6.0), "the first cloud has gone")
	r.eq(int(r.S.vars().get(y.RAIN_SAVE,-1)), 1, "record the first direction before opening the reply")
	await r.sv.flow.start_journey("continue")
	await r.f(12)
	r.ok(r.sv.loaded and r.step() == STEP and b.lget("ep1_sheets") == "hail", "first solution survives the change of journey")
	if not await Lesson._start(r, STEP, live):
		return
	r.eq(y._rain.i, 1, "resume from the second cloud")
	r.ok(await r.until(func(): return y._rain.wet > 0.0, 15.0), "an untreated cloud reaches the line")
	r.ok(await r.until(func(): return r.S.dialogue.active, 6.0), "the linen soaks without intervention")
	await r.read(live)
	r.ok(y._rain.i == 1 and y._rain.wet == 0.0 and b.lget("ep1_sheets") == "hail", "dry the sheets, repeat only this cloud")
	for i in [1,2]:
		var here: Vector3 = y._rain.pos
		await Lesson._gust(r, Lesson._flat_from(line, here, 4.0), here)
		await r.until(func(): return int(r.S.vars().get(y.RAIN_SAVE, -1)) == i+1, 3.0)
		r.eq(int(r.S.vars().get(y.RAIN_SAVE, -1)), i+1, "advance by one on a gust")
	r.eq(b.lget("ep1_sheets"), "hail", "ending remembers the original method")
