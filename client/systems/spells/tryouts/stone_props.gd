extends "res://systems/world/atelier_mesh.gd"
## The stone things two of the try-outs need, in the town's own atelier style (one mesh each, y = 0 on the grass).
## The hour plate with a hole for the sun: the light that falls through the ring is the hand of the clock. From real
## instruments: the hour plates of the Jantar Mantar in Jaipur, and the pierced gnomons of Italian churches (San
## Petronio in Bologna) that throw a spot of sun along a line in the floor. The well: a dressed kerb like the vere da
## pozzo of Venice, with a lid as heavy as a millstone.

const TOP := 0.32              # m: the plate's face
const RING_Y := 1.36           # the pierced ring's centre
const RING_R := 0.27           # its hole
const STAR := 0.78             # the copper star sits at this part of the radius, on +z
const LIP := 0.60              # the well's kerb
const LID := Vector2(0.86, 0.24)   # radius, height
const PLATE := Color("efdcb6")
const HOURS := Color("4c6a8c")
const COPPER := Color("e0713c")
const GREY := Color("b9b2a8")


## The hour plate of radius r, its copper star towards +z, the drawer's slot towards -z.
func dial(r: float) -> ArrayMesh:
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(r + 0.34, -0.9), Vector2(r + 0.34, 0.11), Vector2(r + 0.30, 0.15), Vector2(r, 0.15)]), STONE.darkened(0.20), 44)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(r, 0.13), Vector2(r, TOP - 0.03), Vector2(r - 0.03, TOP), Vector2(r * 0.94, TOP)]), STONE, 44)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(r * 0.94, TOP), Vector2(r * 0.92, TOP - 0.016), Vector2(r * 0.645, TOP - 0.016), Vector2(r * 0.625, TOP)]), HOURS, 44)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(r * 0.625, TOP), Vector2(r * 0.25, TOP)]), PLATE, 44)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(r * 0.25, TOP), Vector2(r * 0.24, TOP + 0.03), Vector2(0.002, TOP + 0.03)]), STONE.darkened(0.12), 30)
	for i in 48:
		if i % 4:
			var a := TAU * i / 48.0
			block(radial(a) * r * 0.967 + U * (TOP - 0.004), Vector3(0.018, 0.016, 0.05), DARK, Basis(U, a))
	for i in 12:
		var a := TAU * i / 12.0
		var d := radial(a)
		beam(d * r * 0.27 + U * TOP, d * r * 0.61 + U * TOP, 0.022, HOURS.lightened(0.12), BASE, 0.010)
		if i:
			block(d * r * STAR + U * (TOP - 0.010), Vector3(0.055 if i % 3 else 0.10, 0.018, r * 0.17), GILT, Basis(U, a), BRASS)
		bead(radial(a + TAU / 24.0) * r * STAR + U * (TOP - 0.010), 0.034, 0.014, CREAM)
	star(Vector3(0, TOP - 0.006, r * STAR), r * 0.150, DARK.darkened(0.2), BASE)
	star(Vector3(0, TOP + 0.004, r * STAR), r * 0.122, COPPER, BRASS)
	# the ring on its three bronze legs
	for i in 3:
		var d := radial(TAU * i / 3.0 + PI / 3.0)
		var leg := PackedVector3Array()
		for k in 7:
			var u := k / 6.0
			leg.append(d * lerpf(r * 0.235, RING_R + 0.075, 1.0 - pow(1.0 - u, 2.2)) + U * lerpf(TOP + 0.02, RING_Y - 0.05, u))
		cord(leg, 0.027, GILT.darkened(0.25), BRASS, 6)
		bead(leg[0] + U * 0.02, 0.07, 0.05, GILT, BRASS)
	lathe(U * RING_Y, PackedVector2Array([Vector2(RING_R, -0.06), Vector2(RING_R + 0.15, -0.06), Vector2(RING_R + 0.15, 0.05), Vector2(RING_R + 0.02, 0.06),
		Vector2(RING_R, 0.05), Vector2(RING_R, -0.06)]), PLATE.lightened(0.05), 30)
	hoop(U * (RING_Y + 0.063), RING_R + 0.025, 0.018, GILT, Basis.IDENTITY, 24)
	for i in 8:
		bead(radial(TAU * i / 8.0) * (RING_R + 0.152) + U * (RING_Y - 0.005), 0.026, 0.026, GILT, BRASS)
	# weather has been at it
	for i in 5:
		var a := 0.9 + i * 1.31
		flowers(radial(a) * (r + 0.46), 0.26 + 0.05 * (i % 3), 11 + i, [Color("f6d25a"), Color("e98ca6"), Color("fff2d8")][i % 3])
	return build()


