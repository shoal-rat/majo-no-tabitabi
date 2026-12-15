extends "res://systems/world/atelier_mesh.gd"
## Trail furniture in the same metre frame as the walking surface.
## Cloth and small fittings have no hard contact. The timber does.
const CLOTH := Color("bd3d37")
const HEM := Color("ffce79")
const ZINC := Color("55747e")
const OCHRE := Color("9e593b")
const PINE := Color("82482f")
const RIDGE := Color("f4faff")
const END_GRAIN := Color("a47250")
const SLEEVE := Color("622e32")
const TRAIL_STONE := Color("928376")

var _solid := preload("res://systems/world/atelier_mesh.gd").new()


## Draw the weave as one continuous grid. Both pieces of the fork
## share a centre point, so they don't open into a rectangular slit.
static func pennant(g, p: Vector3, d: Vector3, s: float, colour: Color) -> void:
	var side := U.cross(d)
	var strip := PackedVector3Array()
	const STATIONS := [0.0, 0.042, 0.084, 0.127, 0.204, 0.295, 0.373, 0.466, 0.56, 0.68, 0.81, 0.91, 0.963, 1.0]
	const HEIGHTS := [-1.0, -0.923, -0.66, -0.34, 0.0, 0.34, 0.66, 0.923, 1.0]
	for k in STATIONS.size():
		var t: float = STATIONS[k]
		var arc := side * (0.25 * sin(7.7 * t) + 0.04 * sin(16.0 * t))
		var rise := 0.12 * sin(t * 5.3) - 0.162 * t + 0.112 * t * t
		var root := p + (d * (2.18 * t) + arc + U * rise) * s
		var edge := PackedVector3Array()
		for y: float in HEIGHTS:
			var fork := 0.61 * absf(y) * smoothstep(0.69, 1.0, t)
			var curl := 0.071 * y * sin(10.3 * t) * t
			edge.append(root + (d * fork + U * y * (0.48 - t * 0.103) + side * curl) * s)
		if k > 0:
			for j in edge.size() - 1:
				var tint := colour if j >= 4 else colour.darkened(0.103)
				var motif := absi(2 * k - 12) + absi(2 * j - 7)
				if k in [1, 13] or j in [0, 7]:
					tint = HEM
				elif k == 3 or motif == 3:
					tint = CREAM
				elif k == 2 or motif == 1:
					tint = SLEEVE
				g.face(strip[j], strip[j + 1], edge[j + 1], edge[j], tint, SILK, STATIONS[k - 1], t)
		strip = edge


func _stone(p: Vector3, paint: Color) -> void:
	lathe(p, PackedVector2Array([Vector2(0.249, -0.42), Vector2(0.244, 0.128),
		Vector2(0.206, 0.194), Vector2(0.097, 0.192)]), paint, 7, 7)


func _salt(p: Vector3, d: Vector3, k: int) -> void:
	_stone(p, TRAIL_STONE)
	var side := d.cross(U)
	var tilt := (d + side * (0.94 + 0.19 * cos(k * 1.41))).normalized()
	var tip := p + U * (2.71 + 0.13 * sin(k * 0.94)) + tilt * 0.56
	var axis := axis_basis((tip - p).normalized())
	var foot := p - axis.y * 0.32
	var profile := PackedVector2Array([Vector2(0.118, -0.27), Vector2(0.097, 0.89),
		Vector2(0.063, p.distance_to(tip)), Vector2(0.01, p.distance_to(tip))])
	lathe(p, profile, PINE, 10, BASE, axis)
	_solid.beam(foot, tip, 0.169, PINE)
	for h: float in [0.12, 0.76, 1.15, 1.44, 1.54]:
		var radius := 0.084 + h * 0.015
		lathe(tip - axis.y * h, PackedVector2Array([Vector2(radius, -0.045), Vector2(radius, 0.054)]),
			GILT if h > 1.3 or h < 0.2 else ROPE, 8, BRASS, axis)
	bead(tip + U * 0.022, 0.117, 0.135, GILT, BRASS)
	var pin := tip - axis.y * 0.598
	beam(pin - U * 0.48, pin + U * 0.46, 0.053, ROPE)
	pennant(self, pin, tilt, 0.871, CLOTH)
	# Remains of the leather wrapping and bronze hook at the base.
	block(p + U * 0.273, Vector3(0.258, 0.192, 0.258), ZINC)
	block(p + U * 0.367, Vector3(0.268, 0.036, 0.268), GILT, Basis.IDENTITY, BRASS)
	hoop(p + tilt * 0.179 + U * 0.68, 0.098, 0.016, IRON, axis_basis(side), 12)
	beam(p + U * 0.68, p + tilt * 0.152 + U * 0.744, 0.046, IRON)


