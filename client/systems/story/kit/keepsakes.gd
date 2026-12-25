extends "res://systems/story/kit/wares.gd"
## Things of the two homes and the road (chapter one's last morning, chapter two's first camp): the father's newspaper, the
## second hat, the standing mirror's frame, the coin pouch, the baker's crate, the gardener's row, the bedroll.
##   Keepsakes.newspaper() | hat() | mirror() | purse() | bakery() | row_flower(k) | row_box() | bedroll() → ArrayMesh, built once

const FELT := [Color("4c2959"), Color("74417f"), Color("96609e")]      # her hat's cloth and its two bands
const BAND := Color("e39ac0")
const NEWS := [Color("cfc5ae"), Color("eee6d2"), Color("faf4e4")]
const PRINT := Color("5b5560")
const CRUST := [Color("8a4c22"), Color("c98540"), Color("e9b468")]
const WOOL := [Color("3f6f73"), Color("568c8d"), Color("77aba6")]
const FRAME := Color("6b4230")


static func newspaper() -> ArrayMesh:
	return _once("newspaper", func(): return new()._newspaper())


static func hat() -> ArrayMesh:
	return _once("hat", func(): return new()._hat())


static func mirror() -> ArrayMesh:
	return _once("mirror", func(): return new()._mirror())


static func purse() -> ArrayMesh:
	return _once("purse", func(): return new()._purse())


static func bakery() -> ArrayMesh:
	return _once("bakery", func(): return new()._bakery())


static func row_box() -> ArrayMesh:
	return _once("row_box", func(): return new()._row_box())


static func row_flower(k: int) -> ArrayMesh:
	return _once("row_flower%d" % k, func(): return new()._row_flower(k))


static func bedroll() -> ArrayMesh:
	return _once("bedroll", func(): return new()._bedroll())


