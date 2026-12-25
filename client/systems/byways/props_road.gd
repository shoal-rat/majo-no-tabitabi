extends "res://systems/byways/props.gd"
## props_road — the byways' things of the road: the two half bridges and the footbridge at the broken one, bread that swims,
## a postman's bag and box, the stones that walk, pegs and a stone that keeps warm. (props.gd: how.)

const RIVER_BLUE := Color("4f7f9b")
const POST_RED := Color("b8433e")
const MUD := Color("7a5a48")


# ---- 5: the bridge ---------------------------------------------------------------------------------------------------

## Half a bridge: a deck of old planks on trestles, 3 m wide, from the end over the river (the origin) `len` metres back
## to the bank (local -z). No rail near the end, for whoever has long timber to carry; `cloth` is the bakery's flag.
static func quay(o = {}) -> Node3D:
	var L := float(o.get("len", 12.5))
	var col := Color(str(o.get("cloth", "#4f7f9b")))
	return node("quay_%d_%s" % [int(L * 10.0), col.to_html(false)], func(k):
		var m := int(L / 0.30)
		for i in m:
			var old := 0.5 + 0.5 * sin(i * 12.9)
			k.block(Vector3(0.03 * sin(i * 4.1), -0.04 + 0.008 * sin(i * 7.7), -(i + 0.5) * L / m), Vector3(3.0 + 0.16 * sin(i * 2.7), 0.075, L / m - 0.028),
				GREYED.darkened(0.20 * old).lerp(BEAM.lightened(0.25), 0.55 if i % 11 == 4 else 0.0), Basis(F, 0.007 * sin(i * 3.3)) * Basis(U, 0.006 * sin(i * 5.1)), WOOD)
		for x in [-1.15, 0.0, 1.15]:
			k.beam(Vector3(x, -0.17, 0.02), Vector3(x, -0.17, -L), 0.16, GREYED.darkened(0.34), WOOD, 0.20)
		var n := int(L / 3.2)
		for i in n:
			var z := -0.35 - i * 3.2
			k.beam(Vector3(-1.62, -0.33, z), Vector3(1.62, -0.33, z), 0.17, GREYED.darkened(0.28), WOOD)
			for x in [-1.0, 1.0]:
				k.beam(Vector3(x * 1.75, -6.4, z), Vector3(x * 1.2, -0.3, z), 0.21, GREYED.darkened(0.40), WOOD)
				k.beam(Vector3(x * 1.45, -2.9, z), Vector3(-x * 1.24, -0.6, z), 0.09, GREYED.darkened(0.30), WOOD)
				k.hoop(Vector3(x * 1.245, -0.72, z), 0.135, 0.028, k.ROPE, Basis.IDENTITY, 10)
		for x in [-1.0, 1.0]:
			var tops := PackedVector3Array()
			for i in range(1, n):
				var z := -0.35 - i * 3.2
				k.beam(Vector3(x * 1.42, -0.3, z), Vector3(x * 1.42, 0.98, z), 0.10, GREYED.darkened(0.16), WOOD)
				k.bead(Vector3(x * 1.42, 1.01, z), 0.075, 0.05, GREYED)
				tops.append(Vector3(x * 1.42, 0.88, z))
			for i in tops.size() - 1:
				var mid := (tops[i] + tops[i + 1]) * 0.5 - U * 0.16
				k.cord(PackedVector3Array([tops[i], tops[i].lerp(mid, 0.55) - U * 0.03, mid, tops[i + 1].lerp(mid, 0.55) - U * 0.03, tops[i + 1]]), 0.024, k.ROPE)
		k.beam(Vector3(-1.42, -0.3, -0.35), Vector3(-1.42, 2.35, -0.35), 0.085, GREYED.darkened(0.10), WOOD)
		k.face(Vector3(-1.40, 2.30, -0.35), Vector3(-0.62, 2.18, -0.35), Vector3(-0.70, 1.78, -0.35), Vector3(-1.40, 1.80, -0.35), col, k.SILK, 0.0, 0.22)
		k.face(Vector3(-0.62, 2.18, -0.35), Vector3(-1.40, 2.30, -0.35), Vector3(-1.40, 1.80, -0.35), Vector3(-0.70, 1.78, -0.35), col.darkened(0.08), k.SILK, 0.22, 0.0)
		k.bead(Vector3(-1.42, 2.38, -0.35), 0.06, 0.05, k.GILT, k.BRASS), 260.0)


