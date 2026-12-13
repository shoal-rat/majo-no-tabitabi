extends RefCounted
## Only the teaching route uses postal stakes. A swinging bell is a
## separate piece, pivoted at its hanger. Gold light marks the next stop.
const Geo = preload("res://systems/life/ambient_geo.gd")
const BRASS := 0xe7ad50
const WOOD := 0x693c32
const BLUE := 0x217177
const STONE := 0xacaaa1
const TOWER := 21.5
const WAX := 0xc54330
const PAPER := 0xffe6ad
var _meshes: Dictionary = {}
var _lit: Array = []
var _bells: Array = []
var _awake: Material


func _prepare() -> void:
	# The world uses a black environment and supplies skylight in the toon shader.
	var mat := Look.toon(Color.WHITE, {"vertex_color": true, "surface": "wood"})
	var bronze := Look.toon(Color.WHITE, {"vertex_color": true, "surface": "metal"})
	_awake = Look.toon(Color.WHITE, {"vertex_color": true, "surface": "metal",
		"emission": Color("ffd271"), "emission_k": 0.23})
	for key in ["way", "foot"]:
		_meshes[key] = _sign(key)
	_meshes["frame"] = _frame()
	_meshes["bell"] = _bell()
	for key in _meshes:
		_meshes[key].surface_set_material(0, bronze if key == "bell" else mat)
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
			var frame := _place(root, p + Vector3.UP * (TOWER if tower else 0.0), yaw, "frame", 540.0)
			if tower:
				frame.rotation.y = 0.0
				frame.scale = Vector3.ONE * 3.14
			_bells.append(_place(frame, Vector3.UP * 3.34, 0, "bell", 540.0))
			lights.append(_place(frame, Vector3.UP * 4.65, 0, "light", 540.0))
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
		_lit[i][j].visible = j == step if i == 0 else step < 3
	_bells[i].material_override = _awake if step == 3 else null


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


static func _frame() -> ArrayMesh:
	var g := Geo.new()
	for side in [-1.0, 1.0]:
		var x: float = side * 1.17
		g.colour(Geo.hex(STONE))
		g.box(x - 0.32, -0.92, -0.33, x + 0.32, 0.34, 0.33)
		g.colour(Geo.hex(WOOD))
		g.box(x - 0.14, 0.28, -0.14, x + 0.14, 3.57, 0.14)
		g.tube([Vector3(x, 2.62, 0), Vector3(x * 0.51, 3.48, 0)], 0.085, 8)
		g.colour(Geo.hex(BRASS))
		for y in [0.39, 0.58, 2.64, 3.13]:
			g.box(x - 0.162, y, -0.162, x + 0.162, y + 0.08, 0.162)
		g.colour(Geo.hex(WAX))
		g.box(x - 0.09, 1.42, 0.16, x + 0.09, 2.62, 0.185)
	g.colour(Geo.hex(WOOD))
	g.box(-1.72, 3.34, -0.2, 1.72, 3.58, 0.2)
	g.colour(Geo.hex(BRASS))
	for side in [-1.0, 1.0]:
		var x: float = side * 1.17
		g.tube([Vector3(x, 3.32, 0.17), Vector3(x, 2.98, 0.18), Vector3(x + 0.095, 2.84, 0.18),
			Vector3(x, 2.7, 0.18), Vector3(x - 0.095, 2.84, 0.18), Vector3(x, 2.98, 0.18)], 0.026, 6)
		g.tube([Vector3(x, 1.52, 0.2), Vector3(x, 2.48, 0.2)], 0.012, 5)
		g.tube([Vector3(1.59 * side, 3.54, 0), Vector3(1.59 * side, 2.96, 0)], 0.023, 6)
		var charm := Geo.new()
		charm.colour(Geo.hex(BRASS))
		charm.lathe([[0, -0.2], [0.09, 0], [0, 0.2]], 6)
		g.append(charm, Transform3D(Basis.IDENTITY, Vector3(1.59 * side, 2.8, 0)))
	g.colour(Geo.hex(BLUE))
	g.lathe([[0, 3.58], [1.95, 3.58], [1.96, 3.7], [1.47, 3.74], [0.33, 4.1], [0, 4.22]], 8)
	g.colour(Geo.hex(BRASS))
	g.lathe([[1.97, 3.6], [1.97, 3.66]], 8)
	g.lathe([[0.28, 4.1], [0.16, 4.26], [0, 4.43]], 8)
	return g.mesh()


static func _bell() -> ArrayMesh:
	var g := Geo.new()
	g.colour(Geo.hex(0x754533))
	g.lathe([[0.0, -1.65], [0.135, -1.52], [0.049, -1.41], [0.037, 0.0]], 12)
	g.lathe([[0.62, -1.35], [0, -1.25]], 32)
	g.colour(Geo.hex(WAX))
	g.tube([Vector3(0, -1.55, 0), Vector3(0.02, -1.82, 0), Vector3(-0.02, -2.02, 0)], 0.025, 8)
	g.lathe([[0.083, -2.2], [0.038, -2.01], [0, -1.98]], 12)
	g.colour(Geo.hex(0xc98940))
	g.lathe([[0.71, -1.31], [0.56, -1.16], [0.45, -0.68], [0.4, -0.42], [0.26, -0.29], [0, -0.26]], 32)
	g.colour(Geo.hex(0xffda73))
	g.lathe([[0.65, -1.36], [0.75, -1.33], [0.72, -1.27], [0.64, -1.22]], 32)
	g.lathe([[0.51, -0.91], [0.49, -0.83]], 32)
	g.lathe([[0.44, -0.55], [0.435, -0.5]], 32)
	g.lathe([[0.13, -0.3], [0.13, 0]], 16)
	# Raised lozenges between two turned brass bands.
	for j in 12:
		var angle := TAU * j / 12.0
		var axis := Vector3(sin(angle), 0, cos(angle))
		var tangent := Vector3(axis.z, 0, -axis.x)
		var c := axis * 0.576 - Vector3.UP * 1.065
		var u := axis * 0.53 - Vector3.UP * 0.94
		var v := axis * 0.62 - Vector3.UP * 1.19
		g.tri(u, c - tangent * 0.072, v, axis)
		g.tri(u, v, c + tangent * 0.072, axis)
	return g.mesh()
