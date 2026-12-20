extends RefCounted
## A short two-shot on the bank, then free look. A star is never
## selected on the player's behalf. They can get up on any input.
const Lens := preload("res://systems/camera/conversation.gd")
const U := Vector3.UP
const SEAT := Vector3(1.34,0.0,0.119)
var pupil: Actor
var seated := false
var _point := {"w":0.0, "wrist":Vector3.ZERO, "shaft":Vector3.BACK, "sighting":true}
var _age := -1.0
var _bearing := Vector3.INF


func begin(stage) -> void:
	clear()
	var p = stage.P()
	var cast = G.sys("cast")
	var tutor = cast.pos_of("fran") if cast else null
	if p == null or not tutor is Vector3 or not p.grounded or p.on_broom or p.dead:
		return
	var seat: Vector3 = tutor + SEAT
	if p.pos.distance_squared_to(seat) > 24.0 or not p.ray(p.pos + U*0.68, seat+U*0.68, true).is_empty():
		return
	var ground: Dictionary = p.ray(seat+U*0.44,seat-U*0.37)
	if ground.is_empty() or ground.normal.y < 0.96:
		return
	seated = p.stage_seat(ground.position, PI + 0.31, true)
	if seated:
		pupil = p.actor


func pair(stage, close := false) -> Dictionary:
	if not seated or not is_instance_valid(pupil) or pupil.current != "sit_ground":
		return {}
	var cam = G.sys("camera")
	var cast = G.sys("cast")
	var fran = cast.pos_of("fran") if cast else null
	if not cam or not cam.cam or not fran is Vector3:
		return {}
	var focus: Vector3 = fran + Vector3(0.66, 0.42, -0.02)
	var factor := Lens.width_factor(cam.cam.get_viewport().get_visible_rect().size.aspect())
	var offset := Vector3(-0.49,0.32,-2.62) if close else Vector3(0.95,0.42,-3.43)
	for side in [1.0,-1.0]:
		var eye := focus + offset*Vector3(side,1,1)*factor
		if cam.dialogue_blocked(focus,eye) or cam.dialogue_blocked(fran+U*0.57,eye) \
				or cam.dialogue_blocked(stage.P().talk_mark()+U*0.58,eye):
			continue
		cam.conversation({"eye":eye,"aim":focus,"fov":31.0 if close else 35.0,"pair":true})
		return {"cam":false,"quiet_hands":true}
	return {}


## Let the player see the answer on the same axis as the wand. Only the
## first spoken line gets this reverse angle, so the reply has faces again.
func answer(stage, what: String, light: Vector3) -> Dictionary:
	if not seated or not is_instance_valid(pupil) or pupil.current != "sit_ground":
		return {}
	var cam = G.sys("camera")
	if not cam or not cam.cam:
		return {}
	var eye: Vector3
	var aim: Vector3
	var fov := 56.0
	if what == "lamp":
		# Turning a hand on the ground through 180 degrees would break
		# the shoulder. Cut to the lamp she picked over her shoulder.
		eye = light + Vector3(1.69,0.12,-2.62)
		aim = light + Vector3(0.0,-0.17,0.0)
		fov = 34.0
		# The lantern has a physical body. Stop the sight test outside it.
		if cam.dialogue_blocked(aim.move_toward(eye,0.81),eye):
			return pair(stage)
	elif _age >= 0.0:
		var hand: Vector3 = stage.P().talk_mark() + U*0.52
		var forward := _bearing - hand
		forward.y = 0.0
		forward = forward.normalized()
		var right := forward.cross(U)
		var rise := 0.209 if what == "watch" else 0.214
		var side := 0.045 if what == "watch" else -0.075
		eye = hand - forward*1.48 + right*0.65 - U*0.22
		aim = eye + (forward - right*side + U*rise)*5.0
		if cam.dialogue_blocked(hand,eye) or cam.dialogue_blocked(aim,eye):
			return pair(stage)
	else:
		return pair(stage)
	var first := [true]
	var reverse := func(_who, _act, _actor):
		if first[0]:
			first[0] = false
			cam.conversation({"eye":eye,"aim":aim,"fov":fov})
		else:
			if pair(stage).is_empty():
				cam.release()
		return true
	return {"cam":false, "quiet_hands":true, "perform":reverse}


func open_sky(stage, what: String) -> void:
	var p = stage.P()
	if not p or not p.grounded or p.on_broom or p.speed > 0.48:
		return
	# Face the broad northern sky first. Keep the second question relative
	# to the player's own view of the first star. Turn back to the valley
	# for the last question, with the lamp still off-axis.
	if what == "watch":
		stage.frame_exit(p.pos+Vector3(-0.19,0,-1),0.30)
	elif what == "lamp":
		stage.frame_exit(p.pos+Vector3(0.26,0,1),0.075)


func point(p) -> void:
	if not seated or not is_instance_valid(pupil) or p.actor != pupil or pupil.current != "sit_ground":
		return
	if pupil.reach.R != null and not is_same(pupil.reach.R,_point):
		return
	var cam = G.sys("camera")
	if not cam or not cam.cam:
		return
	var sk := pupil.skeleton
	var local: Vector3 = sk.global_basis.orthonormalized().transposed() * -cam.cam.global_basis.z
	if local.z < 0.34:
		return
	# Use the actual aim at the press. The elbow opens to the outside of
	# the cheek and the tip follows the light even while the reply starts.
	_point.shaft = local
	_bearing = cam.cam.global_position - cam.cam.global_basis.z*40.0
	pupil.reach.R = _point
	_age = 0.0


func tick(p, dt: float, ask: Dictionary) -> void:
	if not seated:
		return
	if not is_instance_valid(pupil) or not p or p.actor != pupil or not p._on_grass or pupil.current != "sit_ground":
		clear()
		return
	if G.mode == "play" and ask.on:
		var cam = G.sys("camera")
		if cam and cam.cam:
			pupil.pose.attention = cam.cam.global_position - cam.cam.global_basis.z*40.0
	if _age < 0.0:
		return
	_age += dt
	if _age > 0.86 or not is_same(pupil.reach.R, _point):
		_release()
		return
	var sk := pupil.skeleton
	var arm: int = pupil.pose._b.armR
	if arm < 0:
		_release()
		return
	var origin := sk.get_bone_global_pose(arm).origin
	var axis: Vector3 = _point.shaft
	var unfold := smoothstep(0.015,0.345,_age)
	var weight := unfold*(1.0-smoothstep(0.5,0.86,_age))
	_point.w = weight
	_point.wrist = origin + Vector3(-0.141, -0.163+unfold*0.19, 0.087) + axis*0.34
	if _age < 0.54:
		pupil.pose.attention = _bearing


func _release() -> void:
	_age = -1.0
	_point.w = 0.0
	if is_instance_valid(pupil) and pupil.pose and is_same(pupil.reach.R,_point):
		pupil.reach.R = null
		if pupil.pose.motion:
			pupil.pose.motion.focus.stow()


func clear() -> void:
	_release()
	if is_instance_valid(pupil) and pupil.pose:
		pupil.pose.end_line()
	pupil = null
	seated = false
