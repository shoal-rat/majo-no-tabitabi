extends "res://systems/world/book_cart.gd"
## One shelf unit per existing pane, with merchandise behind the
## projecting sash. Six trades, in the order used by the window bake.
enum Trade { BAKER, HERBS, BROOM, BOOKS, TAILOR, FLOWERS }
const BAY := 0.7
const PALETTE := [Color("be5440"), Color("42927f"), Color("76508e"),
		Color("356c93"), Color("bb5674"), Color("57874c")]
const RUST := Color("9a5037")
const CHEST := Color("714335")
const RICH := Color("6e343d")
const TILE := Color("247882")
const MILK := Color("fff3d2")
const LIGHT := 22
const WOOD := 9


func _pane(at: Vector3, w: float, h: float, col: Color, finish := BASE, phase := 0.0) -> void:
	var dx := R * w * 0.5
	var dy := U * h * 0.5
	face(at - dx - dy, at + dx - dy, at + dx + dy, at - dx + dy, col, finish, phase, phase)


func _rose(p: Vector3, r: float, k: Color) -> void:
	face(p - R * r, p - U * r, p + R * r, p + U * r, k, BRASS)
	var a := p + F * 0.002
	face(a - R * (r * 0.62), a - U * (r * 0.62), a + R * (r * 0.62), a + U * (r * 0.62), EDGE, BRASS)


func point(p: Vector3, n: Vector3, color: Color, kind: int, v: float) -> void:
	# Reserve the high bit of the six-bit finish for the cabinet light.
	super.point(p, n, color, kind + 32, v)


func _lead(a: Vector3, b: Vector3, tint: Color, width: float) -> void:
	var half := F.cross(b - a).normalized() * (0.5 * width)
	face(a - half, b - half, b + half, a + half, tint, BRASS)


func _sash(p: Vector3, col: Color, unit: int) -> void:
	var c := p + Vector3(0, 2.248, 0.061)
	var wood := col.lerp(Color("102942"), 0.66)
	var phase := float(unit + 17)
	_pane(p + Vector3(0, 1.595, 0.009), 0.668, 1.216, Color("86a7bb"), LIGHT, phase)
	_pane(p + Vector3(0, 1.113, 0.021), 0.66, 0.503, CHEST, WOOD)
	_pane(c + Vector3(0, 0.231, -0.046), 0.667, 0.472, col.lerp(Color("b8d0d9"), 0.78), LIGHT, phase)
	block(c, Vector3(BAY, 0.084, 0.129), wood, Basis.IDENTITY, WOOD)
	_pane(c + F * 0.066, BAY, 0.009, GILT, BRASS)
	for s: float in [-1.0, 1.0]:
		var post := p + Vector3(s * 0.334, 1.772, 0.057)
		block(post, Vector3(0.032, 1.912, 0.087), wood, Basis.IDENTITY, WOOD)
		_pane(post + F * 0.045 - R * (s * 0.011), 0.006, 1.876, ROPE)
		for dy in [-0.914, -0.075, 0.836]:
			block(post + U * dy, Vector3(0.032, 0.073, 0.108), col)
			_pane(post + U * dy + F * 0.056, 0.032, 0.011, GILT, BRASS)
		for i in range(-2, 5):
			var x := -0.319 + i * 0.1595
			var f := clampf((-0.319 - x) / 0.384, 0, 1)
			var g := clampf((0.319 - x) / 0.384, 0, 1)
			if g - f < 0.001:
				continue
			var a := c + Vector3((x + f * 0.384) * s, 0.041 + 0.42 * f, 0.001)
			var b := c + Vector3((x + g * 0.384) * s, 0.041 + 0.42 * g, 0.001)
			_lead(a, b, wood, 0.014)
		# Carved corner spandrels, with an inset metal fillet.
		var corner := c + Vector3(0.316 * s, -0.04, 0.048)
		for i in 6:
			var a := PI * i / 12.0
			var b := PI * (i + 1) / 12.0
			var u := corner + Vector3((cos(a) - 1.0) * 0.126 * s, (sin(a) - 1.0) * 0.13, 0)
			var v := corner + Vector3((cos(b) - 1.0) * 0.126 * s, (sin(b) - 1.0) * 0.13, 0)
			face(v, corner - U * (1.0 - sin(b)) * 0.13, corner - U * (1.0 - sin(a)) * 0.13, u, wood)
			_lead(u + F * 0.002, v + F * 0.002, GILT, 0.011)
	_rose(c + F * 0.069, 0.048, GILT)


