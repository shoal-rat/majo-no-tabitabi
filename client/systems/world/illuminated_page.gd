extends "res://systems/world/atelier_mesh.gd"
## Ink, washes and metalwork on the open atlas and the results board.
## Everything is one indexed surface per prop. Paper coords are metres,
## x right, y down, with the origin on the gutter / panel centre.
const INK := Color("51405a")
const SKY := Color("9abcd0")
const REED := Color("517675")
const SEAL := Color("b13541")
const GOLD := Color("c48a43")
const IVORY := Color("ffedc5")
const ROSE := Color("ca7863")
var _board := false


func _at(q: Vector2, height: float) -> Vector3:
	if _board:
		return Vector3(q.x, -q.y, 0.041 + height)
	var t := minf(1.0, absf(q.x) / 0.462)
	var roll := 0.023 * sin(t * PI) - 0.019 * t
	return Vector3(q.x, 0.095 + roll + height, q.y)


func _wash(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color, h: float) -> void:
	face(_at(a, h), _at(b, h), _at(c, h), _at(d, h), col)


func _line(a: Vector2, b: Vector2, width: float, col: Color, h: float) -> void:
	var n := (b - a).normalized().orthogonal() * (width * 0.5)
	var steps := 1 if _board else maxi(1, ceili(absf(b.x - a.x) * 24.0))
	for j in steps:
		var p := a.lerp(b, float(j) / steps)
		var q := a.lerp(b, float(j + 1) / steps)
		_wash(p + n, p - n, q - n, q + n, col, h)


func _rim(p: Vector2, w: float, d: float, width: float, col: Color, h: float) -> void:
	for s: float in [-1, 1]:
		_line(p + Vector2(s * w, -d), p + Vector2(s * w, d), width, col, h)
		_line(p + Vector2(-w, s * d), p + Vector2(w, s * d), width, col, h)


func _disk(p: Vector2, r: float, col: Color, h: float, n := 22) -> void:
	for j in n:
		var a := p + Vector2.from_angle(-TAU * j / n) * r
		var b := p + Vector2.from_angle(-TAU * (j + 1) / n) * r
		_wash(a, b, b.lerp(p, 0.992), a.lerp(p, 0.992), col, h)


func _star(p: Vector2, r: float, col: Color, h: float) -> void:
	for j in 4:
		var a := Vector2.from_angle(PI * 0.5 * j) * r
		var b := a.orthogonal()
		_wash(p, p + (a - b) * 0.21, p + a, p + (a + b) * 0.21, col, h)


func _sprig(p: Vector2, d: Vector2, col: Color, h: float) -> void:
	_line(p, p + d, 0.002, col, h)
	for i in 6:
		var a := p + d * (i * 0.147)
		var tip := d * 0.20 + d.orthogonal() * (0.117 if i % 2 else -0.117)
		var side := tip.orthogonal() * 0.16
		_wash(a, a + tip * 0.55 + side, a + tip, a + tip * 0.41 - side, col, h + 0.00045)