## The bridge that stayed: `span` metres along local z from the origin, 1.7 wide, a rope rail and lantern posts (nodes
## "Lantern0…"). Slightly arched, as things are that two people built from both ends.
static func footbridge(span = 9.3) -> Node3D:
	var L := float(span)
	var n := Node3D.new()
	var rise := func(t: float) -> float: return 0.34 * sin(t * PI)
	n.add_child(node("footbridge_%d" % int(L * 10.0), func(k):
		var m := int(L / 0.29)
		for i in m:
			var t := (i + 0.5) / m
			k.block(Vector3(0.012 * sin(i * 5.0), float(rise.call(t)) - 0.03, t * L), Vector3(1.72 + 0.06 * sin(i * 2.7), 0.06, 0.255), BEAM.lightened(0.045 * (i % 4)), Basis(R, -0.34 * PI / L * cos(t * PI)), WOOD)
		for x in [-0.66, 0.66]:
			for i in 8:
				var a := i / 8.0
				var b := (i + 1) / 8.0
				k.beam(Vector3(x, float(rise.call(a)) - 0.16, a * L), Vector3(x, float(rise.call(b)) - 0.16, b * L), 0.17, BEAM.darkened(0.18), WOOD, 0.19)
		for x in [-0.90, 0.90]:
			var tops := PackedVector3Array()
			for i in 6:
				var t := i / 5.0
				var y: float = rise.call(t)
				k.beam(Vector3(x, y - 0.22, t * L), Vector3(x, y + 1.0, t * L), 0.08, BEAM, WOOD)
				k.bead(Vector3(x, y + 1.03, t * L), 0.065, 0.05, k.GILT, k.BRASS)
				tops.append(Vector3(x, y + 0.93, t * L))
			for i in 5:
				var mid := (tops[i] + tops[i + 1]) * 0.5 - U * 0.13
				k.cord(PackedVector3Array([tops[i], tops[i].lerp(mid, 0.55) - U * 0.02, mid, tops[i + 1].lerp(mid, 0.55) - U * 0.02, tops[i + 1]]), 0.022, k.ROPE)
			for i in 5:
				var c := (tops[i] + tops[i + 1]) * 0.5
				if (i + int(x > 0.0)) % 2 == 0:
					k.face(c + Vector3(0, -0.12, -0.20), c + Vector3(0, -0.12, 0.20), c + Vector3(0, -0.42, 0.17), c + Vector3(0, -0.40, -0.17), RIVER_BLUE if x < 0.0 else Color("d9805c"), k.SILK, 0.0, 0.10), 240.0))
	for i in 2:
		var l := lantern()
		l.name = "Lantern%d" % i
		l.position = Vector3(-0.98 if i == 0 else 0.98, float(rise.call(0.2 + 0.6 * i)) + 0.98, L * (0.2 + 0.6 * i))
		l.scale = Vector3.ONE * 0.85
		n.add_child(l)
	return n


## Bread that fell in: a loaf on the water, a little proud of itself.
static func wet_loaf() -> Node3D:
	return node("wet_loaf", func(k):
		_loaf(k, Vector3(0, -0.05, 0), 1.5, 0.0, Color("b98350"))
		k.hoop(Vector3(0, 0.0, 0), 0.34, 0.012, Color("e8f4fb"), Basis.IDENTITY, 14, k.BASE), 90.0)


## A barrow of bread for the first crossing (origin at the wheel's foot, handles towards -z).
static func bread_barrow() -> Node3D:
	return node("bread_barrow", func(k):
		k.hoop(Vector3(0, 0.27, 0.62), 0.25, 0.035, BEAM.darkened(0.2), Basis(F, PI * 0.5), 16, WOOD)
		for i in 6:
			k.beam(Vector3(0, 0.27, 0.62), Vector3(0, 0.27, 0.62) + Basis(R, TAU * i / 6.0) * (U * 0.24), 0.03, BEAM, WOOD)
		k.beam(Vector3(-0.12, 0.27, 0.62), Vector3(0.12, 0.27, 0.62), 0.04, k.IRON)
		for x in [-1.0, 1.0]:
			k.beam(Vector3(x * 0.13, 0.28, 0.66), Vector3(x * 0.30, 0.60, -0.95), 0.05, BEAM, WOOD)
			k.beam(Vector3(x * 0.24, 0.42, -0.28), Vector3(x * 0.26, 0.0, -0.34), 0.045, BEAM, WOOD)
		k.block(Vector3(0, 0.45, 0.02), Vector3(0.58, 0.04, 0.92), BEAM, Basis(R, 0.17), WOOD)
		for x in [-1.0, 1.0]:
			k.block(Vector3(x * 0.32, 0.58, 0.02), Vector3(0.035, 0.27, 0.95), BEAM.lightened(0.06), Basis(F, -x * 0.24) * Basis(R, 0.17), WOOD)
		k.block(Vector3(0, 0.52, 0.49), Vector3(0.66, 0.28, 0.035), BEAM.lightened(0.04), Basis(R, 0.30), WOOD)
		for i in 7:
			_loaf(k, Vector3(((i % 3) - 1) * 0.17, 0.52 + 0.11 * int(i / 3.0) - 0.04 * int(int(i / 3.0) == 2), -0.22 + 0.21 * (i % 4) * 0.8), 1.0, i * 0.9, CRUST.lightened(0.06 * (i % 3)))
		k.face(Vector3(-0.33, 0.70, -0.36), Vector3(0.33, 0.70, -0.36), Vector3(0.35, 0.56, -0.44), Vector3(-0.35, 0.56, -0.44), LINEN, k.SILK, 0.0, 0.04), 110.0)


