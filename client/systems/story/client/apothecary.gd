extends "res://systems/story/client/cottage_joinery.gd"
## Apothecary in the west row. Local +X faces customers, +Z runs left.
## The high blue mint pot has its own moving surface. No other jar is blue.
const ALONG := Basis(Vector3.UP, PI * 0.5)
const MEDAL := Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP)
const EMBER := Color("bd504d")
const SAGE := Color("386959")
const MINT := Color("a7e9ae")
const PALE := Color("f6dc9c")
const PORCELAIN := Color("2345a0")
const LAPIS := Color("3174e1")
const HONEY := Color("e8913c")
const CADDY := Vector3(0.113, 3.005, 1.16)
const DISH := Vector3(1.425, 1.005, -0.245)


func mint_pot(parent: Node3D) -> MeshInstance3D:
	var p := Vector3.ZERO
	# Foot, thrown belly, fluted shoulders and a lipped neck. Close the
	# underside: this is the vessel seen from below and then carried past.
	lathe(p, [Vector2(0.001, 0.005), Vector2(0.104, 0), Vector2(0.116, 0.012),
		Vector2(0.112, 0.031), Vector2(0.135, 0.061), Vector2(0.161, 0.125)], PORCELAIN, 24)
	lathe(p, [Vector2(0.161, 0.125), Vector2(0.172, 0.212), Vector2(0.168, 0.254),
		Vector2(0.149, 0.303), Vector2(0.124, 0.332), Vector2(0.086, 0.351)], LAPIS, 24, BRASS)
	lathe(p, [Vector2(0.086, 0.351), Vector2(0.085, 0.38), Vector2(0.105, 0.386),
		Vector2(0.104, 0.412), Vector2(0.071, 0.415)], NAVY, 20, BRASS)
	lathe(p, [Vector2(0.072, 0.4), Vector2(0.083, 0.445), Vector2(0.082, 0.451),
		Vector2(0.002, 0.451)], LIGHT, 16)
	lathe(p, [Vector2(0.157, 0.113), Vector2(0.164, 0.131)], Color("70dbfa"), 24)
	lathe(p, [Vector2(0.143, 0.314), Vector2(0.128, 0.331)], LINEN, 24)
	for row in [[0.021, 0.114], [0.075, 0.14], [0.305, 0.148], [0.399, 0.105]]:
		hoop(U * row[0], row[1], 0.005, GILT, Basis.IDENTITY, 24)
	for sign_z: float in [-1, 1]:
		var f := F * sign_z
		cord([f * 0.104 + U * 0.321, f * 0.175 + U * 0.37, f * 0.219 + U * 0.332,
			f * 0.215 + U * 0.283, f * 0.161 + U * 0.215], 0.017, PORCELAIN, BRASS, 8)
		bead(f * 0.207 + U * 0.343, 0.016, 0.017, GILT, BRASS)
	for i in 12:
		var d := radial(i * TAU / 12)
		var q := d * 0.146 + U * 0.084
		var b := d.cross(U) * 0.014
		var e := U * 0.049 + d * 0.022
		face(q, q + b + e * 0.42, q + e, q - b + e * 0.42, CREAM)
	# A raised label and the sprig repeated on the stall and the dish.
	var centre := R * 0.166 + U * 0.216
	lathe(centre, [Vector2(0.078, -0.021), Vector2(0.08, 0.003), Vector2(0.073, 0.008),
		Vector2(0.002, 0.008)], NAVY, 18, BASE, MEDAL)
	hoop(centre + R * 0.008, 0.077, 0.005, PALE, MEDAL, 20)
	_sprig(centre + R * 0.01, 0.053)
	# Silk loop with a small enamel drop.
	hoop(U * 0.363, 0.089, 0.007, EMBER)
	var knot := (R + F).normalized() * 0.095 + U * 0.365
	for i: float in [-1, 1]:
		var dir := (F - R).normalized() * i
		cord([knot, knot + dir * 0.049 + U * 0.03, knot + dir * 0.07 + U * 0.017,
			knot + dir * 0.042, knot], 0.0065, RED)
	bead(knot, 0.014, 0.017, PALE, BRASS)
	return put(parent, "SummerMint")


