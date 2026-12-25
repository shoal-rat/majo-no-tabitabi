extends "res://systems/regions/place.gd"
## 暖石汤, the Warmstone Bath at the foot of the Cinder Crown's road (docs/systems/regions.md): the mountain's warm water
## comes down over three basins it has built itself; in the lowest sit the capybaras, a yuzu on the head of each. Beside
## them a roofed footbath for whoever comes off the road: sit, and tiredness and scratches go.
## Learnt from the terraced springs of Baishuitai and the footbaths at the foot of Aso.

const F := Forms
const Steam := preload("res://systems/regions/steam.gd")
const U_ := Vector3.UP
const SHELTER := Vector2(-1432.5, -1018.0)
const YAW := 1.34                              # its open long side looks down the hill, over the low land
const BASINS := [[-1448.0, -1026.5, 2.45, 31], [-1442.0, -1021.5, 2.8, 32], [-1435.5, -1027.5, 3.3, 33]]   # x, z, radius, seed
const DECK := 0.50                             # m over the ground
const HOLE := Vector3(1.45, 0.62, 0.35)        # half its length, half its width, how far to the front of the middle
const FUR := Color("9c6a3c")
const YUZU := Color("f2b62c")
const SOAK := 13.0                             # s in which the bath makes her whole
const MILK := Color("8fd6d2")

var water_mat: ShaderMaterial
var _level: Array = []                         # each basin's water: height, radius
var _capy: Array = []                          # [node, at, yaw, phase]
var _in := 0.0                                 # s she has sat with her feet in it, 0 when not
var _seat := Vector3.ZERO
var _whole := false


func make_materials() -> void:
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://render/mineral_lake.gdshader")
	for p: Array in [["look_noise", load("res://render/tex/noise4.png")], ["now", MILK], ["was", MILK], ["boil", 0.0], ["shore", 0.16],
			["middle", Vector3(-1440.0, -1022.0, 30.0)]]:
		water_mat.set_shader_parameter(p[0], p[1])


func _xf() -> Transform3D:
	return Transform3D(F.basis(YAW), on_ground(SHELTER.x, SHELTER.y))


func near() -> void:
	var k = part("bath", {"to": 330.0})
	k.rng.seed = 17
	_level.clear()
	for q: Array in BASINS:
		var got: Array = F.basin(k, on_ground(q[0], q[1], -0.04), q[2], q[3], 0.42, ground, true)
		_level.append(Vector2(got[0], got[2]))
		solid_faces(got[1])
	_run(k)
	_shelter(k)
	_things(k)
	surface("water", _water_mesh(), {"finish": water_mat, "shadow": false, "to": 330.0})
	for i in 3:
		_beast(part("capy%d" % i, {"to": 130.0}), i)


## The water's surfaces: a disc in each basin, a strip in the footbath.
func _water_mesh() -> Array:
	var p := PackedVector3Array()
	var tri := PackedInt32Array()
	for i in BASINS.size():
		var c := Vector3(BASINS[i][0], _level[i].x - 0.10, BASINS[i][1])
		var o := p.size()
		p.append(c)
		for q in 24:
			p.append(c + Vector3(cos(TAU * q / 24.0), 0, sin(TAU * q / 24.0)) * (_level[i].y * 1.12))
			tri.append_array(PackedInt32Array([o, o + 1 + q, o + 1 + (q + 1) % 24]))
	var xf := _xf()
	var o := p.size()
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		p.append(xf * Vector3(q.x * (HOLE.x + 0.02), DECK - 0.15, HOLE.z + q.y * (HOLE.y + 0.02)))
	tri.append_array(PackedInt32Array([o, o + 1, o + 2, o, o + 2, o + 3]))
	var up := PackedVector3Array()
	up.resize(p.size())
	up.fill(U_)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = up
	a[Mesh.ARRAY_INDEX] = tri
	return a


