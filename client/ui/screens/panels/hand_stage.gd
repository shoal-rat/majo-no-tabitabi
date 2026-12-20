extends Node3D
## Private practice stage. It never uses the player's physics body, spell pool, or quest events.
const COUNT := 9
const SIGIL_RADIUS := 1.82
const STEP := PI / 20.0
const DEPTH := [13.7, 12.5, 15.0, 12.0, 10.0, 12.0, 15.0, 12.5, 13.7]
const HEIGHT := [3.6, 2.4, 4.0, 2.8, 2.1, 3.8, 2.6, 3.0, 3.65]
const GOLD := Color("#ffd184")
const HUES := [Color("#82e9ff"),Color("#ffe3a1"),Color("#ffb1e6")]
const SHARDS := 14
const FALL := 0.72
const PEARL := Color("#fff9d6")
const JADE := Color("#57f4d0")
const DEEP := Color("#263670")
var camera := Camera3D.new()
var actor: Actor
var targets: Array[Node3D] = []
var flashes := PackedFloat32Array()
var orbs: Array[Node3D] = []
var blasts: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _faces: Array[ShaderMaterial] = []
var _bursts: Array[ShaderMaterial] = []
var _fragments: Array[MeshInstance3D] = []
var _age := PackedFloat32Array()
var _lift := PackedFloat32Array()
var _epoch := PackedInt32Array()
var _live := PackedByteArray()
var _next := 3
var _crystal: ArrayMesh
var facing := 0.0
var _time := 0.0
var _paint := {}
var _focus: Node3D
var _stars: Node3D
var _magic := StandardMaterial3D.new()


func _material(color: Color) -> Material:
	if not _paint.has(color):
		var metal := ShaderMaterial.new()
		metal.shader = preload("res://ui/screens/panels/hand_metal.gdshader")
		metal.set_shader_parameter("alloy",Vector3(color.r,color.g,color.b))
		metal.set_shader_parameter("cut_gem", color != GOLD and color != DEEP)
		_paint[color] = metal
	return _paint[color]


