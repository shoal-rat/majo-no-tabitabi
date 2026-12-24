extends Node3D
## Six small, physical answers. Opt in only at a visible prop, so a
## correct pour does not wet the instructor or set the glade alight.
const Crockery := preload("res://systems/story/client/porch_craft.gd")
const Crystal := preload("res://systems/story/client/winter_craft.gd")
const Kitchen := preload("res://systems/story/client/hearth_craft.gd")
const Roof := preload("res://systems/story/client/eave_lesson.gd")
const Vapor := preload("res://systems/story/client/hearth_vapor.gdshader")
const Book := preload("res://systems/spells/book.gd")
const U := Vector3.UP
const AFTER := "c_e1_winterRime"    # the step after the eave: what was cleared stays cleared
const ICICLE_LEN := 1.07
const SPAN := 0.219
const MARKS := ["","c_e1_markBowl","c_e1_markCup","c_e1_markEmber","c_e1_markSmoke","c_e1_markIcicle","c_e1_markSeat"]
const MOVES := ["","fire","ice","water","wind","fire","wind"]
const SHOTS := [
	[],
	[Vector3(1.12,0.61,1.21),Vector3(0,0.09,0),37.0],
	[Vector3(0.315,0.384,0.419),Vector3(0,0.021,0),35.0],
	[Vector3(0.558,0.644,0.461),Vector3(0,0.014,0),34.0],
	[Vector3(1.82,0.54,1.433),Vector3(0,0.155,-0.12),43.0],
	[Vector3(1.76,-1.24,3.37),Vector3(0,-0.76,0.146),44.0],
	[Vector3(0.922,0.635,1.246),Vector3(0,-0.036,0.1),36.0]
]

var B
var S
var study := 0
var age := 0.0
var steam: MeshInstance3D
var smoke: MeshInstance3D
var breath: MeshInstance3D
var stool: StaticBody3D
var spark: MeshInstance3D
var splinter: MeshInstance3D
var icicle: MeshInstance3D
var seat_snow: MeshInstance3D
var _head := Vector3.ZERO
var _mark := Vector3.ZERO
var _seat := Vector3.ZERO
var _teacher := Vector3.ZERO
var _lintel := Vector3.ZERO
var _breath := -1.0
var _answered := -1.0
var _ribbon
var _start := Vector3.ZERO
var _stream := -1.0
var _id := ""
var _valid := false
var _fallen := false
var _snow_off := false
var _seated := false
var dozing := false
var _wire := Color.WHITE


func _init(stage) -> void:
	B = stage
	S = stage.S
	name = "Porch"
	hide()


func _vapor(at: Vector3,title: String, kind: int) -> MeshInstance3D:
	var mist := Kitchen.new()
	mist.curls()
	var mat := ShaderMaterial.new()
	mat.shader = Vapor
	mat.set_shader_parameter("plume",kind)
	var n := mist.put(self,title,mat)
	n.position = at
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 3.6
	return n