## How it gets from one to the next: split bamboo on forked sticks, a thread of water off each end.
func _run(k) -> void:
	var bamboo := Color("b9b65a")
	for i in 3:
		var from: Vector3
		var to: Vector3
		if i < 2:
			var a := Vector3(BASINS[i][0], _level[i].x, BASINS[i][1])
			var b := Vector3(BASINS[i + 1][0], _level[i + 1].x, BASINS[i + 1][1])
			var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			from = a + d * (_level[i].y * 1.10) + U_ * 0.02
			to = b - d * (_level[i + 1].y * 0.62) + U_ * (0.42 if i else 0.62)
		else:                                                # to the footbath, and the first from the hill
			var b := _xf() * Vector3(-HOLE.x + 0.42, DECK + 0.30, HOLE.z - HOLE.y + 0.12)
			var a := Vector3(BASINS[2][0], _level[2].x, BASINS[2][1])
			var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			from = a + d * (_level[2].y * 1.12) + U_ * 0.02
			to = b
		F.flume(k, from, to, bamboo, 0.60, ground)


func _shelter(k) -> void:
	var xf := _xf()
	var b := xf.basis
	var wood := Color("c79a63")
	# stones under it, boards over them, and between the boards the bath
	for q: Array in [[Vector3(0, 0, -1.16), Vector3(5.5, 0, 1.78)], [Vector3(0, 0, 1.54), Vector3(5.5, 0, 1.14)], [Vector3(-2.10, 0, HOLE.z), Vector3(1.30, 0, HOLE.y * 2.0)], [Vector3(2.10, 0, HOLE.z), Vector3(1.30, 0, HOLE.y * 2.0)]]:
		k.block(xf * (q[0] + U_ * -0.36), q[1] + U_ * 1.56, Color("8f8078"), b, F.FIELD_STONE)
	k.block(xf * Vector3(0, -0.10, HOLE.z), Vector3(HOLE.x * 2.0 + 0.1, 0.24, HOLE.y * 2.0 + 0.1), Color("6f6a68"), b, F.WORN)
	for i in 17:
		var x := lerpf(-2.66, 2.66, i / 16.0)
		var tone := wood.darkened(0.05 * fposmod(i * 0.618, 1.0)).lightened(0.05 * fposmod(i * 0.37, 1.0))
		if absf(x) < HOLE.x + 0.16:                          # split by the water
			k.block(xf * Vector3(x, DECK - 0.03, -1.14), Vector3(0.318, 0.06, 1.70), tone, b, F.WOOD)
			k.block(xf * Vector3(x, DECK - 0.03, 1.52), Vector3(0.318, 0.06, 1.06), tone, b, F.WOOD)
		else:
			k.block(xf * Vector3(x, DECK - 0.03, 0.03), Vector3(0.318, 0.06, 4.04), tone, b, F.WOOD)
	for s in [-1.0, 1.0]:                                    # a rounded kerb about the water
		k.beam(xf * Vector3(-HOLE.x - 0.10, DECK + 0.015, HOLE.z + s * (HOLE.y + 0.04)), xf * Vector3(HOLE.x + 0.10, DECK + 0.015, HOLE.z + s * (HOLE.y + 0.04)), 0.11, F.DARK_OAK.lightened(0.10), F.WOOD, 0.09)
		k.beam(xf * Vector3(s * (HOLE.x + 0.05), DECK + 0.013, HOLE.z - HOLE.y), xf * Vector3(s * (HOLE.x + 0.05), DECK + 0.013, HOLE.z + HOLE.y), 0.11, F.DARK_OAK.lightened(0.10), F.WOOD, 0.09)
	k.block(xf * Vector3(2.95, 0.16, -0.6), Vector3(0.50, 0.30, 1.1), Color("8f8078"), b, F.WORN)      # the step up
	# four posts, a low frame, thatch
	var high := 2.42
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.beam(xf * Vector3(sx * 2.45, DECK - 0.1, sz * 1.80), xf * Vector3(sx * 2.45, DECK + high, sz * 1.80), 0.17, F.OAK, F.WOOD)
			k.beam(xf * Vector3(sx * 2.45, DECK + high - 0.52, sz * 1.80), xf * Vector3(sx * 1.90, DECK + high - 0.04, sz * 1.80), 0.09, F.OAK, F.WOOD)
			k.beam(xf * Vector3(sx * 2.45, DECK + high - 0.52, sz * 1.80), xf * Vector3(sx * 2.45, DECK + high - 0.04, sz * 1.28), 0.09, F.OAK, F.WOOD)
	for s in [-1.0, 1.0]:
		k.beam(xf * Vector3(-2.75, DECK + high, s * 1.80), xf * Vector3(2.75, DECK + high, s * 1.80), 0.17, F.OAK, F.WOOD)
		k.beam(xf * Vector3(s * 2.45, DECK + high + 0.02, -2.0), xf * Vector3(s * 2.45, DECK + high + 0.02, 2.0), 0.15, F.OAK, F.WOOD)
	F.roof_on(k, xf * Vector3(0, DECK + high + 0.10, 0), b, 2.45, 1.85, F.THATCH, false, 0.72, false)
	# a curtain on the side of the road: three panels, warm vapour painted on the middle one
	for i in 3:
		var x := -1.12 + 1.12 * i
		var top := xf * Vector3(x, DECK + high - 0.10, -1.80)
		var u := b.x * 0.54
		for j in 3:
			var y0 := -0.30 * j
			var y1 := -0.30 * (j + 1)
			for s in [1.0, -1.0]:
				var o: Vector3 = b.z * -0.006 * s
				var c: Array = [top - u + U_ * y0 + o, top + u + U_ * y0 + o, top + u + U_ * y1 + o, top - u + U_ * y1 + o]
				if ((c[1] - c[0]) as Vector3).cross(c[3] - c[0]).dot(o) < 0.0:
					c = [c[1], c[0], c[3], c[2]]
				k.face(c[0], c[1], c[2], c[3], F.INDIGO.lightened(0.04 * (i % 2)), 1, 0.16 * j, 0.16 * (j + 1))
		if i == 1:
			for w in 3:
				for s in [1.0, -1.0]:
					var line := []
					for q in 9:
						line.append(top + b.x * (-0.20 + 0.20 * w + 0.045 * sin(q * 0.85)) - U_ * (0.20 + 0.055 * q) - b.z * 0.016 * s)
					for q in 8:
						var wide: float = 0.026 * sin(PI * (q + 0.8) / 9.0) + 0.006
						var c: Array = [line[q] - b.x * wide, line[q] + b.x * wide, line[q + 1] + b.x * wide, line[q + 1] - b.x * wide]
						if ((c[1] - c[0]) as Vector3).cross(c[3] - c[0]).dot(-b.z * s) < 0.0:
							c = [c[1], c[0], c[3], c[2]]
						k.face(c[0], c[1], c[2], c[3], Color("fff4e2"), 1, 0.16 * (0.20 + 0.055 * q) / 0.30, 0.16 * (0.255 + 0.055 * q) / 0.30)
	k.lamp(xf * Vector3(-2.45, DECK + 1.62, 2.12), 0.62)
	k.beam(xf * Vector3(-2.45, DECK + 1.92, 1.80), xf * Vector3(-2.45, DECK + 1.92, 2.16), 0.045, F.IRON)
	k.lamp(xf * Vector3(2.45, DECK + 1.62, -2.12), 0.62)
	k.beam(xf * Vector3(2.45, DECK + 1.92, -1.80), xf * Vector3(2.45, DECK + 1.92, -2.16), 0.045, F.IRON)


