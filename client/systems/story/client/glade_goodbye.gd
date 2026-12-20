extends RefCounted
## The glade is a wind lesson, a goodbye, and the answer to the first
## butterfly chase. Time the calls to the reader and the flight to the sky.
const Clover := preload("res://systems/story/client/glade_clover.gd")
const Lens := preload("res://systems/camera/conversation.gd")
const Clasp := preload("res://systems/story/client/star_clasp.gd")
const Flock := preload("res://systems/story/client/pilgrim_butterflies.gd")
const AIR := preload("res://assets/story/ep1/over_the_hill.ogg")
const LIFT := "c_e1_liftFlowers"
const DIR := Vector3(-0.967,0,0.255)
const UP := Vector3.UP
var B
var field
var patch: Node3D
var _from: Vector3
var _yaw := 0.0
var _shot := false
var _sent := false
var _pin := Clasp.new()
var _last := false
var _bob := 0.0
var _holding := false
var _watching: ActorPose


func _init(stage) -> void:
	B = stage
	field = stage.props


func reset(active: bool) -> void:
	_end_shot()
	_relax()
	_finish_pin()
	_holding = false
	_sent = false
	if not active and field and field.cloud and field.cloud.alighting:
		field.cloud.reset_flight()
	if active:
		var at: Vector3 = B.place(LIFT)
		if not patch:
			patch = Clover.new().plant(field,at)
		field.cloud.reset_flight()
		field._cloud.burst = 0.0
		field.cloud.show()
		field.set_cloud(at+UP*0.57,false)
	if patch:
		patch.visible = active


func _end_shot() -> void:
	if _shot:
		var cam = G.sys("camera")
		if cam:
			cam.end_glance()
		_shot = false


## A view across both brims. Keep the faces above the text box on
## landscape and pull back to fit the same action on a narrow phone.
func _watch(at: Vector3, duration: float, lower := false) -> void:
	var p = B.P()
	var cam = G.sys("camera")
	if not p or not cam or not cam.cam or cam.cinematic_active:
		return
	var student: Vector3 = p.pos+UP*1.13
	var delta := at-student
	delta.y = 0.0
	var axis := delta.normalized() if delta.length_squared() > 0.15 else DIR
	var size: Vector2 = cam.cam.get_viewport().get_visible_rect().size
	var wide := size.x/maxf(1.0,size.y)
	var reach := maxf(5.18,delta.length()*0.79+3.54)*clampf(1.04/maxf(wide,0.1),1.0,1.98)
	var centre := student.lerp(at,0.51)-UP*(0.33 if lower else 0.04)
	# At the pupil's shoulder, the two raised hands fall against the
	# open sky and clear the posts at either end of the drying line.
	var sides := [0.41,0.58,0.84,-0.8,1,-1] if lower else [0.83,-0.83,1,-1]
	for hand: float in sides:
		var cross := axis.cross(UP)*hand
		var eye := centre + (cross-axis*(1.16-absf(hand))).normalized()*reach + UP*(0.133 if lower else 0.29)
		if lower and eye.x > B.place("c_e1_line").x-0.38:
			continue
		if cam.dialogue_blocked(at,eye):
			continue
		cam.glance({"eye":eye,"aim":centre,"fov":42.5 if lower else 46.0,"pair":true,"wide":true},centre,duration)
		if cam.showing_pair:
			_shot = true
			return


func rise(ok: Callable) -> void:
	var cast = G.sys("cast")
	var home = cast.pos_of("fran") if cast else null
	var p = B.P()
	if not (home is Vector3) or not p:
		return
	_from = home + UP*1.62
	_yaw = B.face_to(home,p.pos)
	var t := 0.0
	_watch(home + UP*1.91,1.14)
	while t < 1.76:
		var dt: float = await B.stepped
		if dt < 0.0 or not ok.call():
			return
		t += dt
		var k := smoothstep(0.0,1.68,t)
		var height := 1.62*k + sin(k*PI)*0.18
		cast.air_pose("fran",home+UP*height,_yaw,true)
	_end_shot()


func _brim() -> Vector3:
	var cast = G.sys("cast")
	var actor = cast.actor("fran") if cast else null
	if actor and actor.skeleton:
		var perch := Flock.brim(actor.skeleton)
		if perch.is_finite():
			return perch
	return _from+UP*1.45


