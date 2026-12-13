extends "res://systems/world/atelier_mesh.gd"
## Reusable metre-scale pieces. Front is +Z. The distant shell keeps
## the silhouette, windows and under-eave shadow. Joinery is a second LOD.
const PANE := 10
const PAVE := 11
const TILE := 12
const ASHLAR := 13
const PLASTER := [Color("f3deb0"), Color("ffe6bc"), Color("f0be8e"), Color("f4e6cd"), Color("f3cba0"), Color("eece98")]
const ROOFS := [Color("a94236"), Color("bc593b"), Color("ce783d"), Color("536381"), Color("8e3f4c"), Color("b04532")]
const TRIM := [Color("196775"), Color("9e3d4a"), Color("395983"), Color("23797a"), Color("7d3445"), Color("47754d")]
const BASEMENT := Color("af866c")
const PAVERS := Color("cdb493")
const BLUE := Color("477493")
const DUSK := Color("374055")
const SEAM := Color("ffdc91")
const RUBBLE := Color("a3897d")
const JADE := Color("58ffed")


# Reserve only load-bearing geometry. Each kit is built once, then its
# contact faces use the same instance transforms as the visible pieces.
var contact := PackedVector3Array()


func build() -> ArrayMesh:
	var mesh := super.build()
	if mesh and not contact.is_empty():
		mesh.set_meta("contact", contact)
	return mesh


func mark() -> int:
	return _tri.size()


func keep(start: int) -> void:
	for i in range(start, _tri.size(), 3):
		var a := _p[_tri[i]]
		var b := _p[_tri[i + 1]]
		var c := _p[_tri[i + 2]]
		if (b - a).cross(c - a).length_squared() > 0.000004:
			contact.append(a)
			contact.append(b)
			contact.append(c)


static func height(style: int) -> float:
	return 6.8 + 3.0 * floori(style / 6.0)


static func hip(style: int) -> float:
	return [0.0, 2.0, 4.1, 1.3, 0.0, 3.3][style % 6]


static func rise(style: int) -> float:
	return [3.8, 3.2, 2.8, 4.6, 3.2, 3.6][style % 6]


func _panel(p: Vector3, r: Vector3, half: float, ht: float, col: Color, kind := BASE, seed := 0.0) -> void:
	var q := r * half
	face(p - q, p + q, p + q + U * ht, p - q + U * ht, col, kind, seed, seed)


func shell(style: int) -> ArrayMesh:
	var k := style % 6
	var h := height(style)
	var y := rise(style)
	var w := 5.54 - hip(style)
	var roof: Color = ROOFS[k]
	block(U * (h * 0.5 - 0.35), Vector3(10, h + 0.7, 9), PLASTER[k])
	block(U * 0.37, Vector3(10.16, 0.84, 9.16), BASEMENT, Basis.IDENTITY, ASHLAR)
	block(U * (h - 0.28), Vector3(10.97, 0.38, 9.84), DARK)
	block(U * (h - 0.06), Vector3(11.12, 0.2, 10.08), roof)
	for side: int in [-1, 1]:
		var r := R * side
		var f := F * side
		var v := U * h
		face(v + f * 5.05 - r * 5.56, v + f * 5.05 + r * 5.56, v + r * w + U * y, v - r * w + U * y, roof, TILE)
		face(v + r * 5.56 + f * 5.05, v + r * 5.56 - f * 5.05, v + r * w + U * y,
			v + r * w + U * y, PLASTER[k] if hip(style) == 0 else roof, BASE if hip(style) == 0 else TILE)
		if hip(style) == 0:
			_panel(v + r * 5.575 + U * 0.32, -f, 0.44, 1.14, DUSK)
		for level in floori(h / 3):
			var a := U * (1.03 + level * 3.0)
			for i: int in [-1, 0, 1]:
				var p := a + f * 4.51 + r * i * 3.16
				if level == 0 and i == 0 and side > 0:
					_panel(p - U, r, 1.04, 2.78, DARK)
				else:
					_panel(p, r, 0.93, 1.86, DARK)
					_panel(p + f * 0.013 + U * 0.10, r, 0.73, 1.65, BLUE, PANE, level * 17 + side * 5 + i)
			for i: int in [-1, 1]:
				var p := a + r * 5.014 + f * i * 2.02
				_panel(p, -f, 0.77, 1.8, DUSK)
				_panel(p + r * 0.014 + U * 0.08, -f, 0.61, 1.64, BLUE, PANE, i * side + level * 11)
	block(U * (h + y), Vector3(2 * w + 0.21, 0.2, 0.27), roof.lightened(0.18))
	var chimney_start := mark()
	var chimney := Vector3(2.86 if k % 2 else -2.86, h + y - 0.68, -1.67)
	block(chimney, Vector3(0.79, 3.92, 0.82), STONE, Basis.IDENTITY, ASHLAR)
	block(chimney + U * 1.97, Vector3(1.02, 0.33, 1.03), DARK)
	keep(chimney_start)
	return build()


