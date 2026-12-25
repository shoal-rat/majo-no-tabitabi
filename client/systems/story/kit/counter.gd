extends "res://systems/story/kit/wares.gd"
## The street of the City of Magic, what one stands before in chapter two (placed by ep2_stage.gd): the jeweller's counter with
## its balance, the canteen's price board, the inn's kitchen hatch.
##   Counter.cabinet() | foot() | arm() | pan() | price_board() | hatch() → ArrayMesh, built once
## The balance is in parts because ep2_hands.gd swings it: arm() turns about its own origin, pan() hangs from (0, 0, 0).

const WALNUT := Color("6e4433")
const VELVET := [Color("2a2f63"), Color("444d96"), Color("6f7cc4")]
const FIELDS := [Color("9f8f86"), Color("7f746f"), Color("b3a294")]
const JEWELS := [Color("d8405a"), Color("3f9ad8"), Color("58b46a"), Color("e8b23c"), Color("a86ad8")]


static func cabinet() -> ArrayMesh:
	return _once("cabinet", func(): return new()._cabinet())


static func foot() -> ArrayMesh:
	return _once("balance_foot", func(): return new()._foot())


static func arm() -> ArrayMesh:
	return _once("balance_arm", func(): return new()._arm())


static func pan() -> ArrayMesh:
	return _once("balance_pan", func(): return new()._pan())


static func price_board() -> ArrayMesh:
	return _once("price_board", func(): return new()._price_board())


static func hatch() -> ArrayMesh:
	return _once("kitchen_hatch", func(): return new()._hatch())


## 0.90 x 0.95 x 0.60: a panelled cabinet on a plinth, velvet with a gold fringe over its top, a tray of rings and stones.
func _cabinet() -> ArrayMesh:
	board(Vector3(0, 0.050, 0), Vector3(0.92, 0.100, 0.62), WALNUT.darkened(0.25), Basis.IDENTITY, 0.012)
	block(Vector3(0, 0.50, 0), Vector3(0.82, 0.82, 0.52), WALNUT.darkened(0.22))
	for sx: float in [-1.0, 1.0]:                                                      # corner posts
		for sz: float in [-1.0, 1.0]:
			board(Vector3(sx * 0.415, 0.505, sz * 0.265), Vector3(0.060, 0.83, 0.060), WALNUT.lightened(0.05), Basis.IDENTITY, 0.012)
	for side in 4:                                                                     # rails, with raised panels between them
		var frame := Basis(U, side * PI * 0.5)
		var broad := side % 2 == 0
		for y: float in [0.135, 0.525, 0.880]:
			plate(frame * Vector3(0, y, 0.268 if broad else 0.418), Vector3(0.78 if broad else 0.48, 0.052, 0.030), WALNUT, frame, 0.008)
		for k in 2:
			var y: float = [0.330, 0.703][k]
			var high: float = [0.300, 0.262][k]
			if not broad:
				plate(frame * Vector3(0, y, 0.416), Vector3(0.40, high, 0.022), WALNUT.lightened(0.10), frame, 0.012)
				continue
			for x: float in [-0.195, 0.195]:
				plate(frame * Vector3(x, y, 0.266), Vector3(0.325, high, 0.022), WALNUT.lightened(0.12), frame, 0.012)
				plate(frame * Vector3(x, y, 0.279), Vector3(0.022, 0.022, 0.010), GILT, frame * Basis(F, PI * 0.25), 0.004, BRASS)
			plate(frame * Vector3(0, y, 0.270), Vector3(0.030, high + 0.04, 0.026), WALNUT, frame, 0.006)
	board(Vector3(0, 0.922, 0), Vector3(0.93, 0.040, 0.63), WALNUT.lightened(0.08), Basis.IDENTITY, 0.014)
	shade(0, func(p: Vector3): return 0.50 + 0.50 * smoothstep(0.0, 0.42, p.y))
	for s: float in [1.0, -1.0]:                                                       # the cloth hangs over front and back
		var rows := []
		var cols := []
		for q: Array in [[0.0, 0.946, 0.0], [0.312, 0.944, 0.10], [0.326, 0.915, 0.45], [0.330, 0.850, 1.0], [0.332, 0.774, 1.0], [0.333, 0.762, 1.0]]:
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			for i in 21:
				var u := i / 10.0 - 1.0
				var fold := (cos(u * 17.0) * 0.6 + cos(u * 11.0 + 1.0) * 0.4) * float(q[2])
				var y := float(q[1]) - (0.045 * (1.0 - u * u) if float(q[2]) >= 1.0 else 0.0)
				row.append(Vector3(u * 0.385, y, s * (float(q[0]) + 0.008 * fold + 0.004 * float(q[2]))))
				tone.append((VELVET[0] as Color).lerp(VELVET[1], clampf(0.55 + 0.45 * fold, 0.0, 1.0)).lerp(VELVET[2], 0.35 * maxf(fold, 0.0)) if float(q[1]) > 0.78 or float(q[2]) < 1.0 else GILT.darkened(0.12))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
		for i in 22:                                                                     # its fringe
			var u := (i + 0.5) / 11.0 - 1.0
			var at := Vector3(u * 0.385, 0.762 - 0.045 * (1.0 - u * u), s * 0.340)
			face(at - R * 0.011, at + R * 0.011, at + R * 0.007 - U * 0.034, at - R * 0.007 - U * 0.034, GILT.lightened(0.10 * (i % 2)))
	_tray(Vector3(0.265, 0.949, 0.10))
	return build()