func _ledge(p: Vector3, col: Color, bottom: bool) -> void:
	var board := p + Vector3(0, -0.033, 0.116)
	block(board, Vector3(BAY - 0.001, 0.064, 0.237), CHEST, Basis.IDENTITY, WOOD)
	block(board + F * 0.119, Vector3(BAY - 0.001, 0.082, 0.016), col)
	_pane(board + U * 0.029 + F * 0.128, BAY, 0.012, EDGE, BRASS)
	_pane(board - U * 0.027 + F * 0.128, BAY, 0.007, GILT, BRASS)
	if not bottom:
		return
	block(board - U * 0.111, Vector3(0.691, 0.151, 0.148), WALNUT, Basis.IDENTITY, WOOD)
	_pane(board + Vector3(0, -0.107, 0.076), 0.592, 0.082, col)
	_rose(board + Vector3(0, -0.107, 0.079), 0.034, GILT)


func _slats(p: Vector3) -> void:
	for j in 3:
		var mid := p + Vector3(0, 0.021 + j * 0.043, 0.211)
		block(mid, Vector3(0.568, 0.034, 0.012), ROPE.lerp(RUST, 0.376 + j * 0.171), Basis.IDENTITY, WOOD)
	for s: float in [-1.0, 1.0]:
		var end := p + Vector3(s * 0.272, 0.069, 0.146)
		block(end, Vector3(0.027, 0.136, 0.142), RUST, Basis.IDENTITY, WOOD)
		for j in 2:
			_pane(end + Vector3(0, -0.042 + j * 0.085, 0.073), 0.013, 0.013, IRON)


func _drape(p: Vector3, dye: Color, n: int) -> void:
	var edge := p + Vector3(0, 1.326, 0.133)
	var last := Vector3.ZERO
	for i in 17:
		var t := i * 0.0625
		var drop := 0.044 + (0.143 + 0.038 * (n % 2)) * sin(t * PI)
		var wave := cos(9.0 * t * PI) * 0.013
		var tip := edge + Vector3((t - 0.5) * 0.626, -drop, wave)
		if i != 0:
			var a := Vector3(last.x, edge.y, last.z * 0.77)
			var b := Vector3(tip.x, edge.y, tip.z * 0.77)
			var tint := dye.lightened(0.031 + 0.03 * cos(i * 3.44))
			face(a, last, tip, b, tint)
			_lead(last + F * 0.003, tip + F * 0.003, LINEN, 0.011)
		last = tip


func _pretzel(p: Vector3) -> void:
	var points := PackedVector3Array()
	var from := p + Vector3(0, 1.062, 0.108)
	for i in 31:
		var a := float(i) * TAU / 30.0
		points.append(from + Vector3(sin(2.0 * a) * 0.164, cos(a * 3.0) * 0.081 - sin(a) * 0.032, 0.038 * cos(a)))
	cord(points, 0.025, Color("e99752"), BASE, 7)
	for i in range(0, 28, 3):
		bead(points[i] + F * 0.023, 0.007, 0.006, MILK)
	for s: float in [-1.0, 1.0]:
		beam(from + Vector3(0.109 * s, 0.07, 0), from + Vector3(0.145 * s, 0.305, 0), 0.007, GILT)


func _tail(p: Vector3, n: int, ink: Color) -> void:
	var pin := p + Vector3(0, 1.312, 0.106)
	var tip := pin + Vector3(0.043, -0.273 + sin(n * 7.08) * 0.037, 0.019)
	for s: float in [-1.0, 1.0]:
		var edge := R * s
		var mid := pin + Vector3(0.034 * s, -0.164, 0.048)
		face(pin + edge * 0.047, pin - edge * 0.018, mid - edge * 0.047, mid + edge * 0.051, ink)
		face(mid + edge * 0.051, mid - edge * 0.047, tip - edge * 0.044, tip + edge * 0.093 - U * 0.05, ink)
		_lead(mid + edge * 0.042 + F * 0.002, tip + edge * 0.08 + F * 0.002 - U * 0.04, GILT, 0.009)
	_rose(pin + F * 0.022 - U * 0.021, 0.044, GILT)