## Keep the gust and the first visible motion on the same frame.
## Spiral away from the laundry and round to the teacher's brim.
func lift(ok: Callable) -> bool:
	var start: Vector3 = field._cloud.pos
	var on := func(kind: String, misses: int) -> bool:
		if kind == "strong":
			field.scatter_fx(start)
			if B.lget("ep1_lift") != "scattered" and misses == 0:
				B.lset("ep1_lift", "scattered")
			await B.say("c_e1_liftScatter")
			await B.hold(1.0,ok)
			return false
		if kind == "weak":
			B.toast(G.t("story.ep1.glade.nearer"))
			return false
		B.coach({})
		_watch(start.lerp(_brim(),0.53),1.8)
		var t := 0.0
		while t < 1.75:
			var dt: float = await B.stepped
			if dt < 0.0 or not ok.call():
				return false
			t += dt
			var u := smoothstep(0.0,1.57,t)
			var curl := Vector3(cos(u*TAU)*0.47,0.42,sin(u*TAU)*0.47)*sin(u*PI)
			var focus := start.lerp(_brim(),u)+curl
			if u < 0.66:
				field.set_cloud(focus,true)
			else:
				field.cloud_on(focus)
		_end_shot()
		return true
	return await B.precise_task(ok, {"prop":LIFT,"task":"story.ep1.task.lift","hint":"c_e1_liftHint","on":on})


## Look up past the shoulder to the visitor on the brim. From the
## default standing reverse the rim eclipses the speaker's eyes.
func butterflies() -> Dictionary:
	var p = B.P()
	if not p or not p.actor:
		return {}
	var head := _from + UP*1.12
	var axis := Vector3(sin(_yaw),0,cos(_yaw))
	var side := axis.cross(UP)
	var pupil := Lens.eyes(p.actor,p.pos)
	var aim := head + UP*0.047
	var first := {"eye":head+(axis+side*0.12)*2.09-UP*0.85,
		"aim":aim,"fov":34.0,"object_only":true}
	var answer := {"eye":head+(axis-side*0.29)*2.03-UP*0.59,
		"aim":aim,"fov":33.0,"object_only":true}
	var reply := {"eye":pupil-(axis+side*0.48)*1.95+UP*0.23,
		"aim":pupil+UP*0.042,"fov":31.0,"portrait":true}
	var shots := {0:first,1:reply,2:answer,3:reply,4:answer}
	var accent := func(who, act, _actor):
		# Smile at the butterfly. Keep both hands steady on landing.
		return who == "fran" and act == "laugh"
	return {"npc":"fran","quiet_hands":true,"inserts":shots,"perform":accent}


## Hold near the pupil through all three lines, even for a slow
## reader. Give her time to answer before banking toward the ridge.
func wave(ok: Callable) -> bool:
	var cast = G.sys("cast")
	var player = B.P()
	if not cast or not player:
		return false
	_sent = false
	_holding = true
	_bob = 0.0
	var fire := func():
		if not _holding or _sent:
			return
		_sent = true
		player.play_action("wave",{"face":_from,"layer":"upper","restart":true})
		B.coach({})
	var hot = B.hot(func(): return player.pos, "story.prompt.c_e1_wave", fire, 3.0,func(): return _holding and not _sent)
	_watch(_from+UP*1.05,5.25,true)
	var t := 0.0
	var reply := 0.0
	var answered := false
	while (t < 3.6 or _sent) and _holding:
		var dt: float = await B.stepped
		if dt < 0.0 or not ok.call():
			_holding = false
			break
		t += dt
		if _sent:
			reply += dt
			if reply >= 0.34 and not answered:
				cast.gesture("fran","wave")
				answered = true
			if reply >= 1.33:
				break
	if hot and hot.has_method("remove"):
		hot.remove()
	B._hot.erase(hot)
	if not _holding or not ok.call():
		_end_shot()
		return false
	var released: bool = _shot and not G.sys("camera").showing_pair
	if released:
		_shot = false
	# A single owner awaits the last answer. A skipped line, reload
	# or a new journey must never start a second camera or dialogue.
	var quiet := func(_who, act, _actor): return _sent or act == null
	await B.say("c_e1_waveFran", {"npc":"fran","cam":not _shot and not released,"keep_cam":_shot or released,"quiet_hands":true,"perform":quiet})
	var proceed: bool = _holding and ok.call()
	_holding = false
	_end_shot()
	if not proceed:
		return false
	return await _leave(cast,player,ok,not released)


func hover(dt: float) -> void:
	if _last and is_instance_valid(_pin.actor):
		_pin.gesture(dt)
		if _pin._t >= 1.83:
			_finish_pin()
	if not _holding:
		return
	_bob += dt
	var cast = G.sys("cast")
	if cast:
		var pos := _from + UP*0.063*sin(_bob*2.7)
		cast.air_pose("fran",pos,_yaw,true)
		field.cloud_on(_brim())


