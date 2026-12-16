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
		await r.f(165)
		var pin: Vector3 = r.Q.targets("apprentice")[0]
		var flock = e.props.cloud
		r.ok(flock.visible and flock.multimesh.mesh.get_surface_count() == 1, "one shared batch")
		r.ok(flock.multimesh.instance_count >= 9, "enough wings to follow")
		r.ok(pin.distance_to(start) > 7.0, "the route has left the clearing")
		r.ok(pin.distance_to(flock.global_position) < 0.1, "pin stays on current insects")
		r.ok(pin.distance_to(e._rests.back()) > 20.0, "does not spoil the last stop")
		r.ok(Vector2(-sin(r.cam.yaw), -cos(r.cam.yaw)).dot(Vector2(pin.x - start.x, pin.z - start.z).normalized()) > 0.9,
			"return facing the first leg")
		await r.f(80)
		r.ok(pin.is_equal_approx(r.Q.targets("apprentice")[0]), "butterflies wait at a rest")
		await r.place(pin + Vector3.FORWARD)
		await r.f(55)
		var here: Vector3 = r.Q.targets("apprentice")[0]
		r.ok(here.distance_to(flock.global_position) < 0.27, "during flight too")
		r.ok(here.distance_to(pin) > 0.7, "approach sets off the next flight")
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(12)
	r.ok(not r.S.busy and e.task.is_empty(), "leaving the woods cancels the lesson")
	r.ok(not e.props.cloud or not e.props.cloud.visible, "no insects over a new game")
	r.sv.started = false