## Bread of the day in a crate: stout loaves (kind 0) or rolls light as air under a sheet of paper (1).
static func bread_crate(kind = 0) -> Node3D:
	var rolls := int(kind) == 1
	return node("bread_crate_%d" % int(kind), func(k):
		k.block(Vector3(0, 0.04, 0), Vector3(0.86, 0.05, 0.56), BEAM, Basis.IDENTITY, WOOD)
		for x in [-1.0, 1.0]:
			for y in 2:
				k.block(Vector3(x * 0.42, 0.13 + y * 0.13, 0), Vector3(0.03, 0.10, 0.56), BEAM.lightened(0.05 * y), Basis.IDENTITY, WOOD)
		for z in [-1.0, 1.0]:
			for y in 2:
				k.block(Vector3(0, 0.13 + y * 0.13, z * 0.27), Vector3(0.86, 0.10, 0.03), BEAM.lightened(0.04 + 0.05 * y), Basis.IDENTITY, WOOD)
		for i in 8:
			var p := Vector3(-0.29 + 0.19 * (i % 4), 0.28 + 0.03 * sin(i * 2.0), -0.12 + 0.23 * int(i / 4.0))
			if rolls:
				k.lathe(p, PackedVector2Array([Vector2(0.004, 0), Vector2(0.075, 0.01), Vector2(0.085, 0.05), Vector2(0.05, 0.10), Vector2(0.004, 0.12)]), Color("f0c987"), 10)
				k.hoop(p + U * 0.06, 0.07, 0.012, Color("fff3dc"), Basis(R, 0.5), 10, k.BASE)
			else:
				_loaf(k, p, 1.05, 0.5 + i * 0.7, Color("8f5a35").lightened(0.05 * (i % 3)))
		if rolls:
			k.face(Vector3(-0.34, 0.44, -0.24), Vector3(0.30, 0.45, -0.26), Vector3(0.34, 0.43, 0.22), Vector3(-0.30, 0.42, 0.24), PAPER, k.SILK, 0.0, 0.05), 90.0)


## Mona's bread, three days in the making and solid all through: a round loaf, a cross in the crust, flour on its back
## (origin in its middle; it takes two arms).
static func sour_loaf() -> Node3D:
	return node("sour_loaf", func(k):
		var crust := Color("8a4f2a")
		k.lathe(U * -0.085, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.135, 0.0), Vector2(0.178, 0.045), Vector2(0.172, 0.095), Vector2(0.120, 0.145), Vector2(0.055, 0.168), Vector2(0.004, 0.172)]), crust, 18)
		for i in 26:
			var a := 2.39996 * i
			var r := 0.030 + 0.135 * sqrt(i / 26.0)
			var h := 0.088 - 1.55 * r * r
			k.bead(Vector3(sin(a) * r, h, cos(a) * r), 0.024, 0.006, Color("f2e2c4") if i % 4 else Color("d9a066"))
		for yaw in [0.35, 0.35 + PI * 0.5]:
			var d := Basis(U, yaw) * R
			k.cord(PackedVector3Array([d * -0.125 + U * 0.066, d * -0.06 + U * 0.090, U * 0.096, d * 0.06 + U * 0.090, d * 0.125 + U * 0.066]), 0.013, Color("f0cd94"), k.BASE, 6), 90.0)


## Bart's roll: a curl of dough as light as it looks, cream in the turns, a sheet of paper that keeps it from leaving.
static func sweet_roll() -> Node3D:
	return node("sweet_roll", func(k):
		for i in 8:
			var a := TAU * i / 8.0
			var b := TAU * (i + 1) / 8.0
			var p: Vector3 = k.radial(a) * (0.205 if i % 2 else 0.165) + U * (0.012 if i % 2 else -0.040)
			var q: Vector3 = k.radial(b) * (0.165 if i % 2 else 0.205) + U * (-0.040 if i % 2 else 0.012)
			k.face(p, q, U * -0.060, U * -0.060, PAPER.darkened(0.05 * (i % 2)), k.SILK, 0.22, 0.22)
		k.lathe(U * -0.055, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.105, 0.004), Vector2(0.132, 0.040), Vector2(0.118, 0.080), Vector2(0.050, 0.098), Vector2(0.004, 0.100)]), Color("e3a75c"), 18)
		var curl := PackedVector3Array()
		for i in 34:
			var t := i / 33.0
			var a := t * TAU * 2.4
			var r := lerpf(0.012, 0.112, t)
			curl.append(Vector3(sin(a) * r, lerpf(0.058, 0.026, t * t), cos(a) * r))
		k.cord(curl, 0.013, Color("fff4dd"), k.BASE, 6)
		for i in 9:
			var a := 2.39996 * i
			k.bead(Vector3(sin(a) * 0.032 * sqrt(float(i)), 0.054 - 0.0022 * i, cos(a) * 0.032 * sqrt(float(i))), 0.009, 0.007, Color("fffaf0")), 90.0)


## A kitchen chair carried out of doors: rush seat, one leg shorter, a cushion somebody has sat flat.
static func door_chair() -> Node3D:
	return node("door_chair", func(k):
		for x in [-1.0, 1.0]:
			k.beam(Vector3(x * 0.21, 0, 0.20), Vector3(x * 0.20, 0.46, 0.18), 0.045, BEAM, WOOD)
			k.beam(Vector3(x * 0.21, 0, -0.20), Vector3(x * 0.22, 1.02, -0.27), 0.045, BEAM, WOOD)
			k.beam(Vector3(x * 0.21, 0.20, 0.19), Vector3(x * 0.21, 0.22, -0.21), 0.025, BEAM.lightened(0.08), WOOD)
		k.block(Vector3(0, 0.46, 0), Vector3(0.47, 0.05, 0.45), Color("d9b672"), Basis.IDENTITY, WOOD)
		k.lathe(Vector3(0, 0.485, 0.0), PackedVector2Array([Vector2(0.004, 0), Vector2(0.19, 0.0), Vector2(0.20, 0.03), Vector2(0.14, 0.055), Vector2(0.004, 0.045)]), Color("a7586a"), 14, k.BASE)
		for y in [0.66, 0.80, 0.94]:
			k.block(Vector3(0, y, -0.235 - 0.05 * (y - 0.6)), Vector3(0.42, 0.055, 0.022), BEAM.lightened(0.06), Basis(R, -0.12), WOOD), 90.0)


