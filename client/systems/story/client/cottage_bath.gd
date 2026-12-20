extends "res://systems/story/client/cottage_joinery.gd"
## The cottage bath. Its sill is the exit of the wind lesson. Build the
## planks and contacts around the same aperture, leaving the east side
## open for a guest to cast from the path.
const SILL := Vector3(-1.60, 1.65, 0)
const RIM := Vector3(-0.5, 0.715, 0.58)
const TUB := Vector3(-0.5, 0.1, 0)
const EAVE := Vector3(0, 2.45, 0)
const RAKE := 0.125
const ROOF := Color("42677b")
const FIR := Color("965d44")
const ENAMEL := Color("317994")
const HONEY_TINT := Color("ffac36")
const TOWEL := Color("f6ead5")
const BAND := Color("575461")
const BOARD := Color("dfa765")


## Former saves can be inside the wall or barrel. Move only an
## intersecting capsule, and keep a player standing on the roof there.
static func recover(room: Node3D, player) -> void:
	if not room or not player.body or player.on_broom:
		return
	var local := room.to_local(player.pos)
	if absf(local.x) > 2.25 or absf(local.z) > 1.91 or local.y < -0.5 or local.y > 2.17:
		return
	var body: CharacterBody3D = player.body
	var t := body.global_transform
	# A foot just resting on a board needs no correction beyond the
	# ten-centimetre difference in the two floor heights.
	t.origin = room.to_global(Vector3(local.x, maxf(0.126, local.y + 0.012), local.z))
	if not body.test_move(t, Vector3.ZERO, null, 0.001, true):
		if local.y < 0.098 and absf(local.x) < 1.66 and absf(local.z) < 1.34:
			player.teleport(t.origin, false)
		return
	for z: float in [0.0, -0.62, 0.62]:
		t.origin = room.to_global(Vector3(2.42, 0.0, z))
		t.origin.y = player.ground_y_at(t.origin.x, t.origin.z, t.origin.y + 0.48) + 0.026
		if not body.test_move(t, Vector3.ZERO, null, 0.01, true):
			player.teleport(t.origin, false)
			return


func furnish(room: Node3D) -> void:
	var walls := timber(room, "Washhouse")
	walls.set_meta("climb", true)
	var floorboards := timber(room, "Duckboard")
	# The cropped patch belongs to the building, including the threshold.
	Look.grass_hold(room, Vector3(1.81, 0.07, 1.48))
	shape(floorboards, Vector3.ZERO, Vector3(3.32, 0.20, 2.68))
	block(Vector3(0, -0.07, 0), Vector3(3.31, 0.245, 2.67), UMBER)
	for j in 13:
		var tint: Color = [LIGHT, BOARD, Color("d6a165"), BOARD][j % 4]
		slat(Vector3(0, 0.0735, (j - 6) * 0.204), Vector3(3.32, 0.053, 0.2), tint)
	for s: float in [-1, 1]:
		var z := s * 1.30
		var h := 2.39 - z * tan(RAKE)
		shape(walls, Vector3(0, h * 0.5, z), Vector3(3.25, h, 0.105))
		for j in 12:
			var tint := FIR.lerp(BOARD, float(j * 7 % 13) / 30.0)
			slat(Vector3(0, 0.10 + h * (j + 0.5) / 12.0, z), Vector3(3.20, h / 12.0, 0.078), tint)
		for y: float in [0.19, 1.01, h - 0.09]:
			slat(Vector3(0, y, z), Vector3(3.29, 0.09, 0.142), OAK)
		for x: float in [-1.6, 1.6]:
			var end := Vector3(x, 0, z)
			block(end + U * h * 0.50, Vector3(0.157, h + 0.10, 0.154), OAK)
			block(end + U * 0.17, Vector3(0.18, 0.24, 0.18), BAND)
			block(end + U * 0.289, Vector3(0.184, 0.021, 0.184), GILT, Basis.IDENTITY, BRASS)
			beam(end + Vector3(0, h - 0.34, 0), end + Vector3(0, h - 0.014, -0.33 * s), 0.075, FIR)
	_window(walls)
	_roof(walls)
	_barrel(floorboards)
	_washstand(floorboards)
	put(room, "CedarBath")


