extends "res://systems/byways/props.gd"
## props_road — the byways' things of the road: the two half bridges and the footbridge at the broken one, bread that swims,
## a postman's bag and box, the stones that walk, pegs and a stone that keeps warm. (props.gd: how.)

const RIVER_BLUE := Color("4f7f9b")
const POST_RED := Color("b8433e")
const MUD := Color("7a5a48")


# ---- 5: the bridge ---------------------------------------------------------------------------------------------------

## Half a bridge: a deck of planks on trestles, 3 m wide, from the end over the river (the origin) `len` metres back to the
## bank (local -z). No rail near the end, for whoever has long timber to carry; `cloth` is the bakery's flag.
static func quay(o = {}) -> Node3D:
	var L := float(o.get("len", 12.5))
	var col := Color(str(o.get("cloth", "#4f7f9b")))
	return node("quay_%d_%s" % [int(L * 10.0), col.to_html(false)], func(k):
		var m := int(L / 0.30)
		for i in m:
			k.block(Vector3(0.02 * sin(i * 4.1), -0.04, -(i + 0.5) * L / m), Vector3(3.0 + 0.10 * sin(i * 2.7), 0.075, L / m - 0.025), k.OAK.lightened(0.05 * (i % 4)), Basis(F, 0.006 * sin(i * 3.3)), WOOD)
		for x in [-1.15, 0.0, 1.15]:
			k.beam(Vector3(x, -0.17, 0.02), Vector3(x, -0.17, -L), 0.16, k.OAK.darkened(0.18), WOOD, 0.20)
		var n := int(L / 3.2)
		for i in n:
			var z := -0.35 - i * 3.2
			k.beam(Vector3(-1.62, -0.33, z), Vector3(1.62, -0.33, z), 0.17, k.OAK.darkened(0.12), WOOD)
			for x in [-1.0, 1.0]:
				k.beam(Vector3(x * 1.75, -6.4, z), Vector3(x * 1.2, -0.3, z), 0.20, k.OAK.darkened(0.25), WOOD)
				k.beam(Vector3(x * 1.45, -2.9, z), Vector3(-x * 1.24, -0.6, z), 0.085, k.OAK.darkened(0.15), WOOD)
				k.hoop(Vector3(x * 1.245, -0.72, z), 0.135, 0.028, k.ROPE, Basis.IDENTITY, 10)
		for x in [-1.0, 1.0]:
			var tops := PackedVector3Array()
			for i in range(1, n):
				var z := -0.35 - i * 3.2
				k.beam(Vector3(x * 1.42, -0.3, z), Vector3(x * 1.42, 0.98, z), 0.09, k.OAK, WOOD)
				k.bead(Vector3(x * 1.42, 1.01, z), 0.07, 0.045, k.OAK.lightened(0.15))
				tops.append(Vector3(x * 1.42, 0.88, z))
			for i in tops.size() - 1:
				var mid := (tops[i] + tops[i + 1]) * 0.5 - U * 0.16
				k.cord(PackedVector3Array([tops[i], tops[i].lerp(mid, 0.55) - U * 0.03, mid, tops[i + 1].lerp(mid, 0.55) - U * 0.03, tops[i + 1]]), 0.024, k.ROPE)
		k.beam(Vector3(-1.42, -0.3, -0.35), Vector3(-1.42, 2.35, -0.35), 0.085, k.OAK, WOOD)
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
			k.block(Vector3(0.012 * sin(i * 5.0), float(rise.call(t)) - 0.03, t * L), Vector3(1.72 + 0.06 * sin(i * 2.7), 0.06, 0.255), k.OAK.lightened(0.045 * (i % 4)), Basis(R, -0.34 * PI / L * cos(t * PI)), WOOD)
		for x in [-0.66, 0.66]:
			for i in 8:
				var a := i / 8.0
				var b := (i + 1) / 8.0
				k.beam(Vector3(x, float(rise.call(a)) - 0.16, a * L), Vector3(x, float(rise.call(b)) - 0.16, b * L), 0.17, k.OAK.darkened(0.18), WOOD, 0.19)
		for x in [-0.90, 0.90]:
			var tops := PackedVector3Array()
			for i in 6:
				var t := i / 5.0
				var y: float = rise.call(t)
				k.beam(Vector3(x, y - 0.22, t * L), Vector3(x, y + 1.0, t * L), 0.08, k.OAK, WOOD)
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
		k.hoop(Vector3(0, 0.27, 0.62), 0.25, 0.035, k.OAK.darkened(0.2), Basis(F, PI * 0.5), 16, WOOD)
		for i in 6:
			k.beam(Vector3(0, 0.27, 0.62), Vector3(0, 0.27, 0.62) + Basis(R, TAU * i / 6.0) * (U * 0.24), 0.03, k.OAK, WOOD)
		k.beam(Vector3(-0.12, 0.27, 0.62), Vector3(0.12, 0.27, 0.62), 0.04, k.IRON)
		for x in [-1.0, 1.0]:
			k.beam(Vector3(x * 0.13, 0.28, 0.66), Vector3(x * 0.30, 0.60, -0.95), 0.05, k.OAK, WOOD)
			k.beam(Vector3(x * 0.24, 0.42, -0.28), Vector3(x * 0.26, 0.0, -0.34), 0.045, k.OAK, WOOD)
		k.block(Vector3(0, 0.45, 0.02), Vector3(0.58, 0.04, 0.92), k.OAK, Basis(R, 0.17), WOOD)
		for x in [-1.0, 1.0]:
			k.block(Vector3(x * 0.32, 0.58, 0.02), Vector3(0.035, 0.27, 0.95), k.OAK.lightened(0.06), Basis(F, -x * 0.24) * Basis(R, 0.17), WOOD)
		k.block(Vector3(0, 0.52, 0.49), Vector3(0.66, 0.28, 0.035), k.OAK.lightened(0.04), Basis(R, 0.30), WOOD)
		for i in 7:
			_loaf(k, Vector3(((i % 3) - 1) * 0.17, 0.52 + 0.11 * int(i / 3.0) - 0.04 * int(int(i / 3.0) == 2), -0.22 + 0.21 * (i % 4) * 0.8), 1.0, i * 0.9, CRUST.lightened(0.06 * (i % 3)))
		k.face(Vector3(-0.33, 0.70, -0.36), Vector3(0.33, 0.70, -0.36), Vector3(0.35, 0.56, -0.44), Vector3(-0.35, 0.56, -0.44), LINEN, k.SILK, 0.0, 0.04), 110.0)


