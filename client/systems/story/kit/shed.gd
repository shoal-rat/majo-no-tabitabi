extends "res://systems/story/kit/wares.gd"
## The tool shed of the wind lesson (placed by mages_beats.gd), the bottle on its ridge: fieldstone, timber and limewash, a
## tiled roof, what a farm hangs on its walls. Origin on the ground, door to +z, the pupils stand behind it (-z).
##   Shed.model() | bottle() | cork() → ArrayMesh, built once

const BEAM := Color("5f4339")
const LIMEWASH := [Color("b7a88f"), Color("e2d4b8"), Color("f3e8d0")]      # damp or under the eaves, plain, in the open
const TILES := [Color("b4583f"), Color("c56f4e"), Color("a24c3d"), Color("d0825c"), Color("8f4a42"), Color("bb6344")]
const FIELD := [Color("9f988d"), Color("b7b0a2"), Color("88847e"), Color("aa9d8b")]
const PITCH := 0.62
const TOP := 3.115                 # where the two slopes meet; the ridge tiles reach 3.16, the bottle's foot
const DOWN := 1.64                 # length of a slope
const COURSES := 8
const ACROSS := 16


static func model() -> ArrayMesh:
	return _once("shed", func(): return new()._shed())


static func bottle() -> ArrayMesh:
	return _once("shed_bottle", func(): return new()._glass())


static func cork() -> ArrayMesh:
	return _once("shed_cork", func(): return new()._cork())


func _shed() -> ArrayMesh:
	_footing()
	var walls := _p.size()
	for s: float in [1.0, -1.0]:
		_limewash(Vector3(-1.6 * s, 0.28, 1.2 * s), Vector3(3.2 * s, 0, 0), Vector3(0, 1.97, 0), 8, 5, 3.0 + s)
		_limewash(Vector3(1.6 * s, 0.28, 1.2 * s), Vector3(0, 0, -2.4 * s), Vector3(0, 1.97, 0), 6, 5, 7.0 + s)
		var g := Vector3(1.6 * s, 0, 0)                                                 # the gable over it
		var rows := []
		var cols := []
		for j in 4:
			var t := j / 3.0
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			for i in 5:
				row.append(g + Vector3(0, 2.24 + 0.82 * t, (0.5 - i / 4.0) * 2.4 * s * (1.0 - t)))
				tone.append((LIMEWASH[1] as Color).lerp(LIMEWASH[0], 0.35 + 0.5 * t))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
	unlined(walls)
	_timber()
	_door()
	_shutters()
	_behind()
	_logs()
	_roof()
	return build()


## A wall of lime over straw, `o` its foot seen from outside at the left: patches, a damp foot, the eaves' shade.
func _limewash(o: Vector3, x: Vector3, y: Vector3, nx: int, ny: int, seed: float) -> void:
	var rows := []
	var cols := []
	for j in ny + 1:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in nx + 1:
			var u := float(i) / nx
			var v := float(j) / ny
			row.append(o + x * u + y * v)
			var patch := _mark(Vector3(i, j, seed))
			var c := (LIMEWASH[1] as Color).lerp(LIMEWASH[2], 0.75 * patch)
			c = c.lerp(LIMEWASH[0], clampf(0.85 - v * 4.5, 0.0, 1.0) * (0.55 + 0.45 * patch))
			tone.append(c.lerp((LIMEWASH[0] as Color).darkened(0.20), smoothstep(0.80, 1.0, v) * 0.8))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)


## Fieldstones, their feet in the earth.
func _footing() -> void:
	var k := 0
	for side in 4:
		var long := 3.44 if side % 2 == 0 else 2.24
		var frame := Basis(U, side * PI * 0.5)
		var x := -long * 0.5
		while x < long * 0.5 - 0.02:
			var w := minf(lerpf(0.30, 0.58, _mark(Vector3(k, 1, side))), long * 0.5 - x)
			if long * 0.5 - x - w < 0.16:
				w = long * 0.5 - x
			var high := lerpf(0.50, 0.56, _mark(Vector3(k, 2, side)))
			plate(frame * Vector3(x + w * 0.5, high - 0.51, (1.30 if side % 2 == 0 else 1.70) - 0.12 + 0.03 * _mark(Vector3(k, 3, side))), Vector3(w - 0.012, high, 0.25),
				(FIELD[k * 3 % 4] as Color).darkened(0.10 * _mark(Vector3(k, 4, side))), frame, 0.030, BASE)
			x += w
			k += 1