## An open paper held up by its reader, 0.50 x 0.34: the two halves stand at an angle, the upper corners fall over. Printed on
## both sides; its front page looks along +z, away from him.
func _newspaper() -> ArrayMesh:
	var at := func(u: float, v: float) -> Vector3:                                   # u, v -1..1
		var bow := 0.030 * absf(u) + 0.022 * u * u
		var fall := smoothstep(0.55, 1.0, absf(u)) * smoothstep(0.35, 1.0, v)
		return Vector3(u * 0.25 - signf(u) * 0.014 * fall, v * 0.17 - 0.030 * fall, -bow + 0.040 * fall + 0.004 * sin(v * 4.0 + u * 3.0))
	var rows := []
	var cols := []
	for j in 9:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 13:
			var u := i / 6.0 - 1.0
			var v := j / 4.0 - 1.0
			row.append(at.call(u, v))
			tone.append((NEWS[1] as Color).lerp(NEWS[2], 0.5 + 0.5 * sin(u * 4.0 + 1.0)).lerp(NEWS[0], 0.75 * (1.0 - smoothstep(0.0, 0.14, absf(u)))).darkened(0.05 * absf(v)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	var ink := _p.size()
	for side: float in [1.0, -1.0]:
		var mark := func(u0: float, u1: float, v0: float, v1: float, col: Color) -> void:
			var n := Vector3(0, 0, side * 0.0016)
			var q := [at.call(u0, v0) + n, at.call(u1, v0) + n, at.call(u1, v1) + n, at.call(u0, v1) + n]
			face(q[0], q[1], q[2], q[3], col)
		if side > 0.0:
			for w: Array in [[0.10, 0.33], [0.37, 0.52], [0.56, 0.88]]:                    # the name over the front page, a rule under it
				mark.call(w[0], w[1], 0.70, 0.88, PRINT.darkened(0.35))
			mark.call(0.08, 0.92, 0.61, 0.63, PRINT)
			mark.call(0.10, 0.50, 0.05, 0.52, Color("a9a7a6"))                             # a picture: hills, a tower
			mark.call(0.10, 0.50, 0.05, 0.22, Color("7e8588"))
			mark.call(0.28, 0.34, 0.20, 0.42, Color("6a6670"))
		for col_ in 4:
			var u0: float = [0.10, 0.56, -0.90, -0.46][col_]
			for r in 15:
				var v := 0.52 - r * 0.092
				if v < -0.90 or (side > 0.0 and col_ == 0 and v > -0.02):
					continue
				var wide := 0.36 * (0.55 if r % 5 == 4 else 1.0 - 0.08 * _mark(Vector3(r, col_, side)))
				mark.call(u0, u0 + wide, v - 0.030, v + 0.012, PRINT.lightened(0.28 if r % 5 else 0.0))
	unlined(ink)
	return build()


## Her own hat once more: a wide brim that dips at the sides, two bands, the tip bent over with a bell on it. The head's
## opening is at y 0.
func _hat() -> ArrayMesh:
	var n := 28
	var rows := []
	var cols := []
	for q: Array in [[0.128, 0.006, 0], [0.19, 0.004, 1], [0.26, 0.0, 1], [0.325, -0.004, 2], [0.342, 0.002, 3], [0.352, 0.004, 3]]:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in n + 1:
			var a := TAU * i / n
			var out: float = smoothstep(0.13, 0.35, float(q[0]))
			row.append(radial(a) * (float(q[0]) * (1.0 + 0.04 * out * sin(a * 2.0 + 0.7))) + U * (float(q[1]) + out * (0.030 * cos(a * 2.0) + 0.012 * sin(a * 3.0 + 1.0) + 0.020)))
			tone.append(BAND.lightened(0.1) if q[2] == 3 else (FELT[q[2]] as Color).darkened(0.08 * (0.5 + 0.5 * sin(a * 3.0))))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, BASE, true)
	var bone := [[0.0, 0.0, 0.0, 0.134], [0.0, 0.012, 0.0, 0.133], [0.0, 0.045, 0.0, 0.129], [0.0, 0.062, 0.0, 0.127], [0.0, 0.085, -0.001, 0.120], [-0.002, 0.120, -0.003, 0.111],
		[-0.004, 0.165, -0.008, 0.099], [-0.010, 0.225, -0.020, 0.079], [-0.026, 0.282, -0.042, 0.060], [-0.056, 0.326, -0.076, 0.044], [-0.098, 0.348, -0.114, 0.031], [-0.140, 0.340, -0.146, 0.020],
		[-0.168, 0.312, -0.166, 0.011], [-0.178, 0.284, -0.174, 0.003]]
	rows = []
	cols = []
	var x := R
	for j in bone.size():
		var c := Vector3(bone[j][0], bone[j][1], bone[j][2])
		var up := Vector3(bone[mini(j + 1, 13)][0], bone[mini(j + 1, 13)][1], bone[mini(j + 1, 13)][2]) - Vector3(bone[maxi(j - 1, 0)][0], bone[maxi(j - 1, 0)][1], bone[maxi(j - 1, 0)][2])
		up = up.normalized()
		x = x.slide(up).normalized()
		var z := x.cross(up)
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 19:
			var a := TAU * i / 18.0
			var crease := 0.055 * sin(a * 3.0 + j * 0.9) * smoothstep(5.0, 9.0, float(j))
			row.append(c + (x * cos(a) + z * sin(a)) * (float(bone[j][3]) * (1.0 + crease)))
			var col := (FELT[1] as Color).lerp(FELT[2], 0.35 + 0.35 * sin(a * 2.0 + 0.5)).lerp(FELT[0], clampf(-crease * 9.0, 0.0, 0.7))
			if j in [1, 2] or j in [4, 5]:
				col = BAND.darkened(0.10 * (0.5 + 0.5 * sin(a * 2.0)))
			elif j in [0, 3]:
				col = FELT[0]
			tone.append(col)
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, BASE, true)
	turn(Vector3(-0.179, 0.262, -0.175), PackedVector2Array([Vector2(0.001, -0.016), Vector2(0.015, -0.010), Vector2(0.017, 0.002), Vector2(0.009, 0.014), Vector2(0.003, 0.020)]),
		[GILT.darkened(0.3), GILT.darkened(0.1), GILT, GILT.lightened(0.25), GILT], 9, Basis.IDENTITY, BRASS)
	return build()