func joinery(style: int) -> ArrayMesh:
	var k := style % 6
	var h := height(style)
	var y := rise(style)
	var w := 5.54 - hip(style)
	var col: Color = TRIM[k]
	var trim := OAK if k % 3 != 1 else BASEMENT
	for side: int in [-1, 1]:
		var r := R * side
		var f := F * side
		for back: int in [-1, 1]:
			var p := f * 4.44 + r * (4.94 * back)
			block(p + U * h * 0.5, Vector3(0.27, h, 0.27), trim)
			beam(U * h + f * 5.05 + r * back * 5.56, r * back * w + U * (h + y), 0.16, ROOFS[k].lightened(0.16))
		for level in floori(h / 3):
			var a := U * (1.03 + level * 3.0)
			if level > 0:
				block(a - U * 0.52 + f * 4.53, Vector3(10.24, 0.26, 0.21), trim)
				block(a - U * 0.52 + r * 5.03, Vector3(0.21, 0.26, 9.12), trim)
			for i: int in [-1, 1]:
				var s := a + r * 5.06 + f * i * 2.02
				block(s + U * 0.88, Vector3(0.09, 1.8, 0.078), CREAM)
				block(s + U * 1.19, Vector3(0.09, 0.075, 1.43), CREAM)
				block(s, Vector3(0.28, 0.13, 1.8), CREAM)
			for i: int in [-1, 0, 1]:
				var p := a + f * 4.563 + r * i * 3.16
				if level == 0 and i == 0 and side > 0:
					continue
				block(p + U * 0.93, Vector3(0.088, 1.77, 0.09), CREAM)
				block(p + U * 1.21, Vector3(1.65, 0.086, 0.09), CREAM)
				block(p, Vector3(2.04, 0.16, 0.31), STONE)
				if side < 0:
					continue
				for b: int in [-1, 1]:
					var q := p + r * (1.19 * b) + U * 0.91
					block(q, Vector3(0.46, 1.65, 0.12), col)
					for t: int in [-1, 1]:
						block(q + U * (t * 0.56) + f * 0.07, Vector3(0.48, 0.071, 0.04), SEAM)
				if i and level == 1:
					var box := p + F * 0.24
					block(box, Vector3(1.94, 0.35, 0.43), trim)
					block(box + U * 0.155, Vector3(2.0, 0.07, 0.49), GILT)
					for t in 7:
						var q := box + R * (t - 3) * 0.257 + U * 0.22
						leaf(q, F * 0.38 - U * (0.21 + sin(t * 5) * 0.14), 0.25, LEAF, U)
						bead(q + U * (0.1 + sin(t * 2) * 0.08), 0.15, 0.14, CREAM if t % 3 else RED)
	# Hipped dormer with a projecting sash and two roof planes.
	for side: int in [-1, 1]:
		var q := Vector3(side * 1.97, h + y * 0.41, 3.21)
		var dormer := mark()
		block(q, Vector3(1.47, 1.36, 1.64), STONE)
		_panel(q + F * 0.83 - U * 0.52, R, 0.51, 1.03, DUSK)
		block(q + F * 0.86, Vector3(0.066, 1.05, 0.065), CREAM)
		for b: int in [-1, 1]:
			beam(q + U * 1.18, q + R * b + U * 0.48, 0.16, DARK, 2.16)
		keep(dormer)
	# Limewashed bands, corner quoins and pegged timber braces.
	for s: int in [-1, 1]:
		var r := R * s
		if k % 2:
			for i in 6:
				block(r * 4.81 + U * (0.26 + i * 0.53) + F * 4.493, Vector3(0.69 if i % 2 else 0.54, 0.46, 0.19), STONE)
		else:
			var u := F * 4.61 + U * (h - 0.6)
			beam(u + r * 4.93, u + r * 3.74 - U * 1.07, 0.14, OAK)
			beam(u + r * 1.59, u + r * 2.22 - U * 0.68, 0.13, OAK)
		if k in [0, 2, 4]:
			var sign_ := F * 4.59 + r * 3.13 + U * 1.92
			for j in 4:
				beam(sign_ + R * (j * 0.35 - 0.54) - U * 0.85, sign_ + R * (j * 0.35 - 0.54) + U * 0.84, 0.042, GILT, BRASS)
			block(sign_ - U * 0.91 + F * 0.14, Vector3(2.11, 0.146, 0.43), OAK)
	_shop(col, k)
	return build()