func _sprig(p: Vector3, r: float) -> void:
	var stem := p - U * r
	beam(stem, p + U * r, r * 0.072, PALE)
	for s: float in [-1, 1]:
		_inlay(p - U * (r * 0.42), (F * s * 0.88 + U * 0.81) * r, r * 0.32, MINT)
	_inlay(p + U * 0.19 * r, U * r * 0.98, 0.27 * r, LINEN)


# Enamel leaves must not inherit the live plants' deformation.
func _inlay(p: Vector3, d: Vector3, width: float, col: Color) -> void:
	var side := d.cross(R).normalized() * width
	var ridge := R * width * 0.2
	for s: float in [-1, 1]:
		var a := p + d * 0.29 + side * s * 0.91
		var b := p + d * 0.59 + side * s
		var tone := col if s > 0 else col.darkened(0.2)
		face(p, a, b, p + 0.52 * d + ridge, tone)
		face(p + 0.52 * d + ridge, b, p + d, p + 0.83 * d + ridge * 0.6, tone)


func _bottle(p: Vector3, k: int, tint: Color) -> void:
	var h := 0.188 + (k % 3) * 0.058
	var r := 0.091 + (k % 2) * 0.026
	var neck := 0.044 if k % 3 == 2 else 0.065
	lathe(p, [Vector2(r * 0.76, 0), Vector2(r * 0.95, 0.031), Vector2(r, h * 0.72),
		Vector2(0.83 * r, h * 0.92), Vector2(neck * 0.86, h), Vector2(neck, h+0.023)], tint, 11)
	lathe(p, [Vector2(neck+0.012, h+0.022), Vector2(neck+0.011, h+0.057),
		Vector2(0.002, h+0.064)], LIGHT if k % 2 else OAK, 10)
	lathe(p, [Vector2(r + 0.001, h * 0.31), Vector2(r + 0.003, h * 0.62)], CREAM, 11)
	block(p + R * (r + 0.002) + U * (h * 0.47), Vector3(0.012, 0.038, 0.038),
		EMBER if k % 2 else SAGE, Basis(R, PI * 0.25))


func _bundle(p: Vector3, k: int) -> void:
	var violet := k % 3 != 1
	var span := 0.43 + 0.069 * (k % 3)
	var twist := sin(13.71 * k)
	var stem := p - U * 0.17 + R * (0.057 * twist)
	cord([p + U * 0.051, p + R * 0.063, stem], 0.009, ROPE)
	for i in 6:
		var dir := radial(2.4 * i + k)
		var d := dir * (0.082 + (i % 3) * 0.020) - U * (span - 0.021 * i)
		beam(stem, stem + d, 0.012, MOSS)
		for j in 3:
			var at := stem + d * (0.07 + 0.2 * j)
			var off := radial(i * 2.4 + k + (0.77 if j % 2 else -0.77))
			leaf(at, off * 0.083 - U * 0.156, 0.031, LEAF if (i+j) % 2 else LIME, R)
		if violet:
			var colour := Color("966ec2") if i % 2 else Color("cda4e2")
			lathe(stem + d, [Vector2(0.003, -0.082), Vector2(0.039, 0.0), Vector2(0, 0.112)], colour, 5)
	hoop(stem - U * 0.031, 0.026, 0.012, LIGHT, Basis.IDENTITY, 7)


