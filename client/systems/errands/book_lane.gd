extends "res://systems/errands/bulletin.gd"
## Cross the line at the bookseller's. The low blue scarf on the far
## building is visible above the lintel, never a barrier across the lane.
const PERI := Color("465fa4")
const FLAX := Color("ffe5ae")
const ROSE := Color("ff7479")
const RAMBLER := Color("dc4051")


func bounds(roof_node: Node3D) -> void:
	contact(roof_node, Vector3(0, 2.61, 0.376), Vector3(2.557, 0.15, 0.745))
	contact(roof_node, Vector3(0, 2.21, 0.194), Vector3(2.471, 0.694, 0.358))
	contact(roof_node, Vector3(0, 1.056, 0.177), Vector3(2.513, 0.302, 0.388))


func _pleat(anchor: Vector3, width: float, length: float, base: Color, hem: Color, swing: float) -> void:
	var fold := PackedFloat32Array([0, 0.092, 0.151, 0.209, 0.32, 0.51, 0.673, 0.797, 0.905, 0.941, 0.967, 1.0])
	for j in 18:
		var a := Vector3.ZERO
		var b := Vector3.ZERO
		for k in fold.size():
			var v := fold[k]
			var x0 := float(j) / 18.0
			var x1 := float(j + 1) / 18.0
			var p := _pleat_at(anchor, x0, v, length, width)
			var q := _pleat_at(anchor, x1, v, length, width)
			if k:
				var stripe := j == 1 or j == 16 or k == 2 or k == 9
				var tint := hem if stripe else (base.lightened(0.3) if k == 10 else base)
				face(a, b, q, p, tint, SILK, swing * fold[k - 1], swing * v)
			a = p
			b = q
		if j % 2 == 0:
			var tip := (a + b) * 0.5 - U * 0.068
			face(a, b, tip + R * 0.004, tip - R * 0.004, hem, SILK, swing, swing)
	for side: float in [-1.0, 1.0]:
		var peg := anchor + Vector3(side * width * 0.38, 0, 0.043)
		block(peg, Vector3(0.028, 0.105, 0.031), ROPE, Basis(R, -0.22), FIR)
		button(peg + F * 0.018, 0.013, GILT)


static func _pleat_at(top: Vector3, t: float, v: float, h: float, w: float) -> Vector3:
	var d := sin(t * 20.0 + v * 1.31)
	var hem := 0.07 * (0.67 * sin(t * 4.151) + 0.32 * d) * v
	return top + Vector3((t - 0.5) * w * (1.0 + v * 0.046) + v * v * 0.072, -h * (v + hem),
		0.016 + w * (v * 0.08 + (0.026 + v * 0.025) * d))


func drying(second: bool) -> void:
	# Surveyed anchors on the two walls, with a second line one bay back.
	if second:
		_line(Vector3(-2.965, 4.26, -6.10), Vector3(-0.357, 4.11, -6.10), true)
	else:
		_line(Vector3(-1.99, 3.95, -1.85), Vector3(1.066, 3.92, -1.85), false)


func vines() -> void:
	# A flower vine trails from the window down each side of the bend.
	for s: float in [-1.0, 1.0]:
		var n := Vector3(0.974, 0, -0.225) if s < 0.0 else Vector3(-0.949, 0, 0.316)
		var a := Vector3(-1.675, 4.981, -0.29) if s < 0 else Vector3(1.351, 4.91, -0.75)
		for i in 3:
			var q := a + U.cross(n) * (i - 1) * 0.177 + n * 0.056
			ivy(q, 2.46 + 0.79 * sin(2.61 * i + s), i + int(s), n)
			if i != 0:
				flowers(q - U * (1.45 + i * 0.497) + n * 0.13, 0.466, i + 3, ROSE)


func _line(a: Vector3, b: Vector3, second: bool) -> void:
	swag(a, b, 0.224, 0.011, ASH)
	for end in [a, b]:
		bead(end, 0.051, 0.067, GILT, BRASS)
	for i in 3:
		var t := 0.213 + 0.287 * i
		var mid := a.lerp(b, t) - U * (t * (1.0 - t) * 0.896)
		var blue := i == int(second)
		var col := (PERI if second else BLUE) if blue else (FLAX if i != 2 else Color("f99875"))
		_pleat(mid, 0.594 if i == 1 else 0.483, 0.958 if blue else (0.374 if i == 2 else 0.661),
			col, CREAM if blue else RED, 0.175)


