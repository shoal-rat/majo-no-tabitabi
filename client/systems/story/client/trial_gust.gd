extends "res://systems/fx/spell_lines.gd"
## A gilded seed carried down in three ribbons of wind. The fork at
## the tip, flight feathers and orbits share one surface and one clock.
const INK := preload("res://systems/fx/spellwork.gdshader")
const RADIUS := 1.72
const SPAN := 1.42
const ROSE := Color("fb6047")
const PALE := Color("ffe695")


func plume() -> ArrayMesh:
	_gem(Y*0.49,-Y*0.53,0.091,0.90)
	for i in 3:
		var a := i * TAU / 3.0
		var d := _rad(a)
		var aside := _rad(a+PI/2)
		var b := PackedVector3Array()
		for j in 17:
			var u := float(j)/16
			var turn := a+1.94*u
			var r := 0.045 + 0.193*sin(PI*u)+0.063*u
			b.append(_rad(turn)*r + Y*(-0.39+u*0.94))
		_stroke(b,0.038,0.12,aside)
		_stroke([d*0.08-Y*0.23,d*0.26+Y*0.13,d*0.42+Y*0.26,d*0.48+Y*0.55],0.033,0.7,aside)
		for j in 4:
			var t := 0.16 + j*0.07
			var p := d*t + Y*(t*1.63-0.31)
			_gem(p,p+d*(0.154+j*0.008)+Y*0.26,0.035,0.23*j)
		_arc(0.39,0.16,a,1.51,0.018,0.67,0.32,-0.16,0.064)
		_arc(0.52,0.48,a+0.07,1.93,0.010,0.41,0.14,-0.15,0.08,0.74)
		_gem(d*0.36+Y*0.64,d*0.38+Y*0.75,0.032,1.0)
		_stroke([d*0.37+Y*0.58,aside*0.20+d*0.29+Y*0.86,aside*0.32+Y*1.23],0.015,0.83,aside,0.75)
	_arc(0.14,-0.09,0,TAU,0.018,0.41)
	return _finish()


func make(parent: Node3D) -> MeshInstance3D:
	var vane := MeshInstance3D.new()
	vane.name = "DescendingQuill"
	vane.mesh = plume()
	var mat := ShaderMaterial.new()
	mat.shader = INK
	vane.layers = 1 << 19
	vane.material_override = mat
	vane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(vane)
	MvDrawParam.put(vane,"ink",ROSE.srgb_to_linear())
	MvDrawParam.put(vane,"foil",PALE.srgb_to_linear())
	return vane


## The plume accelerates visibly and points straight at the origin of
## the mark. On a raised ward the contact is at its upper surface.
static func draw(vane: MeshInstance3D, t: float, guard: bool) -> void:
	var swell := smoothstep(0.0,0.21,t)
	var scale := (0.32+0.68*swell)*(1.0-0.29*smoothstep(0.69,1.0,t))
	var lift := 4.18*(1.0-t*t)
	if guard:
		lift += 1.81*smoothstep(0.69,1.0,t)
	vane.position.y = 0.53*scale*(1.0+0.48*t) + lift
	vane.rotation.y = TAU*t*(0.66+t*0.68)
	vane.scale = Vector3(scale,scale*(1.0+0.48*t),scale)
	MvDrawParam.put(vane,"beat",Vector4(t,swell,0.0,1.0))


## Match the defensive sound, cue and controller response of live
## combat. Do not send a foe event for a story tutor.
static func impact(where: Vector3, outcome: String, player) -> void:
	var combat = G.sys("combat")
	if not combat:
		return
	var effects: CombatFx = combat.fx
	var guard := outcome == "block" or outcome == "parry"
	var centre: Vector3 = player.pos + Vector3.UP*1.83 if guard else where + Vector3.UP*0.16
	if guard:
		var col := PALE if outcome == "parry" else Color("81c6fa")
		effects.accents.shield(centre,Vector3.UP,col)
		effects.accents.hit(centre,Vector3.UP,1.22,col,0.44)
		effects.starburst(centre,{"color":col,"radius":0.95,"dur":0.17})
		combat.feedback.defense(outcome)
	elif outcome == "dodge":
		effects.accents.hit(centre,player.dodge_dir,1.02,Color("65d9ff"),0.35)
		combat.feedback.defense("dodge")
	else:
		effects.accents.hit(centre,Vector3.UP,0.92,ROSE,0.32)
	effects.accents.wave(combat,where,RADIUS,PALE if guard else ROSE,false)
	var fx = G.sys("fx")
	if fx:
		fx.burst("leaves",centre,{"dir":Vector3.UP,"scale":0.52 if guard else 0.79})
	combat.sfx("hit_wind",{"pos":where,"pitch":1.18 if guard else 0.94,"vol":0.46 if guard else 0.79})
