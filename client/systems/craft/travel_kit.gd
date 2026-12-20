extends "res://systems/world/atelier_mesh.gd"
## The star thread works on loose parts. The exact same case, hardware
## and lashings ride behind the saddle once the two parts have joined.
const CASE := Vector3(0.62, 0.39, 0.41)
const BESOM := Vector3(0.34, 0.188, 1.916)
const SEAT := Vector3(0, 0.383, -0.924)
const GROUND := Transform3D(Basis(Vector3.RIGHT, 0.046), Vector3(0, -0.021, 0.221))
const CHESTNUT := Color("a34730")
const HIDE := Color("652d28")
const PANEL := Color("b95938")
const HEM := Color("ffce77")
const INK := Color("254164")
const BLUE_CORD := Color("307198")
const SKY := Color("5f9fac")
static var _case: ArrayMesh
static var _cord: ArrayMesh
static var _trim: ArrayMesh


static func _piece(parent: Node3D, mesh: ArrayMesh, title: String) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = title
	piece.mesh = mesh
	piece.material_override = G.sys("world").details.material()
	parent.add_child(piece)
	return piece


static func case_mesh() -> ArrayMesh:
	if not _case:
		var cut = new()
		cut._cut_case()
		_case = cut.build()
	return _case


static func loose_case() -> Node3D:
	var root := Node3D.new()
	_piece(root, case_mesh(), "TravelChest")
	return root


static func trim(parent: Node3D) -> void:
	if not _trim:
		var cut = new()
		cut._bands()
		_trim = cut.build()
	_piece(parent, _trim, "BoundHandle")


static func loose_broom() -> Node3D:
	var root := Node3D.new()
	var stick := PlayerProps.broom()
	stick.transform = GROUND
	root.add_child(stick)
	trim(stick)
	return root


static func packed(parent: Node3D) -> void:
	if not _cord:
		var cut = new()
		cut._lash()
		_cord = cut.build()
	_piece(parent, case_mesh(), "TravelChest").position = SEAT
	_piece(parent, _cord, "CrossLashing")


## A cambered lid and two steel bands under the straps. The brass
## corner guards wrap around the end grain. Local +Z faces the rider.
func _cut_case() -> void:
	block(U * -0.048, Vector3(0.591, 0.269, 0.386), HIDE)
	for s: float in [-1, 1]:
		var d := F * s
		for i in 4:
			var p := U * (-0.145 + i * 0.064)
			block(p + d * 0.193, Vector3(0.584, 0.062, 0.009), CHESTNUT if i % 2 else PANEL)
			block(p + R * (s * 0.297), Vector3(0.009, 0.062, 0.382), PANEL if i % 2 else CHESTNUT)
		var pin := d * 0.204
		for x: float in [-0.29, 0.29]:
			for y: float in [-0.158, 0.046]:
				var end := R * x + U * y
				block(end + d * 0.175, Vector3(0.039, 0.057, 0.057), GILT, Basis.IDENTITY, BRASS)
				block(end + pin, Vector3(0.039, 0.023, 0.003), HEM, Basis.IDENTITY, BRASS)
				bead(end + d * 0.208, 0.007, 0.007, DARK)
		# Leather handle and its two articulated end plates.
		var side := R * s
		for h: float in [-1, 1]:
			var plate := side * 0.305 + F * h * 0.066
			block(plate, Vector3(0.008, 0.064, 0.041), IRON)
			bead(plate + side * 0.007, 0.009, 0.01, GILT, BRASS)
		cord([side * 0.309 - F * 0.066, side * 0.33 - U * 0.032 - F * 0.06,
				side * 0.331 - U * 0.04, side * 0.33 - U * 0.032 + F * 0.06,
				side * 0.309 + F * 0.066], 0.011, HIDE)
	for h: float in [-0.181, 0.079, 0.112]:
		block(U * h, Vector3(0.61, 0.021, 0.408), INK)
		block(U * (h + 0.01), Vector3(0.613, 0.0045, 0.411), GILT, Basis.IDENTITY, BRASS)
	for i in 9:
		var a := PI * (float(i) / 9.0 - 0.5)
		var b := PI * (float(i + 1) / 9.0 - 0.5)
		var u := F * (0.201 * sin(a)) + U * (0.118 + 0.071 * cos(a))
		var v := F * (0.201 * sin(b)) + U * (0.118 + 0.071 * cos(b))
		var end := R * 0.302
		face(u + end, u - end, v - end, v + end, PANEL if i % 2 else CHESTNUT)
		for s: float in [-1, 1]:
			var e := end * s
			face(e + u, e + v, e + v - U * (v.y - 0.108), e + u - U * (u.y - 0.108), CHESTNUT)
			var corner := R * (s * 0.288)
			beam(corner + u, corner + v, 0.014, GILT, BRASS)
			var strap := R * (s * 0.193) + U * 0.003
			beam(strap + u, strap + v, 0.011, INK, BASE, 0.039)
	for s: float in [-1, 1]:
		var side := F * (0.204 * s)
		for x: float in [-0.193, 0.193]:
			var p := side + R * x
			block(p - U * 0.024, Vector3(0.04, 0.302, 0.012), INK)
			block(p + U * 0.013 + side * 0.041, Vector3(0.05, 0.044, 0.009), GILT, Basis.IDENTITY, BRASS)
			block(p + U * 0.013 + side * 0.076, Vector3(0.036, 0.03, 0.008), HIDE)
			for i in 3:
				bead(p + side * 0.034 - U * (0.048 + i * 0.032), 0.004, 0.005, HEM)
		var lock := side * 1.04 + U * 0.078
		block(lock, Vector3(0.084, 0.095, 0.011), GILT, Basis.IDENTITY, BRASS)
		block(lock + side * 0.046, Vector3(0.051, 0.051, 0.01), INK, Basis(F, PI * 0.25))
		bead(lock + side * 0.092, 0.012, 0.017, HEM, BRASS)
	# A cream luggage label tied on by its eyelet, with a stamped swallow.
	var tag := Vector3(0.069, 0.196, 0.025)
	var frame := Basis(U, -0.34)
	block(tag, Vector3(0.116, 0.006, 0.092), CREAM, frame)
	for i in 3:
		block(tag + frame * Vector3(-0.02, 0.0037, 0.011 * i), Vector3(0.041, 0.0014, 0.004), HIDE, frame)
	var wax := tag + frame * Vector3(0.027, 0.006, -0.012)
	lathe(wax, [Vector2(0.022, -0.005), Vector2(0.02, 0.003), Vector2(0.001, 0.004)], RED)
	for s: float in [-1, 1]:
		beam(wax + U * 0.005, wax + U * 0.006 + R * s * 0.012 - F * 0.007, 0.004, HEM)
	cord([tag + frame * Vector3(0.049, 0.005, 0), Vector3(0.16, 0.206, 0.009), Vector3(0.193, 0.192, 0.031)], 0.003, GILT)


