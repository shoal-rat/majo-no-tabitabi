extends "res://systems/story/client/cottage_joinery.gd"
## Individual split stones, clinker and oak litter. Each heap is one
## surface. UV and the colour's fourth channel store the blade hinge.
const Oak := preload("res://systems/story/client/oak_litter.gdshader")
const AUTUMN := [Color("dc5930"), Color("ffe07b"), Color("c3542a"),
	Color("e8812b"), Color("efab35"), Color("ec9b4d"), Color("f5c64c"), Color("b74734")]
const WIDTH := [0.042,0.28,0.21,0.419,0.27,0.395,0.156,0.235,0.009]
const SLAB := [Color("a49388"),Color("b1aca4"),Color("887d79"),Color("9e9699"),Color("a39989")]
var dice := RandomNumberGenerator.new()


func surround(hearth: Node3D, r: float, ground: Callable) -> void:
	dice.seed = 38019
	var at := hearth.global_position
	for i in 16:
		var a := TAU*(i+dice.randf_range(-0.085,0.085))/16.0
		var p := radial(a)*(r+dice.randf_range(-0.033,0.029))
		p.y = float(ground.call(at.x+p.x,at.z+p.z))-at.y
		var h := dice.randf_range(0.176,0.309)
		_stone(p,a,h,SLAB[dice.randi()%5],Vector2(0.308,dice.randf_range(0.18,0.24)))
		if i%2 == 0:
			_stone(p+radial(a)*0.187 + radial(a+PI/2)*0.22,-a*2.7,h*0.41,SLAB[(i+2)%5],Vector2(0.121,0.106))
	for i in 50:
		var v := radial(i*2.441)*dice.randf_range(0.02,r-0.21)
		v.y = float(ground.call(at.x+v.x,at.z+v.z))-at.y+0.034
		var grain := DARK.lerp(IRON,dice.randf()).lerp(SLATE,0.38)
		if i%3 == 0:
			var end := v+radial(i*0.81)*0.144
			end.y = float(ground.call(at.x+end.x,at.z+end.z))-at.y + 0.085
			beam(v,end,0.023,grain)
			bead(end,0.015,0.014,LIGHT)
		else:
			bead(v,0.016+dice.randf()*0.03,0.037,grain)
	for j in 5:
		for i in 32:
			var a := i*TAU/32.0
			var b := (i+1)*TAU/32.0
			var col := Color("534045").lerp(Color("ac774d"),float(j)*j/21.0)
			face(_soil(at,a,j,r,ground),_soil(at,a,j+1,r,ground),_soil(at,b,j+1,r,ground),
					_soil(at,b,j,r,ground),col.lightened(dice.randf()*0.038))
	put(hearth,"Granite")
	Look.grass_hold(hearth,Vector3(r+0.23,0.041,r+0.23))


func _soil(at: Vector3, a: float, j: int, r: float, ground: Callable) -> Vector3:
	var d := r*j/5.0+0.004
	var p := radial(a)*d
	p.y = float(ground.call(at.x+p.x,at.z+p.z))-at.y + 0.032
	return p


func _stone(p: Vector3, a: float, h: float, col: Color, size: Vector2) -> void:
	var profile := PackedVector3Array()
	var cut := dice.randf_range(-0.06,0.067)
	for i in 8:
		var o := radial((i+dice.randf_range(-0.14,0.14))*TAU/8)
		var d := (radial(a+PI/2)*size.x*o.x + radial(a)*size.y*o.z)*dice.randf_range(0.85,1.14)
		profile.append(p+d*0.72-U*0.11)
		profile.append(p+d+U*(h*0.41+0.07*o.z))
		profile.append(p+d*0.84+U*(h*0.812+cut*o.x))
		profile.append(p+d*dice.randf_range(0.45,0.7)+U*(h+cut*o.x))
	for i in 8:
		var x := i*4
		var y := (i+1)%8*4
		for j in 3:
			var tone := col.darkened((2-j)*0.17+dice.randf()*0.05)
			if j == 0 and i in [0,1,7]:
				tone = tone.lerp(MOSS,dice.randf()*0.55)
			face(profile[x+j],profile[y+j],profile[y+j+1],profile[x+j+1],tone)
	for i in [1,3,5]:
		face(profile[3],profile[i*4+3],profile[(i+1)*4+3],profile[(i+2)*4+3],col.lightened(0.103))