# ---- 6: the postman --------------------------------------------------------------------------------------------------

## A postman's cap: blue, a leather peak, a brass horn over it.
static func post_cap() -> Node3D:
	return node("post_cap", func(k):
		var blue := Color("35517f")
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.132, -0.01), Vector2(0.134, 0.045), Vector2(0.158, 0.085), Vector2(0.140, 0.112), Vector2(0.004, 0.120)]), blue, 20)
		k.hoop(Vector3(0, 0.022, 0), 0.136, 0.012, POST_RED, Basis.IDENTITY, 20, k.BASE)
		for i in 7:
			var a := (i - 3.0) * 0.27
			var b := (i - 2.0) * 0.27
			if i < 6:
				k.face(Vector3(sin(a) * 0.130, 0.002, cos(a) * 0.130), Vector3(sin(b) * 0.130, 0.002, cos(b) * 0.130), Vector3(sin(b) * 0.196, -0.026, cos(b) * 0.196), Vector3(sin(a) * 0.196, -0.026, cos(a) * 0.196), Color("2c2430"))
				k.face(Vector3(sin(b) * 0.130, -0.002, cos(b) * 0.130), Vector3(sin(a) * 0.130, -0.002, cos(a) * 0.130), Vector3(sin(a) * 0.196, -0.030, cos(a) * 0.196), Vector3(sin(b) * 0.196, -0.030, cos(b) * 0.196), Color("2c2430"))
		k.hoop(Vector3(0, 0.062, 0.148), 0.018, 0.006, k.GILT, Basis(R, PI * 0.5), 10), 60.0)


## The bag set down: leather, a flap, a brass horn on it, letters looking out.
static func mailbag() -> Node3D:
	return node("mailbag", func(k):
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, 0), Vector2(0.27, 0.0), Vector2(0.33, 0.12), Vector2(0.30, 0.34), Vector2(0.24, 0.42), Vector2(0.20, 0.40), Vector2(0.004, 0.36)]), Color("9a5b3c"), 14, k.BASE, Basis.IDENTITY.scaled(Vector3(1.1, 1.0, 0.72)))
		k.face(Vector3(-0.26, 0.40, 0.17), Vector3(0.26, 0.40, 0.17), Vector3(0.22, 0.16, 0.26), Vector3(-0.22, 0.16, 0.26), Color("7f4630"))
		k.bead(Vector3(0, 0.19, 0.265), 0.035, 0.03, k.GILT, k.BRASS)
		k.cord(PackedVector3Array([Vector3(-0.28, 0.33, 0), Vector3(-0.44, 0.10, 0.10), Vector3(-0.30, 0.02, 0.30), Vector3(0.10, 0.015, 0.42), Vector3(0.36, 0.05, 0.22), Vector3(0.29, 0.32, 0)]), 0.022, Color("7f4630"))
		for i in 4:
			k.block(Vector3(-0.13 + i * 0.09, 0.45 + 0.02 * (i % 2), -0.02 + 0.02 * i), Vector3(0.17, 0.12, 0.012), PAPER.darkened(0.05 * (i % 2)), Basis(F, 0.25 * (i - 1.5)))
		k.cord(PackedVector3Array([Vector3(0.20, 0.36, 0.18), Vector3(0.28, 0.30, 0.25), Vector3(0.24, 0.20, 0.29), Vector3(0.14, 0.22, 0.28)]), 0.022, k.GILT, k.BRASS, 6), 90.0)


## A stump he has begged pardon of: his cap on it, the peak turned politely inwards.
static func capped_stump() -> Node3D:
	var n := node("capped_stump", func(k):
		k.lathe(Vector3(0, -0.12, 0), PackedVector2Array([Vector2(0.36, 0), Vector2(0.27, 0.16), Vector2(0.235, 0.50), Vector2(0.225, 0.62), Vector2(0.004, 0.63)]), Color("7a5a45"), 11, WOOD)
		k.lathe(Vector3(0, 0.505, 0), PackedVector2Array([Vector2(0.21, 0), Vector2(0.004, 0.006)]), Color("d7b083"), 11, WOOD)
		for i in 4:
			var a := TAU * i / 4.0 + 0.4
			k.beam(k.radial(a) * 0.22 + U * 0.12, k.radial(a) * 0.55 + U * -0.04, 0.10, Color("6d503e"), WOOD)
		k.leaf(Vector3(0.18, 0.42, 0.10), Vector3(0.14, 0.12, 0.10), 0.05, k.LEAF)
		k.leaf(Vector3(0.18, 0.42, 0.10), Vector3(0.05, 0.17, 0.12), 0.04, k.LEAF.lightened(0.1)), 90.0)
	var c := post_cap()
	c.position = Vector3(0, 0.525, 0)
	c.rotation.y = PI
	n.add_child(c)
	return n