## A flat tray lined with pale silk: five rings in a row, loose stones before them.
func _tray(c: Vector3) -> void:
	var first := _p.size()
	board(Vector3(0, 0.006, 0), Vector3(0.250, 0.012, 0.200), WALNUT.lightened(0.10), Basis.IDENTITY, 0.004)
	board(Vector3(0, 0.0135, 0), Vector3(0.226, 0.006, 0.176), Color("efe3dc"), Basis.IDENTITY, 0.002, BASE)
	for s: float in [-1.0, 1.0]:
		board(Vector3(0, 0.017, s * 0.094), Vector3(0.250, 0.018, 0.012), GILT, Basis.IDENTITY, 0.004, BRASS)
		board(Vector3(s * 0.119, 0.017, 0), Vector3(0.012, 0.018, 0.180), GILT, Basis.IDENTITY, 0.004, BRASS)
	for k in 5:
		var at := Vector3(-0.084 + k * 0.042, 0.026, -0.045)
		hoop(at, 0.0115, 0.0030, GILT, Basis(R, PI * 0.5 - 0.35), 7)
		_gem(at + Vector3(0, 0.013, -0.005), 0.0085, JEWELS[k])
	for k in 6:
		_gem(Vector3(-0.080 + 0.031 * k, 0.022, 0.028 + 0.022 * sin(k * 2.4)), 0.0085 + 0.003 * sin(k * 1.9), JEWELS[(k * 2 + 1) % 5])
	place(first, Transform3D(Basis(U, 0.12), c))


## A cut stone: table, crown and point, each facet its own light.
func _gem(c: Vector3, r: float, col: Color) -> void:
	for i in 6:
		var a := radial(TAU * i / 6.0)
		var b := radial(TAU * (i + 1) / 6.0)
		var lit := 0.35 * sin(i * 2.1 + r * 900.0)
		face(c + U * r * 0.55, c + b * r * 0.55 + U * r * 0.50, c + a * r * 0.55 + U * r * 0.50, c + U * r * 0.55, col.lightened(0.45))
		face(c + a * r * 0.55 + U * r * 0.50, c + b * r * 0.55 + U * r * 0.50, c + b * r, c + a * r, col.lightened(maxf(lit, 0.0)).darkened(maxf(-lit, 0.0)))
		face(c + a * r, c + b * r, c - U * r * 0.8, c - U * r * 0.8, col.darkened(0.30 + 0.2 * lit))