func roof() -> void:
	# The ground-floor storeroom. Tie the planted sill to the mullions.
	var w := Vector3(0, 1.577, 0.074)
	block(w, Vector3(2.414, 1.872, 0.096), DARK, Basis.IDENTITY, FIR)
	for i in 7:
		var origin := w + R * (i - 3) * 0.326
		block(origin + F * 0.056, Vector3(0.304, 1.767, 0.04), OAK.lerp(ASH, 0.51 + 0.25 * sin(i * 4.61)), Basis.IDENTITY, FIR)
	for side: float in [-1.0, 1.0]:
		var sash := w + Vector3(side * 0.851, -0.041, 0.113)
		block(sash, Vector3(0.522, 1.34, 0.062), LAC)
		for i in 2:
			for j in 4:
				var q := sash + Vector3(0.117 * (i * 2 - 1), 0.298 * (j - 1.5), 0.048)
				block(q, Vector3(0.208, 0.267, 0.016), TEAL.lerp(PEACOCK, 0.16 + 0.17 * j), Basis.IDENTITY, 10, 42)
				block(q, Vector3(0.007, 0.303, 0.019), EDGING, Basis(F, 0.562 * (-1 if i else 1)), BRASS)
		var post := Vector3(1.203 * side, 1.52, 0.13)
		block(post, Vector3(0.104, 2.079, 0.162), LAC)
		beam(post + U * 0.517, post + Vector3(0, 1.0, 0.532), 0.079, OAK, FIR)
		button(post + Vector3(0, -0.218, 0.085), 0.034, GILT)
		# Ring bolts and a pale patch where the old board sat.
		var pin := Vector3(0.324 * side, 2.416, 0.181)
		block(pin, Vector3(0.068, 0.165, 0.053), LAC)
		cord(PackedVector3Array([pin, pin + Vector3(0, -0.022, 0.142), pin + Vector3(0, 0.022, 0.17)]), 0.013, GILT, BRASS)
		button(pin + F * 0.172 + U * 0.022, 0.021, EDGING)
	for j in 3:
		var a := Vector3(0, 1.33 + 0.107 * j, 0.171)
		block(a, Vector3(0.96, 0.092, 0.037), SEA, Basis(R, -0.45))
		block(a + F * 0.024, Vector3(0.915, 0.013, 0.011), PEACOCK)
	block(Vector3(0, 2.204, 0.166), Vector3(0.92, 0.409, 0.018), ROPE.darkened(0.12))
	# A scrap of the baker's blue cloth remains on one ring.
	var tag := Vector3(-0.324, 2.263, 0.289)
	block(tag, Vector3(0.108, 0.264, 0.012), BLUE, Basis(R, -0.08))
	for s: float in [-1.0, 1.0]:
		block(tag + Vector3(0.042 * s, 0, 0.008), Vector3(0.006, 0.261, 0.005), CREAM, Basis(R, -0.08))
	for j in 5:
		var crumb := tag + Vector3(0.01 * (j - 2), 0.021 * (j - 2) - 0.016, 0.016)
		block(crumb, Vector3(0.031, 0.024, 0.006), EDGING, Basis(F, -0.38))
		block(crumb + F * 0.005, Vector3(0.022, 0.006, 0.004), CREAM, Basis(F, 0.38))
	# Sloping tile return with a clear, dry underside for two mud cups.
	block(Vector3(0, 2.614, 0.378), Vector3(2.614, 0.182, 0.768), OAK, Basis.IDENTITY, FIR)
	for i in 16:
		var tile := Vector3((i - 7.5) * 0.166, 2.747, 0.408)
		block(tile, Vector3(0.161, 0.068, 0.871), RED.lerp(ASH, 0.7 + sin(i * 2.6) * 0.2), Basis(R, 0.266))
		beam(tile + Vector3(-0.083, 0.128, -0.418), tile + Vector3(-0.083, -0.102, 0.428), 0.037, ROPE)
	block(Vector3(0, 2.577, 0.766), Vector3(2.696, 0.115, 0.058), LAC)
	block(Vector3(0, 2.53, 0.795), Vector3(2.7, 0.015, 0.028), GILT, Basis.IDENTITY, BRASS)


func hanging() -> void:
	# Her shawl, and little warm pools of colour at the end of a cool lane.
	var line := Vector3(0, 4.278, 0.107)
	swag(line - R * 1.185, line + R * 1.185, 0.185, 0.013, ASH)
	_pleat(line - U * 0.185, 1.011, 1.18, BLUE, EDGING, 0.215)
	for s: float in [-1.0,1.0]:
		button(line + R * s * 1.185, 0.06, GILT)
		_pleat(line + R * 0.79 * s - U * 0.113, 0.335, 0.62, MILK, SEA, 0.097)
		ivy(Vector3(s * 1.352, 4.44, 0.088), 3.43 + 0.242 * s, int(s))
		lamp(Vector3(s * 0.988, 2.217, 0.563), 0.728)
		beam(Vector3(s * 0.988, 2.373, 0.563), Vector3(s * 0.988, 2.595, 0.563), 0.021, IRON)
		ivy(Vector3(s * 1.231, 2.561, 0.652), 0.859 + (s + 1) * 0.09, int(s))


func boxes() -> void:
	for j in 3:
		var p := Vector3((j - 1) * 0.81, 1.072, 0.315)
		block(p, Vector3(0.774, 0.182, 0.257), SEA)
		for d in [-0.086, 0.081]:
			block(p + U * d + F * 0.113, Vector3(0.785, 0.029, 0.071), GILT, Basis.IDENTITY, BRASS)
		for i in 3:
			var plant := p + Vector3((i - 1) * 0.251, 0.088, 0.015)
			flowers(plant, 0.586, (i + 4 * j) * 13, [ROSE, CREAM, RAMBLER][(i + j) % 3])
		ivy(p + F * 0.089, 0.343 + 0.137 * sin(j * 1.47), j)