## A fence post with a stamp stuck to it at the height of a letterbox.
static func stamped_post() -> Node3D:
	return node("stamped_post", func(k):
		k.beam(Vector3(0, -0.3, 0), Vector3(0.03, 1.18, 0), 0.13, Color("8a6a50"), WOOD)
		k.beam(Vector3(0.02, 0.72, 0), Vector3(1.25, 0.58, 0.18), 0.07, Color("94735a"), WOOD)
		k.beam(Vector3(0.02, 0.38, 0), Vector3(0.95, 0.02, -0.12), 0.07, Color("84654d"), WOOD)
		k.block(Vector3(0.012, 0.95, 0.072), Vector3(0.105, 0.13, 0.006), PAPER, Basis(F, 0.06))
		k.block(Vector3(0.012, 0.955, 0.077), Vector3(0.078, 0.098, 0.004), Color("d98a76"), Basis(F, 0.06))
		k.bead(Vector3(0.012, 0.965, 0.080), 0.022, 0.006, Color("f7e3b4")), 90.0)


## The box by the west road: a red house for letters on a post, a flag that stands up while something waits ("Flag").
static func letterbox() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("letterbox", func(k):
		k.beam(Vector3(0, -0.4, 0), Vector3(0, 1.02, 0), 0.13, BEAM, WOOD)
		k.block(Vector3(0, 0.03, 0), Vector3(0.44, 0.16, 0.44), k.STONE.darkened(0.2), Basis(U, 0.3), ROCK)
		k.beam(Vector3(0, 0.66, 0.05), Vector3(0, 0.98, 0.20), 0.06, BEAM, WOOD)
		k.block(Vector3(0, 1.26, 0), Vector3(0.52, 0.46, 0.40), POST_RED)
		for s in [-1.0, 1.0]:
			k.block(Vector3(0, 1.575, s * 0.125), Vector3(0.62, 0.035, 0.31), Color("3f4a5e"), Basis(R, s * 0.52), WOOD)
			k.block(Vector3(s * 0.262, 1.26, 0), Vector3(0.012, 0.36, 0.30), POST_RED.darkened(0.16))
		k.block(Vector3(0, 1.65, 0), Vector3(0.64, 0.04, 0.06), Color("323b4c"))
		k.block(Vector3(0, 1.36, 0.203), Vector3(0.30, 0.045, 0.014), Color("38242b"))
		k.block(Vector3(0, 1.395, 0.215), Vector3(0.34, 0.02, 0.03), k.GILT, Basis.IDENTITY, k.BRASS)
		k.block(Vector3(0, 1.19, 0.204), Vector3(0.24, 0.13, 0.010), PAPER)
		for i in 2:
			k.block(Vector3(0, 1.215 - i * 0.045, 0.211), Vector3(0.17, 0.010, 0.003), INK)
		k.hoop(Vector3(-0.13, 1.09, 0.215), 0.035, 0.009, k.GILT, Basis(R, PI * 0.5), 12)
		k.ivy(Vector3(-0.05, 0.92, 0.075), 0.7, 5), 130.0))
	var flag := node("letterbox_flag", func(k):
		k.beam(Vector3.ZERO, Vector3(0, 0.34, 0), 0.022, k.GILT, k.BRASS)
		k.block(Vector3(0, 0.29, 0.07), Vector3(0.014, 0.11, 0.15), Color("f2c64e")), 130.0)
	flag.name = "Flag"
	flag.position = Vector3(0.285, 1.22, -0.05)
	n.add_child(flag)
	return n


# ---- 7: the stones ---------------------------------------------------------------------------------------------------

## A standing stone: six uneven sides, worn shoulders, a slanting head, moss where the rain lies. r = its half width,
## height and half depth.
static func _slab(k, at: Vector3, r: Vector3, tint: Color, seed: int, slant := 0.10) -> void:
	var levels := [[-0.18, 1.10], [0.07, 1.06], [0.42, 1.0], [0.80, 0.90], [0.945, 0.70], [1.0, 0.40]]
	var rows: Array = []
	for l in levels:
		var ring := PackedVector3Array()
		for j in 6:
			var a := TAU * j / 6.0 + 0.24 * sin(seed * 3.1 + j * 2.3)
			var f: float = l[1] * (1.0 + 0.09 * sin(seed * 5.7 + j * 4.1) + 0.03 * sin(j * 2.9 + l[0] * 7.0))
			var x := sin(a) * f
			ring.append(at + Vector3(x * r.x, (l[0] + slant * x * smoothstep(0.4, 1.0, l[0])) * r.y, cos(a) * f * r.z))
		rows.append(ring)
	for i in rows.size() - 1:
		for j in 6:
			var b := (j + 1) % 6
			k.face(rows[i][j], rows[i][b], rows[i + 1][b], rows[i + 1][j], tint.darkened([0.26, 0.10, 0.02, 0.0, -0.05][i] + 0.05 * sin(seed + j * 3.3)), ROCK)
	var top: PackedVector3Array = rows[-1]
	for j in [0, 2, 4]:
		k.face(top[j], top[(j + 1) % 6], top[(j + 2) % 6], (top[0] + top[2] + top[4]) / 3.0, tint.lightened(0.10), ROCK)