## The balance's stand from the counter's top (y 0.95) to the knife edge at y 1.50.
func _foot() -> ArrayMesh:
	turn(Vector3(0, 0.948, 0), PackedVector2Array([Vector2(0.118, 0.0), Vector2(0.122, 0.010), Vector2(0.104, 0.020), Vector2(0.086, 0.032), Vector2(0.045, 0.042), Vector2(0.026, 0.066), Vector2(0.034, 0.086),
		Vector2(0.020, 0.104), Vector2(0.014, 0.150)]), [GILT.darkened(0.25), GILT, GILT.lightened(0.18), GILT, GILT.darkened(0.12), GILT, GILT.lightened(0.18), GILT, GILT], 16, Basis.IDENTITY, BRASS)
	turn(Vector3(0, 0.948, 0), PackedVector2Array([Vector2(0.014, 0.150), Vector2(0.012, 0.300), Vector2(0.021, 0.318), Vector2(0.021, 0.334), Vector2(0.012, 0.350), Vector2(0.011, 0.520), Vector2(0.019, 0.534),
		Vector2(0.022, 0.552), Vector2(0.013, 0.572), Vector2(0.019, 0.590), Vector2(0.001, 0.612)]), GILT, 12, Basis.IDENTITY, BRASS)
	for s: float in [-1.0, 1.0]:                                                       # two scrolls under the edge
		var path := PackedVector3Array()
		for i in 12:
			var t := i / 11.0
			var a := lerpf(-PI * 0.5, PI * 1.6, t)
			path.append(Vector3(s * (0.012 + 0.030 * (1.0 - 0.45 * t) * (1.0 + sin(a)) * 0.9), 1.380 + 0.034 * (1.0 - 0.4 * t) * cos(a + PI) + 0.03 * t, 0))
		cord(path, 0.0042, GILT, BRASS, 5)
	var plate := _p.size()                                                             # the arc the pointer runs over
	for i in 8:
		var a := lerpf(-0.42, 0.42, i / 8.0)
		var b := lerpf(-0.42, 0.42, (i + 1) / 8.0)
		face(Vector3(sin(a) * 0.150, 1.50 - cos(a) * 0.150, 0.010), Vector3(sin(b) * 0.150, 1.50 - cos(b) * 0.150, 0.010), Vector3(sin(b) * 0.182, 1.50 - cos(b) * 0.182, 0.010),
			Vector3(sin(a) * 0.182, 1.50 - cos(a) * 0.182, 0.010), Color("f0e4c4").darkened(0.18 * (i % 2)))
	unlined(plate)
	return build()


## The beam, 0.60 from hook to hook, bowed like a bird's wings, its pointer hanging down.
func _arm() -> ArrayMesh:
	for s: float in [-1.0, 1.0]:
		var rows := []
		var cols := []
		for i in 9:
			var t := i / 8.0
			var mid := Vector3(s * 0.300 * t, 0.020 * sin(t * PI) - 0.004 * t, 0)
			var h := lerpf(0.026, 0.008, t)
			rows.append(PackedVector3Array([mid + U * h, mid + F * 0.009, mid - U * h, mid - F * 0.009, mid + U * h]))
			cols.append(PackedColorArray([GILT.lightened(0.22), GILT, GILT.darkened(0.25), GILT, GILT.lightened(0.22)]))
		sheet(rows, cols, BRASS, true)
		bead(Vector3(s * 0.300, 0.004, 0), 0.012, 0.012, GILT, BRASS)
	turn(Vector3(0, -0.006, 0), PackedVector2Array([Vector2(0.001, -0.020), Vector2(0.024, -0.006), Vector2(0.024, 0.006), Vector2(0.001, 0.020)]), GILT.lightened(0.1), 12, Basis(R, PI * 0.5), BRASS)
	face(Vector3(-0.0055, -0.010, 0.016), Vector3(0.0055, -0.010, 0.016), Vector3(0.0008, -0.168, 0.016), Vector3(-0.0008, -0.168, 0.016), Color("7c2f33"))
	return build()


