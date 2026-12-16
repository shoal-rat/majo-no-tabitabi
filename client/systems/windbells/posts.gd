extends RefCounted
## Only the teaching route uses postal stakes. A swinging bell is a
## separate piece, pivoted at its hanger. Gold light marks the next stop.
const Belfry := preload("res://systems/windbells/belfry.gd")
const Geo = preload("res://systems/life/ambient_geo.gd")
const BRASS := 0xe7ad50
const WOOD := 0x693c32
const BLUE := 0x217177
const STONE := 0xacaaa1
const TOWER := 21.5
# Face the opening between the head of the wide steps and the inner ridge.
const TOWER_YAW := -31.0 * PI / 180.0
const WAX := 0xc54330
const PAPER := 0xffe6ad
var _meshes: Dictionary = {}
var _lit: Array = []
var _bells: Array = []
var _awake: Material
var _shell: Shape3D
var _deck: Shape3D


func _prepare() -> void:
	# The world uses a black environment and supplies skylight in the toon shader.
	var mat := Look.toon(Color.WHITE, {"vertex_color": true, "surface": "wood"})
	var bronze := Look.toon(Color.WHITE, {"vertex_color": true, "surface": "metal"})
	_awake = Look.toon(Color.WHITE, {"vertex_color": true, "surface": "metal",
		"emission": Color("ffd271"), "emission_k": 0.091})
	for key in ["way", "foot"]:
		_meshes[key] = _sign(key)
	_meshes["frame"] = Belfry.new().porch()
	_meshes["tower"] = Belfry.new().porch(true)
	_meshes["bell"] = Belfry.new().bell()
	_shell = Belfry.new().support()
	_deck = Belfry.new().support(true)
	for key in _meshes:
		_meshes[key].surface_set_material(0, bronze if key == "bell" else mat)
	var world = G.sys("world")
	if world and world.details:
		for key in ["frame", "tower"]:
			_meshes[key].surface_set_material(0, world.details.material())
	var flame := StandardMaterial3D.new()
	flame.albedo_color = Color("fff3b1")
	flame.emission_enabled = true
	flame.emission = Color("ffbe56")
	flame.emission_energy_multiplier = 1.8
	var light := Geo.new()
	light.lathe([[0, -0.29], [0.115, 0.0], [0, 0.29]], 6)
	_meshes["light"] = light.mesh()
	_meshes.light.surface_set_material(0, flame)


func _place(root: Node3D, at: Vector3, yaw: float, key: String, far: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _meshes[key]
	node.position = at
	node.rotation.y = yaw
	node.visibility_range_end = far
	node.visibility_range_end_margin = 8.0
	root.add_child(node)
	return node


func build(root: Node3D, r: Dictionary) -> void:
	if _meshes.is_empty():
		_prepare()
	var lights := []
	var path: PackedVector3Array = r.path
	for j in path.size():
		var p := path[j]
		var d := path[maxi(j - 1, 0)] - path[mini(j + 1, path.size() - 1)]
		var yaw := atan2(d.x, d.z)
		if j == path.size() - 1:
			var tower: bool = r.id == "pass"
			var frame := _place(root, p + Vector3.UP * (TOWER if tower else 0.0), yaw,
				"tower" if tower else "frame", 540.0)
			if tower:
				frame.rotation.y = TOWER_YAW
				frame.scale = Vector3.ONE * Belfry.SCALE
			elif r.id == "sea":
				# Approach diagonally on the steps. Leave the opposite opening
				# clear around the bearing to the light.
				frame.rotation.y = deg_to_rad(112.0)
			var body := StaticBody3D.new()
			body.name = "Belfry"
			body.collision_mask = 0
			var shell := CollisionShape3D.new()
			shell.shape = _deck if tower else _shell
			body.add_child(shell)
			frame.add_child(body)
			_bells.append(_place(frame, Vector3.UP * Belfry.BEARING, 0, "bell", 540.0))
			lights.append(_place(frame, Vector3.UP * 7.24, 0, "light", 540.0))
		elif r.id != "post":
			continue
		elif j == 0 or j == r.rest:
			var stake := _place(root, p, yaw, "foot", 235.0)
			lights.append(_place(stake, Vector3.UP * 3.40, 0, "light", 235.0))
		else:
			_place(root, p, yaw, "way", 115.0)
	_lit.append(lights)


func light(i: int, step: int) -> void:
	for j in _lit[i].size():
		_lit[i][j].scale = Vector3.ONE
		_lit[i][j].visible = j == step if i == 0 else step < 3
	_bells[i].rotation.z = 0.0
	_bells[i].material_override = _awake if step == 3 else null


## Seen across 350 m of water. Briefly catch the light on the
## existing finial in time with a damped swing of the casting.
func answer(i: int, t: float) -> void:
	var star: MeshInstance3D = _lit[i][0]
	star.visible = t < 1.0
	var glow := smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.24, 0.91, t))
	star.scale = Vector3.ONE + Vector3(6.14, 5.61, 6.14) * glow
	_bells[i].rotation.z = 0.52 * sin(t * PI * 4.0) * (1.0 - t)


