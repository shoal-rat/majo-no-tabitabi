extends RefCounted
## Physical marks for the palm and three-quarter views at the clearing.
## A close-up is optional. The ordinary lens handles obstructed locations.
const Lens := preload("res://systems/camera/conversation.gd")
const U := Vector3.UP
const F := Vector3.BACK
var offer: Dictionary
var recipient: Actor
var _axes := Basis.IDENTITY
var _centre := Vector3.ZERO


static func shot(actor, focus: Vector3, offset: Vector3, fov: float, toward := Vector3.INF) -> Dictionary:
	var cam = G.sys("camera")
	if not cam or not cam.cam or not actor is Actor or not actor.skeleton:
		return {}
	var sk: Skeleton3D = actor.skeleton
	var centre := sk.to_global(focus)
	var axes := sk.global_basis
	if toward.is_finite() and (toward-centre).slide(U).length_squared() > 0.1:
		axes = Basis(U,atan2(toward.x-centre.x,toward.z-centre.z))
	var view: Vector2 = cam.cam.get_viewport().get_visible_rect().size
	var widen := Lens.width_factor(view.aspect())
	for side: int in [1,-1]:
		var aim := centre
		var eye := aim + axes * (offset * Vector3(side,1,1)) * widen
		if not cam.dialogue_blocked(aim,eye) and not cam.dialogue_blocked(aim+U*0.18,eye):
			return {"aim":aim,"eye":eye,"fov":fov,"pair":true}
	return {}


static func pupil(player, close := false) -> Dictionary:
	if not player or not player.actor or player.actor.current != "sit_ground":
		return {}
	if close:
		return shot(player.actor, Vector3(-0.087,0.458,0.076),Vector3(-1.04,0.52,1.08),33.0)
	return shot(player.actor, Vector3(0,0.321,0.184),Vector3(-1.48,0.62,1.26),36.0)


static func frame(pick: Dictionary, keep := false) -> Dictionary:
	if pick.is_empty():
		return {"keep_cam":keep}
	G.sys("camera").conversation(pick)
	return {"cam":false,"keep_cam":keep}


func start(player) -> void:
	var seated: bool = player.actor and player.actor.current == "sit_ground"
	_axes = player.actor.skeleton.global_basis.orthonormalized() if seated else Basis(Vector3.UP,player.yaw)
	_centre = player.pos + U*(0.62 if seated else 1.34)


func flutter(to: Vector3, t: float, fly: Node3D) -> void:
	var a := t*2.52
	# Bank above her face on one pass and dip beneath on the other.
	var cross := sin(a)+0.50
	var arc := 0.081*sin(1.7*a)+0.064*cos(a)-0.053+0.108*exp(-6.0*cross*cross)*maxf(0.0,cos(a))
	var target := _centre + _axes*Vector3(0.39*sin(a)-0.02,maxf(-0.028,arc),0.325+0.10*cos(a))
	var u := smoothstep(0.0,0.85,t)
	fly.global_position = to.lerp(target,u) + U*(sin(PI*u)*0.25)
	fly.global_basis = _axes * Basis(U,1.2*cos(a)) * Basis(F,-0.26*sin(a))
	fold(fly,0.44+0.62*sin(t*21.0)+0.105*sin(t*31.0))


static func fold(fly: Node3D, angle: float) -> void:
	fly.get_child(0).basis = Basis(F,angle)
	fly.get_child(1).basis = Basis(F,-angle)*Basis.from_scale(Vector3(-1,1,1))


func catch_in_hand(stage, fly: Node3D, p, ok: Callable) -> void:
	var a = p.actor
	if not a is Actor or not a.pose or not a.skeleton or a.reach.R != null:
		return
	recipient = a
	var axis := Vector3(0.094,-0.16,-1.0).normalized()
	var back := axis.cross(-U).normalized()
	var palm := Basis(axis,back.cross(axis),back)
	offer = {"palm":palm,"grip":Vector3(-0.064,-0.018,0),"curl":0.0,"target":Vector3.ZERO,"w":0.0}
	recipient.reach.R = offer
	var from := fly.global_position
	var elapsed := 0.0
	var chimed := false
	while ok.call() and is_instance_valid(recipient) and recipient == p.actor and elapsed < 0.86:
		var sk: Skeleton3D = recipient.skeleton
		var reach := smoothstep(0.0,0.32,elapsed)
		var lower := smoothstep(0.51,0.84,elapsed)
		var move := 0.035*lower
		var h := 0.525 if recipient.current == "sit_ground" else 1.22
		var at := sk.to_global(Vector3(-0.202,h-move,0.264))
		offer.w = reach*(1.0-smoothstep(0.64,0.86,elapsed))
		offer.target = at
		var progress := smoothstep(0.0,0.37,elapsed)
		fly.global_position = from.lerp(at+U*0.013,progress)+U*(0.107*sin(progress*PI))
		fold(fly,lerpf(0.52+sin(elapsed*23)*0.55,0.96,progress))
		fly.scale = Vector3.ONE*maxf(0.012,1.0-smoothstep(0.48,0.68,elapsed))
		if not chimed and elapsed >= 0.374:
			chimed = true
			stage.sfx("crystal_pair")
		if elapsed >= 0.68:
			fly.visible = false
		elif recipient.pose:
			recipient.pose.attend(fly.global_position,false,true)
		var dt: float = await stage.stepped
		if dt < 0.0:
			break
		elapsed += dt
	stop()


func stop() -> void:
	if is_instance_valid(recipient) and is_same(recipient.reach.R,offer):
		recipient.reach.R = null
		if recipient.pose and recipient.pose.eyes_only:
			recipient.pose.end_line()
	recipient = null
	offer = {}


## Two scooping tosses. A palm follows the inside of its own arc and
## meets the flame at each turnaround. The high last throw misses it.
var juggler: Actor
var juggle := {}
const SIDES := ["R","L"]


func toss(a: Actor, side: String, phase: float, lift: float, recoil: float, blend: float) -> Vector3:
	var across := -1.0 if side == "R" else 1.0
	var axis := Vector3(0.13,across*(0.12+0.14*lift),across).normalized()
	var back := axis.cross(-U).normalized()
	var at := Vector3(across*(0.273+0.052*sin(phase)),0.967+0.074*lift-0.032*cos(phase),0.314+0.021*sin(phase))
	var sk: Skeleton3D = a.skeleton
	if not juggle.has(side) and a.reach[side] == null:
		juggler = a
		juggle[side] = {"grip":Vector3(across*0.066,-0.019,0),"curl":0.0}
		a.reach[side] = juggle[side]
	if juggle.has(side) and juggler == a:
		var action: Dictionary = juggle[side]
		var flick := Vector3(across*0.075,0.12,-0.086)*recoil
		action.palm = Basis(axis,back.cross(axis),back)
		action.target = sk.to_global(at+flick)
		action.w = blend
	return at


func end_toss() -> void:
	if is_instance_valid(juggler):
		for side in juggle:
			if is_same(juggler.reach[side],juggle[side]):
				juggler.reach[side] = null
	juggler = null
	juggle.clear()
