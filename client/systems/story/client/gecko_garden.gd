extends RefCounted
## The five hiding places have different supporting planes. Measure those
## on rendered tiles, stone and bark. The rock uses the same faces for
## climbing. A run ends on that same facet, never inside the next one.
const Model := preload("res://systems/story/client/day_gecko.gd")
const WALL := "wall"
const TREE := "tree"
const BOARD := "plank"
const TRUNK := Vector3(2074.27, 24.74, -21.67)
# Name, contact, normal, direction of the nose, lateral limits of a dash.
const HOMES := [
	[WALL, Vector3(2051.4,25.61,-26.755), Vector3.BACK, Vector3(0.35,1,0), Vector3(0.63,0.22,0)],
	["roof", Vector3(2059.93,33.453,-31.0), Vector3(0.39,1,0), Vector3(0.23,0,1), Vector3(0,0,1.66)],
	["rock", Vector3(2095.05,28.175,-66.42), Vector3(-0.058,1,-0.452), Vector3.RIGHT, Vector3(0.30,0.0174,0)],
	[TREE, Vector3(2074.207,26.78,-21.864), Vector3(-1.04,0.08,-1), Vector3.UP, Vector3(0,0.30,0.019)],
	[BOARD, Vector3(2084,24.725,-50), Vector3(0.11,1,0), Vector3(0.39,0,0.92), Vector3(-0.34,0,0.16)]
]
const SKITTER := 0.235
const OPEN := Vector3(-0.47, 0, 0.24)

var animals: Array = []
var plank: CraftPart
var opened := false
var active := false
var _rest := Vector3.ZERO
var _knot: MeshInstance3D
var _bed: MeshInstance3D
var _paint: ShaderMaterial
var _low: ShaderMaterial


func build(parent: Node3D) -> void:
	if not animals.is_empty():
		return
	var mesh := Model.animal()
	_paint = mesh.surface_get_material(0)
	_low = _paint.duplicate()
	_low.set_shader_parameter("above_grass", 0.22)
	for row in HOMES:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb = AABB(Vector3(-0.61,-0.06,-0.34), Vector3(1.22,1.03,1))
		n.visible = false
		parent.add_child(n)
		var g := {"kind": row[0], "node": n, "free": false, "darts": 0, "time": SKITTER, "low": false}
		animals.append(g)
		_place(g, row)
		if row[0] == BOARD:
			_grass(g)
			_bed = Model.hollow(parent, _floor_at(g.home + OPEN), n.basis)
			_bed.hide()
			Look.grass_hold(_bed, Vector3(0.55,0.04,0.70))


func _place(g: Dictionary, row: Array) -> void:
	var normal: Vector3 = row[2].normalized()
	var facing: Vector3 = row[3].slide(normal).normalized()
	g.home = row[1]
	g.span = row[4]
	g.node.transform = Transform3D(Basis(normal.cross(facing), normal, facing), g.home)


func _grass(g: Dictionary) -> void:
	g.low = true
	g.node.material_override = _low
	Look.grass_hold(g.node, Vector3(0.56, 0.04, 0.68))


func _floor_at(p: Vector3) -> Vector3:
	var w = G.sys("world")
	if w:
		p.y = w.height_at(p.x, p.z) + 0.005
	return p


func tree_fell(ev) -> void:
	if not active or not (ev is Dictionary) or not (ev.get("pos") is Vector3):
		return
	var p: Vector3 = ev.pos
	if Vector2(p.x - TRUNK.x, p.z - TRUNK.z).length() > 0.65:
		return
	for g in animals:
		if g.kind == TREE and g.free and not g.low:
			_shelter(g)


func _shelter(g: Dictionary) -> void:
	# Leave room for both the stump and a time-reversed tree.
	var home := _floor_at(TRUNK + Vector3(0.19, 0, 0.92))
	_place(g, [TREE, home, Vector3.UP, Vector3.BACK, Vector3(0.33,0,0.14)])
	_grass(g)
	g.time = SKITTER


func start(record: Dictionary) -> void:
	active = true
	opened = record.get("boardOpen", false)
	var c = G.sys("craft")
	for i in animals.size():
		var g: Dictionary = animals[i]
		g.darts = int(record.get("darts", {}).get(g.kind, 0))
		g.time = SKITTER
		g.free = not record.get("caught", []).has(g.kind)
		g.node.visible = g.free
		if g.kind == BOARD:
			_bed.visible = g.free
		_place(g, HOMES[i])
		if not g.free:
			continue
		if g.kind == TREE:
			g.node.material_override = null
			g.low = false
			if c and c.trees:
				for rec in c.trees.wrecks_near(TRUNK.x, TRUNK.z, 0.65):
					if rec.bits & c.trees.FELLED:
						_shelter(g)
		if g.kind == BOARD and not opened:
			_rest = g.home + Vector3.UP * 0.13
			if c and not is_instance_valid(plank):
				plank = c.spawn("plank", _rest, {"yaw": 0.4, "sleep": true})
			if is_instance_valid(plank) and not is_instance_valid(_knot):
				_knot = Model.lash(plank)
			opened = _lifted()
		g.node.position = _perch(g)


func stop() -> void:
	active = false
	_unlash()
	if _bed:
		_bed.hide()
	for g in animals:
		g.node.visible = false


func _unlash() -> void:
	if is_instance_valid(_knot):
		_knot.queue_free()
	_knot = null


func _lifted() -> bool:
	return not is_instance_valid(plank) or plank.global_position.distance_to(_rest) > 0.60


func _perch(g: Dictionary) -> Vector3:
	var v := 0.0 if g.darts == 0 else (1.0 if g.darts % 2 else -0.75)
	var p: Vector3 = g.home + g.span * v
	if g.kind == BOARD:
		# After uncovering, stay beside the original location even if
		# the player drops the board straight back into its impression.
		if not opened:
			return g.home
		p += OPEN
		return _floor_at(p) + Vector3.UP * 0.014
	return _floor_at(p) if g.low else p


func free_at(i: int) -> bool:
	if not active or i < 0 or i >= animals.size() or not animals[i].free:
		return false
	return animals[i].kind != BOARD or opened


func _move(g: Dictionary) -> void:
	g.start = g.node.position
	g.end = _perch(g)
	g.time = 0.0


func dash(i: int) -> bool:
	if not free_at(i):
		return false
	var g: Dictionary = animals[i]
	if g.darts >= 5 or g.time < SKITTER:
		return false
	g.darts += 1
	_move(g)
	return true


func tick(dt: float, clock: float) -> void:
	if not active:
		return
	_paint.set_shader_parameter("clock", clock)
	_low.set_shader_parameter("clock", clock)
	for g in animals:
		if not g.free:
			continue
		if g.kind == BOARD and not opened and _lifted():
			opened = true
			_unlash()
			_move(g)
		if g.time < SKITTER:
			g.time = minf(SKITTER, g.time + dt)
			var u: float = g.time / SKITTER
			g.node.position = g.start.lerp(g.end, smoothstep(0.0, 1.0, u))
			g.node.position += g.node.basis.y * (0.008 * sin(PI * u))