## A shallow bowl on three chains, its rim 0.27 under the hook.
func _pan() -> ArrayMesh:
	turn(Vector3(0, -0.302, 0), PackedVector2Array([Vector2(0.001, 0.0), Vector2(0.060, 0.002), Vector2(0.102, 0.010), Vector2(0.128, 0.024), Vector2(0.132, 0.028), Vector2(0.126, 0.028), Vector2(0.100, 0.015),
		Vector2(0.055, 0.007), Vector2(0.001, 0.006)]), [GILT.darkened(0.3), GILT.darkened(0.2), GILT.darkened(0.05), GILT, GILT.lightened(0.3), GILT.lightened(0.15), GILT, GILT.darkened(0.06), GILT.darkened(0.1)], 20, Basis.IDENTITY, BRASS)
	for k in 3:
		var a := radial(TAU * k / 3.0 + 0.5) * 0.126 - U * 0.275
		cord(PackedVector3Array([a, a.lerp(Vector3.ZERO, 0.5) + a * Vector3(1, 0, 1) * 0.05, Vector3(0, -0.008, 0)]), 0.0022, GILT.darkened(0.1), BRASS, 4)
	bead(Vector3(0, -0.006, 0), 0.008, 0.012, GILT, BRASS)
	return build()


## 1.2 x 1.6: a slate in a gabled frame on two posts, the day's dishes and their prices in chalk, a sprig over it.
func _price_board() -> ArrayMesh:
	for s: float in [-1.0, 1.0]:
		board(Vector3(s * 0.58, 0.82, 0), Vector3(0.070, 1.64, 0.070), WALNUT, Basis.IDENTITY, 0.012)
		board(Vector3(s * 0.58, 0.045, 0), Vector3(0.090, 0.070, 0.42), WALNUT.darkened(0.12), Basis.IDENTITY, 0.012)
		board(Vector3(s * 0.33, 1.735, 0), Vector3(0.74, 0.056, 0.13), WALNUT.lightened(0.08), Basis(F, -s * 0.22), 0.010)
	board(Vector3(0, 1.625, 0), Vector3(1.12, 0.062, 0.055), WALNUT, Basis.IDENTITY, 0.010)
	board(Vector3(0, 0.665, 0), Vector3(1.12, 0.062, 0.055), WALNUT, Basis.IDENTITY, 0.010)
	board(Vector3(0, 1.145, 0.0), Vector3(1.10, 0.92, 0.026), Color("39474a"), Basis.IDENTITY, 0.004, BRUSH)
	shade(0, func(p: Vector3): return 0.55 + 0.45 * smoothstep(0.0, 0.4, p.y))
	var chalk := _p.size()
	for i in 7:
		var y := 1.500 - i * 0.118
		_stroke(-0.485, y, 0.24 if i == 0 else 0.44 + 0.10 * sin(i * 2.3), 0.030 if i == 0 else 0.020, Color("f4ead0") if i else Color("ffd98c"), i + 3)
		if i:
			_stroke(0.330, y, 0.13, 0.020, Color("ffd98c"), i + 11)
	for q: Array in [[-0.03, 1.500, 0.055], [0.07, 1.505, 0.040]]:                       # a bowl and its steam, drawn
		cord(PackedVector3Array([Vector3(float(q[0]) + 0.20, float(q[1]) - 0.02, 0.016), Vector3(float(q[0]) + 0.20 + float(q[2]) * 0.4, float(q[1]) + 0.02, 0.016), Vector3(float(q[0]) + 0.20, float(q[1]) + 0.05, 0.016)]), 0.004, Color("f4ead0"), BASE, 3)
	place(chalk, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.007)))
	unlined(chalk)
	for k in 7:
		frond(Vector3(0.02 * sin(k * 2.0), 1.80 - 0.004 * k, 0.050), Vector3(sin((k - 3) * 0.62) * 0.105, 0.030 + 0.045 * cos((k - 3) * 0.7), 0.030), 0.020, BLADE.lightened(0.06 * (k % 3)), 0.25, F)
	marigold(Vector3(-0.030, 1.815, 0.085), Vector3(-0.3, 0.3, 1).normalized(), 0.040, 0.3)
	poppy(Vector3(0.045, 1.825, 0.080), Vector3(0.35, 0.4, 1).normalized(), 0.046, 1.2, 0.9)
	return build()