## Buckets, towels, tea, a shelf for shoes with somebody's leaves in it.
func _things(k) -> void:
	var xf := _xf()
	var b := xf.basis
	var tub := PackedVector2Array([Vector2(0.135, 0.0), Vector2(0.165, 0.17), Vector2(0.150, 0.17), Vector2(0.125, 0.03), Vector2(0.002, 0.03)])
	for q: Array in [[-2.25, 0.0, -1.35, 0.0], [-2.25, 0.17, -1.35, 0.4], [-2.23, 0.34, -1.33, 0.9], [-1.88, 0.0, -1.45, 0.2]]:
		var c := xf * Vector3(q[0], DECK + q[1], q[2])
		k.lathe(c, tub, Color("d9b277"), 14, F.WOOD, b * Basis(U_, q[3]))
		k.hoop(c + U_ * 0.115, 0.158, 0.011, Color("a5733d"), b, 16, 0)
	k.beam(xf * Vector3(-1.98, DECK + 0.15, -1.45), xf * Vector3(-1.50, DECK + 0.24, -1.42), 0.022, F.PALE_WOOD, F.WOOD)
	for q in 3:                                              # rolled towels in a basket
		F.tube(k, PackedVector3Array([xf * Vector3(1.55 + 0.15 * q, DECK + 0.20, -1.55), xf * Vector3(1.55 + 0.15 * q, DECK + 0.20, -1.17)]), PackedVector2Array([Vector2.ONE * 0.066, Vector2.ONE * 0.066]), [[Color("f4eee2"), Color("e7b7a4"), Color("b9d3cf")][q]], 0, 9)
	F.basket(k, xf * Vector3(1.70, DECK, -1.36), YAW, 0.95)
	# a tray by the water: a pot, two cups, one of them full
	var tray := xf * Vector3(0.95, DECK + 0.03, -0.62)
	k.block(tray, Vector3(0.52, 0.03, 0.34), F.RED.darkened(0.25), b)
	k.lathe(tray + b * Vector3(-0.12, 0.015, 0), PackedVector2Array([Vector2(0.050, 0.0), Vector2(0.078, 0.035), Vector2(0.070, 0.085), Vector2(0.030, 0.110), Vector2(0.012, 0.118), Vector2(0.002, 0.130)]), Color("5b6f66"), 12)
	k.beam(tray + b * Vector3(-0.055, 0.06, 0.02), tray + b * Vector3(0.0, 0.095, 0.03), 0.018, Color("5b6f66"))
	for q: Array in [[0.10, -0.05], [0.18, 0.08]]:
		k.lathe(tray + b * Vector3(q[0], 0.015, q[1]), PackedVector2Array([Vector2(0.022, 0.0), Vector2(0.036, 0.03), Vector2(0.038, 0.062), Vector2(0.033, 0.062), Vector2(0.028, 0.045), Vector2(0.002, 0.045)]), Color("efe9dc"), 10)
	for q: Array in [[-0.55, Color("a8483c")], [0.35, Color("4f7f83")]]:       # cushions at the edge
		k.block(xf * Vector3(q[0], DECK + 0.035, HOLE.z - HOLE.y - 0.30), Vector3(0.44, 0.06, 0.42), q[1], b * Basis(U_, 0.06))
	# the shelf for shoes
	var s := xf * Vector3(2.55, 0.0, 0.95)
	s = on_ground(s.x + b.x.x * 0.55, s.z + b.x.z * 0.55)
	var sb := b * Basis(U_, PI * 0.5)
	for y in [0.10, 0.42, 0.74]:
		k.block(s + U_ * y, Vector3(1.05, 0.035, 0.32), F.PALE_WOOD, sb, F.WOOD)
	for x in [-0.52, 0.0, 0.52]:
		k.block(s + sb * Vector3(x, 0.42, 0), Vector3(0.035, 0.68, 0.32), F.PALE_WOOD.darkened(0.08), sb, F.WOOD)
	for q: Array in [[-0.26, 0.45], [0.26, 0.45], [0.26, 0.13]]:
		for e in [-0.05, 0.06]:
			F.petal(k, s + sb * Vector3(q[0] + e, q[1], -0.09), s + sb * Vector3(q[0] + e * 1.7, q[1] + 0.03, 0.10), 0.085, Color("7f9c3e").lerp(Color("c98a34"), fposmod(q[0] * 3.1 + q[1], 1.0)))
	# the board
	var at := _board()
	k.beam(at.origin - U_ * 0.3, at * Vector3(0, 1.62, -0.03), 0.09, F.OAK, F.WOOD)
	k.block(at * Vector3(0, 1.28, 0.03), Vector3(0.62, 0.80, 0.05), Color("d9b277"), at.basis, F.WOOD)
	k.beam(at * Vector3(-0.42, 1.74, 0.02), at * Vector3(0.42, 1.74, 0.02), 0.10, F.DARK_OAK, F.WOOD, 0.24)
	# a warm slab to lie on
	F.crag(k, on_ground(-1438.6, -1024.0, 0.05), Vector3(0.95, 0.20, 0.72), 0.5, Color("93837a"), 9, -1000.0, 2)


