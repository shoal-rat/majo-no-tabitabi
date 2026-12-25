extends "res://systems/story/kit/wares.gd"
## The street of the City of Magic, what one stands before in chapter two (placed by ep2_stage.gd): the jeweller's counter with
## its balance, the canteen's price board.
##   Counter.cabinet() | foot() | arm() | pan() | price_board() → ArrayMesh, built once
## The balance is in parts because ep2_hands.gd swings it: arm() turns about its own origin, pan() hangs from (0, 0, 0).

const WALNUT := Color("6e4433")
const VELVET := [Color("2a2f63"), Color("444d96"), Color("6f7cc4")]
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


## 0.90 x 0.95 x 0.60: a panelled cabinet on a plinth, velvet with a gold fringe over its top, a tray of rings and stones.
func _cabinet() -> ArrayMesh:
	board(Vector3(0, 0.050, 0), Vector3(0.92, 0.100, 0.62), WALNUT.darkened(0.25), Basis.IDENTITY, 0.012)
	block(Vector3(0, 0.50, 0), Vector3(0.82, 0.82, 0.52), WALNUT.darkened(0.22))
	for sx: float in [-1.0, 1.0]:                                                      # corner posts
		for sz: float in [-1.0, 1.0]:
			board(Vector3(sx * 0.415, 0.505, sz * 0.265), Vector3(0.060, 0.83, 0.060), WALNUT.lightened(0.05), Basis.IDENTITY, 0.012)
	for s: float in [-1.0, 1.0]:
		for y: float in [0.135, 0.525, 0.880]:                                           # rails, with raised panels between them
			board(Vector3(0, y, s * 0.268), Vector3(0.78, 0.052, 0.030), WALNUT, Basis.IDENTITY, 0.008)
			board(Vector3(s * 0.418, y, 0), Vector3(0.030, 0.052, 0.48), WALNUT, Basis.IDENTITY, 0.008)
		for k in 2:
			var y: float = [0.330, 0.703][k]
			for x: float in [-0.195, 0.195]:
				board(Vector3(x, y, s * 0.266), Vector3(0.325, [0.300, 0.262][k], 0.022), WALNUT.lightened(0.12), Basis.IDENTITY, 0.016)
				board(Vector3(x, y, s * 0.279), Vector3(0.022, 0.022, 0.010), GILT, Basis(F, PI * 0.25), 0.004, BRASS)
			board(Vector3(0, y, s * 0.270), Vector3(0.030, [0.340, 0.300][k], 0.026), WALNUT, Basis.IDENTITY, 0.006)
			board(Vector3(s * 0.416, y, 0), Vector3(0.022, [0.300, 0.262][k], 0.40), WALNUT.lightened(0.10), Basis.IDENTITY, 0.016)
	board(Vector3(0, 0.922, 0), Vector3(0.93, 0.040, 0.63), WALNUT.lightened(0.08), Basis.IDENTITY, 0.014)
	shade(0, func(p: Vector3): return 0.50 + 0.50 * smoothstep(0.0, 0.42, p.y))
	for s: float in [1.0, -1.0]:                                                       # the cloth hangs over front and back
		var rows := []
		var cols := []
		for q: Array in [[0.0, 0.946, 0.0], [0.285, 0.947, 0.0], [0.318, 0.940, 0.15], [0.326, 0.915, 0.45], [0.330, 0.850, 1.0], [0.332, 0.772, 1.0], [0.333, 0.762, 1.0]]:
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			for i in 25:
				var u := i / 12.0 - 1.0
				var fold := (cos(u * 17.0) * 0.6 + cos(u * 11.0 + 1.0) * 0.4) * float(q[2])
				var y := float(q[1]) - (0.045 * (1.0 - u * u) if float(q[2]) >= 1.0 else 0.0)
				row.append(Vector3(u * 0.385, y, s * (float(q[0]) + 0.008 * fold + 0.004 * float(q[2]))))
				tone.append((VELVET[0] as Color).lerp(VELVET[1], clampf(0.55 + 0.45 * fold, 0.0, 1.0)).lerp(VELVET[2], 0.35 * maxf(fold, 0.0)) if float(q[1]) > 0.78 or float(q[2]) < 1.0 else GILT.darkened(0.12))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
		for i in 24:                                                                     # its fringe
			var u := (i + 0.5) / 12.0 - 1.0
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
		hoop(at, 0.0115, 0.0030, GILT, Basis(R, PI * 0.5 - 0.35), 9)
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