func _shop(col: Color, k: int) -> void:
	var door := F * 4.57
	for i in 8:
		block(door + Vector3((i - 3.5) * 0.202, 1.18, 0.04), Vector3(0.19, 2.35, 0.095), col)
	for y: float in [0.29, 1.54, 2.32]:
		block(door + U * y + F * 0.1, Vector3(1.73, 0.076, 0.09), SEAM)
	_panel(door + U * 2.38 + F * 0.042, R, 0.71, 0.36, DUSK)
	for j in range(-2, 3):
		var v := (U * cos(j * 0.52) + R * sin(j * 0.52))
		beam(door + U * 2.43 + F * 0.08, door + U * 2.43 + F * 0.08 + v * 0.86, 0.039, GILT, BRASS)
	bead(door + Vector3(0.57, 1.14, 0.21), 0.107, 0.107, GILT, BRASS)
	for s: int in [-1, 1]:
		block(door + R * s * 1.02 + U * 1.25, Vector3(0.25, 2.5, 0.32), CREAM)
	arc(door + U * 2.42, 1.03, 0.23, CREAM)
	var a := door + Vector3(-1.61, 2.56, 0)
	beam(a, a + F * 0.82, 0.085, IRON)
	lamp(a + F * 0.72 - U * 0.36, 1.44)
	if k % 3 == 0:
		var p := door + U * 3.62
		var rail := mark()
		block(p + F * 0.71, Vector3(4.72, 0.26, 1.66), STONE)
		for j in 13:
			block(p + Vector3((j - 6) * 0.37, 0.55, 1.46), Vector3(0.065, 0.99, 0.065), IRON)
		block(p + Vector3(0, 1.03, 1.46), Vector3(4.58, 0.12, 0.14), GILT)
		for s: int in [-1, 1]:
			beam(p + R * s * 1.9 - U * 0.72, p + R * s * 1.9 + F * 1.26, 0.17, OAK)
			block(p + R * s * 2.25 + U * 1.03 + F * 0.72, Vector3(0.11, 0.12, 1.49), GILT)
		keep(rail)
	else:
		canopy(door + U * 3.48, 8.37, 1.77, col)
	var signpost := door + R * 4.61 + U * 2.78
	beam(signpost, signpost + F * 1.53, 0.084, IRON)
	var sig := signpost + F * 1.03 - U * 0.61
	var board := mark()
	block(sig, Vector3(0.19, 0.92, 0.88), col)
	keep(board)
	hoop(sig, 0.51, 0.06, GILT, Basis(F, PI * 0.5), 12)
	if k % 2:
		block(sig, Vector3(0.23, 0.49, 0.49), SEAM, Basis(R, PI * 0.25))
		block(sig, Vector3(0.25, 0.29, 0.29), col, Basis(R, PI * 0.25))
	else:
		for j in 4:
			block(sig, Vector3(0.24, 0.092, 0.72 if j % 2 else 0.58), SEAM, Basis(R, PI * j / 4))
	bead(sig, 0.15, 0.15, GILT, BRASS)


