extends RefCounted
## A short kneel on the pupil's left. The cast normally keeps adjacent
## travellers 80 cm apart. Suspend that separation for the paired marks
## only, leaving both physical colliders and the player's save alone.
const Magic := preload("res://systems/story/client/clearing_magic.gd")
const ARM := ["R","L"]
var actor: Actor
var pupil: Actor
var mark
var hand := {}
var shoulder := Transform3D.IDENTITY
var elapsed := 0.0
var away := -1.0
var count := 0


func begin(stage, cast, player) -> Dictionary:
	if not cast or not player or not player.actor is Actor or not player.grounded or player.on_broom:
		return {}
	var n = cast.get_npc("fran")
	if not n or not is_instance_valid(n.actor) or not n.actor.pose or not n.actor.skeleton or not n.holder:
		return {}
	if n.actor.reach.R != null or n.actor.reach.L != null:
		return {}
	var to: Vector3 = player.pos
	var across: Vector3 = n.pos-to
	if across.length() > 15.0 or absf(across.y)>1.0:
		return {}
	var aim: float = stage.face_to(to,n.pos) if across.length()>0.1 else player.yaw
	var trace := Transform3D(Basis(Vector3.UP,aim),to)
	var spot := trace*Vector3(0.384,0.0,-0.338)
	var h: float = player.ground_y_at(spot.x,spot.z,spot.y+0.41)
	if absf(h-to.y) > 0.078 or not player.stage_seat(to,aim,true):
		return {}
	spot.y = h
	actor = n.actor
	pupil = player.actor
	mark = n
	mark.paired = true
	shoulder = trace
	elapsed = 0.0
	away = -1.0
	count = 0
	var yaw := aim-0.665
	cast.walk_pose("fran",spot,yaw)
	mark.cur_yaw = yaw
	mark.sep = Vector3.ZERO
	mark.holder.global_transform = Transform3D(Basis(Vector3.UP,yaw),spot)
	actor.stop("upper",0.0)
	actor.play("kneel",{"fade":0.0,"restart":true})
	mark.posed = "kneel"
	pupil.stop("upper",0.0)
	actor.pose.kneel_close = true
	for side in ARM:
		var right: bool = side == "R"
		var sign_x := -1.0 if right else 1.0
		var forward := Vector3(-0.74,-0.16,-0.65) if right else Vector3(-0.59,-0.51,0.60)
		var x := forward.normalized()*sign_x
		var y := (Vector3.FORWARD if right else Vector3.BACK).slide(x).normalized()
		var palm := actor.skeleton.global_basis.orthonormalized().inverse() * trace.basis * Basis(x,y,x.cross(y))
		hand[side] = {"palm":palm,"grip":Vector3(sign_x*0.058,-0.019,0),"curl":0.0,"target":Vector3.ZERO,"w":0.0}
		actor.reach[side] = hand[side]
	tick(0.0)
	var view := Magic.shot(pupil,Vector3(0.171,0.571,-0.067),Vector3(0.21,0.117,2.13),36.0)
	var opts := Magic.frame(view)
	opts["perform"] = beat
	opts["quiet_hands"] = true
	return opts


func beat(_who: String, _act, _a) -> bool:
	count += 1
	# Separate before the player chooses what to say.
	if count >= 4 and away < 0:
		away = elapsed
	return true


func tick(dt: float) -> void:
	if not mark:
		return
	if not is_instance_valid(actor) or not is_instance_valid(pupil) or not mark.paired:
		clear()
		return
	elapsed += dt
	var relax := smoothstep(0.0,0.45,elapsed-away) if away >= 0 else 0.0
	for side in ARM:
		var action: Dictionary = hand[side]
		var right: bool = side == "R"
		var t := smoothstep(0.02,0.53,elapsed-(0.0 if right else 0.07))*(1.0-relax)
		var where := Vector3(0.018,0.426,-0.235) if right else Vector3(0.14,0.411,-0.083)
		where += Vector3(0.12,0.024,-0.031 if right else 0.11)*(1.0-t)
		where.y += (0.005 if right else 0.014)*sin(elapsed*3.1)
		action.target = shoulder*where
		if relax > 0.0:
			var at := Vector3(0.305,0.54,0.065) if not right else Vector3(0.072,0.426,-0.337)
			action.target = action.target.lerp(shoulder*at,relax)
		action.w = smoothstep(0.0,0.35,elapsed)
		action.curl = 0.11*t


func clear() -> void:
	if not mark:
		return
	if is_instance_valid(actor):
		for side in hand:
			if is_same(actor.reach[side],hand[side]):
				actor.reach[side] = null
		if actor.pose:
			actor.pose.kneel_close = false
		if actor.current == "kneel":
			actor.play("idle",{"fade":0.26})
	mark.paired = false
	mark = null
	actor = null
	pupil = null
	hand.clear()
