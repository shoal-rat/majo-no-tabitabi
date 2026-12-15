extends "res://systems/errands/book_lane.gd"
## A change of scale: two shop signs on the avenue, timbered service
## windows along the narrow lane and a little painted house mark on the
## corner. The house mark answers the print pinned to the inn board.
const PLASTER := Color("f5d6ad")
const BUTTER := Color("f9b555")
const SAGE := Color("61946c")
const SHUTTER := Color("48899c")
const BEAM := Color("81503d")
const IRONWORK := Color("465264")
const BRICK := Color("d78661")
const FRONT_FRAME := Basis(R, F, -U)


func shop(book: bool) -> void:
	# The post follows the pitch of the fabric from the facade to the
	# valance. The shield is fixed to the face, not a low cross-bar.
	var c := Vector3(0, 2.925, 1.378)
	var tint := TEAL if book else Color("437545")
	for s: float in [-1.0, 1.0]:
		var tip := c + Vector3(s * 0.315, 0.102, -0.048)
		beam(tip + Vector3(0, 0.502, -1.28), tip, 0.027, IRONWORK)
		var end := c + Vector3(s * 0.317, 0, 0)
		bead(end, 0.068, 0.068, EDGING, BRASS)
	block(c, Vector3(0.806, 0.375, 0.067), BEAM, Basis.IDENTITY, FIR)
	block(c + F * 0.033, Vector3(0.78, 0.352, 0.027), EDGING, Basis.IDENTITY, BRASS)
	block(c + F * 0.051, Vector3(0.748, 0.324, 0.021), tint)
	for s: float in [-1.0, 1.0]:
		star(c + Vector3(s * 0.309, 0, 0.065), 0.046, MILK)
	var p := c + F * 0.068
	if book:
		# A small spine, the open covers, the uneven edges of the paper.
		for s: float in [-1.0, 1.0]:
			var tilt := Basis(F, 0.177 * s)
			var q := p + Vector3(0.095 * s, 0.016, 0.007)
			block(q, Vector3(0.198, 0.213, 0.021), STAMP, tilt)
			block(q + F * 0.018, Vector3(0.174, 0.189, 0.021), MILK, tilt)
			for j in 4:
				block(q + tilt.y * (0.05 - j * 0.032) + F * 0.031, Vector3(0.101, 0.008, 0.007), ASH, tilt)
		block(p + Vector3(0.061, -0.076, 0.046), Vector3(0.029, 0.122, 0.003), BUTTER)
	else:
		for i in 3:
			var origin := p + Vector3((i - 1) * 0.108, -0.049 + i % 2 * 0.054, 0.06 * (i % 2))
			var col: Color = [LIME, BUTTER, ROSE][i]
			lathe(origin, PackedVector2Array([Vector2(0, -0.08), Vector2(0.061, -0.05),
				Vector2(0.074, -0.008), Vector2(0.032, 0.057), Vector2(0, 0.062)]), col, 10)
			leaf(origin + U * 0.061, Vector3(0.085, 0.048, 0.019), 0.025, LIME)
			leaf(origin + U * 0.048, Vector3(-0.069, 0.036, 0.007), 0.022, LEAF)