## A slab like the others in the line. This one has feet ("Feet": mud, two eyes; hidden while anyone looks).
static func walker() -> Node3D:
	var n := Node3D.new()
	var slab := node("walker_slab", func(k):
		_slab(k, Vector3.ZERO, Vector3(0.52, 1.52, 0.30), Color("d9cbb0"), 3)
		for i in 9:
			var a := 2.4 * i
			var x := sin(a) * (0.06 + 0.017 * i)
			k.bead(Vector3(x, 1.515 + 0.16 * x, cos(a) * 0.10), 0.10 + 0.02 * (i % 3), 0.035, k.MOSS.lightened(0.10 * (i % 3)), k.GREEN), 150.0)
	slab.name = "Slab"
	n.add_child(slab)
	var feet := node("walker_feet", func(k):
		k.lathe(Vector3(0, 0.02, 0.03), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.50, 0.0), Vector2(0.55, 0.12), Vector2(0.47, 0.30), Vector2(0.30, 0.40), Vector2(0.004, 0.43)]), MUD, 14, k.BASE, Basis.IDENTITY.scaled(Vector3(1.0, 1.0, 0.78)))
		for s in [-1.0, 1.0]:
			k.bead(Vector3(s * 0.23, 0.0, 0.32), 0.17, 0.12, MUD.darkened(0.12))
			k.bead(Vector3(s * 0.15, 0.25, 0.43), 0.055, 0.055, Color("fff2cf"), k.LAMP)
			k.bead(Vector3(s * 0.15, 0.245, 0.475), 0.024, 0.03, Color("3a2a30")), 90.0)
	feet.name = "Feet"
	n.add_child(feet)
	return n


## The little ones at the foot of the slope: five drops of mud with eyes, pressed together in a nest of moss.
static func brood() -> Node3D:
	return node("brood", func(k):
		k.lathe(Vector3(0, -0.04, 0), PackedVector2Array([Vector2(1.0, -0.10), Vector2(0.92, 0.05), Vector2(0.72, 0.10), Vector2(0.52, 0.06), Vector2(0.004, 0.05)]), k.MOSS.lightened(0.10), 18, k.GREEN)
		for i in 26:
			var a := 2.39996 * i
			var r := 0.62 + 0.34 * fposmod(sin(i * 5.7) * 9.0, 1.0)
			k.bead(Vector3(sin(a) * r, 0.10 - 0.10 * (r - 0.62), cos(a) * r), 0.10, 0.05, (k.MOSS if i % 3 else k.LIME).lightened(0.06 * (i % 4)), k.GREEN)
		for i in 9:
			var a := 0.7 * i + 0.2
			k.leaf(Vector3(sin(a) * 0.86, 0.06, cos(a) * 0.86), Vector3(sin(a) * 0.16, 0.24, cos(a) * 0.16), 0.045, k.LEAF.lightened(0.08 * (i % 3)))
		for i in 5:
			var a := TAU * i / 5.0 + 0.3
			var s := 1.12 + 0.34 * sin(i * 2.3)
			var p := Vector3(sin(a) * 0.36, 0.05, cos(a) * 0.36) if i < 4 else Vector3(0.02, 0.06, 0.0)
			var mud := MUD.lightened(0.08 + 0.07 * (i % 3))
			k.lathe(p, PackedVector2Array([Vector2(0.004, 0), Vector2(0.125, 0.0), Vector2(0.155, 0.07), Vector2(0.115, 0.17), Vector2(0.045, 0.235), Vector2(0.004, 0.25)]), mud, 12, k.BASE, Basis.IDENTITY.scaled(Vector3.ONE * s))
			for e in [-1.0, 1.0]:
				var d := Vector3(sin(a + e * 0.36), 0.0, cos(a + e * 0.36))
				k.bead(p + d * 0.132 * s + U * 0.115 * s, 0.032 * s, 0.036 * s, Color("fff2cf"), k.LAMP)
				k.bead(p + d * 0.158 * s + U * 0.112 * s, 0.013 * s, 0.017 * s, Color("3a2a30")), 70.0)


## A white peg with two red bands and a cord, the kind surveyors believe in: chest high, to be seen over the meadow.
static func peg() -> Node3D:
	return node("peg", func(k):
		k.beam(Vector3(0, -0.35, 0), Vector3(0, 1.50, 0), 0.105, Color("fffaf0"), WOOD)
		for y in [0.92, 1.30]:
			k.block(Vector3(0, y, 0), Vector3(0.113, 0.17, 0.113), POST_RED)
		k.lathe(Vector3(0, 1.50, 0), PackedVector2Array([Vector2(0.080, 0), Vector2(0.060, 0.09), Vector2(0.002, 0.15)]), POST_RED, 4, k.BASE, Basis(U, PI * 0.25))
		k.hoop(Vector3(0, 1.10, 0), 0.070, 0.019, k.ROPE, Basis.IDENTITY, 10, k.BASE)
		for s in [-1.0, 1.0]:
			k.cord(PackedVector3Array([Vector3(0.062, 1.10, 0.02 * s), Vector3(0.15, 0.94, 0.05 * s), Vector3(0.15, 0.72 + 0.05 * s, 0.08 * s)]), 0.013, k.ROPE)
		for i in 6:
			var a := TAU * i / 6.0
			k.block(Vector3(sin(a) * 0.17, 0.04, cos(a) * 0.17), Vector3(0.17, 0.13 + 0.03 * (i % 2), 0.13), k.STONE.darkened(0.08 * (i % 3)), Basis(U, a), ROCK), 170.0)