## The drawer in the plate's step: closed at z = 0, it slides towards +z.
func drawer() -> ArrayMesh:
	block(Vector3(0, 0, -0.16), Vector3(0.46, 0.012, 0.34), OAK)
	for s in [-1.0, 1.0]:
		block(Vector3(0.225 * s, 0.045, -0.16), Vector3(0.018, 0.09, 0.34), OAK)
	block(Vector3(0, 0.055, 0.006), Vector3(0.50, 0.135, 0.03), STONE)
	bead(Vector3(0, 0.055, 0.036), 0.03, 0.03, GILT, BRASS)
	block(Vector3(0, 0.02, -0.16), Vector3(0.42, 0.03, 0.30), RED)
	return build()


func well() -> ArrayMesh:
	for i in 11:
		var a := TAU * i / 11.0
		var h := 0.47 + 0.02 * ((i * 7) % 3)
		block(radial(a) * 0.745 + U * (h * 0.5 - 0.25), Vector3(0.415, h + 0.5, 0.27), [STONE.darkened(0.10), GREY, STONE.darkened(0.22), GREY.darkened(0.08)][i % 4], Basis(U, a))
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.88, 0.47), Vector2(0.925, 0.49), Vector2(0.925, LIP - 0.04), Vector2(0.885, LIP), Vector2(0.60, LIP),
		Vector2(0.575, LIP - 0.03)]), STONE.lightened(0.04), 36)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.575, LIP - 0.03), Vector2(0.575, 0.30)]), DARK.darkened(0.35), 30)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.575, 0.30), Vector2(0.575, 0.02), Vector2(0.002, 0.02)]), Color("0d1020"), 30)
	for i in 9:
		var a := TAU * i / 9.0 + 0.2
		var d := radial(a) * (1.28 + 0.10 * ((i * 5) % 3))
		block(d - U * 0.045, Vector3(0.60 + 0.12 * (i % 2), 0.12, 0.44), GREY.darkened(0.05 * (i % 3)), Basis(U, a + 0.12 * ((i * 3) % 4 - 1.5)))
	ivy(Vector3(0.62, 0.55, 0.62), 0.44, 5, Vector3(1, 0, 1).normalized())
	ivy(Vector3(-0.86, 0.56, 0.12), 0.38, 9, Vector3(-1, 0, 0.1).normalized())
	for i in 4:
		var a := 0.5 + i * 1.62
		flowers(radial(a) * 1.02, 0.24 + 0.06 * (i % 2), 23 + i, [Color("c7b4ff"), Color("fff2d8")][i % 2])
	return build()


## The lid, its middle at the origin.
func lid() -> ArrayMesh:
	var h := LID.y * 0.5
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.002, -h), Vector2(LID.x - 0.06, -h), Vector2(LID.x, -h + 0.035), Vector2(LID.x, h - 0.045),
		Vector2(LID.x - 0.05, h), Vector2(0.58, h), Vector2(0.56, h - 0.022), Vector2(0.002, h - 0.022)]), GREY.lightened(0.10), 40)
	for i in 24:
		var a := TAU * i / 24.0
		block(radial(a) * (LID.x - 0.17) + U * (h + 0.001), Vector3(0.02, 0.010, 0.10 if i % 2 else 0.17), GREY.darkened(0.30), Basis(U, a))
	crescent(U * (h - 0.012), 0.44, CREAM)
	for p in [Vector3(0.16, 0, 0.20), Vector3(0.27, 0, 0.02), Vector3(0.14, 0, -0.16)]:
		star(p + U * (h - 0.012), 0.052, CREAM, BRASS)
	return build()