func _case(at: Vector3, tint: Color, opened: bool, number: int) -> void:
	var dark := tint.darkened(0.4)
	block(at, Vector3(1.479, 1.557, 0.064), BEAM, Basis.IDENTITY, FIR)
	block(at + F * 0.031, Vector3(1.287, 1.392, 0.039), NIGHT)
	for s: float in [-1.0, 1.0]:
		for i in 3:
			var pane := at + Vector3(s * 0.304, (i - 1) * 0.449, 0.057)
			block(pane, Vector3(0.556, 0.408, 0.017), TEAL.lerp(PEACOCK, (3 - i) * 0.146), Basis.IDENTITY, 10, number)
			block(pane + F * 0.014, Vector3(0.023, 0.421, 0.02), BEAM)
		var shutter := at + R * s * (0.98 if opened else 0.304) + F * (0.03 if opened else 0.096)
		var wide := 0.438 if opened else 0.589
		block(shutter, Vector3(wide, 1.38, 0.038), dark)
		for i in 12:
			var shade := shutter + Vector3(0, (i - 5.5) * 0.102, 0.031)
			block(shade, Vector3(wide - 0.042, 0.087, 0.023), tint, Basis(R, -0.343))
		for j: float in [-1.0,1.0]:
			block(shutter + Vector3(0, 0.611 * j, 0.049), Vector3(wide, 0.061, 0.026), tint.lightened(0.117))
			var strap := shutter + Vector3(0.087 * s, 0.493 * j, 0.055)
			block(strap, Vector3(wide - 0.16, 0.045, 0.014), SLATE)
			button(strap + F * 0.017, 0.014, EDGING)
		var corbel := at + Vector3(s * 0.585, -0.877, 0.013)
		block(corbel, Vector3(0.105, 0.241, 0.142), OAK, Basis(R, 0.226), FIR)
	for j: float in [-1.0, 1.0]:
		var rim := at + Vector3(0, 0.757 * j, 0.072)
		block(rim, Vector3(1.634, 0.104, 0.188), OAK, Basis.IDENTITY, FIR)
		block(rim + F * 0.087, Vector3(1.661, 0.023, 0.042), ROPE)
	if not opened:
		return
	var box := at + Vector3(0, -0.619, 0.119)
	block(box, Vector3(1.38, 0.164, 0.168), BRICK)
	block(box + F * 0.087, Vector3(1.405, 0.054, 0.032), tint)
	for i in 5:
		flowers(box + Vector3((i - 2) * 0.254, 0.061, 0.012), 0.653,
			i + 11 * number, ROSE if i % 2 else (RAMBLER if i else CREAM))
	ivy(box + Vector3(0.512, 0.046, 0.074), 0.712, number)


func _pipe(foot: Vector3) -> void:
	var elbow := foot + U * 3.475
	var profile := PackedVector3Array([foot + Vector3(0, 0.14, 0.109), foot + U * 0.239, elbow,
		elbow + Vector3(0, 0.142, 0.076), elbow + Vector3(0, 0.244, 0.082)])
	cord(profile, 0.054, IRONWORK, BRASS, 8)
	for y in [0.373, 1.44, 2.75, 3.361]:
		var p: Vector3 = foot + U * y
		lathe(p, PackedVector2Array([Vector2(0.053, -0.041), Vector2(0.064, -0.027),
			Vector2(0.064, 0.027), Vector2(0.053, 0.041)]), GILT, 8, BRASS)


func _front(l: float, r: float, breaks: Array, tint: Color) -> void:
	var w := r - l
	var x := (l + r) * 0.5
	# The old plinth stands 10 cm proud. Keep that dressed stone,
	# tuck the plaster behind its cap, then continue the joists.
	block(Vector3(x, 2.46, 0.06), Vector3(w, 2.744, 0.043), tint)
	for y in [1.06, 2.98, 3.772]:
		block(Vector3(x, y, 0.107), Vector3(w + 0.022, 0.126, 0.105), BEAM, Basis.IDENTITY, FIR)
		block(Vector3(x, y + 0.061, 0.122), Vector3(w, 0.03, 0.103), ASH)
	for xi in breaks:
		var beam_at := Vector3(xi, 2.424, 0.106)
		block(beam_at, Vector3(0.135, 2.728, 0.114), OAK, Basis.IDENTITY, FIR)
		for s: float in [-1.0, 1.0]:
			if xi + s * 0.673 < l or xi + s * 0.673 > r:
				continue
			var q := beam_at + Vector3(0, 0.534, -0.003)
			beam(q, q + Vector3(s * 0.648, 0.791, 0), 0.081, BEAM, FIR)
			button(beam_at + Vector3(s * 0.034, 0.559, 0.062), 0.023, GILT)
	block(Vector3(x, 3.762, 0.245), Vector3(w, 0.096, 0.134), IRONWORK)
	for i in ceili(w / 1.657):
		var dx := l + (i + 0.531) * w / ceili(w / 1.657)
		block(Vector3(dx, 3.801, 0.246), Vector3(0.061, 0.212, 0.164), GILT, Basis.IDENTITY, BRASS)