func _window(walls: StaticBody3D) -> void:
	var across := Basis(U, PI * 0.5)
	var frame := SILL.x * R
	# Split both boards and physics shapes around an actual opening.
	shape(walls, frame + U * 0.655, Vector3(0.12, 1.31, 2.60))
	shape(walls, frame + U * 2.165, Vector3(0.12, 0.35, 2.60))
	for s: float in [-1.0, 1.0]:
		shape(walls, frame + U * SILL.y + F * 0.84 * s, Vector3(0.12, 0.68, 0.92))
		var ledge := SILL + U * 0.372 * s
		slat(ledge, Vector3(1.03, 0.078, 0.26), LIGHT, across)
		block(SILL + F * 0.412 * s, Vector3(0.182, 0.78, 0.079), OAK)
		# The two half-shutters open against the outer wall.
		var leaf := SILL - R * 0.111 + F * 0.667 * s
		for j in 5:
			slat(leaf + U * (j - 2) * 0.125, Vector3(0.381, 0.124, 0.042), TEAL, across)
		for y: float in [-0.216, 0.216]:
			block(leaf + Vector3(-0.031, y, 0), Vector3(0.034, 0.05, 0.406), ENAMEL)
			bead(leaf + Vector3(-0.063, y, -s * 0.167), 0.022, 0.022, GILT, BRASS)
	for j in 12:
		var z := (j - 5.5) * 0.216
		var h := 2.43 - z * tan(RAKE)
		var lower := 1.31 if absf(z) < 0.38 else h
		var tint := BOARD.lerp(FIR, 0.28 + 0.24 * sin(2.4 * j))
		block(frame + Vector3(0, lower * 0.5, z), Vector3(0.078, lower, 0.215), tint)
		if lower != h:
			block(frame + Vector3(0, (h + 1.99) * 0.5, z), Vector3(0.078, h - 1.99, 0.215), tint)
	for y: float in [0.21, 1.12]:
		slat(frame + U * y, Vector3(2.65, 0.085, 0.152), OAK, across)


func _roof(walls: StaticBody3D) -> void:
	var pitch := Basis(R, RAKE)
	shape(walls, EAVE, Vector3(3.76, 0.158, 3.14), Vector3(RAKE, 0, 0))
	block(EAVE, Vector3(3.74, 0.083, 3.12), OAK, pitch)
	for j in 9:
		var p := EAVE + pitch * Vector3((j - 4) * 0.44, -0.071, 0)
		block(p, Vector3(0.084, 0.11, 3.21), OAK, pitch)
		for s: float in [-1, 1]:
			block(p + pitch.z * s * 1.61, Vector3(0.065, 0.09, 0.014), BOARD, pitch)
	# Overlapping courses with staggered joints. The shadow line at
	# each overhang is actual thickness, visible even from the broom.
	var shingle := Basis(R, RAKE + 0.084)
	for j in 9:
		var run := j % 2 == 0
		for i in (12 if run else 13):
			var cut := not run and (i == 0 or i == 12)
			var x := (i - (5.5 if run else 6.0)) * 0.316
			if cut:
				x -= signf(x) * 0.079
			var p := EAVE + pitch * Vector3(x, 0.068, (j - 4) * 0.348)
			var tone := ROOF.lerp(Color("73a29e"), 0.087 * ((i * 7 + j * 2) % 5))
			slat(p, Vector3(0.156 if cut else 0.314, 0.04, 0.397), tone, shingle)
	for s: float in [-1, 1]:
		block(EAVE + pitch * Vector3(1.90 * s, 0.04, 0), Vector3(0.066, 0.152, 3.26), ROOF, pitch)
	slat(EAVE + pitch * Vector3(0, 0.031, -1.6), Vector3(3.88, 0.16, 0.082), TEAL, pitch)
	# Bronze channel and downpipe at the low corner.
	var lip := EAVE + pitch * Vector3(0, -0.022, 1.666)
	cord([lip - R * 1.861, lip + R * 1.864], 0.073, BAND, BRASS, 8)
	var p := lip - R * 1.407
	cord([p, p - U * 0.162, p - U * 0.31 - F * 0.191, p - U * 1.87 - F * 0.191, p - U * 2.02], 0.052, GILT, BRASS, 8)