## The mirror's wood: two turned posts on feet, an arched head with a flower cut into it, the glass (0.60 x 1.58, its middle
## at y 0.95, z 0.04) between them.
func _mirror() -> ArrayMesh:
	board(Vector3(0, 0.95, -0.012), Vector3(0.64, 1.62, 0.030), FRAME.darkened(0.35))
	for s: float in [-1.0, 1.0]:
		board(Vector3(s * 0.330, 0.93, 0.012), Vector3(0.070, 1.72, 0.085), FRAME, Basis.IDENTITY, 0.014)
		board(Vector3(s * 0.302, 0.95, 0.050), Vector3(0.016, 1.60, 0.022), Color("c08a52"), Basis.IDENTITY, 0.005)
		turn(Vector3(s * 0.330, 1.79, 0.012), PackedVector2Array([Vector2(0.040, 0.0), Vector2(0.026, 0.020), Vector2(0.040, 0.045), Vector2(0.040, 0.070), Vector2(0.001, 0.098)]),
			[FRAME, FRAME.darkened(0.2), FRAME.lightened(0.1), FRAME.lightened(0.2), FRAME.lightened(0.2)], 10)
		board(Vector3(s * 0.330, 0.045, -0.02), Vector3(0.062, 0.062, 0.46), FRAME.darkened(0.1), Basis.IDENTITY, 0.014)
		board(Vector3(s * 0.330, 0.16, -0.13), Vector3(0.040, 0.30, 0.040), FRAME.darkened(0.1), Basis(R, 0.62), 0.008)
	board(Vector3(0, 0.150, 0.020), Vector3(0.62, 0.070, 0.075), FRAME, Basis.IDENTITY, 0.012)
	board(Vector3(0, 0.186, 0.050), Vector3(0.60, 0.016, 0.022), Color("c08a52"), Basis.IDENTITY, 0.005)
	var rows := []
	var cols := []
	for q: Array in [[0.0, -0.030, 0], [0.0, 0.046, 2], [0.5, 0.062, 1], [1.0, 0.046, 2], [1.0, -0.030, 0]]:   # the arched head
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 13:
			var u := i / 6.0 - 1.0
			var arch := 0.105 * (1.0 - u * u) + 0.020 * cos(u * PI * 2.0) - 0.02
			row.append(Vector3(u * 0.305, lerpf(1.735, 1.800 + arch, float(q[0])), float(q[1])))
			tone.append(FRAME.lightened(0.06 * int(q[2])))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, TIMBER)
	var carved := _p.size()
	marigold(Vector3(0, 1.815, 0.062), F, 0.042, 0.3, [Color("8a5c36"), Color("c08a52"), Color("e0b070")])
	for s: float in [-1.0, 1.0]:
		frond(Vector3(s * 0.045, 1.805, 0.060), Vector3(s * 0.105, 0.012, 0.006), 0.020, Color("c08a52"), 0.05, F)
		frond(Vector3(s * 0.130, 1.790, 0.058), Vector3(s * 0.085, -0.020, 0.004), 0.015, Color("b07a48"), 0.02, F)
	shade(carved, func(p: Vector3): return 0.6 + 0.4 * smoothstep(0.055, 0.075, p.z))
	return build()


## A small leather pouch, its neck drawn together by a cord.
func _purse() -> ArrayMesh:
	var rows := []
	var cols := []
	for q: Array in [[0.012, -0.040], [0.058, -0.036], [0.070, -0.012], [0.060, 0.014], [0.026, 0.034], [0.022, 0.040], [0.034, 0.054], [0.044, 0.062]]:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 19:
			var a := TAU * i / 18.0
			var neck := smoothstep(0.0, 0.04, float(q[1]))
			row.append(Vector3(cos(a) * float(q[0]), float(q[1]), sin(a) * float(q[0]) * 0.62) * Vector3(1, 1, 1) + radial(a) * 0.004 * neck * cos(a * 8.0))
			tone.append((LEATHER[1] as Color).lerp(LEATHER[2], 0.5 + 0.4 * cos(a - 0.8)).darkened(0.35 * neck * (0.5 - 0.5 * cos(a * 8.0))))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, BASE, true)
	cord(PackedVector3Array([Vector3(0.024, 0.037, 0.0), Vector3(0.0, 0.037, 0.017), Vector3(-0.024, 0.037, 0.0), Vector3(0.0, 0.037, -0.017), Vector3(0.024, 0.037, 0.0)]), 0.0035, Color("e0c088"), BASE, 4)
	for s: float in [-1.0, 1.0]:
		cord(PackedVector3Array([Vector3(s * 0.004, 0.038, 0.017), Vector3(s * 0.016, 0.020, 0.036), Vector3(s * 0.020, -0.006, 0.047)]), 0.0025, Color("e0c088"), BASE, 4)
		bead(Vector3(s * 0.020, -0.008, 0.047), 0.006, 0.006, GILT, BRASS)
	return build()