func facade(i: int) -> void:
	match i:
		0:
			_front(-3.28, 7.22, [-3.211, 0.224, 3.654, 7.15], PLASTER)
			_case(Vector3(-1.479, 2.006, 0.112), SHUTTER, true, 1)
		1:
			_front(-8.121, 2.432, [-8.051, -4.438, -1.072, 2.363], PLASTER.lerp(BRICK, 0.339))
			_case(Vector3(-6.249, 2.011, 0.112), SHUTTER, true, 4)
		2:
			_front(-6.086, 2.348, [-6.01, -3.26, 0.226, 2.277], PLASTER)
			_case(Vector3(-4.656, 2.018, 0.112), SAGE, false, 7)


func frontage(i: int) -> void:
	match i:
		0:
			_case(Vector3(1.896, 2.006, 0.112), SAGE, false, 2)
			_case(Vector3(5.424, 2.006, 0.112), SAGE, true, 3)
			_pipe(Vector3(3.65, 0, 0.218))
		1:
			_case(Vector3(-2.801, 2.011, 0.112), SHUTTER, false, 5)
			_case(Vector3(0.586, 2.011, 0.112), SHUTTER, true, 6)
			_pipe(Vector3(-4.44, 0, 0.218))
		2:
			_case(Vector3(-1.559, 2.018, 0.112), SAGE, true, 8)
			_case(Vector3(1.168, 2.018, 0.112), SHUTTER, false, 9)
			_pipe(Vector3(-3.262, 0, 0.218))
		3:
			shop(false)
		4:
			shop(true)
		5:
			_corner()


func _corner() -> void:
	var hub := Vector3(0, 2.785, 0)
	var joint := Vector3(0, 3.518, -0.543)
	beam(joint, joint + F * 0.722, 0.087, BEAM, FIR)
	beam(joint - U * 0.477, joint + F * 0.439, 0.056, ASH)
	bead(joint + F * 0.756, 0.094, 0.083, EDGING, BRASS)
	for s: float in [-1.0, 1.0]:
		var top := hub + Vector3(0.168 * s, 0.398, 0)
		beam(joint + F * 0.534, top, 0.023, GILT, BRASS)
		hoop(top, 0.046, 0.012, GILT, FRONT_FRAME, 10)
	lathe(hub, PackedVector2Array([Vector2(0.0, -0.058), Vector2(0.406, -0.058),
		Vector2(0.452, -0.03), Vector2(0.452, 0.029), Vector2(0.411, 0.055),
		Vector2(0.01, 0.055)]), OAK, 24, FIR, FRONT_FRAME)
	lathe(hub, PackedVector2Array([Vector2(0.412, 0.041), Vector2(0.404, 0.063),
		Vector2(0.333, 0.063)]), GILT, 32, BRASS, FRONT_FRAME)
	lathe(hub, PackedVector2Array([Vector2(0.368, 0.063), Vector2(0.345, 0.073),
		Vector2(0.0, 0.073)]), BLUE, 32, BASE, FRONT_FRAME)
	var at := hub + F * 0.083
	_print(at, 0.313, -0.231, MILK)
	star(at + Vector3(-0.198, -0.102, 0), 0.042, BUTTER)
	star(at + Vector3(0.17, 0.192, 0), 0.033, BUTTER)
	var crest := hub + F * 0.075
	hoop(crest, 0.347, 0.008, MILK, FRONT_FRAME, 28)
	for i in 4:
		var end := Vector3(-0.235 + 0.153 * i, 0.789, -0.323)
		ivy(hub + end, 1.24 + sin(i * 1.36) * 0.709, 13 * i)
	flowers(hub + Vector3(-0.177, 0.678, -0.168), 0.664, 485, RAMBLER)


func stops(i: int, parent: Node3D) -> void:
	# Shoulders clear the lane. The flower boxes have their own solid
	# lip so the lens stops on the wood rather than inside the plants.
	if i <= 2:
		var mid := [1.97, -2.844, -1.869]
		var span := 8.437 if i == 2 else 10.504
		contact(parent, Vector3(mid[i], 2.115, 0.105), Vector3(span, 3.291, 0.161))
		var boxes := [[-1.479, 5.424], [-6.249, 0.586], [-1.559]]
		for x in boxes[i]:
			contact(parent, Vector3(x, 1.337, 0.23), Vector3(1.597, 0.333, 0.215))
	elif i < 5:
		contact(parent, Vector3(0, 2.926, 1.406), Vector3(0.82, 0.38, 0.207))
	else:
		contact(parent, Vector3(0, 2.819, 0.022), Vector3(0.824, 0.861, 0.23))
