extends RefCounted
## One loose sheet, the waiting clothes basket and its permanent berth.
## Every state is derived from the current chapter step, including a load
## partway through. No additional visit, spell or checkpoint is required.
const Weave := preload("res://systems/story/client/cottage_weave.gd")
const Cloth := preload("res://systems/story/client/cottage_linen.gdshader")
const PICKUP := 0.96
const JOURNEY := 4.12
const SETTLE := 0.83
const UP := Vector3.UP
const FAR := Vector3(50, 50, 50)

var line: Node3D
var sheet: MeshInstance3D
var basket: MeshInstance3D
var shelter: Node3D
var curtains: MeshInstance3D
var load_pos: Vector3
var initial: Vector3
var rest: Vector3
var progress := 0.0
var wet := 0.0
var _standing: StaticBody3D
var _shelved: StaticBody3D
var _eddy: MeshInstance3D
var _cloth: ShaderMaterial
var _loose: ShaderMaterial
var _walker := FAR
var _hover: Vector3
var _gust := 0.0
var _carry := false
var _pick := false
var _put := false


func build(parent, root: Node3D) -> void:
	line = root
	var world = G.sys("world")
	var frame := Weave.new()
	frame.poles(line, world)
	frame.put(line, "PegsAndLine")
	var hanging := Weave.new()
	hanging.panel(-1.0)
	hanging.panel(1.0)
	_cloth = ShaderMaterial.new()
	_cloth.shader = Cloth
	curtains = hanging.put(line, "RoseAndIndigo", _cloth)
	curtains.extra_cull_margin = 0.46
	# No lens stands behind the washing in a talk: marks on both sheets for the conversation's camera.
	for side: float in [-1.0, 1.0]:
		for i in 3:
			for j in 2:
				var mark := Marker3D.new()
				var x := side * 1.765 + (i - 1) * 0.6
				mark.position = Vector3(x, Weave.string_y(x) - 0.35 - 0.65 * j, 0.05)
				mark.add_to_group(&"dialogue_foreground")
				curtains.add_child(mark)
	var cloth := Weave.new()
	initial = parent._place("c_e1_fallen")
	cloth.loose(initial, world)
	_loose = ShaderMaterial.new()
	_loose.shader = Cloth
	_loose.set_shader_parameter("fallen", true)
	sheet = cloth.put(parent, "DroppedBellflowerLinen", _loose)
	sheet.global_position = initial
	sheet.extra_cull_margin = 0.28
	Look.grass_hold(sheet, Vector3(0.874, 0.044, 0.785))
	# Keep the sitting place open without clearing the whole meadow.
	var hollow := parent._root_at("c_e1_franLie") as Node3D
	hollow.name = "ButterflyHollow"
	Look.grass_hold(hollow, Vector3(0.54, 0.02, 0.50))

	shelter = parent._root_at("c_e1_dry")
	var shelf := Weave.new()
	shelf.shelter(shelter)
	shelf.put(shelter, "ScallopedCanvas")
	var willow := Weave.new()
	willow.hamper()
	basket = willow.put(parent, "Laundry")
	var breeze := Weave.new()
	breeze.eddies()
	_eddy = breeze.put(basket, "Tailwind")
	load_pos = line.to_global(Vector3(-1.54, 0, 1.17))
	load_pos.y = world.height_at(load_pos.x, load_pos.z) + 0.023
	rest = shelter.global_position + UP * 0.737
	_hover = rest + Vector3(0.076, 0.385, 0.158)
	# In the reverse shot the camera can be at the height of the top
	# towel. Sample the solid only where the basket is resting. It must
	# never shove somebody or become a moving stair as it takes flight.
	_standing = Weave.timber(parent, "BesideTheLine")
	_standing.global_position = load_pos
	_shelved = Weave.timber(parent, "UnderTheAwning")
	_shelved.global_position = rest
	for base in [_standing, _shelved]:
		Weave.shape(base, UP * 0.265, Vector3(0.749, 0.555, 0.573))
	Look.grass_hold(basket, Vector3(0.51, 0.046, 0.42))
	scene("", false)


func scene(id: String, local: bool) -> void:
	# The washing is folded before the farewell. The line and pegs stay.
	curtains.visible = id not in ["c_e1_packing","c_e1_trunk","c_e1_turn","c_e1_glade","c_e1_home"]
	_carry = id == "chores"
	_pick = false
	_put = false
	_gust = 0.0
	progress = 0.0
	_cloth.set_shader_parameter("gust", 0.0)
	_loose.set_shader_parameter("gust", 0.0)
	soak(0.0)
	var wait := id in ["c_e1_forest", "c_e1_butterflies", "request"]
	sheet.visible = wait
	sheet.global_transform = Transform3D(Basis.IDENTITY, initial)
	_standing.collision_layer = 1 if local and wait else 0
	_shelved.collision_layer = 1 if local and not (wait or _carry) else 0
	_eddy.visible = false
	basket.visible = local
	basket.global_position = load_pos if wait or _carry else rest
	basket.rotation = Vector3.ZERO
	# Close the gap in the escort on a loaded save, even when she is
	# already by the front door or has come back from the old lesson yard.
	if _carry:
		var player = G.sys("player")
		if player and player.pos.distance_squared_to(initial) > 36.0:
			progress = JOURNEY
			basket.global_position = _hover


