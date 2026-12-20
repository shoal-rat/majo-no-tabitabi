extends "res://systems/story/client/cottage_joinery.gd"
## A cottage breakfast. Each group shares one opaque, indexed surface.
## Use the same heights for the table setting, the chair and the winter snow.
const TOP := 0.795
const SEAT := 0.466
const CROCKERY := Color("fbf0d7")
const HONEY := Color("ecad52")
const CRUST := Color("bb5c28")


func bench(at: Vector3, width: float, back: bool) -> void:
	var depth := 0.39 if back else 0.339
	var half := width * 0.5
	for j in 3:
		slat(at + Vector3(0, SEAT - 0.033, (j - 1) * depth / 3.0),
			Vector3(width, 0.066, depth / 3.0 - 0.003), PINE if j == 1 else LIGHT)
	slat(at + U * 0.163, Vector3(width - 0.092, 0.073, 0.042), OAK)
	for s: float in [-1, 1]:
		var p := at + R * s * (half - 0.098)
		for edge: float in [-1, 1]:
			var end := p + F * edge * depth * 0.37
			beam(end - U * 0.04, p + U * 0.413 + F * edge * 0.104, 0.058, OAK)
			bead(end + U * SEAT, 0.012, 0.0036, UMBER)
		block(p + U * 0.163, Vector3(0.081, 0.06, depth * 0.78), PINE)
		block(p + U * 0.369, Vector3(0.109, 0.099, depth - 0.035), OAK)
		if back:
			var base := p - F * 0.202
			beam(base + U * 0.308, base + U * 0.94, 0.071, OAK)
			lathe(base, [Vector2(0.052, 0.932), Vector2(0.05, 0.97), Vector2(0.004, 1.0)], LIGHT)
	if back:
		for j in 2:
			slat(at + Vector3(0, 0.57 + j * 0.320, -0.205), Vector3(width, 0.11, 0.063), PINE)
		for j in 9:
			var p := at + Vector3((j - 4) * 0.145, 0.73, -0.212)
			beam(p - U * 0.123, p + U * 0.123, 0.029, OAK)
			block(p, Vector3(0.076, 0.076, 0.029), LIGHT, Basis(F, PI * 0.25))
			block(p + F * 0.016, Vector3(0.038, 0.038, 0.011), INDIGO if j % 2 else RED, Basis(F, PI * 0.25))


func boards(trestle := 0.535, rail := 0.069) -> void:
	# Two splayed trestles joined by a keyed stretcher.
	for s: float in [-1, 1]:
		var p := R * (s * trestle)
		block(p + U * 0.694, Vector3(0.118, 0.101, 0.769), OAK)
		block(p + U * 0.204, Vector3(0.072, 0.098, 0.607), PINE)
		block(p + U * 0.204 + R * s * 0.078, Vector3(0.029, 0.159, 0.095), UMBER, Basis(F, 0.1 * s))
		for edge: float in [-1, 1]:
			var foot := p + Vector3(s * 0.039, -0.04, edge * 0.319)
			var neck := p + Vector3(0, 0.695, edge * 0.21)
			beam(foot, neck, 0.082, OAK)
			beam(p * 0.68 + U * 0.674 + F * 0.284 * edge, neck.lerp(foot, 0.34), 0.05, PINE)
			beam(foot.lerp(neck, 0.095), foot.lerp(neck, 0.16), 0.093, SLATE)
		slat(Vector3(0, 0.7125 - 0.5 * rail, s * 0.354), Vector3(minf(trestle * 2.0 + 0.186, 1.414), rail, 0.047), PINE)
	slat(U * 0.204, Vector3(2.0 * trestle + 0.257, 0.069, 0.062), OAK)
	for j in 6:
		var y := (j - 2.5) * 0.138
		var shade := LIGHT.lerp(PINE, 0.22 + 0.137 * sin(1.74 * j))
		slat(Vector3(0, TOP - 0.032, y), Vector3(1.468 + 0.009 * cos(4.6 * j), 0.064, 0.136), shade)
		for s: float in [-1, 1]:
			bead(Vector3((trestle - 0.006) * s, TOP, y), 0.011, 0.003, OAK)
	# A linen runner with a woven stripe, folded over both end boards.
	var mid := U * (TOP + 0.003)
	face(mid + Vector3(-0.74, 0, -0.185), mid + Vector3(-0.74, 0, 0.185),
		mid + Vector3(0.74, 0, 0.185), mid + Vector3(0.74, 0, -0.185), LINEN)
	for s: float in [-1, 1]:
		for z: float in [0.134, 0.159]:
			var at := mid + F * z * s + U * 0.002
			face(at - R * 0.74, at - R * 0.74 + F * 0.009, at + R * 0.74 + F * 0.009, at + R * 0.74, BLUE)
		var prev := Vector3.ZERO
		for i in 25:
			var a := mid + R * 0.74 * s + F * ((i / 24.0 - 0.5) * 0.37)
			var b := a + Vector3(s * (0.008 + 0.014 * sin(i * 0.8)), -0.139 + 0.01 * sin(2.6 * i), 0)
			if i:
				var p := a - F * (0.37 / 24.0)
				var tint := INDIGO if i in [2, 4, 21, 23] else LINEN
				gradient(a, p, prev, b, tint, tint.darkened(0.18))
				beam(b, b - U * 0.029, 0.005, tint)
			prev = b


func pair() -> void:
	for s: float in [-1, 1]:
		var at := Vector3(s * 0.438, TOP + 0.003, -s * 0.189)
		cup(at, s)


