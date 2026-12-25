extends "res://systems/story/client/cottage_joinery.gd"
## A rose sandstone trough and four copper taps. The finial is a pair
## of returning swallows. Local +X is the side the neighbours stand on.
const LIP := Color("e6b287")
const LIGHT_STONE := Color("f5d2ab")
const DRESSING := Color("c58468")
const ASHLAR := Color("ab7062")
const WET := Color("756165")
const GLAZE := Color("47777a")
const COPPER := Color("b9763e")
const OXIDE := Color("2c7776")
const PETROL := Color("254457")
const MOSSY := Color("54777a")
const GOLD := Color("ffe391")
const VERTICAL := Basis(Vector3.RIGHT, PI / 2.0)
const OCT := Basis(Vector3.UP, PI / 8.0)
const LEVEL := 0.464
const MOUTH := 1.523
const REACH := 1.02
const START := 0.441
const STREAM := preload("res://render/fountain_stream.gdshader")


func stone(parent: Node3D) -> void:
	# Two courses and an open, hollow trough with a darker waterline.
	lathe(Vector3.ZERO, [Vector2(1.82, -0.072), Vector2(1.811, 0.024),
		Vector2(1.742, 0.087), Vector2(1.673, 0.091)], WET, 8, BASE, OCT)
	lathe(Vector3.ZERO, [Vector2(1.738, 0.082), Vector2(1.697, 0.133), Vector2(1.64, 0.147),
		Vector2(1.624, 0.166), Vector2(1.624, 0.432), Vector2(1.656, 0.457)], DRESSING, 8, BASE, OCT)
	lathe(Vector3.ZERO, [Vector2(1.648, 0.439), Vector2(1.683, 0.467), Vector2(1.695, 0.505),
		Vector2(1.691, 0.557), Vector2(1.645, 0.588), Vector2(1.436, 0.588), Vector2(1.393, 0.553),
		Vector2(1.393, 0.494)], LIP, 8, BASE, OCT)
	lathe(Vector3.ZERO, [Vector2(1.395, 0.498), Vector2(1.383, 0.435),
		Vector2(1.247, 0.163), Vector2(0, 0.163)], WET, 8, BASE, OCT)
	for i in 8:
		var angle := TAU * i / 8.0
		var d := radial(angle)
		var b := Basis(U, angle)
		var side := b.x
		var seam := radial(angle + PI / 8.0)
		# Flush joints follow the bevel, avoiding a black grid.
		beam(seam * 1.647 + U * 0.589, seam * 1.434 + U * 0.589, 0.008, ASHLAR)
		beam(seam * 1.63 + U * 0.157, seam * 1.63 + U * 0.45, 0.012, ASHLAR)
		var panel := d * 1.496 + U * 0.293
		block(panel, Vector3(1.077, 0.228, 0.037), ASHLAR, b)
		block(panel + d * 0.011, Vector3(1.023, 0.183, 0.039), DRESSING, b)
		for s: float in [-1, 1]:
			var q := panel + side * s * 0.533
			beam(q + side * s * 0.056, q - side * s * 0.069, 0.038, LIP)
			beam(q + U * 0.058, q - U * 0.058, 0.045, LIP)
			bead(q + d * 0.027, 0.049, 0.052, LIGHT_STONE)
			var rail := panel + side * s * 0.44 + d * 0.032
			beam(rail, rail - side * s * 0.27, 0.014, LIP)
		flower_carving(panel + d * 0.028, d, 0.101, LIGHT_STONE)
		if i in [3, 5, 6, 7]:
			planter(d * 1.407 + U * 0.585, b, i)
	# Recess the spouts in the corners of a chamfered sandstone column.
	lathe(Vector3.ZERO, [Vector2(0.379, 0.156), Vector2(0.384, 0.51), Vector2(0.318, 0.582),
		Vector2(0.308, 0.639), Vector2(0.226, 0.713)], WET, 8, BASE, OCT)
	lathe(Vector3.ZERO, [Vector2(0.255, 0.679), Vector2(0.269, 0.747), Vector2(0.204, 0.803),
		Vector2(0.205, 1.306), Vector2(0.269, 1.384), Vector2(0.265, 1.704),
		Vector2(0.327, 1.747), Vector2(0.335, 1.811), Vector2(0.277, 1.855), Vector2(0.251, 1.886),
		Vector2(0.033, 1.886)], LIP, 8, BASE, OCT)
	for i in 8:
		var c := radial(i * TAU / 8.0 + PI / 8.0)
		beam(c * 0.19 + U * 0.782, c * 0.19 + U * 1.343, 0.046, LIGHT_STONE)
		if i % 2:
			flower_carving(radial(i * TAU / 8.0) * 0.24 + U * 1.534,
				radial(i * TAU / 8.0), 0.118, LIGHT_STONE)
	hoop(U * 0.743, 0.263, 0.023, DRESSING, OCT, 8, BASE)
	hoop(U * 1.394, 0.264, 0.016, GILT, OCT, 8)
	hoop(U * 1.73, 0.309, 0.026, DRESSING, OCT, 8, BASE)
	for j in 4:
		tap(radial(j * PI * 0.5))
	swifts()
	put(parent, "RoseSandstone").visibility_range_end = 287.0
	_solid(parent)