func catches(at: Vector3, dir: Vector3, player) -> bool:
	if not sheet.visible or _pick or player == null:
		return false
	var d := initial + UP*0.16 - at
	var l := d.dot(dir)
	if l < -0.10 or l > 8.0 or (d-dir*l).length_squared() > 1.65*1.65:
		return false
	return player.ray(at, at+d).is_empty()


func take() -> Dictionary:
	_pick = true
	_gust = 1.0
	progress = 0.0
	var mid := initial.lerp(load_pos, 0.46) + UP * 0.46
	# An overhead reverse works from either side of the washing line.
	var eye := mid + Vector3(2.07, 1.84, -0.08)
	var player = G.sys("player")
	if player and player.pos.x > mid.x + 0.23 and absf(player.pos.z - mid.z) < 0.96:
		eye += Vector3(-1.19, 0.80, 1.28 if player.pos.z < mid.z else -1.28)
		# The close handle must land above the dialogue box.
		if player.pos.z < mid.z:
			mid = mid.lerp(load_pos + UP * 0.19, 0.38)
	return {"eye": eye, "aim": mid, "fov": 51.0}


func lower() -> Dictionary:
	_carry = false
	_shelved.collision_layer = 1
	_put = true
	progress = 0.0
	basket.global_position = _hover
	var mid := rest + Vector3(0.14, 0.40, 0.26)
	return {"eye": mid + Vector3(-1.02, 0.59, 1.79), "aim": mid, "fov": 42.0}


func soak(k: float) -> void:
	wet = clampf(k, 0.0, 1.0)
	_cloth.set_shader_parameter("soak", wet)


func wind(at: Vector3, dir: Vector3) -> void:
	var v := line.global_position + UP * 1.55 - at
	var along := v.dot(dir)
	if along >= 0.0 and along < 12.0 and (v - along * dir).length_squared() < 3.9 * 3.9:
		_gust = 1.0


func tick(dt: float, player) -> void:
	if not line or not player:
		return
	if _gust > 0.0:
		_gust = maxf(0.0, _gust - dt * 1.26)
		_cloth.set_shader_parameter("gust", _gust)
		_loose.set_shader_parameter("gust", _gust)
	# Positions are local to the washing line so the gather also follows
	# a rotated line. Leave uniforms completely idle once she is clear.
	var p := FAR
	if line.global_position.distance_squared_to(player.pos) < 34.0:
		p = line.to_local(player.visual_pos)
	if p.distance_squared_to(_walker) > 0.000025:
		_walker = p
		_cloth.set_shader_parameter("walker", p)
	if _pick:
		progress = minf(PICKUP, progress+dt)
		var t := smoothstep(0.0, PICKUP, progress)
		var size := lerpf(1.0, 0.294, t)
		var pos := initial.lerp(load_pos + UP*0.506, t) + UP * sin(PI*t) * 0.534
		var b := Basis.from_euler(Vector3(0.16 * sin(TAU*t), 0.54*t, 0.16 * sin(PI*t)))
		sheet.global_transform = Transform3D(b.scaled(Vector3.ONE*size), pos)
		if progress >= PICKUP:
			_pick = false
			sheet.visible = false
	elif _carry:
		progress += dt
		var t := smoothstep(0.32, JOURNEY, progress)
		# Arc out through the central opening. Keep this gentle guide
		# independent of her position. The shelf always accepts the basket.
		var a := load_pos.lerp(_hover, t)
		var arc := sin(PI*t)
		a.y += smoothstep(0.0, 0.72, progress) * (1.0-t) * 0.92 + arc*0.26
		# It drifts to one side of the direct walk after passing the
		# posts. Lift over a player who crosses under the moving load.
		var bend := arc * smoothstep(0.05, 0.39, t)
		a += Vector3(-0.88, 0, 0.88) * bend
		var gap := Vector2(a.x - player.pos.x, a.z - player.pos.z).length()
		var up := (1.0 - smoothstep(0.82, 2.26, gap)) * smoothstep(0.01, 0.12, t)
		up *= 1.0 - smoothstep(1.0, 1.85, player.pos.y - a.y)
		up *= 1.0 - smoothstep(0.86, 0.98, t)
		a.y = lerpf(a.y, maxf(a.y, player.pos.y + 2.15), up)
		a.y += 0.073 * sin(3.8*progress)
		basket.global_position = a
		basket.rotation = Vector3(-0.09*arc, 0.29*sin(2.2*progress), 0.075*sin(4.1*progress))
	elif _put:
		progress = minf(SETTLE, progress+dt)
		var t := smoothstep(0.0, SETTLE, progress)
		basket.global_position = _hover.lerp(rest, t) + UP * 0.115 * sin(PI*t)
		basket.rotation *= 1.0-t
		if progress >= SETTLE:
			basket.global_position = rest
			basket.rotation = Vector3.ZERO
			_put = false
	if _carry or _put or _eddy.visible:
		_eddy.visible = (_carry or _put) and progress > (0.25 if _carry else 0.0)
		if _eddy.visible:
			var k := smoothstep(0.25, 0.67, progress) if _carry else 1.0 - smoothstep(0.04, SETTLE, progress)
			_eddy.scale = Vector3.ONE * maxf(0.01, k)
			_eddy.rotation.y -= dt * 3.31