func _cover(p: Vector3, n: int) -> void:
	var ink := TILE if n % 2 else RICH
	block(p, Vector3(0.282, 0.307, 0.059), ink)
	block(p + R * 0.114, Vector3(0.055, 0.287, 0.044), LINEN)
	for s: float in [-1.0, 1.0]:
		_pane(p + Vector3(s * 0.123, 0, 0.033), 0.005, 0.276, GILT, BRASS)
		_pane(p + Vector3(0, s * 0.136, 0.033), 0.246, 0.005, GILT, BRASS)
		var q := p + Vector3(0, 0.004, 0.035)
		var edge := R * s
		face(q, q - U * 0.022, q + edge * 0.057 + U * 0.005, q + edge * 0.104 + U * 0.049, EDGE)
		face(q, q - U * 0.042 + edge * 0.025, q - U * 0.082 + edge * 0.042, q - U * 0.058, EDGE)
	_rose(p + Vector3(0, 0.077, 0.032), 0.023, EDGE)
	for i in 2:
		var a := p + Vector3(0.023 * (2 * i - 1), -0.149, -0.054 + 0.104 * i)
		block(a, Vector3(0.261, 0.028, 0.033), OAK, Basis.IDENTITY, WOOD)


func _stack(p: Vector3, n: int, half: bool) -> void:
	for i in (3 if half else 4):
		var frame := Basis(U, 0.126 * sin(n + 2.4 * i))
		var a := p + Vector3(0.021 * sin(n + i), 0.038 + i * 0.076, 0.133)
		var dye: Color = CLOTH[(n + i * 3) % 5]
		block(a, Vector3(0.222, 0.071, 0.161), dye, frame)
		block(a + frame.z * 0.079, Vector3(0.211, 0.047, 0.008), LINEN, frame)
		var end := a + frame.z * 0.085 + frame.x * 0.051
		block(end - U * 0.021, Vector3(0.022, 0.057, 0.005), RED if i % 2 else TILE, frame)


func _baker(p: Vector3, n: int) -> void:
	_slats(p)
	if n % 2:
		_pretzel(p)
	else:
		_drape(p, PALETTE[0], n)
	for i in 4:
		var o := p + Vector3((i - 1.5) * 0.118, 0.216 + 0.016 * sin(i * 4.17 + n), 0.139)
		var roll := Basis(F, (i - 1.5) * -0.112)
		lathe(o, PackedVector2Array([Vector2(0.039, -0.132), Vector2(0.059, -0.013),
			Vector2(0.052, 0.089), Vector2(0.036, 0.131), Vector2(0.001, 0.147)]),
			Color("e29846") if i % 2 else Color("efb668"), 8, BASE, roll)
		for j in 3:
			var at := o + roll * Vector3(0, j * 0.053 - 0.035, 0.057 - 0.002 * j)
			var x := roll * Vector3(0.034, 0.013, 0)
			face(at - x, at - U * 0.011, at + x, at + U * 0.011, MILK)
	for i in 3:
		var q := p + Vector3((i - 1) * 0.188, 0.484, 0.127)
		lathe(q, PackedVector2Array([Vector2(0.074, 0), Vector2(0.087, 0.041), Vector2(0.073, 0.061),
			Vector2(0.021, 0.048)]), Color("c66e38"), 9)
		bead(q + U * 0.059, 0.071, 0.051, MILK)
		for j in 3:
			bead(q + U * 0.111 + radial(TAU * j / 3.0 + n) * 0.023, 0.025, 0.029, RED if j != 1 else RICH)
		leaf(q + U * 0.109, U * 0.052 + R * 0.046, 0.018, LIME)


func _druggist(p: Vector3, n: int) -> void:
	for row in 2:
		for i in 4:
			var k := (i + n + row * 3) % 4
			var bottle := p + Vector3(0.139 * (i - 1.5), row * 0.484, 0.134)
			var h := 0.144 + 0.043 * k
			var dye: Color = [Color("4db9ab"), Color("ae4774"), Color("4186ae"), Color("d07527")][k]
			lathe(bottle, PackedVector2Array([Vector2(0.042, 0.0), Vector2(0.058, 0.023), Vector2(0.058, h * 0.69),
				Vector2(0.024, h), Vector2(0.024, h + 0.039)]), dye, 8, BRASS)
			lathe(bottle + U * h, PackedVector2Array([Vector2(0.029, 0.032), Vector2(0.029, 0.051),
				Vector2(0.017, 0.056), Vector2(0.017, 0.077), Vector2(0.002, 0.077)]), GILT, 7, BRASS)
			var seal := bottle + Vector3(0, 0.058, 0.059)
			_pane(seal, 0.071, 0.067, LINEN)
			_rose(seal + F * 0.002, 0.025, dye)
			_pane(bottle + Vector3(-0.029, h * 0.537, 0.049), 0.009, 0.048, MILK, LAMP)
	if n % 2:
		_drape(p, PALETTE[1], n)
		return
	var tie := p + Vector3(0, 1.28, 0.115)
	for j in 7:
		var dir := Vector3((j - 3) * 0.067, -0.212 + 0.015 * sin(j * 5), 0.054 * sin(j * 1.26))
		leaf(tie, dir, 0.052, LEAF if j % 2 else LIME)
	beam(tie - R * 0.058, tie + R * 0.058, 0.021, RED)


