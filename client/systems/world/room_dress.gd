extends "res://systems/world/atelier_mesh.gd"
## Permanent carpentry and textiles share a local, indexed surface per
## household. A star compass repeats on the runner, book and notice.
const LACQUER := Color("663443")
const CARMINE := Color("992e42")
const ROSE := Color("cc6251")
const LINEN := Color("f5cd91")
const LEATHER := Color("674037")
const DAMASK := Color("155364")
const TRIM := Color("cf9656")
const JADE := Color("288184")
const HEM := 0.0735


func _stitch(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var n := (b - a).normalized().cross(U) * w * 0.5
	face(a + n, a - n, b - n, b + n, col)


func _inlay(q: Vector3, r: float, w: float, col: Color, n := 40) -> void:
	for j in n:
		var a := radial(j * TAU / n)
		var b := radial((j + 1) * TAU / n)
		face(q + b * r, q + b * (r + w), q + a * (r + w), q + a * r, col)


func _rose(q: Vector3, r: float, col: Color, inner: Color) -> void:
	for j in 8:
		var a := radial(j * PI * 0.25)
		var wing := a.cross(U) * r * 0.095
		var knee := q + a * r * 0.29
		var end := q + a * (r if j % 2 == 0 else r * 0.70)
		face(q, knee + wing, end, knee - wing, inner if j % 2 else col)


func _carpet(inn: bool, blue: bool) -> void:
	var frame := 2.8 if inn else 3.55
	var depth := 5.57 if inn else 4.23
	var silk := JADE if inn else ROSE
	var shade := DAMASK if blue else LACQUER
	var gold := LINEN if inn else TRIM
	var mid := U * HEM
	for s: float in [-1, 1]:
		var a := mid + F * depth * s
		var b := mid + R * frame * s
		for i in 4:
			var offset: float = [0.0, 0.22, 0.31, -0.135][i]
			var col: Color = [gold, shade, silk, shade][i]
			var width: float = [0.067, 0.038, 0.012, 0.035][i]
			var end := a - s * F * offset
			var edge := b - s * R * offset + U * 0.0007
			_stitch(end - R * (frame - offset), end + R * (frame - offset), width, col)
			_stitch(edge - F * (depth - offset), edge + F * (depth - offset), width, col)
		for j in 23:
			var q := a - s * F * 0.112 + R * ((j - 11.0) * (frame - 0.2) / 11)
			_stitch(q - R * 0.093 - F * 0.051, q, 0.022, gold)
			_stitch(q, q + R * 0.093 - F * 0.051, 0.022, gold)
		for j in 33:
			var q := b - s * R * 0.123 + F * ((j - 16.0) * (depth - 0.17) / 16)
			_stitch(q - F * 0.101 - R * 0.053, q, 0.026, silk)
			_stitch(q, q + F * 0.101 - R * 0.053, 0.026, silk)
		for t: float in [-1, 1]:
			var q := mid + F * s * (depth - 0.78) + R * t * (frame - 0.78)
			_rose(q, 0.36, gold, silk)
			_inlay(q + U * 0.001, 0.253, 0.019, shade, 16)
			_stitch(q - R * t * 0.4, q - R * t * 1.41, 0.029, silk)
			_stitch(q - F * s * 0.4, q - F * s * 1.41, 0.029, silk)
	_inlay(mid, 1.37, 0.075, shade, 64)
	_inlay(mid, 1.48, 0.018, silk, 64)
	_inlay(mid, 1.31, 0.016, silk, 64)
	_inlay(mid, 0.94, 0.013, silk)
	_rose(mid + U * 0.0009, 1.29, silk, shade)
	for i in 16:
		var q := mid + radial(i * PI / 8) * (1.4 if i % 2 else 1.72)
		_rose(q + U * 0.001, 0.082 if i % 2 else 0.163, gold, silk)
	for i in 4:
		var q := mid + radial(PI * (i + 0.5) * 0.5) * 2.21
		_rose(q, 0.116, silk, gold)


func _candle(p: Vector3) -> void:
	# Two feet on the old octagonal plinth. A turned stem, wax drops
	# and a brass tray enclose the baked taper.
	lathe(p, PackedVector2Array([Vector2(0.232, -0.031), Vector2(0.246, 0.013),
		Vector2(0.228, 0.024), Vector2(0.187, 0.071), Vector2(0.163, 0.081),
		Vector2(0.108, 0.092), Vector2(0.069, 0.138), Vector2(0.056, 0.273),
		Vector2(0.083, 0.313), Vector2(0.061, 0.335), Vector2(0.126, 0.377),
		Vector2(0.126, 0.395), Vector2(0.067, 0.398)]), TRIM, 18, BRASS)
	for y: float in [0.02, 0.08, 0.293, 0.393]:
		var r := 0.083 if y > 0.28 else 0.162
		hoop(p + U * y, 0.237 if y < 0.03 else (0.127 if y > 0.38 else r), 0.009, LINEN, Basis.IDENTITY, 18)
	for i in 6:
		var q := p + radial(i * PI / 3) * 0.079 + U * 0.668
		var end := q - U * (0.058 + 0.035 * sin(2.4 * i))
		beam(q, end, 0.014, CREAM)
		bead(end, 0.011, 0.021, CREAM)
	beam(p + U * 0.679, p + U * 0.737, 0.011, IRON)
	lathe(p, PackedVector2Array([Vector2(0.008, 0.703), Vector2(0.05, 0.75), Vector2(0.027, 0.811),
		Vector2(0.001, 0.877)]), GLASS, 12, LAMP)


func _writer(p: Vector3) -> void:
	lathe(p, PackedVector2Array([Vector2(0.095, 0.0), Vector2(0.104, 0.018),
		Vector2(0.112, 0.099), Vector2(0.056, 0.144), Vector2(0.056, 0.181),
		Vector2(0.037, 0.181), Vector2(0.037, 0.152)]), Color("284365"), 14, BRASS)
	hoop(p + U * 0.175, 0.058, 0.011, GILT)
	hoop(p + U * 0.038, 0.109, 0.005, TRIM)
	var shaft := p + U * 0.15
	var tip := shaft + Vector3(0.222, 0.53, -0.067)
	beam(shaft, tip, 0.012, LINEN)
	for i in 17:
		var t := 0.23 + i * 0.041
		var a := shaft.lerp(tip, t)
		var b := shaft.lerp(tip, t + 0.047)
		for side: float in [-1, 1]:
			var n := Vector3(1, -0.29, 0.14) * (side * 0.061 * sin((t - 0.18) * 3.68))
			var bend := n + Vector3(0.02, 0.075, 0.0)
			face(a, b, b + bend * (0.97 if i % 5 else 0.76), a + bend,
				(CREAM if side > 0 else Color("adcad6")).lerp(Color("65a2bb"), t * t))
	# Folded note with a sealing ribbon under the pot.
	var q := p + Vector3(0.085, 0.006, 0.405)
	var frame := Basis(U, -0.19)
	block(q, Vector3(0.407, 0.007, 0.23), CREAM, frame)
	for s: float in [-1, 1]:
		beam(q + frame * Vector3(s * 0.19, 0.005, -0.109), q + U * 0.006, 0.005, TRIM)
	bead(q + U * 0.017, 0.044, 0.013, RED)
	hoop(q + U * 0.029, 0.029, 0.003, GILT, Basis.IDENTITY, 10)


func _chair(p: Vector3, yaw: float, scale_by: float) -> void:
	var basis := Basis(U, yaw)
	var r := basis.x * scale_by
	var b := basis.z * scale_by
	var u := U * scale_by
	# Piping outlines the upholstery and the old lacquered back.
	for s: float in [-1, 1]:
		var bar := p + r * s * 0.317 - b * 0.408
		beam(bar + u * 0.502, bar + u * 1.261, 0.064 * scale_by, LEATHER)
		bead(bar + u * 1.252, 0.046 * scale_by, 0.059 * scale_by, TRIM, BRASS)
		bar = p + r * s * 0.276 - b * 0.252
		beam(bar + u * 0.624, bar + u * 1.185, 0.012 * scale_by, TRIM)
		for dz: float in [-1, 1]:
			var foot := p + r * s * 0.280 + b * dz * 0.251
			block(foot + u * 0.16, Vector3(0.121, 0.035, 0.121) * scale_by, TRIM, basis, BRASS)
	var head := p + u * 1.245 - b * 0.343
	block(head, Vector3(0.71, 0.057, 0.165) * scale_by, LEATHER, basis)
	block(head + b * 0.084, Vector3(0.713, 0.015, 0.019) * scale_by, TRIM, basis, BRASS)
	block(p + u * 0.538 + b * 0.291, Vector3(0.672, 0.014, 0.016) * scale_by, TRIM, basis)
	for j in 3:
		for k in 2:
			var q := p + r * ((j - 1) * 0.174) + u * (0.798 + k * 0.184 + j % 2 * 0.041)
			for z: float in [-0.262, -0.403]:
				bead(q + b * z, 0.025 * scale_by, 0.021 * scale_by, TRIM, BRASS)


func _table(p: Vector3, w: float, d: float, top: float) -> void:
	for s: float in [-1, 1]:
		for t: float in [-1, 1]:
			var leg := p + R * s * (w - 0.15) + F * t * (d - 0.14)
			for h: float in [0.115, 0.196, 0.487]:
				block(leg + U * h, Vector3(0.16, 0.036, 0.16), LEATHER)
			block(leg + U * 0.14, Vector3(0.148, 0.023, 0.148), TRIM, Basis.IDENTITY, BRASS)
		var rail := p + F * s * (d - 0.113)
		block(rail + U * (top - 0.207), Vector3(w * 2 - 0.217, 0.132, 0.039), LEATHER)
		block(rail + U * (top - 0.267), Vector3(w * 2 - 0.188, 0.019, 0.046), TRIM)
		block(p + F * s * d + U * (top - 0.045), Vector3(w * 2 + 0.027, 0.023, 0.023), TRIM)
		for i in 2:
			var drawer := rail + R * s * w * (0.96 * i - 0.48) + U * (top - 0.201) + F * s * 0.024
			block(drawer, Vector3(w * 0.742, 0.102, 0.038), OAK)
			bead(drawer + F * s * 0.034, 0.033, 0.022, GILT, BRASS)


func _margin(x: float, d: float, h: float) -> void:
	# Banded low rails and curtain rods frame the side windows.
	for s: float in [-1, 1]:
		var q := R * s * (x - 0.365)
		block(q + U * 0.185, Vector3(0.115, 0.203, 2 * d - 0.78), LEATHER)
		block(q + U * 0.28, Vector3(0.14, 0.027, 2 * d - 0.78), TRIM)
		block(q + U * 1.424, Vector3(0.114, 0.033, 2 * d - 0.78), TRIM)
		for t: float in [-1, 1]:
			var sill := q + F * d * t * 0.64 + U * (h * 0.6 - 0.962)
			block(sill, Vector3(0.327, 0.12, 1.78), OAK)
			block(sill - R * 0.16 * s, Vector3(0.019, 0.041, 1.785), TRIM)
			var rod := sill + U * 2.094 - R * 0.176 * s
			beam(rod - F * 1.142, rod + F * 1.142, 0.036, IRON)
			for k: float in [-1, 1]:
				bead(rod + F * k * 1.143, 0.067, 0.064, TRIM, BRASS)
				for j in 6:
					var f := rod + F * k * (0.504 + 0.079 * j) - U * 0.031
					var t1 := f + R * s * (0.046 if j % 2 else -0.05)
					var t2 := f + F * k * 0.079 + R * s * (-0.05 if j % 2 else 0.046)
					var a := t1 - U * 1.56 + F * k * (0.246 - 0.025 * j)
					var b := t2 - U * 1.56 + F * k * (0.221 - 0.025 * j)
					var drop := U * (0.63 + j % 2 * 0.053) - F * k * 0.066
					var cloth := Color("fff0d4") if j % 2 == 0 else Color("c2d1d6")
					face(t1, t2, b, a, cloth)
					face(a, b, b - drop, a - drop, cloth)
					face(a - drop + U * 0.092 - R * s * 0.007, b - drop + U * 0.092 - R * s * 0.007,
						b - drop + U * 0.047 - R * s * 0.007, a - drop + U * 0.047 - R * s * 0.007, TRIM)
				var tie := rod + F * k * 0.886 - U * 1.59
				block(tie, Vector3(0.136, 0.086, 0.35), TRIM)
				beam(tie - R * s * 0.06, tie - R * s * 0.132 - U * 0.258, 0.019, GILT)
				bead(tie - R * s * 0.132 - U * 0.26, 0.034, 0.082, GILT)


## Binding ribs on the baked bookshelf. Row heights, the lean of book
## seven and the inset shelf edges follow the four rows in journey-rooms.
func _shelves(x: float, z: float) -> void:
	for side: int in [-1, 1]:
		var post := Vector3(x + side * 1.37, 1.42, z + 0.19)
		block(post, Vector3(0.097, 2.77, 0.676), LEATHER)
		block(post + F * 0.352, Vector3(0.024, 2.68, 0.035), TRIM)
		for y in [0.147, 2.707]:
			block(Vector3(post.x, y, z + 0.207), Vector3(0.176, 0.103, 0.74), LACQUER)
	block(Vector3(x, 2.818, z + 0.187), Vector3(2.94, 0.131, 0.768), LEATHER)
	block(Vector3(x, 2.797, z + 0.581), Vector3(2.92, 0.025, 0.031), TRIM, Basis.IDENTITY, BRASS)
	var spines := [DAMASK, CARMINE, LEATHER, Color("b97632"), Color("664373")]
	for row in 4:
		var y := 0.22 + row * 0.66
		block(Vector3(x, y, z + 0.559), Vector3(2.68, 0.029, 0.029), LEATHER)
		for col in 8:
			var h := 0.37 + ((col * 3 + row) % 5) * 0.032
			var w := 0.15 + 0.024 * (col % 3)
			var frame := Basis(F, 0.14 if col == 6 else 0.0)
			var center := Vector3(x - 1.1 + col * 0.29, y + 0.09 + h * 0.5, z + 0.405)
			var cloth: Color = spines[(row * 3 + col) % 5]
			# The offset strips round the spine without covering the page edges.
			block(center, Vector3(w, h, 0.025), cloth, frame)
			for side: int in [-1, 1]:
				var lid := center + frame * Vector3(w * 0.41 * side, 0, 0.013)
				block(lid, Vector3(0.011, h - 0.01, 0.011), cloth.darkened(0.25), frame)
				var rib := center + frame * Vector3(0, (0.5 * h - 0.065) * side, 0.018)
				block(rib, Vector3(w * 0.74, 0.013, 0.013), TRIM, frame, BRASS)
			if (col + row) % 3:
				var gold := center + frame * Vector3(0, h * 0.092, 0.022)
				block(gold, Vector3(0.045, 0.045, 0.013), LINEN, frame * Basis(F, PI * 0.25), BRASS)
			else:
				var tag := center + frame * Vector3(0, 0.018, 0.021)
				block(tag, Vector3(w * 0.55, h * 0.264, 0.015), LINEN, frame)
				for k in 3:
					block(tag + frame * Vector3(0, (k - 1) * 0.019, 0.013), Vector3(0.051, 0.007, 0.012), DARK, frame)


func furnish(i: int) -> ArrayMesh:
	_carpet(i > 1, i != 0)
	match i:
		0:
			_shelves(-4.75, -7.39)
			_margin(7.75, 8.0, 5.45)
			_table(Vector3(0.2, 0, -3.4), 1.24, 0.585, 0.91)
			_chair(Vector3(-1.45, 0, -2.65), 0.63, 1.0)
			_chair(Vector3(2.6, 0, -4.2), -0.63, 1.35)
			_candle(Vector3(-0.65, 0.95, -3.33))
			_candle(Vector3(1.45, 3.13, -7.0))
			_writer(Vector3(0.88, 0.916, -3.56))
		1:
			_table(Vector3(0, 0, 0.6), 1.0, 0.625, 0.77)
			_writer(Vector3(0.681, 0.778, 0.362))
		_:
			_margin(8.0, 10.5, 5.8)
			_table(Vector3(-4.5, 0, 2.7), 1.05, 0.7, 0.93)
			_chair(Vector3(-5.1, 0, 3.9), 0.2, 1.0)
			_candle(Vector3(-4.0, 0.93, 2.4))
			_candle(Vector3(5.9, 1.39, 4.4))
			_writer(Vector3(5.21, 1.361, 4.09))
	return build()