## Bread of the day in a crate: stout loaves (kind 0) or rolls light as air under a sheet of paper (1).
static func bread_crate(kind = 0) -> Node3D:
	var rolls := int(kind) == 1
	return node("bread_crate_%d" % int(kind), func(k):
		k.block(Vector3(0, 0.04, 0), Vector3(0.86, 0.05, 0.56), k.OAK, Basis.IDENTITY, WOOD)
		for x in [-1.0, 1.0]:
			for y in 2:
				k.block(Vector3(x * 0.42, 0.13 + y * 0.13, 0), Vector3(0.03, 0.10, 0.56), k.OAK.lightened(0.05 * y), Basis.IDENTITY, WOOD)
		for z in [-1.0, 1.0]:
			for y in 2:
				k.block(Vector3(0, 0.13 + y * 0.13, z * 0.27), Vector3(0.86, 0.10, 0.03), k.OAK.lightened(0.04 + 0.05 * y), Basis.IDENTITY, WOOD)
		for i in 8:
			var p := Vector3(-0.29 + 0.19 * (i % 4), 0.28 + 0.03 * sin(i * 2.0), -0.12 + 0.23 * int(i / 4.0))
			if rolls:
				k.lathe(p, PackedVector2Array([Vector2(0.004, 0), Vector2(0.075, 0.01), Vector2(0.085, 0.05), Vector2(0.05, 0.10), Vector2(0.004, 0.12)]), Color("f0c987"), 10)
				k.hoop(p + U * 0.06, 0.07, 0.012, Color("fff3dc"), Basis(R, 0.5), 10, k.BASE)
			else:
				_loaf(k, p, 1.05, 0.5 + i * 0.7, Color("8f5a35").lightened(0.05 * (i % 3)))
		if rolls:
			k.face(Vector3(-0.34, 0.44, -0.24), Vector3(0.30, 0.45, -0.26), Vector3(0.34, 0.43, 0.22), Vector3(-0.30, 0.42, 0.24), PAPER, k.SILK, 0.0, 0.05), 90.0)