func _barrel(support: StaticBody3D) -> void:
	var volume := CollisionShape3D.new()
	var round_tub := CylinderShape3D.new()
	round_tub.radius = 0.62
	round_tub.height = 0.58
	volume.shape = round_tub
	volume.position = TUB + U * 0.29
	support.add_child(volume)
	# Radial staves with planed inner faces, a wet line and two hoops.
	for i in 28:
		var a := i * TAU / 28.0
		var b := a + TAU / 28.0 - 0.004
		var tone := PINE.lerp(LIGHT, 0.18 * float(i * 5 % 6))
		var a0 := TUB + radial(a) * 0.522
		var b0 := TUB + radial(b) * 0.522
		var a1 := TUB + radial(a) * 0.61 + U * 0.58
		var b1 := TUB + radial(b) * 0.61 + U * 0.58
		var a2 := a1 - radial(a) * 0.052
		var b2 := b1 - radial(b) * 0.052
		gradient(a0, b0, b1, a1, tone.darkened(0.33), tone)
		face(a1, b1, b2, a2, LIGHT)
		gradient(a2, b2, b2 - U * 0.17, a2 - U * 0.17, tone, UMBER)
	for y: float in [0.104, 0.475]:
		var radius := 0.529 + 0.088 * y / 0.58
		lathe(TUB, [Vector2(radius - 0.006, y - 0.022), Vector2(radius + 0.004, y + 0.022)], BAND, 28, BRASS)
		for i in 14:
			bead(TUB + U * y + radial(i * TAU / 14) * (radius + 0.005), 0.012, 0.011, GILT, BRASS)
	lathe(TUB, [Vector2(0.565, 0.497), Vector2(0.375, 0.50), Vector2(0.001, 0.50)], Color("67babf"), 28)
	for i in 5:
		var p := TUB + radial(i * 2.29) * (0.25 + 0.037 * i)
		bead(p + U * 0.509, 0.047, 0.043, HONEY_TINT)
		leaf(p + U * 0.552, radial(i * 2.09) * 0.056 + U * 0.014, 0.011, LEAF)
	for i in 3:
		var p := TUB + Vector3(0.18, 0.502, -0.09)
		hoop(p, 0.08 + i * 0.065, 0.004, Color("c2f6ec"), Basis.IDENTITY, 24, BASE)


func _washstand(support: StaticBody3D) -> void:
	var seat := Vector3(0.686, 0.445, -0.90)
	shape(support, seat - U * 0.155, Vector3(0.62, 0.38, 0.42))
	for s: float in [-1, 1]:
		block(seat - U * 0.18 + R * 0.24 * s, Vector3(0.063, 0.36, 0.346), FIR)
		slat(seat + F * 0.107 * s, Vector3(0.621, 0.072, 0.211), LIGHT)
	var jug := seat + Vector3(-0.11, 0.037, 0)
	lathe(jug, [Vector2(0.089,0), Vector2(0.13,0.11), Vector2(0.128,0.165),
		Vector2(0.072,0.222), Vector2(0.062,0.281), Vector2(0.057,0.279),
		Vector2(0.058,0.224), Vector2(0.005,0.161)], ENAMEL, 16, BRASS)
	hoop(jug + U * 0.28, 0.064, 0.009, LINEN)
	cord([jug + Vector3(0.07,0.205,0), jug + Vector3(0.163,0.215,0),
		jug + Vector3(0.18,0.137,0), jug + Vector3(0.117,0.095,0)], 0.017, LINEN)
	# A folded towel hangs over a peg rail on the other wall.
	var rod := Vector3(0.65, 1.39, 1.11)
	cord([rod - R * 0.44, rod + R * 0.44], 0.024, UMBER)
	for s: float in [-1, 1]:
		var end := rod + R * 0.40 * s
		cord([end, end + F * 0.17], 0.03, OAK)
	var fold := [Vector2(0.07,-0.41),Vector2(0.041,0), Vector2(0.018,0.034),
		Vector2(-0.019,0.034),Vector2(-0.046,0.005),Vector2(-0.062,-0.43),
		Vector2(-0.062,-0.49),Vector2(-0.062,-0.51),Vector2(-0.063,-0.55)]
	for i in 14:
		var near := rod + R * ((i - 7) * 0.037)
		var far := near + R * 0.037
		for j in range(1, fold.size()):
			var c: Vector2 = fold[j-1]
			var d: Vector2 = fold[j]
			var v := F * (0.02 * sin(1.41 * i))
			var w := F * (0.02 * sin(1.41 * (i+1)))
			face(near + F*c.x + U*c.y + v, far + F*c.x + U*c.y + w,
				far + F*d.x + U*d.y + w, near + F*d.x + U*d.y + v,
				ENAMEL if j == 6 else TOWEL)