func _mesh(parent: Node3D, shape: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = shape
	m.position = pos
	m.material_override = _material(color)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


func _drum(parent: Node3D, pos: Vector3, r: float, base: float, h: float, color: Color, sides := 64) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = r
	shape.bottom_radius = base
	shape.height = h
	shape.radial_segments = sides
	return _mesh(parent, shape, pos, color)


func _ring(parent: Node3D, pos: Vector3, radius: float, w: float, color: Color) -> MeshInstance3D:
	var rim := TorusMesh.new()
	rim.inner_radius = radius - w
	rim.outer_radius = radius + w
	rim.rings = 160 if radius > 2.0 else 48
	rim.ring_segments = 6
	return _mesh(parent, rim, pos, color)


func _jewel(parent: Node3D, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
	if not _crystal:
		var facets := SurfaceTool.new()
		facets.begin(Mesh.PRIMITIVE_TRIANGLES)
		facets.set_smooth_group(-1)
		for j in 6:
			var a := j*TAU/6.
			var u := direction(a)
			var v := direction(a+TAU/6.)
			for point in [Vector3.UP,u,v,Vector3.DOWN,v,u]:
				facets.add_vertex(point)
		facets.generate_normals()
		_crystal = facets.commit()
	var light := _mesh(parent, _crystal, pos, color)
	light.scale = Vector3.ONE*radius
	return light


static func direction(a: float) -> Vector3:
	return Vector3(sin(a), 0, -cos(a))


static func azimuth(i: int) -> float:
	return float(i - 4) * STEP


func _sigil(parent: Node3D, size: float, color: Color, i: int, burst: bool) -> ShaderMaterial:
	var plane := QuadMesh.new()
	plane.size = Vector2.ONE*size
	var face := _mesh(parent, plane, Vector3.ZERO, PEARL)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://ui/screens/panels/hand_sigil.gdshader")
	mat.set_shader_parameter("gem", Vector3(color.r,color.g,color.b))
	mat.set_shader_parameter("seed", 7.3*i)
	mat.set_shader_parameter("burst",burst)
	face.material_override = mat
	return mat


func _target(i: int) -> void:
	var node := Node3D.new()
	add_child(node)
	node.rotation.y = -azimuth(i)
	targets.append(node)
	var gem: Color = HUES[i%HUES.size()]
	_faces.append(_sigil(node,2.0*SIGIL_RADIUS,gem,i,false))
	var rim := _ring(node, Vector3(0,0,0.016), 1.0, 0.045, GOLD)
	rim.rotation.x = PI/2.0
	for k in 4:
		var t := k*PI/2
		var petal := _jewel(node,Vector3(cos(t),sin(t),0.02)*1.065,0.16,GOLD)
		petal.rotation.z = t+PI/2
		petal.scale *= Vector3(0.61,1.63,0.84)
		var pin := _jewel(node,Vector3(cos(t),sin(t),0.045)*1.065,0.076,gem)
		pin.rotation.z = t+PI/2
		pin.scale.y *= 1.45
	var core := _jewel(node,Vector3(0,0,.115),.22,PEARL)
	core.scale.y *= 1.34
	var blast := Node3D.new()
	add_child(blast)
	blast.rotation.y = node.rotation.y
	blast.visible = false
	blasts.append(blast)
	_bursts.append(_sigil(blast,5.8,gem,i,true))
	for k in SHARDS:
		var shard := _jewel(blast,Vector3.ZERO,0.061 if k%3 else .098,gem if k%2 else GOLD)
		_fragments.append(shard)


func _observatory(side: int) -> void:
	var pos := Vector3(side*3.47,0,-0.97)
	var base := Node3D.new()
	base.position = pos
	add_child(base)
	for j in 3:
		_drum(base,Vector3.UP*(.074+.128*j),.49-.094*j,.59-.11*j,.136,DEEP,12)
		_ring(base,Vector3.UP*(.14+.128*j),.48-.093*j,.023,GOLD)
	_drum(base,Vector3.UP*.62,.108,.25,.5,GOLD,8)
	_drum(base,Vector3.UP*.86,.31,.16,.18,DEEP,8)
	_ring(base,Vector3.UP*.96,.3,.026,GOLD)
	var arm := Node3D.new()
	base.add_child(arm)
	arm.position.y = 1.64
	_arms.append(arm)
	for j in 3:
		var halo := _ring(arm,Vector3.ZERO,.45+j*.111,.016+j*.004,GOLD)
		halo.rotation = Vector3(1.+.23*j,.3*j,.83*j*side)
		_jewel(halo,Vector3(.45+j*.111,0,0),.073,PEARL)
	var gem := _jewel(arm,Vector3.ZERO,.202,JADE)
	gem.scale.y *= 1.72
	for end in [-1,1]:
		var crown := _jewel(arm,Vector3.UP*.311*end,.062,GOLD)
		crown.scale.y *= 1.84
		_ring(arm,Vector3.UP*.224*end,.086,.009,GOLD)
	for j in 12:
		var tick := _jewel(arm,direction(j*PI/6.)*.33,.018 if j%3 else .033,GOLD)
		tick.scale.y *= 1.64
	_ring(arm,Vector3.ZERO,.33,.017,PEARL)
	# A separate little basalt islet and a hanging astronomical weight.
	_drum(self,pos-Vector3.UP*.46,.74,.34,.82,DEEP,12)
	_ring(self,pos-Vector3.UP*.42,.552,.042,GOLD)
	_jewel(self,pos-Vector3.UP*1.14,.28,GOLD).scale.y *= 2.45


func _build_deck() -> void:
	_drum(self, Vector3(0,-.24,0),3.93,3.62,.39,DEEP,128)
	var top := _drum(self,Vector3(0,-.029,0),3.92,3.94,.058,DEEP,128)
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://ui/screens/panels/hand_dais.gdshader")
	top.material_override = enamel
	for r in [.855,1.126,2.77,3.47,3.84,3.93,4.12]:
		_ring(self, Vector3(0,0.003,0), r, .014 if r<3.6 else .033,JADE if r==.855 or r==3.84 else GOLD)
	for k in 16:
		var a := TAU*k/16.
		var dir := direction(a)
		var foot := _jewel(self,dir*3.96, .179, GOLD)
		foot.rotation = Vector3(PI/2,-a,0)
		foot.scale *= Vector3(.74,1.72,.35)
		_jewel(self,dir*3.965+Vector3.UP*.055,.082,JADE).scale.y *= .55
		if k%2==0:
			var rail := BoxMesh.new()
			rail.size = Vector3(.044,.045,.67)
			_mesh(self,rail,dir*4.25,GOLD).rotation.y=-a
			var stone := _jewel(self,dir*4.6,.128,GOLD)
			stone.scale.y *= 1.69
			_jewel(self,dir*4.6+Vector3.UP*.26,.094,PEARL)
	_observatory(-1)
	_observatory(1)
	# Thin broken arcs outside the platform trace the orbit over open space.
	for i in 3:
		var orbit := _ring(self,Vector3(0,-.8-.17*i,0),5.87+i*.24,.012 if i!=1 else .018,GOLD if i!=1 else JADE)
		orbit.rotation.z = .086
	for k in 7:
		var a := (k-3)*.52
		var at := direction(a)*6.11
		at.y = -.974+.086*at.x
		var satellite := _jewel(self,at,.118,GOLD)
		satellite.rotation.z = PI/4
		_ring(self,at,.22,.022,PEARL)


# Nine fixed bearings keep free aim predictable. Five are summoned at a time.
# An inactive lane can never be selected or hit by a projectile from a prior visit.
func reset_targets() -> void:
	_time = 0.0
	facing = 0.0
	_next = 3
	for i in COUNT:
		_live[i] = 0
		_age[i] = -100.
		_lift[i] = 0.
		_epoch[i] += 1
		targets[i].visible = false
		targets[i].position = direction(azimuth(i))*float(DEPTH[i])+Vector3.UP*float(HEIGHT[i])
		targets[i].scale = Vector3.ONE*float(DEPTH[i])*.055
		blasts[i].visible = false
		flashes[i] = 0.
	for i in [4,2,6,0,8]:
		_summon(i,-.39 if i==4 else absf(i-4)*.114,0.0)
	_faces[4].set_shader_parameter("forming",1.0)
	_update_marks(0.0)


func _summon(i: int, delay: float, lift: float) -> void:
	_age[i] = -delay
	_lift[i] = lift
	_epoch[i] += 1


func active(i: int) -> bool:
	return i >= 0 and i < COUNT and _live[i] == 1


func generation(i: int) -> int:
	return _epoch[i] if active(i) else -1


func shatter(i: int, charged: bool) -> void:
	if not active(i):
		return
	var b := blasts[i]
	b.position = targets[i].position
	b.scale = targets[i].scale * (1.22 if charged else 1.0)
	b.visible = true
	var hue := _magic.albedo_color
	_bursts[i].set_shader_parameter("gem",Vector3(hue.r,hue.g,hue.b))
	_bursts[i].set_shader_parameter("flash",0.0)
	flashes[i] = FALL
	targets[i].visible = false
	_live[i] = 0
	_age[i] = -100.
	# Prefer a different clear bearing, even when several spells land together.
	var slot := i
	for k in COUNT:
		var j := (_next+4*k)%COUNT
		if j!=i and _age[j] < -5. and flashes[j]<=0.:
			slot = j
			break
	_next = (slot+4)%COUNT
	_summon(slot,.78+.08*float(i%3),.54*sin(_epoch[slot]*2.1+slot))


func _update_marks(dt: float) -> void:
	for i in COUNT:
		var target := targets[i]
		var age := _age[i]
		if age > -5.:
			age += dt
			_age[i] = age
			if age >= 0.0:
				var u := clampf(age/.38,0.,1.)
				var entry: float = 1.-pow(1.-u,3.)
				target.visible = true
				_live[i] = 1 if u >= .60 else 0
				target.position.y = HEIGHT[i] + _lift[i]+sin(_time*1.42+i)*.16 - .51*(1.-entry)
				target.rotation.z = sin(_time*.58+i)*.17+(1.-entry)*1.1
				target.scale = Vector3.ONE*float(DEPTH[i])*.055*maxf(.001,entry+.127*sin(u*PI))
				if age < .38+dt:
					_faces[i].set_shader_parameter("forming",u)
		if flashes[i]<=0.:
			continue
		flashes[i] = maxf(0.,flashes[i]-dt)
		var u := 1.-flashes[i]/FALL
		var blast := blasts[i]
		blast.visible = u<1.
		_bursts[i].set_shader_parameter("flash",u)
		for j in SHARDS:
			var shard := _fragments[i*SHARDS+j]
			var a := TAU*j/SHARDS+i+.42*u
			var offset: float = 1.-pow(1.-u,2.)
			var dist := .66+offset*(.63+float(j%4)*.45)
			shard.position = Vector3(cos(a)*dist,sin(a)*dist-.83*u*u,offset*sin(7.*j)*1.1)
			shard.rotation = Vector3(6.*u, a, a-1.57)
			shard.scale = (.061 if j%3 else .098)*Vector3(.79,2.5-u,.67)*maxf(.001,1.-u*u)


func build() -> void:
	camera.position = Vector3(0,2.38,4.35)
	add_child(camera)
	camera.look_at(Vector3(0,1.53,-8.0))
	camera.fov = 55.0
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42,-35,0)
	add_child(sun)
	_build_deck()
	_age.resize(COUNT)
	_lift.resize(COUNT)
	_epoch.resize(COUNT)
	_live.resize(COUNT)
	flashes.resize(COUNT)
	for i in COUNT:
		_target(i)
	reset_targets()
	_focus = Node3D.new()
	add_child(_focus)
	_magic.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var charge := _ring(_focus, Vector3.ZERO, 0.3, 0.009, JADE)
	charge.rotation.x = PI/2.0
	charge.material_override = _magic
	_ring(_focus, Vector3.ZERO, 0.255, 0.004, PEARL).rotation.x = PI/2.0
	_stars = Node3D.new()
	_focus.add_child(_stars)
	for i in 8:
		var a := i*PI/4
		_jewel(_stars, Vector3(cos(a), sin(a), 0)*0.3, 0.047 if i%2 else 0.072, PEARL)
	_focus.visible = false
	var p = G.sys("player")
	var outfit := Wardrobe.by_id(p.outfit if p and p.outfit != "" else Wardrobe.DEFAULT_OUTFIT)
	if outfit.is_empty():
		outfit = Wardrobe.by_id(Wardrobe.DEFAULT_OUTFIT)
	actor = Actor.create(outfit.asset, "res://assets/web/models/" + outfit.file)
	if actor:
		add_child(actor)
		actor.rotation.y = PI
		actor.play("idle")
		actor.attach(PlayerProps.travel_wand(), "handR", Vector3(-0.0565,-0.0155,-0.012), Vector3(PI/2,0,0))
	for k in 4:
		var shot := Node3D.new()
		add_child(shot)
		var ball := SphereMesh.new()
		ball.radius = 0.115
		ball.height = 0.23
		_mesh(shot, ball, Vector3.ZERO, PEARL)
		for j in 6:
			var fleck := _jewel(shot, Vector3(0,0,j * 0.15), 0.15 - j*0.019, JADE)
			fleck.material_override = _magic
			fleck.scale.z *= 2.0
		shot.visible = false
		orbs.append(shot)


func tint_magic(color: Color) -> void:
	_magic.albedo_color = color


func animate(dt: float, angle: float, draw: float) -> void:
	_time += dt
	facing = lerp_angle(facing, angle, 1.0-exp(-dt*20.0))
	if actor:
		actor.rotation.y = PI - facing
	if draw > 0.0:
		_focus.visible = true
		_focus.position = Vector3(0,1.30,0) + direction(facing)*0.88 + direction(facing+PI/2)*0.29
		_focus.rotation.y = -facing
		_stars.rotation.z = _time*1.8
		_focus.scale = Vector3.ONE*(0.47 + 1.23*draw)
	else:
		_focus.visible = false
	for i in _arms.size():
		var arm := _arms[i]
		arm.position.y = 1.64 + .092*sin(1.21*_time+i)
		arm.rotation = Vector3(.11*cos(_time*.33),_time*.41*signf(i-.5),.19*sin(_time*.54+i))
		for j in 3:
			var halo := arm.get_child(j) as Node3D
			halo.rotation.x = 1.+.23*j+.47*sin(_time*(.31+.067*j)+j+i*1.1)
	_update_marks(dt)