func _bundle(p: Vector3, n: int) -> void:
	for i in 3:
		var shaft := p + Vector3(0.173 * (i - 1), 0.008, 0.137)
		var axis := Basis(F, 0.066 * (1 - i) + 0.027 * sin(n * 2.18))
		var top := 1.146 - 0.089 * ((n + i) % 3)
		var handle := shaft + axis.y * top
		beam(shaft + axis.y * 0.173, handle, 0.024, WALNUT, WOOD)
		handle += axis.x * 0.013
		beam(handle - axis.x * 0.043, handle + axis.x * 0.036, 0.044, OAK, WOOD)
		lathe(shaft, PackedVector2Array([Vector2(0.001, 0), Vector2(0.078, 0.012), Vector2(0.068, 0.10),
			Vector2(0.025, 0.258)]), ROPE if i % 2 else GILT, 9, BASE, axis)
		for j in 5:
			var d := axis * radial((j - 2) * 0.61)
			var tip := shaft + d * 0.087 + U * (0.008 + 0.003 * j)
			beam(tip, shaft + axis.y * 0.226 + d * 0.035, 0.009, LINEN)
		lathe(shaft, PackedVector2Array([Vector2(0.048, 0.202), Vector2(0.035, 0.263),
			Vector2(0.011, 0.271)]), CLOTH[(i + n) % 5], 9, BASE, axis)
		if i == (n % 3):
			var fastener := shaft + axis.y * 0.613 + F * 0.024
			_rose(fastener, 0.042, GILT)
			for s: float in [-1.0, 1.0]:
				var q := fastener + R * s * 0.018
				var tail := q + Vector3(s * 0.048, -0.144 + s * 0.027, 0.026)
				face(q, q + R * s * 0.021, tail + R * s * 0.029, tail, RED)
		var silk := shaft + axis.y * 0.765
		lathe(silk, PackedVector2Array([Vector2(0.017, 0.0), Vector2(0.017, 0.15)]), TILE, 8, BASE, axis)
		for h in [0.526, 0.765, 0.915]:
			bead(shaft + axis.y * h, 0.026, 0.028, EDGE, BRASS)


func _books(p: Vector3, n: int) -> void:
	for j in 2:
		var pile := (n + j) % 3 == 0
		if pile:
			_stack(p + Vector3(0.142, j * 0.484, 0), n, n % 2 == 1)
		for i in (3 if pile else 6):
			var k := n * 17 + i * 7 + j * 4
			var h := 0.229 + 0.038 * (k % 5)
			var tone: Color = CLOTH[(k + floori(k / 3.0)) % CLOTH.size()]
			var a := p + Vector3(0.095 * (i - 2.5), j * 0.484 + h * 0.5, 0.122)
			binding(a, Vector3(0.089, h, 0.162 + sin(k * 7.1) * 0.018), tone)
	if n % 3 != 0:
		_cover(p + Vector3(-0.092, 1.072, 0.133), n)
		for i in 2:
			binding(p + Vector3(0.135 + i * 0.112, 1.053, 0.13), Vector3(0.095, 0.291, 0.16), CLOTH[(n + i) % 5])
		return
	# A tipped folio high in one pane. Turn the covers about the fold.
	var at := p + Vector3(0, 1.069, 0.104)
	for side: float in [-1.0, 1.0]:
		var tilt := Basis(R, -0.274) * Basis(U, -0.316 * side)
		var middle := at + tilt.x * (side * 0.119)
		block(middle, Vector3(0.238, 0.32, 0.018), RICH, tilt)
		block(middle + tilt.z * 0.018, Vector3(0.218, 0.291, 0.022), LINEN, tilt)
		for k in 6:
			var line := middle + tilt * Vector3(0, 0.10 - 0.038 * k, 0.03)
			block(line, Vector3(0.165 if k % 3 else 0.121, 0.007, 0.003), WALNUT, tilt)
	block(at + Vector3(0, -0.045, 0.034), Vector3(0.02, 0.366, 0.006), RED, Basis(R, -0.274))