func _board() -> Transform3D:
	var p := _xf() * Vector3(-2.95, 0, -2.35)
	return Transform3D(F.basis(YAW + PI - 0.35), on_ground(p.x, p.z))


## One of the bathers, built round its own middle: a barrel of a body, a blunt patient face, eyes shut, small round ears.
func _beast(k, i: int) -> void:
	k.rng.seed = 40 + i
	var fur := FUR.lightened([0.0, 0.07, -0.0][i]).lerp(Color("b98a55"), [0.0, 0.3, 0.12][i])
	var belly := fur.lerp(Color("d8b98c"), 0.45)
	var lies := i == 2
	var y0 := 0.0 if lies else -0.10
	F.tube(k, PackedVector3Array([Vector3(0, y0 + 0.20, -0.56), Vector3(0, y0 + 0.25, -0.48), Vector3(0, y0 + 0.29, -0.28), Vector3(0, y0 + 0.30, -0.02), Vector3(0, y0 + 0.31, 0.20), Vector3(0, y0 + 0.36, 0.36), Vector3(0, y0 + 0.40, 0.44)]),
		PackedVector2Array([Vector2(0.03, 0.03), Vector2(0.17, 0.17), Vector2(0.255, 0.245), Vector2(0.275, 0.265), Vector2(0.245, 0.240), Vector2(0.175, 0.190), Vector2(0.13, 0.15)]),
		[fur.darkened(0.10), fur, fur, fur.lightened(0.05), fur.lightened(0.04), fur, fur], F.STRAW, 14)
	# the head: deep and square before the eyes
	var h := Vector3(0, y0 + 0.47, 0.44)
	F.tube(k, PackedVector3Array([h + Vector3(0, -0.02, -0.12), h + Vector3(0, 0.01, -0.03), h + Vector3(0, 0.01, 0.10), h + Vector3(0, -0.015, 0.22), h + Vector3(0, -0.030, 0.30), h + Vector3(0, -0.035, 0.335)]),
		PackedVector2Array([Vector2(0.09, 0.10), Vector2(0.142, 0.138), Vector2(0.138, 0.135), Vector2(0.118, 0.122), Vector2(0.104, 0.112), Vector2(0.06, 0.07)]),
		[fur, fur.lightened(0.04), fur.lightened(0.05), fur, fur.darkened(0.18), fur.darkened(0.30)], 0, 14)
	k.bead(h + Vector3(0, -0.03, 0.332), 0.062, 0.070, fur.darkened(0.42))
	for s in [-1.0, 1.0]:
		k.bead(h + Vector3(s * 0.026, 0.012, 0.386), 0.010, 0.008, Color("2a1b16"))
		k.bead(h + Vector3(s * 0.108, 0.128, -0.035), 0.036, 0.040, fur.darkened(0.22))
		k.bead(h + Vector3(s * 0.116, 0.128, -0.022), 0.020, 0.026, fur.darkened(0.45))
		var lid := PackedVector3Array()                      # an eye, contentedly shut
		for q in 7:
			var u := q / 6.0
			lid.append(h + Vector3(s * (0.134 - 0.010 * absf(u - 0.5)), 0.062 - 0.020 * sin(PI * u), 0.055 + 0.066 * u))
		k.cord(lid, 0.0065, Color("2a1b16"), 0, 5)
		var smile := PackedVector3Array()
		for q in 6:
			var u := q / 5.0
			smile.append(h + Vector3(s * lerpf(0.004, 0.092, u), -0.078 + 0.012 * u * u, lerpf(0.352, 0.268, u * u)))
		k.cord(smile, 0.0045, Color("4a2c20"), 0, 4)
		if lies:
			F.tube(k, PackedVector3Array([Vector3(s * 0.15, 0.10, 0.20), Vector3(s * 0.17, 0.045, 0.36), Vector3(s * 0.16, 0.035, 0.47)]), PackedVector2Array([Vector2.ONE * 0.062, Vector2.ONE * 0.045, Vector2(0.044, 0.026)]), [fur.darkened(0.12)], 0, 8)
			F.tube(k, PackedVector3Array([Vector3(s * 0.22, 0.12, -0.30), Vector3(s * 0.27, 0.050, -0.18), Vector3(s * 0.27, 0.030, -0.04)]), PackedVector2Array([Vector2(0.085, 0.095), Vector2(0.055, 0.050), Vector2(0.048, 0.026)]), [fur.darkened(0.10)], 0, 8)
	k.bead(Vector3(0, y0 + 0.16, 0.05), 0.24, 0.17, belly)
	var crown := h + Vector3(0, 0.140, 0.02)
	if i == 1:                                               # a folded towel
		for q in 3:
			k.block(crown + U_ * (0.012 + 0.024 * q), Vector3(0.20, 0.022, 0.15), Color("f6f1e6").darkened(0.05 * (q % 2)), Basis(U_, 0.1))
	else:
		k.bead(crown + U_ * 0.052, 0.066, 0.058, YUZU, F.WORN)
		k.bead(crown + U_ * 0.108, 0.010, 0.012, Color("5c7a34"))
		F.petal(k, crown + U_ * 0.108, crown + Vector3(0.085, 0.145, 0.03), 0.045, Color("5f8f3c"))