func build() -> void:
	S.dialogue.hook("winter_seat",_take_seat)
	S.dialogue.hook("winter_drowse",_drowse)
	_teacher = B.place("c_e1_porch")
	var yard := Crystal.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1201
	for i in 10:
		var a := rng.randf()*TAU
		var r := 1.6+rng.randf()*4.0
		var snow := _teacher+Vector3(cos(a),0,sin(a))*r
		snow.y = B.props._terrain(snow.x,snow.z)
		var s := 0.5+rng.randf()*0.9
		if snow.distance_squared_to(B.place("c_e1_markEmber")) > 2.0:
			yard.drift(snow,Vector2(s,s*0.74),rng.randf_range(0.023,0.057),a)
	yard.drift(_teacher + Vector3(0,0.944,-0.204),Vector2(0.793,0.049),0.029,1.2,true)
	yard.put(self,"FirstSnow")
	var cup: Vector3 = B.place(MARKS[2])
	var low := cup - U*0.55
	var table := Crockery.new()
	table.stool()
	table.put(self,"TeaStool").position = low
	stool = Crockery.timber(self,"PorchJoinery")
	Crockery.shape(stool,low+U*0.236,Vector3(0.31,0.48,0.31))
	steam = _vapor(cup,"TeaSteam",0)
	steam.scale = Vector3.ONE*0.743
	breath = _vapor(_teacher+U,"WinterBreath",2)
	smoke = _vapor(B.place(MARKS[1]) + U*0.224, "Smoke", 1)
	var chip := Crockery.new()
	chip.chip()
	splinter = chip.put(self,"Melting")
	var at: Vector3 = B.place(MARKS[3]) - U*0.089
	var plank := Crockery.new()
	plank.burn_mark()
	plank.put(self,"ScorchedOak").position = at
	var ember := Crockery.new()
	ember.spark()
	spark = ember.put(self,"Coal")
	spark.position = at
	_lintel = B.place(MARKS[5])
	var shaft := Crystal.new()
	shaft.frost(Vector3.ZERO,0.103,ICICLE_LEN,2117)
	icicle = shaft.put(self,"TheLongIcicle")
	var door := Crockery.new()
	door.lintel()
	door.put(self,"DoorCap").position = _lintel
	Crockery.shape(stool,_lintel+Vector3(0,0.088,-0.19),Vector3(3.21,0.111,0.674),Vector3(0.14,0,0))
	var frost := Crystal.new()
	for i in 13:
		var x := (i-6)*0.237
		if i == 6:
			continue
		var h := rng.randf_range(0.139,0.419)
		frost.frost(Vector3(x,0,0.074),h*0.104,h,2603+i)
	frost.drift(Vector3(0,0.168,-0.141),Vector2(1.59,0.34),0.103,2.8,true)
	frost.put(self,"FrostLine").position = _lintel
	var bank := Crystal.new()
	bank.drift(Vector3.ZERO,Vector2(0.54,0.412),0.162,2.39)
	bank.put(self,"Catch").position = Vector3(_lintel.x,_teacher.y,_lintel.z+0.29)
	var seat := Crystal.new()
	seat.drift(Vector3.ZERO,Vector2(0.312,0.219),0.116,1.75,true)
	seat_snow = seat.put(self,"SpareSeat")
	_seat = B.place(MARKS[6]) - U*0.081


func clear() -> void:
	_end()
	_seated = false
	dozing = false
	_breath = -1.0
	_answered = -1.0
	_valid = false
	_fallen = false
	_snow_off = false


func stage(id: String, on: bool) -> void:
	clear()
	visible = on
	stool.collision_layer = 1 if on else 0
	study = int(id.trim_prefix("c_e1_theory")) if id.begins_with("c_e1_theory") else 0
	if not on:
		return
	_mark = B.place(MARKS[study]) if study else Vector3.ZERO
	var cleared: bool = id == Roof.STEP or id == AFTER
	_snow_off = cleared
	_fallen = _snow_off or study == 6
	seat_snow.visible = not _snow_off
	seat_snow.position = _seat
	seat_snow.rotation = Vector3.ZERO
	seat_snow.scale = Vector3.ONE
	spark.visible = study == 3
	smoke.visible = study == 4
	smoke.material_override.set_shader_parameter("lift",0.0)
	breath.hide()
	steam.visible = not cleared and study <= 2
	steam.material_override.set_shader_parameter("strength",1.0)
	splinter.hide()
	icicle.position = _lintel
	icicle.rotation = Vector3.ZERO
	if _fallen:
		_ice_pose(1.32)