func arc(p: Vector3, radius: float, width: float, col: Color, n := 12) -> void:
	for i in n:
		var a := i * PI / n
		var b := (i + 1) * PI / n
		beam(p + (R * cos(a) + U * sin(a)) * radius, p + (R * cos(b) + U * sin(b)) * radius, width, col)


func canopy(p: Vector3, w: float, depth: float, col: Color) -> void:
	var roof := mark()
	for j in 15:
		var a := p + R * (j / 15.0 - 0.5) * w
		var span := R * w / 15
		var tint := col if j % 2 == 0 else CREAM
		var q := a
		for i in 4:
			var t := (i + 1) * 0.25
			var end := a + F * t * depth - U * (0.12 * t + 0.47 * t * t)
			face(q, end, end + span, q + span, tint)
			q = end
		face(q, q - U * 0.24, q + span - U * 0.24, q + span, tint, SILK, 0, 0.11)
		face(q - U * 0.24, q + span * 0.19 - U * 0.33, q + span * 0.81 - U * 0.33, q + span - U * 0.24, tint)
	keep(roof)
	for s: int in [-1, 1]:
		beam(p + R * s * w * 0.46 - U * 1.4, p + R * s * w * 0.46 + F * depth - U * 0.58, 0.068, OAK)


## Gate turrets, cupolas of the school, slate belfries of the hometown.
## A common 4 m drum and a 16 m gallery let every parapet meet a landing.
func spire(k: int) -> ArrayMesh:
	var oct := 12 if k != 2 else 8
	var roof: Color = [Color("c98133"), TEAL, Color("3c5174"), Color("984245")][k]
	var wall := STONE if k != 3 else Color("ccac91")
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(4.78, -5), Vector2(4.7, 1.18), Vector2(4.12, 1.95),
		Vector2(4.12, 14.46), Vector2(4.79, 15.62), Vector2(4.79, 16), Vector2(0, 16)]), wall, oct, ASHLAR)
	for y: float in [2.36, 11.81, 15.1, 16.49]:
		var r := 4.55 if y > 15 else 4.17
		lathe(U * y, PackedVector2Array([Vector2(r, -0.19), Vector2(r + 0.18, -0.07),
			Vector2(r + 0.2, 0.13), Vector2(r - 0.22, 0.27)]), BASEMENT, oct)
	for i in oct:
		var b := Basis(U, TAU * i / oct)
		var v := b.z
		var a := Basis(U, TAU * (i + 0.5) / oct)
		block(v * 4.1 + U * 7.3, Vector3(0.48, 14.91, 0.56), CREAM, b)
		block(a.z * (3.84 if oct == 8 else 4.0) + U * 9.12, Vector3(0.56, 2.69, 0.15), DUSK, a)
		var post := mark()
		block(a.z * 4.34 + U * 16.41, Vector3(2.31 if oct == 12 else 3.43, 0.78, 0.38), wall, a)
		block(v * 4.5 + U * 16.67, Vector3(0.61, 1.55, 0.69), CREAM, b)
		if i % 3 == 0:
			bead(v * 4.5 + U * 17.58, 0.31, 0.36, JADE, LAMP)
		if k != 0 or i % 2 == 0:
			block(v * 2.59 + U * 18.32, Vector3(0.49, 4.87, 0.52), CREAM, b)
		keep(post)
	lathe(U * 16, PackedVector2Array([Vector2(1.98, 0), Vector2(1.98, 4.65), Vector2(3.22, 4.94)]), DUSK, oct)
	for i in range(0, oct, 3):
		var angle := TAU * (i + 0.5) / oct
		var v := radial(angle)
		if k == 1:
			banner(v * 4.19 + U * 11.43, 1.48, 5.39, TEAL, angle)
		elif k == 3:
			banner(v * 4.19 + U * 11.43, 1.33, 4.62, RED, angle)
	var cap := U * 20.81
	var line := PackedVector2Array([Vector2(3.68, -0.19), Vector2(3.67, 0.34)])
	if k == 1:
		line.append_array(PackedVector2Array([Vector2(3.47, 2.22), Vector2(2.88, 3.51),
			Vector2(1.56, 4.82), Vector2(0.48, 5.4), Vector2(0, 6.6)]))
	else:
		line.append_array(PackedVector2Array([Vector2(2.46, 1.58), Vector2(0.45, 7.38), Vector2(0, 8.1)]))
	var bell := mark()
	lathe(cap, line, roof, oct, TILE)
	keep(bell)
	for i in range(0, oct, 2):
		var v := radial(TAU * i / oct)
		for j in range(1, line.size()):
			beam(cap + v * line[j - 1].x + U * line[j - 1].y, cap + v * line[j].x + U * line[j].y, 0.107, GILT, BRASS)
	hoop(cap, 3.68, 0.14, GILT, Basis.IDENTITY, oct)
	var tip := cap + U * line[-1].y
	var finial := mark()
	beam(tip - U * 1.1, tip + U * 2.46, 0.17, GILT, BRASS)
	bead(tip + U * 0.47, 0.56, 0.63, JADE if k <= 1 else GILT, LAMP if k <= 1 else BRASS)
	keep(finial)
	if k == 1 or k == 2:
		hoop(tip + U * 1.21, 1.46, 0.081, GILT, Basis(R, 1.13))
		hoop(tip + U * 1.21, 1.46, 0.081, GILT, Basis(R, -1.13))
	return build()


