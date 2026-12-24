extends "res://systems/byways/props_sky.gd"
## props_coast — the shy boat with its painted eyes (after the luzzu of Malta and the eyes on Aegean and Portuguese
## fishing boats, which look out for the crew), the tide rock, a mooring post, Simon's signboard.

const SEA_BLUE := Color("3f86c6")
const SUN_YELLOW := Color("f2c24b")
const BRICK := Color("c9553f")
const HULL := Color("f4ead6")


## The hull's half width and the height of keel and rim at u (0 stern … 1 bow).
static func _hull(u: float) -> Vector3:
	var w := 0.66 * pow(maxf(0.0, sin(PI * clampf(0.20 + 0.80 * u, 0.0, 1.0))), 0.62) * (1.0 - 0.10 * u)
	return Vector3(maxf(0.012, w), 0.05 + 0.34 * pow(maxf(0.0, u - 0.72) / 0.28, 2.0) * 0.8, 0.52 + 0.26 * pow(absf(u - 0.42) / 0.58, 2.0))


## A small double-ended rowing boat, bow along +z, floating with 0.2 m under water. "Eyes/L", "Eyes/R": the pupils.
static func eye_boat() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("eye_boat", func(k):
		var len := 3.5
		var rows := 7
		var cols := 18
		for inside in [false, true]:
			var shrink := 0.045 if inside else 0.0
			var first: int = k._p.size()
			for i in cols + 1:
				var u := float(i) / cols
				var h := _hull(u)
				for j in rows * 2 + 1:
					var v := (float(j) / rows) - 1.0        # -1 port rim, 0 keel, 1 starboard rim
					var a := absf(v)
					var x := signf(v) * maxf(0.0, h.x - shrink) * pow(a, 0.72)
					var y := lerpf(h.y + shrink, h.z, pow(a, 1.75))
					var col: Color = Color("b98a58") if inside else (BRICK if a < 0.42 else HULL if a < 0.60 else SUN_YELLOW if a < 0.74 else SEA_BLUE)
					var out := Vector3(signf(v) * (0.35 + a), -(1.1 - a), (u - 0.5) * 0.7).normalized()
					k.point(Vector3(x, y, (u - 0.5) * len), -out if inside else out, col, WOOD if inside else k.BASE, 0.0)
			var m := rows * 2 + 1
			for i in cols:
				for j in m - 1:
					var p := first + i * m + j
					if inside:
						k._tri.append_array(PackedInt32Array([p, p + 1, p + m, p + 1, p + m + 1, p + m]))
					else:
						k._tri.append_array(PackedInt32Array([p, p + m, p + 1, p + 1, p + m, p + m + 1]))
		for s in [-1.0, 1.0]:
			var rim := PackedVector3Array()
			var belt := PackedVector3Array()
			for i in 15:
				var u := i / 14.0
				var h := _hull(u)
				rim.append(Vector3(s * h.x, h.z + 0.012, (u - 0.5) * len))
				belt.append(Vector3(s * (h.x * 0.93 + 0.012), lerpf(h.y, h.z, 0.60), (u - 0.5) * len))
			k.cord(rim, 0.030, SUN_YELLOW.darkened(0.08), k.BASE, 6)
			k.cord(belt, 0.018, BRICK, k.BASE, 5)
			# rowlocks and an oar laid along the side
			k.lathe(Vector3(s * 0.62, 0.55, 0.12), PackedVector2Array([Vector2(0.030, 0.0), Vector2(0.026, 0.09), Vector2(0.004, 0.10)]), k.IRON, 8)
			k.cord(PackedVector3Array([Vector3(s * 0.34, 0.40, -1.25), Vector3(s * 0.40, 0.44, 0.2), Vector3(s * 0.26, 0.52, 1.15)]), 0.022, Color("cfa673"), k.BASE, 6)
			k.block(Vector3(s * 0.33, 0.395, -1.36), Vector3(0.13, 0.02, 0.34), BRICK.lightened(0.1), Basis(U, s * 0.05))
		# thwarts, stem and stern posts, bottom boards
		for z in [-0.80, 0.02, 0.84]:
			var w := _hull(z / len + 0.5).x
			k.block(Vector3(0, 0.36, z), Vector3(w * 1.82, 0.035, 0.24), SEA_BLUE.lightened(0.16), Basis.IDENTITY, WOOD)
		for i in 4:
			k.block(Vector3(-0.21 + 0.14 * i, 0.125, -0.05), Vector3(0.125, 0.022, 2.1), Color("a9794a").lightened(0.05 * (i % 2)), Basis.IDENTITY, WOOD)
		k.beam(Vector3(0, 0.34, 1.70), Vector3(0, 1.02, 1.88), 0.075, SEA_BLUE.darkened(0.1), k.BASE, 0.10)
		k.beam(Vector3(0, 0.14, -1.72), Vector3(0, 0.88, -1.82), 0.065, SEA_BLUE.darkened(0.1), k.BASE, 0.08)
		k.bead(Vector3(0, 1.05, 1.89), 0.060, 0.050, BRICK)
		# the old rope, eleven years of knots in it
		for i in 3:
			k.hoop(Vector3(0.04, 0.165 + 0.030 * i, 0.78), 0.16 - 0.012 * i, 0.030, k.ROPE, Basis.IDENTITY, 14, k.BASE)
		k.cord(PackedVector3Array([Vector3(0.0, 0.80, 1.80), Vector3(0.05, 0.52, 1.48), Vector3(0.05, 0.27, 0.95)]), 0.020, k.ROPE, k.BASE, 6)
		for s in [-1.0, 1.0]:
			var h := _hull(0.86)
			var c := Vector3(s * (h.x * 0.93 + 0.010), lerpf(h.y, h.z, 0.80), 0.36 * len)
			var face := Vector3(s * 0.90, 0.10, 0.42).normalized()
			k.lathe(c, PackedVector2Array([Vector2(0.125, 0.0), Vector2(0.118, 0.016), Vector2(0.004, 0.024)]), Color("fffaf0"), 18, k.BASE, k.axis_basis(face))
			k.cord(_brow(c + face * 0.02, face, s), 0.013, Color("3a2b33"), k.BASE, 5), 150.0))
	var eyes := Node3D.new()
	eyes.name = "Eyes"
	n.add_child(eyes)
	for s in [-1.0, 1.0]:
		var h := _hull(0.86)
		var face := Vector3(s * 0.90, 0.10, 0.42).normalized()
		var pupil := node("eye_boat_pupil_%d" % int(s), func(k):
			k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.056, 0.0), Vector2(0.050, 0.010), Vector2(0.004, 0.014)]), Color("2f6f9e"), 14, k.BASE, k.axis_basis(face))
			k.lathe(face * 0.010, PackedVector2Array([Vector2(0.032, 0.0), Vector2(0.027, 0.008), Vector2(0.004, 0.010)]), Color("1f1620"), 12, k.BRASS, k.axis_basis(face))
			k.bead(face * 0.020 + Vector3(0, 0.016, 0.012), 0.009, 0.009, Color("ffffff")), 110.0)
		pupil.name = "L" if s < 0.0 else "R"
		pupil.position = Vector3(s * (h.x * 0.93 + 0.010), lerpf(h.y, h.z, 0.80), 0.36 * 3.5) + face * 0.020
		pupil.set_meta("home", pupil.position)
		eyes.add_child(pupil)
	return n