func _drift(p: Vector3, d: Vector3, k: int) -> void:
	var end := p + U * (1.36 + 0.19 * cos(k * 0.49))
	bead(p, 0.49 + 0.08 * sin(k), 0.21, RIDGE)
	block(end, Vector3(0.31, 0.128, 0.321), IRON)
	bead(end + U * 0.075, 0.228, 0.119, RIDGE)
	beam(p - U * 0.34, end, 0.157, OAK)
	_solid.beam(p - U * 0.34, end, 0.17, OAK)
	for y: float in [0.24, 0.46, 0.68]:
		var pin := end - U * y
		block(pin, Vector3(0.177, 0.166, 0.181), CLOTH if y != 0.46 else CREAM)
		block(pin - U * 0.079, Vector3(0.183, 0.021, 0.186), GILT, Basis.IDENTITY, BRASS)
	var peg := end - U * 0.17
	beam(peg, peg + d * 0.53, 0.093, OAK)
	beam(peg + d * 0.45, peg + d * 0.45 - U * 0.184, 0.031, ROPE)
	lamp(peg + d * 0.45 - U * 0.31, 0.65)
	pennant(self, end - U * 0.307, Vector3(0.94, 0, 0.34), 0.409, CLOTH)


func _rail(p: Vector3, last: Vector3, id: String, k: int) -> void:
	var pass_road := id == "pass"
	var scale := 1.0 if pass_road else 0.817
	var end := p + U * (1.122 * scale)
	var start := p - U * 0.48
	beam(start, end, 0.166, PINE)
	_solid.beam(start, end, 0.165, PINE)
	if pass_road or id == "inner":
		_stone(p, TRAIL_STONE)
		block(end, Vector3(0.244, 0.092, 0.244), GILT, Basis.IDENTITY, BRASS)
		block(end - U * 0.13, Vector3(0.213, 0.168, 0.213), ZINC)
		block(end - U * 0.216, Vector3(0.232, 0.041, 0.233), GILT, Basis.IDENTITY, BRASS)
		if k % 2 == 0:
			lamp(end + U * 0.238, 0.84)
		else:
			bead(end + U * 0.043, 0.135, 0.099, ZINC)
	if not last.is_finite() or id == "inner":
		return
	var hold := U * scale * 0.814
	var rail := last + hold
	var join := p + hold
	if pass_road:
		beam(rail, join, 0.117, OCHRE)
		beam(last + U * 0.453, p + U * 0.453, 0.067, PINE)
		_solid.beam(rail, join, 0.107, PINE)
		_solid.beam(last + U * 0.453, p + U * 0.453, 0.066, PINE)
		for a in [rail, join]:
			block(a, Vector3(0.204, 0.13, 0.207), IRON)
		var center := (rail + join) * 0.5
		beam(center, center - U * 0.361, 0.068, PINE)
		var cut := join - rail
		for side: float in [-1.0, 1.0]:
			beam(center + cut * 0.13 * side, center - U * 0.361, 0.047, OCHRE)
	else:
		# Two courses of split rail, bound at each upright.
		beam(rail, join, 0.11, OAK)
		beam(last + U * 0.316, p + U * 0.316, 0.08, END_GRAIN)
		beam(p + hold - U * 0.06, p + hold + U * 0.061, 0.195, ROPE)
		_solid.beam(rail, join, 0.11, PINE)
		_solid.beam(last + U * 0.316, p + U * 0.316, 0.08, PINE)