# ---- in her presence -------------------------------------------------------------------------------------------------
func wake() -> void:
	var xf := _xf()
	var b := xf.basis
	for q: Array in [[Vector3(0, 0, -1.16), Vector3(5.5, 0, 1.78)], [Vector3(0, 0, 1.54), Vector3(5.5, 0, 1.14)], [Vector3(-2.10, 0, HOLE.z), Vector3(1.30, 0, HOLE.y * 2.0)], [Vector3(2.10, 0, HOLE.z), Vector3(1.30, 0, HOLE.y * 2.0)]]:
		solid_box(Transform3D(b, xf * (q[0] + U_ * (DECK - 0.6))), q[1] + U_ * 1.2)
	solid_box(Transform3D(b, xf * Vector3(0, -0.10, HOLE.z)), Vector3(HOLE.x * 2.0, 0.24, HOLE.y * 2.0))
	solid_box(Transform3D(b, xf * Vector3(2.95, 0.06, -0.6)), Vector3(0.50, 0.50, 1.1))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			solid_box(Transform3D(b, xf * Vector3(sx * 2.45, DECK + 1.2, sz * 1.80)), Vector3(0.18, 2.4, 0.18))
	solid_box(Transform3D(b, xf * Vector3(0, DECK + 2.72, 0)), Vector3(5.4, 0.4, 3.5))
	solid_roof(xf * Vector3(0, DECK + 2.52, 0), b, 2.45, 1.85, false, 0.72)
	var at := _board()
	solid_box(Transform3D(at.basis, at * Vector3(0, 0.9, 0)), Vector3(0.6, 1.8, 0.14))
	_capy.clear()
	var low_ := Vector3(BASINS[2][0], _level[2].x if _level.size() > 2 else ground(BASINS[2][0], BASINS[2][1]) + 0.3, BASINS[2][1])
	for q: Array in [[low_ + Vector3(-0.95, -0.30, 0.55), 1.05], [low_ + Vector3(0.75, -0.31, -0.95), 2.15], [on_ground(-1438.6, -1024.0, 0.24), 0.95]]:
		var n: Node3D = near_root.get_node_or_null("capy%d" % _capy.size())
		if n:
			n.transform = Transform3D(F.basis(q[1]), q[0])
		_capy.append([n, q[0], float(q[1]), _capy.size() * 2.1])
	solid_box(Transform3D(F.basis(0.95), _capy[2][1] + U_ * 0.2), Vector3(0.6, 0.6, 1.3))
	_fruit(low_)
	var label := Label3D.new()
	label.text = G.t("regions.warmstone_bath.board")
	label.font = preload("res://ui/theme/mv_fonts.gd").display(700, 0, 64)
	label.font_size = 64
	label.pixel_size = 0.00195
	label.outline_size = 0
	label.modulate = Color("3a2418")
	label.line_spacing = 14.0
	label.shaded = true
	label.visibility_range_end = 40.0
	label.transform = Transform3D(at.basis, at * Vector3(0, 1.28, 0.062))
	near_root.add_child(label)
	var feet := []
	for i in BASINS.size():
		for q in 3:
			var a := TAU * q / 3.0 + i
			feet.append([Vector3(BASINS[i][0], (_level[i].x if _level.size() > i else 0.0) - 0.05, BASINS[i][1]) + Vector3(cos(a), 0, sin(a)) * _level[i].y * 0.45, 0.30 + 0.06 * q, 5 if not low else 3])
	feet.append([xf * Vector3(-0.6, DECK - 0.1, HOLE.z), 0.16, 5])
	feet.append([xf * Vector3(0.7, DECK - 0.1, HOLE.z), 0.15, 5])
	var m := Steam.plumes(feet, Steam.material(13.0, Vector2(1.1, 4.4), 0.085, 0.45, 0.30), 23)
	m.visibility_range_end = 260.0
	near_root.add_child(m)
	_seat = xf * Vector3(-0.1, DECK, HOLE.z - HOLE.y - 0.12)
	hotspot(_seat + U_ * 0.4, 1.7, "regions.warmstone_bath.soak", _soak, func() -> bool: return _in <= 0.0)
	hotspot(at * Vector3(0, 1.2, 0.6), 1.5, "regions.warmstone_bath.read", func() -> void: say("rules", {}, 6.0))
	for i in 3:
		var q: Vector3 = _capy[i][1]
		hotspot(q + U_ * 0.5, [2.5, 2.3, 1.5][i], "regions.warmstone_bath.pat", _pat.bind(i))
	guests("treebirds", PackedVector2Array([Vector2(-1455, -1021), Vector2(-1427, -1029)]), 6.0, 18.0)
	guests("butterflies", PackedVector2Array([Vector2(-1428, -1012), Vector2(-1446, -1015)]), 8.0, 17.0)
	_in = 0.0