## A lid over the painted eye: raised, a little worried.
static func _brow(c: Vector3, face: Vector3, s: float) -> PackedVector3Array:
	var x := U.cross(face).normalized()
	var y := face.cross(x)
	var out := PackedVector3Array()
	for i in 9:
		var a := PI * (0.08 + 0.84 * i / 8.0)
		out.append(c + x * cos(a) * 0.150 + y * (sin(a) * 0.130 + 0.030 * cos(a) * s))
	return out


## 0: it looks at her · 1: at anything but her.
static func set_eyes(n: Node3D, away: float) -> void:
	for p in n.get_node("Eyes").get_children():
		var home: Vector3 = p.get_meta("home")
		p.position = home + Vector3(0, 0.040 * away, -0.052 * away + 0.028 * (1.0 - away))


## A rock the tide has not covered yet, 10 m of it under water: standing room for one and a basket.
static func tide_rock() -> Node3D:
	return node("tide_rock", func(k):
		loft(k, _stack(13, 3.9, 1.40, Color("9d9486"), Color("5f5d5c")), 18, ROCK, func(col: Color, j: int, w: float) -> Color: return col.darkened(0.10 + 0.10 * sin(w * 3.0 + j * 1.9)) if j < 14 else col)
		for i in 9:      # mussels and weed along the water line
			var a := i * 0.7 + 0.2
			k.bead(Vector3(sin(a) * 1.42, 0.02 + 0.05 * sin(i * 2.0), cos(a) * 1.26), 0.10, 0.05, Color("39405a"))
			k.cord(PackedVector3Array([Vector3(sin(a + 0.3) * 1.38, 0.10, cos(a + 0.3) * 1.22), Vector3(sin(a + 0.32) * 1.52, -0.10, cos(a + 0.32) * 1.36), Vector3(sin(a + 0.36) * 1.66, -0.45, cos(a + 0.36) * 1.5)]), 0.035, Color("5f7a3f"), k.BASE, 4), 220.0)