func star(p: Vector3, r: float, col: Color, kind := BASE) -> void:
	var c := _p.size()
	point(p, U, col, kind, 0.0)
	for i in 10:
		point(p + radial(TAU * i / 10.0) * (r if i % 2 == 0 else r * 0.43), U, col.darkened(0.0 if i % 2 == 0 else 0.10), kind, 0.0)
	for i in 10:
		_tri.append_array(PackedInt32Array([c, c + 1 + (i + 1) % 10, c + 1 + i]))


## Between a circle of radius r and one of 0.80 r set 0.42 r towards +x.
func crescent(p: Vector3, r: float, col: Color) -> void:
	const N := 24
	var from := _p.size()
	for i in N + 1:
		var u := i / float(N)
		var a := lerpf(0.878, TAU - 0.878, u)
		var b := lerpf(1.294, TAU - 1.294, u)
		point(p + Vector3(cos(a), 0, sin(a)) * r, U, col, BRASS, 0.0)
		point(p + Vector3(0.42 + 0.80 * cos(b), 0, 0.80 * sin(b)) * r, U, col.darkened(0.08), BRASS, 0.0)
	for i in N:
		var a := from + i * 2
		_tri.append_array(PackedInt32Array([a, a + 2, a + 1, a + 2, a + 3, a + 1]))


## What the lid was holding down: a round board on its screw, and on it a straw basket with three moon cakes in a cloth
## and a slip of paper tied to the handle. y = 0 is the board's face.
func basket() -> ArrayMesh:
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.55, -0.06), Vector2(0.55, -0.012), Vector2(0.538, 0.0), Vector2(0.002, 0.0)]), OAK, 30)
	for i in 5:
		var x := (i - 2) * 0.19
		var h := sqrt(0.53 * 0.53 - x * x)
		block(Vector3(x, 0.001, 0), Vector3(0.012, 0.006, h * 2.0), OAK.darkened(0.45))
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.06, -0.8), Vector2(0.06, -0.05)]), IRON, 8, BRASS)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.20, 0.0), Vector2(0.255, 0.10), Vector2(0.275, 0.19), Vector2(0.30, 0.20),
		Vector2(0.30, 0.225), Vector2(0.255, 0.225), Vector2(0.24, 0.12)]), ROPE, 22)
	for k in 3:
		hoop(Vector3(0, 0.045 + k * 0.055, 0), 0.226 + 0.018 * k, 0.012, ROPE.darkened(0.25), Basis.IDENTITY, 22, BASE)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.25, 0.17), Vector2(0.002, 0.185)]), RED, 18)
	for i in 3:
		var a := TAU * i / 3.0
		bead(radial(a) * 0.10 + U * 0.215, 0.085, 0.062, CREAM.darkened(0.04 * i))
	var arch := PackedVector3Array()
	for i in 11:
		var a := PI * i / 10.0
		arch.append(Vector3(cos(a) * 0.285, 0.20 + sin(a) * 0.34, 0))
	cord(arch, 0.018, OAK, BASE, 6)
	cord(PackedVector3Array([Vector3(0.05, 0.535, 0), Vector3(0.075, 0.51, 0.015), Vector3(0.085, 0.475, 0.02)]), 0.006, ROPE, BASE, 4)
	face(Vector3(0.02, 0.28, 0.02), Vector3(0.15, 0.28, 0.05), Vector3(0.15, 0.48, 0.05), Vector3(0.02, 0.48, 0.02), CREAM)
	face(Vector3(0.15, 0.28, 0.049), Vector3(0.02, 0.28, 0.019), Vector3(0.02, 0.48, 0.019), Vector3(0.15, 0.48, 0.049), CREAM)
	return build()