func setting() -> void:
	var p := Vector3(0.005, TOP + 0.006, -0.01)
	lathe(p, [Vector2(0.115, 0), Vector2(0.188, 0.021), Vector2(0.183, 0.03), Vector2(0.124, 0.013),
		Vector2(0.001, 0.013)], CROCKERY, 24)
	hoop(p + U * 0.027, 0.18, 0.004, BLUE, Basis.IDENTITY, 24, BASE)
	loaf(p + U * 0.016)
	for i in 7:
		var a := 0.22 + i * 0.22
		bead(p + Vector3(0.125 * sin(a), 0.017, 0.124 * cos(a)), 0.004, 0.003, HONEY)


func cup(p: Vector3, side: float) -> void:
	saucer(p)
	tea(p + U * 0.007, side)


func saucer(p: Vector3) -> void:
	lathe(p, [Vector2(0.041, 0), Vector2(0.093, 0.012), Vector2(0.09, 0.016),
		Vector2(0.047, 0.007), Vector2(0.001, 0.007)], CROCKERY, 16)
	hoop(p + U * 0.014, 0.088, 0.0028, INDIGO, Basis.IDENTITY, 16, BASE)


func tea(at: Vector3, side: float) -> void:
	lathe(at, [Vector2(0.028, 0), Vector2(0.029, 0.009), Vector2(0.042, 0.021),
		Vector2(0.055, 0.077), Vector2(0.051, 0.077), Vector2(0.046, 0.05)], CROCKERY, 16)
	hoop(at + U * 0.065, 0.053, 0.003, INDIGO, Basis.IDENTITY, 16, BASE)
	hoop(at + U * 0.077, 0.053, 0.002, GILT)
	lathe(at, [Vector2(0.051, 0.063), Vector2(0.001, 0.061)], Color("9b501e"), 16)
	hoop(at + Vector3(0.057 * side, 0.047, 0), 0.023, 0.006, CROCKERY, Basis(R, PI * 0.5), 12, BASE)


func loaf(p: Vector3) -> void:
	# Slash the crust in the surface itself. Each little split has a
	# dark lip and a warm, lighter crumb beneath. The underside is flat.
	var last := PackedVector3Array()
	var ring := PackedVector3Array()
	last.resize(33)
	ring.resize(33)
	var turn := Basis(U, -0.31)
	for j in 13:
		var v := j * PI * 0.5 / 12.0
		for i in 33:
			var phi := TAU * i / 32.0
			var x := sin(phi) * cos(v)
			var z := cos(phi) * cos(v)
			var score := cos((x - z * 0.2) * 13.4) * 0.5 + 0.5
			score = smoothstep(0.49, 0.89, score) * smoothstep(0.16, 0.66, sin(v))
			var h := 0.002 + 0.119 * sin(v) - 0.016 * score
			ring[i] = p + turn * Vector3(x * 0.157, h, z * 0.088)
			if i and j:
				var tone := CRUST.lerp(HONEY, 0.64 * sin(v) + 0.05 * cos(i * 2.4))
				face(last[i-1], last[i], ring[i], ring[i-1], tone.lerp(Color("ffe9ab"), score))
		var swap := last
		last = ring
		ring = swap


func rim() -> void:
	var dusk := Color("48869a")
	var light := Color("b9e8e2")
	lathe(Vector3.ZERO, [Vector2(0.12, 0.014), Vector2(0.142, 0.021), Vector2(0.144, 0.038),
		Vector2(0.136, 0.054), Vector2(0.001, 0.054)], dusk, 24)
	hoop(U * 0.028, 0.143, 0.006, light, Basis.IDENTITY, 24, BASE)
	hoop(U * 0.266, 0.106, 0.012, light, Basis.IDENTITY, 24, BASE)
	hoop(U * 0.246, 0.109, 0.008, INDIGO, Basis.IDENTITY, 24, BASE)
	for j in 3:
		hoop(U * (0.208 + j * 0.008), 0.123 - 0.003 * j, 0.005, GILT, Basis.IDENTITY, 24, BASE)
	for s: float in [-1, 1]:
		var pts := PackedVector3Array()
		for j in 9:
			var a := -0.30 + PI * 1.3 * j / 8.0
			pts.append(Vector3(s * (0.14 + 0.023 * cos(a)), 0.184 + sin(a) * 0.054, 0))
		cord(pts, 0.009, dusk)


func stopper() -> void:
	lathe(Vector3.ZERO, [Vector2(0.093, -0.027), Vector2(0.097, 0.004), Vector2(0.116, 0.007),
		Vector2(0.116, 0.029), Vector2(0.089, 0.038), Vector2(0.001, 0.038)], PINE, 24)
	hoop(U * 0.027, 0.113, 0.004, GILT, Basis.IDENTITY, 24)
	lathe(U * 0.036, [Vector2(0.018, 0), Vector2(0.023, 0.021), Vector2(0.001, 0.034)], GILT)
	# Breathing holes around the handle.
	for i in 12:
		var a := TAU * i / 12.0
		lathe(Vector3(0.065 * cos(a), 0.039, 0.065 * sin(a)), [Vector2(0.007, 0.0), Vector2(0.001, 0.0)], UMBER, 7)


func glass() -> void:
	lathe(Vector3.ZERO, [Vector2(0.136, 0.042), Vector2(0.146, 0.062), Vector2(0.146, 0.181),
		Vector2(0.137, 0.199), Vector2(0.111, 0.235), Vector2(0.106, 0.269)], LINEN, 24)