func flower_carving(p: Vector3, d: Vector3, r: float, tint: Color) -> void:
	var side := U.cross(d)
	for j in 6:
		var theta := TAU * j / 6
		var v := U * cos(theta) + side * sin(theta)
		var wing := v.cross(d) * r * 0.19
		var eye := p + d * r * 0.272
		var shoulder := p + v * r * 0.64
		var tip := p + v * r
		face(eye, shoulder - wing, tip, shoulder + wing, tint)
	bead(p + d * r * 0.255, r * 0.257, r * 0.254, GILT, BRASS)


func planter(p: Vector3, b: Basis, seed: int) -> void:
	block(p + U * 0.073, Vector3(0.72, 0.144, 0.212), ASHLAR, b)
	block(p + U * 0.141, Vector3(0.75, 0.047, 0.247), DRESSING, b)
	block(p + U * 0.163, Vector3(0.689, 0.008, 0.201), UMBER, b)
	for s: float in [-1, 1]:
		var root := p + s * b.x * 0.25
		cord([root - b.z * 0.11 + U * 0.169, root - b.z * 0.124 + U * 0.117,
			root - b.z * 0.133 - U * 0.002, root + b.z * 0.033 - U * 0.01,
			root + b.z * 0.183 - U * 0.012, root + b.z * 0.206 - U * 0.072,
			root + b.z * 0.189 - U * 0.116, root + b.z * 0.145 - U * 0.079], 0.014, OXIDE, BRASS)
		var start := p + b.x * 0.212 * s + U * 0.186
		var prev := start
		for i in 6:
			var end := start + b.z * 0.225 * minf(1, (i + 1) / 2.0) + b.x * sin(i * 1.28) * 0.04 - U * 0.089 * i
			beam(prev, end, 0.01, MOSS)
			leaf(end, b.x * 0.082 * (-1 if i % 2 else 1) + b.z * 0.049 - U * 0.08, 0.042, LEAF, b.z)
			prev = end
	for j in 5:
		var tint: Color = [Color("e65987"), Color("d13d60"), LINEN, Color("956acf")][(seed + j) % 4]
		flowers(p + b.x * (j - 2) * 0.163 + U * 0.139, 0.82 if j % 2 == 0 else 0.66, 17 * seed + j, tint)


