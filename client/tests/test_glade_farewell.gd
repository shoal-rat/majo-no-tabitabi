extends RefCounted
## Separate from the normal route, which already reaches this step on
## foot. Pause for a slow reader and try the last instant of the prompt.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const STEP := "c_e1_glade"
const DIR := "user://test_glade_farewell/"
var raised := 0
var maximum := 0.0
var farthest := 0.0


func _sample(actor) -> void:
	var pose: ActorPose = actor.pose
	if not pose.passenger or actor.upper_state != "wave" or actor._u < 0.92:
		return
	var sk := pose.get_skeleton()
	var head := sk.get_bone_global_pose(pose._b.head)
	var local := head.affine_inverse() * sk.get_bone_global_pose(pose._b.handR).origin
	var left := sk.get_bone_global_pose(pose._b.handL).origin
	if local.y > 0.06:
		raised += 1
		farthest = maxf(farthest,Vector2(local.x,local.z).length() - pose.hat.x)
	maximum = maxf(maximum,left.distance_to(pose.passenger.targets[1]))


func _reach(r, b) -> bool:
	var start: Vector3 = b.place("c_e1_gladeFran")
	var offset := Vector3(-1.3,0,-0.94)
	r.Q.debug_skip_to("apprentice",STEP)
	r.P.teleport(start+offset,true)
	await r.f(13)
	r.ok(b.year.goodbye.patch.is_visible_in_tree(),"the last wind has a flower bed")
	if not await Lesson._start(r,STEP,Lesson._task_on(r,"wind"),offset):
		return false
	var at: Vector3 = b.props._cloud.pos
	await Lesson._gust(r,Lesson._flat_from(at,r.P.pos+Vector3(0.01,0,0),5.0),at)
	var prompt := func():
		var h = r.g.sys("interact").current
		return r.step()!=STEP or (h and h.get("prompt") is Callable and h.prompt.call()==r.g.t("story.prompt.c_e1_wave"))
	await r.read(prompt)
	var ready: bool = r.step()==STEP and prompt.call()
	r.ok(ready,"the gesture is offered after a successful gust")
	return ready


func _line(r, id: String) -> bool:
	return r.S.dialogue.active and r.S.dialogue.cur and r.S.dialogue.cur.id == id


func _read_slowly(r,b) -> void:
	var n = r.g.sys("cast").get_npc("fran")
	var actor = n.actor
	var here: Vector3 = n.pos
	var cam = r.g.sys("camera")
	r.ok(cam.showing_pair,"teacher and student are framed before the wave")
	await r.wait(3.12)
	actor.pose.modification_processed.connect(_sample.bind(actor))
	r.inp.sim_tap("interact")
	await r.f(10)
	r.ok(r.P.actor.upper_state=="wave","a late tap starts the gesture")
	var opening := func():return _line(r,"c_e1_waveFran")
	r.ok(await r.until(opening,2.4),"the answer opens")
	if not opening.call():
		return
	r.ok(raised>3 and farthest>0.03 and maximum<0.018,"the right wrist clears the brim, left hand stays on shaft")
	print("[farewell] frames %d, palm past brim %.3f, rear grip %.4f" % [raised,farthest,maximum])
	await r.wait(10.3)
	r.ok(opening.call() and cam.showing_pair,"reading past the original flight duration holds both actors")
	r.ok(n.pos.distance_to(here)<0.16 and actor.is_visible_in_tree() and n.mounted,"the flight waits for the last line")
	r.ok(b.props.cloud.visible and b.props.cloud.alighting,"butterflies stay near the brim")
	r.inp.sim_tap("attack")
	r.inp.sim_look(-9,6)
	await r.f(9)
	r.ok(cam.showing_pair and opening.call(),"a click for the next page keeps the two-shot")
	await r.read(func():return not opening.call())
	await r.f(27)
	var audio = r.g.sys("audio")
	r.ok(audio._phrase and audio._phrase.bus == &"Music" and audio._phrase.stream == b.year.goodbye.AIR, "the flute enters on the music bus at takeoff")
	r.ok(audio._backing < 0.2,"the forest score recedes for the melody")
	r.ok(cam.showing_pair and n.pos.distance_to(here)>0.26,"take off on the last page")
	r.inp.sim_look(69.0,-11.0)
	await r.f(12)
	r.ok(not cam.showing_pair,"look input returns the camera")
	r.ok(not r.P.actor.pose.eyes_only,"the gaze releases with the view")
	await r.f(39)
	r.ok(not cam.showing_pair,"the departing actor never takes it back")
	r.ok(await r.until(func(): return _line(r,"c_e1_waveEnd"),7.0),"the pupil gets the final word")
	await r.read(func():return r.step()!=STEP)
	r.eq(r.step(),"c_e1_home","return home")
	await r.f(14)
	r.ok(not cam.showing_pair and not b.year.goodbye.patch.visible and not b.props.cloud.alighting,"free the camera and both props")
	r.ok(r.P.actor.pose.lapel.is_empty(),"a quick reader does not carry the hand target into the next scene")


func _late_camera(r,b) -> void:
	var cam = r.g.sys("camera")
	r.ok(cam.showing_pair,"start with a two-shot")
	r.inp.sim_look(-44.0,12.0)
	await r.f(11)
	r.ok(not cam.showing_pair, "can turn away before the gesture")
	r.ok(await r.until(func(): return _line(r,"c_e1_waveFran"),4.3),"the teacher calls even without a tap")
	r.ok(not cam.cinematic_active and not b.year.goodbye._sent, "no forced wave or snap back on timeout")
	await r.read(func(): return not _line(r,"c_e1_waveFran"))
	await r.f(20)
	r.ok(not cam.showing_pair, "respect the chosen bearing at takeoff")
	await r.sv.flow.start_journey("new")
	await r.f(13)
	var audio = r.g.sys("audio")
	r.ok(not audio._phrase or not audio._phrase.stream, "no stray phrase after a scene abort")
	r.ok(not cam.cinematic_active and not b.props.cloud.alighting, "leaving early releases the shot and flock")
	r.ok(not _line(r,"c_e1_waveEnd") and r.step() != "c_e1_home", "an interrupted takeoff cannot start the next scene")


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var folder: String = r.sv.dir
	var disabled: bool = r.sv.disabled
	r.sv.dir = DIR
	r.sv.disabled = false
	r.sv.erase()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	var b = Stage.of(r.S)
	if await _reach(r,b):
		await _read_slowly(r,b)
	if await _reach(r,b):
		await _late_camera(r,b)
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false