## Yuzu afloat between the bathers.
func _fruit(c: Vector3) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = orb(0.062, 0.112)
	mm.instance_count = 11
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for i in 11:
		var a := i * 2.399
		var r := 0.35 + 1.35 * sqrt((i + 0.5) / 11.0)
		mm.set_instance_transform(i, Transform3D(Basis(U_, a), Vector3(c.x + cos(a) * r, c.y - 0.085, c.z + sin(a) * r)))
		mm.set_instance_color(i, YUZU.lerp(Color("f6d96a"), rng.randf()))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.7
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.visibility_range_end = 70.0
	near_root.add_child(mi)


func _soak() -> void:
	var P = G.sys("player")
	if P == null:
		return
	if P.on_broom:
		return
	_in = 0.01
	_whole = false
	P.act("sit_ground")
	say("in%d" % (randi() % 3), {}, 5.0)
	sound("splash", _seat, 0.22, 1.3, 0.35)


func _pat(i: int) -> void:
	var P = G.sys("player")
	if P:
		P.act("interact")
	say("capy%d" % i, {}, 5.0)
	if i < _capy.size() and _capy[i][0]:
		_capy[i][3] += 1.6                                   # it shifts a little


func tick(dt: float, _her: Vector3) -> void:
	var t := Time.get_ticks_msec() * 0.001
	for i in 2:                                              # afloat, breathing
		var c: Array = _capy[i] if i < _capy.size() else [null]
		if c[0]:
			(c[0] as Node3D).position = c[1] + U_ * 0.014 * sin(t * 1.15 + c[3])
			(c[0] as Node3D).rotation = Vector3(0.012 * sin(t * 1.15 + c[3] + 0.6), c[2] + 0.02 * sin(t * 0.31 + c[3]), 0.010 * sin(t * 0.7 + c[3]))
	if _in <= 0.0:
		return
	var P = G.sys("player")
	if P == null or P.dead or P.on_broom or P.pos.distance_to(_seat) > 2.4 or (_in > 1.2 and P.speed > 0.6):
		_in = 0.0
		return
	_in += dt
	if _in > 1.2:
		P.heal(P.max_hp * dt / SOAK)
		P.mana = minf(P.max_mana, P.mana + P.max_mana * dt / SOAK)
		if not _whole and P.hp >= P.max_hp - 0.01 and P.mana >= P.max_mana - 0.01 and _in > 5.0:
			_whole = true
			if not state().get("done", false):
				done()
			say("whole", {}, 5.0)
