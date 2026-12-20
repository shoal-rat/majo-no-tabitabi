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
	_glaze(p, [Vector2(0.161, 0.125), Vector2(0.17, 0.177), Vector2(0.172, 0.212), Vector2(0.168, 0.254),
		Vector2(0.149, 0.303), Vector2(0.124, 0.332), Vector2(0.086, 0.351)], LAPIS, 36)
	lathe(p, [Vector2(0.086, 0.351), Vector2(0.085, 0.38), Vector2(0.105, 0.386),
		Vector2(0.104, 0.412), Vector2(0.071, 0.415)], NAVY, 20, BRASS)
	lathe(p, [Vector2(0.072, 0.4), Vector2(0.083, 0.445), Vector2(0.082, 0.451),
		Vector2(0.002, 0.451)], LIGHT, 16)
	for i in 12:
		var d := radial(i * TAU / 12)
		var side := d.cross(U)
		var peak := d * 0.155 + U * 0.297
		var bud := d * 0.143 + U * 0.316
		face(bud, peak - 0.014 * side, peak - U * 0.014 + d * 0.006, peak + 0.014 * side, PALE, BRASS)
	lathe(p, [Vector2(0.157, 0.113), Vector2(0.164, 0.131)], Color("70dbfa"), 24)
	lathe(p, [Vector2(0.143, 0.314), Vector2(0.128, 0.331)], LINEN, 24)
	for row in [[0.021, 0.114], [0.075, 0.14], [0.305, 0.148], [0.399, 0.105]]:
		hoop(U * row[0], row[1], 0.005, GILT, Basis.IDENTITY, 24)
	for sign_z: float in [-1, 1]:
		var f := F * sign_z
		var path := PackedVector3Array()
		var fillet := PackedVector3Array()
		for j in 17:
			var u := float(j) / 16.0
			var at := (f * 0.104 + U * 0.321).bezier_interpolate(f * 0.235 + U * 0.435,
				f * 0.245 + U * 0.287, f * 0.159 + U * 0.208, u)
			path.append(at)
			fillet.append(at + R * 0.016)
		cord(path, 0.017, PORCELAIN, BRASS, 10)
		cord(fillet, 0.0026, PALE, BRASS)
		bead(path[7] + R * 0.011, 0.012, 0.014, GILT, BRASS)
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


## Close camera through the stall, then medium and street views. Reuse
## the exact profile rings at every distance. The stamped ornaments,
## stopper cord and individual florets are smaller than a pixel first.
var _middle := PackedInt32Array()
var _street := PackedInt32Array()
var _copied := 0


func _through(stop: int) -> void:
	if stop > _copied:
		var common := _tri.slice(_copied, stop)
		_middle.append_array(common)
		_street.append_array(common)
		_copied = stop


func _detail(from: int, mid: bool) -> void:
	_through(from)
	if mid:
		_middle.append_array(_tri.slice(from))
	_copied = _tri.size()


func build() -> ArrayMesh:
	if _copied == 0:
		return super.build()
	_through(_tri.size())
	return _surface({0.024: _middle, 0.065: _street})


## The lower bellies carry a cool reflected stripe, the upper shoulders
## catch a warm patch of sky. Stop below the cork and the paper.
func _glaze(p: Vector3, profile: PackedVector2Array, tint: Color, sides: int) -> void:
	var begin := _p.size()
	lathe(p, profile, tint, sides, BRASS)
	var tall := profile[-1].y
	var deep := tint.lerp(Color("24344f"), 0.51)
	var bright := tint.lerp(Color("fff3cd"), 0.27)
	for i in range(begin, _p.size()):
		var pos := _p[i] - p
		var h := pos.y / tall
		var tone := deep.lerp(tint, smoothstep(0.0, 0.44, h))
		tone = tone.lerp(bright, smoothstep(0.54, 0.87, h))
		var gloss := maxf(0.0, _n[i].dot(Vector3(0.82, 0.42, 0.39)))
		tone = tone.lightened(0.37 * pow(gloss, 16.0))
		_colors[i] = tone.srgb_to_linear()