## A roll or a loaf: long along x, scored across its back, its crust browner above.
func _loaf(at: Transform3D, long: float, wide: float, high: float, cuts: int, seed: float) -> void:
	var first := _p.size()
	var rows := []
	var cols := []
	for j in 11:
		var t := j / 5.0 - 1.0
		var full := pow(maxf(1.0 - pow(absf(t), 3.0), 0.0), 0.5)
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 13:
			var a := TAU * i / 12.0
			var over := maxf(sin(a), 0.0)
			var cut := 0.0
			if cuts > 0 and over > 0.45:
				cut = pow(0.5 + 0.5 * cos((t + 0.22 * cos(a)) * PI * cuts + seed), 6.0)
			row.append(Vector3(t * long * 0.5, (0.5 + 0.5 * sin(a) * full) * high + 0.004 * sin(t * 9.0 + seed), cos(a) * full * wide * 0.5) + U * (0.006 * cut - 0.004 * (1.0 - cut) * over))
			tone.append((CRUST[1] as Color).lerp(CRUST[0], smoothstep(0.35, 1.0, over) * 0.75).lerp(CRUST[2], 0.55 * (1.0 - smoothstep(-0.6, 0.3, sin(a)))).lerp(Color("f3d59a"), cut * 0.85))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, BASE, true)
	place(first, at)


## The baker's crate: slats, a cloth over it, a paper bag with warm rolls looking out, two loaves beside it. The bag's mouth
## is at y 0.68.
func _bakery() -> ArrayMesh:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			board(Vector3(sx * 0.255, 0.215, sz * 0.185), Vector3(0.040, 0.43, 0.040), PLANK_OLD, Basis.IDENTITY, 0.006)
	for k in 3:
		var y := 0.075 + k * 0.140
		for s: float in [-1.0, 1.0]:
			board(Vector3(0, y, s * 0.212), Vector3(0.56, 0.105, 0.016), PLANK.darkened(0.06 * ((k + 1) % 2)), Basis.IDENTITY, 0.005)
			board(Vector3(s * 0.282, y, 0), Vector3(0.016, 0.105, 0.41), PLANK.darkened(0.05 + 0.05 * (k % 2)), Basis.IDENTITY, 0.005)
	block(Vector3(0, 0.22, 0), Vector3(0.53, 0.40, 0.39), Color("2c1f1a"))
	_planks(Vector3(0, 0.432, 0), Vector3(0.58, 0.018, 0.44), 4, PLANK)
	shade(0, func(p: Vector3): return 0.45 + 0.55 * smoothstep(0.0, 0.30, p.y))
	var rows := []
	var cols := []
	for j in 9:                                                                       # a checked cloth laid across it, hanging over in front
		var t := j / 8.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 13:
			var u := i / 6.0 - 1.0
			var z := -0.15 + t * 0.56
			var over := maxf(z - 0.224, 0.0)
			row.append(Vector3(u * 0.235 * (1.0 - 0.10 * over), 0.4445 + 0.003 * sin(u * 9.0 + t * 6.0) - over * 1.35, minf(z, 0.226) + over * (0.10 + 0.10 * sin(u * 7.0))))
			var check := (1 if i % 4 in [1, 2] else 0) + (1 if j % 4 in [1, 2] else 0)
			tone.append([Color("fbf5e8"), Color("dcb0a4"), Color("bf6a5c")][check])
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	_loaf(Transform3D(Basis(U, 0.5), Vector3(-0.185, 0.446, 0.055)), 0.22, 0.105, 0.085, 3, 0.4)
	_loaf(Transform3D(Basis(U, -0.35), Vector3(-0.14, 0.446, -0.105)), 0.24, 0.100, 0.080, 3, 1.7)
	rows = []                                                                         # the paper bag, its mouth crumpled
	cols = []
	for q: Array in [[0.0, 0.96], [0.05, 1.0], [0.12, 0.98], [0.17, 1.03], [0.20, 0.99], [0.232, 1.10]]:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		var t: float = float(q[0]) / 0.232
		for i in 21:
			var a := TAU * i / 20.0
			var c := Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.42), signf(sin(a)) * pow(absf(sin(a)), 0.42))
			var rough := (0.5 - _mark(Vector3(i % 20, q[0], 2.0))) * 0.012 * smoothstep(0.1, 0.8, t)
			row.append(Vector3(0.05 + c.x * (0.105 * float(q[1]) + rough), 0.447 + float(q[0]) + (0.012 * sin(a * 5.0) if t > 0.95 else 0.0), c.y * (0.070 * float(q[1]) + rough)))
			tone.append(Color("c9a478").lerp(Color("ecd2a6"), clampf(0.5 + 14.0 * rough + 0.3 * sin(a + 0.6), 0.0, 1.0)).lightened(0.14 if t > 0.95 else 0.0))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols, BASE, true)
	for k in 4:
		_loaf(Transform3D(Basis(U, 0.8 * k) * Basis(F, 0.35 * sin(k * 2.0)), Vector3(0.05 + 0.045 * cos(k * 1.7), 0.640 + 0.018 * (k % 2), 0.030 * sin(k * 1.7))), 0.100, 0.082, 0.066, 1, k)
	return build()