func tap(d: Vector3) -> void:
	var side := d.cross(U)
	var f := axis_basis(d)
	var p := U * MOUTH
	lathe(p, [Vector2(0.094, 0.225), Vector2(0.121, 0.263), Vector2(0.088, 0.302),
		Vector2(0.043, 0.322), Vector2(0.042, 0.404), Vector2(0.053, 0.418),
		Vector2(0.048, START), Vector2(0.029, START)], OXIDE, 14, BRASS, f)
	hoop(p + d * 0.394, 0.044, 0.007, GILT, f, 12)
	hoop(p + d * 0.273, 0.117, 0.009, GILT, f, 14)
	# A wrought brace follows the arc down from each projecting lip.
	cord([p + d * 0.399, p + d * 0.361 - U * 0.072, p + d * 0.338 - U * 0.191,
		p + d * 0.276 - U * 0.256, p + d * 0.188 - U * 0.263], 0.015, OXIDE, BRASS)
	for s: float in [-1, 1]:
		var q := p + side * s * 0.067 + d * 0.299 - U * 0.04
		cord([q, q + side * s * 0.049, q + side * s * 0.065 - U * 0.054,
			q + side * s * 0.042 - U * 0.108, q - U * 0.084, q + side * s * 0.022 - U * 0.051],
			0.011, COPPER, BRASS)
		bead(q + side * 0.021 * s - U * 0.051, 0.017, 0.016, GOLD, BRASS)


func swifts() -> void:
	# Two swifts sharing a fountain. One perches, the other banks into
	# the wind. The forked tails bracket a little gilded letter.
	lathe(Vector3.ZERO, [Vector2(0.161, 1.852), Vector2(0.156, 1.925),
		Vector2(0.123, 1.951), Vector2(0.056, 1.998), Vector2(0.001, 2.001)], PETROL, 16, BRASS)
	hoop(U * 1.919, 0.156, 0.012, GILT)
	var q := U * 2.028
	var b := Basis(U, -0.927)
	var c := Basis(U, 1.78) * Basis(F, -0.28)
	var p := q + b.z * 0.124 + b.x * 0.036 + U * 0.201
	cord([q - U * 0.125, q + b.z * 0.089 + U * 0.018, p - U * 0.155,
		p + c.z * 0.008], 0.032, COPPER, BRASS)
	_bird(q - b.z * 0.062, b, false)
	_bird(p, c, true)
	var letter := p + c.z * 0.235 - U * 0.063
	var tilt := c * Basis(F, 0.366)
	block(letter, Vector3(0.128, 0.081, 0.015), GOLD, tilt, BRASS)
	for s: float in [-1, 1]:
		beam(letter + tilt.z * s * 0.009 + tilt.y * 0.041 + tilt.x * 0.062, letter + tilt.z * s * 0.009 - tilt.y * 0.005, 0.006, COPPER)
		beam(letter + tilt.z * s * 0.009 + tilt.y * 0.041 - tilt.x * 0.062, letter + tilt.z * s * 0.009 - tilt.y * 0.005, 0.006, COPPER)


func _bird(p: Vector3, b: Basis, flight: bool) -> void:
	var head := p + b.z * 0.147 + b.y * 0.056
	lathe(p, [Vector2(0.004, -0.192), Vector2(0.052, -0.073),
		Vector2(0.081, 0.007), Vector2(0.078, 0.083), Vector2(0.052, 0.144),
		Vector2(0.001, 0.166)], OXIDE, 12, BRASS, b * VERTICAL)
	bead(head, 0.078, 0.072, PETROL, BRASS)
	lathe(head, [Vector2(0.027, 0.046), Vector2(0.001, 0.117)], GILT, 8, BRASS, b * VERTICAL)
	for sign_x: float in [-1, 1]:
		var side := b.x * sign_x
		bead(head + side * 0.059 + b.z * 0.026 + b.y * 0.012, 0.016, 0.016, GOLD, BRASS)
		var rear := p - b.z * 0.065
		var point := rear + side * 0.116 - b.z * 0.266 + b.y * (0.008 if flight else -0.056)
		face(rear, point, rear - b.z * 0.143 + b.y * 0.022, rear - b.z * 0.045 + b.y * 0.037,
			PETROL, BRASS)
		beam(rear + side * 0.034, point, 0.009, GILT, BRASS)
		var arch := p + side * (0.267 if flight else 0.088) + b.y * (0.137 if flight else 0.067)
		var front := p + side * 0.041 + b.z * 0.104
		for i in 6:
			var u := i / 5.0
			var start := front - b.z * u * 0.198
			var shoulder := arch - b.z * 0.173 * u - b.y * 0.057 * u
			var tip := arch + side * ((0.234 - 0.17 * u) if flight else -0.028)
			tip -= b.z * (0.104 + 0.122 * u)
			tip += b.y * ((0.16 - 0.113 * u) if flight else -0.068)
			var col := PETROL if i == 0 else (OXIDE if i % 2 else GLAZE)
			face(start, shoulder, shoulder - b.z * 0.044, start - b.z * 0.05, col, BRASS)
			face(shoulder, tip, tip - b.z * 0.009, shoulder - b.z * 0.044, col, BRASS)
			if i == 0:
				cord([start, shoulder, tip], 0.012, GILT, BRASS)