func _bands() -> void:
	var turn := Basis(R, PI * 0.5)
	for k in 6:
		hoop(U * 0.004 - F * (0.476 + k * 0.017), 0.034 + k * 0.005, 0.009,
			GILT if k in [0, 4] else INK, turn, 16)
	for k in 3:
		hoop(R * 0.005 - U * 0.006 + F * (0.604 + 0.01 * k), 0.021, 0.004, GILT, turn, 12)
	for s: float in [-1, 1]:
		var knot := -F * 0.511 + R * 0.043 * s
		bead(knot, 0.02, 0.016, GILT, BRASS)
		var a := knot
		for i in 6:
			var b := a + Vector3(s * (0.034 - 0.003 * i), 0.013 * cos(i * 1.37), -0.06)
			var w := U * (0.024 if i < 5 else 0.012)
			face(a + w, b + w, b - w, a - w, SKY if i % 2 else BLUE_CORD)
			beam(a + w, b + w, 0.0036, GILT, BRASS)
			a = b


func _lash() -> void:
	for s: float in [-1, 1]:
		var x := R * s * 0.137
		var b := SEAT + x
		cord([b - U * 0.192 - F * 0.20, b - F * 0.211 + U * 0.116,
			b - F * 0.148 + U * 0.172, b + U * 0.201, b + F * 0.148 + U * 0.172,
			b + F * 0.213 + U * 0.1, b + F * 0.216 - U * 0.182,
			b - U * 0.338 + F * 0.119, b - U * 0.46, b - U * 0.44 - F * 0.105,
			b - U * 0.192 - F * 0.20], 0.009, HEM, BRASS)
		var knot := b + F * 0.22 + U * 0.014
		hoop(knot, 0.024, 0.007, GILT, Basis(R, PI * 0.5), 10)
		bead(knot + F * 0.009, 0.014, 0.018, SKY, LAMP)
	cord([SEAT - R * 0.137 + U * 0.20, SEAT + U * 0.213 + F * 0.02, SEAT + R * 0.137 + U * 0.20], 0.006, HEM)