func _timber() -> void:
	for x: float in [-1.56, 1.56]:
		for z: float in [-1.16, 1.16]:
			board(Vector3(x, 1.265, z), Vector3(0.175, 1.96, 0.175), BEAM, Basis.IDENTITY, 0.018)
	for s: float in [-1.0, 1.0]:
		var long := Basis(U, 0.0 if s > 0.0 else PI)                                      # the long walls, the gable walls: +z looks out
		var gable := Basis(U, s * PI * 0.5)
		plate(Vector3(0, 2.195, s * 1.205), Vector3(3.36, 0.150, 0.110), BEAM.lightened(0.05), long, 0.014)
		plate(Vector3(0, 0.355, s * 1.205), Vector3(2.98, 0.120, 0.080), BEAM.darkened(0.08), long, 0.012)
		plate(Vector3(s * 1.605, 0.355, 0), Vector3(2.18, 0.120, 0.080), BEAM.darkened(0.08), gable, 0.012)
		plate(Vector3(s * 1.610, 2.230, 0), Vector3(2.40, 0.150, 0.095), BEAM.lightened(0.04), gable, 0.014)
		plate(Vector3(s * 1.605, 1.265, 0), Vector3(0.120, 1.72, 0.075), BEAM, gable, 0.012)
		plate(Vector3(s * 1.605, 2.660, 0), Vector3(0.110, 0.74, 0.075), BEAM, gable, 0.012)
		for k: float in [-1.0, 1.0]:                                                   # braces: up to the plate, up to the ridge
			plate(Vector3(s * 1.600, 1.905, k * 0.42), Vector3(0.095, 0.92, 0.060), BEAM.lightened(0.03), gable * Basis(F, k * s * 1.02), 0.010)
			plate(Vector3(s * 1.600, 2.500, k * 0.38), Vector3(0.085, 0.62, 0.060), BEAM.lightened(0.03), gable * Basis(F, k * s * 1.02), 0.010)


## Planks on iron straps, a ring to pull, a flat stone before it.
func _door() -> void:
	for x: float in [0.170, 1.230]:
		plate(Vector3(x, 1.265, 1.215), Vector3(0.110, 1.72, 0.090), BEAM, Basis.IDENTITY, 0.012)
	plate(Vector3(0.70, 2.010, 1.220), Vector3(1.16, 0.110, 0.100), BEAM.lightened(0.06), Basis.IDENTITY, 0.014)
	for i in 5:
		plate(Vector3(0.324 + i * 0.188, 1.155, 1.222 + 0.004 * (i % 2)), Vector3(0.183, 1.60, 0.045), PLANK.lerp(PLANK_OLD, [0.2, 0.7, 0.0, 0.5, 0.9][i]), Basis.IDENTITY, 0.008)
	for y: float in [0.62, 1.68]:
		plate(Vector3(0.62, y, 1.252), Vector3(0.70, 0.052, 0.014), IRON_MID, Basis.IDENTITY, 0.004, BASE)
		plate(Vector3(0.985, y, 1.252), Vector3(0.060, 0.060, 0.014), IRON_MID, Basis(F, PI * 0.25), 0.004, BASE)
	hoop(Vector3(1.02, 1.13, 1.268), 0.052, 0.009, IRON_LIT, Basis(R, PI * 0.5 - 0.2), 12, BASE)
	bead(Vector3(1.02, 1.185, 1.262), 0.018, 0.016, IRON_MID)
	board(Vector3(0.70, 0.045, 1.500), Vector3(1.06, 0.130, 0.40), (FIELD[1] as Color).lightened(0.05), Basis(U, 0.03), 0.030, BASE)