## The inn's kitchen hatch, 1.44 wide, its sill at y 1.05: the wall is the plane z = 0, the street +z. Behind the frame, no
## deeper than a hand, the kitchen: a stove's mouth, a shelf of jars, copper pans on their hooks, a lamp; three mugs to take.
func _hatch() -> ArrayMesh:
	var w := 0.60
	var rows := []
	var cols := []
	for j in 5:                                                                        # the room's far wall, warm where the lamp hangs
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 7:
			var q := Vector2(lerpf(-w, w, i / 6.0), lerpf(1.09, 2.10, j / 4.0))
			row.append(Vector3(q.x, q.y, 0.012))
			var lit := clampf(1.15 - Vector2(q.x - 0.10, (q.y - 1.86) * 1.2).length() * 1.7, 0.0, 1.0)
			tone.append(Color("5a3b34").lerp(Color("e9a860"), lit))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	unlined(0)
	var stove := _p.size()                                                             # the oven's arch and its fire
	for i in 9:
		var a := lerpf(-0.15, PI + 0.15, i / 8.0)
		block(Vector3(-0.36 + cos(a) * 0.155, 1.235 + sin(a) * 0.150, 0.026), Vector3(0.052, 0.050, 0.030), (FIELDS[i % 3] as Color), Basis(F, a))
	face(Vector3(-0.485, 1.095, 0.018), Vector3(-0.235, 1.095, 0.018), Vector3(-0.265, 1.33, 0.018), Vector3(-0.455, 1.33, 0.018), Color("3a1f22"))
	for q: Array in [[-0.41, 0.150, 0.042], [-0.35, 0.200, 0.048], [-0.30, 0.130, 0.038]]:
		gradient(Vector3(float(q[0]) - float(q[2]), 1.10, 0.022), Vector3(float(q[0]) + float(q[2]), 1.10, 0.022), Vector3(float(q[0]) + 0.006, 1.10 + float(q[1]), 0.022), Vector3(float(q[0]) - 0.006, 1.10 + float(q[1]), 0.022),
			Color("ffd070"), Color("f2702e"), LAMP)
	unlined(stove)
	plate(Vector3(0.24, 1.445, 0.045), Vector3(0.66, 0.028, 0.080), WALNUT.lightened(0.18), Basis.IDENTITY, 0.006)
	for k in 6:                                                                        # jars, bottles
		var at := Vector3(-0.02 + k * 0.105, 1.459, 0.052)
		var tint: Color = [CREAM, Color("7fa39a"), Color("c9774f"), CREAM.darkened(0.12), Color("8c6b9c"), Color("b9a14e")][k]
		var h: float = [0.105, 0.150, 0.090, 0.120, 0.160, 0.085][k]
		turn(at, PackedVector2Array([Vector2(0.024, 0.0), Vector2(0.034, h * 0.30), Vector2(0.032, h * 0.62), Vector2(0.018, h * 0.82), Vector2(0.021, h), Vector2(0.001, h + 0.004)]),
			[tint.darkened(0.25), tint, tint.lightened(0.08), tint.darkened(0.05), WALNUT.lightened(0.2), WALNUT.lightened(0.3)], 8)
	cord(PackedVector3Array([Vector3(-w, 2.015, 0.055), Vector3(w, 2.015, 0.055)]), 0.007, IRON_MID, BASE, 5)
	for q: Array in [[-0.42, 0.085], [-0.21, 0.066], [0.36, 0.076], [0.51, 0.058]]:      # pans, their bottoms to us
		var x := float(q[0])
		var r := float(q[1])
		cord(PackedVector3Array([Vector3(x, 2.012, 0.060), Vector3(x, 1.900, 0.060)]), 0.007, IRON_LOW, BASE, 4)
		turn(Vector3(x, 1.900 - r, 0.048), PackedVector2Array([Vector2(r, 0.0), Vector2(r * 1.02, 0.014), Vector2(r * 0.88, 0.026), Vector2(0.001, 0.028)]), [Color("8f4a2c"), Color("e09a60"), Color("c8703f"), Color("d98a55")], 12, Basis(R, PI * 0.5), BRASS)
	cord(PackedVector3Array([Vector3(0.10, 2.100, 0.070), Vector3(0.10, 1.955, 0.070)]), 0.004, IRON_LOW, BASE, 4)
	turn(Vector3(0.10, 1.840, 0.070), PackedVector2Array([Vector2(0.020, 0.0), Vector2(0.040, 0.030), Vector2(0.038, 0.080), Vector2(0.018, 0.112)]), GLASS, 8, Basis.IDENTITY, LAMP)
	turn(Vector3(0.10, 1.950, 0.070), PackedVector2Array([Vector2(0.056, -0.020), Vector2(0.040, 0.006), Vector2(0.008, 0.022)]), IRON_MID, 8)
	for s: float in [-1.0, 1.0]:                                                       # the frame
		plate(Vector3(s * 0.655, 1.590, 0.060), Vector3(0.115, 1.06, 0.120), WALNUT.lightened(0.10), Basis.IDENTITY, 0.014)
		board(Vector3(s * 0.52, 0.915, 0.150), Vector3(0.060, 0.075, 0.330), WALNUT, Basis(R, 0.55), 0.010)      # under the sill
	plate(Vector3(0, 2.150, 0.080), Vector3(1.48, 0.110, 0.160), WALNUT.lightened(0.16), Basis.IDENTITY, 0.016)
	board(Vector3(0, 1.050, 0.250), Vector3(1.44, 0.075, 0.500), WALNUT.lightened(0.20), Basis.IDENTITY, 0.016)
	var swag_rows := []                                                                # a checked valance under the lintel
	var swag_cols := []
	for j in 3:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 29:
			var u := i / 28.0
			var drop := (0.105 + 0.030 * absf(sin(u * PI * 7.0))) * j / 2.0
			row.append(Vector3(lerpf(-0.60, 0.60, u), 2.100 - drop, 0.128 + 0.010 * sin(u * PI * 14.0) * j * 0.5))
			tone.append(Color("3f6fa0") if (i / 2) % 2 == 0 else Color("f3ead6"))
		swag_rows.append(row)
		swag_cols.append(tone)
	sheet(swag_rows, swag_cols)
	for k in 3:                                                                        # three mugs, their ears to the right hand
		_mug(Vector3(-0.40 + k * 0.40, 1.0875, 0.260), 0.5 + 0.5 * k, [CREAM, Color("8fb0bd"), Color("d69a74")][k])
	return build()


func _mug(c: Vector3, yaw: float, tint: Color) -> void:
	turn(c, PackedVector2Array([Vector2(0.026, 0.0), Vector2(0.036, 0.004), Vector2(0.041, 0.024), Vector2(0.040, 0.062), Vector2(0.044, 0.080), Vector2(0.038, 0.080), Vector2(0.036, 0.066), Vector2(0.001, 0.064)]),
		[tint.darkened(0.35), tint.darkened(0.2), tint, tint, tint.lightened(0.3), tint.lightened(0.15), Color("7a4526"), Color("9a5c34")], 12)
	var ear := PackedVector3Array()
	for i in 6:
		var a := lerpf(-1.25, 1.25, i / 5.0)
		ear.append(c + Basis(U, yaw) * Vector3(0.034 + cos(a) * 0.026, 0.042 + sin(a) * 0.026, 0))
	cord(ear, 0.0055, tint, BASE, 5)