func stall(parent: Node3D) -> void:
	var support := timber(parent, "ApothecaryJoinery")
	# Pull the lower cupboard entirely to the right of the blue door.
	# Two knees tie the projecting final shelf into the left upright.
	var pine := Color("9d6040")
	for z: float in [-1.805, 0.565]:
		for x: float in [-0.326, 0.127]:
			var foot := Vector3(x, 0, z)
			block(foot + U * 1.53, Vector3(0.078, 3.06, 0.077), OAK)
			for y: float in [0.105, 0.68, 2.43]:
				block(foot + U * y, Vector3(0.097, 0.072, 0.099), LIGHT)
			if z > 0.0:
				beam(foot + U * 2.38, foot + U * 2.946 + F * 0.71, 0.074, pine)
	for z: float in [-1.805, 0.565]:
		block(Vector3(-0.334, 3.43, z), Vector3(0.079, 1.09, 0.079), OAK)
		beam(Vector3(-0.334, 3.50, z), Vector3(0.035, 3.86, z), 0.07, pine)
	shape(support, Vector3(-0.101, 1.47, -0.62), Vector3(0.537, 2.94, 2.451))
	# Closed drawers at ankle height and a thin boarded back.
	block(Vector3(-0.34, 1.468, -0.62), Vector3(0.031, 2.78, 2.3), UMBER)
	for k in 14:
		block(Vector3(-0.32, 1.48, -1.686 + k * 0.164), Vector3(0.027, 2.79, 0.16),
			pine.darkened(0.2 + 0.037 * (k % 3)))
	block(Vector3(-0.07, 0.411, -0.62), Vector3(0.431, 0.62, 2.303), OAK)
	for k in 5:
		for j in 2:
			var p := Vector3(0.155, 0.267 + 0.291 * j, -1.523 + k * 0.45)
			block(p, Vector3(0.047, 0.264, 0.433), pine.lightened(0.071 * ((k + j) % 2)))
			block(p + R * 0.027, Vector3(0.014, 0.08, 0.128), UMBER)
			bead(p + R * 0.051, 0.032, 0.028, GILT, BRASS)
	var glazes := [Color("875637"), Color("c76444"), Color("61907b"), Color("ebbd79"), Color("59825c")]
	for row in 3:
		var y := 0.716 + row * 0.554
		slat(Vector3(-0.076, y - 0.03, -0.62), Vector3(2.51, 0.06, 0.54), pine, ALONG)
		slat(Vector3(0.196, y - 0.05, -0.62), Vector3(2.51, 0.016, 0.042), LIGHT, ALONG)
		for j in 6:
			var z := -1.537 + j * 0.36
			var n := row * 3 + j
			_bottle(Vector3(-0.007, y, z + sin(n * 2.1) * 0.039), n, glazes[n % 5])
	var top := Vector3(-0.024, CADDY.y - 0.038, -0.14)
	var board := Vector3(3.47, 0.076, 0.644)
	slat(top, board, pine, ALONG)
	slat(top + R * 0.294 + U * 0.009, Vector3(board.x, 0.016, 0.02), PALE, ALONG)
	shape(support, top, Vector3(board.z, board.y, board.x))
	# Lavender and mint hanging down from the fixed rail. Keep the
	# silhouette of the caddy clear from both approach directions.
	slat(Vector3(-0.009, 2.833, -0.63), Vector3(2.37, 0.073, 0.064), DARK, ALONG)
	for i in 6:
		_bundle(Vector3(0.005, 2.833, -1.565 + 0.372 * i), i)
	_canvas(support)
	_counter(support)
	put(parent, "Apothecary")


func _canvas(support: StaticBody3D) -> void:
	# Shallow curved marquee high above the shelf. The warm underside and
	# scallops read when she stands below it looking up into the sun.
	var start := Vector3(-0.457, 4.063, -2.046)
	var width := 3.828
	var edge := start + R * 1.223 - U * 0.245
	var n := 13
	for i in n:
		var tint := EMBER if i % 2 == 0 else LINEN
		var one := width / n
		var side := F * one
		var last := start + i * side
		for j in range(1, 7):
			var t := j / 6.0
			var p := start.lerp(edge, t) + i * side - U * (sin(PI * t) * 0.046)
			face(last, last + side, p + side, p, tint)
			last = p
		var l := last
		var d := 0.076
		for j in range(1, 7):
			var t := j / 6.0
			var p := last + side * t
			var drop := 0.076 + 0.083 * sin(PI * t)
			face(l, p, p - U * drop, l - U * d, tint)
			face(l - U * (d - 0.023) + R * 0.002, p - U * (drop - 0.023) + R * 0.002,
				p - U * drop + R * 0.002, l - U * d + R * 0.002, GILT, BRASS)
			l = p
			d = drop
	for pt: Vector3 in [start, edge]:
		slat(pt - 0.035 * U + F * (width * 0.5), Vector3(width + 0.1, 0.054, 0.055), OAK, ALONG)
	for z: float in [0.027, 1.198, 2.63, width-0.027]:
		beam(start - U * 0.075 + F * z, edge - U * 0.054 + F * z, 0.05, OAK)
	shape(support, start.lerp(edge, 0.5) + F * width * 0.5 - U * 0.031, Vector3(1.243, 0.092, width),
		Vector3(0, 0, -0.1977))