func festival(col: Color) -> ArrayMesh:
	var a := Vector3(-6.3, 5.9, 0)
	var b := Vector3(6.3, 5.9, 0)
	for end: Vector3 in [a, b]:
		block(Vector3(end.x, 2.99, 0), Vector3(0.093, 6.04, 0.14), IRON)
		bead(end + U * 0.13, 0.12, 0.21, GILT, BRASS)
		block(Vector3(end.x, 0.28, 0), Vector3(0.31, 0.56, 0.39), STONE)
	swag(a, b, 1.26, 0.025, OAK)
	for i in 17:
		var t := (i + 1) / 18.0
		var p := a.lerp(b, t) - U * 5.04 * t * (1.0 - t)
		if i % 6 == 2:
			lamp(p - U * 0.24, 1.23)
			continue
		var tone := col if i % 3 else SEAM
		face(p - R * 0.26, p + R * 0.26, p + R * 0.04 - U * 0.68,
			p - R * 0.04 - U * 0.68, tone, SILK, 0.0, 0.48)
	return build()


func stall(k: int) -> ArrayMesh:
	var cloth: Color = TRIM[k]
	block(U * 0.49, Vector3(3.91, 0.96, 1.47), OAK)
	for s: int in [-1, 1]:
		for b: int in [-1, 1]:
			var p := Vector3(1.79 * s, 0, 0.61 * b)
			var support := mark()
			block(p + U * 1.35, Vector3(0.136, 2.74, 0.135), DARK)
			keep(support)
	block(U * 0.98, Vector3(4.03, 0.18, 1.59), STONE)
	canopy(Vector3(0, 3.05, -0.83), 4.42, 2.23, cloth)
	for j in 3:
		var p := R * (j - 1) * 1.21 + U * 1.12
		block(p, Vector3(1.09, 0.16, 1.23), ROPE)
		for i in 12:
			var q := p + R * (i % 4 - 1.5) * 0.238 + F * (floori(i / 4.0) - 1) * 0.292
			bead(q + U * (0.196 + sin(i * 33) * 0.031), 0.147, 0.165, [RED, LIME, GILT][(j + k) % 3])
	# Slatted drop front. Its travel follows the same opening hours as the vendor.
	for j in 10:
		var p := Vector3(0, 2.41 - j * 0.144, 0.898)
		block(p, Vector3(3.76, 0.139, 0.11), cloth if j % 4 else ROPE, Basis.IDENTITY, 16)
	for i in 11:
		block(Vector3((i - 5) * 0.342, 0.52, 0.756), Vector3(0.316, 0.83, 0.065), OAK.lightened(0.032 * (i % 3)))
	for y: float in [0.18, 0.86]:
		block(Vector3(0, y, 0.823), Vector3(3.95, 0.123, 0.083), DARK)
	lamp(Vector3(1.83, 2.11, 0.97), 1.27)
	return build()


