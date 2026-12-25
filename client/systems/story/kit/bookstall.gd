extends "res://systems/story/kit/wares.gd"
## The bookstall by the road, half a year on (chapter three's last scene; placed by flowers_beats.gd): a planked trestle
## under a striped awning, old books in a row and in stacks, one lying open, the monthly paper under a stone. The customer
## stands on the -z side.
##   Bookstall.model() → ArrayMesh     the whole stall, 2.5 x 2.4 x 1.3 m

const BINDINGS := [Color("8f3b30"), Color("2f5079"), Color("5f7040"), Color("b98d4a"), Color("553f68"), Color("2f716b"), Color("84303f"), Color("c9b68e"), Color("3c4660")]
const LEAVES := Color("efe3c6")
const GOLD := Color("dcae58")
const AWNING := [Color("94608a"), Color("f1e8d6")]


static func model() -> ArrayMesh:
	return _once("bookstall", func(): return new()._bookstall())


func _bookstall() -> ArrayMesh:
	_planks(Vector3(0, 0.878, 0), Vector3(2.24, 0.044, 0.88), 5, PLANK_OLD.lightened(0.10))
	for sx: float in [-1.0, 1.0]:                                                    # two trestles, a board between them
		for sz: float in [-1.0, 1.0]:
			board(Vector3(sx * 0.94, 0.43, sz * 0.31), Vector3(0.060, 0.88, 0.060), PLANK_OLD, Basis(R, -sz * 0.10), 0.008)
			board(Vector3(sx * 1.12, 1.13, sz * 0.42), Vector3(0.058, 2.27, 0.058), PLANK_OLD.darkened(0.12), Basis(F, sx * 0.006), 0.008)
		board(Vector3(sx * 0.94, 0.82, 0), Vector3(0.056, 0.070, 0.78), PLANK_OLD)
		board(Vector3(sx * 0.94, 0.24, 0), Vector3(0.040, 0.060, 0.66), PLANK_OLD)
		board(Vector3(sx * 1.12, 2.235, 0), Vector3(0.050, 0.056, 1.10), PLANK_OLD.darkened(0.12), Basis(R, -0.18))
	board(Vector3(0, 0.285, 0), Vector3(1.96, 0.024, 0.42), PLANK_OLD.darkened(0.08))
	shade(0, func(p: Vector3): return (0.42 + 0.58 * smoothstep(0.10, 0.86, p.y)) if p.y < 0.855 else 1.0)
	_awning()
	_shelf()
	_table_books()
	_monthlies(Transform3D(Basis(U, 0.04), Vector3(0.66, 0.901, -0.06)))
	return build()