## A small barred window between two open shutters.
func _shutters() -> void:
	var c := Vector3(-0.75, 1.45, 1.205)
	face(c + Vector3(-0.30, -0.24, 0.008), c + Vector3(0.30, -0.24, 0.008), c + Vector3(0.30, 0.24, 0.008), c + Vector3(-0.30, 0.24, 0.008), Color("2f3a4c"))
	unlined(_p.size() - 4)
	for q: Array in [[-0.10, 0.10], [0.13, 0.045]]:                                    # the sky in it
		face(c + Vector3(float(q[0]) - float(q[1]) - 0.08, -0.22, 0.010), c + Vector3(float(q[0]) + float(q[1]) - 0.08, -0.22, 0.010), c + Vector3(float(q[0]) + float(q[1]) + 0.08, 0.22, 0.010),
			c + Vector3(float(q[0]) - float(q[1]) + 0.08, 0.22, 0.010), Color("7f9cb8"))
		unlined(_p.size() - 4)
	for s: float in [-1.0, 1.0]:
		plate(c + Vector3(s * 0.315, 0, 0.018), Vector3(0.055, 0.60, 0.060), BEAM.lightened(0.08), Basis.IDENTITY, 0.010)
		plate(c + Vector3(0, s * 0.265, 0.018), Vector3(0.66, 0.055, 0.060), BEAM.lightened(0.08), Basis.IDENTITY, 0.010)
		for i in 3:
			plate(c + Vector3(s * (0.415 + i * 0.098), 0.0, 0.028), Vector3(0.095, 0.58 - 0.006 * (i % 2), 0.026), Color("557a72").lerp(Color("7b9c8e"), [0.2, 0.75, 0.4][i]), Basis.IDENTITY, 0.006, BRUSH)
		for y: float in [-0.19, 0.19]:
			plate(c + Vector3(s * 0.513, y, 0.048), Vector3(0.27, 0.050, 0.018), Color("486b64"), Basis.IDENTITY, 0.005, BRUSH)
	plate(c + Vector3(0, 0, 0.018), Vector3(0.026, 0.48, 0.030), BEAM.lightened(0.05), Basis.IDENTITY, 0.006)
	plate(c + Vector3(0, 0, 0.018), Vector3(0.60, 0.026, 0.030), BEAM.lightened(0.05), Basis.IDENTITY, 0.006)
	board(c + Vector3(0, -0.315, 0.070), Vector3(0.80, 0.045, 0.190), BEAM.lightened(0.12), Basis.IDENTITY, 0.012)