## Four vessels from the same shelf. Unglazed foot, rolled lip, cork
## or waxed paper, copper rim. Each type keeps a distinct silhouette.
func _bottle(p: Vector3, k: int, tint: Color) -> void:
	var type := (k * 7 + floori(k / 5.0)) % 4
	var h: float = [0.34, 0.231, 0.282, 0.313][type] + 0.021 * sin(k * 3.7)
	var r: float = [0.079, 0.123, 0.099, 0.088][type]
	var neck: float = [0.028, 0.094, 0.058, 0.044][type]
	var throat: float = [0.69, 0.88, 0.81, 0.766][type]
	var base := p + U * 0.012
	var sides := 16 if type != 3 else 8
	lathe(p, [Vector2(r * 0.67, 0), Vector2(r * 0.75, 0.018)], SAGE if k % 2 else OAK, sides)
	_glaze(base, [Vector2(r * 0.70, 0.0), Vector2(r * 0.96, 0.09 * h),
		Vector2(r, h * 0.22), Vector2(r, h * (throat - 0.22)),
		Vector2(0.915 * r, h * (throat - 0.088)), Vector2(neck * 1.12, h * throat),
		Vector2(neck, h * (throat + 0.035)), Vector2(neck, h)], tint, sides)
	var mouth := base + U * h
	lathe(mouth, [Vector2(neck, -0.024), Vector2(neck + 0.007, -0.016),
		Vector2(neck + 0.007, 0.002), Vector2(neck * 0.73, 0.005)], tint.darkened(0.18), sides)
	var cover: Color = LIGHT if type == 0 else (EMBER if type == 2 else OAK)
	var cap := neck * 0.88 if type == 0 else neck + 0.012
	var height := 0.044 if type == 0 else 0.029
	lathe(mouth, [Vector2(neck * 0.69, -0.006), Vector2(cap, 0.012),
		Vector2(cap * 1.06, height - 0.004), Vector2(cap * 0.86, height), Vector2(0.001, height + 0.002)], cover, sides)
	var band: float = 0.047 if type == 0 else 0.069
	var mid := base + U * (h * 0.347)
	var berry := k % 3 == 2
	var ink := Color("a13c43") if berry else Color("286356")
	if k % 4 != 0:
		lathe(mid, [Vector2(r + 0.002, -band * 0.5), Vector2(r + 0.002, band * 0.5)],
			Color("fff2d6") if berry else Color("f5d399"), sides)
	var detail := _tri.size()
	if type == 1:
		bead(mouth + U * height, 0.021, 0.019, GILT, BRASS)
	else:
		lathe(mouth, [Vector2(neck + 0.003, -0.035), Vector2(neck + 0.003, -0.026)], PALE, sides, BRASS)
	var face_at := mid + R * (r + 0.004)
	if k % 4 == 0:
		lathe(face_at, [Vector2(0.038,-0.019), Vector2(0.044,-0.002),
			Vector2(0.038,0.004), Vector2(0.001,0.004)], CREAM, 10, BASE, MEDAL)
		face_at += R * 0.005
	else:
		for side: int in [-1, 1]:
			var edge := mid + U * (side * band * 0.45)
			lathe(edge, [Vector2(r + 0.003, -0.002), Vector2(r + 0.003, 0.002)], ink, sides)
	_detail(detail, true)
	detail = _tri.size()
	if berry:
		for i in 3:
			var at := face_at + (F * cos(TAU * i / 3.0) + U * sin(TAU * i / 3.0)) * 0.0105
			bead(at + R * 0.001, 0.009, 0.009, ink)
		_inlay(face_at + U * 0.010, F * 0.021 + U * 0.008, 0.006, SAGE)
	else:
		_inlay(face_at - U * 0.018, U * 0.038 + F * 0.016, 0.011, ink)
		_inlay(face_at - U * 0.012, U * 0.018 - F * 0.026, 0.009, ink)
	if type == 2 or type == 0:
		var a := mouth + R * neck - U * 0.027
		for s: float in [-1, 1]:
			cord([a, a + U * 0.018 + F * 0.036 * s, a - U * 0.004 + F * 0.043 * s, a,
				a - U * 0.047 + F * 0.022 * s + R * 0.009], 0.003, PALE, BASE, 4)
	_detail(detail, false)


