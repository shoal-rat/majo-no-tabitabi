extends RefCounted
## Resume after two deliveries. Exercise prevention as well as a dry
## landing, a rescue and a properly timed small wind.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const STEP := "c_e1_autumn"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var sv = r.sv
	var old_dir: String = sv.dir
	var old_disabled: bool = sv.disabled
	var here: Vector3 = r.P.pos
	sv.dir = "user://test_autumn_%d/" % OS.get_process_id()
	sv.disabled = false
	await sv.flow.start_journey("new")
	await r.f(10)
	r.Q.debug_skip_to("apprentice", STEP)
	await r.f(12)
	await _lesson(r)
	r.inp.sim_release_all()
	await sv.flow.start_journey("new")
	await r.f(9)
	var lesson = Stage.of(r.S).year.autumn
	r.ok(not lesson.visible and not lesson._leaves.on and not lesson._rake.on and not lesson._air,
		"no loose sparks after a change of journey")
	r.ok(not r.g.sys("spells").prop_cast.is_valid(),"release the spell hook")
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(sv.dir))
	sv.dir = old_dir
	sv.disabled = old_disabled
	sv.started = false
	r.P.teleport(here, true)


func _lesson(r) -> void:
	var b = Stage.of(r.S)
	var y = b.year.autumn
	var live := func(): return not r.S.dialogue.active and bool(y._rake.on)
	if not await Lesson._start(r, STEP, live):
		return
	r.ok(not y.pile.visible and y.mask == 0, "an empty circle on arrival")
	var c: Vector3 = y.ring_pos()
	for i in [1,2]:
		await _collect(r,y,c,i)
	r.eq(y._rake.n,2,"two heaps under the stones")
	r.eq(int(r.S.vars().get(y.SAVED,0)),6,"remember which two in arbitrary order")
	r.ok(y.pile.visible and y.pile.scale.x < 1.0, "the middle rises, one more heap to go")
	await r.sv.flow.start_journey("continue")
	await r.f(24)
	r.ok(r.sv.loaded and r.step() == STEP,"restore the same visit")
	r.ok(await r.until(live,3.0),"the yard resumes with the wind, no second talk required")
	r.eq(y._rake.n,2,"the two deliveries survived")
	r.ok(y.drift_pos(1)==null and y.drift_pos(2)==null and y.drift_pos(0)!=null, "only the right heap is still on the ground")
	r.ok(y.target()==[y.drift_pos(0)] and b.live_objective(STEP)==G.t("story.ep1.rakeAim"), "aim at the last drift")
	if y.drift_pos(0) == null:
		return
	await _collect(r,y,c,0)
	await r.read(func(): return y._leaves.on and not r.S.dialogue.active)
	r.ok(y.mask == 7 and y.target()==[c] and y.pile.scale.is_equal_approx(Vector3.ONE),
		"use the full heap for ignition")
	var fire = r.g.sys("elements").fire
	var unrelated: Vector3 = c+Vector3(8.7,0,3.33)
	fire.ignite(unrelated.x,unrelated.z,1.3,1.0)
	var other: int = fire.cells.size()
	y._quench(fire)
	r.ok(other>0 and other==fire.cells.size(),"the teacher does not extinguish unrelated fires")
	fire.extinguish(unrelated.x,unrelated.z,4.0)
	var target = y._landing[0]
	r.ok(fire.ember(target.x,target.z,y._source,y.YOUNG),"a dry spark catches")
	var result = fire.fan(target.x,target.z,0.82,1.0,0.0,1.0)
	r.ok(result.out == 1 and not result.fanned and not fire.is_burning_at(target.x,target.z),
		"a young coal goes out in an ordinary gust")
	for pos in y._landing:
		fire.wet(pos.x,pos.z,0.98,24.0)
	await Lesson._cast(r,Lesson._flat_from(c,r.P.pos,5.0),c,"fire")
	r.ok(await r.until(func(): return y._leaves.lit,2.0),"an ordinary cast lights the collected leaves")
	r.eq(fire.cells.size(),0,"aimed ignition does not start a grass fire")
	r.ok(await r.until(func(): return y._leaves.sparks == 3, 10.0),"all three sparks touch down")
	r.ok(not y._announced and not y.danger.is_finite() and not r.S.dialogue.active,
		"wet landings never interrupt or shout that the grass caught")
	r.ok(await r.until(func(): return r.S.dialogue.active,4.5),"a player who pre-waters also earns the chestnuts")

	await r.read(func(): return y._roast.t >= 0.0 or r.step() != STEP)
	var yaw: float = r.P.yaw
	await r.f(34)
	r.ok(y._roast.t >= 0.0 and y._roast.nut.visible and y._roast.actor.pose.eyes_only,
		"the hot chestnut rises from the open palm")
	r.ok(absf(angle_difference(r.P.yaw,yaw))<0.064, "following the hand does not turn the feet")
	await r.read(func(): return not r.S.dialogue.active,16)
	await r.f(4)
	r.ok(not y._roast.nut.visible and y._roast.t < 0.0 and r.P.actor.reach.R == null and not r.P.actor.pose.eyes_only,
		"advancing quickly clears the nut, gaze and palm")


func _collect(r,y,c:Vector3,i:int) -> void:
	for attempt in 5:
		var q = y.drift_pos(i)
		if q == null:
			return
		var away: Vector3 = q-c
		away.y = 0.0
		await Lesson._gust(r,q+away.normalized()*3.0,c+Vector3.UP*0.3)
		await r.until(func():return y.drifts[i].t < 0.0, 2.0)
		await r.f(4)
	r.ok(y.drift_pos(i)==null,"deliver drift %d" % i)