## Irregular strokes are too small to read at gameplay distance. Keep
## legible names on a separate localised typeset layer.
func _hand(p: Vector2, w: float, seed_value: int, h: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var q := p
	while q.x < p.x + w - 0.018:
		var a := q + Vector2(0, rng.randf_range(-0.0035, 0.0009))
		var b := q + Vector2(0.005, -rng.randf_range(0.004, 0.013))
		var c := q + Vector2(rng.randf_range(0.005, 0.010), rng.randf_range(-0.003, 0.004))
		var d := q + Vector2(0.013, -rng.randf_range(0.0001, 0.009))
		_line(a, b, 0.0021, INK, h)
		_line(b, c, 0.0027, INK, h)
		_line(c, d, 0.0017, INK, h)
		q.x = d.x + (0.011 if rng.randf() < 0.23 else -0.003)


func _landscape() -> void:
	# Facing the traveller, the sun is just clearing two folded ridges.
	for j in 13:
		var x := -0.413 + j * 0.028
		var z := -0.153 - 0.061 * sin((j + 0.5) * PI / 13.0)
		_wash(Vector2(x, z), Vector2(x, -0.025), Vector2(x + 0.028, -0.025), Vector2(x + 0.028, z),
			SKY.lerp(IVORY, 0.22 + 0.10 * cos(j * 3.37)), 0.002)
	_disk(Vector2(-0.294, -0.148), 0.035, Color("f6ae57"), 0.0032)
	for j in 16:
		var ray := Vector2.from_angle(TAU * j / 16)
		_line(Vector2(-0.294, -0.148) + ray * 0.040, Vector2(-0.294, -0.148) + ray * (0.045 if j % 2 else 0.053),
			0.0021, IVORY, 0.004)
	for k in 2:
		var a := Vector2(-0.416, -0.11)
		var base := 0.01 + k * 0.027
		for j in 21:
			var x := -0.416 + 0.0176 * (j + 1)
			var b := Vector2(x, -0.106 + 0.047 * k + sin(j * 0.56 + k * 4.7) * 0.035 + 0.013 * sin(j * 2.56))
			_wash(a, Vector2(a.x, base), Vector2(x, base), b, Color("9199a9") if k == 0 else Color("77917d"), 0.005 + 0.001 * k)
			_line(a, b, 0.0021, INK, 0.007 + 0.001 * k)
			a = b
	# Ink stream, converging as it disappears under the arch.
	for j in 16:
		var y := 0.03 + j * 0.009
		var x := -0.229 + 0.019 * sin(0.56 * j)
		var w := 0.016 + j * 0.0052
		_line(Vector2(x - w, y), Vector2(x + w, y), 0.0105, SKY if j % 3 else REED, 0.009)
		_line(Vector2(x - w * 0.77, y), Vector2(x + w * sin(j), y), 0.0027, IVORY, 0.010)
	for j in 16:
		var a := -0.365 + j * 0.017
		var b := a + 0.017
		var p := Vector2(a, 0.057 - sin(PI * j / 16) * 0.068)
		var q := Vector2(b, 0.057 - sin(PI * (j + 1) / 16) * 0.068)
		_line(p, q, 0.020, INK, 0.012)
		_line(p, q, 0.011, ROSE, 0.013)
		_line(p - Vector2(0, 0.031), q - Vector2(0, 0.031), 0.004, INK, 0.012)
		if j % 2 == 0:
			_line(p, p - Vector2(0, 0.038), 0.004, INK, 0.012)
	for j in 8:
		var p := Vector2((-0.41 if j < 4 else -0.136) + j % 4 * 0.028, 0.066 + 0.014 * sin(j))
		var z := 0.058 + 0.052 * (0.5 + 0.5 * sin(j * 1.65))
		_line(p, p - Vector2(0, z), 0.003, INK, 0.014)
		for k in 3:
			var a := p - Vector2(0, 0.018 + z * k * 0.25)
			var b := a - Vector2(0, z * 0.66)
			var side := Vector2(0.026 - 0.005 * k, 0)
			_wash(a - side, a, a + side, b, REED if k != 1 else INK, 0.015 + 0.0007 * k)
	for s: float in [-1, 1]:
		var p := Vector2(-0.23 + s * 0.169, 0.169)
		_sprig(p, Vector2(-s * 0.063, -0.053), GOLD, 0.013)
	_hand(Vector2(-0.328, 0.206), 0.198, 71, 0.003)


func spread(illustrated: bool) -> ArrayMesh:
	# Two quires, lifting from the spine and falling away to the edge.
	for s: float in [-1, 1]:
		var centre := Vector2(s * 0.235, 0)
		var prev := 0.004
		for i in 18:
			var next := 0.004 + 0.456 * (i + 1) / 18
			var x := minf(s * prev, s * next)
			var xx := maxf(s * prev, s * next)
			var c := IVORY.lerp(Color("b4825d"), 0.34 * exp(-i * 0.61) + 0.09 * pow(i / 17.0, 3.0))
			_wash(Vector2(x, -0.286), Vector2(x, 0.286), Vector2(xx, 0.286), Vector2(xx, -0.286), c, 0)
			for z: float in [-0.285, 0.285]:
				var a := _at(Vector2(x, z), 0.0)
				var b := _at(Vector2(xx, z), 0.0)
				for k in 4:
					var v := 0.008 * k
					face(a - U * v, b - U * v, b - U * (v + 0.008), a - U * (v + 0.008),
						IVORY if k % 2 == 0 else Color("ddb982"))
			prev = next
		block(Vector3(s * 0.456, 0.060, 0), Vector3(0.008, 0.032, 0.571), Color("dec398"))
		_rim(centre, 0.203, 0.255, 0.0032, GOLD, 0.002)
		_rim(centre, 0.196, 0.248, 0.0016, ROSE, 0.002)
		for j: float in [-1, 1]:
			for k: float in [-1, 1]:
				_star(centre + Vector2(0.198 * j, 0.250 * k), 0.017, GOLD, 0.003)
		if illustrated and s < 0:
			_landscape()
		else:
			if illustrated:
				_disk(centre - Vector2(0, 0.178), 0.041, ROSE, 0.003)
				_disk(centre - Vector2(0, 0.178), 0.036, SEAL, 0.004)
				_star(centre - Vector2(0, 0.178), 0.031, IVORY, 0.005)
				for k: float in [-1, 1]:
					_sprig(centre + Vector2(0.047 * k, -0.166), Vector2(k * 0.094, -0.026), GOLD, 0.004)
			else:
				for x: float in [-0.12, 0.09]:
					_line(centre + Vector2(x, -0.214), centre + Vector2(x, 0.213), 0.002, ROSE, 0.002)
				for j in 3:
					_hand(centre + Vector2(-0.15, -0.194 + 0.038 * j), 0.301, 44 + j, 0.004)
				for j in 9:
					var p := centre + Vector2(-0.148, -0.086 + 0.034 * j)
					_hand(p, 0.265 + 0.037 * cos(4.2 * j) if j < 8 else 0.168, j * 53 + 18, 0.003)
			if illustrated:
				_hand(centre + Vector2(-0.145, 0.184), 0.092, 83, 0.003)
			_sprig(centre + Vector2(0.075, 0.186), Vector2(0.087, -0.024), REED, 0.003)
	# Wine-coloured silk bookmark with a small hanger.
	block(Vector3(0, 0.097, 0.075), Vector3(0.016, 0.005, 0.42), SEAL)
	beam(Vector3(0, 0.098, 0.283), Vector3(0.006, -0.021, 0.353), 0.016, SEAL, BASE, 0.004)
	hoop(Vector3(0.006, -0.021, 0.353), 0.016, 0.0028, GILT, Basis(R, PI * 0.35), 16)
	return build()


func certificate() -> ArrayMesh:
	_board = true
	for s: float in [-1, 1]:
		block(Vector3(s * 0.475, 0, 0.03), Vector3(0.039, 0.77, 0.052), OAK)
		block(Vector3(0, s * 0.36, 0.032), Vector3(1.055, 0.065, 0.058), OAK)
		block(Vector3(0, s * 0.333, 0.047), Vector3(1.028, 0.009, 0.023), GILT, Basis.IDENTITY, BRASS)
		for sv: float in [-1, 1]:
			bead(Vector3(0.471 * s, 0.358 * sv, 0.063), 0.018, 0.021, GOLD, BRASS)
			bead(Vector3(0.338 * s, 0.236 * sv, 0.049), 0.013, 0.014, GOLD, BRASS)
		_sprig(Vector2(0.084 * s, -0.108), Vector2(0.138 * s, -0.053), GOLD, 0.004)
		_line(Vector2(0.062 * s, 0.084), Vector2(0.194 * s, 0.084), 0.004, GOLD, 0.003)
		_line(Vector2(0.218 + s * 0.014, 0.159), Vector2(0.217 + s * 0.041, 0.284), 0.027, RED, 0.005)
	_rim(Vector2.ZERO, 0.315, 0.208, 0.0041, GOLD, 0.003)
	_rim(Vector2.ZERO, 0.306, 0.197, 0.0022, ROSE, 0.003)
	_disk(Vector2(0, -0.115), 0.064, REED, 0.002)
	_star(Vector2(0, -0.115), 0.060, IVORY, 0.004)
	_star(Vector2(0, 0.084), 0.024, GOLD, 0.004)
	_hand(Vector2(-0.216, 0.159), 0.16, 5, 0.003)
	_disk(Vector2(0.219, 0.157), 0.063, SEAL, 0.008)
	_disk(Vector2(0.219, 0.157), 0.051, ROSE, 0.010)
	_star(Vector2(0.219, 0.157), 0.042, IVORY, 0.012)
	return build()