## The last peg of the line: a long pennant that flies one way, wind or no wind (towards local +z).
static func pennant_peg() -> Node3D:
	var n := Node3D.new()
	n.add_child(peg())
	n.add_child(node("pennant", func(k):
		k.beam(Vector3(0, 1.5, 0), Vector3(0, 3.02, 0), 0.042, Color("fffaf0"), WOOD)
		k.bead(Vector3(0, 3.05, 0), 0.045, 0.045, k.GILT, k.BRASS)
		for s in [0.0, 0.004]:
			var top := 2.96
			for i in 5:
				var z0 := i * 0.32
				var z1 := (i + 1) * 0.32
				var w0 := 0.34 * (1.0 - i / 5.4)
				var w1 := 0.34 * (1.0 - (i + 1) / 5.4)
				var a := Vector3(s, top - 0.02 * i, z0)
				var b := Vector3(s, top - 0.02 * (i + 1), z1)
				if s == 0.0:
					k.face(a, b, b - U * w1, a - U * w0, POST_RED, k.SILK, 0.05 * i, 0.05 * (i + 1))
				else:
					k.face(b, a, a - U * w0, b - U * w1, POST_RED.lightened(0.08), k.SILK, 0.05 * (i + 1), 0.05 * i), 170.0))
	return n


## A surveyor's little flag: here one stands to draw.
static func flag() -> Node3D:
	return node("flag", func(k):
		k.beam(Vector3(0, -0.2, 0), Vector3(0, 1.16, 0), 0.026, Color("f4efe2"), WOOD)
		k.face(Vector3(0.012, 1.14, 0), Vector3(0.46, 0.98, 0), Vector3(0.012, 0.82, 0), Vector3(0.012, 0.82, 0), POST_RED, k.SILK, 0.0, 0.20)
		k.face(Vector3(0.46, 0.98, 0), Vector3(0.012, 1.14, 0), Vector3(0.012, 0.82, 0), Vector3(0.46, 0.98, 0), POST_RED.darkened(0.08), k.SILK, 0.20, 0.0)
		k.bead(Vector3(0, 1.17, 0), 0.024, 0.024, k.GILT, k.BRASS)
		for i in 3:
			var a := TAU * i / 3.0
			k.block(Vector3(sin(a) * 0.09, 0.03, cos(a) * 0.09), Vector3(0.11, 0.08, 0.09), k.STONE.darkened(0.12 * i), Basis(U, a), ROCK), 120.0)


## A shovelful of coals from her brazier, still red.
static func coals() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("coals", func(k):
		for i in 11:
			var a := 2.4 * i
			var r := 0.075 * sqrt(float(i))
			k.block(Vector3(sin(a) * r, 0.05 + 0.03 * (i % 2), cos(a) * r), Vector3(0.12, 0.09, 0.10), Color("4a3a40"), Basis(U, a) * Basis(R, 0.4 * sin(i * 2.1)), ROCK), 70.0))
	var g := node("coal_glow", func(k):
		for i in 9:
			var a := 2.4 * i + 0.6
			var r := 0.07 * sqrt(float(i))
			k.bead(Vector3(sin(a) * r, 0.085, cos(a) * r), 0.045, 0.03, Color.WHITE), 70.0, false)
	g.material_override = glow(Color("#ff7a34"), 1.5)
	n.add_child(g)
	return n


## A stone out of a brook.
static func _pebble(k, p: Vector3, r: float, col: Color, turn := 0.0) -> void:
	k.lathe(p, PackedVector2Array([Vector2(0.72, -0.5) * r, Vector2(1.0, 0.02) * r, Vector2(0.84, 0.40) * r, Vector2(0.48, 0.62) * r, Vector2(0.003, 0.68 * r)]),
		col, 9, ROCK, Basis(U, turn) * Basis.from_scale(Vector3(1.22, 1.0, 0.86)))


## Where the stones climb: their mud on top of the wall and down both its sides (local x along the wall).
static func wall_mud() -> Node3D:
	return node("wall_mud", func(k):
		for i in 9:
			var x := -0.62 + 0.155 * i
			var side := [0.0, 1.0, -1.0][i % 3] as float
			var p := Vector3(x, 1.035 + 0.02 * sin(i * 3.0), 0.09 * sin(i * 2.3)) if side == 0.0 else Vector3(x, 0.36 + 0.13 * (i % 4), side * 0.33)
			var up := U if side == 0.0 else F * side
			var frame: Basis = k.axis_basis(up)
			k.lathe(p, PackedVector2Array([Vector2(0.12, -0.02), Vector2(0.10, 0.025), Vector2(0.05, 0.045), Vector2(0.003, 0.05)]), MUD.lightened(0.05 * (i % 3)), 9, k.BASE, frame * Basis.from_scale(Vector3(1.0, 1.0, 1.5)))
			for j in 3:
				k.bead(p + frame * Vector3(0.09 * (j - 1), 0.02, 0.16), 0.035, 0.022, MUD), 70.0)


const ROUND := [[0.0, 0.93, -0.40], [0.2, 1.02, -0.05], [0.4, 1.0, 0.30], [0.58, 0.88, 0.60], [0.74, 0.66, 0.82], [0.88, 0.36, 0.95], [1.0, 0.0, 1.0]]


## The skin of the round stone: heading a, level l from its foot (0) to its crown (1).
static func _skin(a: float, l: float) -> Vector3:
	var i := 1
	while i < ROUND.size() - 1 and l > ROUND[i][0]:
		i += 1
	var t := clampf(inverse_lerp(ROUND[i - 1][0], ROUND[i][0], l), 0.0, 1.0)
	var r := lerpf(ROUND[i - 1][1], ROUND[i][1], t) * (1.0 + 0.09 * sin(2.0 * a + 0.7) + 0.06 * sin(3.0 * a + 2.1) + 0.025 * sin(5.0 * a + l * 5.0))
	return Vector3(sin(a) * r * 0.80, (lerpf(ROUND[i - 1][2], ROUND[i][2], t) + 0.06 * r * sin(a + 0.6)) * 0.52, cos(a) * r * 0.66)


