extends "res://systems/fx/spell_lines.gd"
## The star in the wand, the cracked plates under it and the same
## four points in the aftershock. Distances below are in metres.
const INK := preload("res://systems/fx/spellwork.gdshader")
const CINDER := preload("res://systems/story/client/trial_cinder.gdshader")
const COPPER := Color("fb5424")
const HONEY := Color("ffc139")
const CREAM := Color("fff3b3")
const REEF := Color("2abbd8")
const FROST := Color("ddfff9")
const ALONG := Vector3(62, 114, -56)
const DEBRIS := 32

var seed: MeshInstance3D
var gears: MeshInstance3D
var orbit: MeshInstance3D
var rock: MeshInstance3D
var mantle: MeshInstance3D
var tail: MeshInstance3D
var warning: MeshInstance3D
var glare: MeshInstance3D
var lip: MeshInstance3D
var spray: MeshInstance3D
var rings: MeshInstance3D
var shards: MultiMeshInstance3D


func _batch() -> ArrayMesh:
	var mesh := _finish()
	points = PackedVector3Array()
	tints = PackedColorArray()
	uv = PackedVector2Array()
	index = PackedInt32Array()
	return mesh


func _mount(parent: Node3D, node: GeometryInstance3D, label: String, shader: Shader) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	node.name = label
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = 1 << 19
	parent.add_child(node)