## Rings of a sea-worn stack from 10 m down to 0.55 m over the water, wide at the foot, a level place on top.
static func _stack(n: int, foot: float, top: float, above: Color, below: Color) -> Array:
	var out: Array = []
	for i in n:
		var t := float(i) / (n - 1)
		var y := lerpf(-10.0, 0.42, 1.0 - pow(1.0 - t, 1.7))
		var r := lerpf(foot, top, pow(t, 0.7)) * (1.0 + 0.05 * sin(i * 2.3))
		var c := above.lerp(below, smoothstep(0.30, -0.15, y))
		out.append([Vector3(sin(i * 0.9), 0, cos(i * 1.1)) * 0.10 * (1.0 - t) + U * y, r, r * 0.88, c, c])
	out.append([Vector3(0, 0.52, 0), top * 0.90, top * 0.80, above.lightened(0.08), above.lightened(0.08)])
	out.append([Vector3(0, 0.56, 0), top * 0.62, top * 0.55, above.lightened(0.14), above.lightened(0.14)])
	out.append([Vector3(0, 0.565, 0), 0.02, 0.02, above.lightened(0.14), above.lightened(0.14)])
	return out


## Wicker basket with mussels, a scarf over it.
static func mussel_basket() -> Node3D:
	return node("mussel_basket", func(k):
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.23, 0.10), Vector2(0.25, 0.24), Vector2(0.22, 0.25), Vector2(0.19, 0.17), Vector2(0.004, 0.15)]), Color("b98a55"), 14)
		for i in 3:
			k.hoop(U * (0.05 + 0.08 * i), 0.205 + 0.020 * i, 0.012, Color("8d6539"), Basis.IDENTITY, 16, k.BASE)
		for i in 13:
			var a := i * 2.4
			var r := 0.17 * sqrt(fmod(i * 0.37, 1.0))
			k.bead(Vector3(sin(a) * r, 0.215 + 0.02 * sin(i), cos(a) * r), 0.045, 0.026, Color("2f3350").lightened(0.10 * (i % 3)), k.BRASS)
		k.cord(PackedVector3Array([Vector3(-0.23, 0.23, 0), Vector3(-0.15, 0.44, 0), Vector3(0.15, 0.44, 0), Vector3(0.23, 0.23, 0)]), 0.014, Color("8d6539"), k.BASE, 6), 70.0)


## A post to tie a boat to; `rope` hangs its loop on it, else a board says there is none.
static func mooring(rope = 1) -> Node3D:
	var n := Node3D.new()
	n.add_child(node("mooring_%d" % int(rope), func(k):
		k.lathe(Vector3(0, -1.2, 0), PackedVector2Array([Vector2(0.13, 0.0), Vector2(0.12, 2.10), Vector2(0.15, 2.14), Vector2(0.14, 2.22), Vector2(0.004, 2.25)]), GREYED.darkened(0.25), 10, WOOD)
		if int(rope) == 1:
			for i in 2:
				k.hoop(Vector3(0, 0.62 + 0.05 * i, 0), 0.15, 0.032, k.ROPE, Basis(R, 0.12), 14, k.BASE)
		else:
			k.block(Vector3(0, 0.62, 0.15), Vector3(0.72, 0.30, 0.03), Color("d8c19b"), Basis(F, 0.04), WOOD), 90.0))
	if int(rope) != 1:
		var l := word(G.t("byways.shy_boat.board"), 0.085, INK, "title", 24.0)
		l.position = Vector3(0, 0.62, 0.170)
		l.rotation.z = 0.04
		n.add_child(l)
	return n