## A kitchen chair carried out of doors: rush seat, one leg shorter, a cushion somebody has sat flat.
static func door_chair() -> Node3D:
	return node("door_chair", func(k):
		for x in [-1.0, 1.0]:
			k.beam(Vector3(x * 0.21, 0, 0.20), Vector3(x * 0.20, 0.46, 0.18), 0.045, k.OAK, WOOD)
			k.beam(Vector3(x * 0.21, 0, -0.20), Vector3(x * 0.22, 1.02, -0.27), 0.045, k.OAK, WOOD)
			k.beam(Vector3(x * 0.21, 0.20, 0.19), Vector3(x * 0.21, 0.22, -0.21), 0.025, k.OAK.lightened(0.08), WOOD)
		k.block(Vector3(0, 0.46, 0), Vector3(0.47, 0.05, 0.45), Color("d9b672"), Basis.IDENTITY, WOOD)
		k.lathe(Vector3(0, 0.485, 0.0), PackedVector2Array([Vector2(0.004, 0), Vector2(0.19, 0.0), Vector2(0.20, 0.03), Vector2(0.14, 0.055), Vector2(0.004, 0.045)]), Color("a7586a"), 14, k.BASE)
		for y in [0.66, 0.80, 0.94]:
			k.block(Vector3(0, y, -0.235 - 0.05 * (y - 0.6)), Vector3(0.42, 0.055, 0.022), k.OAK.lightened(0.06), Basis(R, -0.12), WOOD), 90.0)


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
		k.beam(Vector3(0, -0.4, 0), Vector3(0, 1.02, 0), 0.13, k.OAK, WOOD)
		k.block(Vector3(0, 0.03, 0), Vector3(0.44, 0.16, 0.44), k.STONE.darkened(0.2), Basis(U, 0.3), ROCK)
		k.beam(Vector3(0, 0.66, 0.05), Vector3(0, 0.98, 0.20), 0.06, k.OAK, WOOD)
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

## A slab like the others in the line. This one has feet ("Feet": mud, two eyes; hidden while anyone looks).
static func walker() -> Node3D:
	var n := Node3D.new()
	var slab := node("walker_slab", func(k):
		k.lathe(Vector3(0, 0.30, 0), PackedVector2Array([Vector2(0.004, -0.30), Vector2(0.40, -0.28), Vector2(0.46, 0.0), Vector2(0.40, 0.62), Vector2(0.27, 0.98), Vector2(0.12, 1.10), Vector2(0.004, 1.12)]), Color("8f8b96"), 9, ROCK, Basis(U, 0.4).scaled(Vector3(1.0, 1.0, 0.52)))
		for i in 9:
			var a := 2.4 * i
			k.bead(Vector3(sin(a) * 0.24, 1.14 + 0.10 * cos(a * 1.7), cos(a) * 0.11), 0.10, 0.06, k.MOSS.lightened(0.08 * (i % 3)), k.GREEN, 0.03), 150.0)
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


## The little ones under the bank: five drops of mud with eyes, round a hollow of warm moss.
static func brood() -> Node3D:
	return node("brood", func(k):
		k.lathe(Vector3(0, -0.02, 0), PackedVector2Array([Vector2(0.78, 0.0), Vector2(0.70, 0.12), Vector2(0.50, 0.13), Vector2(0.38, 0.05), Vector2(0.004, 0.03)]), k.MOSS, 16, k.GREEN)
		for i in 5:
			var a := TAU * i / 5.0 + 0.3
			var p := Vector3(sin(a) * 0.30, 0.05, cos(a) * 0.30)
			var s := 0.75 + 0.22 * sin(i * 2.3)
			k.lathe(p, PackedVector2Array([Vector2(0.004, 0), Vector2(0.115, 0.0), Vector2(0.135, 0.07), Vector2(0.09, 0.17), Vector2(0.03, 0.235), Vector2(0.004, 0.245)]), MUD.lightened(0.07 * (i % 3)), 10, k.BASE, Basis.IDENTITY.scaled(Vector3.ONE * s))
			for e in [-1.0, 1.0]:
				var d := Vector3(sin(a + e * 0.34), 0.0, cos(a + e * 0.34))
				k.bead(p + d * 0.115 * s + U * 0.10 * s, 0.022, 0.024, Color("fff2cf"), k.LAMP), 60.0)


## A white peg with a red cord, the kind surveyors believe in.
static func peg() -> Node3D:
	return node("peg", func(k):
		k.beam(Vector3(0, -0.3, 0), Vector3(0, 0.78, 0), 0.055, Color("f4efe2"), WOOD)
		k.lathe(Vector3(0, 0.78, 0), PackedVector2Array([Vector2(0.04, 0), Vector2(0.03, 0.05), Vector2(0.002, 0.075)]), POST_RED, 6)
		k.hoop(Vector3(0, 0.62, 0), 0.036, 0.011, POST_RED, Basis.IDENTITY, 8, k.BASE)
		k.cord(PackedVector3Array([Vector3(0.03, 0.62, 0), Vector3(0.10, 0.52, 0.02), Vector3(0.11, 0.38, 0.03)]), 0.008, POST_RED), 110.0)