## The gardener's plank box, 1.9 m long, with its earth and a row of young leaves between the seven places.
func _row_box() -> ArrayMesh:
	for s: float in [-1.0, 1.0]:
		for k in 2:
			board(Vector3(0.004 * sin(k * 3.0 + s), 0.070 + k * 0.132, s * 0.268), Vector3(1.88, 0.126, 0.026), PLANK_OLD.lightened(0.05 * k), Basis.IDENTITY, 0.006)
			board(Vector3(s * 0.935, 0.070 + k * 0.132, 0), Vector3(0.026, 0.126, 0.52), PLANK_OLD.darkened(0.05), Basis.IDENTITY, 0.006)
			board(Vector3(s * 0.915, 0.140, (k * 2 - 1) * 0.250), Vector3(0.052, 0.29, 0.052), PLANK_OLD, Basis.IDENTITY, 0.008)
	shade(0, func(p: Vector3): return 0.5 + 0.5 * smoothstep(0.0, 0.2, p.y))
	var rows := []
	var cols := []
	for j in 7:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 29:
			var u := i / 14.0 - 1.0
			var v := j / 3.0 - 1.0
			var h := 0.020 * _mark(Vector3(i, j, 1)) + 0.018 * (1.0 - v * v)
			row.append(Vector3(u * 0.92, 0.228 + h, v * 0.250))
			tone.append(Color("4a3226").lerp(Color("7c5840"), clampf(h * 26.0, 0.0, 1.0)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	for k in 14:
		var c := Vector3(-0.85 + k * 0.131, 0.245, 0.16 * sin(k * 2.6))
		for e in 3:
			frond(c, (radial(k + e * 2.1) * 0.7 + U * 0.6) * 0.060, 0.013, BLADE.lightened(0.08 * (e % 2)), 0.3)
	return build()


## One flower of the row, from its foot up: its stalk, two leaves and a head whose face looks a little toward +z.
func _row_flower(k: int) -> ArrayMesh:
	var top := Vector3(0.012 * sin(k * 2.0), 0.455 + 0.02 * sin(k * 3.1), 0.012)
	cord(PackedVector3Array([Vector3.ZERO, Vector3(0.010 * sin(k * 1.3), 0.16, 0.0), Vector3(0.012 * sin(k * 2.0), 0.32, -0.004), top - U * 0.014]), 0.0062, STEM, BASE, 5)
	for e in 4:
		var a := k * 1.9 + e * 2.5
		frond(Vector3(0, 0.06 + e * 0.055, 0), radial(a) * (0.115 - 0.014 * e) + U * 0.075, 0.021 - 0.002 * e, BLADE.lightened(0.05 * (e % 2)), 0.35)
	var axis := Vector3(0.10 * sin(k * 2.3), 1.0, 0.42).normalized()
	match k % 4:
		0:
			poppy(top, axis, 0.074, k + 0.4, 0.95, [Color("8f3058"), Color("e06a94"), Color("ffa9bf")])
		1:
			marigold(top, axis, 0.072, k * 0.7)
		2:
			marigold(top, axis, 0.074, k * 0.5, DAISY)
		_:
			poppy(top, axis, 0.070, k + 1.9, 0.85, [Color("c5577c"), Color("f7a6bd"), Color("ffe0e2")])
	return build()


## Her bed under the sky, 0.82 x 1.9, the pillow at -z: a canvas on the grass, a woollen blanket with its corner turned back,
## a rolled coat for the head tied with two straps.
func _bedroll() -> ArrayMesh:
	var rows := []
	var cols := []
	for j in 15:
		var v := j / 7.0 - 1.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 9:
			var u := i / 4.0 - 1.0
			row.append(Vector3(u * (0.455 + 0.010 * sin(v * 6.0)), 0.022 + 0.014 * (1.0 - u * u) + 0.007 * sin(u * 5.0 + v * 7.0), v * (0.985 + 0.012 * sin(u * 4.0))))
			tone.append(Color("a4946e").lightened(0.10 * sin(u * 7.0 + v * 3.0)).darkened(0.16 if absf(u) > 0.9 or absf(v) > 0.95 else 0.0))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	rows = []
	cols = []
	for j in 23:                                                                      # the blanket: a check of three wools, soft waves
		var v := j / 22.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 21:
			var u := i / 10.0 - 1.0
			var side := smoothstep(0.80, 1.0, absf(u))
			var wave := 0.010 * sin(v * 13.0 + u * 2.5) + 0.008 * sin(u * 8.0 - v * 5.0)
			row.append(Vector3(u * (0.435 + 0.012 * sin(v * 17.0) * side), 0.034 + (0.078 + wave) * (1.0 - side * side) * (1.0 - 0.8 * smoothstep(0.93, 1.0, v)), -0.42 + v * 1.36))
			var c: Color = WOOL[1]
			if i % 7 in [2, 3]:
				c = WOOL[0]
			if j % 6 in [2, 3]:
				c = c.darkened(0.22) if i % 7 in [2, 3] else WOOL[0]
			if i % 7 == 5 or j % 6 == 5:
				c = c.lerp(Color("e8d8a8"), 0.55)
			tone.append(c.darkened(clampf(-wave * 14.0, 0.0, 0.2)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	rows = []
	cols = []
	for j in 5:                                                                       # its upper edge folded over, the pale lining outside
		var t := j / 4.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 13:
			var u := i / 6.0 - 1.0
			var lift := sin(PI * minf(t + 0.15, 1.0)) * 0.026
			row.append(Vector3(u * 0.440, 0.112 - 0.075 * smoothstep(0.80, 1.0, absf(u)) + lift, -0.435 + t * (0.20 + 0.10 * (u * 0.5 + 0.5)) + 0.008 * sin(u * 9.0)))
			tone.append(Color("e9dcc0").darkened(0.14 * (1.0 - t) + 0.05 * sin(u * 6.0)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	var lying := Basis(F, PI * 0.5)
	turn(Vector3(0, 0.150, -0.80), PackedVector2Array([Vector2(0.001, -0.395), Vector2(0.050, -0.398), Vector2(0.052, -0.388), Vector2(0.088, -0.392), Vector2(0.118, -0.372), Vector2(0.128, -0.20),
		Vector2(0.121, 0.0), Vector2(0.129, 0.21), Vector2(0.118, 0.372), Vector2(0.088, 0.392), Vector2(0.052, 0.388), Vector2(0.050, 0.398), Vector2(0.001, 0.395)]),
		[Color("6d3f6e"), Color("8b5a8c"), Color("5a3560"), Color("8b5a8c"), Color("a070a0"), Color("b083ae"), Color("a274a2"), Color("b083ae"), Color("a070a0"), Color("8b5a8c"), Color("5a3560"), Color("8b5a8c"), Color("6d3f6e")], 16, lying)
	for s: float in [-1.0, 1.0]:
		turn(Vector3(s * 0.205, 0.150, -0.80), PackedVector2Array([Vector2(0.126, -0.018), Vector2(0.134, -0.016), Vector2(0.134, 0.016), Vector2(0.126, 0.018)]),
			[LEATHER[0], LEATHER[1], LEATHER[2], LEATHER[0]], 16, lying)
		board(Vector3(s * 0.205, 0.176, -0.800 + 0.133), Vector3(0.050, 0.044, 0.010), GILT, Basis.IDENTITY, 0.004, BRASS)
	return build()
