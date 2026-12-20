extends "res://systems/story/client/cottage_joinery.gd"
## A roasted chestnut opens along the score. The split kernel rises
## above the two curling halves. One unlit surface for each moving prop.
const Ink := preload("res://systems/story/client/clearing_craft.gdshader")
const Toast := preload("res://systems/story/client/clearing_magic.gd")
const HULL := Color("783425")
const FLESH := Color("ffcb58")
const COAL := Color("332b37")
const FIRE := Color("f3431e")
const ASH := Color("89808a")
var nut: MeshInstance3D
var actor: Actor
var sk: Skeleton3D
var bone := -1
var hand := {}
var t := -1.0


func _open(p: Vector3, yaw: float, size: float) -> void:
	var basis := Basis(U,yaw)
	lathe(p,PackedVector2Array([Vector2(0.001,-0.019),Vector2(0.019,-0.016),
		Vector2(0.024,-0.004),Vector2(0.022,0.008),Vector2(0.012,0.014),Vector2(0.001,0.016)]),
			HULL,14,BASE,basis*Basis.from_scale(Vector3.ONE*size))
	bead(p+U*0.008*size,0.019*size,0.021*size,FLESH)
	for side: int in [-1,1]:
		var d := basis.x*side
		var b := p+d*0.022*size
		var frame := Basis(F,0.51*side)
		lathe(b+U*0.006*size,PackedVector2Array([Vector2(0.002,-0.012),Vector2(0.014,-0.004),
			Vector2(0.009,0.013),Vector2(0.001,0.023)]),HULL.lightened(0.05),10,BASE,
			basis*frame*Basis.from_scale(Vector3(0.41,1.0,1.18)*size))
		beam(b+U*0.016*size-basis.z*0.009*size,b+U*0.016*size+basis.z*0.01*size,0.0031*size,LIGHT)
	bead(p+U*0.024*size,0.008*size,0.006*size,CREAM)


func _put(parent: Node3D, title: String) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = Ink
	var item := put(parent,title,m)
	item.hide()
	return item


func hearth(parent: Node3D, ground: Callable) -> MeshInstance3D:
	var at := parent.global_position
	for i in 37:
		var v := radial(i*2.39)*(0.030+0.013*i)
		v.y = float(ground.call(at.x+v.x,at.z+v.z))-at.y+0.067
		var aim := v+radial(i*0.613)*0.178
		aim.y = float(ground.call(at.x+aim.x,at.z+aim.z))-at.y+0.053
		beam(v,aim,0.041 if i%2 else 0.073,COAL.lerp(ASH,float(i%6)*0.15))
		if i%3 == 0:
			beam(v+U*0.021,aim+U*0.029,0.009,FIRE,LAMP)
	for i in 9:
		var v := radial(i*2.41)*(0.024 +0.033*i)
		v.y = float(ground.call(at.x+v.x,at.z+v.z))-at.y+0.122
		if i in [0,1,3,7]:
			_open(v,0.79*i,1.22)
		else:
			bead(v,0.032,0.026,HULL)
			beam(v+U*0.023-R*0.012,v+U*0.023+R*0.012,0.006,LIGHT)
	return _put(parent,"Coals")


func prepare(parent: Node3D) -> void:
	_open(Vector3.ZERO,0.44,1.0)
	nut = _put(parent,"SplitChestnut")


func reaction(a) -> Dictionary:
	if a is Actor:
		var frame := Toast.shot(a,Vector3(-0.091,1.338,0.147),Vector3(0.253,0.224,1.067),34.0)
		if not frame.is_empty():
			frame.portrait = true
		return frame
	return {}


func serve(who: String, act, a) -> bool:
	if who != "elaina" or act != "hot_nut" or not a is Actor or not a.pose or not a.skeleton or a.reach.R != null:
		return false
	bone = a.skeleton.find_bone("J_Bip_R_Hand")
	if bone < 0:
		return false
	actor = a
	sk = a.skeleton
	var axis := Vector3(0.16,-0.13,-1.0).normalized()
	var back := axis.cross(-U).normalized()
	hand = {"palm":Basis(axis,back.cross(axis),back),"w":0.0,"curl":0.22,
		"target":Vector3.ZERO,"grip":Vector3(-0.069,-0.028,0.0)}
	actor.reach.R = hand
	sk.skeleton_updated.connect(_follow)
	t = 0.0
	tick(0.0)
	return true


func tick(dt: float) -> void:
	if t < 0.0:
		return
	if not is_instance_valid(actor) or not is_instance_valid(sk) or not is_same(actor.reach.R,hand):
		clear()
		return
	t += dt
	var rise := smoothstep(0.0,0.308,t)
	var recoil := smoothstep(0.361,0.474,t)*(1.0-smoothstep(0.50,0.76,t))
	var settle := smoothstep(1.09,1.58,t)
	var at := Vector3(-0.23,0.894,0.272).lerp(Vector3(-0.186,1.26,0.281),rise)
	at += Vector3(-0.064,0.112,0.04)*recoil + Vector3(-0.053,-0.27,-0.03)*settle
	hand.w = smoothstep(0.0,0.216,t)*(1.0-smoothstep(1.248,1.574,t))
	hand.target = sk.to_global(at)
	hand.curl = 0.17-0.166*recoil+0.32*settle
	nut.visible = t > 0.135 and t < 1.48
	if actor.pose and t < 1.22:
		actor.pose.attend(hand.target,true,true)
	if t >= 1.58:
		clear()


func _follow() -> void:
	if not nut.visible:
		return
	var palm := sk.global_transform * sk.get_bone_global_pose(bone)
	var jump := clampf((t-0.463)/0.31,0.0,1.0)
	var up := 4.0*jump*(1.0-jump)
	nut.global_position = palm*(hand.grip as Vector3) + U*(0.012+up*0.111)
	nut.global_basis = sk.global_basis.orthonormalized()*Basis(R,-0.21+5.88*jump)


func clear() -> void:
	if is_instance_valid(nut):
		nut.hide()
	if is_instance_valid(sk) and sk.skeleton_updated.is_connected(_follow):
		sk.skeleton_updated.disconnect(_follow)
	if is_instance_valid(actor) and is_same(actor.reach.R,hand):
		actor.reach.R = null
		if actor.pose and actor.pose.eyes_only:
			actor.pose.end_line()
	actor = null
	sk = null
	t = -1.0