func _take_seat(_arg, ctx) -> void:
	var p = B.P()
	if study != 6 or not visible or not p or ctx.aborted or ctx.skipped:
		return
	_seated = p.stage_seat(_teacher + Vector3(0.493,0.064,0.029),-0.177)
	if _seated:
		ctx.opts.quiet_hands = true
		ctx.framed = ""
		# Stay level with the listeners as they settle, and let the
		# silence play without a cut every time a reply changes hands.
		var cam = G.sys("camera")
		var aim := _teacher+Vector3(0.271,1.017,0.129)
		var eye := _teacher+Vector3(0.748,1.017,1.977)
		if cam and cam.cam and not cam.dialogue_blocked(aim,eye) \
				and not cam.dialogue_blocked(aim+Vector3.RIGHT*0.25,eye) \
				and not cam.dialogue_blocked(aim-Vector3.RIGHT*0.25,eye):
			ctx.opts.cam = false
			cam.conversation({"eye":eye,"aim":aim,"fov":38.0})


func _drowse(_arg, ctx) -> void:
	if _seated and not ctx.aborted and not ctx.skipped:
		dozing = true


func exhale() -> Dictionary:
	var cast = G.sys("cast")
	var actor = cast.actor("fran") if cast else null
	var head = actor.bone_pos("head") if actor else null
	if not head is Vector3:
		return {}
	var toward: Vector3 = actor.get_parent().global_basis.z.normalized()
	_head = head - U*0.031 + toward*0.116
	breath.rotation.y = atan2(toward.x,toward.z)
	breath.position = _head
	_breath = 0.0
	breath.show()
	var look_at_point := _head + toward*0.165
	var eye := look_at_point + toward*1.14 + toward.cross(U)*0.886 + U*0.197
	return {"eye":eye,"aim":look_at_point,"fov":31.0,"object_only":true}


func _end() -> void:
	if _ribbon:
		_ribbon.stop()
		_ribbon = null
	_stream = -1.0


func direct(c: Dictionary) -> Dictionary:
	if not study or not visible or c.form != "small" or c.id not in Book.ELEMENT_ORDER:
		return {}
	var kit = S.layer.kit
	if not kit or not kit.aimed_at_prop(c.origin,c.dir,c.get("reticle",false)):
		return {}
	var p = B.P()
	if not p or not p.ray(c.origin,_mark,true).is_empty():
		return {}
	_end()
	_start = c.origin
	_stream = 0.0
	_id = c.id
	_valid = _id == MOVES[study]
	_wire = Book.color(_id)
	var fx = G.sys("fx")
	if fx:
		_ribbon = fx.trail({"pos":_start,"color":_wire,"width":0.042 if _valid else 0.026,"life":0.159,"intensity":1.02})
	var voice := "cast_" + _id
	c.S.sfx(voice, c.origin, 0.55, 1.08)
	if not _valid:
		return {"prop_miss":true}
	var shot: Array = SHOTS[study]
	var view := {"eye":_mark + shot[0],"aim":_mark + shot[1],"fov":shot[2],"object_only":true}
	if study == 5:
		view.pan = Vector3(_mark.x+0.429,_teacher.y+0.234,_mark.z+0.342)
		view.pan_time = SPAN + 0.84
	return {"prop_shot":view}


func _flight(dt: float) -> void:
	var last := _stream
	_stream = minf(1.0,_stream + dt / SPAN)
	if _ribbon:
		var n := maxi(1,ceili((_stream-last)*24.0))
		for i in n:
			var u := lerpf(last,_stream,(i+1.0)/n)
			_ribbon.push(_start.lerp(_mark,u) + U*(u*(1.0-u)*0.49))
	if _stream >= 1.0:
		_end()
		var sp = G.sys("spells")
		if sp:
			sp.flash(_mark,_wire,1.62,0.153,0.64)
		if _valid:
			_impact()


## A physical hit from another supported move has no incoming ribbon.
## Never run an answer twice if the kit and the local shot agree.
func accepted() -> void:
	if _answered < 0 and not (_stream >= 0.0 and _valid):
		_impact()


