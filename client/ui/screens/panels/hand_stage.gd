extends Node3D
## Private practice stage. It never uses the player's physics body, spell pool, or quest events.
const COUNT := 9
const STEP := PI / 20.0
const DEPTH := [13.7, 12.5, 15.0, 12.0, 10.0, 12.0, 15.0, 12.5, 13.7]
const HEIGHT := [3.6, 2.4, 4.0, 2.8, 2.1, 3.8, 2.6, 3.0, 3.65]
const GOLD := Color("#ffd996")
const PEARL := Color("#fff9d6")
const JADE := Color("#57f4d0")
const DEEP := Color("#14445b")
var camera := Camera3D.new()
var actor: Actor
var targets: Array[Node3D] = []
var flashes := PackedFloat32Array()
var orbs: Array[Node3D] = []
var blasts: Array[MeshInstance3D] = []
var facing := 0.0
var _time := 0.0
var _paint := {}
var _focus: Node3D
var _stars: Node3D
var _magic := StandardMaterial3D.new()


func _material(color: Color) -> StandardMaterial3D:
	if not _paint.has(color):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		_paint[color] = mat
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
	rim.rings = 56
	rim.ring_segments = 6
	return _mesh(parent, rim, pos, color)


func _jewel(parent: Node3D, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var gem := PrismMesh.new()
	gem.size = Vector3(radius, radius, radius)
	var light := _mesh(parent, gem, pos, color)
	light.rotation.z = PI / 4
	return light


static func direction(a: float) -> Vector3:
	return Vector3(sin(a), 0, -cos(a))


static func azimuth(i: int) -> float:
	return float(i - 4) * STEP


func _target(i: int) -> void:
	var a := azimuth(i)
	var distance: float = DEPTH[i]
	var radius := distance * 0.055
	var node := Node3D.new()
	add_child(node)
	node.position = direction(a) * distance + Vector3.UP * HEIGHT[i]
	node.rotation.y = -a
	node.scale = Vector3.ONE * radius
	targets.append(node)
	var disk := _drum(node, Vector3.ZERO, 0.99, 1.0, 0.14, DEEP)
	disk.rotation.x = PI * 0.5
	for r in [1.01, 0.69, 0.33]:
		var ring := _ring(node, Vector3(0,0,0.09), r, 0.046 if r > 0.9 else 0.026, GOLD if r > 0.9 else JADE)
		ring.rotation.x = PI * 0.5
	var eye := _drum(node, Vector3(0,0,0.093), 0.25, 0.26, 0.028, PEARL)
	eye.rotation.x = PI * 0.5
	for k in 4:
		var t := k * PI / 2.0
		_jewel(node, Vector3(cos(t), sin(t), 0.12) * 1.1, 0.2, GOLD)
	_drum(node, Vector3(0,-1.34,0), 0.08, 0.008, 0.6, GOLD, 5)
	var blast := _ring(node, Vector3(0,0,0.18), 1.0, 0.045, PEARL)
	blast.rotation.x = PI/2.0
	blast.visible = false
	blasts.append(blast)


func build() -> void:
	camera.position = Vector3(0,2.38,4.35)
	add_child(camera)
	camera.look_at(Vector3(0,1.53,-8.0))
	camera.fov = 55.0
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42,-35,0)
	add_child(sun)
	# Layered enamel dais and its gilt inlay.
	_drum(self, Vector3(0,-0.28,0), 4.65, 4.42, 0.52, Color("#21425a"), 96)
	var floor_top := _drum(self, Vector3(0,-0.015,0), 4.53, 4.61, 0.03, Color("#35657a"), 96)
	floor_top.material_override = ShaderMaterial.new()
	floor_top.material_override.shader = preload("res://ui/screens/panels/hand_dais.gdshader")
	for r in [0.94,1.1,2.05,3.98,4.36,4.59]:
		_ring(self, Vector3(0,0.005,0), r, 0.017 if r < 4 else 0.038, GOLD if r > 1 else JADE)
	for k in 32:
		var a := TAU*k/32.0
		var m := _jewel(self, direction(a)*3.76, 0.12, GOLD)
		m.scale.y = 0.2
		m.rotation.y = -a
		if k % 2 == 0:
			var spoke := BoxMesh.new()
			spoke.size = Vector3(0.024,0.012,1.5)
			_mesh(self, spoke, direction(a)*2.84, Color("#8ab7bd")).rotation.y = -a
	# Lower terraces disappear into the clouds. Keep ornament clear of the aiming arc.
	for i in 12:
		var at := direction(-1.32 + i * 0.24) * (18.0 + 2.0 * sin(i*1.7))
		at.y = -4.5 + 0.9 * cos(i*1.43)
		_drum(self, at, 0.82, 0.14, 3.6, Color("#558299"), 8)
		at.y += 1.8
		_drum(self, at, 0.92, 0.85, 0.22, Color("#ffdeaa"), 8)
		_drum(self, at+Vector3.UP*0.2, 0.75, 0.9, 0.33, Color("#a5c9cc"), 8)
		_ring(self, at+Vector3.UP*0.56, 0.57, 0.036, PEARL)
		_drum(self, at+Vector3.UP*1.0, 0.33, 0.0, 0.90, Color("#439893"), 5)
		_drum(self, at+Vector3.UP*1.7, 0.0, 0.33, 0.50, Color("#94e4cf"), 5)
	flashes.resize(COUNT)
	for i in COUNT:
		_target(i)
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
			fleck.scale.z = 2.0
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
	for i in COUNT:
		var target := targets[i]
		var t := maxf(0.0, flashes[i]-dt)
		flashes[i] = t
		target.position.y = HEIGHT[i] + sin(_time*1.42+i)*0.17 + t*0.6
		target.rotation.z = sin(_time*0.55+i)*0.13 + t*4.4
		var burst := blasts[i]
		burst.visible = t > 0.0
		if burst.visible:
			burst.scale = Vector3.ONE * (2.1-t*2.0)