## The round stone somebody keeps warm: worn corners, a vein of quartz, small ones round it, a glow in the cracks ("Glow").
static func warm_stone() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("warm_stone", func(k):
		var rows: Array = []
		for l in [0.0, 0.17, 0.36, 0.56, 0.74, 0.88, 0.97]:
			var j := rows.size()
			var ring := PackedVector3Array()
			for i in 13:
				ring.append(_skin(TAU * (i + 0.20 * sin(j * 2.1 + i * 1.7)) / 13.0, l) * (1.0 + 0.028 * sin(i * 3.7 + j * 5.1)))
			rows.append(ring)
		for j in rows.size() - 1:
			for i in 13:
				var tint := Color("cdbba4").darkened([0.24, 0.10, 0.03, 0.0, 0.0, 0.02][j] + 0.045 * sin(i * 2.3 + j * 3.9))
				if (i + j) % 13 == 4:
					tint = Color("efe6d6")          # a vein of quartz, right over the back of it
				var b := (i + 1) % 13
				k.face(rows[j][i], rows[j][b], rows[j + 1][b], rows[j + 1][i], tint, ROCK)
		var crown: PackedVector3Array = rows[-1]
		for i in range(1, 12, 2):
			k.face(crown[0], crown[i], crown[i + 1], crown[mini(i + 2, 12)], Color("d6c6b1"), ROCK)
		for i in 4:
			var a := 3.5 + 0.42 * i
			var p := _skin(a, 0.24 + 0.09 * (i % 2))
			k.lathe(p * 0.99, PackedVector2Array([Vector2(0.15, -0.01), Vector2(0.11, 0.022), Vector2(0.003, 0.03)]), k.MOSS.lightened(0.10 * (i % 3)), 7, k.GREEN, k.axis_basis(p.normalized()))
		for i in 13:
			var a := TAU * (i + 0.18 * sin(i * 2.9)) / 13.0
			var s := 0.125 + 0.05 * absf(sin(i * 4.7))
			_pebble(k, Vector3(sin(a) * (1.04 + 0.05 * sin(i * 3.3)), 0.02, cos(a) * (0.86 + 0.05 * cos(i * 2.1))), s, k.STONE.darkened(0.05 + 0.08 * (i % 3)), a), 110.0))
	var g := MeshInstance3D.new()
	g.name = "Glow"
	g.mesh = mesh("warm_cracks", func(k):
		for i in 5:
			var a := TAU * i / 5.0 + 0.5
			var pts := PackedVector3Array()
			for j in 9:
				var p := _skin(a + 0.36 * sin(j * 1.15 + i), 0.97 - 0.075 * j)
				pts.append(p * 1.022)
			k.cord(pts, 0.012, Color.WHITE, k.BASE, 4))
	g.material_override = glow(Color("#ff8a3a"), 1.2)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visibility_range_end = 70.0
	n.add_child(g)
	return n


## Vera's field desk: a board on three legs, the map with a weight on it, a brass eye on a stand.
static func field_desk() -> Node3D:
	return node("field_desk", func(k):
		for i in 3:
			var a := TAU * i / 3.0
			k.beam(Vector3(sin(a) * 0.46, 0, cos(a) * 0.40), Vector3(sin(a) * 0.10, 0.86, cos(a) * 0.10), 0.04, BEAM, WOOD)
		k.block(Vector3(0, 0.88, 0), Vector3(0.94, 0.03, 0.66), BEAM, Basis(R, 0.10), WOOD)
		k.block(Vector3(0.02, 0.902, 0.0), Vector3(0.74, 0.006, 0.50), PAPER, Basis(R, 0.10) * Basis(U, 0.05))
		for i in 7:
			k.block(Vector3(-0.22 + 0.075 * i, 0.911 - 0.002 * i, -0.03 + 0.06 * sin(i * 2.0)), Vector3(0.035, 0.004, 0.022), Color("8d8593"), Basis(R, 0.10) * Basis(U, i * 0.6))
		k.cord(PackedVector3Array([Vector3(-0.30, 0.925, 0.14), Vector3(-0.10, 0.918, 0.09), Vector3(0.12, 0.917, 0.12), Vector3(0.31, 0.92, 0.06)]), 0.006, POST_RED)
		k.bead(Vector3(-0.32, 0.95, -0.17), 0.045, 0.04, k.GILT, k.BRASS)
		k.beam(Vector3(0.95, 0, 0.15), Vector3(0.95, 1.18, 0.15), 0.035, BEAM, WOOD)
		for i in 3:
			var a := TAU * i / 3.0
			k.beam(Vector3(0.95 + sin(a) * 0.34, 0, 0.15 + cos(a) * 0.34), Vector3(0.95, 0.86, 0.15), 0.028, BEAM, WOOD)
		k.lathe(Vector3(0.95, 1.24, -0.10), PackedVector2Array([Vector2(0.004, 0), Vector2(0.05, 0.0), Vector2(0.05, 0.30), Vector2(0.065, 0.31), Vector2(0.065, 0.42), Vector2(0.004, 0.42)]), k.GILT, 12, k.BRASS, Basis(R, PI * 0.5 - 0.15)), 90.0)