func _counter(body: StaticBody3D) -> void:
	var mid := Vector3(1.46, 0, -0.75)
	var board := Color("396b62")
	block(mid + U * 0.447, Vector3(0.652, 0.844, 1.482), UMBER)
	for k in 9:
		block(mid + R * 0.326 + U * 0.481 + F * (k - 4.0) * 0.16, Vector3(0.038, 0.794, 0.154),
			board.lightened(0.035 * (k % 3)))
	for s: float in [-1, 1]:
		var end := mid + F * (s * 0.724)
		block(end + U * 0.474, Vector3(0.68, 0.822, 0.06), board)
		for off: float in [-1, 1]:
			block(end + R * off * 0.311 + U * 0.458, Vector3(0.085, 0.922, 0.086), OAK)
	for h: float in [0.116, 0.822]:
		slat(mid + U * h, Vector3(1.58, 0.078, 0.724), PINE, ALONG)
	for j in 5:
		var p := mid + R * (j - 2) * 0.151 + U * 0.92
		slat(p, Vector3(1.637, 0.069, 0.15), LIGHT.darkened(0.066 * (j % 2)), ALONG)
	shape(body, mid + U * 0.476, Vector3(0.747, 0.952, 1.62))
	var seal := mid + U * 0.476 + R * 0.353
	lathe(seal, [Vector2(0.223, -0.017), Vector2(0.211, 0.02), Vector2(0.002, 0.02)], SAGE, 24, BASE, MEDAL)
	hoop(seal + R * 0.017, 0.201, 0.011, GILT, MEDAL, 24)
	_sprig(seal + R * 0.024, 0.142)
	_scale(mid + U * 0.955 - F * 0.385)
	# Fitted brass rim around an embroidered wool liner. The mint pot
	# comes to rest exactly at the top of the liner, never behind her.
	lathe(DISH, [Vector2(0.201, -0.051), Vector2(0.248, -0.023), Vector2(0.266, 0.024),
		Vector2(0.25, 0.028), Vector2(0.225, -0.006), Vector2(0.001, -0.009)], OAK, 24)
	hoop(DISH + U * 0.024, 0.255, 0.009, GILT, Basis.IDENTITY, 24)
	lathe(DISH, [Vector2(0.222, -0.009), Vector2(0.205, 0.0), Vector2(0.001, 0)], EMBER, 20)
	hoop(DISH - U * 0.002, 0.193, 0.004, PALE, Basis.IDENTITY, 20)
	for i in 9:
		var dir := radial(2.4 * i)
		var p := mid + U * 0.962 + dir * 0.07 + F * 0.079 + R * 0.1
		leaf(p, dir * 0.106 + U * 0.028, 0.031, LEAF if i % 3 else LIME, U)


func _scale(p: Vector3) -> void:
	lathe(p, [Vector2(0.093, 0.0), Vector2(0.081, 0.039), Vector2(0.029, 0.084),
		Vector2(0.017, 0.4), Vector2(0.045, 0.435), Vector2(0.001, 0.49)], GILT, 10, BRASS)
	var axis := p + U * 0.392
	var beam_dir := (F + R * 0.24 + U * 0.026).normalized()
	beam(axis + beam_dir * 0.239, axis - beam_dir * 0.239, 0.021, DARK)
	for sign_z: float in [-1, 1]:
		var pivot := axis + beam_dir * (sign_z * 0.217)
		var bowl := pivot - U * 0.274
		bead(pivot, 0.018, 0.023, GILT, BRASS)
		for i in 3:
			beam(pivot, bowl + radial(i * TAU / 3) * 0.113, 0.005, PALE)
		lathe(bowl, [Vector2(0.001, -0.044), Vector2(0.056, -0.036),
			Vector2(0.119, 0), Vector2(0.117, 0.011)], GILT, 14, BRASS)
		if sign_z > 0:
			for i in 8:
				var at := bowl + radial(i * 2.4) * 0.067
				bead(at + U * (0.008 - i * 0.001), 0.026, 0.034, EMBER)


func breeze(parent: Node3D) -> MeshInstance3D:
	# Two short curls rather than a solid ring round the target.
	for k in 2:
		var old := Vector3.ZERO
		var prev := 0.0
		for i in 23:
			var u := i / 22.0
			var dir := radial(4.3 * u + k * PI)
			var p := dir * (0.32 - u * 0.056) + U * (u * 0.51 - 0.09)
			var w := sin(u * PI) * (0.007 if k == 1 else 0.011)
			if i:
				gradient(old - U * prev, old + U * prev, p + U * w, p - U * w, SAGE, MINT, LAMP)
			if i in [3, 10, 16]:
				var f := dir.cross(U)
				leaf(p + dir * 0.078, f * 0.111 + U * 0.048, 0.036, LIME if k else MINT, dir)
			old = p
			prev = w
	return put(parent, "LooseLeaves")