func heap(parent: Node3D, k: int, density: float) -> MeshInstance3D:
	dice.seed = 43828 + k*813
	var big := k == 3
	var radius := 0.847 if big else 0.661
	var high := 0.593 if big else 0.442
	var count := int((219 if big else 137)*clampf(density,0.64,1.17))
	for i in count:
		var ratio := pow(dice.randf(),0.53)
		var d := radial(i*2.4)*ratio*radius
		d.y = maxf(0.065, (1.0 - ratio*ratio)*high*dice.randf_range(0.55,1.0))
		var tone: Color = AUTUMN[dice.randi()%8]
		var top := d.y/high
		var col := tone.darkened(0.044+0.34*(1.0-top))
		var tilt := dice.randf_range(-0.47,0.45)
		var yaw := dice.randf_range(0.0,TAU)
		var pose := Basis(U,yaw)*Basis(R,tilt)*Basis(F,dice.randf_range(-0.63,0.57))
		var scale := dice.randf_range(0.162,0.331)*(1.07 if big else 1.0)
		_leaf(d,pose,scale,col)
	var m := ShaderMaterial.new()
	m.shader = Oak
	var pile := put(parent,"RussetOak%d" % k,m)
	pile.extra_cull_margin = 1.4
	if not big:
		Look.grass_hold(pile,Vector3(radius+0.142,0.053,radius+0.142))
	return pile


func cinder(parent: Node3D) -> MeshInstance3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.emission_enabled = true
	glow.emission = Color("ff661a")
	glow.emission_energy_multiplier = 1.4
	bead(Vector3.ZERO,0.063,0.089,CREAM)
	for i in 7:
		var r := 0.024-0.0021*i
		bead(radial(i*2.33)*(0.072+0.022*i)-U*(0.012*i),r,r*1.52,GILT)
	var seed := put(parent,"Cinder",glow)
	seed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seed.hide()
	return seed


func _leaf(p: Vector3, pose: Basis, size: float, col: Color) -> void:
	var first := _p.size()
	var up := pose.y
	var toward := pose.z
	var across := pose.x
	var camber := dice.randf_range(-0.46,0.24)
	var base := col.darkened(0.25)
	for i in WIDTH.size():
		var v := float(i)/(WIDTH.size()-1)
		var x := float(WIDTH[i])
		var spine := p+size*((v-0.5)*toward+up*(v*(1.0-v)*camber))
		var rim := up*(0.217*x+0.092*v*v) + toward*x*0.161
		var tone := base.lerp(col.lightened(0.041),v)
		point(spine+size*(rim-x*across),up+0.31*across,tone,BASE,0.0)
		point(spine,up,col.darkened(0.13),BASE,0.0)
		point(spine+size*(rim+x*across),up-0.31*across,tone.darkened(0.146),BASE,0.0)
		if i == 0:
			continue
		var a := first+(i-1)*3
		_tri.append_array(PackedInt32Array([a,a+1,a+3,a+3,a+1,a+4,a+1,a+2,a+4,a+4,a+2,a+5]))
	for i in 2:
		var v0 := 0.32*i
		var v1 := v0+0.32
		var a := p+size*((v0-0.5)*toward+up*(v0*(1.0-v0)*camber))+up*0.0016
		var b := p+size*((v1-0.5)*toward+up*(v1*(1.0-v1)*camber))+up*0.0016
		face(a-across*0.002,b-across*0.0015,b+across*0.0015,a+across*0.002,col.lightened(0.331))
	var tail := p-toward*size*0.5
	var mid := tail-toward*size*0.198
	face(tail-across*0.004,mid-across*0.002,mid+across*0.002,tail+across*0.004,base)
	for j in range(first,_p.size()):
		_uvs[j] = Vector2(p.x,p.z)
		_colors[j].a = p.y
