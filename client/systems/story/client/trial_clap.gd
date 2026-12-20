extends RefCounted
## A short cue to start the lesson. Bind both hands to the same contact
## plane in the shoulder frame. The left palm receives the right hand.
const SIDES := ["R","L"]
const CONTACT := 0.31
const END := 0.58
var hands := {}
var actor: Actor
var centre := Vector3.ZERO
var eye := Vector3.ZERO


func begin(cast) -> bool:
	var a = cast.actor("fran") if cast else null
	if not a is Actor or not a.pose or not a.skeleton or a.reach.R != null or a.reach.L != null:
		return false
	actor = a
	var sk := actor.skeleton
	for side in SIDES:
		var arm := sk.find_bone("J_Bip_" + side + "_UpperArm")
		if arm < 0:
			return false
		centre += 0.5*sk.get_bone_global_pose(arm).origin
	centre += Vector3(0,-0.005,0.37)
	for side in SIDES:
		var sign_x := -1.0 if side == "R" else 1.0
		var forward := Vector3(0,0.84,0.54) if side == "R" else Vector3(0,0.61,0.79)
		var axis := forward.normalized()*sign_x
		var outward := Vector3.RIGHT*sign_x
		var palm := Basis(axis,outward,axis.cross(outward))
		var grip := Vector3(sign_x*0.073,-0.019,0)
		hands[side] = {"palm":palm,"grip":grip,"curl":0.0,"target":Vector3.ZERO,"w":0.0,"spread":sign_x}
		actor.reach[side] = hands[side]
	_frame()
	return true


func _frame() -> void:
	var cam = G.sys("camera")
	if not cam:
		return
	var sk := actor.skeleton
	var aim := sk.to_global(centre + Vector3(0,0.095,-0.15))
	for side: float in [1,-1]:
		eye = aim + sk.global_basis * Vector3(side*0.81,-0.084,1.68)
		if not cam.dialogue_blocked(aim,eye):
			cam.glance({"eye":eye,"aim":aim,"fov":34.0,"object_only":true},aim-Vector3.UP*0.028,0.68)
			if cam.cinematic_active:
				return


func pose(time: float) -> void:
	var span := 1.0-smoothstep(0.152,CONTACT,time)
	var rebound := smoothstep(CONTACT+0.026,0.463,time)
	var take := smoothstep(-0.104,0.17,time)
	var w := take*(1.0-smoothstep(0.412,END,time))
	for side in SIDES:
		var h: Dictionary = hands[side]
		var apart := 0.004 + span * (0.214 if side == "R" else 0.137) + rebound * 0.114
		var height := -0.07*span - rebound*0.042
		var offset := Vector3(h.spread*apart, height,-0.06*span)
		h.target = actor.skeleton.to_global(centre+offset)
		h.w = w


func release() -> void:
	if is_instance_valid(actor) and actor.pose:
		for side in hands:
			if is_same(actor.reach[side],hands[side]):
				actor.reach[side] = null
	var cam = G.sys("camera")
	if cam:
		cam.end_glance()


func play(stage, ok: Callable) -> void:
	if not begin(G.sys("cast")):
		await stage.hold(0.5,ok)
		return
	var elapsed := -0.12
	while ok.call() and is_instance_valid(actor) and elapsed < END:
		pose(elapsed)
		var dt: float = await stage.stepped
		if dt < 0.0 or not ok.call() or not is_instance_valid(actor):
			break
		if elapsed < CONTACT and elapsed + dt >= CONTACT:
			var at := actor.skeleton.to_global(centre)
			var sound = G.sys("audio")
			if sound:
				sound.sfx("lesson_clap",{"pos":at})
			var combat = G.sys("combat")
			if combat:
				combat.fx.starburst(at,{"radius":0.20,"dur":0.13,"color":Color("ffdf97")})
		elapsed += dt
	release()