func _silks(p: Vector3, n: int) -> void:
	if n % 2:
		_drape(p, PALETTE[4], n)
	else:
		_tail(p, n, CLOTH[(n + 1) % 5])
	for row in 2:
		for j in 3:
			var q := p + Vector3(0.185 * (j - 1), row * 0.484, 0.133)
			var tint: Color = CLOTH[(j + row * 2 + n) % 5]
			if row == 0:
				for i in 4:
					var c: Color = CLOTH[(n + i + j * 3) % 5]
					var fold := q + Vector3(0, 0.042 + i * 0.079, 0.009 * sin(i + j))
					block(fold, Vector3(0.174, 0.076, 0.168), c)
					_pane(fold + Vector3(0, -0.023, 0.085), 0.17, 0.008, LINEN)
					_pane(fold + F * 0.087, 0.029, 0.077, EDGE, BRASS)
			else:
				lathe(q, PackedVector2Array([Vector2(0.086, 0), Vector2(0.069, 0.041),
					Vector2(0.069, 0.315), Vector2(0.084, 0.342), Vector2(0.005, 0.34)]), tint, 10)
				for i in 9:
					var base := q + U * (0.045 + 0.031 * i)
					lathe(base, PackedVector2Array([Vector2(0.071, 0), Vector2(0.071, 0.012)]),
						EDGE if i % 4 == 0 else tint.lightened(0.25), 9, BASE, Basis(F, 0.13))


func _greengrocer(p: Vector3, n: int) -> void:
	_slats(p)
	if n % 2 == 1:
		_drape(p, PALETTE[5], n)
	else:
		var line := p + Vector3(0, 1.31, 0.116)
		for k in 9:
			var a := line + Vector3(-0.275 + 0.069 * k, -0.062 * sin(k * PI / 8.0), 0.011 * sin(k * 13.17))
			leaf(a, Vector3((k - 4) * -0.014, -0.074 + sin(k + 0.84) * 0.032, 0.014), 0.029, LIME if k % 3 else LEAF)
		swag(line - R * 0.278, line + R * 0.278, 0.062, 0.006, MOSS)
	var dyes := [Color("c6d546"), Color("ff9b2d"), Color("e64d47")]
	for i in 7:
		var row := int(i > 3)
		var h := 0.141 + 0.10 * row
		var k := (n + row) % 3
		var q := p + Vector3(-0.183 + (i - 3.5 * row) * 0.122, h, 0.138 - row * 0.022)
		var fruit := Color(dyes[k]).lightened(0.08 + 0.074 * sin(i * 3.62))
		var pear := k == 0 and row == 0
		var tip := 0.081 if pear else 0.056
		lathe(q, PackedVector2Array([Vector2(0.023, -0.058), Vector2(0.056, -0.029), Vector2(0.06, 0),
			Vector2(0.024 if pear else 0.051, 0.039), Vector2(0.017, tip), Vector2(0.002, tip - 0.009)]), fruit, 8)
		var stem := q + U * tip
		beam(stem - U * 0.013, stem + U * 0.025, 0.009, CHEST)
		var s := 1 if i % 2 else -1
		leaf(stem + U * 0.019, Vector3(0.056 * s, 0.021, 0.011), 0.019, LEAF)
	for j in 2:
		var vase := p + Vector3((j - 0.5) * 0.259, 0.484, 0.122)
		lathe(vase, PackedVector2Array([Vector2(0.045, 0), Vector2(0.089, 0.018), Vector2(0.107, 0.133),
			Vector2(0.114, 0.172), Vector2(0.076, 0.181)]), TILE if j == 1 else RUST, 11)
		lathe(vase + U * 0.133, PackedVector2Array([Vector2(0.112, 0.0), Vector2(0.115, 0.018)]), EDGE, 11, BRASS)
		flowers(vase + U * 0.164, 0.555, n * 3 + j, [RED, MILK, EDGE][(j + n) % 3])


func add_bay(kind: int, unit: int) -> void:
	var p := R * ((unit + 0.5) * BAY)
	var paint: Color = PALETTE[kind]
	_sash(p, paint, unit)
	var sill := p + U * 0.873
	_ledge(sill, paint, true)
	if kind != Trade.BROOM:
		_ledge(sill + U * 0.484, paint, false)
	match kind:
		Trade.BAKER:
			_baker(sill, unit)
		Trade.HERBS:
			_druggist(sill, unit)
		Trade.BROOM:
			_bundle(sill, unit)
		Trade.BOOKS:
			_ledge(sill + U * 0.907, paint, false)
			_books(sill, unit)
		Trade.TAILOR:
			_silks(sill, unit)
		Trade.FLOWERS:
			_greengrocer(sill, unit)