func _impact() -> void:
	if _answered >= 0 or not study:
		return
	_answered = 0.0
	var sp = G.sys("spells")
	match study:
		1:
			B.year._bowl_lit = 1.0
			sp.burst("embers",_mark,{"scale":0.31,"grounded":false})
			sp.sfx("ignite",_mark,0.45,1.14)
		2:
			splinter.position = _mark + U*0.088
			splinter.show()
			sp.sfx("splash",_mark,0.3,1.59)
		3:
			spark.hide()
			sp.burst("steam",_mark+U*0.025,{"scale":0.166,"grounded":false})
			sp.sfx("steam",_mark,0.34,1.46)
		4:
			sp.sfx("hit_wind",_mark,0.28,1.19)
		5:
			sp.burst("embers",_mark,{"scale":0.13,"grounded":false})
			sp.sfx("hit_ice",_mark,0.27,1.36)
		6:
			Roof.powder(_mark,0.26)
			sp.sfx("hit_wind",_mark,0.23,1.36)


func _ice_pose(t: float) -> void:
	# The point bites into soft snow first. Pivot about that spot,
	# rolling the heavy root away from the door and onto its side.
	const CONTACT := 0.7155
	var fall := minf(t,CONTACT)
	var tip := 0.33*smoothstep(0.03,CONTACT,fall)
	icicle.position = _lintel + Vector3(0.178*fall,-4.905*fall*fall,0.21*fall)
	var turn := smoothstep(0.0,1.0,(t-CONTACT)/0.564)
	var roll := -1.456*turn
	icicle.basis = Basis(Vector3(0.0,0.0,1.0),roll)*Basis(Vector3.RIGHT,-tip)
	if t >= CONTACT:
		var foot := Vector3(icicle.position.x,_teacher.y+0.067,icicle.position.z+ICICLE_LEN*sin(tip))
		icicle.position = foot + icicle.basis.y*ICICLE_LEN
		if not _fallen:
			_fallen = true
			Roof.powder(foot,0.43,true)



func _answer_tick(t: float) -> void:
	match study:
		2:
			steam.material_override.set_shader_parameter("strength",1.0 - smoothstep(0.0,0.53,t))
			steam.visible = t < 0.54
			splinter.position = _mark + Vector3(0.009*sin(t*7.0),maxf(-0.002,0.086 - t*t*4.905),0)
			splinter.rotation.y = t*2.7
			splinter.scale = Vector3.ONE*maxf(0.005,1.0-smoothstep(0.123,1.15,t))
			splinter.visible = t < 1.15
		4:
			smoke.material_override.set_shader_parameter("lift",minf(1.0,t*1.44))
		5:
			if t < 1.57 or not _fallen:
				_ice_pose(maxf(0.0,t-0.123))
		6:
			if not _snow_off:
				var fall := maxf(0.0,t-0.139)
				seat_snow.position = _seat + Vector3(1.7*t,0.39*t-4.905*fall*fall,0.68*t)
				seat_snow.rotation.z = -3.2*fall
				seat_snow.scale = Vector3.ONE*(1.0-0.46*smoothstep(0.15,0.5,t))
				if seat_snow.position.y < _teacher.y+0.094:
					_snow_off = true
					seat_snow.hide()
					Roof.powder(seat_snow.global_position,0.39,true)


func tick(dt: float) -> void:
	if not visible:
		return
	age += dt
	if _stream >= 0.0:
		_flight(dt)
	if _answered >= 0.0 and _answered <= 1.42:
		_answered += dt
		_answer_tick(_answered)
	for m: MeshInstance3D in [steam,smoke,breath]:
		if m.visible:
			m.material_override.set_shader_parameter("elapsed",age)
	if _breath >= 0.0:
		_breath += dt
		var b := _breath
		var k := smoothstep(0.0,0.24,b)*(1.0 - smoothstep(0.505,1.45,b))
		breath.material_override.set_shader_parameter("strength",k)
		breath.material_override.set_shader_parameter("length_scale",0.17+smoothstep(0.06,1.37,b))
		breath.position = _head + (breath.basis.z*0.462 + U*0.172)*smoothstep(0.465,1.52,b)
		if b >= 1.46:
			_breath = -1.0
			breath.hide()
	if spark.visible:
		spark.scale.y = 1.0+0.084*sin(9.74*age)
