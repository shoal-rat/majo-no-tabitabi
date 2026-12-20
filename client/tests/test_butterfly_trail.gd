extends RefCounted
## The clearing is a start point, not the destination once the insects move.
const Route := preload("res://tests/story/route.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const ID := "c_e1_butterflies"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	await r.sv.flow.start_journey("new")
	await r.f(6)
	r.Q.debug_skip_to("apprentice", ID)
	var e = Stage.of(r.S)
	var start: Vector3 = r.S.target(r.S.current())
	await r.place(start + Vector3.RIGHT)
	if await Lesson._start(r, ID, Lesson._task_on(r, "trail")):
		r.ok(await r.until(func(): return e._trail.i == 1 and e._trail.t >= 1.0,2.85), "arrive at the first rest")
		var pin: Vector3 = r.Q.targets("apprentice")[0]
		var flock = e.props.cloud
		r.ok(flock.visible and flock.multimesh.mesh.get_surface_count() == 1, "one shared batch")
		r.ok(flock.multimesh.instance_count >= 9, "enough wings to follow")
		r.ok(pin.distance_to(start) > 7.0, "the route has left the clearing")
		r.ok(pin.distance_to(flock.global_position) < 0.1, "pin stays on current insects")
		r.ok(pin.distance_to(e._rests.back()) > 20.0, "does not spoil the last stop")
		r.ok(Vector2(-sin(r.cam.yaw), -cos(r.cam.yaw)).dot(Vector2(pin.x - start.x, pin.z - start.z).normalized()) > 0.9,
			"return facing the first leg")
		await r.wait(1.33)
		r.ok(pin.is_equal_approx(r.Q.targets("apprentice")[0]), "butterflies wait at a rest")
		await r.place(pin + Vector3.FORWARD)
		await r.wait(0.91)
		var here: Vector3 = r.Q.targets("apprentice")[0]
		r.ok(here.distance_to(flock.global_position) < 0.27, "during flight too")
		r.ok(here.distance_to(pin) > 0.7, "approach sets off the next flight")
		r.ok(await r.until(func(): return e._trail.t >= 1.0,2.0), "next landing")
		for index in range(2, e._rests.size()):
			if not e._trail.on:
				break
			var stop: Vector3 = e._rests[index]
			await r.place(stop + Vector3.RIGHT)
			if index == e._rests.size()-1:
				r.ok(await r.until(func(): return not e._trail.on and flock._land > 0.99,3.2), "settle beside the reader")
			else:
				r.ok(await r.until(func(): return e._trail.i == index+1 and e._trail.t >= 1.0,2.85), "reach the following rest")
		r.ok(r.S.busy and not e._trail.on and r.Q.targets("apprentice").is_empty(),
			"no return pin after the last stop or during the greeting")
		r.ok(flock.alighting and flock._land > 0.99, "two leading butterflies have settled")
		for i in 2:
			var spot: Vector3 = flock.multimesh.get_instance_transform(i).origin
			r.ok(spot.is_finite() and spot.length() < 1.0, "perch follows the reader")
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(12)
	r.ok(not r.S.busy and e.task.is_empty(), "leaving the woods cancels the lesson")
	r.ok(not e.props.cloud or not e.props.cloud.visible, "no insects over a new game")
	r.sv.started = false