static func _solid(parent: Node3D) -> void:
	var base := timber(parent, "FountainStone")
	base.set_meta("surface", "stone")
	# Flat sides against the player's swept capsule. The outer step is
	# ankle-height. Give the open middle its own floor below the water.
	var box := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for i in 8:
		var v := F.rotated(U, i * TAU / 8 + PI / 8)
		pts.append(v * 1.619 - U * 0.02)
		pts.append(v * 1.619 + U * 0.403)
		var b := Basis(U, i * TAU / 8)
		shape(base, b.z * 1.426 + U * 0.48, Vector3(1.197, 0.212, 0.286), b.get_euler())
		if i in [3, 5, 6, 7]:
			shape(base, b.z * 1.406 + U * 0.667, Vector3(0.747, 0.164, 0.241), b.get_euler())
	box.points = pts
	var bed := CollisionShape3D.new()
	bed.shape = box
	base.add_child(bed)
	var shaft := CollisionShape3D.new()
	var post := CylinderShape3D.new()
	post.radius = 0.286
	post.height = 1.567
	shaft.shape = post
	shaft.position.y = 1.148
	base.add_child(shaft)
	shape(base, U * 2.047, Vector3(0.37, 0.334, 0.359))


# Four coherent jets. Parameter t is the fraction of fall time, so the
# radius tapers as speed increases and bright streaks accelerate into the
# pool. The outgoing rings and droplets use the very same impact point.
static func flow(d: Vector3, t: float) -> Vector3:
	return d * lerpf(START - 0.014, REACH, t) + U * lerpf(MOUTH, LEVEL - 0.025, t * t)


func water(parent: Node3D) -> void:
	lathe(Vector3.ZERO, [Vector2(1.401, LEVEL), Vector2(0.223, LEVEL)], WATER, 8, BASE, OCT)
	for i in 4:
		var d := radial(i * PI / 2)
		var side := U.cross(d)
		var target := REACH * d + U * (LEVEL + 0.004)
		var entry := _p.size()
		for j in 17:
			var t := j / 16.0
			var width := 0.03 / sqrt(sqrt(1.0 + 13.22 * t * t))
			var up := (d * 3.534 * t + U).normalized()
			for k in 8:
				var a := k * TAU / 8.0
				var n := side * sin(a) + up * cos(a)
				point(flow(d, t) + n * width, n, Color("7ed7ed"), 1, t)
			if j > 0:
				for k in 8:
					var v := entry + j * 8 + k
					var w := entry + j * 8 + (k + 1) % 8
					_tri.append_array(PackedInt32Array([v-8,w,v, v-8,w-8,w]))
		for k in 9:
			var a := k * 2.393 + 0.35 * i
			var c := radial(a)
			bead(target + c * (0.024 + 0.009 * (k % 4)), 0.027, 0.021, Color("dbf9f8"), 2, a)
			for j in 2:
				var seed := fposmod(0.07 * i + k * 0.618 + 0.28 * j, 1)
				bead(target + c * (0.098 + seed * 0.117), 0.007 + seed * 0.004,
					0.011 + 0.005 * j, Color("b9eff7"), 3, seed)
	var material := ShaderMaterial.new()
	material.shader = STREAM
	material.set_shader_parameter("landing", REACH)
	material.set_shader_parameter("wave_tex", load("res://systems/water/sea_tiles.png"))
	var basin := put(parent, "FourSpouts", material)
	basin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	basin.visibility_range_end = 81.0