## Striped cloth over the frame: it sags between the beams and hangs over the customer's side with a scalloped edge.
func _awning() -> void:
	var stripes := 8
	var wide := 2.62
	var rows := []
	var cols := []
	var run := [[0.60, 2.375, 0.0], [0.42, 2.350, 0.0], [0.14, 2.290, 0.034], [-0.14, 2.240, 0.034], [-0.42, 2.200, 0.0], [-0.60, 2.165, 0.004],
		[-0.612, 2.120, 0.0], [-0.618, 2.060, 0.0], [-0.620, 1.985, 0.0]]
	for j in run.size():
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in stripes:
			for e in 4:
				var x := ((i + e / 3.0) / stripes - 0.5) * wide
				var arch := sin(PI * e / 3.0)
				var y: float = float(run[j][1]) - float(run[j][2]) * (1.0 - pow(absf(x) / (wide * 0.5), 3.0)) - (0.010 * arch if j > 0 and j < 5 else 0.0)
				var z: float = run[j][0]
				if j > 5:
					z += 0.010 * sin(x * 9.0 + j)
				if j == run.size() - 1:
					y -= 0.050 * arch - 0.018
				row.append(Vector3(x, y, z))
				var c: Color = AWNING[i % 2]
				tone.append(c.darkened(0.10 * (1.0 - arch)).darkened(0.12 if j == 6 else 0.0).lightened(0.05 * sin(i * 3.0 + j)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
	for sx: float in [-1.0, 1.0]:                                                    # tied to the posts
		cord(PackedVector3Array([Vector3(sx * 1.15, 2.20, -0.45), Vector3(sx * 1.17, 2.10, -0.47), Vector3(sx * 1.15, 1.98, -0.46)]), 0.005, ROPE, BASE, 4)


## A bound book standing at the origin with its back to -z: w thick, h high, d deep.
func _book(at: Transform3D, w: float, h: float, d: float, dye: Color, k: int) -> void:
	var first := _p.size()
	for s: float in [-1.0, 1.0]:
		block(Vector3(s * (w * 0.5 - 0.002), h * 0.5, 0), Vector3(0.004, h, d), dye)
	block(Vector3(0, h * 0.5 - 0.001, 0.003), Vector3(w - 0.008, h - 0.012, d - 0.012), LEAVES.darkened(0.05 * (k % 3)))
	var back := func(y0: float, y1: float, out: float, col: Color) -> void:
		var rows := []
		var cols := []
		for y: float in [y0, y1]:
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			for i in 5:
				var a := PI * (i / 4.0 - 0.5)
				row.append(Vector3(sin(a) * (w * 0.5 + out * 0.5), y, -d * 0.5 - cos(a) * minf(w * 0.32, 0.014) - out))
				tone.append(col.lightened(0.10 * cos(a)))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
	back.call(0.0, h, 0.0, dye)
	var bare := _p.size()
	for y: float in [0.14, 0.80] if k % 3 else [0.10, 0.62, 0.86]:
		back.call(h * y, h * y + 0.006, 0.0012, GOLD)
	if k % 2:
		back.call(h * 0.60, h * 0.72, 0.0010, dye.darkened(0.45) if dye.get_luminance() > 0.3 else LEAVES.darkened(0.12))
	unlined(bare)
	shade(first, func(p: Vector3): return 0.60 + 0.40 * smoothstep(0.0, h * 0.35, p.y))
	place(first, at)


## The row between two ends, its last books leaning; more of them in a crate on the lower board.
func _shelf() -> void:
	var x := -1.04
	for k in 13:
		var w := 0.030 + 0.024 * _mark(Vector3(k, 1, 0))
		var h := 0.205 + 0.085 * _mark(Vector3(k, 2, 0))
		var lean: float = 0.0 if k < 10 else [0.10, 0.17, 0.22][k - 10]
		x += w * 0.5 + (h * sin(lean) * 0.35 if lean > 0.0 else 0.0)
		_book(Transform3D(Basis(F, lean) * Basis(U, 0.05 * sin(k * 2.1)), Vector3(x + 0.004, 0.901, -0.20 + 0.012 * sin(k * 3.7))), w, h, 0.150 + 0.03 * _mark(Vector3(k, 3, 0)),
			BINDINGS[(k * 5 + 1) % BINDINGS.size()], k)
		x += w * 0.5 + 0.003
	var box := _p.size()
	for s: float in [-1.0, 1.0]:
		board(Vector3(0, 0.09, s * 0.125), Vector3(0.50, 0.15, 0.014), PLANK, Basis.IDENTITY, 0.004)
		board(Vector3(s * 0.245, 0.09, 0), Vector3(0.014, 0.17, 0.24), PLANK.darkened(0.08), Basis.IDENTITY, 0.004)
	for k in 7:
		_book(Transform3D(Basis(F, 0.03 * sin(k * 2.0)), Vector3(-0.20 + k * 0.062, 0.02, 0)), 0.044, 0.19 + 0.05 * _mark(Vector3(k, 5, 0)), 0.16, BINDINGS[(k * 4 + 2) % BINDINGS.size()], k)
	place(box, Transform3D(Basis(U, 0.10), Vector3(-0.42, 0.298, -0.02)))


## Two stacks lying, their backs to the customer, and one book open on them.
func _table_books() -> void:
	var y := 0.901
	for k in 5:
		var w := 0.030 + 0.020 * _mark(Vector3(k, 7, 0))
		_book(Transform3D(Basis(U, 0.22 * sin(k * 2.3 + 0.4)) * Basis(F, PI * 0.5), Vector3(0.11 + 0.10, y + w * 0.5, -0.17)), w, 0.22 - 0.012 * k, 0.165 - 0.006 * k, BINDINGS[(k * 7 + 3) % BINDINGS.size()], k + 20)
		y += w + 0.001
	y = 0.901
	for k in 3:
		var w := 0.036 + 0.018 * _mark(Vector3(k, 9, 0))
		_book(Transform3D(Basis(U, 0.35 + 0.18 * sin(k * 3.1)) * Basis(F, PI * 0.5), Vector3(0.42, y + w * 0.5, 0.20)), w, 0.24, 0.18, BINDINGS[(k * 4) % BINDINGS.size()], k + 30)
		y += w + 0.001
	var open := _p.size()
	for s: float in [-1.0, 1.0]:                                                      # open pages, a picture on one of them
		var rows := []
		var cols := []
		for j in 2:
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			for i in 6:
				var t := i / 5.0
				row.append(Vector3(s * t * 0.125, 0.012 + 0.018 * sin(PI * minf(t * 1.25 + 0.12, 1.0)) * (1.0 - 0.35 * t), (j - 0.5) * 0.19))
				tone.append(LEAVES.darkened(0.26 * (1.0 - smoothstep(0.0, 0.35, t))).lightened(0.05))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
		var ink := _p.size()
		for i in 7:
			var z := -0.070 + i * 0.022
			if s > 0.0 and i < 4:
				continue
			face(Vector3(s * 0.030, 0.0325, z - 0.0013), Vector3(s * 0.030, 0.0325, z + 0.0013), Vector3(s * 0.105, 0.0245, z + 0.0013), Vector3(s * 0.105, 0.0245, z - 0.0013), Color("8a7a70"))
		if s > 0.0:
			for r: Array in [[0.030, Color("6f97b8")], [0.021, Color("e8d9a8")], [0.013, Color("b0563f")]]:
				_inlaid(Vector3(0.066, 0.0305 + 0.0012 * (0.030 - r[0]) * 60.0, -0.044), r[0], r[1])
		unlined(ink)
	board(Vector3(0, 0.005, 0), Vector3(0.262, 0.008, 0.204), BINDINGS[0], Basis.IDENTITY, 0.003, BASE)
	place(open, Transform3D(Basis(U, 0.42), Vector3(0.40, y + 0.002, 0.19)))


## A small round picture lying on a page.
func _inlaid(c: Vector3, r: float, col: Color) -> void:
	for i in 8:
		face(c, c + radial(TAU * (i + 1) / 8.0) * r, c + radial(TAU * i / 8.0) * r, c, col)


## The monthly paper: a pile of folded sheets, its head and columns printed, a round stone on it against the wind.
func _monthlies(at: Transform3D) -> void:
	var first := _p.size()
	for k in 7:
		var rows := []
		var cols := []
		var turnk := Basis(U, 0.05 * sin(k * 2.7))
		for j in 4:
			var row := PackedVector3Array()
			var tone := PackedColorArray()
			for i in 4:
				var u := i / 3.0 - 0.5
				var v := j / 3.0 - 0.5
				var corner := 0.010 * smoothstep(0.55, 0.95, absf(u) + absf(v)) * (1.0 + sin(k * 3.0 + u * 7.0))
				row.append(turnk * Vector3(u * 0.31, 0.004 + k * 0.0085 + (corner if k == 6 else 0.0) + (0.004 if j == 3 else 0.0), -v * 0.42))
				tone.append(Color("e2dac6").lightened(0.10 * (k % 2)).darkened(0.12 * absf(u)))
			rows.append(row)
			cols.append(tone)
		sheet(rows, cols)
	var y := 0.0615
	var ink := _p.size()
	face(Vector3(-0.115, y, 0.182), Vector3(0.115, y, 0.182), Vector3(0.115, y, 0.150), Vector3(-0.115, y, 0.150), Color("4a4350"))
	for r in 11:
		for c in 3:
			var x := -0.118 + c * 0.082
			var z := 0.132 - r * 0.028
			if r < 4 and c == 2:
				continue
			face(Vector3(x, y, z), Vector3(x + 0.070 - 0.022 * _mark(Vector3(r, c, 4)), y, z), Vector3(x + 0.070 - 0.022 * _mark(Vector3(r, c, 4)), y, z - 0.006), Vector3(x, y, z - 0.006), Color("978d8c"))
	face(Vector3(0.046, y, 0.134), Vector3(0.118, y, 0.134), Vector3(0.118, y, 0.040), Vector3(0.046, y, 0.040), Color("8d95a0"))
	unlined(ink)
	var stone := _p.size()
	turn(Vector3.ZERO, PackedVector2Array([Vector2(0.030, 0.0), Vector2(0.050, 0.012), Vector2(0.054, 0.028), Vector2(0.040, 0.046), Vector2(0.018, 0.054), Vector2(0.001, 0.055)]),
		[Color("6f6c70"), Color("8f8b8a"), Color("a7a29c"), Color("bdb7ac"), Color("c6c0b4"), Color("c6c0b4")], 11)
	place(stone, Transform3D(Basis(U, 0.5) * Basis.from_scale(Vector3(1.25, 0.85, 0.95)), Vector3(-0.02, 0.058, -0.075)))
	place(first, at)