func stake(p: Vector3, last: Vector3, d: Vector3, id: String, k: int) -> void:
	if id == "sea":
		_salt(p, d, k)
	elif id == "snow":
		_drift(p, d, k)
	else:
		_rail(p, last, id, k)


## Wide steps to the left, single file to the right. The footprints are
## separate brass toes and heels, legible from either side of the post.
func _arrow(side: int) -> void:
	var d := R * side
	var a := U * (1.491 + side * 0.258) + F * 0.153
	var wood := Color("75422e") if side < 0 else Color("23586a")
	var cut := a + d * 0.879
	var tip := a + d * 1.116
	var head := tip - d * 0.016
	var half := U * 0.217
	var out := F * 0.065
	block(a + d * 0.316, Vector3(1.142, 0.434, 0.13), wood)
	block(a - d * 0.192, Vector3(0.038, 0.465, 0.164), IRON)
	for h: int in [-1, 1]:
		var edge := cut + half * h
		face(edge - out, edge + out, tip + out, tip - out, wood.darkened(0.054))
		beam(edge, tip, 0.031, GILT, BRASS, 0.152)
		block(a + d * 0.317 + half * h, Vector3(1.146, 0.028, 0.147), END_GRAIN)
		var pin := a + h * out
		for i: int in [-1, 1]:
			bead(pin + U * i * 0.087, 0.039, 0.037, GILT, BRASS)
		var face_out := h * out
		face(cut + half + face_out, head + U * 0.024 + face_out,
			head - U * 0.024 + face_out, cut - half + face_out, wood)
		var ink := h * F * 0.079
		for line: int in [-1, 1]:
			beam(a + d * 0.928 + ink, a + d * 0.787 + U * line * 0.119 + ink, 0.047, GILT, BRASS)
		for j in 3:
			var height := 0.066 if side < 0 else 0.045
			var toe := a + ink + d * (0.214 + j * 0.216) + U * (0.066 if j % 2 else -0.066)
			lathe(toe, PackedVector2Array([Vector2(0.069, -0.01), Vector2(0.067, 0.008),
				Vector2(0.054, 0.017), Vector2(0.005, 0.017)]), CREAM, 10, BASE,
				axis_basis(h * F).scaled(Vector3(1, height / 0.067, 1)))
			block(toe - d * 0.117, Vector3(0.06, height * 1.58, 0.034), CREAM)


func fork() -> void:
	_stone(Vector3.ZERO, TRAIL_STONE)
	beam(-U * 0.39, U * 2.159, 0.194, OAK)
	_solid.beam(-U * 0.39, U * 2.159, 0.202, OAK)
	for side: int in [-1, 1]:
		_arrow(side)
	for h: float in [0.27, 0.64, 0.72, 2.074]:
		block(U * h, Vector3(0.239, 0.067, 0.241), GILT, Basis.IDENTITY, BRASS)
	block(U * 2.161, Vector3(0.39, 0.108, 0.39), ZINC)
	lamp(U * 2.458, 1.087)
	hoop(U * 0.86 + R * 0.135, 0.117, 0.023, IRON, axis_basis(F))
	flowers(Vector3(-0.174, 0.01, 0.193), 0.971, 7267, CREAM)


func fasten(holder: MeshInstance3D) -> void:
	var hull: ArrayMesh = _solid.build()
	if hull:
		var body := StaticBody3D.new()
		body.collision_mask = 0
		var piece := CollisionShape3D.new()
		piece.shape = hull.create_trimesh_shape()
		body.add_child(piece)
		holder.add_child(body)