func lantern() -> ArrayMesh:
	var post := mark()
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.33, 0), Vector2(0.33, 0.29), Vector2(0.16, 0.51),
		Vector2(0.078, 3.67), Vector2(0.01, 4.0)]), IRON, 8)
	keep(post)
	bead(U * 3.83, 0.15, 0.25, GILT, BRASS)
	for i: int in [-1, 1]:
		beam(U * 3.44, U * 3.44 + R * i * 0.78, 0.085, IRON)
		beam(U * 2.91, U * 3.44 + R * i * 0.55, 0.065, IRON)
		lamp(U * 3.02 + R * i * 0.73, 1.89)
	return build()


func tree(k: int) -> ArrayMesh:
	var tone: Color = [Color("628f48"), Color("8dba4c"), Color("e38b85"), Color("b39d4e")][k]
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(1.39, 0), Vector2(1.29, 0.34), Vector2(1.52, 0.52),
		Vector2(1.5, 0.62), Vector2(1.11, 0.62), Vector2(0, 0.49)]), STONE, 10, ASHLAR)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.41, 0.45), Vector2(0.235, 1.31), Vector2(0.19, 2.85),
		Vector2(0.091, 4.47)]), OAK, 8)
	for j in 5:
		var dir := radial(1.25 * j)
		beam(U * 1.13, U * 0.58 + dir * 0.57, 0.173, OAK)
		flowers(U * 0.53 + dir * 0.94, 0.75, j, Color("e6ac6d") if j % 2 else CREAM)
	for i in 8:
		var d := radial(i * 2.4)
		var p := U * (3.6 + i * 0.355) + d * (1.67 - i * 0.19)
		beam(U * (1.72 + i * 0.28), p, 0.21, OAK)
		bead(p, 1.14, 0.97, tone.darkened(0.14).lerp(LIME, i * 0.034), GREEN, 0.61)
		for j in 7:
			var v := radial(j * 2.4)
			var q := p + v * (1.26 + 0.27 * sin(i * 3.1 + j)) + U * 0.89 * sin(j * 5.7 + i)
			beam(p, q, 0.066, OAK)
			var hue := tone.lerp(Color("ffd6cc") if k == 2 else LIME, 0.16 * (j % 3))
			# Open the spaces between branches. A folded rosette shades
			# the inside of each cluster, with smaller leaves at its rim.
			for m in 12:
				var f := radial(m * 2.39 + i + j)
				var tilt := sin(2.1 * m + i * j)
				var shoot := f * (0.47 + 0.16 * sin(m * 4.8 + j)) + U * 0.46 * tilt
				var s := q + shoot * 0.74
				leaf(q, shoot, 0.19, hue, U + f * 0.39)
				if m % 2 == 0:
					leaf(s, shoot * 0.46 + f.cross(U) * 0.24 + U * 0.081, 0.092, hue, U)
				var light := hue.lerp(CREAM, 0.27 if (m + j) % 4 == 0 else 0.055)
				leaf(s, f * (0.24 + 0.06 * sin(m)) + U * (0.23 * tilt - 0.17), 0.132, light, U + f * 0.31)
				if k == 2 and m % 3 == 0:
					for l in 5:
						leaf(s, radial(l * TAU / 5) * 0.102 + U * 0.038, 0.051, Color("ffc4bf"), U)
	flowers(U * 0.55 + F * 0.74, 0.96, k, RED)
	return build()