func fragments(parent: Node3D, group: int) -> void:
	# A broken lip with flashes of blue glaze and the spilled herbs.
	for i in range(group, 12, 3):
		var d := radial(i * 2.4)
		var side := d.cross(U)
		var p := d * (0.06 + fmod(0.17 * i, 0.412)) + U * 0.008
		var a := p + side * 0.065
		var b := p - side * 0.047
		var c := p + d * 0.076 + U * (0.026 + 0.009 * (i % 5))
		var e := p + side * 0.028 + d * 0.084 + U * 0.045
		face(a, b, c, e, LAPIS if i % 2 else PORCELAIN)
		face(a + d * 0.004, b + d * 0.004, b - U * 0.008, a - U * 0.008, PALE)
		beam(a, b, 0.01, PALE)
		beam(c, e, 0.007, LINEN)
		if i % 3 == 2:
			beam(a.lerp(e, 0.5), b.lerp(c, 0.5), 0.007, GILT)
		leaf(p - d * 0.15, d * 0.126 + U * 0.026, 0.043, LEAF if i % 2 else LIME, U)
	if group == 0:
		lathe(Vector3(0.23, 0.002, 0.03), [Vector2(0.072, 0), Vector2(0.082, 0.035),
			Vector2(0.002, 0.04)], LIGHT, 14)
		hoop(Vector3(0.23, 0.021, 0.03), 0.079, 0.006, GILT, Basis.IDENTITY, 14)
	put(parent, "SpilledMint%d" % group)


static func settle(parts: Node3D, time: float) -> void:
	for i in 3:
		var chip := parts.get_child(i) as Node3D
		var t := minf(1.0, time / (0.25 + 0.06 * i))
		var v := minf(1.0, t * 1.5)
		var w := maxf(0.0, t * 3.0 - 2.0)
		chip.position.y = v * (1.0 - v) * (0.29 + 0.17 * i) + w * (1.0 - w) * 0.094
		chip.rotation.y = (-0.84 + i * 0.59) * (1.0 - t)
		chip.scale = Vector3.ONE * (1.0 - 0.62 * pow(1.0 - t, 2.0))


# Lead with a lift. A straight descending lerp would cut through the
# shelf on the first frame, then pass through the cupboard and the witch.
static func delivery(u: float) -> Vector3:
	var t := smoothstep(0.0, 0.65, u)
	var arc := sin(u * PI)
	var lift := sin(minf(1.0, u / 0.44) * PI) * 0.098
	var p := CADDY.lerp(DISH, smoothstep(0.24, 1.0, u))
	p.x = lerpf(CADDY.x, DISH.x, t) + 0.183 * arc
	p.z += 0.109 * sin(TAU * u)
	p.y = maxf(p.y + lift, DISH.y + 0.116 * absf(sin(sin(3.0 * u * PI) * 0.178)))
	return p


# The two empty stretches of paving are both in front of the shop.
# Pick the one that lets the pot tumble *past* the caster. Check the
# descending arc as well as the endpoint, once per miss.
static func scatter(caster: Vector3, side: float) -> Vector3:
	var z := clampf(side, -0.75, 0.75) * 0.38
	var high := Vector3(2.56, 0, 3.48 + z)
	var low := Vector3(3.76, 0, -0.12 + z)
	var foot := Vector3(caster.x, 0, caster.z)
	var start := Vector3(CADDY.x, 0, CADDY.z)
	var a := Geometry3D.get_closest_point_to_segment(foot, start.lerp(high, 0.61), high)
	var b := Geometry3D.get_closest_point_to_segment(foot, start.lerp(low, 0.61), low)
	return high if a.distance_squared_to(foot) > b.distance_squared_to(foot) else low


static func missed(u: float, landing: Vector3) -> Vector3:
	var p := CADDY.lerp(landing, u)
	p.y = lerpf(CADDY.y, landing.y, u * u) + 0.352 * sin(PI * u)
	return p