## The wall the pupils see: three bays with braces, a ladder on two pegs, a rake and a hay fork, a horseshoe.
func _behind() -> void:
	for x: float in [-0.54, 0.54]:
		plate(Vector3(x, 1.265, -1.205), Vector3(0.125, 1.72, 0.080), BEAM, Basis(U, PI), 0.012)
	for s: float in [-1.0, 1.0]:
		plate(Vector3(s * 1.03, 1.230, -1.200), Vector3(0.86, 0.105, 0.070), BEAM.lightened(0.04), Basis(U, PI), 0.012)
		plate(Vector3(s * 1.03, 0.800, -1.196), Vector3(0.095, 1.06, 0.060), BEAM.lightened(0.02), Basis(U, PI) * Basis(F, -s * 0.76), 0.010)
	plate(Vector3(0, 1.560, -1.200), Vector3(0.96, 0.105, 0.070), BEAM.lightened(0.04), Basis(U, PI), 0.012)
	var ladder := _p.size()
	for s: float in [-1.0, 1.0]:
		board(Vector3(0, s * 0.165, 0), Vector3(2.50, 0.062, 0.040), Color("a8825a"), Basis.IDENTITY, 0.012)
	for i in 8:
		cord(PackedVector3Array([Vector3(-1.10 + i * 0.315, -0.165, 0), Vector3(-1.10 + i * 0.315, 0.165, 0)]), 0.017, Color("bd9668"), BASE, 6)
	place(ladder, Transform3D(Basis(F, 0.018), Vector3(-0.10, 1.880, -1.300)))
	for x: float in [-0.95, 0.80]:
		board(Vector3(x, 1.700, -1.290), Vector3(0.045, 0.050, 0.20), BEAM.darkened(0.1), Basis(R, -0.25), 0.008)
	for q: Array in [[-0.16, 0.10, true], [0.24, -0.09, false]]:                       # two long handles against the wall
		var tool := _p.size()
		cord(PackedVector3Array([Vector3(0, 0, 0), Vector3(0.006, 0.7, 0), Vector3(0, 1.42, 0)]), 0.015, Color("b08a5c"), BASE, 6)
		if q[2]:
			board(Vector3(0, 1.435, 0), Vector3(0.40, 0.038, 0.034), Color("9a744a"), Basis.IDENTITY, 0.008)
			for i in 8:
				cord(PackedVector3Array([Vector3(-0.175 + i * 0.05, 1.42, 0.0), Vector3(-0.175 + i * 0.05, 1.365, -0.035)]), 0.006, Color("caa878"), BASE, 4)
		else:
			for k: float in [-1.0, 0.0, 1.0]:
				cord(PackedVector3Array([Vector3(0, 1.40, 0), Vector3(k * 0.075, 1.46, 0), Vector3(k * 0.080, 1.68 if k == 0.0 else 1.66, -0.02)]), 0.008, IRON_MID, BASE, 5)
		place(tool, Transform3D(Basis(F, float(q[1])) * Basis(R, 0.10), Vector3(float(q[0]), 0.06, -1.420)))
	var shoe := PackedVector3Array()
	for i in 10:
		var a := lerpf(0.55, TAU - 0.55, i / 9.0)
		shoe.append(Vector3(sin(a) * 0.058, 1.560 - cos(a) * 0.068 + 0.006, -1.245))
	cord(shoe, 0.010, IRON_LIT, BASE, 5)


## Firewood against the side: bark outside, rings on the sawn ends.
func _logs() -> void:
	var k := 0
	for row in 4:
		for i in 4 - row:
			var r := 0.098 + 0.018 * _mark(Vector3(k, row, 5))
			var at := Vector3(-2.52 + row * 0.115 + i * 0.228, 0.105 + row * 0.182, -0.32 + 0.10 * (_mark(Vector3(k, row, 6)) - 0.5))
			var frame := Basis(U, 0.05 * (_mark(Vector3(k, row, 7)) - 0.5)) * Basis(R, PI * 0.5)
			var bark := Color("6e5342").lerp(Color("93745a"), _mark(Vector3(k, row, 8)))
			var wood := Color("d6b182").lerp(Color("c29562"), _mark(Vector3(k, row, 9)))
			turn(at, PackedVector2Array([Vector2(0.001, -0.552), Vector2(r * 0.84, -0.550), Vector2(r, -0.538), Vector2(r, 0.538), Vector2(r * 0.84, 0.550), Vector2(0.001, 0.552)]),
				[wood.darkened(0.30), wood, bark.darkened(0.2), bark, wood, wood.darkened(0.30)], 8, frame)
			k += 1