## A raised stone dial, gilt indices, hands and carved sun. The drum changes
## section at the clock floor, above the eaves of the surrounding shop roofs.
func dial() -> ArrayMesh:
	var normal := F
	var p := Vector3.ZERO
	var b := Basis.IDENTITY
	var vertical := b * Basis(R, PI * 0.5)
	lathe(p, PackedVector2Array([Vector2(1.81, -0.28), Vector2(1.84, 0.18), Vector2(1.65, 0.28),
		Vector2(0, 0.28)]), DUSK, 24, BASE, vertical)
	hoop(p + normal * 0.32, 1.67, 0.092, GILT, vertical, 32)
	hoop(p + normal * 0.33, 1.16, 0.039, SEAM, vertical, 32)
	for i in 12:
		var theta := TAU * i / 12
		var v := b.x * sin(theta) + U * cos(theta)
		var pos := p + v * 1.45 + normal * 0.34
		block(pos, Vector3(0.11, 0.27 if i % 3 else 0.42, 0.13), CREAM, b * Basis(F, -theta))
	var centre := p + normal * 0.4
	beam(centre - U * 0.23, centre + U * 1.28, 0.114, SEAM, 14)
	beam(centre - U * 0.19 + F * 0.08, centre + U * 0.89 + F * 0.08, 0.156, CREAM, 15)
	bead(centre, 0.23, 0.23, GILT, BRASS)
	return build()


func tea() -> ArrayMesh:
	# Enamel table, pair of bentwood chairs and a pitched canvas parasol.
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.38, 0), Vector2(0.4, 0.08), Vector2(0.06, 0.17),
		Vector2(0.06, 0.73), Vector2(0.65, 0.76), Vector2(0.65, 0.83), Vector2(0, 0.83)]), CREAM, 12)
	hoop(U * 0.79, 0.64, 0.036, GILT, Basis.IDENTITY, 12)
	beam(Vector3.ZERO, U * 3.08, 0.076, OAK)
	for j in 12:
		var d := radial(TAU * j / 12)
		var next := radial(TAU * (j + 1) / 12)
		var a := U * 2.31 + d * 1.83
		var b := U * 2.31 + next * 1.83
		var color := RED if j % 2 else CREAM
		face(a, b, U * 2.99 + next * 0.16, U * 2.99 + d * 0.16, color)
		face(b, a, a - U * 0.18, b - U * 0.18, color, SILK, 0, 0.12)
		beam(a, U * 2.97, 0.044, OAK)
	bead(U * 3.02, 0.12, 0.17, GILT, BRASS)
	for s: int in [-1, 1]:
		var p := R * s * 0.99
		for t: int in [-1, 1]:
			var q := p + F * t * 0.22
			beam(q - R * s * 0.21, q - R * s * 0.17 + U * 0.46, 0.072, DARK)
			beam(q + R * s * 0.22, q + R * s * 0.34 + U * 1.03, 0.072, DARK)
			block(p + R * s * 0.28 + U * (0.77 + t * 0.079), Vector3(0.076, 0.13, 0.53), OAK)
		block(p + U * 0.47, Vector3(0.53, 0.13, 0.58), OAK)
		var cup := U * 0.83 + R * s * 0.4 + F * s * 0.19
		lathe(cup, PackedVector2Array([Vector2(0.16, 0), Vector2(0.16, 0.035), Vector2(0.07, 0.05),
			Vector2(0.106, 0.19), Vector2(0.085, 0.2)]), CREAM, 10)
		hoop(cup + U * 0.2, 0.098, 0.009, GILT, Basis.IDENTITY, 10)
		lathe(cup + U * 0.18, PackedVector2Array([Vector2(0.085, 0), Vector2(0, 0)]), OAK, 10)
	return build()


func bench() -> ArrayMesh:
	for i in 5:
		block(Vector3(0, 0.53, 0.12 * i - 0.24), Vector3(2.34, 0.09, 0.106), OAK)
	for i in 3:
		block(Vector3(0, 0.72 + 0.15 * i, -0.31 - 0.029 * i), Vector3(2.35, 0.129, 0.075), ROPE)
	for s: int in [-1, 1]:
		var a := R * s * 0.89
		for t: int in [-1, 1]:
			beam(a + F * t * 0.31, a + F * t * 0.16 + U * 0.54, 0.086, IRON)
		beam(a + U * 0.46 - F * 0.24, a + U * 1.15 - F * 0.4, 0.09, IRON)
		beam(a + F * 0.24 + U * 0.46, a + F * 0.24 + U * 0.8, 0.09, IRON)
		beam(a + U * 0.8 - F * 0.31, a + U * 0.8 + F * 0.28, 0.064, GILT)
	pot(R * 1.56, 1.38, 1, RED)
	pot(-R * 1.63, 1.11, 9, CREAM)
	return build()