func _leave(cast, player, ok: Callable, follow: bool) -> bool:
	var cam = G.sys("camera")
	field.cloud.alighting = false
	var t := 0.0
	var p: Vector3 = player.pos
	var head := _from+UP*1.06
	var previous := _from
	var seconds := 5.86
	var audio = G.sys("audio")
	if audio:
		audio.phrase(AIR)
	if follow and cam and not cam.cinematic_active:
		for offset: Vector3 in [Vector3(1.48,1.26,-4.44), Vector3(1.68,1.59,4.16),Vector3(-0.51,1.52,-4.32)]:
			var eye := p+offset
			if eye.x > B.place("c_e1_line").x - 0.37 or cam.dialogue_blocked(head,eye):
				continue
			var opening := head.lerp(p+UP*1.22,0.41)
			cam.glance({"eye":eye,"aim":opening,"fov":49.0,"wide":true,"pair":true},head,seconds)
			if cam.showing_pair:
				_shot = true
				break
	var ride := {"air":Vector3.ZERO,"dip":0.0,"gaze":-0.7,"bank":0.0,"pitch":0.0,"stop":0.0}
	while t < seconds:
		var dt: float = await B.stepped
		if dt < 0.0 or not ok.call():
			if audio:
				audio.end_phrase(AIR)
			_end_shot()
			_relax()
			return false
		t += dt
		var k := clampf(t/seconds,0,1)
		var turn := smoothstep(0.0,0.21,k)
		var bank := sin(PI*turn)
		var yaw := lerp_angle(_yaw,atan2(DIR.x,DIR.z),turn)
		var dist := k*k*120.0
		var height := 13.6*smoothstep(0.0,0.48,k) + 10.2*k
		var pos := _from + DIR*dist + UP*height
		ride.air = (pos-previous)/maxf(0.001,dt)
		ride.gaze = -bank*0.78
		ride.dip = turn*0.62
		ride.bank = bank*0.36
		ride.pitch = -0.29*sin(PI*minf(1.0,k/0.55))-0.09*turn
		cast.air_pose("fran",pos,yaw,true,ride)
		field.set_cloud(pos+UP*1.34,true)
		if _shot:
			var aim := pos+UP*1.12
			aim = aim.lerp(p+UP*1.22,0.41*(1.0-smoothstep(0.04,0.23,k)))
			_shot = cam.pan_glance(aim)
		# If the player takes over, let the look end and keep the new bearing.
		if _shot and player.actor and player.actor.pose and player.speed < 0.32:
			var glance := pos+UP*1.17
			if _watching != player.actor.pose:
				_relax()
				_watching = player.actor.pose
				_watching.attend(glance,false,true)
			else:
				_watching.attention = glance
			player.face_aim_t = 0.12
			player.face_yaw = B.face_to(player.pos,pos)
		else:
			_relax()
		previous = pos
	_end_shot()
	field.cloud.hide()
	_relax()
	return true


func _relax() -> void:
	if is_instance_valid(_watching) and _watching.eyes_only:
		_watching.end_line()
	_watching = null


func _finish_pin() -> void:
	if _last:
		_pin.clear()
		_last = false


## A small echo of the pinning ceremony. Only the hand reaches;
## no second grant, reward, sound or forced camera when she moves.
func home(ok: Callable) -> void:
	var player = B.P()
	if not player or not player.actor or not player.actor.pose:
		await B.say("c_e1_waveEnd")
		return
	var actor = player.actor
	var after := Lens.eyes(actor,player.pos)
	var front := Vector3(sin(player.yaw),0,cos(player.yaw))
	var right := front.cross(UP)
	var distance := 1.94
	var view := after+(front+right*0.39)*distance-UP*0.18
	var focus := after-UP*0.185
	var close := {"eye":view,"aim":focus,"fov":29.0,"portrait":true}
	var wide := {"eye":after+(front-right*0.64)*2.34,"aim":focus,"fov":32.0,"portrait":true}
	var shots := {1:close,2:close,3:wide,4:wide}
	var count := [0]
	var hush := func(_who, _act, speaker):
		count[0] += 1
		if count[0] == 1 and speaker == actor and actor.reach.R == null and player.grounded and not player.on_broom:
			_last = _pin.prepare(actor)
		if count[0] == 3:
			_finish_pin()
			actor.set_expression("fun",0.48,2.7)
		return true
	var glimpse := func():
		# Frame the pupil at the near third even in portrait. The same
		# over-shoulder offset on a narrow phone cuts off the whole brim.
		var size: Vector2 = actor.get_viewport().get_visible_rect().size
		var aspect := size.x / maxf(1.0,size.y)
		var inset := clampf(aspect / 1.57,0.22,1.0)
		var eye := after-front*(3.48-0.58*inset)+right*(1.46*inset)-UP*0.51
		return {"eye":eye,"aim":after+front*4.2+UP*0.97,"wide":true,"fov":43.0,"shoulder":true}
	await B.say("c_e1_waveEnd",{"perform":hush,"quiet_hands":true,"inserts":shots,"narration":glimpse})
	_finish_pin()
	if ok.call():
		B.frame_exit(B.place("c_e1_yardMother"),-0.18)