## The last peg of the line: a long pennant that flies one way, wind or no wind (towards local +z).
static func pennant_peg() -> Node3D:
	var n := Node3D.new()
	n.add_child(peg())
	n.add_child(node("pennant", func(k):
		k.beam(Vector3(0, 0.7, 0), Vector3(0, 1.72, 0), 0.03, Color("f4efe2"), WOOD)
		k.bead(Vector3(0, 1.74, 0), 0.03, 0.03, k.GILT, k.BRASS)
		for s in [0.0, 0.004]:
			var top := 1.68
			for i in 4:
				var z0 := i * 0.27
				var z1 := (i + 1) * 0.27
				var w0 := 0.22 * (1.0 - i / 4.4)
				var w1 := 0.22 * (1.0 - (i + 1) / 4.4)
				var a := Vector3(s, top - 0.02 * i, z0)
				var b := Vector3(s, top - 0.02 * (i + 1), z1)
				if s == 0.0:
					k.face(a, b, b - U * w1, a - U * w0, POST_RED, k.SILK, 0.05 * i, 0.05 * (i + 1))
				else:
					k.face(b, a, a - U * w0, b - U * w1, POST_RED.lightened(0.08), k.SILK, 0.05 * (i + 1), 0.05 * i), 130.0))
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


## A flat stone somebody keeps warm: a ring of small ones round it, a glow in the cracks (node "Glow").
static func warm_stone() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("warm_stone", func(k):
		k.lathe(Vector3(0, -0.05, 0), PackedVector2Array([Vector2(0.62, 0.0), Vector2(0.66, 0.16), Vector2(0.55, 0.30), Vector2(0.30, 0.36), Vector2(0.004, 0.37)]), Color("7f7480"), 10, ROCK, Basis(U, 0.3).scaled(Vector3(1.1, 1.0, 0.85)))
		for i in 9:
			var a := TAU * i / 9.0
			k.block(Vector3(sin(a) * 0.95, 0.03, cos(a) * 0.80), Vector3(0.24, 0.17, 0.19), k.STONE.darkened(0.16 + 0.07 * (i % 3)), Basis(U, a * 1.7), ROCK), 110.0))
	var g := MeshInstance3D.new()
	g.name = "Glow"
	g.mesh = mesh("warm_cracks", func(k):
		for i in 5:
			var a := TAU * i / 5.0 + 0.5
			var pts := PackedVector3Array()
			for j in 5:
				var t := j / 4.0
				var r := 0.06 + 0.52 * t
				pts.append(Vector3(sin(a + 0.35 * sin(t * 5.0 + i)) * r * 1.08, 0.335 - 0.12 * t * t * t - 0.02 * t, cos(a + 0.35 * sin(t * 5.0 + i)) * r * 0.84))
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
			k.beam(Vector3(sin(a) * 0.46, 0, cos(a) * 0.40), Vector3(sin(a) * 0.10, 0.86, cos(a) * 0.10), 0.04, k.OAK, WOOD)
		k.block(Vector3(0, 0.88, 0), Vector3(0.94, 0.03, 0.66), k.OAK, Basis(R, 0.10), WOOD)
		k.block(Vector3(0.02, 0.902, 0.0), Vector3(0.74, 0.006, 0.50), PAPER, Basis(R, 0.10) * Basis(U, 0.05))
		for i in 7:
			k.block(Vector3(-0.22 + 0.075 * i, 0.911 - 0.002 * i, -0.03 + 0.06 * sin(i * 2.0)), Vector3(0.035, 0.004, 0.022), Color("8d8593"), Basis(R, 0.10) * Basis(U, i * 0.6))
		k.cord(PackedVector3Array([Vector3(-0.30, 0.925, 0.14), Vector3(-0.10, 0.918, 0.09), Vector3(0.12, 0.917, 0.12), Vector3(0.31, 0.92, 0.06)]), 0.006, POST_RED)
		k.bead(Vector3(-0.32, 0.95, -0.17), 0.045, 0.04, k.GILT, k.BRASS)
		k.beam(Vector3(0.95, 0, 0.15), Vector3(0.95, 1.18, 0.15), 0.035, k.OAK, WOOD)
		for i in 3:
			var a := TAU * i / 3.0
			k.beam(Vector3(0.95 + sin(a) * 0.34, 0, 0.15 + cos(a) * 0.34), Vector3(0.95, 0.86, 0.15), 0.028, k.OAK, WOOD)
		k.lathe(Vector3(0.95, 1.24, -0.10), PackedVector2Array([Vector2(0.004, 0), Vector2(0.05, 0.0), Vector2(0.05, 0.30), Vector2(0.065, 0.31), Vector2(0.065, 0.42), Vector2(0.004, 0.42)]), k.GILT, 12, k.BRASS, Basis(R, PI * 0.5 - 0.15)), 90.0)