func ring(i: int) -> void:
	var bell: MeshInstance3D = _bells[i]
	var tw := bell.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for angle in [0.48, -0.42, 0.32, -0.22, 0.12, -0.055, 0.0]:
		tw.tween_property(bell, "rotation:z", angle, 0.35)


static func _sign(kind: String) -> ArrayMesh:
	var g := Geo.new()
	var h := 2.14 if kind == "way" else 3.04
	g.colour(Geo.hex(STONE))
	g.lathe([[0.29, -0.46], [0.24, 0.23], [0.12, 0.3]], 7)
	g.colour(Geo.hex(WOOD))
	g.lathe([[0.095, 0.2], [0.064, h]], 8)
	g.colour(Geo.hex(BRASS))
	g.lathe([[0.08, h - 0.1], [0.105, h], [0.0, h + 0.15]], 8)
	g.lathe([[0.11, 0.3], [0.11, 0.38]], 8)
	# Forked swallowtail in the same red as the wax seal.
	var a := Vector3(0, h - 0.13, 0)
	var b := Vector3(0, h - 0.54, 0)
	var c := Vector3(0.61, h - 0.39, 0.15)
	g.colour(Geo.hex(WAX))
	var upper := Vector3(0.96, h - 0.23, 0.08)
	var lower := Vector3(0.91, h - 0.59, 0.08)
	for face in [[a, b, c], [a, c, upper], [b, c, lower]]:
		g.tri(face[0], face[1], face[2])
		g.tri(face[0], face[2], face[1])
	g.colour(Geo.hex(PAPER))
	g.box(0.13, h - 0.54, 0.02, 0.18, h - 0.17, 0.065)
	if kind != "way":
		g.colour(Geo.hex(BLUE))
		g.box(-0.49, 1.32, -0.19, 0.49, 2.01, 0.19)
		g.colour(Geo.hex(BRASS))
		g.box(-0.55, 1.96, -0.24, 0.55, 2.04, 0.24)
		g.box(-0.51, 1.30, -0.21, 0.51, 1.36, 0.21)
		g.colour(Geo.hex(PAPER))
		g.box(-0.35, 1.46, -0.195, 0.35, 1.86, 0.195)
		for side in [-1, 1]:
			var z: float = side * 0.2
			g.colour(Geo.hex(BRASS))
			g.tube([Vector3(-0.35, 1.86, z), Vector3(0, 1.61, z), Vector3(0.35, 1.86, z)], 0.018, 6)
			g.colour(Geo.hex(WAX))
			g.box(-0.071, 1.58, z - 0.024, 0.071, 1.72, z + 0.024)
	return g.mesh()