## A small whorl of hanging lavender. Reuse the two halo rings at
## medium distance, then reduce the bundle to a tapered silhouette.
func _spike(tip: Vector3, direction: Vector3, hue: Color, phase: float) -> void:
	var axis := direction.normalized()
	var frame := axis_basis(axis)
	lathe(tip, [Vector2(0.005, -0.084), Vector2(0.019, -0.024), Vector2(0.013, 0.028),
		Vector2(0.003, 0.072)], hue.darkened(0.24), 6, GREEN, frame, 0.0)
	for ring in 4:
		var detail := _tri.size()
		for j in 5:
			var radial_axis := frame * radial(j * TAU / 5.0 + ring * 0.49 + phase)
			var side := axis.cross(radial_axis)
			var stem := tip + axis * (-0.069 + 0.03 * ring) + radial_axis * 0.006
			var apex := stem + radial_axis * (0.036 - 0.004 * ring) + axis * (0.045 - 0.004 * ring)
			var fold := apex - radial_axis * 0.005 - axis * 0.021
			var rim := hue.lightened(0.19 + 0.09 * sin(j + phase))
			for sign_s: int in [-1, 1]:
				var w := side * sign_s * (0.015 - 0.002 * ring)
				gradient(stem, fold - radial_axis * 0.011 + w, apex + w * 0.42, fold, hue.darkened(0.37), rim, GREEN)
		_detail(detail, ring == 0 or ring == 2)


## Fold around a central vein. Both hems bend out individually rather
## than projecting the leaf onto a camera-facing plane.
func _mint_leaf(p: Vector3, d: Vector3, width: float, col: Color, normal: Vector3) -> void:
	var side := d.cross(normal)
	if side.length_squared() < 0.00001:
		side = d.cross(U)
	side = side.normalized() * width
	var ridge := side.cross(d).normalized() * width
	for s: float in [-1, 1]:
		var old := p
		var edge := p + side * s * 0.027
		for i in 4:
			var t := float(i + 1) * 0.25
			var lift := sin(PI * t)
			var centre := p + d * t + ridge * (0.47 * lift - 0.21 * t * t)
			var hem := centre + side * s * (0.018 + lift * (1.13 - 0.36 * t)) - ridge * lift * (0.49 + 0.18 * s)
			var tint := col.lightened(0.087 * (1.0 + s))
			gradient(old, edge, hem, centre, tint.darkened(0.28 - 0.09 * i), tint.lightened(0.1 * t), GREEN)
			old = centre
			edge = hem
	var extras := _tri.size()
	var crown := p + d * 0.5 + ridge * 0.43
	gradient(p, p + side * 0.041, crown + side * 0.049, crown - side * 0.05, MOSS, MINT, GREEN)
	gradient(crown - side * 0.05, crown + side * 0.049, p + d * 0.89 + ridge * 0.02,
		p + d * 0.89 + ridge * 0.02 - side * 0.025, MINT, col, GREEN)
	_detail(extras, false)


func _bundle(p: Vector3, k: int) -> void:
	var violet := k % 3 != 1
	var span := 0.43 + 0.069 * (k % 3)
	var twist := sin(13.71 * k)
	var stem := p - U * 0.17 + R * (0.057 * twist)
	cord([p + U * 0.051, p + R * 0.063, stem], 0.009, ROPE)
	for i in 5:
		var dir := radial(2.4 * i + k)
		var d := dir * (0.082 + (i % 3) * 0.020) - U * (span - 0.021 * i)
		beam(stem, stem + d, 0.012, MOSS)
		for j in 3:
			var at := stem + d * (0.07 + 0.2 * j)
			var off := radial(i * 2.4 + k + (0.77 if j % 2 else -0.77))
			_mint_leaf(at, off * 0.087 - U * 0.142, 0.026 + 0.009 * sin(i * 3.2 + k), LEAF if (i+j) % 2 else LIME, R)
		if violet:
			var colour := Color("966ec2") if i % 2 else Color("cda4e2")
			_spike(stem + d, d, colour, float(k + i))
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
	var glazes := [Color("945133"), Color("b74730"), Color("337e70"), Color("e6ad58"), Color("789347")]
	for row in 3:
		var y := 0.716 + row * 0.554
		slat(Vector3(-0.076, y - 0.03, -0.62), Vector3(2.51, 0.06, 0.54), pine, ALONG)
		slat(Vector3(0.196, y - 0.05, -0.62), Vector3(2.51, 0.016, 0.042), LIGHT, ALONG)
		for j in 6:
			var z := -1.537 + j * 0.36
			var n := row * 6 + j
			_bottle(Vector3(-0.007, y, z + sin(n * 2.1) * 0.039), n, glazes[(n + row * 3) % 5])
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
				_mint_leaf(p + dir * 0.046, f * 0.087 + U * 0.042, 0.024, LIME if k else MINT, dir)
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