## Beaver-tail tiles, course over course, each its own firing; round tiles over the ridge, boards along the gables.
func _roof() -> void:
	for s: float in [1.0, -1.0]:
		var down := Vector3(0, -sin(PITCH), s * cos(PITCH))
		var out := Vector3(0, cos(PITCH), s * sin(PITCH))
		var apex := Vector3(0, TOP, 0)
		var under := _p.size()
		block(apex + down * (DOWN * 0.5) - out * 0.022, Vector3(3.62, 0.030, DOWN - 0.04), PLANK_OLD.darkened(0.25), Basis(R, s * PITCH))
		for i in 7:                                                                    # the rafters' ends
			block(apex + down * 1.42 - out * 0.075 + R * (-1.68 + i * 0.56), Vector3(0.075, 0.085, 0.40), BEAM, Basis(R, s * PITCH))
		unlined(under)
		var first := _p.size()
		var w := 3.72 / ACROSS
		for j in COURSES:
			var v1 := DOWN + 0.02 - (COURSES - 1 - j) * (DOWN / COURSES)
			var v0 := maxf(v1 - 0.30, 0.0)
			for i in ACROSS + 1:
				var u0 := maxf(-1.86 + (i - 0.5 * (j % 2)) * w, -1.86)
				var u1 := minf(-1.86 + (i + 1 - 0.5 * (j % 2)) * w, 1.86)
				if u1 - u0 < 0.03:
					continue
				var luck := _mark(Vector3(i, j, s * 3.0))
				var tone: Color = (TILES[int(luck * 5.99)] as Color).lerp(TILES[(i * 5 + j * 3) % 6], 0.35)
				if _mark(Vector3(i, j, 40.0 + s)) > 0.90:
					tone = tone.lerp(MOSS, 0.45)                                               # moss in the lower corners
				var lift := 0.020 + 0.010 * luck
				var g := 0.006
				var a := apex + R * (u0 + g) + down * v0 + out * 0.004
				var b := apex + R * (u1 - g) + down * v0 + out * 0.004
				var c := apex + R * (u1 - g) + down * (v1 - 0.045) + out * lift
				var d := apex + R * (u0 + g) + down * (v1 - 0.045) + out * lift
				var e := c + down * 0.045 - R * (u1 - u0) * 0.27
				var f := d + down * 0.045 + R * (u1 - u0) * 0.27
				if s > 0.0:
					gradient(b, a, d, c, tone.darkened(0.34), tone)
					face(c, d, f, e, tone.lightened(0.07))
					face(e, f, f - out * 0.022, e - out * 0.022, tone.darkened(0.45))
				else:
					gradient(a, b, c, d, tone.darkened(0.34), tone)
					face(d, c, e, f, tone.lightened(0.07))
					face(f, e, e - out * 0.022, f - out * 0.022, tone.darkened(0.45))
		for i in range(first, _p.size()):                                                # ink only where the eaves end
			if (_p[i] - apex).dot(down) < DOWN - 0.03:
				_o[i] = Vector4.ZERO
		for x: float in [-1.87, 1.87]:
			board(apex + down * (DOWN * 0.5 + 0.01) + out * 0.004 + R * x, Vector3(0.042, 0.150, DOWN + 0.05), BEAM.lightened(0.12), Basis(R, s * PITCH), 0.010)
	for i in 11:
		var tone: Color = (TILES[(i * 7 + 2) % 6] as Color).darkened(0.04)
		turn(Vector3(-1.90 + i * 0.345, TOP - 0.047, 0), PackedVector2Array([Vector2(0.074, 0.0), Vector2(0.092, 0.012), Vector2(0.090, 0.345), Vector2(0.066, 0.360)]),
			[tone.darkened(0.45), tone.lightened(0.06), tone.darkened(0.06), tone.darkened(0.40)], 8, Basis(F, -PI * 0.5))


## Blown by hand: a round shoulder, a long neck, a ring at the lip.
func _glass() -> ArrayMesh:
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.001, 0.012), Vector2(0.070, 0.0), Vector2(0.090, 0.010), Vector2(0.099, 0.040), Vector2(0.101, 0.150), Vector2(0.094, 0.205), Vector2(0.072, 0.245), Vector2(0.044, 0.275),
		Vector2(0.034, 0.310), Vector2(0.032, 0.362), Vector2(0.043, 0.368), Vector2(0.043, 0.388), Vector2(0.032, 0.392)]), Color.WHITE, 20)
	return build()


func _cork() -> ArrayMesh:
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.026, 0.350), Vector2(0.030, 0.400), Vector2(0.028, 0.428), Vector2(0.001, 0.432)]), [Color("8c6540"), Color("b98a5a"), Color("cfa473"), Color("d8b183")], 10)
	hoop(Vector3(0, 0.340, 0), 0.036, 0.006, ROPE, Basis.IDENTITY, 12, BASE)
	for s: float in [-1.0, 1.0]:                                                       # the string's two ends
		cord(PackedVector3Array([Vector3(0, 0.340, 0.040), Vector3(s * 0.020, 0.315, 0.052), Vector3(s * 0.030, 0.270, 0.078)]), 0.0045, ROPE, BASE, 4)
	return build()