func _ink(parent: Node3D, label: String, dark: Color, light: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _batch()
	_mount(parent, node, label, INK)
	MvDrawParam.put(node, "ink", dark.srgb_to_linear())
	MvDrawParam.put(node, "foil", light.srgb_to_linear())
	return node


func _pulse(node: MeshInstance3D, t: float, opacity: float, held := true) -> void:
	node.visible = opacity > 0.005
	if node.visible:
		MvDrawParam.put(node, "beat", Vector4(t, opacity, 0.0, float(held)))


func _compass() -> void:
	_arc(0.171, 0.0, 0.0, TAU, 0.0048, 0.42)
	for i in 4:
		var a := i*0.5*PI
		_arc(0.215, 0.0, a-0.65, 1.34, 0.0092, 0.11, 0.0, -0.02)
		_gem(_rad(a)*0.13, _rad(a)*0.245, 0.018, 0.66)
		_gem(_rad(a+0.78)*0.162, _rad(a+0.78)*0.196, 0.009, 0.04)
		for j in 5:
			var d := _rad(a+PI*(j+1)/12.0)
			_gem(d*0.137, d*0.158, 0.003, 0.0)


func _stardust() -> void:
	for i in 3:
		var a := i*TAU/3.0
		_arc(0.49, 0.025, a, 3.19, 0.005, 0.14, 0.023, -0.34, 0.087, 0.92)
	for i in 18:
		var a := i*2.39996
		var p := _rad(a)*(0.28+0.24*cos(1.34*i)) + Y*(0.08+0.12*sin(a*2.2))
		var d := _rad(a+0.2*i)
		var r := 0.018 + 0.018*(0.5+0.5*cos(0.97*i))
		_gem(p - Y*r, p + Y*r*1.6, r*0.19, 0.2)
		_gem(p - d*r, p + d*r, r*0.19, 0.95)


# Plate borders meet on a closed sphere. Each face has a separate
# raised, dark crust. The skinny slopes between them show the magma.
func _plate(a: Vector3, b: Vector3, c: Vector3, n: int) -> void:
	var centre := (a+b+c)/3.0
	var light := clampf(0.44 + 0.34*centre.y + 0.29*sin(7.7*n), 0.0, 1.0)
	var tone := Color(0.0, light, 0.5+0.5*cos(n*4.33))
	var inset := 0.069 + 0.065*(1.0+sin(n*3.1+0.41))
	var peak := 1.08+0.05*cos(n*1.56)
	var j := points.size()
	for p: Vector3 in [a,b,c]:
		points.push_back(p)
		tints.push_back(Color(0.98, light, tone.b))
		points.push_back(p.lerp(centre, inset)*peak)
		tints.push_back(tone)
	for i in 3:
		var k := j+2*i
		var m := j+2*((i+1)%3)
		index.append_array(PackedInt32Array([k,k+1,m, k+1,m+1,m]))
	index.append_array(PackedInt32Array([j+1,j+3,j+5]))


func _stone(sides: int, rows: int) -> ArrayMesh:
	var prev := PackedVector3Array()
	for band in rows+1:
		var line := PackedVector3Array()
		for i in sides:
			var theta := TAU*(i+0.47*(band%2))/sides
			var lat := PI*(float(band)/rows - 0.5)
			var p := Y*signf(lat)
			if band > 0 and band < rows:
				lat += 0.102*sin(theta*3.0+band)
				p = (_rad(theta)*cos(lat) + Y*sin(lat))*(1.0+0.074*cos(theta*5.0+band*6.4))
			line.push_back(p)
		if band > 0:
			for i in sides:
				var j := (i+1)%sides
				var k := (band*sides+i)*2
				var shift := 1 - band%2
				if band > 1:
					_plate(prev[i], prev[j], line[(i+shift)%sides], k)
				if band < rows:
					_plate(line[i], line[j], prev[(j-shift)%sides], k+1)
		prev = line
	return _batch()


## Curved, splitting windward sheets. Unit dimensions let the fire
## shader wrinkle the tip without moving the entire rock sideways.
func _brush() -> void:
	for i in 11:
		var seed_value := 0.5+0.5*cos(5.71*i)
		var a := i*2.39996
		for j in 23:
			var t := j/22.0
			var d := _rad(a + t*0.94 + 0.19*sin(t*9.0+i))
			var r := 0.102 + 0.088*sin(PI*sqrt(t)) - t*t*0.075
			var h := t*(0.62+0.50*seed_value)-0.073
			var w := maxf(0.0003, (0.157 - t*0.119)*pow(sin(PI*0.999*t+0.001),0.38))
			var root := points.size()
			for col in 5:
				var s := (col-2)*0.5
				points.push_back(d*(r-w*0.41*s*s) + d.cross(Y)*s*w + Y*h)
				uv.push_back(Vector2(t,s))
				tints.push_back(Color(0.0,0.25,seed_value,0.96))
				if j and col:
					var k := root+col
					index.append_array(PackedInt32Array([k-6,k-5,k, k-6,k,k-1]))


func _streaks() -> void:
	for i in 7:
		var path := PackedVector3Array()
		var a := i*2.39996
		var l := 34.0 + 29.0*(0.5+0.5*sin(7.3*i))
		for j in 19:
			var t := j/18.0
			var d := _rad(a + 1.32*t + 0.17*sin(10.0*t+i))
			path.append(d*(6.1+4.0*sin(PI*t)-t*3.0) + Y*(l*t-2.7))
		_stroke(path, 0.43+0.31*cos(3.14*i), i%2, _rad(a),0.94)
	for i in 40:
		var a := i*2.39996
		var p := _rad(a)*(9.8+3.4*cos(6.6*i)) + Y*(4.0+1.51*i)
		var length := 1.4+3.2*(1.0+sin(7.5*i))
		_gem(p,p+Y*length+_rad(a+0.87)*1.1,0.34+0.22*sin(i*8.74),i%2,0.95)
	for i in 3:
		_arc(6.9+i*0.57,-1.8+i*1.7,i*TAU/3.0,5.0,0.43,0.08,2.1,1.3,1.44)


func _impact() -> void:
	_star(16, 23.0, 1.68)
	for i in 17:
		var a := i*2.39996
		var r := 13.0+8.7*(1.0+sin(6.8*i))
		_gem(_rad(a)*1.4-Y*2.0, _rad(a)*r+Y*(32.0-r*0.72), 0.68+0.31*sin(i*8.66), i%2)
	for i in 5:
		_arc(5.4+i,1.3,TAU*i/5.0,3.8,1.37,0.18,7.8,7.5,2.7)


func _ripple() -> void:
	for i in 8:
		var a := TAU*i/8.0
		_arc(1.0,0.02,a-0.08,0.98,0.007,0.94,0.0,0.019,0.0,0.88)
		_arc(0.91,0.0,a,0.53,0.013,0.43,0.0,0.015,0.0,0.73)
		_arc(0.76,0.0,a+0.56,0.61,0.005,0.75,0.0,-0.012,0.0,0.78)
		_arc(0.51,0.01,a-0.16,0.73,0.004,0.25,0.0,0.018,0.0,0.62)


func build(focus: Node3D, fall: Node3D, target: Node3D, wave: Node3D) -> void:
	_star(8, 0.14, 0.021)
	_gem(-Y*0.083, Y*0.097, 0.046, 0.78)
	seed = _ink(focus, "Lodestar", HONEY, CREAM)
	_compass()
	gears = _ink(focus, "Astrolabe", COPPER, HONEY)
	_stardust()
	orbit = _ink(focus, "Orbit", HONEY, CREAM)
	rock = MeshInstance3D.new()
	rock.mesh = _stone(11,7)
	_mount(fall, rock, "Cinder", CINDER)
	_brush()
	mantle = _ink(fall, "Mantle", COPPER, HONEY)
	_streaks()
	tail = _ink(fall, "Ribbon", COPPER, CREAM)
	fall.quaternion = Quaternion(Y, ALONG.normalized())
	_ripple()
	_star(8, 0.81, 0.038)
	warning = _ink(target, "SunDog", COPPER, HONEY)
	_impact()
	glare = _ink(wave, "FirstLight", COPPER, CREAM)
	_water()
	lip = _ink(wave, "Crown", REEF, FROST)
	for i in 47:
		var a := 2.39996*i
		var d := _rad(a)
		var p := d*(0.35+0.21*sin(7.1*i)) + Y*(0.39+0.29*cos(5.11*i))
		var r := 0.041+0.035*sin(11.66*i)
		_gem(p, p+(d+Y)*r, r*0.25, i%2, 0.95)
	spray = _ink(wave, "Mist", REEF, FROST)
	_ripple()
	rings = _ink(wave, "Ripples", REEF, FROST)
	shards = MultiMeshInstance3D.new()
	var cloud := MultiMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_3D
	cloud.mesh = _stone(5,3)
	cloud.instance_count = DEBRIS
	shards.multimesh = cloud
	_mount(wave, shards, "Ejecta", CINDER)


func gather(t: float, release: float) -> void:
	var th := smoothstep(0.0,0.64,t)
	var throw := smoothstep(release-0.037,release+0.29,t)
	var collect := smoothstep(0.69,release,t)
	var strength := th*(1.0-throw)
	var width := 0.21+0.85*th+0.51*collect+1.33*throw
	seed.scale = Vector3.ONE*width
	seed.rotation = Vector3(PI*0.5, 0.87, 0.91*t)
	gears.scale = Vector3.ONE*(0.39+0.76*th-0.31*collect+1.62*throw)
	gears.rotation = Vector3(1.05+0.43*cos(3.21*t),0.94+t*0.82,t*1.1)
	orbit.scale = Vector3.ONE*(1.38-0.8*collect+0.71*throw)
	orbit.rotation.y = -2.83*t
	_pulse(seed, 1.97*t, 0.99*strength)
	_pulse(gears, t, 0.94*strength)
	_pulse(orbit, 1.14*t, (1.0-0.48*collect)*strength)


func descend(fall: Node3D, place: Vector3, u: float) -> void:
	rock.visible = true
	var h := 1.0 - u*(0.36 + u*0.64)
	fall.global_position = place + ALONG*h + Y*5.7
	var s := smoothstep(0.0,0.22,u)
	rock.rotation = Vector3(0.5+3.16*u, 4.12*u,1.81*u)
	rock.scale = Vector3(6.6,6.1,6.35)*(0.09+0.91*s)
	MvDrawParam.put(rock,"heat",Vector4(u*2.9,s,0.0,0.0))
	tail.scale = Vector3(1.0,0.49+0.61*u,1.0)*(0.1+0.9*s)
	tail.rotation.y = 4.3*u
	mantle.rotation.y = -4.7*u
	mantle.scale = Vector3(43.0, 40.0+25.0*u+2.6*sin(u*29.0),43.0)*(0.1+0.9*s)
	_pulse(mantle,0.35+0.08*sin(u*23.0),s,false)
	_pulse(tail,2.4*u,s)
	warning.rotation.y = -1.08*u
	warning.scale = Vector3.ONE*(34.0-17.0*u)
	_pulse(warning,2.1*u,s*(0.43+0.49*u))


## The stone breaks on the first frame. The tail overtakes it and
## feeds the hot core for a fraction of a second before it fades.
func collapse(fall: Node3D, place: Vector3, age: float) -> void:
	fall.visible = age < 0.29
	if not fall.visible:
		return
	var f := clampf(age/0.29,0.0,1.0)
	rock.visible = false
	fall.global_position = place + Y*(5.7-7.5*f) - ALONG.normalized()*2.2*f
	mantle.scale = Vector3(43.0+62.0*f, 65.0-54.0*sqrt(f), 43.0+62.0*f)
	tail.scale = Vector3(1.0+f, 1.1-f, 1.0+f)
	_pulse(mantle,0.28+0.29*f,1.0-smoothstep(0.32,1.0,f),false)
	_pulse(tail,2.4+f,1.0-smoothstep(0.1,0.85,f))


func break_water(t: float, dry: float) -> void:
	var strike := smoothstep(0.0,0.52,t)
	glare.position.y = dry*(1.0-strike)
	glare.scale = Vector3.ONE*(0.46+1.04*strike)
	glare.rotation.y = t*1.17
	_pulse(glare,t*1.52,1.0-smoothstep(0.045,0.48,t))
	var r := 5.0+36.0*t
	var h := maxf(0.2,2.0+146.0*t-85.0*t*t)
	lip.scale = Vector3(r,h,r)
	lip.position.y = -0.02*h
	lip.rotation.y = t*0.12
	_pulse(lip,t*0.57,smoothstep(0.02,0.19,t)*(1.0-smoothstep(1.04,1.72,t)))
	var v := 3.0+25.0*t
	spray.scale = Vector3(v,maxf(0.43,125.0*t-56.0*t*t),v)
	_pulse(spray,t,smoothstep(0.06,0.29,t)*(1.0-smoothstep(1.48,2.22,t)))
	rings.scale = Vector3(1.0,0.031,1.0)*(4.0+47.0*t)
	_pulse(rings,0.74*t,smoothstep(0.13,0.71,t)*(1.0-smoothstep(1.77,3.54,t)))
	shards.visible = t < 2.98
	if not shards.visible:
		return
	MvDrawParam.put(shards, "heat", Vector4(t,1.0-smoothstep(0.0,1.57,t),1.0,0.0))
	for i in DEBRIS:
		var a := i*2.39996
		var d := 2.8+(8.0+(i*17)%19)*t
		var y := dry + (15.0+(i*13)%20)*t - 13.2*t*t
		var stone := (0.52+0.35*(i%4))*maxf(0.001,smoothstep(-1.3,1.7,y))
		var b := Basis.from_euler(Vector3(i+t*(1.4+(i%4)), t*1.5, i))
		b = b.scaled(Vector3(stone,stone*0.69,stone*0.91))
		shards.multimesh.set_instance_transform(i, Transform3D(b, _rad(a)*d + Y*maxf(-8.0,y)))
